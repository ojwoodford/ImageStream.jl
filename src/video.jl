# Video files, with random access to frames by number

mutable struct VideoFile{R<:VideoIO.VideoReader}
    const reader::R
    const numframes::Int
    const times::Vector{Float64} # Presentation time of each frame, in seconds. Empty if unknown.
    const keyframes::Vector{Int} # Numbers of the frames at which decoding can start. Empty if unknown.
    const rotation::Int          # Anticlockwise rotation to apply to frames, in degrees: 0, 90, 180 or 270
    next::Int                    # The frame that the reader will decode next, or 0 if unknown
end

# Frame times come from FFmpeg in microseconds, so times this close are equal
const TIME_TOLERANCE = 1e-5

# FFmpeg's coefficients for converting to RGB, for each name that it has for a colour matrix (see
# sws_getCoefficients). It uses those of smpte170m, which is BT.601, for videos that aren't marked with a matrix.
const YUV_TO_RGB = Dict{String,Vector{Cint}}(
    "smpte170m" => [104597, 132201, 25675, 53279],
    "bt709" => [117489, 138438, 13975, 34925],
    "fcc" => [104448, 132798, 24759, 53109],
    "smpte240m" => [117579, 136230, 16907, 35559],
    "bt2020nc" => [110013, 140363, 12277, 42626],
)

function VideoFile(path::AbstractString)
    if isfile(path)
        path = abspath(path) # FFmpeg would take a relative path with a colon in it to be a URL
    elseif !contains(path, "://")
        throw(ArgumentError("no such file: $path"))
    end
    info = probe(path)
    # By default, VideoIO 1.10 treats a video that's marked as having a limited range of levels, as most are, as having
    # the full range, which makes black dark grey. It also ignores the matrix that the video is marked as having. So
    # tell it both, interpreted as FFmpeg does.
    colors = (; src_range=Int(info.range == "pc"), inv_table=get(YUV_TO_RGB, info.matrix, YUV_TO_RGB["smpte170m"]))
    reader = openreader(path, info.number; sws_color_options=colors)
    numframes = isempty(info.times) ? VideoIO.counttotalframes(reader) : length(info.times)
    return VideoFile(reader, numframes, info.times, info.keyframes, info.rotation, 1)
end

# VideoIO 1.10 can't read a video that needs its own transform for greyscale
openreader(path, number=1; kwargs...) = VideoIO.openvideo(path, number; allow_vio_gray_transform=false, kwargs...)

# Read information about the video from the container, without decoding it
function probe(path)
    command = `$(FFMPEG_jll.ffprobe()) -v error -select_streams v -show_entries
               packet=stream_index,pts_time,flags:stream=index,color_range,color_space:stream_disposition=attached_pic:stream_side_data=rotation
               -of csv -i $path`
    info = parseprobe(readlines(ignorestatus(command))) # If it fails, FFmpeg prints why, and there's no video
    isnothing(info) && throw(ArgumentError("FFmpeg found no video in $path"))
    return info
end

# There's a line for each packet of each video stream, then stream,index,range,matrix,attached for each stream, followed
# by its rotation if it has one. Return the number of the first video, its marked range of levels, colour matrix and
# rotation, the presentation time of each frame, and which are keyframes. Return nothing if there's no video.
function parseprobe(lines)
    streams = [split(line, ',') for line in lines if startswith(line, "stream,")]
    number = findfirst(stream -> stream[5] != "1", streams) # Cover art is a video stream with an attached picture
    isnothing(number) && return nothing
    _, index, range, matrix, _, sidedata... = streams[number]
    times, keyframes = parseframeindex(filter(startswith("packet,$index,"), lines))
    return (; number, range, matrix, rotation=parserotation(sidedata), times, keyframes)
end

# The rotation is only there if the video has one. It can be negative, and any number of degrees, but only quarter turns
# are supported.
function parserotation(fields)
    for field in fields
        degrees = tryparse(Float64, field)
        isnothing(degrees) || return mod(90 * round(Int, degrees / 90), 360)
    end
    return 0
end

function rotate(frame, degrees)
    degrees == 90 && return rotl90(frame)
    degrees == 180 && return rot180(frame)
    degrees == 270 && return rotr90(frame)
    return frame
end

# Each line is packet,index,time,flags with flags such as K__ (keyframe) or _D_ (discarded: decoded, but not a frame of the
# video). There can be more fields.
function parseframeindex(packets)
    frames = Tuple{Float64,Bool}[]
    latest = -Inf
    for packet in packets
        _, _, time, flags = split(packet, ',')
        'D' in flags && continue
        seconds = tryparse(Float64, time)
        isnothing(seconds) && return Float64[], Int[] # Some containers don't store times
        keyframe = 'K' in flags
        # Packets are in decoding order, in which a keyframe is shown after all the frames before it. If it isn't, then
        # the clock went back, as it can where clips are joined. Times don't give the order of frames then.
        keyframe && seconds < latest && return Float64[], Int[]
        latest = max(latest, seconds)
        push!(frames, (seconds, keyframe))
    end
    sort!(frames)
    times = first.(frames)
    # Times that aren't distinct don't identify frames
    any(<=(2 * TIME_TOLERANCE), diff(times)) && return Float64[], Int[]
    return times, findall(last, frames)
end

Base.length(video::VideoFile) = video.numframes
Base.close(video::VideoFile) = close(video.reader)
frametimes(video::VideoFile) = video.times

function readframe!(video::VideoFile, k::Int)
    next = video.next
    video.next = 0 # In case of an exception
    frame = if k == next
        read(video.reader)
    elseif canskipto(video, next, k)
        VideoIO.skipframes(video.reader, k - next)
        read(video.reader)
    elseif isempty(video.times)
        readfromstart!(video, k)
    else
        seekandread!(video, k)
    end
    video.next = k + 1
    return rotate(frame, video.rotation)
end

# Whether decoding on from the next frame is the quickest way to frame k, i.e. there's no later keyframe to start from
function canskipto(video::VideoFile, next, k)
    0 < next < k || return false
    keyframe = searchsortedlast(video.keyframes, k)
    return keyframe == 0 || video.keyframes[keyframe] <= next
end

function readfromstart!(video::VideoFile, k)
    seekstart(video.reader)
    VideoIO.skipframes(video.reader, k - 1)
    return read(video.reader)
end

function seekandread!(video::VideoFile, k)
    reader = video.reader
    target = video.times[k]
    seek(reader, target)
    # The seek can land on an earlier frame, if frames aren't evenly spaced
    while !eof(reader)
        frame = read(reader)
        time = VideoIO.gettime(reader)
        abs(time - target) <= TIME_TOLERANCE && return frame
        time > target && break
    end
    return readfromstart!(video, k) # The seek missed the frame
end

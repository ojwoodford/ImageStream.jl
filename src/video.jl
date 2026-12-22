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
    # Leave URLs for FFmpeg to check
    isfile(path) || contains(path, "://") || throw(ArgumentError("no such file: $path"))
    times, keyframes, range, matrix, rotation = probe(path)
    # By default, VideoIO 1.10 treats a video that's marked as having a limited range of levels, as most are, as having
    # the full range, which makes black dark grey. It also ignores the matrix that the video is marked as having. So
    # tell it both, interpreted as FFmpeg does.
    colors = (; src_range=Int(range == "pc"), inv_table=get(YUV_TO_RGB, matrix, YUV_TO_RGB["smpte170m"]))
    reader = VideoIO.openvideo(path; sws_color_options=colors)
    numframes = isempty(times) ? VideoIO.counttotalframes(reader) : length(times)
    return VideoFile(reader, numframes, times, keyframes, rotation, 1)
end

# The presentation time of every frame, which are keyframes, the names of the video's range of levels and colour matrix,
# and its rotation. This is read from the container, without decoding.
function probe(path)
    command = `$(FFMPEG_jll.ffprobe()) -v error -select_streams v:0
               -show_entries packet=pts_time,flags:stream=color_range,color_space:stream_side_data=rotation -of csv -i $path`
    lines = readlines(ignorestatus(command)) # If it fails, FFmpeg prints why, and there's no stream below
    stream = findfirst(startswith("stream,"), lines)
    isnothing(stream) && throw(ArgumentError("FFmpeg found no video in $path"))
    _, range, matrix, sidedata... = split(lines[stream], ',')
    return parseframeindex(filter!(startswith("packet,"), lines))..., range, matrix, parserotation(sidedata)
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

# Each line is packet,time,flags with flags such as K__ (keyframe) or _D_ (discarded: decoded, but not a frame of the
# video). There can be more fields.
function parseframeindex(packets)
    frames = Tuple{Float64,Bool}[]
    for packet in packets
        _, time, flags = split(packet, ',')
        'D' in flags && continue
        seconds = tryparse(Float64, time)
        isnothing(seconds) && return Float64[], Int[] # Some containers don't store times
        push!(frames, (seconds, 'K' in flags))
    end
    sort!(frames) # Packets are in decoding order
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

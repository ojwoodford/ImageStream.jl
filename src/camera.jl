"""
    CameraStream{P}

An iterator over the live frames from a camera, each a `Matrix{P}`. Create one with [`imcamera`](@ref).

`read(camera)` returns the newest frame that hasn't been read, waiting for one if necessary. `for frame in camera` reads
frames until the loop is left or the camera stops.

Frames are numbered from 1 in the order that they're read. The most recent are cached, so `camera[end]` is the last
frame read, `camera[end-1]` the one before, and `camera[k]` frame `k`. It's a `BoundsError` if the frame is no longer in
the cache, or hasn't been read yet: indexing never reads from the camera. `lastindex(camera)` is the number of frames
read, and `firstindex(camera)` is the oldest in the cache. Unlike an [`ImStream`](@ref), a camera has no length. `copy`
a frame before modifying it, as it's also in the cache.

Frames that are missed, because they aren't read quickly enough, aren't numbered. [`frametime`](@ref) shows where there
are gaps.

`close(camera)` releases the camera and frees the cache. After this, `isopen(camera)` is `false`.
"""
mutable struct CameraStream{P,R}
    const reader::R
    const framerate::Float64
    const newest::Bool             # Whether to skip frames that aren't the newest
    const cache::Vector{Matrix{P}} # Frame k is at mod1(k, length(cache))
    const times::Vector{Float64}   # The time of each frame in the cache, in seconds from an arbitrary start
    firsttime::Float64
    numread::Int
    delay::Float64                 # See isnewest!
end

function CameraStream(reader::R; cachelength=1, pixeltype=nothing, framerate=30.0, newest=true) where {R}
    P = isnothing(pixeltype) ? VideoIO.out_frame_eltype(reader) : pixeltype
    return CameraStream{P,R}(reader, camerarate(reader, framerate), newest, Vector{Matrix{P}}(undef, cachelength),
                             zeros(cachelength), 0.0, 0, Inf)
end

# The camera can choose a rate near to the one requested. But FFmpeg isn't told the rate on a Mac, where cameras only
# accept rates that they have, and can report a meaningless one, such as a million.
function camerarate(reader, requested)
    rate = Float64(VideoIO.framerate(reader))
    return rate <= 1000 ? rate : requested
end

"""
    imcamera([device]; cachelength=1, pixeltype=nothing, framerate=30, newest=true)
    imcamera(f, [device]; ...)

Open a camera as a [`CameraStream`](@ref), an iterator over its live frames.

`device` is the name of the camera, as listed by `VideoIO.get_camera_devices`. By default, it's the first camera. With a
function `f` as the first argument, call `f` on the stream, close the stream and return the result.

# Keywords

- `cachelength`: how many of the most recent frames to keep in memory.
- `pixeltype`: the colour type to convert pixels to, such as `Gray{N0f8}`. For these types, use
  `using Colors, FixedPointNumbers`.
- `framerate`: the frames per second to ask the camera for. It can be an error if the camera doesn't have that rate.
- `newest`: whether to skip to the newest frame, if frames are read more slowly than the camera produces them. If
  `false`, `read` returns the oldest frame that the system has kept. On a Mac, that's always the newest.

# Examples

```julia
imcamera(; framerate=60) do camera
    for frame in camera
        track!(tracker, frame) || break
    end
end

# Process all the triplets of consecutive frames
imcamera(; cachelength=3) do camera
    for frame in camera
        lastindex(camera) >= 3 && process(camera[end-2], camera[end-1], frame)
    end
end
```
"""
function imcamera(device=nothing; cachelength::Integer=1, pixeltype::Union{Nothing,Type{<:Colorant}}=nothing,
                  framerate::Real=30, newest::Bool=true)
    checkcachelength(cachelength) # Before turning the camera on
    rate = checkframerate(framerate)
    return CameraStream(opencamera(device, rate); cachelength, pixeltype, framerate=rate, newest)
end

imcamera(f::Function, device=nothing; cachelength::Integer=1, pixeltype::Union{Nothing,Type{<:Colorant}}=nothing,
         framerate::Real=30, newest::Bool=true) =
    withcamera(f, imcamera(device; cachelength, pixeltype, framerate, newest))

function withcamera(f, camera)
    try
        return f(camera)
    finally
        close(camera)
    end
end

function opencamera(device, framerate)
    options = cameraoptions(framerate) # First, as it also finds the default device and format
    device = @something device VideoIO.DEFAULT_CAMERA_DEVICE[]
    return VideoIO.opencamera(device, VideoIO.DEFAULT_CAMERA_FORMAT[], options)
end

# VideoIO 1.10 sets its default frame rate back to 30 whenever it opens a camera with its default options. Opening a
# camera also removes the options that it uses. So give it a copy of them.
function cameraoptions(framerate)
    isempty(VideoIO.CAMERA_DEVICES) && VideoIO.init_camera_devices()
    VideoIO.init_camera_settings()
    options = VideoIO.AVDict(VideoIO.DEFAULT_CAMERA_OPTIONS)
    options["framerate"] = framerate
    return options
end

framerate(camera::CameraStream) = camera.framerate

Base.isopen(camera::CameraStream) = isopen(camera.reader)
function Base.close(camera::CameraStream)
    len = length(camera.cache)
    resize!(empty!(camera.cache), len) # Release the frames
    close(camera.reader)
    return nothing
end
Base.eof(camera::CameraStream) = eof(camera.reader)

function Base.read(camera::CameraStream)
    checkopen(camera) # VideoIO never returns from reading a closed video
    frame = nextframe!(camera)
    isnothing(frame) && throw(EOFError())
    return frame
end

# The next frame, or nothing if the camera has stopped
function nextframe!(camera::CameraStream{P}) where {P}
    while true
        start = clock(camera.reader)
        eof(camera.reader) && return nothing # This waits for a frame
        frame = read(camera.reader)
        time = VideoIO.gettime(camera.reader)
        camera.newest && !isnewest!(camera, time, start) && continue
        return addframe!(camera, topixels(P, frame)::Matrix{P}, time)
    end
end

function addframe!(camera, frame, time)
    camera.numread += 1
    slot = mod1(camera.numread, length(camera.cache))
    camera.cache[slot] = frame
    camera.times[slot] = time
    camera.numread == 1 && (camera.firsttime = time)
    return frame
end

clock(reader) = time_ns() / 1e9

# Whether a frame just read, from the given start, is the newest that the camera has produced. Linux and Windows keep
# frames in a queue, but don't say if there are more. A frame's age does: there's a newer one if it's older than the
# time between frames. The camera's clock can be different, so age is relative to the shortest delay between a frame's
# time and receiving it.
function isnewest!(camera, time, start)
    period = 1 / camera.framerate
    now = clock(camera.reader)
    delay = now - time
    if now - start > period / 2 # Reading had to wait, so the queue was empty
        # Let the shortest delay increase slowly, in case the camera's clock is slower
        camera.delay = min(delay, camera.delay + period / 100)
        return true
    end
    camera.delay = min(delay, camera.delay)
    return delay - camera.delay < 1.5period # Frames can be a little late
end

Base.lastindex(camera::CameraStream) = camera.numread
Base.firstindex(camera::CameraStream) = max(1, camera.numread - length(camera.cache) + 1)

Base.getindex(camera::CameraStream, k::Integer) = camera.cache[cacheslot(camera, k)]
frametime(camera::CameraStream, k::Integer) = camera.times[cacheslot(camera, k)] - camera.firsttime

function cacheslot(camera, k)
    checkopen(camera)
    firstindex(camera) <= k <= lastindex(camera) || throw(BoundsError(camera, k))
    return mod1(k, length(camera.cache))
end

Base.IteratorSize(::Type{<:CameraStream}) = Base.SizeUnknown()
Base.eltype(::Type{<:CameraStream{P}}) where {P} = Matrix{P}
function Base.iterate(camera::CameraStream, _=nothing)
    frame = isopen(camera) ? nextframe!(camera) : nothing
    return isnothing(frame) ? nothing : (frame, nothing)
end

Base.show(io::IO, camera::CameraStream{P}) where {P} =
    print(io, "CameraStream{", P, "}(", isopen(camera) ? "open" : "closed", ")")

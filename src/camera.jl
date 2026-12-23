"""
    CameraStream{P}

An iterator over the live frames from a camera, each a `Matrix{P}`. Create one with [`imcamera`](@ref).

`read(camera)` returns the next frame, and `for frame in camera` reads frames until the loop is left or the camera
stops. Frames are numbered from 1 in the order that they're read. The most recent are cached, so `camera[end]` is the
last frame read, `camera[end-1]` the one before, and `camera[k]` frame `k`. It's a `BoundsError` if the frame is no
longer in the cache, or hasn't been read yet: indexing never reads from the camera. `lastindex(camera)` is the number
of frames read, and `firstindex(camera)` is the oldest in the cache. Unlike an [`ImStream`](@ref), a camera has no
length. `copy` a frame before modifying it, as it's also in the cache.

Frames that the camera or system drops, such as when frames aren't read quickly enough, aren't numbered.
[`frametime`](@ref) shows where there are gaps.

`close(camera)` releases the camera and frees the cache. After this, `isopen(camera)` is `false`.
"""
mutable struct CameraStream{P,R<:VideoIO.VideoReader}
    const reader::R
    const cache::Vector{Matrix{P}} # Frame k is at mod1(k, length(cache))
    const times::Vector{Float64}   # The time of each frame in the cache, in seconds from an arbitrary start
    firsttime::Float64
    numread::Int
end

function CameraStream(reader::R; cachelength=1, pixeltype=nothing) where {R<:VideoIO.VideoReader}
    P = isnothing(pixeltype) ? VideoIO.out_frame_eltype(reader) : pixeltype
    return CameraStream{P,R}(reader, Vector{Matrix{P}}(undef, cachelength), zeros(cachelength), 0.0, 0)
end

"""
    imcamera([device]; cachelength=1, pixeltype=nothing, framerate=nothing)
    imcamera(f, [device]; ...)

Open a camera as a [`CameraStream`](@ref), an iterator over its live frames.

`device` is the name of the camera, as listed by `VideoIO.get_camera_devices`. By default, it's the first camera. With a
function `f` as the first argument, call `f` on the stream, close the stream and return the result.

# Keywords

- `cachelength`: how many of the most recent frames to keep in memory.
- `pixeltype`: the colour type to convert pixels to, such as `Gray{N0f8}`. For these types, use
  `using Colors, FixedPointNumbers`.
- `framerate`: the frames per second to ask the camera for. By default, it's 30. It's an error if the camera doesn't
  have that rate.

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
                  framerate::Union{Nothing,Real}=nothing)
    checkcachelength(cachelength) # Before turning the camera on
    return CameraStream(opencamera(device, framerate); cachelength, pixeltype)
end

imcamera(f::Function, device=nothing; cachelength::Integer=1, pixeltype::Union{Nothing,Type{<:Colorant}}=nothing,
         framerate::Union{Nothing,Real}=nothing) =
    withcamera(f, imcamera(device; cachelength, pixeltype, framerate))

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
    isnothing(framerate) || (options["framerate"] = checkframerate(framerate))
    return options
end

framerate(camera::CameraStream) = Float64(VideoIO.framerate(camera.reader))

Base.isopen(camera::CameraStream) = isopen(camera.reader)
function Base.close(camera::CameraStream)
    len = length(camera.cache)
    resize!(empty!(camera.cache), len) # Release the frames
    close(camera.reader)
    return nothing
end
Base.eof(camera::CameraStream) = eof(camera.reader)

function Base.read(camera::CameraStream{P}) where {P}
    checkopen(camera) # VideoIO never returns from reading a closed video
    frame = topixels(P, read(camera.reader))::Matrix{P}
    camera.numread += 1
    slot = mod1(camera.numread, length(camera.cache))
    camera.cache[slot] = frame
    camera.times[slot] = VideoIO.gettime(camera.reader)
    camera.numread == 1 && (camera.firsttime = camera.times[slot])
    return frame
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
Base.iterate(camera::CameraStream, _=nothing) = eof(camera) ? nothing : (read(camera), nothing)

Base.show(io::IO, camera::CameraStream{P}) where {P} =
    print(io, "CameraStream{", P, "}(", isopen(camera) ? "open" : "closed", ")")

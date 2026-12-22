"""
    ImStream{P,S} <: AbstractVector{Matrix{P}}

A video or image sequence, as a read-only vector of frames with pixels of type `P`. Create one with
[`imstream`](@ref).

Frames are loaded when they're indexed, so `ims[k]`, `length(ims)`, `for frame in ims`, `view(ims, 10:20)`,
`eachindex(ims)` and other functions of vectors work without loading the whole stream. The most recently used frames
are cached. A frame returned by a stream may also be in its cache, so `copy` a frame before modifying it.

A stream also has a position, for reading the frames in turn:

- `read(ims)` returns the next frame, and moves on one frame.
- `eof(ims)` is `true` if there are no more frames.
- `position(ims)` is the number of the next frame.
- `seek(ims, k)` makes `k` the next frame, and `seekstart(ims)` the first.

Indexing and iteration neither use nor change the position.

`close(ims)` closes the file. After this, `isopen(ims)` is `false` and frames can't be read. A stream can be used
from several threads, but only one at a time loads a frame.
"""
mutable struct ImStream{P,S} <: AbstractVector{Matrix{P}}
    const source::S
    const name::String
    const framerate::Float64
    const cache::FrameCache{Matrix{P}}
    const convertpixels::Bool # Whether to convert frames with other types of pixels to P
    const lock::ReentrantLock
    next::Int
    open::Bool
end

function ImStream(source::S, name, framerate, cachelength, pixeltype) where {S}
    first = readframe!(source, 1)
    P = isnothing(pixeltype) ? eltype(first) : pixeltype
    ims = ImStream{P,S}(source, name, framerate, FrameCache{Matrix{P}}(cachelength), !isnothing(pixeltype),
                        ReentrantLock(), 1, true)
    getframe!(() -> topixels(P, first), ims.cache, 1)
    return ims
end

"""
    imstream(path; cachelength=1, pixeltype=nothing, framerate=nothing)
    imstream(paths; ...)
    imstream(f, path; ...)

Open a video or a sequence of images as an [`ImStream`](@ref), a vector of frames.

`path` can be:

- **A video file**, in any format that FFmpeg reads, or a URL.
- **The first of a sequence of numbered images**, such as `"input.000.png"`. The number is the last run of digits in
  the file name, and may be padded with zeros. The sequence starts at the image given, and ends before the first
  number that's missing.
- **A file name with wildcards**, such as `"images/*.jpg"`, for all the files that match.
- **A directory**, for all the images in it.

A vector of `paths` to images gives those images, in that order. Files found with a wildcard or in a directory are
sorted by name, with numbers in the names sorted by value: `im2.png` comes before `im10.png`.

With a function `f` as the first argument, call `f` on the stream, close the stream and return the result.

# Keywords

- `cachelength`: how many of the most recently used frames to keep in memory.
- `pixeltype`: the colour type to convert pixels to, such as `Gray{N0f8}`. By default, it's the type of the first
  frame's pixels. If a later image has another type, reading it is an error unless `pixeltype` is given.
- `framerate`: frames per second, returned by [`framerate`](@ref). By default, it's the video's own rate, or 30 for
  images.

# Examples

```julia
# Process all the triplets of consecutive frames, decoding each frame once
ims = imstream("input.000.png"; cachelength=3)
for k in 2:length(ims)-1
    process(ims[k-1], ims[k], ims[k+1])
end

# Read a video in greyscale, then close it
total = imstream("video.mp4"; pixeltype=Gray{N0f8}) do ims
    sum(frame -> sum(Float64, frame), ims)
end
```
"""
function imstream(path::AbstractString; cachelength::Integer=1, pixeltype::Union{Nothing,Type{<:Colorant}}=nothing,
                  framerate::Union{Nothing,Real}=nothing)
    source = if isdir(path)
        imagesindirectory(abspath(path))
    elseif '*' in path
        imagesmatching(path)
    elseif isimagefile(path)
        numberedimages(path)
    else
        VideoFile(path)
    end
    return openstream(source, path, cachelength, pixeltype, framerate)
end

imstream(paths::AbstractVector{<:AbstractString}; cachelength::Integer=1, pixeltype::Union{Nothing,Type{<:Colorant}}=nothing,
         framerate::Union{Nothing,Real}=nothing) =
    openstream(ImageSequence(abspath.(paths), "the list is empty"), "list of images", cachelength, pixeltype, framerate)

function imstream(f, path; cachelength::Integer=1, pixeltype::Union{Nothing,Type{<:Colorant}}=nothing,
                  framerate::Union{Nothing,Real}=nothing)
    ims = imstream(path; cachelength, pixeltype, framerate)
    try
        return f(ims)
    finally
        close(ims)
    end
end

function openstream(source, name, cachelength, pixeltype, framerate)
    try
        rate = @something framerate defaultframerate(source)
        return ImStream(source, String(name), Float64(rate), cachelength, pixeltype)
    catch
        close(source)
        rethrow()
    end
end

defaultframerate(::ImageSequence) = 30
defaultframerate(video::VideoFile) = VideoIO.framerate(video.reader)

"""
    framerate(stream)

The number of frames per second of an [`ImStream`](@ref) or [`CameraStream`](@ref), as a `Float64`.

For a video, this is the nominal rate that the file gives. The frames of some videos aren't evenly spaced.
"""
framerate(ims::ImStream) = ims.framerate

Base.size(ims::ImStream) = (length(ims.source),)
Base.IndexStyle(::Type{<:ImStream}) = IndexLinear()

function Base.getindex(ims::ImStream, k::Int)
    @boundscheck checkbounds(ims, k)
    @lock ims.lock begin
        checkopen(ims) # VideoIO never returns from reading a closed video
        return getframe!(() -> loadframe(ims, k), ims.cache, k)
    end
end

function loadframe(ims::ImStream{P}, k) where {P}
    frame = readframe!(ims.source, k)
    return topixels(P, checkpixeltype(ims, frame, k))
end

# Converting colours can lose information, so only do it if asked to
function checkpixeltype(ims::ImStream{P}, frame, k) where {P}
    eltype(frame) == P || ims.convertpixels || throw(ArgumentError(
        "the pixels of frame $k are of type $(eltype(frame)), but those of frame 1 are of type $P. " *
        "Use the keyword pixeltype to choose a type to convert all frames to."))
    return frame
end

checkopen(ims) = isopen(ims) || throw(ArgumentError("the stream is closed"))

Base.isopen(ims::ImStream) = ims.open
function Base.close(ims::ImStream)
    @lock ims.lock begin
        ims.open = false
        close(ims.source)
    end
    return nothing
end

Base.position(ims::ImStream) = ims.next
Base.eof(ims::ImStream) = ims.next > length(ims)
Base.seekstart(ims::ImStream) = seek(ims, 1)

function Base.seek(ims::ImStream, k::Integer)
    # The position after the last frame is valid: it's where reading them all ends
    1 <= k <= length(ims) + 1 || throw(BoundsError(ims, k))
    @lock ims.lock ims.next = k
    return ims
end

function Base.read(ims::ImStream)
    @lock ims.lock begin
        eof(ims) && throw(EOFError())
        frame = ims[ims.next]
        ims.next += 1
        return frame
    end
end

# The default methods for vectors would load and print every frame
Base.show(io::IO, ims::ImStream{P}) where {P} =
    print(io, length(ims), "-frame ImStream{", P, "}(", repr(ims.name), isopen(ims) ? ")" : ", closed)")
Base.show(io::IO, ::MIME"text/plain", ims::ImStream) = show(io, ims)

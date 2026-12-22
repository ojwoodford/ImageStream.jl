"""
    CameraStream{P}

An iterator over the live frames from a camera, each a `Matrix{P}`. Create one with [`imcamera`](@ref).

`read(camera)` returns the next frame, and `for frame in camera` reads frames until the loop is left or the camera
stops. Past frames aren't kept, so unlike an [`ImStream`](@ref), it can't be indexed and has no length.
`close(camera)` releases the camera, and `isopen(camera)` is `false` after that.
"""
struct CameraStream{P,R<:VideoIO.VideoReader}
    reader::R
end

function CameraStream(reader::R, pixeltype=nothing) where {R<:VideoIO.VideoReader}
    P = isnothing(pixeltype) ? VideoIO.out_frame_eltype(reader) : pixeltype
    return CameraStream{P,R}(reader)
end

"""
    imcamera([device]; pixeltype=nothing)
    imcamera(f, [device]; ...)

Open a camera as a [`CameraStream`](@ref), an iterator over its live frames.

`device` is the name of the camera, as listed by `VideoIO.get_camera_devices`. By default, it's the first camera.
`pixeltype` is the colour type to convert pixels to, such as `Gray{N0f8}`. For these types, use
`using Colors, FixedPointNumbers`. With a function `f` as the first argument,
call `f` on the stream, close the stream and return the result.

The resolution and frame rate are set through `VideoIO.DEFAULT_CAMERA_OPTIONS`, before opening the camera.

# Example

```julia
imcamera() do camera
    for frame in camera
        track!(tracker, frame) || break
    end
end
```
"""
imcamera(device=nothing; pixeltype::Union{Nothing,Type{<:Colorant}}=nothing) =
    CameraStream(VideoIO.opencamera(device), pixeltype)

imcamera(f::Function, device=nothing; pixeltype::Union{Nothing,Type{<:Colorant}}=nothing) =
    withcamera(f, imcamera(device; pixeltype))

function withcamera(f, camera)
    try
        return f(camera)
    finally
        close(camera)
    end
end

framerate(camera::CameraStream) = Float64(VideoIO.framerate(camera.reader))

Base.isopen(camera::CameraStream) = isopen(camera.reader)
Base.close(camera::CameraStream) = close(camera.reader)
Base.eof(camera::CameraStream) = eof(camera.reader)

function Base.read(camera::CameraStream{P}) where {P}
    checkopen(camera) # VideoIO never returns from reading a closed video
    return topixels(P, read(camera.reader))::Matrix{P}
end

Base.IteratorSize(::Type{<:CameraStream}) = Base.SizeUnknown()
Base.eltype(::Type{<:CameraStream{P}}) where {P} = Matrix{P}
Base.iterate(camera::CameraStream, _=nothing) = eof(camera) ? nothing : (read(camera), nothing)

Base.show(io::IO, camera::CameraStream{P}) where {P} =
    print(io, "CameraStream{", P, "}(", isopen(camera) ? "open" : "closed", ")")

# Live cameras

[`imcamera`](@ref) opens a camera as a [`CameraStream`](@ref), which gives live frames of the same type as an
[`ImStream`](@ref):

```julia
using ImageStream

imcamera() do camera
    for frame in camera
        track!(tracker, frame) || break
    end
end
```

This closes the camera at the end. You can also call `read(camera)` for a frame at a time, and `close(camera)`.

A camera has no length, as it's live. Code that only iterates over frames, or only calls `read` and `eof`, works on both
types of stream.

## Using past frames

The most recent frames are cached. `cachelength` is how many to keep, which is 1 by default. `camera[end]` is the last
frame read, and `camera[end-1]` the one before:

```julia
imcamera(; cachelength=3) do camera
    for frame in camera
        lastindex(camera) >= 3 && process(camera[end-2], camera[end-1], frame)
    end
end
```

Frames are numbered from 1 in the order that they're read, so `lastindex(camera)` is the number of frames read, and
`camera[k]` is frame `k`, if it's still in the cache. Unlike with an [`ImStream`](@ref), indexing never reads a frame,
so older and future frames are a `BoundsError`.

## Missed frames

Reading a frame waits for the camera to produce one, if there isn't one already. If frames are read more slowly than the
camera produces them, some are lost. This isn't an error, and which are lost depends on the system:

- **macOS** keeps only the newest frame, so `read` gives a recent frame.
- **Linux** and **Windows** keep frames in a queue. `read` gives the oldest, so frames get later and later until the
  queue is full, and then new frames are lost.

Lost frames aren't numbered, so consecutive frames can be further apart than usual. [`frametime`](@ref) gives the time
of a frame in the cache, in seconds after the first frame read, which shows any gaps:

```julia
imcamera(; cachelength=2) do camera
    for frame in camera
        k = lastindex(camera)
        k == 1 && continue
        seconds = frametime(camera, k) - frametime(camera, k - 1)
        seconds > 1.5 / framerate(camera) && @warn "Missed frames" seconds
    end
end
```

## Choosing the camera and its settings

`imcamera()` opens the first camera. To use another, give its name, as listed by VideoIO.jl:

```julia
import VideoIO
VideoIO.get_camera_devices()
```

`framerate` is the number of frames per second to ask the camera for, which is 30 by default. Cameras have only some
rates, and it's an error to ask for another. `framerate(camera)` is the rate that the camera reports.

```julia
camera = imcamera(; framerate=60)
```

The rates can depend on the resolution, which is set through VideoIO.jl before opening the camera:

```julia
VideoIO.DEFAULT_CAMERA_OPTIONS["video_size"] = "640x480"
```

!!! note "Permission"
    On a Mac, the system asks for permission to use the camera for the app that Julia runs in, such as Terminal.

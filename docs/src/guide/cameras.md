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

[`examples/showcamera.jl`](https://github.com/ojwoodford/ImageStream.jl/blob/main/examples/showcamera.jl) shows the live
frames in a window, using MiniFB.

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

`read` waits for the camera to produce a frame, if there isn't a new one already. If frames are read more slowly than
the camera produces them, `read` skips to the newest, so that frames are never far behind. This isn't an error.

To avoid waiting, check `isready(camera)` first, which is `true` if there's a new frame:

```julia
while tracking
    isready(camera) && update!(tracker, read(camera))
    draw(tracker)
end
```

To get the frames in between too, use `newest=false`. Then `read` gives the oldest frame that the system has kept. Linux
and Windows keep frames in a queue, and lose new frames once it's full. macOS only keeps the newest frame, so `newest`
makes no difference.

Missed frames aren't numbered, so consecutive frames can be further apart than usual. [`frametime`](@ref) gives the time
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

`imcamera()` opens the first camera. To use another, give its name, such as `imcamera("FaceTime HD Camera")`. To list
the names, install VideoIO.jl and use:

```julia
import VideoIO
VideoIO.init_camera_devices()
VideoIO.CAMERA_DEVICES
```

`framerate` is the number of frames per second to ask the camera for, which is 30 by default. Cameras have only some
rates. If you ask for another, Linux and Windows can choose a rate near it. On a Mac it's an error, and FFmpeg
only accepts the highest rate of each of the camera's modes, which is often just 30. `framerate(camera)` is the rate
chosen.

```julia
camera = imcamera(; framerate=60) # If the camera has this rate
```

The rates can depend on the resolution, which is set through VideoIO.jl before opening the camera:

```julia
VideoIO.DEFAULT_CAMERA_OPTIONS["video_size"] = "640x480"
```

!!! note "Permission"
    On a Mac, the system asks for permission to use the camera for the app that Julia runs in, such as Terminal.
    Until you allow it, opening the camera waits without an error. If there's no request, or you've refused one, see
    System Settings > Privacy & Security > Camera.

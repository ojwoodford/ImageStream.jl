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

A live stream has no length and doesn't keep past frames, so it can't be indexed. Code that only iterates over frames,
or only calls `read` and `eof`, works on both types of stream.

## Choosing the camera and its settings

`imcamera()` opens the first camera. To use another, give its name, as listed by VideoIO.jl:

```julia
import VideoIO
VideoIO.get_camera_devices()
```

The resolution and frame rate are also set through VideoIO.jl, before opening the camera:

```julia
VideoIO.DEFAULT_CAMERA_OPTIONS["video_size"] = "640x480"
VideoIO.DEFAULT_CAMERA_OPTIONS["framerate"] = "30"
```

!!! note "Permission"
    On a Mac, the system asks for permission to use the camera for the app that Julia runs in, such as Terminal.

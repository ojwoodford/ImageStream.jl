# Coming from MATLAB

This package follows the `imstream` class that I wrote for MATLAB. It opens the same sources, and most code carries over:

| MATLAB | Julia |
|:-------|:------|
| `ims = imstream('input.000.png', 3)` | `ims = imstream("input.000.png"; cachelength=3)` |
| `ims(k)`, `read(ims, k)` | `ims[k]` |
| `ims.num_frames`, `numel(ims)` | `length(ims)` |
| `ims.FrameRate` | `framerate(ims)` |
| `(k - 1) / ims.FrameRate` | `frametime(ims, k)` |
| `readFrame(ims)`, `getnext(ims)` | `read(ims)` |
| `hasFrame(ims)` | `!eof(ims)` |
| `seek(ims, k); getframe(ims)` | `seek(ims, k); read(ims)` |
| `step(ims, n)` | `seek(ims, position(ims) + n)` |
| `close(ims)` | `close(ims)` |

## Differences

- **Frames are matrices of colours**, such as `Matrix{RGB{N0f8}}`, and not height × width × 3 arrays of `uint8`. Use
  `channelview` from [ImageCore.jl](https://github.com/JuliaImages/ImageCore.jl) for a view of the numbers.
- **Indexing doesn't change the position.** In MATLAB, `readFrame(ims)` after `ims(5)` gives frame 6. Here, `read(ims)`
  carries on from the last `read` or `seek`.
- **`position` is the next frame**, whereas MATLAB's `curr_frame` is the last one read.
- **Frames of a video are found exactly**, and not from the frame rate. See [Videos](@ref).
- **Wildcards sort numbers by value**, so `1.jpg`, `2.jpg` and `10.jpg` are in that order.
- **A directory** can be opened, which gives all the images in it.
- **A `gif` file is a video**, so all the frames of an animated one are read.
- **Any video format** that FFmpeg reads can be opened, and not only a list of extensions.

# ImageStream.jl

[![Documentation (stable)](https://img.shields.io/badge/docs-stable-blue.svg)](https://ojwoodford.github.io/ImageStream.jl/stable/)
[![Documentation (dev)](https://img.shields.io/badge/docs-dev-blue.svg)](https://ojwoodford.github.io/ImageStream.jl/dev/)
[![Build Status](https://github.com/ojwoodford/ImageStream.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/ojwoodford/ImageStream.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![codecov](https://codecov.io/gh/ojwoodford/ImageStream.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/ojwoodford/ImageStream.jl)

One interface to streams of images in Julia, whether they come from a video file, a sequence of image files or a live camera.

`imstream` opens a video or an image sequence as a vector of frames, which are loaded as you index them. Videos are read with [VideoIO.jl](https://github.com/JuliaIO/VideoIO.jl), and images with [ImageIO.jl](https://github.com/JuliaIO/ImageIO.jl).

## Installation

```julia
using Pkg
Pkg.add(url="https://github.com/ojwoodford/ImageStream.jl")
```

## Example

```julia
using ImageStream

ims = imstream("video.mp4")       # A video,
ims = imstream("input.000.png")   # numbered images, starting with this one,
ims = imstream("images/*.jpg")    # all the files that match,
ims = imstream("images")          # or all the images in a directory

length(ims)                       # The number of frames
frame = ims[10]                   # Any frame, as a matrix of pixels

for frame in ims                  # All the frames in order
    # ...
end

# Process triplets of consecutive frames, keeping the last 3 used in memory
ims = imstream("video.mp4"; cachelength=3)
for k in 2:length(ims)-1
    process(ims[k-1], ims[k], ims[k+1])
end

# Live frames from a camera
imcamera() do camera
    for frame in camera
        track!(tracker, frame) || break
    end
end
```

Indexing a video gives exactly the frame asked for, even if its frames are unevenly spaced or stored out of order.

## Documentation

The [documentation](https://ojwoodford.github.io/ImageStream.jl/dev/) covers:

- [opening a stream](https://ojwoodford.github.io/ImageStream.jl/dev/guide/opening/) (the sources, and pixel types);
- [reading frames](https://ojwoodford.github.io/ImageStream.jl/dev/guide/reading/) (indexing, reading in turn, and the cache);
- [videos](https://ojwoodford.github.io/ImageStream.jl/dev/guide/videos/) (how frames are found, and what it costs);
- [cameras](https://ojwoodford.github.io/ImageStream.jl/dev/guide/cameras/);
- [coming from MATLAB](https://ojwoodford.github.io/ImageStream.jl/dev/matlab/) (how this differs from the MATLAB `imstream` class);
- the [API reference](https://ojwoodford.github.io/ImageStream.jl/dev/api/).

## Licence

MIT; see [LICENSE](LICENSE).

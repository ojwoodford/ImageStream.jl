# ImageStream.jl

One interface to streams of images in Julia, whether they come from a video file, a sequence of image files or a
live camera.

[`imstream`](@ref) opens a video or an image sequence as a vector of frames. Code written for one works on the other:

```@example index
using ImageStream

ims = imstream("video.mp4")
```

```@example index
frame = ims[10] # Any frame, in any order
summary(frame)
```

```@example index
brightness(frame) = sum(p -> Float64(p.g), frame) / length(frame)

[brightness(frame) for frame in ims] == [brightness(ims[k]) for k in eachindex(ims)]
```

The same frames, stored as `input.000.png`, `input.001.png` and so on:

```@example index
imstream("input.000.png")
```

## Installation

ImageStream.jl isn't in Julia's General registry yet, so install it from its repository:

```julia
using Pkg
Pkg.add(url="https://github.com/ojwoodford/ImageStream.jl")
```

Videos are read with [VideoIO.jl](https://github.com/JuliaIO/VideoIO.jl), which uses FFmpeg, and images with
[FileIO.jl](https://github.com/JuliaIO/FileIO.jl) and [ImageIO.jl](https://github.com/JuliaIO/ImageIO.jl). These are
installed automatically.

## Features

- **Random access to videos** by frame number. The frame you get is the one you asked for, even if the video has
  B-frames or unevenly spaced frames. See [Videos](@ref).
- **Image sequences** given by the first of a set of numbered files, a wildcard, a directory or a list.
- **A cache** of the most recently used frames, for algorithms that need several at a time.
- **One type of frame**: every frame is a `Matrix` of pixels, whatever the source, converted to the pixel type you
  choose.
- **Live cameras**, with the same frames. See [Live cameras](@ref).

## Contents

- [Opening a stream](@ref): the sources that `imstream` accepts, and pixel types.
- [Reading frames](@ref): indexing, iteration, reading in turn, and the cache.
- [Videos](@ref): how frames are found, and what it costs.
- [Live cameras](@ref): live frames.
- [Coming from MATLAB](@ref): how this differs from the MATLAB `imstream` class.
- [API reference](@ref): every exported name.

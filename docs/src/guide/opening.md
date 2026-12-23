# Opening a stream

[`imstream`](@ref) chooses how to read a path from what it looks like:

| Path | Stream |
|:-----|:-------|
| `"video.mp4"` | The frames of the video. |
| `"input.000.png"` | Numbered images, from this one until a number is missing. |
| `"images/*.jpg"` | All the images whose names match. |
| `"images"` | All the images in the directory. |
| `["a.png", "b.png"]` | These images, in this order. |

A path is an image if its extension is `bmp`, `exr`, `jpeg`, `jpg`, `pbm`, `pgm`, `png`, `ppm`, `qoi`, `tif`, `tiff` or
`webp`, in upper or lower case. FFmpeg reads everything else, including `gif` files, which are treated as videos.

## Numbered images

The number is the last run of digits in the file name, so in `take2_0001_left.png` it's `0001`. It can be padded with
zeros or not: `im.98.png` is followed by `im.99.png` and `im.100.png`.

The stream starts at the image that you give, which needn't be the first:

```@example opening
using ImageStream
length(imstream("input.000.png")), length(imstream("input.020.png"))
```

## Wildcards and directories

In a file name, `*` stands for any characters. Files are sorted by name, with numbers in the names sorted by value, so
that `im2.png` comes before `im10.png`.

```@example opening
imstream("input.01*.png")
```

Files that aren't images are left out, so `"images/*"` is the same as `"images"`. A `gif` counts as an image here, and in
a list, and only its first frame is used. Given by itself, `imstream("animation.gif")` opens it as a video.

Unlike a numbered sequence, there can be gaps in the numbers.

## Pixel types

The frames of a stream all have the same type of pixels, which by default is that of the first frame. For videos, it's
usually `RGB{N0f8}`. Use the keyword `pixeltype` to convert them to another type:

```@example opening
using Colors, FixedPointNumbers
ims = imstream("video.mp4"; pixeltype=Gray{Float32})
typeof(ims[1])
```

If a sequence has images of different types, such as some in colour and some in greyscale, then reading one that differs
from the first is an error unless you give a `pixeltype`. This is so that colour or transparency isn't lost without you
knowing.

## Rotation

Phones and cameras often store a photo as it comes from the sensor, with a tag that says how to rotate or mirror it for
display. This is applied to JPEG, PNG, TIFF and WebP images, so that a portrait photo gives a portrait frame. Other
packages may not do this: `FileIO.load` gives the image as it's stored. Videos are [rotated](@ref "Rotation of videos")
too.

## Closing

Close a stream when you've finished with it, to close its file. The function form does this for you, even if there's an
error:

```@example opening
imstream("video.mp4") do ims
    length(ims)
end
```

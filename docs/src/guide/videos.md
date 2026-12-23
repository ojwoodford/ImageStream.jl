# Videos

## Finding a frame

Video files store when each frame is shown, but not its number. It's common to seek to the time
`(k - 1) / framerate`, but this can give the wrong frame if frames aren't evenly spaced, as in most videos from phones
and screen recorders.

Instead, [`imstream`](@ref) reads the time of every frame when it opens the file. This gives the exact number of frames,
and the exact time of each to seek to. It checks the time of the frame that it gets after seeking.

This reads the file but doesn't decode it. On an Apple Silicon Mac, it took about 40 ms for 20 seconds of small 1080p
video. It takes longer for a larger file.

A few files don't store usable times, such as AVI files with B-frames. For these, opening the video decodes it all to
count the frames, and going back to an earlier frame decodes from the start.

## The cost of random access

Most frames of a video are stored as changes to other frames. Decoding can only start at a *keyframe*, which there
might be one of every few seconds. So:

- Reading frames in order is fast. Each is decoded once.
- Skipping forwards decodes the frames in between, or starts from a later keyframe if there's one before the frame.
- Going backwards decodes from the last keyframe before the frame. Reading a whole video in reverse is slow.

If you go back over the same few frames, use a [cache](@ref "The cache") that holds them all.

## Colours

Most videos store luma and chroma with a limited range of levels. Frames are converted to RGB with the full range, using
the range and colour matrix that the file says it has. As FFmpeg does, this assumes a limited range and the BT.601
matrix if the file doesn't say.

## Rotation of videos

Phones often store a video as it comes from the sensor, with a note of how to rotate it for display. Frames are rotated
by this, to the nearest quarter turn, so a portrait video gives portrait frames. If a video is marked as mirrored, it
isn't corrected.

## Frame rate and times

[`framerate`](@ref) gives the video's nominal rate, in frames per second. For image sequences, it's 30 unless you set
it.

```@example videos
using ImageStream
framerate(imstream("video.mp4")), framerate(imstream("input.000.png"; framerate=25))
```

[`frametime`](@ref) gives the time of a frame, in seconds after the first. This comes from the file, so use it instead
of the frame rate if the frames might not be evenly spaced:

```@example videos
ims = imstream("video.mp4")
frametime(ims, 11) - frametime(ims, 10)
```

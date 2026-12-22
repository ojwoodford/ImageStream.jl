# Reading frames

An [`ImStream`](@ref) is an `AbstractVector` of frames, each of which is loaded when you index it. Each frame is a
`Matrix` of pixels, indexed by row then column.

```@example reading
using ImageStream
ims = imstream("video.mp4")
size(ims[1])
```

## As a vector

Functions of vectors work as usual, loading a frame at a time:

```@example reading
for frame in ims
    # Process each frame
end

every10th = view(ims, 1:10:length(ims)) # Loads nothing until it's indexed
length(every10th)
```

`ims[1:10]` and `collect(ims)` load all of the frames that they return into memory.

## In turn

A stream also has a position, which is the number of the next frame to `read`. This suits code that takes frames as it
needs them, such as a tracker:

```@example reading
seek(ims, 28)
while !eof(ims)
    k = position(ims)
    frame = read(ims)
    println("Read frame $k")
end
```

Indexing and iteration don't use or change the position.

## The cache

A stream keeps the most recently used frames, so reading them again is immediate. It keeps one by default. Set
`cachelength` to the number of frames that you need at once:

```@example reading
ims = imstream("video.mp4"; cachelength=3)
for k in 2:length(ims)-1
    previous, current, next = ims[k-1], ims[k], ims[k+1] # Decodes each frame once
end
ims[end] === ims[end]
```

!!! warning "Copy a frame before you modify it"
    As the last line shows, a stream returns the frame in its cache and not a copy. If you modify the frame, you'll get
    the modified one when you next index it. Use `copy(ims[k])` to avoid this.

## Threads

Several threads can use a stream. Only one of them at a time loads a frame, so this helps if processing a frame takes
longer than loading it. To load frames in parallel, open a stream for each thread.

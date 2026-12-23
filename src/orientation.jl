# Rotation and mirroring of images, as their files specify. Cameras often save photos as they come from the sensor, with
# a tag that says how to display them. ImageIO ignores it.

# The orientation of an image is a number from 1 to 8, as defined by TIFF and used by Exif. It's 1 if the image doesn't
# need to change, as is assumed if the file doesn't say.
orient(image::AbstractArray, _) = image
function orient(image::AbstractMatrix, orientation)
    orientation == 2 && return reverse(image; dims=2)
    orientation == 3 && return rot180(image)
    orientation == 4 && return reverse(image; dims=1)
    orientation == 5 && return permutedims(image)
    orientation == 6 && return rotr90(image)
    orientation == 7 && return rot180(permutedims(image))
    orientation == 8 && return rotl90(image)
    return image
end

# Read the orientation from an image file, without reading its pixels
function readorientation(path)
    return open(path) do io
        try
            seektiff(io) ? tifforientation(io) : 1
        catch e
            e isa EOFError ? 1 : rethrow() # The file is cut short
        end
    end
end

# Move to the start of the image's metadata, which is in the format of a TIFF file. Return false if there isn't any.
function seektiff(io)
    signature = read(io, 12)
    seekstart(io)
    startswithany(options...) = any(bytes -> first(signature, length(bytes)) == bytes, options)
    startswithany(b"II*\0", b"MM\0*") && return true
    startswithany(b"\xff\xd8\xff") && return seekjpegexif(io)
    startswithany(b"\x89PNG\r\n\x1a\n") && return seekpngexif(io)
    startswithany(b"RIFF") && signature[9:end] == b"WEBP" && return seekwebpexif(io)
    return false
end

# A JPEG file starts with segments, each a marker, then a length that includes itself
function seekjpegexif(io)
    seek(io, 2)
    while read(io, UInt8) == 0xff
        marker = read(io, UInt8)
        while marker == 0xff # Padding
            marker = read(io, UInt8)
        end
        marker == 0xda && return false # The pixels start here
        next = position(io) + ntoh(read(io, UInt16))
        marker == 0xe1 && read(io, 6) == b"Exif\0\0" && return true
        seek(io, next)
    end
    return false
end

# A PNG file is made of chunks, each the length of its data, a name, the data and a checksum
function seekpngexif(io)
    seek(io, 8)
    while !eof(io)
        len = ntoh(read(io, UInt32))
        read(io, 4) == b"eXIf" && return true
        skip(io, Int(len) + 4)
    end
    return false
end

# A WebP file is made of chunks, each a name, the length of its data, and the data, padded to an even length
function seekwebpexif(io)
    seek(io, 12)
    while !eof(io)
        name = read(io, 4)
        len = ltoh(read(io, UInt32))
        if name == b"EXIF"
            read(io, 6) == b"Exif\0\0" || skip(io, -6) # Some files have this, as in a JPEG file
            return true
        end
        skip(io, Int(len) + isodd(len))
    end
    return false
end

# Read the orientation from the first directory of a TIFF file, which starts at the current position
function tifforientation(io)
    start = position(io)
    tohost = read(io, 2) == b"II" ? ltoh : ntoh
    read(io, UInt16) # Identifies the format
    seek(io, start + tohost(read(io, UInt32)))
    for _ in 1:tohost(read(io, UInt16))
        tag, type = tohost(read(io, UInt16)), tohost(read(io, UInt16))
        read(io, UInt32) # The number of values
        value = tohost(read(io, UInt16))
        read(io, UInt16) # The rest of the entry
        tag == 0x0112 && return type == 3 && value in 1:8 ? Int(value) : 1
    end
    return 1
end

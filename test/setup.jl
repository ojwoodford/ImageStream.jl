# Test streams in which each frame identifies itself. Frame k is a grey level that depends on k, apart from its top
# left quarter, which is black. That makes a transposed or flipped frame detectable.

const HEIGHT, WIDTH = 48, 64
const NUMFRAMES = 60

level(k) = 60 + 3k # Within the range that video levels keep
function testframe(k, P=RGB{N0f8})
    frame = fill(P(Gray(reinterpret(N0f8, UInt8(level(k))))), HEIGHT, WIDTH)
    frame[1:HEIGHT÷2, 1:WIDTH÷2] .= P(Gray(0))
    return frame
end

# The number of the frame, or 0 if it isn't a test frame. Compression changes levels slightly.
function framenumber(frame)
    size(frame) == (HEIGHT, WIDTH) || return 0
    grey(y, x) = 255 * Float64(gray(Gray(frame[y, x])))
    grey(HEIGHT ÷ 4, WIDTH ÷ 4) < 10 || return 0
    k = (grey(3HEIGHT ÷ 4, 3WIDTH ÷ 4) - 60) / 3
    abs(k - round(k)) < 0.45 || return 0
    all(p -> abs(p - (60 + 3k)) < 3, (grey(HEIGHT ÷ 4, 3WIDTH ÷ 4), grey(3HEIGHT ÷ 4, WIDTH ÷ 4))) || return 0
    return round(Int, k)
end

function writeimages(names; pixeltype=RGB{N0f8})
    mkpath(dirname(first(names)))
    for (k, name) in enumerate(names)
        save(name, testframe(k, pixeltype))
    end
    return names
end

# GIFs have at most 256 colours. By default FFmpeg uses fixed ones, but this chooses them to suit the frames.
const GIF_OPTIONS = `-filter_complex "split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=none"`

ffmpeg(args) = run(`$(FFMPEG_jll.ffmpeg()) -v error -y $args`)

# Encode the test frames as a video, with the given options for FFmpeg
function writevideo(name, options)
    images = joinpath(DIR, "videoframes")
    isdir(images) || writeimages([joinpath(images, "$k.png") for k in 1:NUMFRAMES])
    path = joinpath(DIR, name)
    ffmpeg(`-framerate 25 -i $(joinpath(images, "%d.png")) $options $path`)
    return path
end

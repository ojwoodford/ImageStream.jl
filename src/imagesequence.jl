# Sequences of image files

const IMAGE_EXTENSIONS = ("bmp", "exr", "jpeg", "jpg", "pbm", "pgm", "png", "ppm", "qoi", "tif", "tiff", "webp")

struct ImageSequence
    paths::Vector{String}
    function ImageSequence(paths, description)
        isempty(paths) && throw(ArgumentError("no images found: $description"))
        return new(paths)
    end
end

fileextension(path) = lowercase(lstrip(splitext(path)[2], '.'))
isimagefile(path) = fileextension(path) in IMAGE_EXTENSIONS
# Alone, a GIF is a video, but among other files it's an image
issequenceimage(path) = isimagefile(path) || fileextension(path) == "gif"

# Order runs of digits by value, so that im2.png comes before im10.png
naturalkey(name) = [isdigit(m.match[1]) ? (0, parse(BigInt, m.match), "") : (1, big(0), String(m.match))
                    for m in eachmatch(r"[0-9]+|[^0-9]+", name)]

function matchingfiles(predicate, dir)
    names = filter!(name -> predicate(name) && isfile(joinpath(dir, name)), readdir(dir))
    return joinpath.(dir, names[sortperm(naturalkey.(names))]) # Computes each key only once, as they're slow
end

# All the images in a directory
imagesindirectory(dir) = ImageSequence(matchingfiles(issequenceimage, dir), "in directory $dir")

# All the images whose names match a pattern, in which * stands for any characters
function imagesmatching(pattern)
    dir, name = splitdir(pattern)
    '*' in dir && throw(ArgumentError("wildcards are only supported in the file name, not the directory: $pattern"))
    regex = Regex("^" * join(("\\Q$part\\E" for part in split(name, '*')), ".*") * "\$", "s")
    dir = abspath(dir)
    matches(name) = contains(name, regex) && issequenceimage(name)
    return ImageSequence(isdir(dir) ? matchingfiles(matches, dir) : String[], "matching $pattern")
end

# Consecutively numbered images, starting at the one given. The number is the last run of digits in the file name.
function numberedimages(first)
    isfile(first) || throw(ArgumentError("no such file: $first"))
    dir, name = splitdir(abspath(first))
    base, extension = splitext(name)
    m = match(r"^(.*?)([0-9]+)([^0-9]*)$"s, base)
    isnothing(m) && throw(ArgumentError(
        "no image number found in file name: $first. To open just this image, use imstream([$(repr(first))])."))
    prefix, digits, suffix = m
    path(n) = joinpath(dir, string(prefix, lpad(n, length(digits), '0'), suffix, extension))
    paths = String[]
    n = parse(BigInt, digits)
    while isfile(path(n))
        push!(paths, path(n))
        n += 1
    end
    return ImageSequence(paths, "starting at $first")
end

Base.length(images::ImageSequence) = length(images.paths)
Base.close(::ImageSequence) = nothing
frametimes(::ImageSequence) = Float64[]

# Some formats, such as pbm, load as numbers
tocolors(image::AbstractArray{<:Colorant}) = image
tocolors(image::AbstractArray) = Gray.(image)

function readframe!(images::ImageSequence, k::Int)
    path = images.paths[k]
    # ImageIO can't load these, but FFmpeg can
    fileextension(path) in ("bmp", "gif") || return orient(tocolors(FileIO.load(path)), readorientation(path))
    reader = openreader(path)
    try
        return read(reader)
    finally
        close(reader)
    end
end

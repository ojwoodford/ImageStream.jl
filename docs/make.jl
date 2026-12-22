using Documenter
using ImageStream
using Colors, FileIO, FixedPointNumbers
import VideoIO

# The examples read these files: a video, and the same frames as numbered images, of a bright square moving right
const MEDIA = mktempdir()
let frames = [[RGB{N0f8}(24 < y <= 40 && 2k < x <= 2k + 16 ? 0.9 : 0.2) for y in 1:64, x in 1:96] for k in 1:30]
    VideoIO.save(joinpath(MEDIA, "video.mp4"), frames; framerate=25)
    foreach(k -> save(joinpath(MEDIA, "input.$(lpad(k - 1, 3, '0')).png"), frames[k]), 1:30)
end

makedocs(
    sitename = "ImageStream.jl",
    modules = [ImageStream],
    checkdocs = :exports,   # every exported name must be in the API reference
    warnonly = false,
    doctest = true,
    workdir = MEDIA,
    format = Documenter.HTML(
        prettyurls = get(ENV, "CI", nothing) == "true",
        edit_link = "main",
    ),
    pages = [
        "Home" => "index.md",
        "Guide" => [
            "Opening a stream" => "guide/opening.md",
            "Reading frames" => "guide/reading.md",
            "Videos" => "guide/videos.md",
            "Live cameras" => "guide/cameras.md",
        ],
        "Coming from MATLAB" => "matlab.md",
        "API reference" => "api.md",
    ],
)

deploydocs(
    repo = "github.com/ojwoodford/ImageStream.jl.git",
    devbranch = "main",
    push_preview = true,
)

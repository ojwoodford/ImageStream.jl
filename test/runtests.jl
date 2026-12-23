using Aqua, Colors, FFMPEG_jll, FileIO, FixedPointNumbers, ImageStream, Test
import VideoIO

include("setup.jl")

@testset "ImageStream.jl" begin
    @testset "Aqua" Aqua.test_all(ImageStream)
    include("publicapi.jl")
    mktempdir() do dir
        global DIR = dir
        include("cache.jl")
        include("imagesequence.jl")
        include("orientation.jl")
        include("video.jl")
        include("imstream.jl")
        include("camera.jl")
    end
end

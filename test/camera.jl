# CI machines have no camera, so test a CameraStream on a video file. Only opening the camera itself is untested.
@testset "Camera" begin
    path = writevideo("camera.avi", `-c:v mpeg4 -q:v 2 -frames:v 5`)
    opencamera(args...) = ImageStream.CameraStream(VideoIO.openvideo(path), args...)

    camera = opencamera()
    @test eltype(camera) == Matrix{RGB{N0f8}}
    @test framerate(camera) === 25.0
    @test framenumber(@inferred(read(camera))) == 1
    @test [framenumber(frame) for frame in camera] == 2:5
    @test eof(camera)
    @test repr(camera) == "CameraStream{RGB{N0f8}}(open)"
    close(camera)
    @test !isopen(camera)
    @test_throws "closed" read(camera)
    @test isempty(collect(camera))
    @test repr(camera) == "CameraStream{RGB{N0f8}}(closed)"

    camera = opencamera(Gray{N0f8})
    @test ImageStream.withcamera(cam -> framenumber.(collect(cam)), camera) == 1:5
    @test !isopen(camera)
    @test read(opencamera(Gray{N0f8})) isa Matrix{Gray{N0f8}}

    @test_throws Exception imcamera("no such camera")
    @test_throws Exception imcamera(identity, "no such camera")
end

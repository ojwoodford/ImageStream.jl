# CI machines have no camera, so test a CameraStream on a video file. Only opening the camera itself is untested.
@testset "Camera" begin
    path = writevideo("camera.avi", `-c:v mpeg4 -q:v 2 -frames:v 5`)
    opencamera(; keywords...) = ImageStream.CameraStream(VideoIO.openvideo(path); keywords...)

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

    camera = opencamera(; pixeltype=Gray{N0f8})
    @test ImageStream.withcamera(cam -> framenumber.(collect(cam)), camera) == 1:5
    @test !isopen(camera)
    @test read(opencamera(; pixeltype=Gray{N0f8})) isa Matrix{Gray{N0f8}}

    camera = opencamera(; cachelength=3)
    @test_throws BoundsError camera[end] # Nothing's been read
    @test (firstindex(camera), lastindex(camera)) == (1, 0)
    frames = [read(camera), read(camera)]
    @test (firstindex(camera), lastindex(camera)) == (1, 2)
    @test camera[1] === frames[1] && camera[end] === frames[2]
    @test_throws BoundsError camera[3] # Not read yet
    append!(frames, camera)
    @test (firstindex(camera), lastindex(camera)) == (3, 5)
    @test all(k -> @inferred(camera[k]) === frames[k], 3:5)
    @test_throws BoundsError camera[2] # No longer in the cache
    close(camera)
    @test_throws "closed" camera[end]
    @test !any(k -> isassigned(camera.cache, k), 1:3) # The frames are freed

    camera = opencamera() # Keeps one frame
    frames = [read(camera), read(camera)]
    @test camera[end] === frames[2]
    @test_throws BoundsError camera[end-1]
    close(camera)

    # Frame 3 is missing
    gap = writevideo("gap.mkv", `-vf "select=not(eq(n\\,2))" -fps_mode passthrough -c:v ffv1 -frames:v 4`)
    camera = ImageStream.CameraStream(VideoIO.openvideo(gap); cachelength=4)
    @test_throws BoundsError frametime(camera, 1)
    @test framenumber.(collect(camera)) == [1, 2, 4, 5]
    @test [frametime(camera, k) for k in 1:4] ≈ [0, 0.04, 0.12, 0.16]
    @test_throws BoundsError frametime(camera, 5)
    close(camera)
    @test_throws "closed" frametime(camera, 4)

    # FFmpeg reads raw video with the same options as a camera
    raw = writevideo("camera.yuv", `-f rawvideo -pix_fmt rgb24 -frames:v 5`)
    format = VideoIO.libffmpeg.av_find_input_format("rawvideo")
    VideoIO.DEFAULT_CAMERA_OPTIONS["video_size"] = "$(WIDTH)x$HEIGHT"
    for (requested, rate) in (nothing => 30, 12.5 => 12.5, 60 => 60, 24//1 => 24) # The size is kept each time
        options = ImageStream.cameraoptions(requested)
        options["pixel_format"] = "rgb24"
        ImageStream.withcamera(ImageStream.CameraStream(VideoIO.opencamera(raw, format, options))) do camera
            @test framerate(camera) == rate
            @test framenumber.(collect(camera)) == 1:5
            @test @inferred(frametime(camera, 5)) ≈ 4 / rate
        end
    end
    empty!(VideoIO.DEFAULT_CAMERA_OPTIONS)

    @test_throws "cachelength must be" imcamera("no such camera"; cachelength=0)
    @test_throws "framerate must be" imcamera("no such camera"; framerate=0)
    @test_throws Exception imcamera("no such camera")
    @test_throws Exception imcamera(identity, "no such camera")
end

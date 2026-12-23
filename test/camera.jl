const PERIOD = 1 / 50

# A camera with a queue, and its own clock, which starts at another time. Frame k is ready at k periods. Reading a frame
# takes 0.1 periods.
mutable struct SimulatedCamera
    const queuelength::Int
    const slowness::Float64 # The fraction by which its clock is slow
    const framerate::Float64
    now::Float64
    queue::Vector{Int}
    numproduced::Int
    lastread::Int
end
SimulatedCamera(; queuelength=100, slowness=0, framerate=1/PERIOD) =
    SimulatedCamera(queuelength, slowness, framerate, 0.0, Int[], 0, 0)

function wait!(camera::SimulatedCamera, periods)
    camera.now += periods * PERIOD
    while (camera.numproduced + 1) * PERIOD <= camera.now
        camera.numproduced += 1
        # A full queue loses new frames
        length(camera.queue) < camera.queuelength && push!(camera.queue, camera.numproduced)
    end
end

Base.isopen(::SimulatedCamera) = true
function Base.eof(camera::SimulatedCamera)
    while isempty(camera.queue)
        wait!(camera, 0.01)
    end
    return false
end
function Base.read(camera::SimulatedCamera)
    camera.lastread = popfirst!(camera.queue)
    wait!(camera, 0.1)
    return fill(RGB{N0f8}(0, 0, 0), 2, 2)
end
VideoIO.gettime(camera::SimulatedCamera) = camera.lastread * PERIOD * (1 - camera.slowness) - 1000
VideoIO.framerate(camera::SimulatedCamera) = camera.framerate
VideoIO.out_frame_eltype(::SimulatedCamera) = RGB{N0f8}
ImageStream.clock(camera::SimulatedCamera) = camera.now

@testset "Skipping to the newest frame" begin
    # The number of the frame read after each period of work, and of the newest frame that the camera had produced
    function readafter(work; newest=true, keywords...)
        simulated = SimulatedCamera(; keywords...)
        camera = ImageStream.CameraStream(simulated; newest)
        return map(work) do periods
            wait!(simulated, periods)
            read(camera)
            (simulated.lastread, simulated.numproduced)
        end
    end

    # Reading quickly misses nothing
    @test first.(readafter(fill(0.3, 200))) == 1:200
    @test first.(readafter(fill(0.8, 200))) == 1:200
    # Even if the camera's clock gets several frames behind
    @test first.(readafter(fill(0.3, 5000); slowness=1e-3)) == 1:5000
    # Reading slowly skips frames, but is never more than one behind
    for periods in (1.7, 3.2, 10.0)
        frames = readafter([0.3; 0.3; 0.3; fill(periods, 100)])
        @test all(((k, newest),) -> newest - k <= 1, frames)
        @test issorted(first.(frames); lt=<=)
    end
    # It recovers from a pause, even if the queue filled up
    frames = readafter([fill(0.3, 10); 50; fill(0.3, 10)]; queuelength=5)
    @test all(((k, newest),) -> newest - k <= 1, frames[12:end])
    # Without skipping, frames are read in turn
    @test first.(readafter(fill(3.2, 20); newest=false)) == 1:20
end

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
    @test_throws EOFError read(camera)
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
    for rate in (30, 12.5, 60) # The size is kept each time
        options = ImageStream.cameraoptions(rate)
        options["pixel_format"] = "rgb24"
        ImageStream.withcamera(ImageStream.CameraStream(VideoIO.opencamera(raw, format, options))) do camera
            @test framerate(camera) == rate
            @test framenumber.(collect(camera)) == 1:5
            @test @inferred(frametime(camera, 5)) ≈ 4 / rate
        end
    end
    empty!(VideoIO.DEFAULT_CAMERA_OPTIONS)

    # The rate that's reported is only used if it's sensible
    @test ImageStream.camerarate(SimulatedCamera(; framerate=25), 30.0) == 25
    @test ImageStream.camerarate(SimulatedCamera(; framerate=1e6), 30.0) == 30

    @test_throws "cachelength must be" imcamera("no such camera"; cachelength=0)
    @test_throws "framerate must be" imcamera("no such camera"; framerate=0)
    @test_throws Exception imcamera("no such camera")
    @test_throws Exception imcamera(identity, "no such camera")
end

@testset "Videos" begin
    # Orders that read on, skip on within and past keyframes, and go back
    orders = (1:NUMFRAMES, NUMFRAMES:-1:1, [1, 3, 40, 41, 38, 60, 2, 59, 20, 13, 13, 26, 1])

    @testset "$name" for (name, options) in [
        # B-frames, which are stored out of order
        "h264.mp4" => `-c:v libx264 -crf 10 -g 12 -bf 2 -pix_fmt yuv420p`,
        # One keyframe, so all seeks land on the first frame
        "onekeyframe.mkv" => `-c:v libx264 -crf 10 -g 1000 -keyint_min 1000 -sc_threshold 0 -pix_fmt yuv420p`,
        "mpeg4.avi" => `-c:v mpeg4 -q:v 2 -g 10`,
        # This container has no presentation times when there are B-frames
        "notimes.avi" => `-c:v mpeg4 -q:v 2 -g 10 -bf 2`,
        "mpeg2.mpg" => `-c:v mpeg2video -q:v 2`,
        "transport.ts" => `-c:v libx264 -crf 10 -g 12 -pix_fmt yuv420p`,
        "mjpeg.mov" => `-c:v mjpeg -q:v 2`,
        "animated.gif" => GIF_OPTIONS,
    ]
        path = writevideo(name, options)
        imstream(path) do ims
            @test length(ims) == NUMFRAMES
            @test framerate(ims) == 25
            @test frametime.(Ref(ims), [1, 26, NUMFRAMES]) ≈ [0, 1, 59 / 25] atol=2e-3
            @test ims isa AbstractVector{Matrix{RGB{N0f8}}}
            for order in orders
                @test framenumber.(ims[k] for k in order) == order
            end
        end
    end

    @testset "Levels: $name" for (name, options) in [
        # Whether a video stores a limited or full range, and whether it says so, black is 0 and other levels are kept
        "limited.mp4" => `-vf scale=out_range=tv -color_range tv`,
        "full.mp4" => `-vf scale=out_range=pc -color_range pc`,
        "unmarked.avi" => `-c:v mpeg4 -q:v 2`,
    ]
        path = writevideo(name, `$options -pix_fmt yuv420p -frames:v 2`)
        frame = imstream(ims -> ims[2], path; pixeltype=Gray{Float64})
        @test 255 * gray(frame[1, 1]) ≈ 0 atol=1.5
        @test 255 * gray(frame[end, end]) ≈ level(2) atol=1.5
    end

    @testset "Colour matrix: $matrix" for matrix in ("bt709", "smpte170m", "bt2020nc")
        # Each quarter is a different colour
        colors = [RGB{N0f8}(0.8, 0.2, 0.2) RGB{N0f8}(0.2, 0.8, 0.2); RGB{N0f8}(0.2, 0.2, 0.8) RGB{N0f8}(0.8, 0.8, 0.2)]
        image = joinpath(DIR, "colors.png")
        save(image, repeat(colors; inner=(HEIGHT ÷ 2, WIDTH ÷ 2)))
        path = joinpath(DIR, "$matrix.mp4")
        ffmpeg(`-i $image -vf scale=out_color_matrix=$(matrix == "bt2020nc" ? "bt2020" : matrix):out_range=tv
                -colorspace $matrix -color_range tv -c:v libx264 -crf 5 -pix_fmt yuv420p $path`)
        frame = imstream(only, path)
        for i in 1:2, j in 1:2, channel in (red, green, blue)
            pixel = frame[(2i - 1) * HEIGHT ÷ 4, (2j - 1) * WIDTH ÷ 4]
            @test Float64(channel(pixel)) ≈ Float64(channel(colors[i, j])) atol=0.02
        end
    end

    @testset "Unevenly spaced frames" begin
        # Times are a frame apart, apart from jumps at every 7th frame and a long gap
        path = writevideo("variable.mp4", `-vf "settb=1/10000,setpts=(N+floor(N/7)*3+gt(N\\,30)*50)*0.6/25/TB"
                                           -fps_mode passthrough -enc_time_base 1:10000 -c:v libx264 -crf 10 -g 12 -bf 2 -pix_fmt yuv420p`)
        imstream(path) do ims
            @test length(ims) == NUMFRAMES
            for order in orders
                @test framenumber.(ims[k] for k in order) == order
            end
            # The times given by the filter above, which are in units of 0.6 frames
            times = [(n + 3(n ÷ 7) + 50(n > 30)) * 0.6 / 25 for n in 0:NUMFRAMES-1]
            @test frametime.(Ref(ims), 1:NUMFRAMES) ≈ times atol=1e-3
        end
        imstream(path; framerate=10) do ims
            @test frametime(ims, 11) == 1
        end
    end

    @testset "Rotated by $degrees" for degrees in (90, 180, -90, 270)
        source = writevideo("upright.mp4", `-c:v libx264 -crf 10 -pix_fmt yuv420p -frames:v 3`)
        path = joinpath(DIR, "rotated.mp4")
        ffmpeg(`-display_rotation $degrees -i $source -c copy $path`)
        image = joinpath(DIR, "rotated.png")
        ffmpeg(`-i $path -frames:v 1 $image`) # FFmpeg applies the rotation
        imstream(path) do ims
            @test ims[1] == load(image)
            @test framenumber(ImageStream.rotate(ims[3], mod(-degrees, 360))) == 3
        end
    end

    @testset "Rotation" begin
        @test ImageStream.parserotation([]) == 0
        @test ImageStream.parserotation(["", "-90"]) == 270
        @test ImageStream.parserotation(["180.00"]) == 180
    end

    @testset "Trimmed without encoding" begin
        # The file holds frames from the last keyframe, but marks those before the start as not to be shown
        source = writevideo("untrimmed.mp4", `-c:v libx264 -crf 10 -g 30 -bf 0 -pix_fmt yuv420p`)
        path = joinpath(DIR, "trimmed.mp4")
        ffmpeg(`-ss 0.4 -i $source -c copy $path`)
        imstream(path) do ims
            @test length(ims) == 50
            @test framenumber.(ims) == 11:60
            @test framenumber.(ims[k] for k in 50:-1:1) == 60:-1:11
        end
    end

    @testset "Seek that misses" begin
        # If a file's times are wrong, frames are still found, by counting
        path = joinpath(DIR, "h264.mp4")
        video = ImageStream.VideoFile(path)
        video.times .+= 0.017
        @test framenumber(ImageStream.readframe!(video, 30)) == 30
        video.times .-= 10
        @test framenumber(ImageStream.readframe!(video, 20)) == 20
        close(video)
    end

    @testset "Frame index" begin
        parse = ImageStream.parseframeindex
        @test parse(["packet,0.00,K__", "packet,0.12,___", "packet,0.04,___", "packet,0.08,K__,extra"]) ==
            ([0.0, 0.04, 0.08, 0.12], [1, 3])
        @test parse(["packet,-0.04,KD_", "packet,0.00,___"]) == ([0.0], [])
        @test parse(["packet,0.00,K__", "packet,N/A,___"]) == ([], [])
        @test parse(["packet,0.00,K__", "packet,0.00,___"]) == ([], [])
        @test parse(String[]) == ([], [])
    end

    @testset "Errors" begin
        @test_throws "no such file" imstream(joinpath(DIR, "missing.mp4"))
        path = joinpath(DIR, "invalid.mp4")
        write(path, "not a video")
        @test_throws "found no video" imstream(path)
    end
end

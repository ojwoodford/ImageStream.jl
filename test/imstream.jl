@testset "Streams" begin
    images = first(writeimages([joinpath(DIR, "stream", "$k.png") for k in 1:12]))
    video = writevideo("stream.mp4", `-c:v libx264 -crf 10 -pix_fmt yuv420p -frames:v 12`)

    @testset "$(basename(path))" for path in (images, video)
        ims = imstream(path; cachelength=3)

        # A vector
        @test size(ims) == (12,)
        @test eachindex(ims) == 1:12
        @test @inferred(ims[2]) isa Matrix{RGB{N0f8}}
        @test framenumber.(ims) == 1:12
        @test framenumber.(view(ims, 4:6)) == 4:6
        @test framenumber.(ims[[7, 2]]) == [7, 2]
        @test framenumber(ims[end]) == 12
        @test_throws BoundsError ims[0]
        @test_throws BoundsError ims[13]
        @test_throws Exception ims[1] = ims[2]

        # The cache
        a, b, c = ims[1], ims[2], ims[3]
        @test ims[1] === a && ims[2] === b && ims[3] === c
        ims[4]
        @test ims[2] === b
        @test ims[1] !== a
        @test ims[1] == a

        # The position
        @test position(ims) == 1
        @test framenumber(read(ims)) == 1
        ims[9] # Doesn't change the position
        @test framenumber(read(ims)) == 2
        @test position(ims) == 3
        @test seek(ims, 11) === ims
        numbers = Int[]
        while !eof(ims)
            push!(numbers, framenumber(read(ims)))
        end
        @test numbers == [11, 12]
        @test_throws EOFError read(ims)
        @test framenumber(read(seekstart(ims))) == 1
        @test eof(seek(ims, 13))
        @test_throws BoundsError seek(ims, 0)
        @test_throws BoundsError seek(ims, 14)
        @test position(ims) == 13

        # Several threads
        found = zeros(Int, 12)
        Threads.@threads for k in 1:12
            found[k] = framenumber(ims[k])
        end
        @test found == 1:12

        # Display, which mustn't list the frames
        text = "12-frame ImStream{RGB{N0f8}}($(repr(path)))"
        @test repr(ims) == text
        @test repr("text/plain", ims) == text

        # Closing
        ims[12]
        @test isopen(ims)
        @test isnothing(close(ims))
        @test !isopen(ims)
        @test_throws "closed" ims[6]
        @test_throws "closed" ims[12] # Even though it's in the cache
        @test_throws "closed" read(ims)
        @test_throws "closed" seek(ims, 1)
        @test !any(k -> isassigned(ims.cache.frames, k), 1:3) # The frames are freed
        @test length(ims) == 12
        @test endswith(repr(ims), ", closed)")
        close(ims) # Again has no effect
    end

    @testset "Keywords" begin
        @test framerate(imstream(images)) === 30.0
        @test framerate(imstream(images; framerate=12)) === 12.0
        @test frametime(imstream(images; framerate=12), 7) === 0.5
        @test_throws BoundsError frametime(imstream(images), 13)
        @test imstream(framerate, video; framerate=12) === 12.0
        for path in (images, video)
            @test imstream(eltype, path; pixeltype=Gray{Float32}) == Matrix{Gray{Float32}}
            @test imstream(ims -> framenumber.(ims), path; pixeltype=Gray{N0f8}) == 1:12
            @test_throws ArgumentError imstream(path; cachelength=0)
            @test_throws "framerate must be" imstream(path; framerate=-5)
            @test_throws "framerate must be" imstream(path; framerate=NaN)
        end
        @test framenumber.(imstream([images]; pixeltype=Gray{N0f8}, cachelength=2, framerate=1)) == [1]
    end

    @testset "Function form closes the stream" begin
        stream = Ref{Any}()
        @test imstream(ims -> (stream[] = ims; length(ims)), video) == 12
        @test !isopen(stream[])
        @test_throws ErrorException imstream(ims -> (stream[] = ims; error("failed")), video)
        @test !isopen(stream[])
    end
end

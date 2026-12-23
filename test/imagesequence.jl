@testset "Image sequences" begin
    numbers(ims) = framenumber.(ims)

    @testset "Numbered" begin
        # The width of the number grows past 9 and 99
        names = writeimages([joinpath(DIR, "plain", "im.$n.png") for n in 98:101])
        @test numbers(imstream(names[1])) == 1:4
        @test numbers(imstream(names[3])) == 3:4 # Starts at the image given

        names = writeimages([joinpath(DIR, "padded", "take2_$(lpad(n, 4, '0'))_left.png") for n in 0:11])
        @test numbers(imstream(names[1])) == 1:12 # The last number is the frame's

        rm(names[6])
        @test numbers(imstream(names[1])) == 1:5 # Ends at a gap
        @test cd(() -> numbers(imstream(basename(names[1]))), dirname(names[1])) == 1:5

        # Paths are absolute, so changing directory doesn't break a stream
        ims = cd(() -> imstream(basename(names[1])), dirname(names[1]))
        @test numbers(ims) == 1:5

        @test_throws "no such file" imstream(joinpath(DIR, "plain", "im.5.png"))
        @test_throws "no such file" imstream(joinpath(DIR, "plain", "image.png"))
        name = only(writeimages([joinpath(DIR, "plain", "image.png")]))
        @test_throws "no image number" imstream(name)
        @test_throws "use imstream([$(repr(name))])" imstream(name)
        @test numbers(imstream([name])) == [1]
    end

    @testset "Wildcards, directories and lists" begin
        dir = joinpath(DIR, "mixed")
        names = writeimages([joinpath(dir, "a$n.png") for n in 1:11])
        write(joinpath(dir, "notes.txt"), "not an image")
        mkdir(joinpath(dir, "a0.png")) # A directory isn't an image, whatever its name
        @test numbers(imstream(dir)) == 1:11 # Sorted by number: a2 is before a10
        @test numbers(imstream(joinpath(dir, "*.png"))) == 1:11
        @test numbers(imstream(joinpath(dir, "*"))) == 1:11 # Leaves out files that aren't images
        @test numbers(imstream(joinpath(dir, "a1*.png"))) == [1, 10, 11]
        @test isempty(ImageStream.matchingfiles(contains(r"^a.png$"), dir))
        @test_throws "no images found" imstream(joinpath(dir, "a.*")) # The dot is only a dot
        @test cd(() -> numbers(imstream("a1*")), dir) == [1, 10, 11]
        @test numbers(imstream(names[[3, 1, 3]])) == [3, 1, 3]

        @test_throws "no images found" imstream(joinpath(dir, "*.jpg"))
        @test_throws "no images found" imstream(joinpath(DIR, "missing", "*.jpg"))
        @test_throws "only supported in the file name" imstream(joinpath(DIR, "*", "a1.png"))
        @test_throws "no images found" imstream(String[])
        @test_throws "no images found" imstream(mkpath(joinpath(DIR, "empty")))
    end

    @testset "$extension files" for extension in ("png", "jpg", "tif", "ppm", "qoi", "bmp", "PNG")
        dir = joinpath(DIR, "format_$(extension)_$(isuppercase(first(extension)))") # File names may ignore case
        names = [joinpath(dir, "$k.$extension") for k in 1:2]
        if extension == "bmp" # FileIO can't save it without ImageMagick
            pngs = writeimages([joinpath(DIR, "bmpsource", "$k.png") for k in 1:2])
            mkpath(dir)
            foreach((png, name) -> ffmpeg(`-i $png $name`), pngs, names)
        elseif extension == "PNG" # FileIO can load it, but not save it
            pngs = writeimages([joinpath(DIR, "pngsource", "$k.png") for k in 1:2])
            mkpath(dir)
            foreach(cp, pngs, names)
        else
            writeimages(names)
        end
        ims = imstream(names[1])
        @test ims isa AbstractVector{Matrix{RGB{N0f8}}}
        @test numbers(ims) == 1:2
        extension == "jpg" || @test ims[2] == testframe(2)
    end

    @testset "GIF as one image of a list" begin
        png = only(writeimages([joinpath(DIR, "gif", "1.png")]))
        gif = joinpath(DIR, "gif", "1.gif")
        ffmpeg(`-i $png $GIF_OPTIONS $gif`)
        @test framenumber(only(imstream([gif]))) == 1
        @test framenumber(only(imstream(joinpath(DIR, "gif", "*.gif")))) == 1
    end

    @testset "Black and white images" begin
        path = joinpath(DIR, "binary", "1.pbm")
        mkpath(dirname(path))
        pixels = [isodd(x * y) for y in 1:HEIGHT, x in 1:WIDTH]
        save(path, pixels)
        frame = only(imstream(path))
        @test frame isa Matrix{<:Gray}
        @test frame == Gray.(pixels) || frame == Gray.(.!pixels)
    end

    @testset "Pixel types" begin
        dir = joinpath(DIR, "types")
        writeimages([joinpath(dir, "1.png")]; pixeltype=Gray{N0f16})
        save(joinpath(dir, "2.png"), testframe(2, RGB{N0f8}))
        ims = imstream(dir)
        @test eltype(ims) == Matrix{Gray{N0f16}}
        @test framenumber(ims[1]) == 1
        @test_throws "frame 2 are of type RGB{N0f8}" ims[2]

        ims = imstream(dir; pixeltype=RGB{Float32})
        @test eltype(ims) == Matrix{RGB{Float32}}
        @test numbers(ims) == 1:2

        @test_throws "two-dimensional" ImageStream.topixels(Gray{N0f8}, zeros(Gray{N0f8}, 2, 2, 2))
    end
end

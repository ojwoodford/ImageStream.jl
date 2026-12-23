@testset "Orientation of images" begin
    # Metadata in the format of a TIFF file, with a tag before the orientation
    function metadata(orientation; order=htol, type=3)
        io = IOBuffer()
        write(io, order === htol ? b"II" : b"MM", order(UInt16(42)), order(UInt32(8)), order(UInt16(2)))
        for (tag, type, value) in ((0x0100, 3, 1), (0x0112, type, orientation))
            write(io, order(UInt16(tag)), order(UInt16(type)), order(UInt32(1)), order(UInt16(value)), UInt16(0))
        end
        write(io, UInt32(0))
        return take!(io)
    end
    # Insert metadata into the files of images
    exif(data) = [b"Exif\0\0"; data]
    segment(marker, data) = [0xff; marker; reinterpret(UInt8, [hton(UInt16(length(data) + 2))]); data]
    markjpeg(file, data) = [file[1:2]; segment(0xe0, zeros(UInt8, 5)); 0xff; segment(0xe1, b"http://ns.adobe.com");
                            segment(0xe1, exif(data)); file[3:end]] # The segment before isn't Exif
    chunk(data) = [reinterpret(UInt8, [hton(UInt32(length(data)))]); b"eXIf"; data; zeros(UInt8, 4)]
    markpng(file, data) = [file[1:end-12]; chunk(data); file[end-11:end]] # Before the last chunk
    webpchunk(name, data) = [name; reinterpret(UInt8, [htol(UInt32(length(data)))]); data;
                             zeros(UInt8, isodd(length(data)))]
    webp(chunks...) = [b"RIFF\0\0\0\0WEBP"; chunks...]

    dir = mkpath(joinpath(DIR, "orientation"))
    image = [RGB{N0f8}(y / 50, x / 50, 0.2) for y in 1:24, x in 1:40]
    save(joinpath(dir, "plain.png"), image)
    save(joinpath(dir, "plain.jpg"), image)
    png, jpg = read(joinpath(dir, "plain.png")), read(joinpath(dir, "plain.jpg"))
    function orientation(bytes)
        path = joinpath(dir, "file")
        write(path, bytes)
        return ImageStream.readorientation(path)
    end

    @testset "Orientation $k" for k in 1:8
        # FFmpeg rotates images by their orientation too
        marked, expected = joinpath(dir, "marked$k.png"), joinpath(dir, "expected$k.ppm")
        write(marked, markpng(png, metadata(k)))
        ffmpeg(`-i $marked $expected`)
        frame = only(imstream([marked]))
        @test frame isa Matrix{RGB{N0f8}}
        @test frame == load(expected)
        @test size(frame) == (k < 5 ? (24, 40) : (40, 24))
        @test (frame == image) == (k == 1)
    end
    path = joinpath(dir, "marked.jpg")
    write(path, markjpeg(jpg, metadata(6)))
    @test only(imstream([path])) == rotr90(load(joinpath(dir, "plain.jpg")))

    @testset "Finding the tag" begin
        for order in (htol, hton)
            data = metadata(8; order)
            @test orientation(data) == 8 # A TIFF file
            @test orientation(markjpeg(jpg, data)) == 8
            @test orientation(markpng(png, data)) == 8
            @test orientation(webp(webpchunk(b"VP8 ", zeros(UInt8, 3)), webpchunk(b"EXIF", data))) == 8
            @test orientation(webp(webpchunk(b"EXIF", exif(data)))) == 8
        end
    end

    @testset "No usable tag" begin
        @test orientation(jpg) == 1
        @test orientation(png) == 1
        @test orientation(webp(webpchunk(b"VP8 ", zeros(UInt8, 4)))) == 1
        @test orientation(b"P6 1 1 255 abc") == 1
        @test orientation(UInt8[]) == 1
        @test orientation(metadata(0)) == 1
        @test orientation(metadata(9)) == 1
        @test orientation(metadata(6; type=4)) == 1
        @test orientation(metadata(6)[1:22]) == 1 # Cut short
        @test orientation([jpg[1:2]; segment(0xe0, zeros(UInt8, 5)); 0x00]) == 1 # Not a segment
        @test orientation([0xff, 0xd8, 0xff, 0xda, 0x00]) == 1
        @test orientation([metadata(6)[1:8]; 0x00; 0x00]) == 1 # No tags
    end

    @test ImageStream.orient(zeros(2, 2, 2), 6) == zeros(2, 2, 2) # Not an image, which is an error later
end

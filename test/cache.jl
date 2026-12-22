@testset "Frame cache" begin
    loads = Int[]
    cache = ImageStream.FrameCache{String}(2)
    get(k) = ImageStream.getframe!(() -> (push!(loads, k); "frame $k"), cache, k)
    @test get(1) == "frame 1"
    @test get(1) == "frame 1"
    @test loads == [1]
    get(2)
    get(1)
    @test loads == [1, 2]
    get(3) # Replaces 2, which is the least recently used
    get(1)
    @test loads == [1, 2, 3]
    get(2)
    @test loads == [1, 2, 3, 2]

    # A failed load leaves the cache as it was
    @test_throws ErrorException ImageStream.getframe!(() -> error("failed"), cache, 9)
    get(1)
    get(2)
    @test loads == [1, 2, 3, 2]

    @test_throws ArgumentError ImageStream.FrameCache{String}(0)
end

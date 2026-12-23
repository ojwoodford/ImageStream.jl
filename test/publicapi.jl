# The public API is exactly what is exported, and every exported name is documented. Adding or
# dropping an export is a change to this list.
const PUBLIC_API = sort([
    :CameraStream,
    :ImStream,
    :ImageStream,
    :framerate,
    :frametime,
    :imcamera,
    :imstream,
])

@testset "Public API" begin
    @test sort(names(ImageStream)) == PUBLIC_API
    # (Base.Docs.hasdoc is not in Julia 1.10, so look the binding up in the module's docstrings)
    docs = Base.Docs.meta(ImageStream)
    @testset "$name has a docstring" for name in PUBLIC_API
        @test haskey(docs, Base.Docs.Binding(ImageStream, name))
    end
end

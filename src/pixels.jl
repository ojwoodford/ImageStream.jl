# Conversion of the arrays returned by the image and video readers to Matrix{P}

# VideoIO returns a transposed view of FFmpeg's row-major frame. Frames are returned as column-major matrices, so
# that the layout doesn't depend on the source.
topixels(::Type{P}, frame::PermutedDimsArray{<:Any,2,(2, 1)}) where {P} =
    permutedims!(Matrix{P}(undef, size(frame)), parent(frame), (2, 1)) # Faster than Matrix{P}(frame)
topixels(::Type{P}, frame::Matrix{P}) where {P} = frame
topixels(::Type{P}, frame::AbstractMatrix) where {P} = Matrix{P}(frame)
topixels(::Type, frame::AbstractArray) =
    throw(ArgumentError("expected a two-dimensional image, but got one of size $(size(frame))"))

# A cache of the most recently used frames

struct FrameCache{F}
    indices::Vector{Int}  # The frame in each slot, or 0 if empty
    lastused::Vector{Int} # The value of the counter when each slot was last used
    frames::Vector{F}
    counter::Base.RefValue{Int}
end

function FrameCache{F}(len::Integer) where {F}
    checkcachelength(len)
    return FrameCache{F}(zeros(Int, len), zeros(Int, len), Vector{F}(undef, len), Ref(0))
end

checkcachelength(len) = len >= 1 || throw(ArgumentError("cachelength must be at least 1, but is $len"))

# Return frame k, calling load() for it if it isn't in the cache
function getframe!(load, cache::FrameCache, k::Int)
    slot = findfirst(==(k), cache.indices)
    if isnothing(slot)
        frame = load() # If this throws, the cache is unchanged
        slot = argmin(cache.lastused)
        cache.frames[slot] = frame
        cache.indices[slot] = k
    end
    cache.lastused[slot] = (cache.counter[] += 1)
    return cache.frames[slot]
end

# Release the frames
function Base.empty!(cache::FrameCache)
    fill!(cache.indices, 0)
    fill!(cache.lastused, 0)
    len = length(cache.frames)
    resize!(empty!(cache.frames), len)
    return cache
end

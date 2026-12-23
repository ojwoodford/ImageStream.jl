# Show live frames from a camera in a window. To run it, from the directory of this package:
#     julia --project=examples -e 'using Pkg; Pkg.instantiate()'
#     julia --project=examples examples/showcamera.jl
using ImageStream, MiniFB

"""
    showcamera([device]; framerate=30)

Show live frames from a camera, flipped like a mirror, until the window is closed. The arguments are those of
`imcamera`.
"""
showcamera(device=nothing; framerate=30) = imcamera(showframes, device; framerate)

function showframes(camera)
    height, width = size(read(camera))
    pixels = Matrix{UInt32}(undef, width, height) # MiniFB's pixels are in rows
    window = mfb_open("Camera", width, height)
    for frame in camera # Skips frames if displaying them is slower than the camera
        mirrored = reverse(frame; dims=2)
        permutedims!(pixels, mfb_rgb.(mirrored), (2, 1))
        mfb_update(window, pixels) == MiniFB.STATE_OK || return # The window was closed
    end
    mfb_close(window) # The camera stopped
end

if abspath(PROGRAM_FILE) == @__FILE__
    showcamera()
end

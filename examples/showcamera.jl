# Show live frames from a camera in a window. To run it, from the directory of this package:
#     julia --project=examples -e 'using Pkg; Pkg.instantiate()'
#     julia --project=examples examples/showcamera.jl
using GLMakie, ImageStream

"""
    showcamera([device]; framerate=30)

Show live frames from a camera, until its window is closed. The arguments are those of `imcamera`.
"""
showcamera(device=nothing; framerate=30) = imcamera(showframes, device; framerate)

function showframes(camera)
    image = Observable(formakie(read(camera)))
    figure = Figure(; size=size(image[]), figure_padding=0)
    axis = GLMakie.Axis(figure[1, 1]; aspect=DataAspect())
    hidedecorations!(axis)
    hidespines!(axis)
    image!(axis, image)
    GLMakie.activate!(; inline=false) # In a window, even in an editor with a plot pane
    screen = display(figure)
    for frame in camera # Skips frames if displaying them is slower than the camera
        isopen(screen) || break
        image[] = formakie(frame) # Updates the display
        yield() # Let the window respond, in case the next frame is ready already
    end
end

# Makie's first dimension is x, from left to right, and its second is y, from bottom to top
formakie(frame) = rotr90(frame)

if abspath(PROGRAM_FILE) == @__FILE__
    showcamera()
end

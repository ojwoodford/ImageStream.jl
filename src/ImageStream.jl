"""
ImageStream.jl reads video files, sequences of image files and live cameras through one interface.

- [`imstream`](@ref) opens a video or an image sequence as an [`ImStream`](@ref), a vector of frames.
- [`imcamera`](@ref) opens a camera as a [`CameraStream`](@ref), an iterator over live frames.
"""
module ImageStream

using Colors: Colorant, Gray # Colors has the conversions between colour types, which ColorTypes lacks
import FFMPEG_jll
import FileIO
import ImageIO # The backend FileIO uses to load images. Importing it here means that users needn't install it.
import VideoIO

export imstream, ImStream, imcamera, CameraStream, framerate, frametime

include("pixels.jl")
include("cache.jl")
include("orientation.jl")
include("imagesequence.jl")
include("video.jl")
include("imstream.jl")
include("camera.jl")

end

-- Old dgsImageGetImage / dgs3DImageGetImage return false when there is no image; DGS4's getImage method returns nil.
local image = dgsCreateImage(10, 10, 20, 20, false, false)
note("image none", dgsImageGetImage(image))
local image3d = dgsCreate3DImage(0, 0, 4, false)
note("3dimage none", dgs3DImageGetImage(image3d))

local texture = dxCreateTexture(8, 8)
local image2 = dgsCreateImage(10, 10, 20, 20, texture, false)
note("image set", dgsImageGetImage(image2) == texture)
local image3d2 = dgsCreate3DImage(1, 0, 4, texture)
note("3dimage set", dgs3DImageGetImage(image3d2) == texture)
note("errors", tostring(Sim.errors or 0))

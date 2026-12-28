--[[
================================================================================
DGS4 3D image: an image at a point in the world, always facing the screen, smaller when farther
================================================================================

At 50 meters from the camera it is the pixel size written in imageSize; when fixImageSize is true it is the same size regardless of distance. Without an image it is a solid color square.
Changing images and drawing only part (UV) use the same code as 2D images.
]]
dgsNeed("dgsElement3D")
dgsNeed("dgsImage")

class "dgs3DImage" { extends = { dgsElement3D },
    dgs3DImage = function(self, x, y, z, image, color, w, h, maxDistance)
        dgsElement3D.dgsElement3D(self, "dgs-3dimage", x, y, z, maxDistance)
        local dt = self.dt
        dt.color = color or 0xFFFFFFFF
        dt.imageSize, dt.fixImageSize = { w or 1, h or 1 }, false
        dt.UVPos, dt.UVSize = {}, {}
        dt.rotationCenter = { 0, 0, false }
        if image then self:setImage(image) end
        return self
    end,

    destroy = function(self)
        if isElement(self.dt.ownImage) then destroyElement(self.dt.ownImage) end
        return dgsElement3D.destroy(self)
    end,

    setSize = function(self, w, h) self.dt.imageSize = { w, h } return true end,
    getSize = function(self) return self.dt.imageSize[1], self.dt.imageSize[2] end,

    drawScreen = function(self, distance, alpha)
        local x, y = self:screenPlace()
        if not x then return end
        local dt = self.dt
        local near = 50 / (dt.fixImageSize and 50 or distance)
        local w, h = dt.imageSize[1] * near, dt.imageSize[2] * near
        x, y = x - w / 2, y - h / 2
        self:paintImage(x, y, w, h, alpha, near)
        if dt.outline then dgsDrawOutline(dt.outline, x, y, w, h, alpha, near / 2) end
    end,
}
for _, name in ipairs({ "setImage", "getImage", "getNativeSize", "setUVPosition", "setUVSize", "getUVPosition", "getUVSize", "_uv", "paintImage" }) do
    dgs3DImage[name] = dgsImage[name]
end

dgsRegisterProperties("dgs-3dimage", dgsMergeProperties(
    dgsPlainProperties("none", "imageSize", "fixImageSize", "UVPos", "UVSize", "shadow", "rotation", "rotationCenter"), {
        image = { onSet = function(instance, image) instance:setImage(image) end, onGet = function(instance) return instance.dt.image end, dirty = false },
    }))

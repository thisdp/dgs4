--[[
================================================================================
DGS4 3D 图片：世界里某个点上的图片，始终正对屏幕，越远越小
================================================================================

离镜头 50 米时是 imageSize 写的像素大小；fixImageSize 为 true 时远近一样大。不设图片就是纯色方块。
换图、只画一部分（UV）和 2D 图片用同一套代码。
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

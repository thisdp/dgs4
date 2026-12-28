--[[
================================================================================
DGS4 image
================================================================================

image can be a texture, canvas, svg, shader, DGS draw plugin, or a region like {texture, u, v, width, height}; unset means a solid color square.
UVPos / UVSize draw only part of the image; the third item true means ratios.
]]

class "dgsImage" { extends = { dgsElement2D },
    dgsImage = function(self, parent, x, y, w, h, image, color)
        dgsElement2D.dgsElement2D(self, "dgs-image")
        self:useStyle("image")
        local dt = self.dt
        dt.color = color or 0xFFFFFFFF
        dt.rotationCenter = { 0, 0, false }
        dt.UVPos, dt.UVSize = {}, {}
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 100, h or 100)
        self:setParent(parent)
        if image then self:setImage(image) end
        return self
    end,

    destroy = function(self)
        if isElement(self.dt.ownImage) then destroyElement(self.dt.ownImage) end
        return dgsElement2D.destroy(self)
    end,

    -- When given a path, read the image itself and release it when the image changes or is destroyed
    setImage = function(self, image)
        local dt = self.dt
        local own
        if type(image) == "string" then
            local caller = sourceResource
            local path = image:find(":") and image or caller and caller ~= resource and ":" .. getResourceName(caller) .. "/" .. image or image
            own = dxCreateTexture(path)
            if not own then return false end
            image = own
        end
        if isElement(dt.ownImage) and dt.ownImage ~= image then destroyElement(dt.ownImage) end
        dt.ownImage = own
        dt.image = image or nil
        self:markPaint()
        return true
    end,
    getImage = function(self) return self.dt.image end,

    getNativeSize = function(self)
        local image = self.dt.image
        if not isElement(image) or getElementType(image) == "shader" then return false end
        return dxGetMaterialSize(image)
    end,

    setUVPosition = function(self, x, y, relative) return dgsSetProperty(self, "UVPos", { x, y, relative }) end,
    setUVSize = function(self, w, h, relative) return dgsSetProperty(self, "UVSize", { w, h, relative }) end,

    -- Get by pixels or by ratio
    _uv = function(self, value, default, relative)
        local w, h = self:getNativeSize()
        if not w then return false end
        local u, v, isRelative = value[1] or default, value[2] or default, value[1] == nil or value[3]
        if isRelative and not relative then return u * w, v * h end
        if relative and not isRelative then return u / w, v / h end
        return u, v
    end,
    getUVPosition = function(self, relative) return self:_uv(self.dt.UVPos, 0, relative) end,
    getUVSize = function(self, relative) return self:_uv(self.dt.UVSize, 1, relative) end,

    setShadow = function(self, x, y, color, outline)
        self.dt.shadow = x and { x, y or 0, color or 0xFF000000, outline } or nil
        self:markPaint()
        return true
    end,
    getShadow = function(self) return self.dt.shadow end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h = c.position.x, c.position.y, c.size.w, c.size.h
        self:paintImage(x, y, w, h, c.alpha, 1)
        if dt.outline then dgsDrawOutline(dt.outline, x, y, w, h, c.alpha, 1, dt.postGUI) end
    end,

    -- Draw inside the given box (3D images too). scale is the factor by which the shadow scales
    paintImage = function(self, x, y, w, h, alpha, scale)
        local dt = self.dt
        local color = applyColorAlpha(dt.color or 0xFFFFFFFF, alpha)
        local image, rot = dt.image, dt.rotation or 0
        local ox, oy = 0, 0
        if rot ~= 0 then ox, oy = self:getRotationOffset(w, h) end
        if image == nil or type(image) == "userdata" and not isElement(image) then
            return dgsDrawFill(nil, x, y, w, h, color, dt.postGUI, rot, ox, oy)
        end
        local u, v, us, vs
        local pos = dt.UVPos
        if pos[1] and pos[2] and isElement(image) then
            local mw, mh = w, h
            if getElementType(image) ~= "shader" then mw, mh = dxGetMaterialSize(image) end
            local size = dt.UVSize
            u, v = pos[3] and pos[1] * mw or pos[1], pos[3] and pos[2] * mh or pos[2]
            us, vs = size[1] or 1, size[2] or 1
            if size[3] ~= false then us, vs = us * mw, vs * mh end
        end
        local function paint(px, py, tint)
            if u then dgsDrawImageSection(px, py, w, h, u, v, us, vs, image, rot, ox, oy, tint, dt.postGUI)
            else dgsDrawFill(image, px, py, w, h, tint, dt.postGUI, rot, ox, oy) end
        end
        local shadow = dt.shadow
        if shadow and shadow[1] and shadow[2] and shadow[3] then
            local tint = applyColorAlpha(shadow[3], alpha)
            local sx, sy = shadow[1] * scale, shadow[2] * scale
            paint(x + sx, y + sy, tint)
            if shadow[4] then
                paint(x - sx, y + sy, tint)
                paint(x - sx, y - sy, tint)
                paint(x + sx, y - sy, tint)
            end
        end
        paint(x, y, color)
    end,
}

dgsRegisterProperties("dgs-image", dgsMergeProperties(dgsPlainProperties("paint", "UVPos", "UVSize", "shadow", "color", "outline"), {
    -- DGS3's image data defaults shadow to an empty table (no shadow); DGS4 uses nil and fills it back on read
    shadow = { plain = "paint", default = function() return {} end },
    image = {
        onSet = function(instance, image) instance:setImage(image) end,
        onGet = function(instance) return instance.dt.image end, dirty = false,
    },
}))

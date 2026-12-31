--[[
================================================================================
DGS4 click area
================================================================================

An invisible area that only receives the mouse, with a custom shape:
  local area = dgsDetectArea(parent, x, y, width, height)
  area:setFunction("circle")                                    built-in: "default" the whole rectangle, "circle" a circle
  area:setFunction("return mxRlt + myRlt < 1")                  a piece of Lua, with mxRlt, myRlt (0~1), mx, my, x, y, w, h
  area:setFunction(tex)                                         bright places (grey level above 128) are clickable

It can also be a shape for other elements: dgsSetProperty(button, "dgsCollider", area). Omit the position when used only as a shape: dgsDetectArea().
setDebugModeEnabled(true) draws the clickable area, turning red when the mouse points at it.
]]

local floor, max, min = math.floor, math.max, math.min

local BUILT_IN = {
    default = "return true",
    circle = "return (mxRlt - 0.5) ^ 2 + (myRlt - 0.5) ^ 2 < 0.25",
}
local HEAD = "local mxRlt, myRlt, mx, my, x, y, w, h = ...\n"
local PREVIEW = 128             -- Maximum size of the image drawn for inspection

class "dgsDetectArea" { extends = { dgsElement2D },
    dgsDetectArea = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-detectarea")
        local dt = self.dt
        dt.shapeOnly = x == nil
        dt.debugMode, dt.debugModeAlpha = false, 128
        self:setPosition(x or 0, y or 0)
        self:setSize(x and (w or 100) or 0, x and (h or 100) or 0)
        self:setFunction("default")
        self:setParent(parent)
        return self
    end,

    destroy = function(self)
        self:dropPreview()
        return dgsElement2D.destroy(self)
    end,

    setFunction = function(self, shape)
        local dt, kind = self.dt, type(shape)
        local check = shape
        if kind == "string" then
            local problem
            check, problem = loadstring(HEAD .. (BUILT_IN[shape] or shape))
            if not check then error(dgsGenAsrt(shape, "dgsDetectAreaSetFunction", 2, nil, nil, nil, "Failed to load function: " .. tostring(problem)), 3) end
        elseif kind ~= "function" then
            check = isElement(shape) and dxGetTexturePixels(shape)
            if not check then error(dgsGenAsrt(shape, "dgsDetectAreaSetFunction", 2, "string/texture"), 3) end
        end
        dt.checkFunction, dt.checkFunctionImage = check, kind == "userdata" and shape or nil
        if kind == "userdata" then dt.checkW, dt.checkH = dxGetPixelsSize(check) end
        self:dropPreview()
        self:markPaint()
        gHoverStale = true          -- The mouse did not move but the shape changed: re-check what is pointed at
        return true
    end,

    -- Whether (x, y) is inside the shape; the shape fills a w×h block starting at (left, top)
    contains = function(self, x, y, left, top, w, h)
        local rx, ry = (x - left) / w, (y - top) / h
        if not (rx > 0 and ry > 0 and rx <= 1 and ry <= 1) then return false end
        local dt = self.dt
        local check = dt.checkFunction
        if type(check) == "function" then return check(rx, ry, x, y, left, top, w, h) and true or false end
        local r, g, b = dxGetPixelColor(check, max(0, floor(rx * dt.checkW - 1)), max(0, floor(ry * dt.checkH - 1)))
        return r and r + g + b >= 384 or false
    end,
    isHit = function(self, x, y)
        if self.dt.shapeOnly then return false end
        local cache = self.dt.cache
        return self:contains(x, y, cache.position.x, cache.position.y, cache.size.w, cache.size.h)
    end,

    -- ---------- Draw for inspection ----------

    setDebugModeEnabled = function(self, enabled, alpha)
        local dt = self.dt
        dt.debugMode, dt.debugModeAlpha = enabled and true or false, alpha or dt.debugModeAlpha
        if not enabled then self:dropPreview() end
        self:markPaint()
        for _, element in pairs(gElements) do
            if element.dt.dgsCollider == dt.element then element:markPaint() end
        end
        return true
    end,
    getDebugModeEnabled = function(self) return self.dt.debugMode end,

    dropPreview = function(self)
        if isElement(self.dt.debugTexture) then destroyElement(self.dt.debugTexture) end
        self.dt.debugTexture = nil
    end,
    -- Asking point by point is too slow; the image is at most 128 pixels wide and stretched when drawn
    getPreview = function(self, w, h)
        local dt = self.dt
        local k = min(1, PREVIEW / max(w, h, 1))
        local tw, th = max(1, floor(w * k)), max(1, floor(h * k))
        if isElement(dt.debugTexture) and dt.previewW == tw and dt.previewH == th then return dt.debugTexture end
        self:dropPreview()
        local texture = dxCreateTexture(tw, th)
        if not texture then return end
        local pixels = dxGetTexturePixels(texture)
        for i = 0, tw - 1 do
            for j = 0, th - 1 do
                local v = self:contains((i + 1) / tw * w, (j + 1) / th * h, 0, 0, w, h) and 255 or 0
                dxSetPixelColor(pixels, i, j, v, v, v, v)
            end
        end
        dxSetTexturePixels(texture, pixels)
        dt.debugTexture, dt.previewW, dt.previewH = texture, tw, th
        return texture
    end,
    -- Draw it above the element using this shape
    drawPreview = function(self, element)
        local cache = element.dt.cache
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local texture = w > 0 and h > 0 and self:getPreview(w, h)
        if not texture then return end
        local tint = gElementState.hovered == element and 0xFF0000 or element == self and 0xFFFFFF or 0
        dgsDrawFill(texture, x, y, w, h, applyColorAlpha((element == self and 255 or self.dt.debugModeAlpha) * 0x1000000 + tint, cache.alpha), element.dt.postGUI)
    end,

    render = function(self)
        if self.dt.debugMode and not self.dt.shapeOnly then self:drawPreview(self) end
    end,
}

dgsRegisterProperties("dgs-detectarea", {
    checkFunctionImage = { onSet = function(self, image) self:setFunction(image or "default") end, onGet = function(self) return self.dt.checkFunctionImage end, dirty = false },
    debugMode = { onSet = function(self, on) self:setDebugModeEnabled(on) end, onGet = function(self) return self.dt.debugMode end, dirty = false },
    debugModeAlpha = { plain = "paint" },
})

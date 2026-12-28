--[[
================================================================================
DGS4 effect view: contents are drawn onto a canvas first, then a shader is applied to the whole
================================================================================

  local view = dgsEffectView(parent, x, y, width, height)
  view:setEffect(shader)            the canvas is placed in the shader's sourceTexture; see EffectView in dgs3 for shader usage

Without a shader it is one whole: when changing opacity, overlapping parts inside do not show through each other.
The canvas is not redrawn when its content is unchanged; the shader's own parameters (time, intensity) can change anytime without affecting the canvas.

The scale pane also inherits from here, sharing the canvas and coordinate conversion parts.
]]

local max, floor = math.max, math.floor

class "dgsEffectView" { extends = { dgsElement2D },
    dgsEffectView = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-effectview")
        self:initCanvas()
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 200, h or 200)
        self:setParent(parent)
        return self
    end,

    initCanvas = function(self)
        local dt = self.dt
        dt.ownsChildren = true
        dt.cache.inner = { exactX = 0, exactY = 0, alpha = 1 }      -- Children compute from here downward
        self.stale, self.redraw, self.lastShown = true, true, 0
        gCanvases[#gCanvases + 1] = self
    end,

    destroy = function(self)
        local index = table.find(gCanvases, self)
        if index then table.remove(gCanvases, index) end
        dgsReleaseCanvas(self)
        return dgsElement2D.destroy(self)
    end,

    -- ==================== Layout ====================

    getResolution = function(self)
        local cache = self.dt.cache
        return max(1, floor(cache.exactW or 1)), max(1, floor(cache.exactH or 1))
    end,

    -- Called after laying itself out. Returns whether the contents need to be recomputed
    updateInner = function(self, innerAlpha)
        local cache = self.dt.cache
        local inner = cache.inner
        local faded = inner.alpha ~= innerAlpha
        inner.exactW, inner.exactH, inner.enabled, inner.visible, inner.alpha = cache.exactW, cache.exactH, cache.enabled, cache.visible, innerAlpha
        if isElement(self.canvas) then
            local w, h = dxGetMaterialSize(self.canvas)
            local resX, resY = self:getResolution()
            if w ~= resX or h ~= resY then dgsReleaseCanvas(self) end
        end
        return faded
    end,

    update = function(self)
        dgsMarkElementPaint(self)
        local changed, onlyMoved = self:layout()
        -- Other people's shaders may not honor the draw color: with a shader, alpha is applied to the content inside
        local faded = self:updateInner(self:getShader() and self.dt.cache.alpha or 1)
        self:updateChildren(changed and not onlyMoved or faded)
    end,

    -- ==================== Coordinates ====================

    -- Pane coordinates → canvas coordinates. Returns nil for invisible areas; with anywhere it converts anyway (dragging can go outside)
    canvasPoint = function(self, x, y, anywhere)
        local cache = self.dt.cache
        x, y = x - cache.position.x, y - cache.position.y
        if not anywhere and (x < 0 or y < 0 or x >= cache.size.w or y >= cache.size.h) then return end
        return x, y
    end,
    -- Screen coordinates → canvas coordinates
    toCanvas = function(self, x, y)
        local outer = dgsFindSurface(self)
        if outer then
            x, y = outer:toCanvas(x, y)
            if not x then return end
        end
        return self:canvasPoint(x, y, true)
    end,
    fromCanvas = function(self, x, y)
        local position = self.dt.cache.position
        return position.x + x, position.y + y
    end,

    -- ==================== Shader ====================

    -- shader, or { shader, rotation X, Y, Z, … } (followed by dxSetShaderTransform arguments); omit to remove
    setEffect = function(self, effect)
        if effect then
            local shader = type(effect) == "table" and effect[1] or effect
            if not isElement(shader) or getElementType(shader) ~= "shader" then return false end
        end
        self.dt.filter = effect or false
        self:applyFilter()
        self:markDirty()
        return true
    end,
    setEffectShader = function(self, shader) return self:setEffect(shader) end,
    getEffect = function(self) return self.dt.filter or false end,

    getShader = function(self)
        local filter = self.dt.filter
        local shader = type(filter) == "table" and filter[1] or filter
        return shader and isElement(shader) and shader or nil
    end,

    applyFilter = function(self)
        local shader = self:getShader()
        if not shader or not isElement(self.canvas) then return end
        dgsSetShaderValueNow(shader, "sourceTexture", self.canvas)
        dgsSetShaderValueNow(shader, "textureLoad", true)
        if type(self.dt.filter) == "table" then dxSetShaderTransform(shader, unpack(self.dt.filter, 2, 11)) end
    end,

    -- ==================== Canvas ====================

    prepare = function(self) dgsPrepareCanvas(self, self:getResolution()) end,
    refresh = function(self)
        if not self.list then return false end
        local w, h = self:getResolution()
        return dgsRefreshCanvas(self, w, h, "border", self.drawBackground and self:drawBackground(w, h))
    end,
    onCanvasCreated = function(self) self:markPaint() self:applyFilter() end,

    render = function(self)
        local dt, canvas = self.dt, self.canvas
        if not isElement(canvas) then return end        -- The first frame is not built yet; it will draw again when built
        local position = dt.cache.position
        local w, h = self:getResolution()
        local shader = self:getShader()
        local a = shader and 255 or floor(255 * dt.cache.alpha + 0.5)
        dxSetBlendMode("add")           -- Colors in the canvas already have alpha multiplied in
        dxDrawImage(position.x, position.y, w, h, shader or canvas, 0, 0, 0, tocolor(a, a, a, a), dt.postGUI)
        dxSetBlendMode("blend")
    end,
}

dgsRegisterProperties("dgs-effectview", {
    effect = { dirty = false, onGet = function(self) return self:getEffect() end, onSet = function(self, value) self:setEffect(value) end },
    mainRT = { readOnly = true, onGet = function(self) return self.canvas or false end },
})

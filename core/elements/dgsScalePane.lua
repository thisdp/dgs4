--[[
================================================================================
DGS4 scale pane: contents can be zoomed as a whole, scrolled and dragged (maps, large images, relationship graphs)
================================================================================

  local pane = dgsScalePane(parent, x, y, width, height, canvasWidth, canvasHeight)      canvas defaults to the pane's size
  pane:setScale(2)                                                 zoom to 2x

Controls: wheel scrolls up/down, Left Alt + wheel zooms (the point under the mouse stays put), middle button drags.
Children are drawn on its own canvas in canvas pixels; ratios are computed against the pane's on-screen size, as in dgs3.
Scrolling and zooming only swap one texture; the canvas is not redrawn, only when its content changes.
]]
dgsNeed("dgsScrollPane")
dgsNeed("dgsEffectView")

local max, min, floor = math.max, math.min, math.floor

class "dgsScalePane" { extends = { dgsEffectView, dgsScrollPane },
    dgsScalePane = function(self, parent, x, y, w, h, resX, resY)
        self:initScrollArea("dgs-scalepane", "scalepane")
        local dt = self.dt
        self:initCanvas()
        dt.resolution = resX and resY and { resX, resY } or false
        dt.scale, dt.minScale, dt.maxScale = { 1, 1 }, { 0.1, 0.1 }, { 32, 32 }
        dt.scaleMultipler, dt.scalable = 0.2, true
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 200, h or 200)
        self:setParent(parent)
        return self
    end,

    destroy = dgsEffectView.destroy,

    -- ==================== Layout ====================

    onChildLayout = function() end,         -- How far it can scroll depends only on the canvas size; what happens inside does not affect it

    getResolution = function(self)
        local resolution = self.dt.resolution
        if resolution then return resolution[1], resolution[2] end
        return max(1, floor(self.dt.cache.exactW or 1)), max(1, floor(self.dt.cache.exactH or 1))
    end,
    setResolution = function(self, w, h)
        self.dt.resolution = w and { w, h } or false
        dgsReleaseCanvas(self)
        self:markDirty()
        return true
    end,

    getContentSize = function(self)
        local w, h = self:getResolution()
        return w * self.dt.scale[1], h * self.dt.scale[2], 0, 0
    end,
    setRoom = function(self, maxX, maxY) self.dt.maxX, self.dt.maxY = maxX, maxY end,

    moveChildren = function(self, dx, dy) dgsElement2D.moveChildren(self, dx, dy, false, true) end,

    update = function(self)
        local dt = self.dt
        local cache = dt.cache
        local x, y = cache.exactX, cache.exactY
        dgsMarkElementPaint(self)
        local changed, onlyMoved = self:layout()
        if onlyMoved and x then
            self:moveChildren(cache.exactX - x, cache.exactY - y)
            changed = false
        end
        self:updateInner(1)
        self:configure()
        if not gLiveElements[self] then dt.horizontalMoveOffset, dt.verticalMoveOffset = self:targetOffset() end
        self:applyOffset()
        self:updateChildren(changed)
    end,

    -- Where the visible area's top-left is on the canvas. horizontal/verticalMoveOffset are screen pixels
    applyOffset = function(self)
        local dt = self.dt
        self.viewX, self.viewY = -dt.horizontalMoveOffset / dt.scale[1], -dt.verticalMoveOffset / dt.scale[2]
        gHoverStale = true
        self:markPaint()
    end,

    -- Where content starts being drawn in the pane (scrollbars can be on the left/top)
    getViewOrigin = function(self)
        local dt = self.dt
        local position, thick = dt.cache.position, dt.scrollBarThick
        local left = dt.scrollBarAlignment[1] == "left" and dt.scrollbars[1].dt.visible and thick or 0
        local top = dt.scrollBarAlignment[2] == "top" and dt.scrollbars[2].dt.visible and thick or 0
        return position.x + left, position.y + top
    end,

    -- ==================== Coordinates ====================

    -- Pane coordinates → canvas coordinates. Returns nil for invisible areas; with anywhere it converts anyway (dragging can go outside)
    canvasPoint = function(self, x, y, anywhere)
        local dt = self.dt
        if not dt.viewW then return end
        local left, top = self:getViewOrigin()
        x, y = x - left, y - top
        if not anywhere and (x < 0 or y < 0 or x >= dt.viewW or y >= dt.viewH) then return end
        x, y = x / dt.scale[1] + self.viewX, y / dt.scale[2] + self.viewY
        local w, h = self:getResolution()
        if not anywhere and (x < 0 or y < 0 or x >= w or y >= h) then return end
        return x - x % 1, y - y % 1
    end,
    fromCanvas = function(self, x, y)
        local left, top = self:getViewOrigin()
        local scale = self.dt.scale
        return left + (x - (self.viewX or 0)) * scale[1], top + (y - (self.viewY or 0)) * scale[2]
    end,

    -- ==================== Zoom and dragging ====================

    -- anchorX, anchorY: pane coordinates; after zooming this point still maps to the same content; if omitted keep the scroll ratio
    setScale = function(self, sx, sy, anchorX, anchorY)
        local dt = self.dt
        local low, high = dt.minScale, dt.maxScale
        sx = max(low[1], min(high[1], sx))
        sy = max(low[2], min(high[2], sy or sx))
        local old = dt.scale
        if old[1] == sx and old[2] == sy then return true end
        local px, py
        if anchorX and dt.viewW then
            local left, top = self:getViewOrigin()
            anchorX, anchorY = anchorX - left, anchorY - top
            px, py = anchorX / old[1] + self.viewX, anchorY / old[2] + self.viewY
        end
        dt.scale = { sx, sy }
        if dt.viewW then self:configure() end
        if px then self:showAt(px * sx - anchorX, py * sy - anchorY) end
        if dt.viewW then
            dt.horizontalMoveOffset, dt.verticalMoveOffset = self:targetOffset()
            self:applyOffset()
        end
        self:markDirty()
        return true
    end,
    getScale = function(self) return self.dt.scale[1], self.dt.scale[2] end,

    -- Scroll to here, in on-screen pixels
    showAt = function(self, x, y)
        local dt = self.dt
        dt.scrollbars[2]:_moveTo((dt.maxX or 0) > 0 and x / dt.maxX * 100 or 0, "fast")
        dt.scrollbars[1]:_moveTo((dt.maxY or 0) > 0 and y / dt.maxY * 100 or 0, "fast")
    end,

    -- Where the visible area's top-left is on the canvas
    getViewOffset = function(self)
        dgsUpdateDirtyElements()
        local x, y = self:targetOffset()
        return -x / self.dt.scale[1], -y / self.dt.scale[2]
    end,
    setViewOffset = function(self, x, y)
        dgsUpdateDirtyElements()
        local nowX, nowY = self:getViewOffset()
        self:showAt((x or nowX) * self.dt.scale[1], (y or nowY) * self.dt.scale[2])
        return true
    end,

    onScroll = function(self, down)
        local dt = self.dt
        if not (dt.scalable and getKeyState("lalt")) then return dgsScrollPane.onScroll(self, down) end
        local sx, sy, step = dt.scale[1], dt.scale[2], dt.scaleMultipler
        local k = down and 1 - step or 1 + step
        -- Pause briefly when passing exactly 1x; at the ends stop in both directions, keeping the ratio
        if sx > 1 and sx * k < 1 or sx < 1 and sx * k > 1 then k = 1 / sx elseif sy > 1 and sy * k < 1 or sy < 1 and sy * k > 1 then k = 1 / sy end
        k = max(dt.minScale[1] / sx, dt.minScale[2] / sy, min(dt.maxScale[1] / sx, dt.maxScale[2] / sy, k))
        local x, y = self:mousePoint()
        self:setScale(sx * k, sy * k, x, y)
        return true
    end,

    -- Current mouse position converted to the pane's layer
    mousePoint = function(self)
        local mouse = gInputState.mousePos
        local outer = dgsFindSurface(self)
        if outer then return outer:toCanvas(mouse.screenX, mouse.screenY) end
        return mouse.screenX, mouse.screenY
    end,

    onInnerMouseDown = function(self, button)
        if button ~= "middle" then return end
        local x, y = self:mousePoint()
        if not x then return end
        local dt = self.dt
        self.pan = { x - dt.horizontalMoveOffset, y - dt.verticalMoveOffset }
        dgsRequestFrame(self)
    end,

    onFrame = function(self, now)
        local pan = self.pan
        if pan then
            local x, y = self:mousePoint()
            if not getKeyState("mouse3") or not isCursorShowing() then
                self.pan = nil
            elseif x then
                local dt = self.dt
                self:showAt(pan[1] - x, pan[2] - y)
                dt.horizontalMoveOffset, dt.verticalMoveOffset = self:targetOffset()
            end
        end
        dgsScrollPane.onFrame(self, now)
        if self.pan then dgsRequestFrame(self) end
    end,

    -- ==================== Canvas ====================

    drawBackground = function(self, w, h)
        local dt = self.dt
        if not (dt.bgColor or dt.bgImage) then return end
        return function() dgsDrawFill(dt.bgImage or nil, 0, 0, w, h, dt.bgColor or 0xFFFFFFFF) end
    end,

    render = function(self)
        local dt, canvas = self.dt, self.canvas
        if not isElement(canvas) or not dt.viewW then return end        -- The first frame is not built yet; it will draw again when built
        local x, y = self:getViewOrigin()
        local a = floor(255 * dt.cache.alpha + 0.5)
        dxSetBlendMode("add")           -- Colors in the canvas already have alpha multiplied in
        dxDrawImageSection(x, y, dt.viewW, dt.viewH, self.viewX, self.viewY, dt.viewW / dt.scale[1], dt.viewH / dt.scale[2],
            self:getShader() or canvas, 0, 0, 0, tocolor(a, a, a, a), dt.postGUI)
        dxSetBlendMode("blend")
    end,
}

local function pair(name)
    return { onGet = function(self) return self.dt[name] end, dirty = false,
        onSet = function(self, value, other)
            if type(value) ~= "table" then value = { value, other or value } end
            self.dt[name] = value
            self:setScale(self.dt.scale[1], self.dt.scale[2])
        end }
end
local function repaint(self) self.redraw = true self:markPaint() end
dgsRegisterProperties("dgs-scalepane", dgsMergeProperties(
    dgsPlainProperties("layout", "scrollBarThick", "scrollBarAlignment", "scrollBarState", "scrollBarLength", "scrollSize"),
    dgsPlainProperties("none", "moveHardness", "scaleMultipler", "scalable", "scrollbars"), {
        scale = { dirty = false, onGet = function(self) return self.dt.scale end,
            onSet = function(self, x, y)
                if type(x) == "table" then x, y = x[1], x[2] end
                self:setScale(x, y)
            end },
        minScale = pair("minScale"), maxScale = pair("maxScale"),
        resolution = { dirty = false, onGet = function(self) return { self:getResolution() } end,
            onSet = function(self, w, h)
                if type(w) == "table" then w, h = w[1], w[2] end
                self:setResolution(w, h)
            end },
        bgColor = { plain = "paint", changed = repaint },
        bgImage = { plain = "paint", changed = repaint },
        filter = { plain = "paint", changed = function(self) self:applyFilter() end },
        horizontalMoveOffset = { readOnly = true, onGet = function(self) return -(self.viewX or 0) end },
        verticalMoveOffset = { readOnly = true, onGet = function(self) return -(self.viewY or 0) end },
        mainRT = { readOnly = true, onGet = function(self) return self.canvas or false end },
    }))

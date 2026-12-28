--[[
================================================================================
DGS4 缩放面板：里面的东西可以整体放大缩小，再滚动、拖着看（地图、大图、关系图）
================================================================================

  local pane = dgsScalePane(父元素, x, y, 宽, 高, 画布宽, 画布高)      画布多大不写就和面板一样大
  pane:setScale(2)                                                 放大到 2 倍

操作：滚轮上下滚，按住左 Alt 滚轮缩放（鼠标指着的地方不动），按住中键拖着看。
里面的元素画在自己的画布上，坐标是画布上的像素；写成比例的按面板在屏幕上的大小算，和 dgs3 一样。
滚动和缩放只是换一块贴图，画布不重画；里面的内容变了才重画。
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

    -- ==================== 布局 ====================

    onChildLayout = function() end,         -- 能滚多远只看画布大小，里面的东西怎么动都不影响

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

    -- 看得见的那一块左上角在画布上的位置。horizontal/verticalMoveOffset 是屏幕上的像素
    applyOffset = function(self)
        local dt = self.dt
        self.viewX, self.viewY = -dt.horizontalMoveOffset / dt.scale[1], -dt.verticalMoveOffset / dt.scale[2]
        gHoverStale = true
        self:markPaint()
    end,

    -- 里面的内容从面板的哪里开始画（滚动条可以放在左边、上边）
    getViewOrigin = function(self)
        local dt = self.dt
        local position, thick = dt.cache.position, dt.scrollBarThick
        local left = dt.scrollBarAlignment[1] == "left" and dt.scrollbars[1].dt.visible and thick or 0
        local top = dt.scrollBarAlignment[2] == "top" and dt.scrollbars[2].dt.visible and thick or 0
        return position.x + left, position.y + top
    end,

    -- ==================== 坐标 ====================

    -- 面板外面的坐标 → 画布坐标。看不见的地方返回 nil，anywhere 时照样换算（拖动会拖出去）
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

    -- ==================== 缩放和拖动 ====================

    -- anchorX、anchorY：面板外面的坐标，缩放后这一点还对着原来的内容；不写就保持滚动的比例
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

    -- 滚到这里，单位是屏幕上的像素
    showAt = function(self, x, y)
        local dt = self.dt
        dt.scrollbars[2]:_moveTo((dt.maxX or 0) > 0 and x / dt.maxX * 100 or 0, "fast")
        dt.scrollbars[1]:_moveTo((dt.maxY or 0) > 0 and y / dt.maxY * 100 or 0, "fast")
    end,

    -- 看得见的那一块左上角在画布上的哪里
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
        -- 正好经过 1 倍时停一下；到头了两个方向一起停，比例不变
        if sx > 1 and sx * k < 1 or sx < 1 and sx * k > 1 then k = 1 / sx elseif sy > 1 and sy * k < 1 or sy < 1 and sy * k > 1 then k = 1 / sy end
        k = max(dt.minScale[1] / sx, dt.minScale[2] / sy, min(dt.maxScale[1] / sx, dt.maxScale[2] / sy, k))
        local x, y = self:mousePoint()
        self:setScale(sx * k, sy * k, x, y)
        return true
    end,

    -- 鼠标现在的位置，换算到面板所在的那一层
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

    -- ==================== 画布 ====================

    drawBackground = function(self, w, h)
        local dt = self.dt
        if not (dt.bgColor or dt.bgImage) then return end
        return function() dgsDrawFill(dt.bgImage or nil, 0, 0, w, h, dt.bgColor or 0xFFFFFFFF) end
    end,

    render = function(self)
        local dt, canvas = self.dt, self.canvas
        if not isElement(canvas) or not dt.viewW then return end        -- 第一帧还没建好，建好会再画
        local x, y = self:getViewOrigin()
        local a = floor(255 * dt.cache.alpha + 0.5)
        dxSetBlendMode("add")           -- 画布里的颜色已经乘过透明度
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

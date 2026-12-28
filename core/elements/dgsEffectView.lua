--[[
================================================================================
DGS4 特效面板：里面的东西先画到一张画布上，再整体加一个着色器
================================================================================

  local view = dgsEffectView(父元素, x, y, 宽, 高)
  view:setEffect(着色器)            画布会放进着色器的 sourceTexture；着色器写法见 dgs3 的 EffectView

不设着色器时就是一个整体：调透明度时里面重叠的东西不会互相透出来。
里面的内容没变就不重画画布；着色器自己的参数（时间、强度）随时可以改，不影响画布。

缩放面板也是从这里继承的，共用画布和坐标换算这部分。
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
        dt.cache.inner = { exactX = 0, exactY = 0, alpha = 1 }      -- 里面的元素从这里往下算
        self.stale, self.redraw, self.lastShown = true, true, 0
        gCanvases[#gCanvases + 1] = self
    end,

    destroy = function(self)
        local index = table.find(gCanvases, self)
        if index then table.remove(gCanvases, index) end
        dgsReleaseCanvas(self)
        return dgsElement2D.destroy(self)
    end,

    -- ==================== 布局 ====================

    getResolution = function(self)
        local cache = self.dt.cache
        return max(1, floor(cache.exactW or 1)), max(1, floor(cache.exactH or 1))
    end,

    -- 排好自己之后调用。返回里面的元素要不要跟着重新算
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
        -- 别人写的着色器不一定理会绘制颜色：有着色器时把透明度算进里面的内容
        local faded = self:updateInner(self:getShader() and self.dt.cache.alpha or 1)
        self:updateChildren(changed and not onlyMoved or faded)
    end,

    -- ==================== 坐标 ====================

    -- 面板外面的坐标 → 画布坐标。看不见的地方返回 nil，anywhere 时照样换算（拖动会拖出去）
    canvasPoint = function(self, x, y, anywhere)
        local cache = self.dt.cache
        x, y = x - cache.position.x, y - cache.position.y
        if not anywhere and (x < 0 or y < 0 or x >= cache.size.w or y >= cache.size.h) then return end
        return x, y
    end,
    -- 屏幕坐标 → 画布坐标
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

    -- ==================== 着色器 ====================

    -- 着色器，或 { 着色器, 转角 X, Y, Z, … }（后面是 dxSetShaderTransform 的参数）；不写就去掉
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

    -- ==================== 画布 ====================

    prepare = function(self) dgsPrepareCanvas(self, self:getResolution()) end,
    refresh = function(self)
        if not self.list then return false end
        local w, h = self:getResolution()
        return dgsRefreshCanvas(self, w, h, "border", self.drawBackground and self:drawBackground(w, h))
    end,
    onCanvasCreated = function(self) self:markPaint() self:applyFilter() end,

    render = function(self)
        local dt, canvas = self.dt, self.canvas
        if not isElement(canvas) then return end        -- 第一帧还没建好，建好会再画
        local position = dt.cache.position
        local w, h = self:getResolution()
        local shader = self:getShader()
        local a = shader and 255 or floor(255 * dt.cache.alpha + 0.5)
        dxSetBlendMode("add")           -- 画布里的颜色已经乘过透明度
        dxDrawImage(position.x, position.y, w, h, shader or canvas, 0, 0, 0, tocolor(a, a, a, a), dt.postGUI)
        dxSetBlendMode("blend")
    end,
}

dgsRegisterProperties("dgs-effectview", {
    effect = { dirty = false, onGet = function(self) return self:getEffect() end, onSet = function(self, value) self:setEffect(value) end },
    mainRT = { readOnly = true, onGet = function(self) return self.canvas or false end },
})

--[[
================================================================================
DGS4 3D 元素的共用部分
================================================================================

  世界坐标、超过 maxDistance 不画、从 fadeDistance 开始变淡、维度和室内（-1 表示都显示）、
  跟着游戏里的元素走（attachToElement）。

子类写其中一种或两种方法，都只在"这一帧该画"的时候调用：
  drawWorld(距离, 不透明度)     画在世界里（面板、线条），在 onClientPreRender 里执行
  drawScreen(距离, 不透明度)    画在屏幕上对应的位置（文字、图片），画在所有 2D 界面下面

一个 3D 元素都没有的时候不占用 onClientPreRender。
]]

local getElementMatrix, isElement, isElementStreamedIn = getElementMatrix, isElement, isElementStreamedIn
local dxDrawLine = dxDrawLine

local elements = {}                     -- 按创建顺序，先创建的先画
gCamera = { x = 0, y = 0, z = 0, fx = 0, fy = 1, fz = 0 }       -- 位置和正前方
local dimension, interior = 0, 0

local function readCamera()
    local c = gCamera
    local x, y, z, lx, ly, lz = getCameraMatrix()
    c.x, c.y, c.z, c.fx, c.fy, c.fz = x, y, z, lx - x, ly - y, lz - z
    dimension, interior = getElementDimension(localPlayer), getCameraInterior()
end

local function draw(method)
    for i = 1, #elements do
        local element = elements[i]
        if element and element[method] then
            local distance, alpha = element:appear()
            if distance then
                local ok, err = pcall(element[method], element, distance, alpha)
                if not ok then outputDebugString("[DGS4] " .. element.dt.type .. " 绘制出错: " .. tostring(err), 2) end
            elseif element.onDisappear then
                element:onDisappear()
            end
        end
    end
end

local function drawWorld()
    readCamera()
    draw("drawWorld")
end

-- main.lua 在画 2D 界面之前调用
function dgsDraw3D()
    if not elements[1] then return end
    readCamera()
    draw("drawScreen")
end

class "dgsElement3D" { extends = { dgsElement2D },
    dgsElement3D = function(self, typeName, x, y, z, maxDistance)
        dgsElement2D.dgsElement2D(self, typeName)
        local dt = self.dt
        dt.detached = true              -- 不在 2D 的元素树里
        dt.worldPosition = { x or 0, y or 0, z or 0 }
        dt.maxDistance, dt.fadeDistance = maxDistance or 80, maxDistance or 80
        dt.dimension, dt.interior = -1, -1
        dt.color, dt.attachTo = 0xFFFFFFFF, false
        if not elements[1] then addEventHandler("onClientPreRender", root, drawWorld, false) end
        elements[#elements + 1] = self
        return self
    end,

    destroy = function(self)
        local index = table.find(elements, self)
        if index then
            table.remove(elements, index)
            if not elements[1] then removeEventHandler("onClientPreRender", root, drawWorld) end
        end
        return dgsElement2D.destroy(self)
    end,

    -- 不能放进别的元素里
    setParent = function() return false end,
    update = function(self) self.dt.isDirty = false end,
    markPaint = function() end,
    isHit = function() return false end,

    setWorldPosition = function(self, x, y, z)
        local p = self.dt.worldPosition
        p[1], p[2], p[3] = x, y, z
        return true
    end,
    getWorldPosition = function(self)
        local p = self.dt.worldPosition
        return p[1], p[2], p[3]
    end,

    -- ==================== 跟着游戏里的元素 ====================

    -- 子类可以多传几个参数（朝向、旋转），DEFAULT_OFFSETS 是没给时的值
    DEFAULT_OFFSETS = { 0, 0, 0 },
    attachToElement = function(self, element, ...)
        if not isElement(element) then error(dgsGenAsrt(element, "dgs3DAttachToElement", 2, "element"), 3) end
        local offsets = { element }
        for i = 1, #self.DEFAULT_OFFSETS do offsets[i + 1] = select(i, ...) or self.DEFAULT_OFFSETS[i] end
        self.dt.attachTo = offsets
        return true
    end,
    detachFromElement = function(self) self.dt.attachTo = false return true end,
    isAttached = function(self) return self.dt.attachTo end,
    setAttachedOffsets = function(self, ...)
        local offsets = self.dt.attachTo
        if not offsets then return false end
        for i = 1, #self.DEFAULT_OFFSETS do offsets[i + 1] = select(i, ...) or offsets[i + 1] end
        return true
    end,
    getAttachedOffsets = function(self)
        local offsets = self.dt.attachTo
        if not offsets then return false end
        return unpack(offsets, 2, #self.DEFAULT_OFFSETS + 1)
    end,

    -- 按元素的位置和方向更新自己。元素没有流式加载进来就先不画
    follow = function(self)
        local offsets = self.dt.attachTo
        local element = offsets[1]
        if not isElement(element) then
            self.dt.attachTo = false
            return true
        end
        if not isElementStreamedIn(element) then return false end
        local m = getElementMatrix(element)
        if not m then return false end
        local a, b, c, d = m[1], m[2], m[3], m[4]
        local x, y, z = offsets[2], offsets[3], offsets[4]
        local p = self.dt.worldPosition
        p[1] = x * a[1] + y * b[1] + z * c[1] + d[1]
        p[2] = x * a[2] + y * b[2] + z * c[2] + d[2]
        p[3] = x * a[3] + y * b[3] + z * c[3] + d[3]
        if self.onFollow then self:onFollow(offsets, m) end
        return true
    end,

    -- 这一帧该不该画：返回离镜头多远和不透明度，不画就什么都不返回
    appear = function(self)
        local dt = self.dt
        if not dt.visible or dt.transparent <= 0 then return end
        if dt.dimension ~= -1 and dt.dimension ~= dimension or dt.interior ~= -1 and dt.interior ~= interior then return end
        if dt.attachTo and not self:follow() then return end
        local p, camera = dt.worldPosition, gCamera
        local dx, dy, dz = camera.x - p[1], camera.y - p[2], camera.z - p[3]
        local distance = (dx * dx + dy * dy + dz * dz) ^ 0.5
        local farthest, fade = dt.maxDistance, dt.fadeDistance
        if distance > farthest or distance == 0 then return end
        local alpha = dt.transparent
        if distance > fade and farthest > fade then alpha = alpha * (farthest - distance) / (farthest - fade) end
        return distance, alpha
    end,

    -- 被墙、车、人挡住没有。canBeBlocked 是 true（默认的几种），或 { checkBuildings = , checkVehicles = , … }
    isHidden = function(self)
        local dt = self.dt
        local what, hidden = dt.canBeBlocked, false
        if what then
            local function check(name, default)
                if what == true or what[name] == nil then return default end
                return what[name]
            end
            local p, camera = dt.worldPosition, gCamera
            hidden = not isLineOfSightClear(p[1], p[2], p[3], camera.x, camera.y, camera.z, check("checkBuildings", true),
                check("checkVehicles", true), check("checkPeds", true), check("checkObjects", true), check("checkDummies", true),
                check("seeThroughStuff", false), check("ignoreSomeObjectsForCamera", false))
        end
        dt.isBlocked = hidden
        return hidden
    end,

    -- 在屏幕上的位置（取整）；看不见就返回 nil。文字和图片用
    screenPlace = function(self)
        local dt, p = self.dt, self.dt.worldPosition
        dt.isOnScreen = false
        if self:isHidden() then return end
        local x, y = getScreenFromWorldPosition(p[1], p[2], p[3], 0.5)
        if not x then return end
        dt.isOnScreen = true
        return x - x % 1, y - y % 1
    end,
    onDisappear = function(self) self.dt.isOnScreen = false end,
}

dgsRegisterProperties("dgs-element3d", dgsMergeProperties(
    dgsPlainProperties("none", "maxDistance", "fadeDistance", "dimension", "interior", "color", "attachTo", "canBeBlocked", "outline"), {
        position = { dirty = false,
            onSet = function(instance, x, y, z)
                if type(x) == "table" then x, y, z = x[1], x[2], x[3] end
                instance:setWorldPosition(x, y, z)
            end,
            onGet = function(instance) return { instance:getWorldPosition() } end },
        isBlocked = { readOnly = true, onGet = function(instance) return instance.dt.isBlocked or false end },
        isOnScreen = { readOnly = true, onGet = function(instance) return instance.dt.isOnScreen or false end },
    }))

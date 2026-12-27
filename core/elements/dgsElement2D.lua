--[[
================================================================================
DGS4 2D 元素基类
================================================================================

设计理念：
  - 轻量级扩展：在 dgsElement 基础上增加 2D 特定的功能
  - CSS-like 坐标系统：支持 8 种单位 px/%/auto/fr/vw/vh/em/rem + function
  - 颜色和透明度：支持颜色和 alpha 值
  - 后处理支持：支持 postGUI（MTA 的渲染之后）

继承链：dgsElement → dgsElement2D → 具体元素类型（Button, Label等）

坐标/尺寸格式 (CSS-like):
  number    100       固定像素
  "50%"     "50%"     父元素尺寸的百分比
  "auto"    "auto"    基于内容自动计算 (调用 getNaturalSize)
  "1fr"     "1fr"     父容器剩余空间的比例 (需容器提供 _remainingWidth/_remainingHeight)
  "50vw"    "50vw"    屏幕宽度的百分比 (viewport width)
  "30vh"    "30vh"    屏幕高度的百分比 (viewport height)
  "1.5em"   "1.5em"   自身字号高度的倍数
  "2rem"    "2rem"    根字号高度的倍数 (gRootFontSize)
  function  fn(...)   动态计算函数

setPosition(x, y, relative) / setSize(w, h, relative):
  nil = 保持当前值不变
  relative=true = 将 0~1 的数字转为百分比 (兼容旧 API)
]]

-- 根字号大小 (rem 单位使用，可由全局样式系统覆盖)
gRootFontSize = dxGetFontHeight(1, "default")

-- 纯色 Shader — 替代 dxDrawRectangle 以支持旋转
-- dxDrawImage 原生支持 rotation 参数，配合此 shader 可绘制带旋转的实色矩形
-- 相当于用 GPU primitive (三角形 strip) 画矩形，顶点可做旋转/缩放变换
local gSolidRectShader
local SOLID_RECT_SHADER = [[
float4 rectColor : register(c0);
float4 main(float2 tex : TEXCOORD0) : COLOR0 {
    return rectColor;
}
technique SolidRect {
    pass P0 { PixelShader = compile ps_2_a main(); }
}
]]

local function _getSolidRectShader()
    if not isElement(gSolidRectShader) then
        gSolidRectShader = dxCreateShader(SOLID_RECT_SHADER, 0, 0, false, "all")
    end
    return gSolidRectShader
end

class "dgsElement2D" { extends = {dgsElement},
    dgsElement2D = function(self, elementType)
        dgsElement.dgsElement(self, elementType or "dgs-element2d")

        -- 2D 特定属性：位置和大小 (支持 CSS-like 格式)
        self.dt.position = {x = 0, y = 0}
        self.dt.size = {w = 100, h = 100}

        -- 2D 特定属性：旋转
        self.dt.rotation = 0
        self.dt.rotationCenter = {x = 0.5, y = 0.5}

        -- 2D 特定属性：命中测试
        self.dt.hitFunction = nil
        self.dt.focusable = false

        -- 2D 特定属性：颜色和透明度
        self.dt.color = tocolor(255, 255, 255, 255)
        self.dt.transparent = 1.0
        self.dt.blendMode = "blend"
        self.dt.postGUI = false

        -- 视觉样式：圆角与投影（CSS borderRadius / boxShadow）
        self.dt.borderRadius = 0
        self.dt.boxShadow = nil

        -- 2D 特定属性：缓存位置和大小
        self.dt.cache.position = {x = 0, y = 0}
        self.dt.cache.size = {w = 100, h = 100}
        self.dt.cache.absSize = {w = 100, h = 100}

        -- 最小/最大尺寸约束 (用于 auto/fr 模式的边界)
        self.dt.minSize = nil   -- {w, h}
        self.dt.maxSize = nil   -- {w, h}

        return self
    end,

--[[
================================================================================
颜色和透明度管理
================================================================================
]]

    setColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            a = a or 255
            self.dt.color = tocolor(r, g, b, a)
            self:markDirty()
        elseif type(r) == "number" and g == nil then
            self.dt.color = r
            self:markDirty()
        end
    end,

    getColor = function(self)
        return self.dt.color
    end,

    setTransparent = function(self, transparent)
        self.dt.transparent = math.clamp(transparent or 1, 0, 1)
        self:markDirty()
    end,

    getTransparent = function(self)
        return self.dt.transparent
    end,

--[[
================================================================================
渲染选项
================================================================================
]]

    setBlendMode = function(self, mode)
        if mode == "blend" or mode == "add" or mode == "modulate" or mode == "none" then
            self.dt.blendMode = mode
            self:markDirty()
        end
    end,

    getBlendMode = function(self)
        return self.dt.blendMode
    end,

    setPostGUI = function(self, postGUI)
        self.dt.postGUI = postGUI and true or false
        self:markDirty()
    end,

    isPostGUI = function(self)
        return self.dt.postGUI
    end,

--[[
================================================================================
内部：解析单位字符串 → 结构化缓存

在 setPosition/setSize 时调用，将字符串解析为 {u=unitCode, v=number}，
避免 resolveValue 热路径中的正则匹配。

unitCode:
  0 = raw number (存储在值本身, 不是 table)
  1 = auto
  2 = %   (父元素百分比)
  3 = px  (显式像素)
  4 = fr  (剩余空间比例)
  5 = vw  (屏幕宽度百分比)
  6 = vh  (屏幕高度百分比)
  7 = em  (自身字号倍数)
  8 = rem (根字号倍数)
  9 = fn  (动态函数, 存储在值本身)
================================================================================
]]

    -- 单位解析统一在 utils/cssUtils.lua
    _parseUnit = function(self, value)
        return dgsCSSParseUnit(value)
    end,

--[[
================================================================================
位置和大小管理

setPosition(x, y [, relative])
setSize(w, h [, relative])

参数格式:
  number      100        固定像素
  "100px"     "100px"    显式像素
  "50%"       "50%"      父元素百分比
  "auto"      "auto"     内容自适应 (仅 w/h)
  "1fr"       "1fr"      剩余空间比例
  "50vw"      "50vw"     屏幕宽度百分比
  "30vh"      "30vh"     屏幕高度百分比
  "1.5em"     "1.5em"    自身字号倍数
  "2rem"      "2rem"     根字号倍数
  function    fn(...)    动态计算
  nil         nil        保持当前值不变

  relative=true: 将 number 值 ×100 转为 % (兼容旧 API)
================================================================================
]]

    setPosition = function(self, x, y, relative)
        if relative == true then
            if type(x) == "number" then x = {u = 2, v = x * 100} end
            if type(y) == "number" then y = {u = 2, v = y * 100} end
        end
        local changed = false
        if x ~= nil then
            local parsed = self:_parseUnit(x)
            if self.dt.position._rawX ~= x then
                self.dt.position._rawX = x; self.dt.position.x = parsed; changed = true
            end
        end
        if y ~= nil then
            local parsed = self:_parseUnit(y)
            if self.dt.position._rawY ~= y then
                self.dt.position._rawY = y; self.dt.position.y = parsed; changed = true
            end
        end
        if changed then self:markDirty() end
    end,

    getPosition = function(self)
        return self.dt.position._rawX, self.dt.position._rawY
    end,

    setSize = function(self, w, h, relative)
        if relative == true then
            if type(w) == "number" then w = {u = 2, v = w * 100} end
            if type(h) == "number" then h = {u = 2, v = h * 100} end
        end
        local changed = false
        if w ~= nil then
            local parsed = self:_parseUnit(w)
            if self.dt.size._rawW ~= w then
                self.dt.size._rawW = w; self.dt.size.w = parsed; changed = true
            end
        end
        if h ~= nil then
            local parsed = self:_parseUnit(h)
            if self.dt.size._rawH ~= h then
                self.dt.size._rawH = h; self.dt.size.h = parsed; changed = true
            end
        end
        if changed then self:markDirty() end
    end,

    getSize = function(self)
        return self.dt.size.w, self.dt.size.h
    end,

    setMinSize = function(self, w, h)
        self.dt.minSize = {w, h}
        self:markDirty()
    end,

    setMaxSize = function(self, w, h)
        self.dt.maxSize = {w, h}
        self:markDirty()
    end,

    getAbsPosition = function(self)
        local cache = self.dt.cache
        return cache.position.x, cache.position.y
    end,

    getAbsSize = function(self)
        local cache = self.dt.cache
        return cache.size.w, cache.size.h
    end,

--[[
================================================================================
旋转和变换
================================================================================
]]

    setRotation = function(self, angle)
        if not self:isValid() then return false end
        if not angle then return false end
        if (self.dt.rotation or 0) ~= angle then
            self.dt.rotation = angle
            self:markDirty()
        end
        return true
    end,

    getRotation = function(self)
        return self.dt.rotation or 0
    end,

    setRotationCenter = function(self, x, y)
        if not self:isValid() then return false end
        x = x or 0.5; y = y or 0.5
        -- 统一用 {x=, y=} 形状：构造函数与 isHit 都按 .x/.y 读取。
        -- 旧代码这里写 [1]/[2]，一旦调用就让 isHit 的旋转分支因 nil 算术而报错。
        local rc = self.dt.rotationCenter
        if not rc then
            rc = {x = 0.5, y = 0.5}
            self.dt.rotationCenter = rc
        end
        rc.x = x
        rc.y = y
        self:markDirty()
        return true
    end,

    getRotationCenter = function(self)
        local rc = self.dt.rotationCenter
        if not rc then return 0.5, 0.5 end
        return rc.x or 0.5, rc.y or 0.5
    end,

--[[
================================================================================
自然尺寸 (Virtual Method) — 用于 "auto" 尺寸模式

子类可覆盖此方法以报告基于内容的尺寸。
默认检查 dt.text / dt.image 等常见字段来计算。
若无法计算，返回最小默认值。
================================================================================
]]
    getNaturalSize = function(self)
        local nw, nh

        if self.dt.text then
            local text = self.dt.text
            if type(text) == "table" then text = text.value or text.text or "" end
            text = tostring(text or "")
            local scaleX = (type(self.dt.textSize) == "table" and self.dt.textSize[1]) or 1
            local scaleY = (type(self.dt.textSize) == "table" and self.dt.textSize[2]) or 1
            local font = self.dt.font or "default"
            nw = dxGetTextWidth(text, scaleX, font, false) + 8
            nh = dxGetFontHeight(scaleY, font) + 8
        end

        if type(self.dt.size.w) == "number" then nw = self.dt.size.w end
        if type(self.dt.size.h) == "number" then nh = self.dt.size.h end

        return nw or 20, nh or 20
    end,

--[[
================================================================================
更新逻辑：计算绝对坐标和大小
================================================================================
]]
    update = function(self)
        local parent = self.parent
        local parentCache = parent and parent.dt.cache or nil

        if not self.dt.cache.position then self.dt.cache.position = {} end
        if not self.dt.cache.size then self.dt.cache.size = {} end

        local remainingW = parent and parent.dt._remainingWidth or nil
        local remainingH = parent and parent.dt._remainingHeight or nil

        -- Step 1: 绝对位置
        local absX, absY
        if parent and parentCache then
            absX = (parentCache.position.x or 0) + self:resolveValue(self.dt.position.x, parentCache.size.w, "x")
            absY = (parentCache.position.y or 0) + self:resolveValue(self.dt.position.y, parentCache.size.h, "y")
        else
            absX = self:resolveValue(self.dt.position.x, nil, "x")
            absY = self:resolveValue(self.dt.position.y, nil, "y")
        end
        self.dt.cache.position.x = absX
        self.dt.cache.position.y = absY

        -- Step 2: 绝对大小
        local pSize = parentCache and parentCache.size or nil
        local sizeW = self:resolveValue(self.dt.size.w, pSize and pSize.w, "w", remainingW)
        local sizeH = self:resolveValue(self.dt.size.h, pSize and pSize.h, "h", remainingH)

        -- min/max 约束
        if self.dt.minSize then
            sizeW = math.max(sizeW, self.dt.minSize[1] or 0)
            sizeH = math.max(sizeH, self.dt.minSize[2] or 0)
        end
        if self.dt.maxSize then
            sizeW = math.min(sizeW, self.dt.maxSize[1] or sizeW)
            sizeH = math.min(sizeH, self.dt.maxSize[2] or sizeH)
        end

        self.dt.cache.size.w = sizeW
        self.dt.cache.size.h = sizeH

        -- Step 3: 可见性
        self.dt.cache.visible = self:isVisible()
        self.dt.isDirty = false

        -- Step 4: 递归更新子元素
        -- 子元素绝对坐标 = self.cache.position + resolveValue(...)
        -- 父元素移动/缩放后子元素缓存失效，由父级 update 主动拉取更新
        if self.children then
            for _, child in ipairs(self.children) do
                if child.update then
                    child:update()
                    gDirtyList[child] = nil  -- 已更新，避免重复处理
                end
            end
        end
    end,

--[[
解析值 — 热路径优化版本

值在 setPosition/setSize 时已通过 _parseUnit 预解析为结构化格式:
  number           → 直接返回 (raw px)
  function         → 调用后返回
  {u=1}            → auto
  {u=2, v=N}       → 父元素百分比 N%
  {u=3, v=N}       → 显式像素 Npx
  {u=4, v=N}       → 剩余空间比例 Nfr
  {u=5, v=N}       → 屏幕宽度百分比 Nvw
  {u=6, v=N}       → 屏幕高度百分比 Nvh
  {u=7, v=N}       → 自身字号倍数 Nem
  {u=8, v=N}       → 根字号倍数 Nrem

无任何正则匹配或字符串操作 — 纯整数比较 + 简单算术。
每帧可安全调用数千次。
]]
    resolveValue = function(self, value, parentValue, axis, remainingSpace)
        -- 数字: 直接返回 (raw px, 最热路径)
        if type(value) == "number" then return value end

        -- 函数: 调用
        if type(value) == "function" then
            return value(self, parentValue, axis, remainingSpace) or 0
        end

        -- 结构化缓存: {u = unitCode, v = numericValue}
        if type(value) == "table" then
            local unit = value.u

            if unit == 1 then  -- auto
                if axis == "w" or axis == "h" then
                    local nw, nh = self:getNaturalSize()
                    return axis == "w" and nw or nh
                end
                return 0

            elseif unit == 2 then  -- %
                return (parentValue or 0) * value.v / 100

            elseif unit == 3 then  -- px
                return value.v

            elseif unit == 4 then  -- fr
                if remainingSpace and remainingSpace > 0 then
                    return remainingSpace * value.v
                end
                if parentValue then
                    return parentValue * value.v / (value.v + 1)
                end
                return 100

            elseif unit == 5 then  -- vw
                return (guiGetScreenSize()) * value.v / 100

            elseif unit == 6 then  -- vh
                local _, sh = guiGetScreenSize()
                return sh * value.v / 100

            elseif unit == 7 then  -- em
                local sy = (type(self.dt.textSize) == "table" and self.dt.textSize[2]) or 1
                return dxGetFontHeight(sy, self.dt.font or "default") * value.v

            elseif unit == 8 then  -- rem
                return (gRootFontSize or 15) * value.v
            end
        end

        return 0
    end,

--[[
================================================================================
命中测试
================================================================================
]]
    -- 屏幕坐标 → 元素本地坐标。
    -- 约定：本地坐标以元素【左上角】为原点，旋转已被还原（即回到未旋转的框内）。
    -- 返回 nil, nil 表示缓存还没算出来（元素尚未 update 过）。
    -- 注意：这个函数不判断是否命中，只做坐标变换 —— onDgsMouseMove 需要即时的
    --       本地坐标，即使指针已经移出元素也应有值。
    screenToLocal = function(self, mouseX, mouseY)
        local cache = self.dt.cache
        local pos, size = cache.position, cache.size
        if not pos or not size then return nil, nil end
        local ax, ay = pos.x, pos.y
        local sw, sh = size.w, size.h
        if not (ax and ay and sw and sh) then return nil, nil end

        local rot = self.dt.rotation
        if not rot or rot == 0 then
            return mouseX - ax, mouseY - ay
        end

        local rad = math.rad(rot)
        local s, c = math.sin(rad), math.cos(rad)
        local rc = self.dt.rotationCenter
        local rcx = (rc and rc.x) or 0.5
        local rcy = (rc and rc.y) or 0.5
        local cx = ax + sw * rcx
        local cy = ay + sh * rcy
        local tx = mouseX - cx
        local ty = mouseY - cy
        return tx * c + ty * s + sw * rcx,
               -tx * s + ty * c + sh * rcy
    end,

    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end

        local lx, ly = self:screenToLocal(mouseX, mouseY)
        if not lx then return false end

        -- 自定义命中形状：由元素自行判断本地坐标是否落在形状内
        if type(self.dt.hitFunction) == "function" then
            return self.dt.hitFunction(self, lx, ly)
        end

        local size = self.dt.cache.size
        return lx >= 0 and lx <= size.w and ly >= 0 and ly <= size.h
    end,

--[[
================================================================================
基础渲染（矩形）
================================================================================
]]
    render = function(self)
        local cache = self.dt.cache
        if not cache or not cache.position or not cache.size then return end
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h
        if not (x and y and w and h) then return end

        local r, g, b = getR(self.dt.color), getG(self.dt.color), getB(self.dt.color)
        local a = getA(self.dt.color) * self.dt.transparent
        a = mathFloor(a)
        local rot = self.dt.rotation or 0

        if rot ~= 0 then
            -- Rotated path: dxDrawImage + solid shader = GPU primitive 渲染
            -- dxDrawImage 内部使用三角形 strip + 顶点变换，支持旋转
            local shader = _getSolidRectShader()
            if shader then
                local rc = self.dt.rotationCenter or {x = 0.5, y = 0.5}
                local rcX = (rc.x or rc[1] or 0.5) * w
                local rcY = (rc.y or rc[2] or 0.5) * h
                dxSetShaderValue(shader, "rectColor", {r/255, g/255, b/255, a/255})
                dxDrawImage(x, y, w, h, shader, rot, rcX, rcY,
                    tocolor(255, 255, 255, 255), self.dt.postGUI)
            else
                -- Shader 不可用时的回退
                dxDrawRectangle(x, y, w, h, tocolor(r, g, b, a), self.dt.postGUI)
            end
        else
            -- Fast path: 无旋转 → dxDrawRectangle (1 draw call, 零 shader 开销)
            dxDrawRectangle(x, y, w, h, tocolor(r, g, b, a), self.dt.postGUI)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

--[[
================================================================================
类型 schema：dgs-element2d

position / size 的 onGet 把内部结构投影成对外形态 —— 这是"消灭组件内联回退"
的关键：dt.position 实际是 {_rawX, x = {u=, v=}, …}（预解析过的单位结构），
对外的语义却是"用户设的那两个值"。以前每个组件各自处理这个差异，
现在由 schema 统一声明一次。

注意 dgsGetProperty 是 `return entry.onGet(...)`，Lua 会转发全部返回值，
所以 `local x, y = dgsGetProperty(el, "position")` 能同时拿到两个。
================================================================================
]]
dgsRegisterProperties("dgs-element2d", {
    position = {
        onSet = function(instance, x, y) instance:setPosition(x, y) end,
        onGet = function(instance)
            local p = instance.dt.position
            return p._rawX, p._rawY
        end,
    },

    size = {
        onSet = function(instance, w, h) instance:setSize(w, h) end,
        onGet = function(instance)
            local s = instance.dt.size
            return s._rawW, s._rawH
        end,
    },

    -- 派生属性：对外是"屏幕上的实际位置/尺寸"，只读。
    -- 老版本把 absPos/absSize 硬编码特判在属性系统之外；这里它们是普通 schema 条目。
    absPos = {
        readOnly = true,
        onGet = function(instance)
            local c = instance.dt.cache.position
            return c.x, c.y
        end,
    },
    absSize = {
        readOnly = true,
        onGet = function(instance)
            local c = instance.dt.cache.size
            return c.w, c.h
        end,
    },

    rotation = {
        type = "number", default = 0,
        onSet = function(instance, angle) instance:setRotation(angle) end,
    },

    rotationCenter = {
        onSet = function(instance, x, y) instance:setRotationCenter(x, y) end,
        onGet = function(instance)
            local rc = instance.dt.rotationCenter
            if not rc then return 0.5, 0.5 end
            return rc.x or 0.5, rc.y or 0.5
        end,
    },

    -- setColor 同时接受 (color) 和 (r,g,b,a) 两种形式，onSet 原样转发即可
    color = {
        type = "color",
        default = 0xFFFFFFFF,
        onSet = function(instance, r, g, b, a) instance:setColor(r, g, b, a) end,
    },

    transparent = {
        type = "number", default = 1,
        onSet = function(instance, value) instance:setTransparent(value) end,
    },

    blendMode = {
        type = { "blend", "add", "modulate", "none" },
        default = "blend",
        onSet = function(instance, mode) instance:setBlendMode(mode) end,
    },

    postGUI = {
        type = "boolean", default = false,
        onSet = function(instance, value) instance:setPostGUI(value) end,
    },

    focusable = { type = "boolean", default = false },

    -- CSS 风格圆角。绘制端由各元素自行使用（阴影会用到它）。
    borderRadius = {
        type = "number", default = 0,
        onSet = function(instance, value)
            instance.dt.borderRadius = tonumber(value) or 0
            instance:markDirty()
        end,
        onGet = function(instance) return instance.dt.borderRadius end,
    },

    -- box-shadow：{x, y, blur, color, spread} 或 {x=,…}；nil 关闭
    boxShadow = {
        type = "any",
        onSet = function(instance, value)
            instance.dt.boxShadow = value
            instance:markDirty()
        end,
        onGet = function(instance) return instance.dt.boxShadow end,
    },

    -- 自定义命中形状。值为 nil（dgsSetProperty(el,"hitFunction",nil)）表示清除，
    -- 回到默认的矩形命中 —— 这条路径不走校验，见 dgsSetProperty 里的 nil 分支。
    hitFunction = { type = "function" },

    minSize = { internal = true },
    maxSize = { internal = true },
})

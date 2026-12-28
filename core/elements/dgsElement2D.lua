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
  "1fr"     "1fr"     在 dgsLayout 里：按比例分剩余空间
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

local screenW, screenH = guiGetScreenSize()

-- 数字和百分比直接算，别的单位返回 nil
function dgsPlainLength(value, whole)
    if type(value) == "number" then return value end
    if type(value) == "table" and value.u == 2 and whole then return value.v / 100 * whole end
end

class "dgsElement2D" { extends = {dgsElement},
    dgsElement2D = function(self, elementType, element)
        dgsElement.dgsElement(self, elementType or "dgs-element2d", element)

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
        self.dt.postGUI = gDGSRenderSettings.postGUI
        self.dt.postGUIFollow = true       -- 自己没设 postGUI：跟着全局设置走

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

    -- 取这种组件的样式，并记住它属于哪个资源（字体每次画的时候再查）
    useStyle = function(self, section)
        local caller = sourceResource
        local owner = caller and caller ~= resource and caller or "global"
        local style = dgsStyleOf(owner)
        local dt = self.dt
        dt.styleOwner, dt.styleSection = owner, section
        dt.disabledColor, dt.disabledColorPercent = style.disabledColor, style.disabledColorPercent
        dt.changeOrder = style.changeOrder
        return style[section], owner
    end,

--[[
================================================================================
颜色和透明度管理
================================================================================
]]

    setColor = function(self, r, g, b, a)
        if type(r) == "string" then r = dgsReadColor(r) end
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            a = a or 255
            self.dt.color = tocolor(r, g, b, a)
            self:markPaint()
        elseif type(r) == "number" and g == nil then
            self.dt.color = r
            self:markPaint()
        end
    end,

    getColor = function(self)
        return self.dt.color
    end,

    setTransparent = function(self, transparent)
        transparent = math.clamp(transparent or 1, 0, 1)
        if self.dt.transparent == transparent then return end
        self.dt.transparent = transparent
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
        if postGUI == nil then
            self.dt.postGUIFollow, self.dt.postGUI = true, gDGSRenderSettings.postGUI
        else
            self.dt.postGUIFollow, self.dt.postGUI = false, postGUI and true or false
        end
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
        local place = self.dt.position
        local changedX = x ~= nil and self:_store(place, "x", "_rawX", x, relative)
        local changedY = y ~= nil and self:_store(place, "y", "_rawY", y, relative)
        if changedX or changedY then self:markDirty() end
        return true
    end,

    getPosition = function(self)
        return self.dt.position._rawX, self.dt.position._rawY
    end,

    setSize = function(self, w, h, relative)
        local size = self.dt.size
        local changedW = w ~= nil and self:_store(size, "w", "_rawW", w, relative)
        local changedH = h ~= nil and self:_store(size, "h", "_rawH", h, relative)
        if changedW or changedH then self:markDirty() end
        return true
    end,

    getSize = function(self)
        return self.dt.size.w, self.dt.size.h
    end,

    -- 存一个坐标或尺寸，返回有没有变
    _store = function(self, box, key, rawKey, value, relative)
        if type(value) == "number" then
            local old = box[key]
            if relative == true then
                if type(old) == "table" and old.u == 2 and old.v == value * 100 then return false end
                value = { u = 2, v = value * 100 }
                box[key], box[rawKey] = value, value
                return true
            end
            box[rawKey] = value
            if old == value then return false end
            box[key] = value
            return true
        end
        if box[rawKey] == value then return false end
        box[key], box[rawKey] = self:_parseUnit(value), value
        return true
    end,

    -- ==================== 随时可问的像素值（不用等下一次布局） ====================

    -- 子元素的百分比按这个算。带标题栏、标签头的容器自己改写
    getInnerSize = function(self) return self:getPixelSize() end,
    getParentSize = function(self)
        if self.parent and self.parent.getInnerSize then return self.parent:getInnerSize() end
        return screenW, screenH
    end,

    getPixelSize = function(self)
        local place = self:getPlace()
        if place then return place[3], place[4] end
        local w, h = self.dt.size.w, self.dt.size.h
        if type(w) == "number" and type(h) == "number" then return w, h end
        local pw, ph
        if type(w) == "table" and w.u == 2 or type(h) == "table" and h.u == 2 then pw, ph = self:getParentSize() end
        w, h = dgsPlainLength(w, pw), dgsPlainLength(h, ph)
        if w and h then return w, h end
        dgsUpdateDirtyElements()                    -- auto、fr 这些要真正排过版才知道
        return self.dt.cache.exactW or 0, self.dt.cache.exactH or 0
    end,

    -- 相对父元素的位置，和设置进来的一样（没算对齐方式）
    getLocalPosition = function(self)
        local place = self:getPlace()
        if place then return place[1], place[2] end
        local x, y = self.dt.position.x, self.dt.position.y
        if type(x) == "number" and type(y) == "number" then return x, y end
        local pw, ph = self:getParentSize()
        x, y = dgsPlainLength(x, pw), dgsPlainLength(y, ph)
        if x and y then return x, y end
        dgsUpdateDirtyElements()
        local cache, parent = self.dt.cache, self.parent and self.parent.dt.cache
        if parent and parent.inner and not self.dt.ignoreContentOffset then parent = parent.inner end
        return cache.exactX - (parent and parent.exactX or 0), cache.exactY - (parent and parent.exactY or 0)
    end,

    -- 布局容器（dgsLayout）给它安排的 { x, y, 宽, 高 }，相对父元素。没有放在布局里就是 nil
    getPlace = function(self)
        local parent = self.parent
        if not (parent and parent.placeItems) then return end
        dgsUpdateDirtyElements()                    -- 刚放进去的还没排
        return self.dt.place
    end,

    -- setPosition / setSize 加上 onDgsPositionChange / onDgsSizeChange(旧像素值, 旧比例)。
    -- 和 DGS3 一样，设成同样的值也发；发过以后排版里不再重复发。
    moveTo = function(self, x, y, relative)
        local pos = self.dt.position
        local rawX, rawY = pos._rawX, pos._rawY
        local ox, oy = self:getLocalPosition()
        self:setPosition(x, y, relative)
        if rawX ~= pos._rawX or rawY ~= pos._rawY then self.dt._explicitPos = true end
        self:notifyGeometry("onDgsPositionChange", ox, oy)
    end,
    resizeTo = function(self, w, h, relative)
        local size = self.dt.size
        local rawW, rawH = size._rawW, size._rawH
        local ow, oh = self:getPixelSize()
        self:setSize(w, h, relative)
        if rawW ~= size._rawW or rawH ~= size._rawH then self.dt._explicitSize = true end
        self:notifyGeometry("onDgsSizeChange", ow, oh)
    end,
    notifyGeometry = function(self, event, x, y)
        local pw, ph = self:getParentSize()
        dgsTriggerEvent(event, self, x, y, pw ~= 0 and x / pw or 0, ph ~= 0 and y / ph or 0)
    end,

    -- 按屏幕坐标放（拖动用）。原来用的是百分比就还存百分比，父元素改变大小时继续跟着变
    setScreenPosition = function(self, x, y)
        local dt, cache = self.dt, self.dt.cache
        local parent = self.parent
        local pc = parent and parent.dt.cache
        local dx, dy = x - (cache.exactX or 0), y - (cache.exactY or 0)
        local align = dt.positionAlignment
        if align and align[1] == "right" then dx = -dx end
        if align and align[2] == "bottom" then dy = -dy end
        local function move(value, delta, whole)
            if type(value) == "table" and value.u == 2 then return { u = 2, v = value.v + delta / whole * 100 } end
            return (type(value) == "number" and value or type(value) == "table" and value.v or 0) + delta
        end
        self:moveTo(move(dt.position.x, dx, pc and pc.exactW or screenW), move(dt.position.y, dy, pc and pc.exactH or screenH))
    end,

    -- 改成这么多像素，原来是百分比就还存百分比
    setSizeKeepUnit = function(self, w, h)
        local size = self.dt.size
        local pc = self.parent and self.parent.dt.cache
        local pw, ph = pc and pc.exactW or screenW, pc and pc.exactH or screenH
        self:resizeTo(type(size.w) == "table" and size.w.u == 2 and { u = 2, v = w / pw * 100 } or w,
            type(size.h) == "table" and size.h.u == 2 and { u = 2, v = h / ph * 100 } or h)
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
            self:markPaint()
        end
        return true
    end,

    getRotation = function(self)
        return self.dt.rotation or 0
    end,

    setRotationCenter = function(self, x, y)
        if not self:isValid() then return false end
        if type(x) == "table" then
            self.dt.rotationCenter = x
            self:markPaint()
            return true
        end
        x = x or 0.5; y = y or 0.5
        -- 统一用 {x=, y=} 形状：构造函数与 isHit 都按 .x/.y 读取。
        -- 旧代码这里写 [1]/[2]，一旦调用就让 isHit 的旋转分支因 nil 算术而报错。
        local rc = self.dt.rotationCenter
        if not rc or not rc.x then
            rc = {x = 0.5, y = 0.5}
            self.dt.rotationCenter = rc
        end
        rc.x = x
        rc.y = y
        self:markDirty()
        return true
    end,

    -- 旋转中心相对元素正中间的偏移（像素），dxDrawImage 要的就是这个。
    -- { x = 0.5, y = 0.5 } 是占宽高的比例；旧版的 { 偏移X, 偏移Y, 是否比例 } 本来就是相对正中间的
    getRotationOffset = function(self, w, h)
        local rc = self.dt.rotationCenter
        if not rc then return 0, 0 end
        if rc.x then return (rc.x - 0.5) * w, ((rc.y or 0.5) - 0.5) * h end
        if rc[3] then return (rc[1] or 0) * w, (rc[2] or 0) * h end
        return rc[1] or 0, rc[2] or 0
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
            local width = self.dt.size.w
            nw, nh = dgsMeasureElementText(self, type(width) == "number" and width or nil)
            nw, nh = nw + 8, nh + 8
        end

        if type(self.dt.size.w) == "number" then nw = self.dt.size.w end
        if type(self.dt.size.h) == "number" then nh = self.dt.size.h end

        return nw or 20, nh or 20
    end,

    -- 在这么大的父元素里自己有多大（已经按最小、最大尺寸限制过）
    wantedSize = function(self, parentW, parentH)
        local dt = self.dt
        return self:clampSize(self:resolveValue(dt.size.w, parentW, "w"), self:resolveValue(dt.size.h, parentH, "h"))
    end,
    clampSize = function(self, w, h)
        local minSize, maxSize = self.dt.minSize, self.dt.maxSize
        if maxSize then w, h = math.min(w, maxSize[1] or w), math.min(h, maxSize[2] or h) end
        if minSize then w, h = math.max(w, minSize[1] or 0), math.max(h, minSize[2] or 0) end
        return w, h
    end,

--[[
================================================================================
更新逻辑：计算绝对坐标和大小
================================================================================
]]
    --[[
    只算自己，不管子元素。返回"影响子元素的东西有没有变"。

    缓存里的字段：
      position / size      画图和命中测试用，已取整（取整由 dt.PixelInt 控制）
      exactX / exactY / exactW / exactH   没取整的值，子元素从这里往下算，误差不会累积
      alpha / enabled / visible           已经和所有父元素合并过
    ]]
    layout = function(self)
        local dt = self.dt
        local cache = dt.cache
        local parent = self.parent
        local pc = parent and parent.dt.cache

        -- 上一次排版时的"自己的"位置（相对父元素内容区）和父元素内容区大小。
        -- 父元素变大小时，相对大小/相对位置/锚点的子元素会在这里算出不一样的值。
        local oldLocalX, oldLocalY = cache.localX, cache.localY
        local oldParentW, oldParentH = cache.parentW, cache.parentH
        local oldW, oldH = cache.exactW, cache.exactH
        -- moveTo/resizeTo 已经同步发过事件的，这一次排版不要再发一遍
        local explicitPos, explicitSize = dt._explicitPos, dt._explicitSize
        dt._explicitPos, dt._explicitSize = nil, nil

        local baseX, baseY, parentW, parentH = 0, 0, screenW, screenH
        local alpha, enabled, visible = dt.transparent, dt.enabled, dt.visible
        if pc and pc.inner and not dt.ignoreContentOffset then pc = pc.inner end       -- 父元素自带画布：从画布左上角算起
        if pc then
            baseX, baseY = pc.exactX or 0, pc.exactY or 0
            parentW, parentH = pc.exactW, pc.exactH
            alpha, enabled, visible = alpha * pc.alpha, enabled and pc.enabled, visible and pc.visible
            -- 容器给内容加的偏移（滚动、窗口标题栏）；滚动条这类部件不跟着动
            if not (dt.ignoreContentOffset or dt.ignoreParentTitle and parent.dt.titleHeight) then
                baseX, baseY = baseX + (pc.contentX or 0), baseY + (pc.contentY or 0)
            end
            -- 父元素给它安排的格子（表格）
            local slot = dt.slot
            if slot then baseX, baseY, visible = baseX + slot[1], baseY + slot[2], visible and not slot.hidden end
        end

        local x, y, w, h
        local place = dt.place
        if place then                       -- 位置和大小都由布局容器决定
            x, y, w, h = place[1], place[2], place[3], place[4]
        else
            w, h = self:wantedSize(parentW, parentH)
            x = self:resolveValue(dt.position.x, parentW, "x")
            y = self:resolveValue(dt.position.y, parentH, "y")
            -- 对齐到父元素的右边、下边或中间；自己没写就用父元素给子元素定的
            local align, parentAlign = dt.positionAlignment, parent and parent.dt.contentPositionAlignment
            local alignX = align and align[1] or parentAlign and parentAlign[1]
            local alignY = align and align[2] or parentAlign and parentAlign[2]
            if alignX == "right" then x = (parentW or 0) - x - w elseif alignX == "center" then x = x + ((parentW or 0) - w) / 2 end
            if alignY == "bottom" then y = (parentH or 0) - y - h elseif alignY == "center" then y = y + ((parentH or 0) - h) / 2 end
        end
        x, y = x + baseX, y + baseY
        -- 自己的位置（不算父元素位置、滚动偏移和父元素安排的槽位）；父元素移动/滚动不算变化
        local localX, localY = x - baseX, y - baseY

        local moved = cache.exactX ~= x or cache.exactY ~= y
        local sized = cache.exactW ~= w or cache.exactH ~= h
        local faded = cache.alpha ~= alpha or cache.enabled ~= enabled
        local shown = cache.visible ~= visible
        cache.exactX, cache.exactY, cache.exactW, cache.exactH = x, y, w, h
        cache.alpha, cache.enabled, cache.visible = alpha, enabled, visible
        if dt.attachedBy and (moved or sized) then dgsFollowAttached(self) end
        if dt.PixelInt ~= false then x, y, w, h = x - x % 1, y - y % 1, w - w % 1, h - h % 1 end
        cache.position.x, cache.position.y = x, y
        cache.size.w, cache.size.h = w, h
        cache.localX, cache.localY = localX, localY
        cache.parentW, cache.parentH = parentW, parentH
        dt.isDirty = false

        if moved or sized then gLayoutChanged = true end
        if shown then gTreeChanged = true end
        -- 只是移动：指令还能用（回放时加偏移），除非里面有不能平移的内容
        if sized or faded or shown or moved and (not self.ops or self.ops.fixed) then dgsMarkElementPaint(self) end
        if (moved or sized) and parent and parent.onChildLayout and not dt.internalPart then parent:onChildLayout(self) end

        -- 只有父元素内容区真的变大或变小，才检查"父元素变化导致子元素自己变化"。
        -- 父元素移动、滚动，或子元素自己的 setPosition 引起的排版都不走这里；
        -- 第一次排版只是建立缓存，不算变化。这里只记下来，全部排完再触发：
        -- 处理函数里可能删元素、读位置，在排版中途做会把还没排的弄乱。
        local parentResized = oldParentW ~= nil and (oldParentW ~= parentW or oldParentH ~= parentH)
        if parentResized and oldLocalX ~= nil then
            if not explicitPos and (oldLocalX ~= localX or oldLocalY ~= localY) then
                dgsQueueLayoutEvent("onDgsPositionChange", self, oldLocalX, oldLocalY,
                    oldParentW and oldParentW ~= 0 and oldLocalX / oldParentW or 0,
                    oldParentH and oldParentH ~= 0 and oldLocalY / oldParentH or 0)
            end
            if not explicitSize and sized and oldW ~= nil then
                dgsQueueLayoutEvent("onDgsSizeChange", self, oldW, oldH,
                    oldParentW and oldParentW ~= 0 and oldW / oldParentW or 0,
                    oldParentH and oldParentH ~= 0 and oldH / oldParentH or 0)
            end
        end
        return moved or sized or faded or shown, moved and not (sized or faded or shown)
    end,

    -- 把里面的东西整体平移，不重新计算布局。滚动和拖动走这里
    moveChildren = function(self, dx, dy, onlyContent, onlyParts)
        local children = self.children
        if not children then return end
        gLayoutChanged = true
        for i = 1, #children do
            local child = children[i]
            local dt = child.dt
            local cache = dt.cache
            if cache.exactX and not (onlyContent and dt.ignoreContentOffset) and not (onlyParts and not dt.ignoreContentOffset) then
                local x, y = cache.exactX + dx, cache.exactY + dy
                cache.exactX, cache.exactY = x, y
                if dt.PixelInt ~= false then x, y = x - x % 1, y - y % 1 end
                cache.position.x, cache.position.y = x, y
                local clip = cache.clip
                if clip then
                    clip[1], clip[2], clip[3], clip[4] = clip[1] + dx, clip[2] + dy, clip[3] + dx, clip[4] + dy
                end
                if child.ops and child.ops.fixed then dgsMarkElementPaint(child) end
                if child.children then child:moveChildren(dx, dy) end
            end
        end
    end,

    updateChildren = function(self, changed)
        local children = self.children
        if not children then return end
        for i = 1, #children do
            local child = children[i]
            if changed or child.dt.isDirty then
                child:update()
                gDirtyList[child] = nil      -- 已更新，不用再处理一次
            end
        end
    end,

    update = function(self)
        dgsMarkElementPaint(self)            -- markDirty 可能是因为外观变了
        local cache = self.dt.cache
        local x, y = cache.exactX, cache.exactY
        local changed, onlyMoved = self:layout()
        if onlyMoved and x then
            self:moveChildren(cache.exactX - x, cache.exactY - y)
            changed = false
        end
        self:updateChildren(changed)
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
        local ox, oy = self:getRotationOffset(sw, sh)
        local rcx, rcy = 0.5 + ox / sw, 0.5 + oy / sh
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
        local a = getA(self.dt.color) * self.dt.cache.alpha
        a = mathFloor(a)
        local rot = self.dt.rotation or 0

        if rot ~= 0 then
            -- Rotated path: dxDrawImage + solid shader = GPU primitive 渲染
            -- dxDrawImage 内部使用三角形 strip + 顶点变换，支持旋转
            local shader = _getSolidRectShader()
            if shader then
                local rcX, rcY = self:getRotationOffset(w, h)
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
local function geometry(getter, setter, relative)
    return {
        dirty = false,
        onSet = function(instance, value, second)
            if type(value) == "table" then value, second = value[1], value[2] end
            instance[setter](instance, value, second, relative)
        end,
        onGet = function(instance)
            local x, y = instance[getter](instance)
            if relative then
                local pw, ph = instance:getParentSize()
                x, y = pw ~= 0 and x / pw or 0, ph ~= 0 and y / ph or 0
            end
            return { x, y }
        end,
    }
end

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

    -- 和 DGS 3 一样：{ X, Y }，相对父元素；rlt 开头的是占父元素的比例
    absPos = geometry("getLocalPosition", "moveTo", false),
    absSize = geometry("getPixelSize", "resizeTo", false),
    rltPos = geometry("getLocalPosition", "moveTo", true),
    rltSize = geometry("getPixelSize", "resizeTo", true),
    relative = {
        onGet = function(instance)
            local x, w = instance.dt.position.x, instance.dt.size.w
            return { type(x) == "table" and x.u == 2, type(w) == "table" and w.u == 2 }
        end,
        -- DGS3 里 relative = { 位置是否按父元素比例, 大小是否按父元素比例 }。DGS4 把
        -- 比例存在 position/size 的单位里，这里按当前像素值换算，保持画面位置/大小不变。
        onSet = function(instance, value)
            local rx = type(value) == "table" and value[1] and true or false
            local rs = type(value) == "table" and value[2] and true or false
            local pos, size = instance.dt.position, instance.dt.size
            local posRelative = type(pos.x) == "table" and pos.x.u == 2
            local sizeRelative = type(size.w) == "table" and size.w.u == 2
            local pw, ph = instance:getParentSize()
            if posRelative ~= rx then
                local x, y = instance:getLocalPosition()
                if rx then instance:setPosition(pw ~= 0 and x / pw or 0, ph ~= 0 and y / ph or 0, true)
                else instance:setPosition(x, y) end
            end
            if sizeRelative ~= rs then
                local w, h = instance:getPixelSize()
                if rs then instance:setSize(pw ~= 0 and w / pw or 0, ph ~= 0 and h / ph or 0, true)
                else instance:setSize(w, h) end
            end
            return true
        end,
    },
    alpha = {
        type = "number", default = 1, dirty = false,
        onSet = function(instance, value) instance:setTransparent(value) end,
        onGet = function(instance) return instance.dt.transparent end,
    },
    visible = {
        dirty = false,
        onSet = function(instance, value) instance:setVisible(value and true or false) end,
        onGet = function(instance) return instance.dt.visible end,
    },
    enabled = {
        dirty = false,
        onSet = function(instance, value) instance:setEnabled(value) end,
        onGet = function(instance) return instance.dt.enabled end,
    },
    -- DGS3 的 dgsApplyGeneralProperties 把所有元素的 PixelInt 默认设成 true
    PixelInt = { plain = "layout", default = true },
    minSize = { plain = "layout" }, maxSize = { plain = "layout" },
    ignoreParentTitle = { plain = "layout" },       -- 放在窗口里时不让开标题栏
    -- DGS3 默认是空表（{nil,nil}）；DGS4 内部用 nil 表示没设，读的时候补空表
    positionAlignment = { plain = "layout", default = function() return {} end },
    contentPositionAlignment = { plain = "layout", default = function() return {} end },
    disabledColor = { plain = "paint", default = true }, disabledColorPercent = { plain = "paint", default = 0.8 },
    childOutsideHit = { plain = "none" }, changeOrder = { plain = "none", default = true }, mouseButtons = { plain = "none" },
    clickCoolDown = { plain = "none" }, clickingSound = { plain = "none" }, clickingSoundVolume = { plain = "none" },
    attachedToGridList = { readOnly = true, onGet = function(instance)      -- { 表格, 行, 列 }
        if not instance.dt.cell then return false end
        return { instance.parent.dt.element, instance.parent:getAttachedCell(instance) }
    end },
    moveHandlerData = { plain = "none" }, sizeHandlerData = { plain = "none" }, dragHandler = { plain = "none" },
    dgsCollider = { plain = "paint", changed = function() gHoverStale = true end }, passDrag = { plain = "none" },
    posPivot = { plain = "none" }, sizePivot = { plain = "none" },
    -- 每帧画完它以后触发 onDgsElementRender（见 renderer.lua 的第 6 种项）
    renderEventCall = { plain = "none", changed = function() gTreeChanged = true end },
    -- 只有打开它的元素才跟踪 onDgsElementEnter/Leave（和 DGS3 一样）
    enableFullEnterLeaveCheck = { plain = "none", default = false, changed = function(self, value)
        if dgsTrackFullEnterLeave then dgsTrackFullEnterLeave(self, value) end
    end },

    rotation = {
        type = "number", default = 0, dirty = false,
        onSet = function(instance, angle) instance:setRotation(angle) end,
    },

    rotationCenter = {
        onSet = function(instance, x, y) instance:setRotationCenter(x, y) end,
        onGet = function(instance) return instance.dt.rotationCenter end,
    },

    -- setColor 同时接受 (color) 和 (r,g,b,a) 两种形式，onSet 原样转发即可
    color = {
        type = "color",
        default = 0xFFFFFFFF, dirty = false,
        onSet = function(instance, r, g, b, a) instance:setColor(r, g, b, a) end,
    },

    transparent = {
        type = "number", default = 1,
        onSet = function(instance, value) instance:setTransparent(value) end, dirty = false,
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

    dragHandler = { plain = "none" },           -- 拖放，见 dragDrop.lua
})

-- 全局 postGUI 改变：没单独设过的元素跟着变；所有元素重画（标签页标签头
-- 这类部件会读父元素的 postGUI，光标记跟着变的元素不够）。
function dgsApplyGlobalPostGUI(value)
    for _, element in pairs(gElements) do
        local dt = element.dt
        if dt.postGUIFollow then dt.postGUI = value end
        if dt.postGUI ~= nil then element:markPaint() end
    end
end

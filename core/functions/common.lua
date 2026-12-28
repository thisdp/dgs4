--[[
================================================================================
DGS4 组件共用的几样东西：文字绘制、三态、颜色过渡、公共属性声明
================================================================================

三态：很多属性可以给一个值，也可以给 { 平常, 悬停, 按下 }。dgsPickState 负责取哪一个。

文字：dgsDrawElementText(元素, …)
  · 纯文字直接一次 dxDrawText，不建任何对象
  · 分段富文本、阿拉伯文夹着英文、颜色码又要裁剪或换行、CSS 阴影，才用 richText.lua 排版
]]

local type, isElement = type, isElement

-- ==================== 三态 ====================

-- 1 平常，2 鼠标在上面，3 按住
function dgsGetElementState(element)
    local state = gElementState
    if state.hovered ~= element then return 1 end
    for _, captured in pairs(state.captured) do
        if captured == element then return 3 end
    end
    return 2
end

function dgsPickState(value, state)
    if type(value) ~= "table" then return value end
    local picked = value[state]
    if picked == nil then return value[1] end
    return picked
end

local mix = interpolateColor

--[[
带过渡的颜色：状态变化后用 colorTransitionPeriod 毫秒从旧颜色变到新颜色。
key 区分同一个元素上的几种颜色（背景、文字）。
]]
function dgsTransitionColor(element, key, target)
    local dt = element.dt
    local period = dt.colorTransitionPeriod or 0
    local store = dt._transition
    if not store then store = {}; dt._transition = store end
    local item = store[key]
    if not item then
        store[key] = { target, target, 0 }          -- 起点、终点、开始时间
        return target
    end
    local now = getTickCount()
    if item[2] ~= target then
        local progress = period > 0 and (now - item[3]) / period or 1
        item[1] = progress >= 1 and item[2] or mix(item[1], item[2], progress)
        item[2], item[3] = target, now
    end
    if period <= 0 then return target end
    local progress = (now - item[3]) / period
    if progress >= 1 then return target end
    dgsRequestFrame(element)
    return mix(item[1], target, progress)
end

-- 停用时的颜色：disabledColor 是颜色就用它；是 true 就按 disabledColorPercent 变灰；是 false 不变。
-- 只看元素自己有没有被停用，父元素停用不变灰。
function dgsDisabledColor(element, color)
    local dt = element.dt
    if dt.enabled or not dt.disabledColor then return color end
    if type(dt.disabledColor) == "number" then return dt.disabledColor end
    local r, g, b, a = fromcolor(color)
    local grey = (r + g + b) / 3 * (dt.disabledColorPercent or 0.8)
    return tocolor(grey, grey, grey, a)
end

-- { 值, 值, 是否相对 } 换成像素
function dgsResolvePair(pair, w, h)
    if not pair then return 0, 0 end
    if pair[3] then return pair[1] * w, pair[2] * h end
    return pair[1], pair[2]
end

function dgsResolveLength(value, whole)
    if type(value) ~= "table" then return value or 0 end
    return value[2] and value[1] * whole or value[1]
end

-- ==================== 字体 ====================

-- 元素的字体：自己设的 → 样式里这种组件的 → 系统字体
function dgsGetElementFont(element)
    local dt = element.dt
    local font = dt.font
    if font and (type(font) == "string" or isElement(font)) then return dgsCSSResolveFont(font) end
    local style = dgsStyleOf(dt.styleOwner)
    local section = dt.styleSection and style[dt.styleSection]
    return dgsCSSResolveFont(section and section.font or style.systemFontElement)
end

-- ==================== 图片 ====================

--[[
画一张"图片"，它可以是：贴图、着色器、画布、svg；{贴图, u, v, 宽, 高} 这样的一块；
DGS 的绘制插件；没有图片（画纯色）。圆角矩形这类着色器在外面看就是普通的着色器元素。
]]
function dgsDrawFill(image, x, y, w, h, color, postGUI, rot, rcx, rcy)
    if color < 0 then color = color + 0x100000000 end
    if color < 0x1000000 or w <= 0 or h <= 0 then return end      -- 完全透明
    if not image or type(image) == "table" and not image.dt and not image[1] then
        if rot and rot ~= 0 then
            dgsDrawImage(x, y, w, h, dgsGetSolidShader(), rot, rcx, rcy, color, postGUI)
        else
            dxDrawRectangle(x, y, w, h, color, postGUI)
        end
        return
    end
    dgsDrawImage(x, y, w, h, image, rot, rcx, rcy, color, postGUI)
end

local solid
function dgsGetSolidShader()
    if not isElement(solid) then
        solid = dxCreateTexture(1, 1)
        dxSetTexturePixels(solid, string.char(255, 255, 255, 255, 1, 0, 1, 0))
    end
    return solid
end

-- ==================== 文字 ====================

local COLOR_CODE = "#%x%x%x%x%x%x"

-- 旧版的阴影是 { 偏移X, 偏移Y, 颜色, 描边, 字体 }，新版是 CSS 字符串或 { X, Y, 模糊, 颜色 }。
-- 看第三项像不像颜色来区分。
function dgsIsLegacyShadow(shadow)
    if type(shadow) ~= "table" or type(shadow[1]) ~= "number" then return false end
    local third, fourth = shadow[3], shadow[4]
    if type(fourth) == "number" and fourth > 2 then return false end
    return third == nil or third < 0 or third > 0xFFFF or fourth == nil or type(fourth) == "boolean"
end

local OUTLINE4 = { 1, 1, -1, 1, -1, -1, 1, -1 }
local OUTLINE8 = { 1, 1, -1, 1, -1, -1, 1, -1, 0, 1, -1, 0, 0, -1, 1, 0 }

-- 一次 dxDrawText 画不对的文字
function dgsNeedsRichText(element, text)
    if type(text) == "table" then return true end
    local dt = element.dt
    if dt.shadow and not dgsIsLegacyShadow(dt.shadow) or dt.textBackground then return true end
    local rtl = dgsHasRtl(text)
    if rtl and text:find("[%w%p]") then return true end      -- 系统总按从左往右的段落排，夹着英文、数字、标点时顺序不对
    if dt.colorCoded == false or not text:find(COLOR_CODE) then return false end
    -- dxDrawText 的 colorCoded 不能同时裁剪或换行，也不会处理从右往左的文字
    return dt.colorCoded == nil or dt.clip or dt.wordBreak or rtl
end

-- dxDrawText 加上旧版格式的阴影 { 偏移X, 偏移Y, 颜色, 描边, 字体 }。颜色已经乘过透明度，alpha 给阴影用
function dgsDrawShadowedText(text, x1, y1, x2, y2, color, sx, sy, font, alignX, alignY, clip, wordBreak, postGUI, coded, subPixel, shadow, alpha, rot, rcx, rcy)
    if shadow then
        local plain = coded and text:gsub(COLOR_CODE, "") or text
        local tint = applyColorAlpha(shadow[3] or 0xFF000000, alpha)
        local ox, oy, outline = shadow[1], shadow[2] or 0, shadow[4]
        local shadowFont = shadow[5] or font
        local around = outline == 2 and OUTLINE8 or outline and outline ~= 0 and OUTLINE4 or nil
        if around then
            for i = 1, #around, 2 do
                local dx, dy = ox * around[i], oy * around[i + 1]
                dxDrawText(plain, x1 + dx, y1 + dy, x2 + dx, y2 + dy, tint, sx, sy, shadowFont, alignX, alignY, clip, wordBreak, postGUI, false, subPixel, rot or 0, rcx or 0, rcy or 0, 0)
            end
        else
            dxDrawText(plain, x1 + ox, y1 + oy, x2 + ox, y2 + oy, tint, sx, sy, shadowFont, alignX, alignY, clip, wordBreak, postGUI, false, subPixel, rot or 0, rcx or 0, rcy or 0, 0)
        end
    end
    dxDrawText(text, x1, y1, x2, y2, color, sx, sy, font, alignX, alignY, clip, wordBreak, postGUI, coded, subPixel, rot or 0, rcx or 0, rcy or 0, 0)
end

-- 方框的边线，旧版格式 { "in" | "center" | "out", 粗细, 颜色, 左, 右, 上, 下 }，后四项写 false 就不画那一边
function dgsDrawOutline(outline, x, y, w, h, alpha, scale, postGUI)
    local width = outline[2] * (scale or 1)
    local half = width / 2
    local color = applyColorAlpha(outline[3], alpha)
    -- 线的中心往里挪多少；横线两头加长多少、竖线两头缩短多少，四个角才接得上
    local side = outline[1]
    local shift, longer, shorter = half, 0, 0
    if side == "center" then shift, longer, shorter = 0, half, half elseif side == "out" then shift, longer = -half, width end
    if outline[6] ~= false then dxDrawLine(x - longer, y + shift, x + w + longer, y + shift, color, width, postGUI) end
    if outline[7] ~= false then dxDrawLine(x - longer, y + h - shift, x + w + longer, y + h - shift, color, width, postGUI) end
    if outline[4] ~= false then dxDrawLine(x + shift, y + shorter, x + shift, y + h - shorter, color, width, postGUI) end
    if outline[5] ~= false then dxDrawLine(x + w - shift, y + shorter, x + w - shift, y + h - shorter, color, width, postGUI) end
end

-- 把元素的 text 按它自己的文字属性画在给定的框里。color 是没乘过透明度的颜色。
function dgsDrawElementText(element, x, y, w, h, color, alpha)
    local dt = element.dt
    local text = dt.text
    if text == nil or text == "" then return end
    if type(text) ~= "string" and type(text) ~= "table" then text = tostring(text) end
    local size, align = dt.textSize, dt.alignment
    local sx, sy = size[1], size[2] or size[1]
    local font = dgsGetElementFont(element)
    local postGUI = dt.postGUI
    local offset = dt.textOffset
    if offset then
        local ox, oy = dgsResolvePair(offset, w, h)
        x, y = x + ox, y + oy
    end

    if dgsNeedsRichText(element, text) then
        dgsDrawRichText(element, text, x, y, w, h, color, alpha, font, sx, sy)
        return
    end

    if dt.rich then dgsReleaseRichText(element) end          -- 刚从富文本换成普通文字
    color = applyColorAlpha(color, alpha)
    local coded = dt.colorCoded and text:find(COLOR_CODE) and true or false
    local center = dt.textRotationCenter
    dgsDrawShadowedText(text, x, y, x + w, y + h, color, sx, sy, font, align[1], align[2], dt.clip, dt.wordBreak, postGUI, coded,
        dt.subPixelPositioning, dt.shadow, alpha, dt.textRotation, center and x + center[1], center and y + center[2])
end

-- 文字的宽和高（一行的宽，换行时按 width 折）
function dgsMeasureElementText(element, width)
    local dt = element.dt
    local text = dt.text
    if type(text) ~= "string" and type(text) ~= "table" then text = tostring(text or "") end
    if dgsNeedsRichText(element, text) then           -- 和画的时候用同一种排法
        local rich = dgsLayoutRichText(element, text, dgsGetElementFont(element), dt.textSize[1], dt.textSize[2] or dt.textSize[1], dt.wordBreak and width or nil)
        return rich.w, rich.h
    end
    return dxGetTextSize(text, dt.wordBreak and width or 0, dt.textSize[1], dt.textSize[2] or dt.textSize[1],
        dgsGetElementFont(element), dt.wordBreak and true or false, dt.colorCoded and true or false)
end

-- ==================== 公共属性 ====================

--[[
声明一批"值直接存在 dt 里"的属性。how 决定改了以后要做什么：
  "paint"   只重画     "layout"  重新布局再重画     "none"  什么都不做（只影响行为）
]]
function dgsPlainProperties(how, ...)
    local out = {}
    for i = 1, select("#", ...) do out[select(i, ...)] = { plain = how } end
    return out
end

function dgsMergeProperties(...)
    local out = {}
    for i = 1, select("#", ...) do
        for name, entry in pairs((select(i, ...))) do out[name] = entry end
    end
    return out
end

-- 带文字的组件共有的属性
function dgsTextProperties()
    return dgsMergeProperties(
        dgsPlainProperties("paint", "textColor", "clip", "colorCoded", "wordBreak", "shadow", "textOffset", "alignment",
            "subPixelPositioning", "textRotation", "textRotationCenter", "textBackground", "textShadowIntensity"), {
        text = {
            onSet = function(instance, data) instance:setText(data) end,
            onGet = function(instance) return instance.dt.text end, dirty = false,
        },
        font = {
            onSet = function(instance, font) instance:setFont(font) end,
            onGet = function(instance) return instance.dt.font end, dirty = false,
        },
        textSize = {
            onSet = function(instance, sx, sy)
                if type(sx) == "table" then sx, sy = sx[1], sx[2] end
                instance:setTextSize(sx, sy)
            end,
            onGet = function(instance) return instance.dt.textSize end, dirty = false,
        },
    })
end

-- 带文字的组件共有的方法，写进类里用：dgsTextMethods(类)
function dgsTextMethods(class)
    class.setText = class.setText or function(self, data)
        local text = dgsTranslateSetText(self, data)
        if type(text) == "number" or type(text) == "boolean" then text = tostring(text) end
        if text == nil then text = "" end
        if self.dt.text == text and type(text) ~= "table" then return true end
        self.dt.text = text
        if self.dt.rich then self.dt.rich.source = nil end      -- 传来的可能是同一张表，里面改过了
        if type(self.dt.size.w) == "table" or type(self.dt.size.h) == "table" then self:markDirty() else self:markPaint() end
        dgsTriggerEvent("onDgsTextChange", self)
        return true
    end
    class.getText = class.getText or function(self) return self.dt.text end
    class.setFont = class.setFont or function(self, font)
        self.dt.font = dgsTranslateSetFont(self, font)
        self:markPaint()
        return true
    end
    class.getFont = class.getFont or function(self) return dgsGetElementFont(self) end
    class.setTextSize = class.setTextSize or function(self, sx, sy)
        sx = sx or 1
        sy = sy or sx
        local size = self.dt.textSize
        if size[1] == sx and size[2] == sy then return true end
        self.dt.textSize = { sx, sy }
        self:markPaint()
        return true
    end
    class.getTextSize = class.getTextSize or function(self) return self.dt.textSize[1], self.dt.textSize[2] end
    class.setTextColor = class.setTextColor or function(self, r, g, b, a)
        -- 旧版也接受 dgsLabelSetColor(元素, 颜色, true)：已经是合好的颜色
        local color = type(r) == "number" and g and g ~= true and tocolor(r, g, b, a or 255) or dgsReadColor(r)
        if not color and r then return false end
        self.dt.textColor = color
        self:markPaint()
        return true
    end
    class.getTextColor = class.getTextColor or function(self) return self.dt.textColor end
    class.setHorizontalAlign = class.setHorizontalAlign or function(self, align)
        if align ~= "left" and align ~= "center" and align ~= "right" then return false end
        self.dt.alignment = { align, self.dt.alignment[2] }
        self:markPaint()
        return true
    end
    class.getHorizontalAlign = class.getHorizontalAlign or function(self) return self.dt.alignment[1] end
    class.setVerticalAlign = class.setVerticalAlign or function(self, align)
        if align ~= "top" and align ~= "center" and align ~= "bottom" then return false end
        self.dt.alignment = { self.dt.alignment[1], align }
        self:markPaint()
        return true
    end
    class.getVerticalAlign = class.getVerticalAlign or function(self) return self.dt.alignment[2] end
    class.setClip = class.setClip or function(self, clip)
        self.dt.clip = clip and true or false
        self:markPaint()
        return true
    end
    class.getClip = class.getClip or function(self) return self.dt.clip end
    class.setWordBreak = class.setWordBreak or function(self, wordBreak)
        self.dt.wordBreak = wordBreak and true or false
        self:markPaint()
        return true
    end
    class.getWordBreak = class.getWordBreak or function(self) return self.dt.wordBreak end
    -- 接受 CSS 字符串、{ X, Y, 模糊, 颜色 }、旧版的 { X, Y, 颜色, 描边 }，或分开的参数
    class.setTextShadow = class.setTextShadow or function(self, ox, oy, color, blur)
        if type(ox) == "number" then ox = { ox, oy or 0, tonumber(blur) or 0, color or 0xB4000000 } end
        self.dt.shadow = ox or nil
        self:markPaint()
        return true
    end
    class.getTextShadow = class.getTextShadow or function(self) return self.dt.shadow end
    class.getTextExtent = class.getTextExtent or function(self) return (dgsMeasureElementText(self)) end
    class.getFontHeight = class.getFontHeight or function(self) return dxGetFontHeight(self.dt.textSize[2] or self.dt.textSize[1], dgsGetElementFont(self)) end
    return class
end

-- 生成 setXxx(平常, 悬停, 按下) / getXxx 这样的三态方法
function dgsThreeStateMethods(class, ...)
    for i = 1, select("#", ...) do
        local property = select(i, ...)
        local name = property:sub(1, 1):upper() .. property:sub(2)
        class["set" .. name] = function(self, normal, hover, click)
            self.dt[property] = type(normal) == "table" and normal or { normal, hover or normal, click or normal }
            self:markPaint()
            return true
        end
        class["get" .. name] = function(self) return self.dt[property] end
    end
end

-- 生成简单的 set/get 方法：值直接存在 dt 里
function dgsPlainMethods(class, how, ...)
    for i = 1, select("#", ...) do
        local property = select(i, ...)
        local name = property:sub(1, 1):upper() .. property:sub(2)
        class["set" .. name] = class["set" .. name] or function(self, value) return dgsSetProperty(self, property, value) end
        class["get" .. name] = class["get" .. name] or function(self) return self.dt[property] end
    end
end

-- 样式里的三态图片：悬停和按下没写就用平常的
function dgsStyleImages(style, owner, key)
    local list = style[key] or {}
    local normal = dgsCreateTextureFromStyle(nil, owner, list[1])
    return { normal, dgsCreateTextureFromStyle(nil, owner, list[2]) or normal, dgsCreateTextureFromStyle(nil, owner, list[3]) or normal }
end

--[[
================================================================================
Things shared by DGS4 components: text drawing, tristate, color transitions, common property declarations
================================================================================

Tristate: many properties accept one value or { normal, hover, pressed }. dgsPickState picks which one.

Text: dgsDrawElementText(element, ...)
  · Plain text goes straight to one dxDrawText with no objects created
  · Only segmented rich text, Arabic mixed with English, color codes combined with clipping or wrapping, and CSS shadows use richText.lua layout
]]

local type, isElement = type, isElement

-- ==================== Tristate ====================

-- 1 normal, 2 mouse over, 3 pressed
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
Color with transition: after a state change, fade from the old color to the new one over colorTransitionPeriod milliseconds.
key distinguishes several colors on the same element (background, text).
]]
function dgsTransitionColor(element, key, target)
    local dt = element.dt
    local period = dt.colorTransitionPeriod or 0
    local store = dt._transition
    if not store then store = {}; dt._transition = store end
    local item = store[key]
    if not item then
        store[key] = { target, target, 0 }          -- start color, target color, start time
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

-- Color when disabled: if disabledColor is a color use it; if true, grey it by disabledColorPercent; if false, do not change.
-- Only check whether the element itself is disabled; a disabled parent does not make children grey.
function dgsDisabledColor(element, color)
    local dt = element.dt
    if dt.enabled or not dt.disabledColor then return color end
    if type(dt.disabledColor) == "number" then return dt.disabledColor end
    local r, g, b, a = fromcolor(color)
    local grey = (r + g + b) / 3 * (dt.disabledColorPercent or 0.8)
    return tocolor(grey, grey, grey, a)
end

-- { value, value, relative } converted to pixels
function dgsResolvePair(pair, w, h)
    if not pair then return 0, 0 end
    if pair[3] then return pair[1] * w, pair[2] * h end
    return pair[1], pair[2]
end

function dgsResolveLength(value, whole)
    if type(value) ~= "table" then return value or 0 end
    return value[2] and value[1] * whole or value[1]
end

-- ==================== Fonts ====================

-- Element font: its own → the style for this component → system font
function dgsGetElementFont(element)
    local dt = element.dt
    local font = dt.font
    if font and (type(font) == "string" or isElement(font)) then return dgsCSSResolveFont(font) end
    local style = dgsStyleOf(dt.styleOwner)
    local section = dt.styleSection and style[dt.styleSection]
    return dgsCSSResolveFont(section and section.font or style.systemFontElement)
end

-- ==================== Images ====================

--[[
Draw an "image", which can be: a texture, shader, canvas, svg; a region like {texture, u, v, width, height};
a DGS draw plugin; or no image (draw a solid color). Shaders like rounded rectangles look like ordinary shader elements from outside.
]]
function dgsDrawFill(image, x, y, w, h, color, postGUI, rot, rcx, rcy)
    if color < 0 then color = color + 0x100000000 end
    if w <= 0 or h <= 0 then return end
    if gBoxFill and gBoxFill(image, x, y, w, h, color, postGUI, rot, rcx, rcy) then return end      -- rounded or gradient, see boxStyle.lua
    if color < 0x1000000 then return end      -- fully transparent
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

-- ==================== Text ====================

local COLOR_CODE = "#%x%x%x%x%x%x"

-- The old shadow is { offsetX, offsetY, color, outline, font }; the new one is a CSS string or { X, Y, blur, color }.
-- Tell them apart by whether the third item looks like a color.
function dgsIsLegacyShadow(shadow)
    if type(shadow) ~= "table" or type(shadow[1]) ~= "number" then return false end
    local third, fourth = shadow[3], shadow[4]
    if type(fourth) == "number" and fourth > 2 then return false end
    return third == nil or third < 0 or third > 0xFFFF or fourth == nil or type(fourth) == "boolean"
end

local OUTLINE4 = { 1, 1, -1, 1, -1, -1, 1, -1 }
local OUTLINE8 = { 1, 1, -1, 1, -1, -1, 1, -1, 0, 1, -1, 0, 0, -1, 1, 0 }

-- Text that cannot be drawn correctly with a single dxDrawText
function dgsNeedsRichText(element, text)
    if type(text) == "table" then return true end
    local dt = element.dt
    if dt.shadow and not dgsIsLegacyShadow(dt.shadow) or dt.textBackground then return true end
    local rtl = dgsHasRtl(text)
    if rtl and text:find("[%w%p]") then return true end      -- The system always lays out paragraphs left to right; with English, numbers and punctuation mixed in, the order is wrong
    if dt.colorCoded == false or not text:find(COLOR_CODE) then return false end
    -- dxDrawText's colorCoded cannot clip or wrap at the same time, and does not handle right-to-left text either
    return dt.colorCoded == nil or dt.clip or dt.wordBreak or rtl
end

-- dxDrawText plus an old-format shadow { offsetX, offsetY, color, outline, font }. The color already has alpha applied; pass alpha to the shadow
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

-- Box outline in old format { "in" | "center" | "out", thickness, color, left, right, top, bottom }; the last four set to false skip that side
function dgsDrawOutline(outline, x, y, w, h, alpha, scale, postGUI)
    local width = outline[2] * (scale or 1)
    local half = width / 2
    local color = applyColorAlpha(outline[3], alpha)
    -- How far to move the line center inward; how much to lengthen horizontal lines and shorten vertical lines at both ends, so the four corners connect
    local side = outline[1]
    local shift, longer, shorter = half, 0, 0
    if side == "center" then shift, longer, shorter = 0, half, half elseif side == "out" then shift, longer = -half, width end
    if outline[6] ~= false then dxDrawLine(x - longer, y + shift, x + w + longer, y + shift, color, width, postGUI) end
    if outline[7] ~= false then dxDrawLine(x - longer, y + h - shift, x + w + longer, y + h - shift, color, width, postGUI) end
    if outline[4] ~= false then dxDrawLine(x + shift, y + shorter, x + shift, y + h - shorter, color, width, postGUI) end
    if outline[5] ~= false then dxDrawLine(x + w - shift, y + shorter, x + w - shift, y + h - shorter, color, width, postGUI) end
end

-- Draw the element's text in the given rectangle using its own text properties. color has not had alpha applied.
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

    if dt.rich then dgsReleaseRichText(element) end          -- Just switched from rich text to plain text
    color = applyColorAlpha(color, alpha)
    local coded = dt.colorCoded and text:find(COLOR_CODE) and true or false
    local center = dt.textRotationCenter
    dgsDrawShadowedText(text, x, y, x + w, y + h, color, sx, sy, font, align[1], align[2], dt.clip, dt.wordBreak, postGUI, coded,
        dt.subPixelPositioning, dt.shadow, alpha, dt.textRotation, center and x + center[1], center and y + center[2])
end

-- Width and height of the text (width of one line; wrapping uses width)
function dgsMeasureElementText(element, width)
    local dt = element.dt
    local text = dt.text
    if type(text) ~= "string" and type(text) ~= "table" then text = tostring(text or "") end
    if dgsNeedsRichText(element, text) then           -- Use the same layout as when drawing
        local rich = dgsLayoutRichText(element, text, dgsGetElementFont(element), dt.textSize[1], dt.textSize[2] or dt.textSize[1], dt.wordBreak and width or nil)
        return rich.w, rich.h
    end
    return dxGetTextSize(text, dt.wordBreak and width or 0, dt.textSize[1], dt.textSize[2] or dt.textSize[1],
        dgsGetElementFont(element), dt.wordBreak and true or false, dt.colorCoded and true or false)
end

-- ==================== Common properties ====================

--[[
Declare a set of properties whose "values live directly in dt". how decides what to do after a change:
  "paint"   repaint only     "layout"  relayout then repaint     "none"  do nothing (affects behavior only)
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

-- Properties common to components with text
function dgsTextProperties()
    return dgsMergeProperties(
        dgsPlainProperties("paint", "textColor", "clip", "colorCoded", "wordBreak", "shadow", "textOffset", "alignment",
            "subPixelPositioning", "textRotation", "textRotationCenter", "textBackground", "textShadowIntensity", "linkColor"), {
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

-- Methods common to components with text, written into the class: dgsTextMethods(class)
function dgsTextMethods(class)
    class.setText = class.setText or function(self, data)
        local text = dgsTranslateSetText(self, data)
        if type(text) == "number" or type(text) == "boolean" then text = tostring(text) end
        if text == nil then text = "" end
        if self.dt.text == text and type(text) ~= "table" then return true end
        self.dt.text = text
        if self.dt.rich then self.dt.rich.source = nil end      -- The passed table may be the same table that was modified inside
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
        -- The old version also accepts dgsLabelSetColor(element, color, true): already a combined color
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
    -- Accepts a CSS string, { X, Y, blur, color }, the old { X, Y, color, outline }, or separate arguments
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

-- Generate tristate methods like setXxx(normal, hover, pressed) / getXxx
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

-- Generate simple set/get methods: values live directly in dt
function dgsPlainMethods(class, how, ...)
    for i = 1, select("#", ...) do
        local property = select(i, ...)
        local name = property:sub(1, 1):upper() .. property:sub(2)
        class["set" .. name] = class["set" .. name] or function(self, value) return dgsSetProperty(self, property, value) end
        class["get" .. name] = class["get" .. name] or function(self) return self.dt[property] end
    end
end

-- Tristate images in styles: hover and pressed fall back to normal when not specified
function dgsStyleImages(style, owner, key)
    local list = style[key] or {}
    local normal = dgsCreateTextureFromStyle(nil, owner, list[1])
    return { normal, dgsCreateTextureFromStyle(nil, owner, list[2]) or normal, dgsCreateTextureFromStyle(nil, owner, list[3]) or normal }
end

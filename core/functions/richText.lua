--[[
================================================================================
DGS4 rich text: text in labels, buttons and similar elements that cannot be drawn with one dxDrawText
================================================================================

common.lua's dgsDrawElementText first checks whether text can go straight to dxDrawText, and only uses this otherwise:
multiple segments, color codes combined with clipping or wrapping, Arabic mixed with English and digits, CSS shadows or background.
Wrapping, right-to-left and images are in textLayout.lua; alignment, shadows and rotation are handled here.

One dt.rich per element:
  source, coded      which text is laid out; reparsed when it changes
  paragraphs         textLayout paragraphs, plus a y (distance from the top)
  base, wrap         font, scale and width used for layout
  w, h               size after layout
  hasLink            whether any style has a link; a link is a style.link target string and its shared linkRef
  boxX, boxY, ...    where the last draw put the text box, relative to the element (for link hit testing)
  own                styles with their own shadow: { style, ... }
  textures           blurred shadow textures, keyed by style/which shadow
]]

local floor, ceil, max, min, huge = math.floor, math.ceil, math.max, math.min, math.huge

local function split(text, spans)
    if not text:find("\n", 1, true) then return { dgsParagraph(text, spans) } end
    local out, at, k = {}, 0, 1                 -- at: how many characters came before
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local count, mine = dgsUtf8Length(line), nil
        for i = k, spans and #spans or 0 do
            local span = spans[i]
            if span[1] > at + count then break end
            if span[2] > at then
                mine = mine or {}
                mine[#mine + 1] = { max(span[1] - at, 1), min(span[2] - at, count), span[3] }
                if mine[#mine][2] < mine[#mine][1] then mine[#mine] = nil end
            end
            k = i
        end
        out[#out + 1] = dgsParagraph(line, mine and mine[1] and mine or nil)
        at = at + count + 1
    end
    return out
end

local function dropTextures(rich)
    for _, entry in pairs(rich.textures or {}) do
        if isElement(entry.texture) then destroyElement(entry.texture) end
    end
    rich.textures = nil
end

function dgsReleaseRichText(element)
    local rich = element.dt.rich
    if not rich then return end
    local hadLink, hadHover = rich.hasLink, element.dt.linkHoverRef
    dropTextures(rich)
    element.dt.rich = nil
    if hadHover then
        element.dt.linkHoverRef = nil
    end
    if (hadLink or hadHover) and (hadHover or gElementState and gElementState.hovered == element) then
        gHoverStale = true
    end
end

-- Laid-out rich text. No wrapping when width is nil
function dgsLayoutRichText(element, text, font, sx, sy, width)
    local rich = element.dt.rich
    local coded = element.dt.colorCoded ~= false
    if not rich then rich = {}; element.dt.rich = rich end
    if rich.source ~= text or rich.coded ~= coded then
        local plain, spans
        if type(text) == "table" then plain, spans = dgsParseRichText(text, coded)
        elseif coded then plain, spans = dgsParseColorCodes(text)
        else plain = tostring(text) end
        rich.source, rich.coded, rich.base = text, coded, nil
        rich.paragraphs = split(plain, spans)
        dropTextures(rich)
        rich.own = nil
        local hadLink, hadHover = rich.hasLink, element.dt.linkHoverRef
        rich.hasLink = nil
        if hadHover then element.dt.linkHoverRef = nil end
        for _, span in ipairs(spans or {}) do
            if span[3].shadow then rich.own = rich.own or {}; rich.own[#rich.own + 1] = span[3] end
            if span[3].link then rich.hasLink = true end
        end
        if (hadLink or rich.hasLink) and (hadHover or gElementState and gElementState.hovered == element) then
            gHoverStale = true
        end
    end
    local base = rich.base
    if base and base.font == font and base.sx == sx and base.sy == sy and rich.wrap == width then return rich end
    base = { font = font, sx = sx, sy = sy }
    rich.base, rich.wrap, rich.stale = base, width, true
    local w, h = 0, 0
    for _, p in ipairs(rich.paragraphs) do
        local lines = dgsLayoutParagraph(p, width, base, "word")
        for i, line in ipairs(lines) do
            if i < #lines then          -- Spaces at a line break do not count toward that line, so right/center alignment lines up
                while line.to > line.from and dgsParagraphSlice(p, line.to, line.to) == " " do line.to = line.to - 1 end
            end
            w = max(w, dgsLineWidth(p, line, base))
        end
        p.y, h = h, h + p.height
    end
    rich.w, rich.h = w, h
    return rich
end

--[[
The link under a point on the element's drawing plane. Returns its target and linkRef, or nil.
Only called while the mouse is over an element whose rich text has links, so the search stays small:
find the line by its vertical range, then the run by its laid-out horizontal range (bidi order is already applied).
Overflowing text is clickable where it is visible inside the element; only a clipping element cuts it off.
]]
function dgsTextLinkAt(element, sx, sy)
    local dt = element.dt
    local rich = dt.rich
    if not rich or not rich.hasLink or not rich.source or not rich.boxX then return nil end
    local lx, ly = element:screenToLocal(sx, sy)
    if not lx then return nil end
    local boxX, boxY, boxW, boxH = rich.boxX, rich.boxY, rich.boxW, rich.boxH
    local rotation = dt.textRotation
    if rotation and rotation ~= 0 then
        local center = dt.textRotationCenter
        local cx, cy = boxX + (center and center[1] or boxW / 2), boxY + (center and center[2] or boxH / 2)
        local rad = math.rad(-rotation)
        local cos, sin = math.cos(rad), math.sin(rad)
        local dx, dy = lx - cx, ly - cy
        lx, ly = cx + dx * cos - dy * sin, cy + dx * sin + dy * cos
    end
    if dt.clip and (lx < boxX or ly < boxY or lx > boxX + boxW or ly > boxY + boxH) then return nil end
    lx, ly = lx - boxX, ly - boxY
    local paragraphs = rich.paragraphs
    local space = boxH - rich.h
    if space < 0 and (paragraphs[2] or paragraphs[1].lines[2]) then space = 0 end
    local y = 0
    if rich.alignY == "center" then y = floor(space / 2) elseif rich.alignY == "bottom" then y = space end
    local base = rich.base
    for i = 1, #paragraphs do
        local p = paragraphs[i]
        local lines = p.lines
        for k = 1, #lines do
            local line = lines[k]
            local top = y + p.y + line.y
            if ly < top then return nil end
            if ly < top + line.h then
                local width = dgsLineWidth(p, line, base)
                local left = 0
                if rich.alignX == "center" then left = floor((boxW - width) / 2) elseif rich.alignX == "right" then left = boxW - width end
                lx = lx - left
                if lx < 0 or lx >= width then return nil end
                local runs = dgsLineRuns(p, line, base)
                for r = 1, #runs do
                    local run = runs[r]
                    local style = run.style
                    if style and style.link and lx >= run.x and lx < run.x + run.w then return style.link, style.linkRef end
                end
                return nil
            end
        end
    end
    return nil
end

-- Update the hovered link used for the underline; returns its target while the mouse is over one.
function dgsUpdateTextLinkHover(element, sx, sy)
    local target, ref = dgsTextLinkAt(element, sx, sy)
    local dt = element.dt
    if dt.linkHoverRef ~= ref then
        dt.linkHoverRef = ref
        element:markPaint()
    end
    return target
end

-- Draw all lines per alignment. L, T, R, B are the visible bounds
local function drawLines(rich, x, y, w, h, alignX, alignY, L, T, R, B, options)
    local paragraphs, base = rich.paragraphs, rich.base
    local space = h - rich.h
    if space < 0 and (paragraphs[2] or paragraphs[1].lines[2]) then space = 0 end       -- When multiple lines do not fit, show from the top
    if alignY == "center" then y = y + floor(space / 2) elseif alignY == "bottom" then y = y + space end
    for i = 1, #paragraphs do
        local p = paragraphs[i]
        for k = 1, #p.lines do
            local line = p.lines[k]
            local top = y + p.y + line.y
            if top >= B then return end
            if top + line.h > T then
                local left = x
                if alignX == "center" then left = x + floor((w - line.w) / 2) elseif alignX == "right" then left = x + w - line.w end
                dgsDrawLine(p, line, left, top, base, L, T, R, B, options)
            end
        end
    end
end

-- One shadow. only is which style of characters to draw; false means characters without their own shadow
local function drawShadow(rich, key, spec, only, x, y, w, h, alignX, alignY, L, T, R, B, options, intensity)
    if spec.blur <= 0 then
        drawLines(rich, x + spec.x, y + spec.y, w, h, alignX, alignY, L, T, R, B,
            { tint = spec.color, only = only, alpha = options.alpha, postGUI = options.postGUI, rotation = options.rotation, cx = options.cx, cy = options.cy })
        return
    end
    -- Blurred: draw text as a white silhouette, blur it and store as a texture. Reuse as long as the text is unchanged
    rich.textures = rich.textures or {}
    local entry = rich.textures[key]
    if not entry or entry.blur ~= spec.blur or entry.intensity ~= intensity or entry.w ~= w or entry.h ~= h or entry.version ~= rich.version or entry.texture and not isElement(entry.texture) then
        if entry and isElement(entry.texture) then destroyElement(entry.texture) end
        local pad = ceil(spec.blur) + 4
        local sheetW, sheetH = ceil(max(w, rich.w)) + pad * 2, ceil(max(h, rich.h)) + pad * 2
        local extra = (sheetW - pad * 2 - w) / 2        -- When the text is wider than the box, extend on both sides
        local texture = dgsBlurText(sheetW, sheetH, spec.blur, intensity, function()
            drawLines(rich, pad + (alignX == "center" and extra or alignX == "right" and extra * 2 or 0), pad, w, h, alignX, alignY, 0, 0, sheetW, sheetH, { tint = 0xFFFFFFFF, only = only })
        end)
        entry = { texture = texture, blur = spec.blur, intensity = intensity, w = w, h = h, version = rich.version, sheetW = sheetW, sheetH = sheetH,
            dx = -pad - (alignX == "center" and extra or alignX == "right" and extra * 2 or 0), dy = -pad }
        rich.textures[key] = entry
    end
    if not entry.texture then return end
    local left, top = x + spec.x + entry.dx, y + spec.y + entry.dy
    local cx, cy = options.cx and options.cx - left - entry.sheetW / 2 or 0, options.cy and options.cy - top - entry.sheetH / 2 or 0
    local color = applyColorAlpha(spec.color, options.alpha)
    if L > left or T > top or R < left + entry.sheetW or B < top + entry.sheetH then
        if options.rotation then return end
        local x1, y1, x2, y2 = max(left, L), max(top, T), min(left + entry.sheetW, R), min(top + entry.sheetH, B)
        if x2 > x1 and y2 > y1 then dxDrawImageSection(x1, y1, x2 - x1, y2 - y1, x1 - left, y1 - top, x2 - x1, y2 - y1, entry.texture, 0, 0, 0, color, options.postGUI) end
        return
    end
    dxDrawImage(left, top, entry.sheetW, entry.sheetH, entry.texture, options.rotation or 0, cx, cy, color, options.postGUI)
end

-- The element's own CSS shadows, parsed list; legacy format does not count
local function shadowList(rich, shadow)
    if rich.shadowSource ~= shadow then
        rich.shadowSource = shadow
        rich.shadows = not dgsIsLegacyShadow(shadow) and dgsTextShadow.parseText(shadow) or nil
    end
    return rich.shadows
end

--[[
Draw inside the x, y, w, h box. color does not have alpha applied; alpha is the opacity.
Alignment, clipping, wrapping, shadow, rotation and background all follow the element's own properties.
]]
function dgsDrawRichText(element, text, x, y, w, h, color, alpha, font, sx, sy)
    local dt = element.dt
    local rich = dgsLayoutRichText(element, text, font, sx, sy, dt.wordBreak and w or nil)
    local alignX, alignY = dt.alignment[1], dt.alignment[2]
    local L, T, R, B = -huge, -huge, huge, huge
    if dt.clip then L, T, R, B = x, y, x + w, y + h end
    if rich.stale or rich.alignX ~= alignX or rich.alignY ~= alignY then       -- Rebuild blurred shadow textures
        rich.stale, rich.alignX, rich.alignY, rich.version = nil, alignX, alignY, (rich.version or 0) + 1
    end
    if rich.hasLink then
        local pos = dt.cache.position
        if pos then rich.boxX, rich.boxY, rich.boxW, rich.boxH = x - pos.x, y - pos.y, w, h end
    end

    local options = { color = color, alpha = alpha, postGUI = dt.postGUI }
    if rich.hasLink then options.linkColor, options.hoverLinkRef = dt.linkColor, dt.linkHoverRef end
    local rotation = dt.textRotation
    if rotation and rotation ~= 0 then
        local center = dt.textRotationCenter
        options.rotation = rotation
        options.cx, options.cy = center and x + center[1] or x + w / 2, center and y + center[2] or y + h / 2
    end
    if dt.textBackground then
        local left = alignX == "center" and floor((w - rich.w) / 2) or alignX == "right" and w - rich.w or 0
        local top = alignY == "center" and floor((h - rich.h) / 2) or alignY == "bottom" and h - rich.h or 0
        dgsDrawTextBackground(x + left, y + top, rich.w, rich.h, L, T, R, B, applyColorAlpha(dt.textBackground, alpha), options)
    end
    local shadow = dt.shadow
    if shadow and dgsIsLegacyShadow(shadow) then options.shadow = shadow end
    local list = shadowList(rich, shadow)
    local intensity = dt.textShadowIntensity or 1
    for i = list and #list or 0, 1, -1 do       -- Earlier-written ones go on top, so draw in reverse
        drawShadow(rich, i, list[i], rich.own and false, x, y, w, h, alignX, alignY, L, T, R, B, options, intensity)
    end
    for k, style in ipairs(rich.own or {}) do
        for i = #style.shadow, 1, -1 do
            drawShadow(rich, k .. "/" .. i, style.shadow[i], style, x, y, w, h, alignX, alignY, L, T, R, B, options, intensity)
        end
    end
    drawLines(rich, x, y, w, h, alignX, alignY, L, T, R, B, options)
end

--[[
================================================================================
DGS4 render pipeline: draw-command cache + flat draw list + shared clip canvases
================================================================================

Each frame is split into three stages; the first two run only when something changed:

  1. Layout  dgsUpdateDirtyElements   only elements marked markDirty (position, size, alpha, visibility)
  2. Paint   dgsPaint                 calls render() only on elements whose appearance changed, recording their dx* calls
                                      as a command list (self.ops outside dt); this step does not draw for real
  3. Replay  dgsReplay                draws the commands one by one according to the flat draw list

So a static UI only runs stage 3 each frame: no property checks, no color math, no new tables.
Moving position only (scrolling, dragging, translation animation) does not repaint either; replay just adds an offset to coordinates.

Recording happens at the dx* layer: a component's render() writes dxDrawImage / dxDrawText as usual and does not need to know
whether it is recording or drawing directly.

Cache levels:
  0  direct draw      elements whose content changes every frame (BlurBox, screen sampling, custom drawing, ...)
  1  command cache   default; no VRAM
  2  canvas cache    things that need an off-screen pass, like text shadows and rounded corners (elementShadow, richText)
  Clipping            containers like scroll panes: draw directly when content does not overflow; when it does, all containers share one
                     screen-sized canvas (one more per nesting level), instead of one canvas per container.
================================================================================
]]

-- Native functions. Below, global functions with the same names are replaced by "recordable" versions; files loaded afterward use the new versions.
local rawRect, rawImage, rawSection = dxDrawRectangle, dxDrawImage, dxDrawImageSection
local rawText, rawLine = dxDrawText, dxDrawLine
local rawBlend, rawTarget = dxSetBlendMode, dxSetRenderTarget
local rawShaderValue = dxSetShaderValue
local type, unpack, isElement, getElementType = type, unpack, isElement, getElementType
local pcall, tostring, floor = pcall, tostring, math.floor

-- Commands: an id followed by a fixed number of arguments, all in one array.
local OP_RECT, OP_IMAGE, OP_SHADER, OP_SECTION = 1, 2, 3, 4
local OP_TEXT, OP_LINE, OP_BLEND, OP_CALL, OP_ANY, OP_PROVIDER, OP_PLAIN_TEXT = 5, 6, 7, 8, 9, 10, 11

-- The command list currently recording; nil means draw directly
local rec = nil
-- When switching to an off-screen canvas mid-recording, save rec here first: off-screen content must be drawn immediately, not recorded
local suspended = nil
-- During replay, the current canvas and its default blend mode
local target, baseBlend = nil, "blend"
-- Whether any non-translatable command occurred during drawing
local fixedPosition = false

-- ==================== Recordable dx functions ====================

local STILL = { texture = true, svg = true }        -- Images whose content does not change by themselves

-- Which elements drew this image: when the image is deleted make them repaint, otherwise every frame would error
local weakKeys = { __mode = "k" }
local imageUsers = setmetatable({}, weakKeys)
local recorded          -- The element currently recording
local function noteImage(image)
    local users = imageUsers[image]
    if not users then users = setmetatable({}, weakKeys); imageUsers[image] = users end
    users[recorded] = true
end
addEventHandler("onClientElementDestroy", root, function()
    local users = imageUsers[source]
    if not users then return end
    imageUsers[source] = nil
    for element in pairs(users) do if element.dt.valid then element:markPaint() end end
end, true, "low")

function dxDrawRectangle(x, y, w, h, color, postGUI, subPixel)
    local ops = rec
    if not ops then
        return rawRect(x, y, w, h, color or 0xFFFFFFFF, postGUI and not target or false, subPixel or false)
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4] = OP_RECT, x, y, w
    ops[n + 5], ops[n + 6], ops[n + 7], ops[n + 8] = h, color or 0xFFFFFFFF, postGUI or false, subPixel or false
    ops.n = n + 8
    return true
end

function dxDrawImage(x, y, w, h, image, rot, rx, ry, color, postGUI)
    local ops = rec
    if not ops then
        return rawImage(x, y, w, h, image, rot or 0, rx or 0, ry or 0, color or 0xFFFFFFFF, postGUI and not target or false)
    end
    local n = ops.n
    local code = OP_IMAGE
    if type(image) == "userdata" then
        if not isElement(image) then return false end
        noteImage(image)
        local kind = getElementType(image)
        if kind == "shader" then code = OP_SHADER end
        -- Other people's shaders, canvases and web pages can change at any time; our own draw plugins (rounded corners, gradients, ...) do not
        if not STILL[kind] and dgsGetPluginType(image) == kind then ops.live = true end
    end
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5], ops[n + 6] = code, x, y, w, h, image
    ops[n + 7], ops[n + 8], ops[n + 9], ops[n + 10], ops[n + 11] = rot or 0, rx or 0, ry or 0, color or 0xFFFFFFFF, postGUI or false
    ops.n = n + 11
    return true
end

function dxDrawImageSection(x, y, w, h, u, v, us, vs, image, rot, rx, ry, color, postGUI)
    local ops = rec
    if not ops then
        return rawSection(x, y, w, h, u, v, us, vs, image, rot or 0, rx or 0, ry or 0, color or 0xFFFFFFFF, postGUI and not target or false)
    end
    if type(image) == "userdata" then
        if not isElement(image) then return false end
        noteImage(image)
        if not STILL[getElementType(image)] then ops.live = true end
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5] = OP_SECTION, x, y, w, h
    ops[n + 6], ops[n + 7], ops[n + 8], ops[n + 9], ops[n + 10] = u, v, us, vs, image
    ops[n + 11], ops[n + 12], ops[n + 13], ops[n + 14], ops[n + 15] = rot or 0, rx or 0, ry or 0, color or 0xFFFFFFFF, postGUI or false
    ops.n = n + 15
    return true
end

--[[
Draw things that "swap their own texture" (animated images, online images): image is a DGS object; during replay it is asked image:getDrawTexture() every frame,
and not drawn while it is absent, so elements using it do not need to repaint when the texture changes. Colors in the texture must already have alpha multiplied in.
The arguments are the same as a draw function for dgsRegisterCustomTexture, so it can be registered directly.
]]
local function drawProvided(image, x, y, w, h, u, v, us, vs, rot, rx, ry, color, postGUI)
    local texture = image.dt.valid and image:getDrawTexture()
    if not texture then return end
    rawBlend("add")
    if u then rawSection(x, y, w, h, u, v, us, vs, texture, rot, rx, ry, color, postGUI)
    else rawImage(x, y, w, h, texture, rot, rx, ry, color, postGUI) end
    rawBlend(baseBlend)
end

function dgsDrawProvider(x, y, w, h, u, v, us, vs, image, rot, rx, ry, color, postGUI)
    image = dgsResolveInstanceStrict(image)
    color = color or 0xFFFFFFFF
    local a = color >= 0 and floor(color / 0x1000000) % 256 or floor((color + 0x100000000) / 0x1000000)
    if a < 255 then
        local r, g, b = floor(color / 65536) % 256, floor(color / 256) % 256, color % 256
        color = tocolor(floor(r * a / 255 + 0.5), floor(g * a / 255 + 0.5), floor(b * a / 255 + 0.5), a)
    end
    local ops = rec
    if not ops then
        drawProvided(image, x, y, w, h, u, v, us, vs, rot or 0, rx or 0, ry or 0, color, postGUI and not target or false)
        return true
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5] = OP_PROVIDER, x, y, w, h
    ops[n + 6], ops[n + 7], ops[n + 8], ops[n + 9], ops[n + 10] = u or false, v or false, us or false, vs or false, image
    ops[n + 11], ops[n + 12], ops[n + 13], ops[n + 14], ops[n + 15] = rot or 0, rx or 0, ry or 0, color, postGUI or false
    ops.n, ops.live = n + 15, true
    return true
end

local aliases = dgsFontAliases

-- Bold text of a font without a bold face: copies next to each other (font.lua). Returns the font to draw the text itself with
local function drawCopies(alias, text, l, t, r, b, color, sx, sy, ax, ay, clip, wrap, ...)
    local font = alias.font
    if alias.thick then
        local reach, count = dgsFont.getSteps(font)
        for i = 1, count do
            local step, left, right = floor(reach * i / count + 0.5), l, r
            -- MTA divides positions by the scale and rounds them down, so only multiples of the scale really move the text;
            -- the hundredth keeps 25.9999 from becoming 25. The box only gets smaller, so that clipping still works;
            -- but wrapped text needs its width
            if wrap then left, right = l + (step + 0.01) * sx, r + (step + 0.01) * sx
            elseif ax == "right" then right = r - (step - 0.01) * sx
            elseif ax == "center" then left = l + (2 * step + 0.01) * sx
            else left = l + (step + 0.01) * sx end
            dxDrawText(text, left, t, right, b, color, sx, sy, font, ax, ay, clip, wrap, ...)
        end
    end
    return font
end

-- MTA's dxDrawText has two forms: one scale number, or two numbers for X and Y. They are normalized to two here.
function dxDrawText(text, l, t, r, b, color, sx, sy, font, ax, ay, clip, wrap, postGUI, coded, sub, rot, rcx, rcy, spacing, ...)
    if type(sy) ~= "number" and sy ~= nil then
        return dxDrawText(text, l, t, r, b, color, sx, sx or 1, sy, font, ax, ay, clip, wrap, postGUI, coded, sub, rot, rcx, rcy, spacing)
    end
    r, b = r or l, b or t
    sx = sx or 1
    sy = sy or sx
    font = font or "default"
    if aliases[font] then
        font = drawCopies(aliases[font], text, l, t, r, b, color, sx, sy, ax or "left", ay, clip, wrap, postGUI, coded, sub, rot, rcx, rcy, spacing)
    end
    local ops = rec
    if not ops then
        return rawText(text, l, t, r, b, color or 0xFFFFFFFF, sx, sy, font, ax or "left", ay or "top",
            clip or false, wrap or false, postGUI and not target or false, coded or false, sub or false,
            rot or 0, rcx or 0, rcy or 0, spacing or 0)
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5], ops[n + 6] = OP_TEXT, text, l, t, r, b
    ops[n + 7], ops[n + 8], ops[n + 9], ops[n + 10], ops[n + 11], ops[n + 12] = color or 0xFFFFFFFF, sx, sy, font, ax or "left", ay or "top"
    ops[n + 13], ops[n + 14], ops[n + 15], ops[n + 16], ops[n + 17] = clip or false, wrap or false, postGUI or false, coded or false, sub or false
    ops[n + 18], ops[n + 19], ops[n + 20], ops[n + 21] = rot or 0, rcx or 0, rcy or 0, spacing or 0
    ops.n = n + 21
    return true
end

-- Laid-out single-line text: wrapping, color codes, rotation and subpixel are already unnecessary.
-- The hot path avoids dxDrawText's overload/default dispatch and does not record a fixed list of arguments.
function dgsDrawPlainText(text, l, t, r, b, color, sx, sy, font, ax, ay, clip, postGUI)
    font = font or "default"
    if aliases[font] then font = drawCopies(aliases[font], text, l, t, r, b, color, sx, sy, ax or "left", ay, clip, false, postGUI) end
    local ops = rec
    if not ops then
        return rawText(text, l, t, r, b, color, sx, sy, font, ax or "left", ay, clip or false, false,
            postGUI and not target or false, false)
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5], ops[n + 6] = OP_PLAIN_TEXT, text, l, t, r, b
    ops[n + 7], ops[n + 8], ops[n + 9], ops[n + 10], ops[n + 11], ops[n + 12] = color, sx, sy, font, ax or "left", ay
    ops[n + 13], ops[n + 14] = clip or false, postGUI or false
    ops.n = n + 14
    return true
end

function dxDrawLine(x1, y1, x2, y2, color, width, postGUI)
    local ops = rec
    if not ops then
        return rawLine(x1, y1, x2, y2, color or 0xFFFFFFFF, width or 1, postGUI and not target or false)
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4] = OP_LINE, x1, y1, x2
    ops[n + 5], ops[n + 6], ops[n + 7], ops[n + 8] = y2, color or 0xFFFFFFFF, width or 1, postGUI or false
    ops.n = n + 8
    return true
end

function dxSetBlendMode(mode)
    local ops = rec
    if not ops then
        -- "blend" means "restore normal drawing"; when drawing onto a canvas the normal way is different
        return rawBlend(mode == "blend" and not suspended and baseBlend or mode)
    end
    local n = ops.n
    ops[n + 1], ops[n + 2] = OP_BLEND, mode
    ops.n = n + 2
    return true
end

function dxSetShaderValue(shader, name, ...)
    local ops = rec
    if not ops then return rawShaderValue(shader, name, ...) end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3] = OP_ANY, rawShaderValue, { n = select("#", ...) + 2, shader, name, ... }
    ops.n = n + 3
    return true
end

-- Applied immediately, not recorded as a command. Used for shaders used in only one place and parameters that change when drawn content changes, so replay does not set them every frame
dgsSetShaderValueNow = rawShaderValue

-- Switch to an off-screen canvas: following content is drawn immediately; switching back (empty arguments) resumes recording, or returns to the replay canvas
function dxSetRenderTarget(rt, clear)
    if rt then
        if rec then suspended, rec = rec, nil end
        return rawTarget(rt, clear or false)
    end
    if suspended then rec, suspended = suspended, nil end
    rawBlend(rec and "blend" or baseBlend)
    if target then return rawTarget(target, false) end
    return rawTarget()
end

-- Other draw functions are rare; arguments are stored as a table as is
local function wrapRare(name)
    local raw = _G[name]
    if type(raw) ~= "function" then return end
    _G[name] = function(...)
        local ops = rec
        if not ops then return raw(...) end
        local n = ops.n
        ops[n + 1], ops[n + 2], ops[n + 3] = OP_ANY, raw, { n = select("#", ...), ... }
        ops.n = n + 3
        ops.live, fixedPosition = true, true
        return true
    end
end
for _, name in ipairs({ "dxDrawCircle", "dxDrawPrimitive", "dxDrawMaterialPrimitive", "dxDrawPrimitive3D",
    "dxDrawMaterialPrimitive3D", "dxDrawLine3D", "dxDrawMaterialLine3D", "dxDrawMaterialSectionLine3D",
    "dxUpdateScreenSource", "dxSetShaderTransform", "dxSetShaderTessellation" }) do
    wrapRare(name)
end

-- Record a function call; when replay reaches it, execute fn(a, b, c). When drawing directly, execute immediately.
function dgsDrawCall(fn, a, b, c)
    local ops = rec
    if not ops then return fn(a, b, c) end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5] = OP_CALL, fn, a or false, b or false, c or false
    ops.n = n + 5
    ops.live, fixedPosition = true, true
end

function dgsIsRecording() return rec ~= nil end

-- Things to do each frame before drawing the UI (take new typed characters, back-end part of custom drawing, etc.)
gBeforeRender = {}

-- After this element is drawn it still keeps changing (cursor blink, color transition, slider moving); draw it again next frame
gLiveElements = {}
function dgsRequestFrame(element) gLiveElements[element] = true end

-- ==================== Paint (only elements that changed) ====================

-- Types that can record commands. Types not listed draw directly every frame, as before.
gRetainedTypes = {
    ["dgs-element2d"] = true, ["dgs-button"] = true, ["dgs-label"] = true, ["dgs-image"] = true,
    ["dgs-line"] = true, ["dgs-checkbox"] = true, ["dgs-radiobutton"] = true, ["dgs-switchbutton"] = true,
    ["dgs-progressbar"] = true, ["dgs-scrollbar"] = true, ["dgs-scrollpane"] = true, ["dgs-window"] = true,
    ["dgs-edit"] = true, ["dgs-memo"] = true, ["dgs-roundedrect"] = true, ["dgs-circle"] = true,
    ["dgs-gridlist"] = true, ["dgs-tabpanel"] = true, ["dgs-tab"] = true, ["dgs-tabstrip"] = true, ["dgs-tabheader"] = true, ["dgs-combobox"] = true, ["dgs-combobox-Box"] = true,
    ["dgs-menu"] = true, ["dgs-detectarea"] = true, ["dgs-scalepane"] = true, ["dgs-effectview"] = true, ["dgs-browser"] = true, ["dgs-table"] = true, ["dgs-gridview"] = true, ["dgs-selector"] = true,
}

gPaintList = {}
gStyleHook = false          -- set by styleSheet.lua once a style sheet is in use
gBoxFill = false            -- dgsBoxStyle.fill while an element with rounded corners or a gradient is painted
local painting = {}

function dgsMarkElementPaint(element)
    gPaintList[element] = true
end

local function drawContent(element)
    local dt = element.dt
    if dt.boxShadow and dgsElementShadow then
        local c = dt.cache
        if c.size.w > 0 and c.size.h > 0 then
            dgsElementShadow.draw(element, c.position.x, c.position.y, c.size.w, c.size.h)
        end
    end
    local box = dt.box or element.insideBox and element:insideBox()
    if box then
        gBoxFill = dgsBoxStyle.fill
        dgsBoxStyle.begin(element, box)
        element:render()
        gBoxFill = false
        dgsBoxStyle.finish(element, box)
    else
        element:render()
    end
    local shape = dt.dgsCollider and dgsResolveInstanceStrict(dt.dgsCollider)
    if shape and shape.dt.debugMode then shape:drawPreview(element) end
end

function dgsPaintElement(element)
    local ops = element.ops
    local old = 0
    if ops then old = ops.n else ops = { n = 0 }; element.ops = ops end
    ops.n, ops.live = 0, false
    fixedPosition = false
    rec, recorded = ops, element
    local ok, err = pcall(drawContent, element)
    if suspended then       -- On error it may still be on an off-screen canvas
        suspended = nil
        rawTarget()
    end
    rec = nil
    if not ok then
        ops.n, gBoxFill = 0, false
        outputDebugString("[DGS4] " .. tostring(element.dt.type) .. " 绘制出错: " .. tostring(err), 2)
    end
    for i = ops.n + 1, old do ops[i] = nil end   -- Release old string and texture references
    ops.fixed = fixedPosition
    local position = element.dt.cache.position
    ops.x, ops.y = position.x, position.y
    gRenderStats.elementsPainted = gRenderStats.elementsPainted + 1
end

function dgsPaint()
    if next(gPaintList) == nil then return end
    local list = gPaintList
    gPaintList = painting
    painting = list
    for element in pairs(list) do
        list[element] = nil
        local dt = element.dt
        if dt.valid then
            if dt.cache.visible and gRetainedTypes[dt.type] then
                dgsPaintElement(element)
            else
                element.ops = nil    -- Invisible ones are not drawn; wait until shown
            end
            local surface = dgsFindSurface(element)
            if surface then surface.redraw = true end
        end
    end
end

-- ==================== Flat draw list ====================

--[[
In flat every two entries are one item: [kind, object].
  1 replay commands   2 draw directly   3 enter clipping (object is the container)   4 leave clipping   5 elements with a custom draw function
  6 notify external resources after drawing (onDgsElementRender)
Only rebuilt after the tree structure, visibility or layout changes.
]]
local flat, flatN = {}, 0
gTreeChanged = true         -- Structure, order or visibility changed
gLayoutChanged = true       -- Some element moved or changed size
gClipInUse = false          -- There are clipping containers: after contents move, visibility must be re-evaluated
local canvases = {}         -- In the draw list being built, elements with their own canvas (scale panes)

local function push(kind, object)
    flat[flatN + 1], flat[flatN + 2] = kind, object
    flatN = flatN + 2
end

-- Whether any child overflows the container's visible area (only overflow needs a canvas)
local function crosses(element, x1, y1, x2, y2)
    local children = element.children
    if not children then return false end
    for i = 1, #children do
        local child = children[i]
        local dt = child.dt
        local c = dt.cache
        if c.visible and not dt.outsideClip then
            local px, py = c.position.x, c.position.y
            local px2, py2 = px + c.size.w, py + c.size.h
            if dt.paintOverflow then px, py, px2, py2 = child:getPaintBounds() end
            if px2 > x1 and py2 > y1 and px < x2 and py < y2
                and (px < x1 or py < y1 or px2 > x2 or py2 > y2) then return true end
            if crosses(child, x1, y1, x2, y2) then return true end
        end
    end
    return false
end

local function flatten(element, x1, y1, x2, y2)
    local dt = element.dt
    local cache = dt.cache
    if not cache.visible then return end
    local position, size = cache.position, cache.size

    local custom = element.customRenderers
    if custom and (custom.preRender or custom.render or custom.postRender) then
        push(5, element)
    elseif not position or not x1 or dt.paintOverflow
        or (position.x < x2 and position.y < y2 and position.x + size.w > x1 and position.y + size.h > y1) then
        if gRetainedTypes[dt.type] then
            if not element.ops then dgsMarkElementPaint(element) end
            push(1, element)
        else
            push(2, element)
        end
    end
    if dt.renderEventCall then push(6, element) end

    local children = element.children
    if not children then return end
    if dt.ownsChildren then         -- Contents are drawn on its own canvas; only the scrollbar is here
        if element.refresh then canvases[#canvases + 1] = element end
        for i = 1, #children do
            if children[i].dt.outsideClip then flatten(children[i], x1, y1, x2, y2) end
        end
        return
    end

    local clip = cache.clip
    if clip then
        gClipInUse = true
        local cx1, cy1, cx2, cy2 = clip[1], clip[2], clip[3], clip[4]
        if x1 then
            if cx1 < x1 then cx1 = x1 end
            if cy1 < y1 then cy1 = y1 end
            if cx2 > x2 then cx2 = x2 end
            if cy2 > y2 then cy2 = y2 end
        end
        if cx2 > cx1 and cy2 > cy1 then
            local need = clip.always or crosses(element, clip[1], clip[2], clip[3], clip[4])
            if need then push(3, element) end
            for i = 1, #children do
                if not children[i].dt.outsideClip then flatten(children[i], cx1, cy1, cx2, cy2) end
            end
            if need then push(4, element) end
        end
        for i = 1, #children do     -- Scrollbars are not inside the clipped area; they are drawn above the content
            if children[i].dt.outsideClip then flatten(children[i], x1, y1, x2, y2) end
        end
    else
        for i = 1, #children do flatten(children[i], x1, y1, x2, y2) end
    end
end

local shownCanvases = {}
function dgsBuildFlatList()
    gTreeChanged, gClipInUse = false, false
    local old = flatN
    flatN, canvases = 0, {}
    local roots = dgsGetRootElements()
    for i = 1, #roots do flatten(roots[i]) end
    shownCanvases = canvases
    for i = flatN + 1, old do flat[i] = nil end
end

-- ==================== Clip canvases ====================

local sheets = {}       -- One canvas per nesting level, used in turns by all clipping containers. At least screen-sized, grows when drawing onto a larger canvas
local stack, depth = {}, 0
local screenW, screenH = guiGetScreenSize()
local sheetW, sheetH = screenW, screenH

local function openClip()
    depth = depth + 1
    local sheet = sheets[depth]
    if isElement(sheet) and (sheetW > screenW or sheetH > screenH) then
        local w, h = dxGetMaterialSize(sheet)
        if w < sheetW or h < sheetH then destroyElement(sheet) end
    end
    if not isElement(sheet) then
        sheet = dxCreateRenderTarget(sheetW, sheetH, true)
        sheets[depth] = sheet or nil
    end
    stack[depth] = target or false
    if not sheet then return end        -- Out of VRAM: no clipping, draw directly on the previous layer
    target, baseBlend = sheet, "modulate_add"
    rawTarget(sheet, true)
    rawBlend(baseBlend)
end

local function closeClip(element)
    local sheet = target
    target = stack[depth] or nil
    depth = depth - 1
    if sheet == target or not sheet then return end
    baseBlend = target and "modulate_add" or "blend"
    if target then rawTarget(target, false) else rawTarget() end
    local clip = element.dt.cache.clip
    local x, y, w, h = clip[1], clip[2], clip[3] - clip[1], clip[4] - clip[2]
    rawBlend("add")
    if element.drawClip then
        element:drawClip(sheet, x, y, w, h)
    else
        rawSection(x, y, w, h, x, y, w, h, sheet, 0, 0, 0, 0xFFFFFFFF, element.dt.postGUI and not target or false)
    end
    rawBlend(baseBlend)
end

-- Copy a piece of the shared canvas onto another canvas (used by container filters), then return to the original canvas
function dgsCopyClip(sheet, rt, x, y, w, h)
    rawTarget(rt, true)
    rawBlend("add")
    rawSection(0, 0, w, h, x, y, w, h, sheet)
    if target then rawTarget(target, false) else rawTarget() end
    rawBlend("blend")
end

function dgsGetClipTarget() return target end
function dgsGetClipSheets() return sheets end

-- ==================== Replay ====================

local function replay(ops, ox, oy)
    local i, n = 1, ops.n
    local inTarget = target ~= nil
    local moved = ox ~= 0 or oy ~= 0
    while i <= n do
        local code = ops[i]
        if code == OP_PLAIN_TEXT then
            if moved then
                rawText(ops[i + 1], ops[i + 2] + ox, ops[i + 3] + oy, ops[i + 4] + ox, ops[i + 5] + oy, ops[i + 6], ops[i + 7],
                    ops[i + 8], ops[i + 9], ops[i + 10], ops[i + 11], ops[i + 12], false, not inTarget and ops[i + 13], false, false, 0, ox, oy, 0)
            else
                rawText(ops[i + 1], ops[i + 2], ops[i + 3], ops[i + 4], ops[i + 5], ops[i + 6], ops[i + 7],
                    ops[i + 8], ops[i + 9], ops[i + 10], ops[i + 11], ops[i + 12], false, not inTarget and ops[i + 13], false)
            end
            i = i + 14
        elseif code == OP_IMAGE then
            rawImage(ops[i + 1] + ox, ops[i + 2] + oy, ops[i + 3], ops[i + 4], ops[i + 5], ops[i + 6], ops[i + 7], ops[i + 8],
                ops[i + 9], not inTarget and ops[i + 10])
            i = i + 11
        elseif code == OP_TEXT then
            rawText(ops[i + 1], ops[i + 2] + ox, ops[i + 3] + oy, ops[i + 4] + ox, ops[i + 5] + oy, ops[i + 6], ops[i + 7],
                ops[i + 8], ops[i + 9], ops[i + 10], ops[i + 11], ops[i + 12], ops[i + 13], not inTarget and ops[i + 14],
                ops[i + 15], ops[i + 16], ops[i + 17], ops[i + 18] + ox, ops[i + 19] + oy, ops[i + 20])
            i = i + 21
        elseif code == OP_RECT then
            rawRect(ops[i + 1] + ox, ops[i + 2] + oy, ops[i + 3], ops[i + 4], ops[i + 5], not inTarget and ops[i + 6], ops[i + 7])
            i = i + 8
        elseif code == OP_SHADER then
            -- Shaders compute colors themselves and do not go through modulate_add premultiplication; use blend when drawing onto a canvas
            if inTarget then rawBlend("blend") end
            rawImage(ops[i + 1] + ox, ops[i + 2] + oy, ops[i + 3], ops[i + 4], ops[i + 5], ops[i + 6], ops[i + 7], ops[i + 8],
                ops[i + 9], not inTarget and ops[i + 10])
            if inTarget then rawBlend(baseBlend) end
            i = i + 11
        elseif code == OP_SECTION then
            rawSection(ops[i + 1] + ox, ops[i + 2] + oy, ops[i + 3], ops[i + 4], ops[i + 5], ops[i + 6], ops[i + 7], ops[i + 8],
                ops[i + 9], ops[i + 10], ops[i + 11], ops[i + 12], ops[i + 13], not inTarget and ops[i + 14])
            i = i + 15
        elseif code == OP_LINE then
            rawLine(ops[i + 1] + ox, ops[i + 2] + oy, ops[i + 3] + ox, ops[i + 4] + oy, ops[i + 5], ops[i + 6], not inTarget and ops[i + 7])
            i = i + 8
        elseif code == OP_BLEND then
            local mode = ops[i + 1]
            rawBlend(mode == "blend" and baseBlend or mode)
            i = i + 2
        elseif code == OP_CALL then
            ops[i + 1](ops[i + 2], ops[i + 3], ops[i + 4])
            i = i + 5
        elseif code == OP_PROVIDER then
            drawProvided(ops[i + 9], ops[i + 1] + ox, ops[i + 2] + oy, ops[i + 3], ops[i + 4], ops[i + 5], ops[i + 6], ops[i + 7],
                ops[i + 8], ops[i + 10], ops[i + 11], ops[i + 12], ops[i + 13], not inTarget and ops[i + 14])
            i = i + 15
        else
            local args = ops[i + 2]
            ops[i + 1](unpack(args, 1, args.n))
            i = i + 3
        end
    end
end
dgsReplayOps = replay

local function drawDirect(element)
    local ok, err = pcall(drawContent, element)
    if not ok then
        gBoxFill = false
        outputDebugString("[DGS4] " .. tostring(element.dt.type) .. " 绘制出错: " .. tostring(err), 2)
    end
end

-- Custom draw functions (see dgsElement:setCustomRender etc.), signature (x, y, w, h, element)
local function drawCustom(element)
    local cr, c = element.customRenderers, element.dt.cache
    local x, y, w, h = c.position.x, c.position.y, c.size.w, c.size.h
    local ok, err = true
    if cr.preRender then ok, err = pcall(cr.preRender, x, y, w, h, element) end
    if not ok then outputDebugString("[DGS4] preRender 出错: " .. tostring(err), 2) end
    if cr.render then
        ok, err = pcall(cr.render, x, y, w, h, element)
        if not ok then outputDebugString("[DGS4] render 出错: " .. tostring(err), 2) end
    else
        drawDirect(element)
    end
    if cr.postRender then
        ok, err = pcall(cr.postRender, x, y, w, h, element)
        if not ok then outputDebugString("[DGS4] postRender 出错: " .. tostring(err), 2) end
    end
end

-- Draw the things in the draw list in order. Returns whether there was content changing every frame (3D panels use it to decide whether to redraw next frame)
local function replayList(list, n)
    local live = false
    local i = 1
    while i < n do
        local kind, element = list[i], list[i + 1]
        if kind == 1 then
            local ops = element.ops
            if ops then
                local position = element.dt.cache.position
                replay(ops, position.x - ops.x, position.y - ops.y)
                live = live or ops.live
            end
        elseif kind == 3 then
            openClip()
        elseif kind == 4 then
            closeClip(element)
        else
            live = true
            if kind == 2 then
                drawDirect(element)
            elseif kind == 5 then
                drawCustom(element)
            else
                local c = element.dt.cache
                dgsTriggerEvent("onDgsElementRender", element, c.position.x, c.position.y, c.size.w, c.size.h)
            end
        end
        i = i + 2
    end
    return live
end

function dgsReplay()
    target, baseBlend, depth = nil, "blend", 0
    rawBlend("blend")
    replayList(flat, flatN)
    if depth > 0 then       -- An element was destroyed mid-replay and the exit was not drawn
        target, baseBlend, depth = nil, "blend", 0
        rawTarget()
    end
    rawBlend("blend")
end

-- ==================== Draw to a separate canvas (3D panels, scale panes, screenshots) ====================

--[[
Elements with their own canvas (ownsChildren; coordinates inside start from the canvas top-left) go through two steps every frame:
  dgsPrepareCanvas   rebuild the draw list when the UI changes. Must run before dgsPaint so newly appearing elements get painted
  dgsRefreshCanvas   redraw the canvas only when content changed. If there are canvases inside, draw those first
Fields used on the element: canvas, stale (draw list outdated), redraw (needs redraw), lastShown (last time used).
]]
gSurfaces = {}      -- All 3D panels
gCanvases = {}      -- All elements with their own canvas, including 3D panels
local KEEP_CANVAS = 5000        -- How many milliseconds unused before releasing the canvas

-- The draw list of everything inside one element, plus elements inside that have their own canvas. Coordinates start at 0,0; anything beyond the width/height is excluded
function dgsFlattenChildren(element, w, h)
    local savedFlat, savedN, savedCanvases = flat, flatN, canvases
    flat, flatN, canvases = {}, 0, {}
    local children = element.children
    if children then
        for i = 1, #children do
            if not children[i].dt.outsideClip then flatten(children[i], 0, 0, w, h) end
        end
    end
    local list, n, inside = flat, flatN, canvases
    flat, flatN, canvases = savedFlat, savedN, savedCanvases
    return list, n, inside
end

-- before: called after clearing the canvas and before drawing content (background color)
function dgsReplayTo(rt, list, n, before)
    target, baseBlend, depth = rt, "modulate_add", 0
    local w, h = dxGetMaterialSize(rt)
    sheetW, sheetH = math.max(screenW, w or 0), math.max(screenH, h or 0)
    rawTarget(rt, true)
    rawBlend(baseBlend)
    if before then before() end
    local live = replayList(list, n)
    sheetW, sheetH = screenW, screenH
    target, baseBlend, depth = nil, "blend", 0
    rawTarget()
    rawBlend("blend")
    return live
end

function dgsPrepareCanvas(element, w, h)
    if element.stale or not element.list then
        element.stale, element.redraw = false, true
        element.list, element.count, element.inside = dgsFlattenChildren(element, w, h)
    end
    for i = 1, #element.inside do element.inside[i]:prepare() end
end

-- Returns whether the canvas content changed this time
function dgsRefreshCanvas(element, w, h, edge, before)
    for i = 1, #element.inside do
        if element.inside[i]:refresh() then element.redraw = true end
    end
    element.lastShown = getTickCount()
    if not isElement(element.canvas) then
        element.canvas = dxCreateRenderTarget(w, h, true)
        if not element.canvas then return false end         -- Out of VRAM; try again next frame
        dxSetTextureEdge(element.canvas, edge, edge == "border" and 0 or nil)
        if element.onCanvasCreated then element:onCanvasCreated() end
        element.redraw = true
    end
    if not element.redraw then return false end
    element.redraw = dgsReplayTo(element.canvas, element.list, element.count, before)
    return true
end

function dgsReleaseCanvas(element)
    if isElement(element.canvas) then destroyElement(element.canvas) end
    element.canvas, element.redraw = nil, true
end

function dgsPrepareCanvases()
    for i = 1, #shownCanvases do shownCanvases[i]:prepare() end
    for i = 1, #gSurfaces do gSurfaces[i]:prepare() end
end

function dgsRefreshCanvases()
    if not gCanvases[1] then return end
    for i = 1, #shownCanvases do
        if shownCanvases[i].dt.valid then shownCanvases[i]:refresh() end
    end
    for i = 1, #gSurfaces do gSurfaces[i]:refresh() end
    local now = getTickCount()
    for i = 1, #gCanvases do
        local element = gCanvases[i]
        if element.canvas and now - element.lastShown > KEEP_CANVAS then dgsReleaseCanvas(element) end
    end
end

-- Which canvas the element is drawn on; nil when drawn directly to the screen
function dgsFindSurface(element)
    if not gCanvases[1] then return nil end
    if element.dt.detached then return element.toCanvas and element or nil end      -- The 3D panel itself
    local parent = element.parent
    while parent do
        if parent.toCanvas and not element.dt.outsideClip then return parent end
        element, parent = parent, parent.parent
    end
end

-- Canvas coordinates → screen coordinates. Inside a 3D panel, only convert to that panel's canvas
function dgsToScreen(element, x, y)
    local surface = dgsFindSurface(element)
    while surface and surface.fromCanvas do
        x, y = surface:fromCanvas(x, y)
        surface = dgsFindSurface(surface)
    end
    return x, y
end

-- Canvas contents are lost after a graphics device reset: redraw everything
addEventHandler("onClientRestore", root, function(cleared)
    if not cleared then return end
    for _, element in pairs(gElements) do
        if element.dt.cache then
            element.ops = nil
            if element.dt.rich then element.dt.rich.stale = true end        -- Rebuild blurred-shadow textures
            gPaintList[element] = true
        end
    end
    gTreeChanged = true
    for i = 1, #gCanvases do gCanvases[i].redraw = true end
end)

--[[
================================================================================
DGS4 绘制管线：绘制指令缓存 + 扁平绘制表 + 共用裁剪画布
================================================================================

每帧要做的事分三段，前两段只在有变化时才跑：

  1. 布局  dgsUpdateDirtyElements   只算 markDirty 过的元素（位置、大小、透明度、可见性）
  2. 绘制  dgsPaint                 只对外观变了的元素调用 render()，把里面的 dx* 调用
                                    记成一串指令（dt 之外的 self.ops），这一步不真的画
  3. 回放  dgsReplay                按扁平绘制表把指令逐条画出来

所以一个静止的界面每帧只剩第 3 段：没有属性判断、没有颜色计算、没有新建表。
只是移动位置（滚动、拖动、平移动画）时也不重新绘制，回放时给坐标加上偏移就行。

记录发生在 dx* 这一层：组件的 render() 照常写 dxDrawImage / dxDrawText，不需要知道
自己是在记录还是直接画。

缓存级别：
  0 级  直接画       每帧内容都会变的元素（BlurBox、屏幕采样、自定义绘制……）
  1 级  指令缓存     默认；不占显存
  2 级  画布缓存     文字阴影、圆角等要离屏算一次的东西（elementShadow、richText）
  裁剪              滚动面板这类容器：内容没有越界就直接画；越界时所有容器共用一张
                    屏幕大小的画布（每多一层嵌套多一张），而不是每个容器各占一张。
================================================================================
]]

-- 原生函数。下面会把同名全局函数换成"可记录"的版本，之后加载的文件用到的都是新版本。
local rawRect, rawImage, rawSection = dxDrawRectangle, dxDrawImage, dxDrawImageSection
local rawText, rawLine = dxDrawText, dxDrawLine
local rawBlend, rawTarget = dxSetBlendMode, dxSetRenderTarget
local rawShaderValue = dxSetShaderValue
local type, unpack, isElement, getElementType = type, unpack, isElement, getElementType
local pcall, tostring, floor = pcall, tostring, math.floor

-- 指令：编号后面跟固定个数的参数，全部放在一个数组里。
local OP_RECT, OP_IMAGE, OP_SHADER, OP_SECTION = 1, 2, 3, 4
local OP_TEXT, OP_LINE, OP_BLEND, OP_CALL, OP_ANY, OP_PROVIDER, OP_PLAIN_TEXT = 5, 6, 7, 8, 9, 10, 11

-- 正在记录的指令表；nil 表示直接画
local rec = nil
-- 记录途中切到离屏画布时，先把 rec 存到这里：离屏内容必须马上画，不能记录
local suspended = nil
-- 回放时当前的画布和它的默认混合模式
local target, baseBlend = nil, "blend"
-- 绘制过程中有没有出现不能平移的指令
local fixedPosition = false

-- ==================== 可记录的 dx 函数 ====================

local STILL = { texture = true, svg = true }        -- 内容不会自己变的图片

-- 哪些元素画了这张图：图被删掉时让它们重画，不然每帧都会报错
local weakKeys = { __mode = "k" }
local imageUsers = setmetatable({}, weakKeys)
local recorded          -- 正在记录的元素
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
        -- 别人的着色器、画布、网页随时会变；自己的绘制插件（圆角、渐变……）不会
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
画"会自己换贴图"的东西（动图、网上的图片）：image 是 DGS 对象，回放时每帧问它 image:getDrawTexture()，
还没有就不画，所以换贴图时用到它的元素不用重新绘制。贴图里的颜色要已经乘过透明度。
参数和 dgsRegisterCustomTexture 要的绘制函数一样，可以直接登记。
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

-- MTA 的 dxDrawText 有两种写法：缩放给一个数，或给 X、Y 两个数。这里统一成两个。
function dxDrawText(text, l, t, r, b, color, sx, sy, font, ax, ay, clip, wrap, postGUI, coded, sub, rot, rcx, rcy, spacing, ...)
    if type(sy) ~= "number" and sy ~= nil then
        return dxDrawText(text, l, t, r, b, color, sx, sx or 1, sy, font, ax, ay, clip, wrap, postGUI, coded, sub, rot, rcx, rcy, spacing)
    end
    r, b = r or l, b or t
    sx = sx or 1
    sy = sy or sx
    local ops = rec
    if not ops then
        return rawText(text, l, t, r, b, color or 0xFFFFFFFF, sx, sy, font or "default", ax or "left", ay or "top",
            clip or false, wrap or false, postGUI and not target or false, coded or false, sub or false,
            rot or 0, rcx or 0, rcy or 0, spacing or 0)
    end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5], ops[n + 6] = OP_TEXT, text, l, t, r, b
    ops[n + 7], ops[n + 8], ops[n + 9], ops[n + 10], ops[n + 11], ops[n + 12] = color or 0xFFFFFFFF, sx, sy, font or "default", ax or "left", ay or "top"
    ops[n + 13], ops[n + 14], ops[n + 15], ops[n + 16], ops[n + 17] = clip or false, wrap or false, postGUI or false, coded or false, sub or false
    ops[n + 18], ops[n + 19], ops[n + 20], ops[n + 21] = rot or 0, rcx or 0, rcy or 0, spacing or 0
    ops.n = n + 21
    return true
end

-- 排版后的单行文字：折行、颜色码、旋转和亚像素都已经不需要。
-- 热路径不用经过 dxDrawText 的重载/默认值分派，也不记录一串固定的参数。
function dgsDrawPlainText(text, l, t, r, b, color, sx, sy, font, ax, ay, clip, postGUI)
    font = font or "default"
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
        -- "blend" 的意思是"恢复平常的画法"，画到画布上时平常的画法是另一种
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

-- 马上设置，不录进指令。只有一个地方用的着色器、画的内容变了才需要改的参数用它，回放时就不用每帧重设
dgsSetShaderValueNow = rawShaderValue

-- 切到离屏画布：后面的内容马上画；切回来（参数为空）时继续记录，或者回到回放用的画布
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

-- 其余画图函数用得少，参数原样存成一张表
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

-- 记录一次函数调用，回放到这里时执行 fn(a, b, c)。直接画的时候立刻执行。
function dgsDrawCall(fn, a, b, c)
    local ops = rec
    if not ops then return fn(a, b, c) end
    local n = ops.n
    ops[n + 1], ops[n + 2], ops[n + 3], ops[n + 4], ops[n + 5] = OP_CALL, fn, a or false, b or false, c or false
    ops.n = n + 5
    ops.live, fixedPosition = true, true
end

function dgsIsRecording() return rec ~= nil end

-- 每帧画界面之前要做的事（取走新打的字、自定义绘制的后台部分等）
gBeforeRender = {}

-- 这个元素画完以后还要接着变（光标闪烁、颜色过渡、滑块移动），下一帧再画一次
gLiveElements = {}
function dgsRequestFrame(element) gLiveElements[element] = true end

-- ==================== 绘制（只对变了的元素）====================

-- 能记录指令的类型。没列出来的每帧直接画，和以前一样。
gRetainedTypes = {
    ["dgs-element2d"] = true, ["dgs-button"] = true, ["dgs-label"] = true, ["dgs-image"] = true,
    ["dgs-line"] = true, ["dgs-checkbox"] = true, ["dgs-radiobutton"] = true, ["dgs-switchbutton"] = true,
    ["dgs-progressbar"] = true, ["dgs-scrollbar"] = true, ["dgs-scrollpane"] = true, ["dgs-window"] = true,
    ["dgs-edit"] = true, ["dgs-memo"] = true, ["dgs-roundedrect"] = true, ["dgs-circle"] = true,
    ["dgs-gridlist"] = true, ["dgs-tabpanel"] = true, ["dgs-tab"] = true, ["dgs-tabstrip"] = true, ["dgs-tabheader"] = true, ["dgs-combobox"] = true, ["dgs-combobox-Box"] = true,
    ["dgs-menu"] = true, ["dgs-detectarea"] = true, ["dgs-scalepane"] = true, ["dgs-effectview"] = true, ["dgs-browser"] = true, ["dgs-table"] = true, ["dgs-gridview"] = true, ["dgs-selector"] = true,
}

gPaintList = {}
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
    element:render()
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
    if suspended then       -- 出错时可能还停在离屏画布上
        suspended = nil
        rawTarget()
    end
    rec = nil
    if not ok then
        ops.n = 0
        outputDebugString("[DGS4] " .. tostring(element.dt.type) .. " 绘制出错: " .. tostring(err), 2)
    end
    for i = ops.n + 1, old do ops[i] = nil end   -- 放掉旧的字符串和贴图引用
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
                element.ops = nil    -- 看不见的不画，等显示出来再说
            end
            local surface = dgsFindSurface(element)
            if surface then surface.redraw = true end
        end
    end
end

-- ==================== 扁平绘制表 ====================

--[[
flat 里每两格是一项：[种类, 对象]。
  1 回放指令   2 直接画   3 进入裁剪（对象是容器）   4 离开裁剪   5 带自定义绘制函数的元素
  6 画完后通知外部资源（onDgsElementRender）
只在树的结构、可见性或布局变了以后重建。
]]
local flat, flatN = {}, 0
gTreeChanged = true         -- 结构、顺序或可见性变了
gLayoutChanged = true       -- 有元素移动或改变大小
gClipInUse = false          -- 有裁剪容器：里面的东西移动后要重新判断哪些看得见
local canvases = {}         -- 正在建的绘制表里，自带画布的元素（缩放面板）

local function push(kind, object)
    flat[flatN + 1], flat[flatN + 2] = kind, object
    flatN = flatN + 2
end

-- 子元素有没有越出容器的可视区域（越界才需要画布）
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
    if dt.ownsChildren then         -- 里面的东西画在它自己的画布上，这里只有滚动条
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
        for i = 1, #children do     -- 滚动条不在裁剪区域里，画在内容上面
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

-- ==================== 裁剪画布 ====================

local sheets = {}       -- 每一层嵌套一张画布，所有裁剪容器轮流用。至少屏幕那么大，画到更大的画布上时跟着变大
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
    if not sheet then return end        -- 显存不够：不裁剪，直接画在上一层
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

-- 把共用画布上的一块抄到另一张画布（容器的滤镜用），抄完回到原来的画布
function dgsCopyClip(sheet, rt, x, y, w, h)
    rawTarget(rt, true)
    rawBlend("add")
    rawSection(0, 0, w, h, x, y, w, h, sheet)
    if target then rawTarget(target, false) else rawTarget() end
    rawBlend("blend")
end

function dgsGetClipTarget() return target end
function dgsGetClipSheets() return sheets end

-- ==================== 回放 ====================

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
            -- 着色器自己算颜色，不经过 modulate_add 的预乘，画到画布上时要用 blend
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
    if not ok then outputDebugString("[DGS4] " .. tostring(element.dt.type) .. " 绘制出错: " .. tostring(err), 2) end
end

-- 自定义绘制函数（见 dgsElement:setCustomRender 等），签名 (x, y, w, h, element)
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

-- 依次画出绘制表里的东西。返回里面有没有每帧都在变的内容（3D 面板靠它决定下一帧要不要重画）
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
    if depth > 0 then       -- 回放途中元素被销毁，出口没画到
        target, baseBlend, depth = nil, "blend", 0
        rawTarget()
    end
    rawBlend("blend")
end

-- ==================== 画到单独的画布上（3D 面板、缩放面板、截图） ====================

--[[
自带画布的元素（ownsChildren，里面的坐标从画布左上角算起）每帧经过两步：
  dgsPrepareCanvas   界面有变化时重建绘制表。要在 dgsPaint 之前，新出现的元素才来得及画
  dgsRefreshCanvas   内容变了才重画画布。里面还有带画布的，先画里面的
元素上用到的字段：canvas 画布，stale 绘制表过期了，redraw 要重画，lastShown 上次用到的时间。
]]
gSurfaces = {}      -- 所有 3D 面板
gCanvases = {}      -- 所有自带画布的元素，包括 3D 面板
local KEEP_CANVAS = 5000        -- 多少毫秒没用到就释放画布

-- 一个元素里面所有内容的绘制表，再加里面自带画布的元素。坐标从 0,0 开始，超出宽高的不要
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

-- before：清空画布以后、画内容之前调用（底色）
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

-- 返回画布上的内容这次有没有变
function dgsRefreshCanvas(element, w, h, edge, before)
    for i = 1, #element.inside do
        if element.inside[i]:refresh() then element.redraw = true end
    end
    element.lastShown = getTickCount()
    if not isElement(element.canvas) then
        element.canvas = dxCreateRenderTarget(w, h, true)
        if not element.canvas then return false end         -- 显存不够，下一帧再试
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

-- 元素画在谁的画布上；直接画在屏幕上就是 nil
function dgsFindSurface(element)
    if not gCanvases[1] then return nil end
    if element.dt.detached then return element.toCanvas and element or nil end      -- 3D 面板自己
    local parent = element.parent
    while parent do
        if parent.toCanvas and not element.dt.outsideClip then return parent end
        element, parent = parent, parent.parent
    end
end

-- 画布上的坐标 → 屏幕坐标。在 3D 面板里的只换算到那个面板的画布为止
function dgsToScreen(element, x, y)
    local surface = dgsFindSurface(element)
    while surface and surface.fromCanvas do
        x, y = surface:fromCanvas(x, y)
        surface = dgsFindSurface(surface)
    end
    return x, y
end

-- 显卡设备重置以后画布内容会丢：全部重画
addEventHandler("onClientRestore", root, function(cleared)
    if not cleared then return end
    for _, element in pairs(gElements) do
        if element.dt.cache then
            element.ops = nil
            if element.dt.rich then element.dt.rich.stale = true end        -- 模糊阴影的贴图重做
            gPaintList[element] = true
        end
    end
    gTreeChanged = true
    for i = 1, #gCanvases do gCanvases[i].redraw = true end
end)

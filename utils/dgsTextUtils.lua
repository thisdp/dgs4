--[[
================================================================================
DGS4 Text Model — dgsText
================================================================================

设计目标（对应"默认 text 就是 richtext，但纯文本不能变贵"）：

  1. 一个统一的文本值对象。string / 富文本 table / 已有 dgsText 都能喂进来，
     内部只有两种形态，都是 O(1) 能判定的：

        kind = "plain"   纯文本：只存一个 string。没有 run、没有字符表、
                         没有 MTA Element。渲染时 1 次 dxDrawText。
        kind = "rich"    多段富文本：run 数组，每个 run 是普通 Lua table
                         （不是 MTA Element！旧实现每个分段一个 createElement）。

     字符串里的 #RRGGBB **在 set() 时立即解析成 run**，不存在"把颜色码原样交给
     dxDrawText(colorCoded=true)"的形态。原因：MTA 的 colorCoded 有硬限制 ——
     强制关闭 clip/wordBreak、不支持逐段 alpha、在某些字体/渲染路径上表现不一致。
     自己解析虽然多几次绘制，但行为完全可控，也能正确参与阿拉伯文 bidi/ZWJ 排版。

  2. 内存向下兼容：一个 label 以前会额外产生 1 个 textrenderer Element +
     N 个 textsegment Element，现在额外开销只是 1 个 dgsText 表（plain 时
     只有一个 string 字段）。富文本的 run 也是纯 table，不再进 gElements。

  3. run 里只存"显式设置"的样式（color 为 nil = 用渲染器的默认色）。
     这样 label:setTextColor() 改默认色时不需要重新解析文本。

  4. 相邻同样式 run 自动合并 —— 颜色代码展开、翻译表拼接产生的无意义边界
     不会变成多次 dxDrawText，也减少阿拉伯文跨段的连接面。

依赖：MTA 的 dxGetTextWidth / dxGetTextSize（只有测量函数，绘制不在这里）。
================================================================================
]]

local strsub, strfind = string.sub, string.find
local concat = table.concat

local COLOR_CODE = "#%x%x%x%x%x%x"

--------------------------------------------------------------------------------
-- 颜色工具（0xAARRGGBB，纯算术，不依赖颜色宏）
--------------------------------------------------------------------------------

-- 颜色通道：宏（macroDefs.lua）用于热路径；函数版本保留给未宏展开的加载路径
function dgsTextAlpha(color)
    return (color - color % 0x1000000) / 0x1000000
end

function dgsTextRGB(color)
    return color % 0x1000000
end

function dgsTextColor(r, g, b, a)
    -- 内联 floor（x - x%1，对负数也等价于 floor），省掉 4 次 math.floor 调用
    r, g, b, a = r or 0, g or 0, b or 0, a or 255
    return (b - b % 1)
         + (g - g % 1) * 0x100
         + (r - r % 1) * 0x10000
         + (a - a % 1) * 0x1000000
end

-- 两位十六进制查表：颜色导出时避免逐次 string.format
local HEX2 = {}
do
    local fmt = string.format
    for i = 0, 255 do HEX2[i] = fmt("%02X", i) end
end

-- 把颜色拆成 0xRRGGBB 字符串（给 dxDrawText 的 colorCoded 用）
local function _hexColor(color)
    -- 整数除法代替 math.floor（颜色是 32 位整数，结果精确）
    local b = color % 0x100
    local g = (color - color % 0x100) / 0x100 % 0x100
    local r = (color - color % 0x10000) / 0x10000 % 0x100
    return "#" .. HEX2[r] .. HEX2[g] .. HEX2[b]
end

--------------------------------------------------------------------------------
-- 统计（测试用：证明 plain 文本没有分配 run）
--------------------------------------------------------------------------------

local stats = { objects = 0, runs = 0, expands = 0, parses = 0 }

function dgsTextGetStats()
    return stats
end

function dgsTextResetStats()
    stats.objects, stats.runs, stats.expands, stats.parses = 0, 0, 0, 0
end

--------------------------------------------------------------------------------
-- 对象
--------------------------------------------------------------------------------

dgsText = {}
dgsText.__index = dgsText

local function _newText()
    stats.objects = stats.objects + 1
    return setmetatable({
        kind = "plain",
        plain = "",
        runs = nil,
        n = 0,
        version = 0,
        _flat = nil,
        _arabic = nil,
        _expanded = nil,
    }, dgsText)
end

function dgsText.isText(value)
    return type(value) == "table" and getmetatable(value) == dgsText
end

--------------------------------------------------------------------------------
-- run 构造 / 比较 / 合并
--------------------------------------------------------------------------------

local STYLE_KEYS = {
    "color", "font", "scaleX", "scaleY", "colorCoded",
    "bg", "shadow", "rot", "rotX", "rotY",
}

local function _runFromTable(entry)
    local kind = "text"
    local element = entry.element
    local image = entry.image or entry.texture
    if element then
        kind = "element"
    elseif image then
        kind = "image"
    end

    local run = {
        kind = kind,
        text = type(entry.text or entry[1]) == "string" and (entry.text or entry[1]) or nil,
        color = entry.color,
        font = entry.font,
        scaleX = entry.scaleX or entry.scale,
        scaleY = entry.scaleY or entry.scale,
        colorCoded = entry.colorCoded or nil,
        bg = entry.background or entry.backgroundColor,
        shadow = entry.shadow,
        rot = entry.rotation,
        rotX = entry.rotCenterX,
        rotY = entry.rotCenterY,
        image = image,
        element = element,
        iw = entry.width or entry.iw,
        ih = entry.height or entry.ih,
        noShape = entry.noShape or nil,
    }

    if kind == "image" then
        run.iw = run.iw or 16
        run.ih = run.ih or 16
    elseif kind == "element" then
        run.iw = run.iw or 50
        run.ih = run.ih or 25
    end

    return run
end

local function _sameStyle(a, b)
    for i = 1, #STYLE_KEYS do
        local k = STYLE_KEYS[i]
        if a[k] ~= b[k] then return false end
    end
    return a.kind == b.kind
end

local function _sameDrawStyle(a, b)
    -- 比 _sameStyle 更严：还要求没有逐段装饰（背景/阴影/旋转/内联色码）
    if a.font ~= b.font or a.scaleX ~= b.scaleX or a.scaleY ~= b.scaleY then return false end
    if a.bg ~= b.bg or a.shadow ~= b.shadow or a.rot ~= b.rot then return false end
    return a.kind == "text" and b.kind == "text"
end

local function _styleEmpty(run)
    for i = 1, #STYLE_KEYS do
        if run[STYLE_KEYS[i]] ~= nil then return false end
    end
    return true
end

local function _appendRun(runs, n, run)
    local prev = runs[n]
    if prev and prev.kind == "text" and run.kind == "text" and _sameStyle(prev, run) then
        prev.text = prev.text .. run.text
        return n
    end
    n = n + 1
    runs[n] = run
    stats.runs = stats.runs + 1
    return n
end

--------------------------------------------------------------------------------
-- #RRGGBB 解析（只在"需要拆 run"时才调用）
--------------------------------------------------------------------------------

local function _parseCodedRuns(text)
    stats.parses = stats.parses + 1
    local runs, n = {}, 0
    local pos, curColor = 1, nil

    while true do
        local a, b = strfind(text, COLOR_CODE, pos)
        if not a then
            if pos <= #text then
                n = _appendRun(runs, n, { kind = "text", text = strsub(text, pos), color = curColor })
            end
            break
        end
        if a > pos then
            n = _appendRun(runs, n, { kind = "text", text = strsub(text, pos, a - 1), color = curColor })
        end
        local hex = strsub(text, a + 1, b)
        local r = tonumber(strsub(hex, 1, 2), 16) or 255
        local g = tonumber(strsub(hex, 3, 4), 16) or 255
        local bl = tonumber(strsub(hex, 5, 6), 16) or 255
        curColor = dgsTextColor(r, g, bl, 255)
        pos = b + 1
    end

    return runs, n
end

--------------------------------------------------------------------------------
-- set / normalize
--------------------------------------------------------------------------------

function dgsText:set(data)
    self.version = self.version + 1
    self._flat, self._arabic, self._expanded = nil, nil, nil
    self.raw = nil

    if data == nil then
        self.kind, self.plain, self.runs, self.n = "plain", "", nil, 0
        return self
    end

    if dgsText.isText(data) then
        self.kind = data.kind
        self.plain = data.plain
        self.runs = data.runs
        self.n = data.n
        self._flat = data._flat
        self._arabic = data._arabic
        self.raw = data.raw
        return self
    end

    if type(data) == "string" then
        self.raw = data
        if strfind(data, COLOR_CODE) then
            -- 颜色码立即解析（见文件头：不依赖 dxDrawText 的 colorCoded）
            local runs, n = _parseCodedRuns(data)
            return self:_commitRuns(runs, n)
        end
        self.kind, self.plain, self.runs, self.n = "plain", data, nil, 0
        return self
    end

    if type(data) == "table" then
        return self:_setRuns(data)
    end

    -- 其它类型（数字等）：按纯文本处理，保证不会因为脏数据崩掉
    self.kind, self.plain, self.runs, self.n = "plain", tostring(data), nil, 0
    return self
end

-- 把 run 数组收敛成最终形态：空 → plain；单段且无样式 → plain；其余 → rich
function dgsText:_commitRuns(runs, n)
    if n == 0 then
        self.kind, self.plain, self.runs, self.n = "plain", "", nil, 0
        return self
    end

    self.kind, self.plain, self.runs, self.n = "rich", "", runs, n
    if n == 1 and runs[1].kind == "text" and _styleEmpty(runs[1]) then
        self.kind, self.plain, self.runs, self.n = "plain", runs[1].text, nil, 0
    end
    return self
end

function dgsText:_setRuns(list)
    local runs, n = {}, 0

    for i = 1, #list do
        local entry = list[i]
        local run
        if type(entry) == "string" then
            if #entry > 0 then run = { kind = "text", text = entry } end
        elseif type(entry) == "table" then
            run = _runFromTable(entry)
        end

        if run then
            if run.kind == "text" and (run.text == nil or #run.text == 0) then
                run = nil
            end
        end

        if run then
            -- 段内 #RRGGBB：在模型层就展开成多段，flow 排版就不必再关心颜色码。
            -- 与 setText(string) 的自动识别保持一致：只要出现 #RRGGBB 就按颜色码解释。
            if run.kind == "text" and strfind(run.text, COLOR_CODE) then
                local inner, innerN = _parseCodedRuns(run.text)
                for k = 1, innerN do
                    local sub = inner[k]
                    sub.font, sub.scaleX, sub.scaleY = run.font, run.scaleX, run.scaleY
                    sub.bg, sub.shadow, sub.rot = run.bg, run.shadow, run.rot
                    sub.rotX, sub.rotY = run.rotX, run.rotY
                    if sub.color == nil then sub.color = run.color end
                    n = _appendRun(runs, n, sub)
                end
            else
                n = _appendRun(runs, n, run)
            end
        end
    end

    return self:_commitRuns(runs, n)
end

--------------------------------------------------------------------------------
-- 查询
--------------------------------------------------------------------------------

function dgsText:isEmpty()
    if self.kind == "plain" then return self.plain == "" end
    return self.n == 0
end

function dgsText:getKind()
    return self.kind
end

function dgsText:getVersion()
    return self.version
end

function dgsText:getRunCount()
    return self.n
end

function dgsText:getRun(i)
    if self.kind ~= "rich" then return nil end
    return self.runs[i]
end

-- 去掉颜色代码后的"看得见的文本"
function dgsText:getPlain()
    if self.kind == "plain" then return self.plain end
    if self._flat then return self._flat end

    local out, n = {}, 0
    for i = 1, self.n do
        local r = self.runs[i]
        if r.kind == "text" then
            n = n + 1
            out[n] = r.text
        end
    end
    self._flat = concat(out)
    return self._flat
end

-- 调用方传进来的原始数据（字符串含颜色码时保留原样；table 输入返回 nil）
function dgsText:getRaw()
    return self.raw
end

function dgsText:hasArabic()
    if self._arabic == nil then
        self._arabic = dgsHasArabic(self:getPlain())
    end
    return self._arabic
end

--[[
把任意形态展开成 run 数组（cached）。
plain → 1 个无样式 run
字符串的颜色码在 set() 时就已经解析掉了，这里不再有 coded 分支。
]]
function dgsText:expandRuns()
    if self.kind == "rich" then return self.runs, self.n end
    if self._expanded then return self._expanded, self._expandedN end

    stats.expands = stats.expands + 1
    local runs, n = { { kind = "text", text = self.plain } }, 1
    self._expanded, self._expandedN = runs, n
    return runs, n
end

--[[
把富文本导出成 "#RRGGBB..." 字符串。

⚠ 只用于导出/调试（例如把 DGS 文本交给浏览器或日志），**渲染路径不要用**：
MTA 的 dxDrawText(colorCoded=true) 会强制关闭 clip/wordBreak、不支持逐段 alpha，
且不同字体/渲染路径下表现不一致。DGS 自己的绘制一律走解析后的 run。

条件：所有 run 都是文本、字体/缩放一致、没有逐段背景/阴影/旋转、
每段颜色 alpha 都是 255。不满足返回 nil。
]]
function dgsText:toColorCodedString(defaultColor)
    local runs, n = self:expandRuns()
    if n == 0 then return "" end

    local firstFont, firstScaleX, firstScaleY
    local parts, cnt = {}, 0
    for i = 1, n do
        local r = runs[i]
        if r.kind ~= "text" then return nil end
        if r.bg or r.shadow or r.rot then return nil end
        if i == 1 then
            firstFont, firstScaleX, firstScaleY = r.font, r.scaleX, r.scaleY
        elseif r.font ~= firstFont or r.scaleX ~= firstScaleX or r.scaleY ~= firstScaleY then
            return nil
        end
        local color = r.color or defaultColor
        if color and dgsTextAlpha(color) ~= 255 then return nil end
        if r.color then
            cnt = cnt + 1
            parts[cnt] = _hexColor(color)
        end
        cnt = cnt + 1
        parts[cnt] = r.text
    end

    return concat(parts)
end

--------------------------------------------------------------------------------
-- 追加（渲染器的 appendText / appendImage / appendElement 用）
--------------------------------------------------------------------------------

function dgsText:clear()
    self.version = self.version + 1
    self.kind, self.plain, self.runs, self.n = "plain", "", nil, 0
    self._flat, self._arabic, self._expanded = nil, nil, nil
    self.raw = nil
    return self
end

function dgsText:_toRich()
    if self.kind == "rich" then return self.runs, self.n end
    local runs, n = self:expandRuns()
    -- 拷贝一份，避免污染 expandRuns 缓存
    local copy = {}
    for i = 1, n do copy[i] = runs[i] end
    self.kind, self.runs, self.n, self.plain = "rich", copy, n, ""
    self._flat, self._expanded = nil, nil
    return self.runs, self.n
end

function dgsText:appendText(text, options)
    if not text or #text == 0 then return self end
    self.version = self.version + 1
    self._flat, self._arabic = nil, nil

    local hasStyle = false
    if options then
        for i = 1, #STYLE_KEYS do
            if options[STYLE_KEYS[i]] ~= nil then hasStyle = true break end
        end
    end

    if not hasStyle then
        if self.kind == "rich" then
            self.n = _appendRun(self.runs, self.n, { kind = "text", text = text })
            return self
        end
        -- 纯文本追加：新内容若带颜色码，展开成 run 后重新收敛
        if strfind(text, COLOR_CODE) then
            local runs = {}
            local n = 0
            if self.plain and #self.plain > 0 then
                n = _appendRun(runs, n, { kind = "text", text = self.plain })
            end
            local inner, innerN = _parseCodedRuns(text)
            for k = 1, innerN do n = _appendRun(runs, n, inner[k]) end
            self.plain = ""
            return self:_commitRuns(runs, n)
        end
        self.plain = (self.plain or "") .. text
        self._expanded = nil
        return self
    end

    local runs, n = self:_toRich()
    self.n = _appendRun(runs, n, _runFromTable(options))
    return self
end

function dgsText:appendImage(texture, width, height, options)
    options = options or {}
    local runs, n = self:_toRich()
    self.version = self.version + 1
    self._flat, self._arabic = nil, nil
    local run = _runFromTable({
        image = texture,
        width = width or options.width,
        height = height or options.height,
        color = options.color,
        rotation = options.rotation,
    })
    self.n = _appendRun(runs, n, run)
    return self
end

function dgsText:appendElement(element, width, height)
    local runs, n = self:_toRich()
    self.version = self.version + 1
    self._flat, self._arabic = nil, nil
    self.n = _appendRun(runs, n, _runFromTable({
        element = element, width = width, height = height,
    }))
    return self
end

function dgsText:clone()
    local t = _newText()
    t.kind, t.plain, t.n = self.kind, self.plain, self.n
    if self.runs then
        local runs = {}
        for i = 1, self.n do runs[i] = self.runs[i] end
        t.runs = runs
    end
    t._flat, t._arabic = self._flat, self._arabic
    t.raw = self.raw
    return t
end

--------------------------------------------------------------------------------
-- 构造入口
--------------------------------------------------------------------------------

function dgsText.new(data)
    local t = _newText()
    if data ~= nil then t:set(data) end
    return t
end

--------------------------------------------------------------------------------
-- 测量（带缓存）
--
-- 阿拉伯文的 dxGetTextWidth 要走 GDI 的 shaping，比拉丁文贵；而 UI 文本
-- 高度重复（同一句话每帧都要量）。这里按 (font, scaleX, text) 缓存，
-- 上限 4096 条，满了整体清空（比 LRU 简单，且避免链表分配）。
--------------------------------------------------------------------------------

local widthCache, widthCacheCount = {}, 0
local WIDTH_CACHE_MAX = 4096

function dgsTextMeasureWidth(text, scaleX, font)
    if text == nil or text == "" then return 0 end
    scaleX = scaleX or 1
    local key = tostring(font) .. "|" .. scaleX .. "|" .. text
    local w = widthCache[key]
    if w ~= nil then return w end

    w = dxGetTextWidth(text, scaleX, font, false, false) or 0
    if widthCacheCount >= WIDTH_CACHE_MAX then
        widthCache, widthCacheCount = {}, 0
    end
    widthCache[key] = w
    widthCacheCount = widthCacheCount + 1
    return w
end

function dgsTextMeasureSize(text, maxWidth, scaleX, scaleY, font, wordBreak, colorCoded)
    return dxGetTextSize(text, maxWidth or 0, scaleX or 1, scaleY or 1, font or "default", wordBreak or false, colorCoded or false)
end

function dgsTextFlushMetrics()
    widthCache, widthCacheCount = {}, 0
end

function dgsTextGetWidthCacheSize()
    return widthCacheCount
end

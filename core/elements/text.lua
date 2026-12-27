--[[
================================================================================
DGS4 Text Renderer — 富文本优先，纯文本零成本
================================================================================

一个控件（label/button/checkbox/…）持有一个 dgsTextRenderer。渲染器不是
渲染树节点、不创建 MTA Element，只做两件事：

    setText(data)  →  归一化成 dgsText（plain / rich 两种形态）
    render(clip)   →  按形态选最省的一条绘制路径

两条"不排版"快速路径 + 一条通用排版路径（这是"rich 默认 + plain 不退化"的核心）：

  1. plain       纯文本（无颜色码、无分段）
                 → 1 次 dxDrawText，wordBreak / clip / 对齐 / 多行 / 阿拉伯
                   双向排序全部交给 GDI 原生处理（= 单次 dxDrawText 的 gold 行为）

  2. single      解析后只剩一个 run（如 "#FF0000abc"、单段带颜色/字体的富文本）
                 → 1 次 dxDrawText，但使用该 run 自己的颜色/字体/缩放。

  3. flow        多 run（多颜色/多字体/背景/阴影/内联图片）
                 → 自己排版：按 token 断行 → 双向分段 → 视觉定序 → 逐段绘制。
                   段与段之间在需要时补 ZWJ（阿拉伯文词内拆色仍保持连写）。

不使用 dxDrawText 的 colorCoded 参数：MTA 的 colorCoded 会强制关闭 clip 与
wordBreak、不支持逐段 alpha，不同字体/渲染路径下表现也不一致。颜色码在
dgsText 模型层就解析成 run，绘制串里不会再出现 "#RRGGBB"。

旧实现的问题（本文件替换掉的版本）：
  · dgsTextRenderer 自己是一个 MTA Element，每个 dgsTextSegment 也是 —— 一个
    10 段的 label 会 createElement 12 次，全部进 gElements。
  · 纯文本也要走 _buildParagraphs → _wordWrap → updateLayout 的完整分段管线。
  · 分段顺序按"整段 RTL 就整体倒序"，混排（"price بسم 123 USD"）靠运气。
  · 选择/光标按字节下标计算，阿拉伯文（多字节）必然错位。

内存对照（每个 label，纯文本）：
  旧：1 个元素 Element + 1 个 renderer Element + 1 个 segment Element + 3 张表
  新：1 个元素 Element + 1 个 dgsText 表（只有一个 string 字段）
================================================================================
]]

local dxDrawText = dxDrawText
local dxDrawImage = dxDrawImage
local dxDrawRectangle = dxDrawRectangle
local dxGetFontHeight = dxGetFontHeight
local dxSetRenderTarget = dxSetRenderTarget
local dxSetBlendMode = dxSetBlendMode
local isElement = isElement
local getTickCount = getTickCount

local sfind, ssub, sbyte = string.find, string.sub, string.byte
local concat = table.concat
local mathmax, mathmin, mathfloor, mathceil = math.max, math.min, math.floor, math.ceil
local mathlog = math.log

-- 频繁调用的全局函数提升为 upvalue：省掉每次的全局表查找
local dgsTextMeasureWidth = dgsTextMeasureWidth
local dxGetTextWidth, dxGetTextSize = dxGetTextWidth, dxGetTextSize
local tostring = tostring

local ZWJ = dgsZWJ

--------------------------------------------------------------------------------
-- 字体高度缓存（跨渲染器共享；字体+缩放种类很少）
--------------------------------------------------------------------------------

local fontHeightCache = {}

local function _fontHeight(font, scaleY)
    local key = tostring(font) .. "|" .. scaleY
    local h = fontHeightCache[key]
    if h then return h end
    h = dxGetFontHeight(scaleY or 1, font or "default") or 12
    fontHeightCache[key] = h
    return h
end

function dgsTextFlushFontMetrics()
    fontHeightCache = {}
end

--------------------------------------------------------------------------------
-- 工具
--------------------------------------------------------------------------------

-- 给一个 token 生成实际绘制字符串（词内拆段时补 ZWJ）
local function _drawString(text, joinL, joinR)
    if joinL then
        if joinR then return ZWJ .. text .. ZWJ end
        return ZWJ .. text
    elseif joinR then
        return text .. ZWJ
    end
    return text
end

-- 调试统计（/debugdgs）
local debugStats = { rtBytes = 0, rtCount = 0, shadowTexts = 0 }
function dgsGetTextDebugStats()
    return debugStats.rtBytes, debugStats.rtCount, debugStats.shadowTexts
end

-- DGS3 blurBox.fx（宏展开的 H/V 分离模糊）
local blurShaderCache = {}
local function getBlurShaders(level)
    level = math.max(1, math.min(24, math.floor(level + 0.5)))
    local c = blurShaderCache[level]
    if c then return c[1], c[2] end
    if type(dxCreateShader) ~= "function" or not fileExists("shader/blurBox.fx") then
        return nil
    end
    local h = dxCreateShader("shader/blurBox.fx", { MACRO_IsHorizontal = 1, MACRO_Level = level })
    local v = dxCreateShader("shader/blurBox.fx", { MACRO_Level = level })
    if not (isElement(h) and isElement(v)) then return nil end
    blurShaderCache[level] = { h, v }
    return h, v
end

local function _alphaColor(color, alpha)
    -- MTA 的 tocolor 可能返回负数（按有符号 32 位存 0xFFFFFFFF = -1）；
    -- 先归一到无符号，否则 alpha 会被算成 -1 → 0，文字直接不可见。
    if color < 0 then color = color + 0x100000000 end
    local a = ((color - color % 0x1000000) / 0x1000000) * alpha
    a = a - a % 1
    if a < 0 then a = 0 elseif a > 255 then a = 255 end
    return (color % 0x1000000) + a * 0x1000000
end





-- 把字符串按空格/制表符切成 token（空格独立成 token，行尾空格可整段丢弃）
local function _splitSpaces(text, out)
    local n = #out
    local pos, len = 1, #text
    while pos <= len do
        local a, b = sfind(text, "[ \t]+", pos)
        if a then
            if a > pos then
                n = n + 1
                out[n] = { text = ssub(text, pos, a - 1), space = false }
            end
            n = n + 1
            out[n] = { text = ssub(text, a, b), space = true }
            pos = b + 1
        else
            n = n + 1
            out[n] = { text = ssub(text, pos), space = false }
            break
        end
    end
    return out
end

-- 逐 run 的 text-shadow 解析结果缓存（raw 变了才重新解析）
local function _runShadowList(run)
    if run == nil or run.shadow == nil then return nil end
    if run._shadowRaw ~= run.shadow then
        run._shadowRaw = run.shadow
        run._textShadowList = dgsTextShadow.parseText(run.shadow)
    end
    return run._textShadowList
end

--------------------------------------------------------------------------------
-- 渲染器
--------------------------------------------------------------------------------

class "dgsTextRenderer" {
    dgsTextRenderer = function(self, text, options)
        options = options or {}

        self.tx = dgsText.new()

        self.defColor = options.color or 0xFFFFFFFF
        self.defFont = options.font or "default"
        self.defScaleX = options.scaleX or options.scale or 1
        self.defScaleY = options.scaleY or options.scale or self.defScaleX

        self.alignX = options.alignX or "left"
        self.alignY = options.alignY or "top"
        self.clip = options.clip or false
        self.wordBreak = options.wordBreak or false
        self.lineSpacing = options.lineSpacing or 2

        self.renderX, self.renderY = 0, 0
        self.renderW = options.width or 200
        self.renderH = options.height or 100

        self.bgColor = options.backgroundColor or nil   -- 整块文本背景（类似 CSS 的 inline 背景）
        -- CSS text-shadow 列表：[{x, y, blur, color}, ...]（可多条，逗号分隔）
        -- 注意它是"字形"的阴影（对文字剪影做模糊），不是盒子的 box-shadow。
        self.textShadows = options.shadow and dgsTextShadow.parseText(options.shadow) or nil
        self.shadowIntensity = options.shadowIntensity or 1
        self.shadow = self.textShadows and self.textShadows[1] or nil   -- 兼容旧字段（首条）
        self._textShadowColor = nil
        self.alpha = 1                                  -- 元素透明度（0~1）
        self.postGUI = false
        self.shaping = true                             -- 兼容旧字段（现在始终开启）

        self.dirty = true
        self.mode = "empty"
        self.singleText = nil                           -- plain/single 的最终绘制串
        self.single = nil                               -- single/plain 解析后的样式
        self.lines = nil                                -- flow 的行数据
        self.contentW, self.contentH = 0, 0

        -- 离屏缓存（RT）。带 shadow 的文本【强制】走缓存：阴影是 2 倍绘制，
        -- 不缓存的话每帧都要重画阴影副本。
        self.cacheEnabled = options.cacheEnabled or false
        self.cache = nil
        self.cacheDirty = true
        self._ox, self._oy = 0, 0                       -- 画进 RT 时的坐标平移
        self._alphaOverride = nil                       -- 画进 RT 时用 1，贴图时再乘元素 alpha
        self._textShadowPass = false                        -- 正在画"阴影剪影"
        self._textShadowFilter = nil                        -- 剪影只画这些 run（nil = 全部）
        self._suppressTextShadow = false                    -- 阴影已单独合成（模糊），正文不再画偏移副本
        self._suppressBg = false                        -- 背景已单独画过（保证 背景→阴影→正文 的顺序）

        -- 选择（只在 flow 模式下精确；plain 单次绘制不支持命中定位）
        self.selectable = options.selectable or false
        self.selStart, self.selEnd = nil, nil

        if text ~= nil then self:setText(text) end
        return self
    end,

    destroy = function(self)
        if self._mipRTs then
            for _, rt in pairs(self._mipRTs) do
                if isElement(rt) then dxDestroyElement(rt) end
            end
            self._mipRTs = nil
        end
        if type(dxDestroyElement) == "function" then
            if isElement(self._sRT1) then dxDestroyElement(self._sRT1) end
            if isElement(self._sRT2) then dxDestroyElement(self._sRT2) end
            if isElement(self._sRT3) then dxDestroyElement(self._sRT3) end
            if isElement(self._sRT4) then dxDestroyElement(self._sRT4) end
        end
        if self._sRTBytes then
            debugStats.rtBytes = debugStats.rtBytes - self._sRTBytes
            debugStats.rtCount = debugStats.rtCount - 7
            self._sRTBytes = nil
        end
        self._sRT1, self._sRT2, self._sRT3, self._sRT4 = nil, nil, nil, nil
        if self.cache then
            dgsTextCache.release(self)
            self.cache = nil
        end
        self.tx:clear()
        self.lines = nil
        self.singleText = nil
        self.single = nil
    end,

--------------------------------------------------------------------------------
-- 内容与样式
--------------------------------------------------------------------------------

    setText = function(self, data, defaultColor, defaultFont, defaultScale)
        if defaultColor ~= nil then self.defColor = defaultColor end
        if defaultFont ~= nil then self.defFont = defaultFont end
        if defaultScale ~= nil then
            self.defScaleX = defaultScale
            self.defScaleY = defaultScale
        end
        self.tx:set(data)
        self.dirty = true
        return self
    end,

    getText = function(self)
        return self.tx:getPlain()
    end,

    getTextData = function(self)
        return self.tx
    end,

    -- 兼容旧接口：旧 label 用 _tr.text 读原文
    getRawText = function(self)
        return self.tx:getRaw()
    end,

    isEmpty = function(self)
        return self.tx:isEmpty()
    end,

    needsDraw = function(self)
        return not self.tx:isEmpty()
    end,

    setDefaultColor = function(self, color)
        if color ~= nil and color ~= self.defColor then
            self.defColor = color
            self.dirty = true
        end
        return self
    end,

    setDefaultFont = function(self, font)
        if font ~= nil and font ~= self.defFont then
            self.defFont = font
            self.dirty = true
        end
        return self
    end,

    setDefaultScale = function(self, scaleX, scaleY)
        scaleX = scaleX or 1
        scaleY = scaleY or scaleX
        if scaleX ~= self.defScaleX or scaleY ~= self.defScaleY then
            self.defScaleX, self.defScaleY = scaleX, scaleY
            self.dirty = true
        end
        return self
    end,

    setAlpha = function(self, alpha)
        self.alpha = alpha or 1
        return self
    end,

    -- 缓存里按 alpha=1 绘制，贴图时再乘元素透明度 —— 改透明度不需要重建缓存
    _getAlpha = function(self)
        if self._alphaOverride ~= nil then return self._alphaOverride end
        return self.alpha
    end,

    setPostGUI = function(self, postGUI)
        self.postGUI = postGUI and true or false
        return self
    end,

    hasTextShadow = function(self)
        if self.textShadows and #self.textShadows > 0 then return true end
        if self.tx.kind == "rich" then
            local runs, n = self.tx:expandRuns()
            for i = 1, n do
                if runs[i].shadow then return true end
            end
        end
        return false
    end,

    setCacheEnabled = function(self, enabled)
        enabled = enabled and true or false
        if enabled ~= self.cacheEnabled then
            self.cacheEnabled = enabled
            if not enabled and self.cache then
                dgsTextCache.release(self)
                self.cache = nil
            end
        end
        return self
    end,

    isCacheEnabled = function(self)
        return self.cacheEnabled or false
    end,

    markCacheDirty = function(self)
        self.cacheDirty = true
        return self
    end,

    setBackgroundColor = function(self, color)
        if color ~= self.bgColor then
            self.bgColor = color
            self.cacheDirty = true     -- 背景是缓存内容的一部分
        end
        return self
    end,

    getBackgroundColor = function(self)
        return self.bgColor
    end,

    -- CSS text-shadow：支持字符串（逗号分隔多条）或 table（单条/多条）。
    -- 绘制时对"文字剪影"做模糊（字形形状），不是画一个盒子。
    setTextShadowIntensity = function(self, v)
        v = tonumber(v) or 1
        if v < 0 then v = 0 end
        self.shadowIntensity = v
        self._textShadowDirty = true
        return self
    end,

    getTextShadowIntensity = function(self)
        return self.shadowIntensity or 1
    end,


    setTextShadow = function(self, shadow)
        local parsed = shadow and dgsTextShadow.parseText(shadow) or nil
        self.textShadows = parsed
        self.shadow = parsed and parsed[1] or nil
        self.dirty = true      -- single 模式会把 shadow 解析进 self.single
        return self
    end,

    getTextShadow = function(self)
        return self.textShadows       -- CSS 语义：可能有多条
    end,


--------------------------------------------------------------------------------
-- 布局参数
--------------------------------------------------------------------------------

    getTextBounds = function(self)
        -- 和绘制保持一致：contentW/H 加上对齐偏移
        local cw, ch = self.contentW or 0, self.contentH or 0
        if cw <= 0 or ch <= 0 then
            return self.renderX, self.renderY, self.renderW, self.renderH
        end
        local ox, oy = 0, 0
        local ax, ay = self.alignX, self.alignY
        if ax == "center" then ox = (self.renderW - cw) / 2
        elseif ax == "right" then ox = self.renderW - cw end
        if ay == "center" then oy = (self.renderH - ch) / 2
        elseif ay == "bottom" then oy = self.renderH - ch end
        return self.renderX + ox, self.renderY + oy, cw, ch
    end,

    setRenderArea = function(self, x, y, w, h)
        x, y = x or 0, y or 0
        w, h = w or 200, h or 100
        if x ~= self.renderX or y ~= self.renderY or w ~= self.renderW or h ~= self.renderH then
            self.renderX, self.renderY, self.renderW, self.renderH = x, y, w, h
            -- RT 池改到真正构建缓存时再申请，避免"池已重建、缓存还指着旧 RT"的竞态
            self.dirty = true
        end
        return self
    end,

    _getMipRT = function(self, w, h)
        self._mipRTs = self._mipRTs or {}
        local key = w .. "x" .. h
        local rt = self._mipRTs[key]
        if isElement(rt) then return rt end
        rt = dxCreateRenderTarget(w, h, true)
        if rt and type(dxSetTextureEdge) == "function" then
            dxSetTextureEdge(rt, "clamp")
        end
        self._mipRTs[key] = rt
        return rt
    end,

    _ensureShadowBlurRTs = function(self, w, h, s1)
        s1 = s1 or 1
        local s2, s3 = s1 * 2, s1 * 4
        local function sz(d)
            return math.max(2, math.ceil(w / d)), math.max(2, math.ceil(h / d))
        end
        local aw, ah = sz(s1)
        local bw, bh = sz(s2)
        local cw, ch = sz(s3)
        if isElement(self._sRT1) and self._sRTW == w and self._sRTH == h and self._sRTS == s1 then
            local t = {}
            for i = 1, 10 do t[i] = self["_sRT" .. i] end
            return unpack(t)
        end
        if type(dxDestroyElement) == "function" then
            for i = 1, 10 do
                local rt = self["_sRT" .. i]
                if isElement(rt) then dxDestroyElement(rt) end
            end
        end
        self._sRT1 = dxCreateRenderTarget(w, h, true)
        for i = 2, 4 do self["_sRT" .. i] = dxCreateRenderTarget(aw, ah, true) end
        for i = 5, 7 do self["_sRT" .. i] = dxCreateRenderTarget(bw, bh, true) end
        for i = 8, 10 do self["_sRT" .. i] = dxCreateRenderTarget(cw, ch, true) end
        if type(dxSetTextureEdge) == "function" then
            for i = 1, 10 do
                local rt = self["_sRT" .. i]
                if isElement(rt) then dxSetTextureEdge(rt, "clamp") end
            end
        end
        if self._sRTBytes then
            debugStats.rtBytes = debugStats.rtBytes - self._sRTBytes
            debugStats.rtCount = debugStats.rtCount - 10
        end
        self._sRTBytes = (w * h + 3 * aw * ah + 3 * bw * bh + 3 * cw * ch) * 4
        debugStats.rtBytes = debugStats.rtBytes + self._sRTBytes
        debugStats.rtCount = debugStats.rtCount + 10
        self._sRTW, self._sRTH, self._sRTS = w, h, s1
        local t = {}
        for i = 1, 10 do t[i] = self["_sRT" .. i] end
        return unpack(t)
    end,

    setAlignX = function(self, align)
        if align and align ~= self.alignX then
            self.alignX = align
            self.dirty = true
        end
        return self
    end,

    setAlignY = function(self, align)
        if align and align ~= self.alignY then
            self.alignY = align
            self.dirty = true
        end
        return self
    end,

    setClip = function(self, clip)
        clip = clip and true or false
        if clip ~= self.clip then
            self.clip = clip
            self.dirty = true
        end
        return self
    end,

    setWordBreak = function(self, wordBreak)
        wordBreak = wordBreak and true or false
        if wordBreak ~= self.wordBreak then
            self.wordBreak = wordBreak
            self.dirty = true
        end
        return self
    end,

    setLineSpacing = function(self, spacing)
        if spacing ~= self.lineSpacing then
            self.lineSpacing = spacing or 0
            self.dirty = true
        end
        return self
    end,

    getContentSize = function(self)
        if self.dirty then self:updateLayout() end
        return self.contentW, self.contentH
    end,

    markDirty = function(self)
        self.dirty = true
        return self
    end,

    isDirty = function(self)
        return self.dirty
    end,

--------------------------------------------------------------------------------
-- 追加（inline image / element 走 rich 形态）
--------------------------------------------------------------------------------

    appendText = function(self, text, options)
        self.tx:appendText(text, options)
        self.dirty = true
        return self
    end,

    appendImage = function(self, texture, width, height, options)
        self.tx:appendImage(texture, width, height, options)
        self.dirty = true
        return self
    end,

    appendElement = function(self, element, width, height)
        self.tx:appendElement(element, width, height)
        self.dirty = true
        return self
    end,

    clear = function(self)
        self.tx:clear()
        self.dirty = true
        self.lines = nil
        self.singleText = nil
        return self
    end,

--------------------------------------------------------------------------------
-- 布局
--------------------------------------------------------------------------------

    -- 单段文本的样式解析（plain 用默认值；single 用该 run 自己的样式）
    _resolveSingle = function(self, run)
        return {
            text = run and run.text or self.tx:getPlain(),
            color = (run and run.color) or self.defColor,
            font = (run and run.font) or self.defFont,
            scaleX = (run and run.scaleX) or self.defScaleX,
            scaleY = (run and run.scaleY) or self.defScaleY,
            bg = run and run.bg or nil,
            shadow = run and _runShadowList(run) or nil,   -- CSS text-shadow 列表
        }
    end,

    _measureSingle = function(self, single)
        local maxW = self.wordBreak and self.renderW or 0
        local w, h = dxGetTextSize(single.text, maxW, single.scaleX, single.scaleY, single.font,
                                   self.wordBreak, false)
        self.contentW, self.contentH = w or 0, h or 0
    end,

    updateLayout = function(self)
        self.dirty = false
        local tx = self.tx

        if tx:isEmpty() then
            self.mode = "empty"
            self.singleText = nil
            self.single = nil
            self.lines = nil
            self.contentW, self.contentH = 0, 0
            return
        end

        if tx.kind == "plain" then
            self.mode = "plain"
            self.singleText = tx:getPlain()
            self.single = self:_resolveSingle(nil)
            self.lines = nil
            self:_measureSingle(self.single)
            return
        end

        -- rich：单段（例如 "#FF0000abc" 解析后只剩一段）不需要排版，直接 1 次绘制
        local runs, n = tx:expandRuns()
        if n == 1 and runs[1].kind == "text" then
            self.mode = "single"
            self.single = self:_resolveSingle(runs[1])
            self.singleText = self.single.text
            self.lines = nil
            self:_measureSingle(self.single)
            return
        end

        self.mode = "flow"
        self.singleText = nil
        self.single = nil
        self:_buildFlow()
    end,

    --[[
    构建 flow 行数据。

    token = { text, run, w, h, joinL, joinR, space, obj }
      obj 为 nil 表示文本；"image" / "element" 表示内联对象
      "break" token 表示硬换行
    ]]
    _buildTokens = function(self)
        local runs, n = self.tx:expandRuns()
        local tokens, count = {}, 0

        -- 1. run 之间的连接关系（阿拉伯词内拆段 → 两侧补 ZWJ）
        local joinL, joinR = {}, {}
        for i = 2, n do
            local prev, cur = runs[i - 1], runs[i]
            if prev.kind == "text" and cur.kind == "text"
               and dgsArabicCanJoin(prev.text, cur.text) then
                joinR[i - 1] = true
                joinL[i] = true
            end
        end

        -- 2. 逐 run 切 token
        for i = 1, n do
            local run = runs[i]

            if run.kind ~= "text" then
                count = count + 1
                tokens[count] = {
                    run = run, obj = run.kind, text = "",
                    w = run.iw or 16, h = run.ih or 16,
                    joinL = false, joinR = false,
                }
            else
                local text = run.text
                local firstToken, lastToken
                local pos, len = 1, #text

                while pos <= len do
                    local nl = sfind(text, "\n", pos, true)
                    local stop = nl and (nl - 1) or len
                    local chunk = ssub(text, pos, stop)

                    if #chunk > 0 then
                        local parts = _splitSpaces(chunk, {})
                        for k = 1, #parts do
                            local p = parts[k]
                            local token = {
                                run = run, text = p.text, space = p.space,
                                joinL = false, joinR = false,
                            }
                            token.w = dgsTextMeasureWidth(p.text,
                                        run.scaleX or self.defScaleX,
                                        run.font or self.defFont)
                            token.h = _fontHeight(run.font or self.defFont,
                                        run.scaleY or self.defScaleY)
                            count = count + 1
                            tokens[count] = token
                            firstToken = firstToken or token
                            lastToken = token
                        end
                    end

                    if nl then
                        count = count + 1
                        tokens[count] = { obj = "break" }
                        pos = nl + 1
                    else
                        pos = len + 1
                    end
                end

                if firstToken and joinL[i] then firstToken.joinL = true end
                if lastToken and joinR[i] then lastToken.joinR = true end
            end
        end

        return tokens
    end,

    _wrapTokens = function(self, tokens)
        local lines = {}
        local maxW = self.wordBreak and self.renderW or math.huge
        local line = { tokens = {}, width = 0 }

        local function flush()
            -- 行尾空格不计入宽度（CSS 语义）
            local ts = line.tokens
            while #ts > 0 and ts[#ts].space do
                line.width = line.width - ts[#ts].w
                ts[#ts] = nil
            end
            lines[#lines + 1] = line
            line = { tokens = {}, width = 0 }
        end

        for i = 1, #tokens do
            local token = tokens[i]
            if token.obj == "break" then
                flush()
            else
                if #line.tokens > 0 and line.width + token.w > maxW then
                    flush()
                    if token.space then token = nil end   -- 折行后的行首空格丢弃
                end
                if token then
                    line.tokens[#line.tokens + 1] = token
                    line.width = line.width + token.w
                end
            end
        end
        flush()

        return lines
    end,

    -- 一行内的视觉顺序：bidi 分段 → 段内 RTL 反转 → RTL 段落整体反转
    -- 最后把"空格 token"折叠成相邻 atom 之间的 gap（空格不单独绘制，省一次 draw）
    _orderLine = function(self, line)
        local tokens = line.tokens
        local count = #tokens
        if count == 0 then return {} end

        local ordered = {}

        -- 内联对象不参与 bidi（少见情况），保持逻辑顺序
        local hasObj = false
        for i = 1, count do
            if tokens[i].obj then hasObj = true break end
        end

        if hasObj then
            for i = 1, count do ordered[#ordered + 1] = tokens[i] end
        else
            -- 1. 行文本 + 每个 token 的字节区间
            local buf, pos = {}, 1
            for i = 1, count do
                local token = tokens[i]
                buf[#buf + 1] = token.text
                token.s = pos
                pos = pos + #token.text
                token.e = pos - 1
            end
            local text = concat(buf)

            local segs = dgsArabicBidiSegments(text)
            local baseRtl = dgsDetectDirection(text) == "RTL"

            -- 单段且不是 RTL 段落：逻辑顺序就是视觉顺序，无需切片
            if #segs <= 1 and not baseRtl then
                for i = 1, count do ordered[#ordered + 1] = tokens[i] end
            else
                -- 2. 把 token 按 bidi 段切开（只会在方向交界处切，交界处一定不连写）
                local segLists = {}
                for si = 1, #segs do
                    local seg = segs[si]
                    local list = {}
                    for i = 1, count do
                        local token = tokens[i]
                        if token.e >= seg.s and token.s <= seg.e then
                            local from = mathmax(token.s, seg.s) - token.s + 1
                            local to = mathmin(token.e, seg.e) - token.s + 1
                            if from <= to then
                                local piece
                                if from == 1 and to == #token.text then
                                    piece = token
                                else
                                    piece = {
                                        run = token.run,
                                        text = ssub(token.text, from, to),
                                        space = false,
                                        joinL = (from == 1) and token.joinL or false,
                                        joinR = (to == #token.text) and token.joinR or false,
                                        h = token.h,
                                    }
                                end
                                piece.dir = seg.dir
                                list[#list + 1] = piece
                            end
                        end
                    end
                    segLists[si] = list
                end

                -- 3. RTL 段内逆序；RTL 段落整体逆序（UAX#9 L2 的两级情形）
                for si = 1, #segLists do
                    local list = segLists[si]
                    if segs[si].dir == "rtl" then
                        local rev = {}
                        for k = #list, 1, -1 do rev[#rev + 1] = list[k] end
                        segLists[si] = rev
                    end
                end

                if baseRtl then
                    local rev = {}
                    for si = #segLists, 1, -1 do rev[#rev + 1] = segLists[si] end
                    segLists = rev
                end

                for si = 1, #segLists do
                    local list = segLists[si]
                    for k = 1, #list do ordered[#ordered + 1] = list[k] end
                end
            end
        end

        -- 4. 生成绘制串
        --    RTL 段：自己整形成 Presentation Forms，保证"测量宽度 = 实际绘制宽度"
        --    （dxGetTextWidth 量的是 isolated 字形，直接画原始文本会让每个词框偏宽，
        --      表现为词间距被撑大）。LTR 段 / 无阿拉伯字母时保持原始文本。
        for i = 1, #ordered do
            local atom = ordered[i]
            if atom.obj then
                atom.gap = 0
            else
                local drawText
                if atom.dir == "rtl" and dgsHasArabic(atom.text) then
                    drawText = dgsArabicShapeToPF(atom.text, atom.joinL, atom.joinR)
                end
                atom.drawText = drawText or _drawString(atom.text, atom.joinL, atom.joinR)
                atom.w = dgsTextMeasureWidth(atom.drawText,
                            atom.run.scaleX or self.defScaleX,
                            atom.run.font or self.defFont)
            end
        end

        -- 5. 空格 ← → gap：视觉顺序里空格跟在谁后面就属于谁前面的间隙。
        --    行首/行尾残留的空格直接丢弃（等价 CSS 的行尾空白折叠）。
        local compact, pending = {}, 0
        for i = 1, #ordered do
            local atom = ordered[i]
            if atom.space then
                pending = pending + (atom.w or 0)
            else
                atom.gap = pending
                pending = 0
                compact[#compact + 1] = atom
            end
        end

        return compact
    end,

    _buildFlow = function(self)
        local tokens = self:_buildTokens()
        local lines = self:_wrapTokens(tokens)

        local layout = {}
        local contentW, contentH = 0, 0
        local boxX, boxW = self.renderX, self.renderW

        for i = 1, #lines do
            local raw = lines[i]
            local atoms = self:_orderLine(raw)

            local lineW, lineH = 0, 0
            for k = 1, #atoms do
                local atom = atoms[k]
                lineW = lineW + (atom.gap or 0) + (atom.w or 0)
                if (atom.h or 0) > lineH then lineH = atom.h end
            end

            layout[i] = {
                atoms = atoms,
                width = lineW,
                height = lineH,
                y = 0,          -- applyLayout 里填
            }
            if lineW > contentW then contentW = lineW end
            contentH = contentH + lineH
        end

        if #layout > 1 then
            contentH = contentH + self.lineSpacing * (#layout - 1)
        end

        self.lines = layout
        self.contentW, self.contentH = contentW, contentH
        self:_applyAlignment()
    end,

    _applyAlignment = function(self)
        local lines = self.lines
        if not lines then return end

        local alignX, alignY = self.alignX, self.alignY
        local boxW, boxH = self.renderW, self.renderH
        local totalH = self.contentH

        local offsetY = 0
        if alignY == "center" then
            offsetY = mathmax(0, (boxH - totalH) / 2)
        elseif alignY == "bottom" then
            offsetY = mathmax(0, boxH - totalH)
        end

        for i = 1, #lines do
            local line = lines[i]
            local offsetX = 0
            if alignX == "center" then
                offsetX = (boxW - line.width) / 2
            elseif alignX == "right" then
                offsetX = boxW - line.width
            end

            local x = self.renderX + offsetX
            local lineY = self.renderY + offsetY

            for k = 1, #line.atoms do
                local atom = line.atoms[k]
                x = x + (atom.gap or 0)
                atom.x = x
                atom.y = lineY + mathfloor((line.height - (atom.h or 0)) / 2)
                x = x + (atom.w or 0)
            end

            line.y = lineY
            offsetY = offsetY + line.height + self.lineSpacing
        end
    end,

--------------------------------------------------------------------------------
-- 绘制
--------------------------------------------------------------------------------

    --[[
    单段绘制（plain / single）。
    永远不使用 dxDrawText 的 colorCoded 参数：颜色码在 dgsText 里已经解析成 run，
    绘制串里不含 "#RRGGBB" 颜色标记。这样 clip / wordBreak / 逐段 alpha 都由 DGS 自己控制。
    ]]
    _drawSingle = function(self, clip)
        local single = self.single
        if not single then return end

        local ox, oy = self._ox, self._oy
        local x, y, w, h = self.renderX + ox, self.renderY + oy, self.renderW, self.renderH
        local alpha = self:_getAlpha()
        local shadowPass = self._textShadowPass
        local color = _alphaColor(shadowPass and (self._textShadowColor or 0xAA000000)
                                  or single.color, alpha)
        local font, sx, sy = single.font, single.scaleX, single.scaleY

        if single.bg and not shadowPass then
            dxDrawRectangle(x, y, w, h, _alphaColor(single.bg, alpha), self.postGUI)
        end

        -- 直接绘制（没有缓存）时的降级：阴影按偏移副本画，无法模糊。
        -- 正常路径下只要有 shadow 就会被强制缓存，不会走到这里。
        if not shadowPass and not self._suppressTextShadow then
            local shadows = self.textShadows
            if shadows then
                for i = 1, #shadows do
                    local s = shadows[i]
                    dxDrawText(self.singleText, x + s.x, y + s.y, x + w + s.x, y + h + s.y,
                        _alphaColor(s.color, alpha), sx, sy, font,
                        self.alignX, self.alignY, false, false, self.postGUI, false, false)
                end
            end
            local runShadows = single.shadow   -- 逐 run 的 text-shadow（直接绘制时退化为偏移副本）
            if runShadows then
                for i = 1, #runShadows do
                    local s = runShadows[i]
                    dxDrawText(self.singleText, x + s.x, y + s.y, x + w + s.x, y + h + s.y,
                        _alphaColor(s.color, alpha), sx, sy, font,
                        self.alignX, self.alignY, false, false, self.postGUI, false, false)
                end
            end
        end

        dxDrawText(
            self.singleText,
            x, y, x + w, y + h,
            color,
            sx, sy, font,
            self.alignX, self.alignY,
            clip and true or self.clip,
            self.wordBreak,
            self.postGUI,
            false,      -- colorCoded: 永远关闭（颜色已在模型层解析）
            false
        )
    end,

    _drawFlow = function(self, clip)
        local lines = self.lines
        if not lines then return end

        local clipOn = clip and true or self.clip
        local boxX, boxW = self.renderX, self.renderW
        local ox, oy = self._ox, self._oy
        local alpha = self:_getAlpha()
        local shadowPass = self._textShadowPass
        local shadowFilter = self._textShadowFilter

        for li = 1, #lines do
            local line = lines[li]
            for k = 1, #line.atoms do
                local atom = line.atoms[k]

                -- 水平裁剪：完全在框外的段直接跳过（dxDrawText 的 clip 是按自己的
                -- 矩形裁的，没法裁到父框，所以至少要做可见性剔除）
                local skip = clipOn and (atom.x + atom.w <= boxX or atom.x >= boxX + boxW)

                -- 阴影剪影 pass：只画被选中 run 的文本（内联图片/元素不属于 text-shadow）
                if shadowPass and not skip then
                    if atom.obj or (shadowFilter and not shadowFilter[atom.run]) then
                        skip = true
                    end
                end

                if not skip then
                    local run = atom.run
                    local ax, ay = atom.x + ox, atom.y + oy

                    if atom.obj == "image" then
                        local color = _alphaColor(run.color or 0xFFFFFFFF, alpha)
                        dxDrawImage(ax, ay, atom.w, atom.h, run.image, 0, 0, 0, color, self.postGUI)
                    elseif atom.obj == "element" then
                        local element = run.element
                        if element and element.dt then
                            element.dt.cache = element.dt.cache or {}
                            element.dt.cache.position = element.dt.cache.position or {}
                            element.dt.cache.size = element.dt.cache.size or {}
                            element.dt.cache.position.x = ax
                            element.dt.cache.position.y = ay
                            element.dt.cache.size.w = atom.w
                            element.dt.cache.size.h = atom.h
                            if element.render then element:render() end
                        end
                    else
                        local font = run.font or self.defFont
                        local scaleX = run.scaleX or self.defScaleX
                        local scaleY = run.scaleY or self.defScaleY
                        local shadowPass = self._textShadowPass
                        local color = _alphaColor(shadowPass and (self._textShadowColor or 0xAA000000)
                                                  or (run.color or self.defColor), alpha)
                        local text = atom.drawText or atom.text

                        if run.bg and not shadowPass then
                            dxDrawRectangle(ax, ay, atom.w, atom.h,
                                _alphaColor(run.bg, alpha), self.postGUI)
                        end

                        -- 直接绘制的降级路径：阴影只能画偏移副本（不模糊）
                        if not shadowPass and not self._suppressTextShadow then
                            local shadows = self.textShadows
                            if shadows then
                                for si = 1, #shadows do
                                    local s = shadows[si]
                                    dxDrawText(text, ax + s.x, ay + s.y,
                                        ax + atom.w + s.x, ay + atom.h + s.y,
                                        _alphaColor(s.color, alpha), scaleX, scaleY, font,
                                        "left", "top", false, false, self.postGUI, false, false)
                                end
                            end

                            local runShadows = _runShadowList(run)
                            if runShadows then
                                for sj = 1, #runShadows do
                                    local s = runShadows[sj]
                                    dxDrawText(text, ax + s.x, ay + s.y,
                                        ax + atom.w + s.x, ay + atom.h + s.y,
                                        _alphaColor(s.color, alpha), scaleX, scaleY, font,
                                        "left", "top", false, false, self.postGUI, false, false)
                                end
                            end
                        end

                        dxDrawText(text, ax, ay, ax + atom.w, ay + atom.h,
                            color, scaleX, scaleY, font,
                            "left", "top", false, false, self.postGUI, false, false)
                    end
                end
            end
        end
    end,

    -- 内容绘制（不含选区高亮；缓存与直接绘制共用同一份逻辑）
    _drawContent = function(self, clip)
        if self.bgColor and not self._textShadowPass and not self._suppressBg then
            dxDrawRectangle(self.renderX + self._ox, self.renderY + self._oy,
                self.renderW, self.renderH,
                _alphaColor(self.bgColor, self:_getAlpha()), self.postGUI)
        end

        if self.mode == "flow" then
            self:_drawFlow(clip)
        else
            self:_drawSingle(clip)
        end
    end,

    --[[
    离屏缓存渲染。

    触发条件（任一）：
      · 显式 setCacheEnabled(true)
      · 文本带 shadow —— 强制缓存（阴影是 2 倍绘制，不缓存等于每帧重画）

    只有"值得缓存"的情况才走：多段 flow，或任意带 shadow 的文本。
    单段无阴影不缓存（本来就只有 1 次绘制，缓存反而多一次贴图）。
    ]]
    -- 阴影绘制：背景 → mip 叠加 → 正文（正文由缓存贴图）
    -- 热路径：局部化 API/字段，避免全局表查找与重复 self 索引
    _buildTextShadowLayers = function(self)
        self._textShadowLayerList = nil

        -- 按 run 分组：run 自带 text-shadow 优先，否则继承 renderer 级
        local groups = {}
        if self.mode == "flow" and self.tx.kind == "rich" then
            local runs, n = self.tx:expandRuns()
            local inherited = nil
            for ri = 1, n do
                local run = runs[ri]
                if run.kind == "text" then
                    local own = _runShadowList(run)
                    if own and #own > 0 then
                        groups[#groups + 1] = { filter = { [run] = true }, shadows = own }
                    elseif self.textShadows and #self.textShadows > 0 then
                        inherited = inherited or {}
                        inherited[run] = true
                    end
                end
            end
            if inherited then
                groups[#groups + 1] = { filter = inherited, shadows = self.textShadows }
            end
        elseif self.textShadows and #self.textShadows > 0 then
            groups[#groups + 1] = { filter = nil, shadows = self.textShadows }
        end
        if #groups == 0 then return end

        local gx, gy, gw, gh = self.renderX, self.renderY, self.renderW, self.renderH
        if self.getTextBounds then
            local bx, by, bw, bh = self:getTextBounds()
            if bx and bw and bw > 0 and bh and bh > 0 then gx, gy, gw, gh = bx, by, bw, bh end
        end

        local inten = self.shadowIntensity or 1
        if inten <= 0 then
            self._textShadowLayerList = {}
            return
        end

        local layers = {}
        for gi = 1, #groups do
            local group = groups[gi]
            local list = group.shadows
            for i = #list, 1, -1 do
                local sh = list[i]
                local R = math.max(1, sh.blur)
                local stages = 1
                local per = math.min(R, 112)
                -- 降采样步进 75%（RT = 原尺寸 × 0.75^k），比 1/2 更平滑
                local s1 = 1
                while s1 < 6 and per / s1 > 14 do s1 = s1 * 4 / 3 end
                local rl = per / s1
                local level
                if rl <= 4 then level = 4 elseif rl <= 6 then level = 6
                elseif rl <= 8 then level = 8 elseif rl <= 10 then level = 10
                elseif rl <= 12 then level = 12 else level = 14 end
                local tapStep = per / (level * s1)
                if tapStep > 1.0 then tapStep = 1.0 end
                local gain = 1
                if per > 8 then gain = (per / 12) ^ 2; if gain > 64 then gain = 64 end; if gain < 1 then gain = 1 end end
                gain = gain * inten; if gain > 256 then gain = 256 end
                local ppg = math.sqrt(gain)

                local shaderH, shaderV = getBlurShaders(level)
                local pad = math.ceil(per) + 4
                local pw, ph = gw + 2 * pad, gh + 2 * pad
                local rts = { self:_ensureShadowBlurRTs(pw, ph, s1) }
                local rt1, rt2, rt3, rt4, rt5, rt6, rt7 = rts[1], rts[2], rts[3], rts[4], rts[5], rts[6], rts[7]
                local aw, ah = math.max(2, math.ceil(pw / s1)), math.max(2, math.ceil(ph / s1))
                local bw, bh = math.max(2, math.ceil(pw / (s1 * 2))), math.max(2, math.ceil(ph / (s1 * 2)))

                if rt1 then
                    self._textShadowFilter = group.filter
                    if dxSetRenderTarget(rt1, true) then
                        self._textShadowPass = true
                        self._suppressTextShadow = true
                        self._textShadowColor = 0xFFFFFFFF
                        self._ox, self._oy = pad - gx, pad - gy
                        self:_drawContent(true)
                        self._textShadowPass = false
                        self._suppressTextShadow = false
                        self._textShadowFilter = nil
                        self._ox, self._oy = 0, 0
                        dxSetRenderTarget()
                    end

                    if not (shaderH and shaderV and rt2 and rt3 and rt4) then
                        -- 没有 shader 时只画剪影（headless 测试）
                    else
                    if dxSetRenderTarget(rt2, true) then
                        dxSetBlendMode("overwrite")
                        dxDrawImage(0, 0, aw, ah, rt1)
                        dxSetRenderTarget()
                        dxSetBlendMode("blend")
                    end
                    if dxSetRenderTarget(rt3, true) then
                        dxSetBlendMode("overwrite")
                        dxSetShaderValue(shaderH, "screenSource", rt2)
                        dxSetShaderValue(shaderH, "tapStep", tapStep)
                        dxSetShaderValue(shaderH, "alphaGain", ppg)
                        dxDrawImage(0, 0, aw, ah, shaderH)
                        dxSetRenderTarget()
                        dxSetBlendMode("blend")
                    end
                    if dxSetRenderTarget(rt4, true) then
                        dxSetBlendMode("overwrite")
                        dxSetShaderValue(shaderV, "screenSource", rt3)
                        dxSetShaderValue(shaderV, "tapStep", tapStep)
                        dxSetShaderValue(shaderV, "alphaGain", ppg)
                        dxDrawImage(0, 0, aw, ah, shaderV)
                        dxSetRenderTarget()
                        dxSetBlendMode("blend")
                    end

                    local tex, tw, th = rt4, aw, ah
                    if stages >= 2 then
                        -- 第二段：同一分辨率再做一次 H/V，累计半径 ≈ R
                        if dxSetRenderTarget(rt6, true) then
                            dxSetBlendMode("overwrite")
                            dxSetShaderValue(shaderH, "screenSource", rt4)
                            dxSetShaderValue(shaderH, "tapStep", tapStep)
                            dxSetShaderValue(shaderH, "alphaGain", 1.0)
                            dxDrawImage(0, 0, aw, ah, shaderH)
                            dxSetRenderTarget()
                            dxSetBlendMode("blend")
                        end
                        if dxSetRenderTarget(rt7, true) then
                            dxSetBlendMode("overwrite")
                            dxSetShaderValue(shaderV, "screenSource", rt6)
                            dxSetShaderValue(shaderV, "tapStep", tapStep)
                            dxSetShaderValue(shaderV, "alphaGain", 1.0)
                            dxDrawImage(0, 0, aw, ah, shaderV)
                            dxSetRenderTarget()
                            dxSetBlendMode("blend")
                        end
                        tex, tw, th = rt7, aw, ah
                    end

                    -- mip 金字塔逐级放大，减轻一次性放大的块状
                    if s1 > 1.01 then
                        local lvl = s1
                        while lvl > 1.01 do
                            lvl = lvl * 0.75
                            if lvl < 1 then lvl = 1 end
                            local nw = math.max(2, math.ceil(pw / lvl))
                            local nh = math.max(2, math.ceil(ph / lvl))
                            local dst = self:_getMipRT(nw, nh)
                            if not isElement(dst) then break end
                            if dxSetRenderTarget(dst, true) then
                                dxSetBlendMode("overwrite")
                                dxDrawImage(0, 0, nw, nh, tex)
                                dxSetRenderTarget()
                                dxSetBlendMode("blend")
                                tex, tw, th = dst, nw, nh
                            else
                                break
                            end
                        end
                    end

                    layers[#layers + 1] = {
                        tex = tex, color = sh.color,
                        pad = pad, pw = pw, ph = ph,
                        x = (gx - self.renderX) - pad + sh.x,
                        y = (gy - self.renderY) - pad + sh.y,
                    }
                    end
                end
            end
        end
        self._textShadowLayerList = layers
        self._textShadowDirty = false
    end,

    renderTextShadow = function(self, cache, clip)
        local layers = self._textShadowLayerList
        if not layers then return end
        local alpha = self:_getAlpha()
        local rx, ry = self.renderX, self.renderY
        for i = 1, #layers do
            local layer = layers[i]
            local col = layer.color or 0xFFFFFFFF
            local sa = mathfloor((mathfloor(col / 0x1000000) % 0x100) * alpha)
            if sa < 0 then sa = 0 elseif sa > 255 then sa = 255 end
            dxDrawImage(rx + layer.x, ry + layer.y, layer.pw, layer.ph, layer.tex,
                0, 0, 0, (col % 0x1000000) + sa * 0x1000000, self.postGUI)
        end
    end,

    _renderWithCache = function(self, clip)
        -- 阴影渲染器统一走新路径，绝不进缓存
        if self:hasTextShadow() then return true end
        if self.mode ~= "flow" and not self:hasTextShadow() then
            return false
        end

        local w = mathceil(self.renderW)
        local h = mathceil(self.renderH)
        if w <= 0 or h <= 0 then return false end

        local cache = dgsTextCache.get(self, w, h)
        if not cache then return false end
        self.cache = cache

        local texture = cache:getTexture()
        if not texture then return false end

        if self.cacheDirty or cache:isDirty() then

            local shadows = self.textShadows or {}
            local oldAlpha = self._alphaOverride
            local oldOx, oldOy = self._ox, self._oy

            self._alphaOverride = 1                 -- 元素透明度留到贴图时乘
            self._ox, self._oy = -self.renderX, -self.renderY
            self._textShadowPass, self._suppressTextShadow, self._suppressBg = false, false, false

            -- 1) 背景（beginRender 会清空缓存 RT）
            if not cache:beginRender() then
                self._ox, self._oy, self._alphaOverride = oldOx, oldOy, oldAlpha
                return false
            end
            if self.bgColor then
                dxDrawRectangle(0, 0, w, h, _alphaColor(self.bgColor, 1), self.postGUI)
            end
            cache:endRender()

            -- 2) 阴影（CSS 语义）
            --    · run 自带 text-shadow → 覆盖渲染器级（继承规则）
            --    · 没有的 run → 继承渲染器级
            --    · 每组的每条阴影单独做"剪影 → 模糊 → 合成"
            local groups = {}
            if self.mode == "flow" and self.tx.kind == "rich" then
                local runs, n = self.tx:expandRuns()
                local inheritedSet = nil
                for ri = 1, n do
                    local run = runs[ri]
                    if run.kind == "text" then
                        local own = _runShadowList(run)
                        if own and #own > 0 then
                            groups[#groups + 1] = { filter = { [run] = true }, shadows = own }
                        elseif #shadows > 0 then
                            inheritedSet = inheritedSet or {}
                            inheritedSet[run] = true
                        end
                    end
                end
                if inheritedSet then
                    groups[#groups + 1] = { filter = inheritedSet, shadows = shadows }
                end
            elseif #shadows > 0 then
                groups[#groups + 1] = { filter = nil, shadows = shadows }
            end


            local shadowLayers = {}
            local maxBlur = 0
            for si = 1, #shadows do
                local b = shadows[si].blur
                if b > maxBlur then maxBlur = b end
            end

            local MAX_R = 56
            local pad = (maxBlur > 0) and (math.ceil(math.min(maxBlur, MAX_R)) + 4) or 0
            local pw, ph = w + 2 * pad, h + 2 * pad

            local gx, gy = self.renderX, self.renderY
            if self.getTextBounds then
                local bx, by = self:getTextBounds()
                if bx then gx, gy = bx, by end
            end

            -- 2) 阴影：第二次独立绘制（只画字形剪影）
            self._suppressTextShadow = false
            self._suppressBg = true
            local SHADOW_DISABLED = true
            for gi = 1, SHADOW_DISABLED and 0 or #groups do
                local group = groups[gi]
                local list = group.shadows
                self._textShadowFilter = group.filter
                for i = #list, 1, -1 do
                    local sh = list[i]
                    local R = math.max(1, sh.blur)
                    local per = math.min(R, MAX_R)

                    local s1 = 1
                    while s1 < 8 and per / s1 > 7 do s1 = s1 * 2 end
                    local rl = per / s1
                    local level
                    if rl <= 4 then level = 4
                    elseif rl <= 6 then level = 6
                    elseif rl <= 8 then level = 8
                    elseif rl <= 10 then level = 10
                    else level = 12 end
                    local tapStep = per / (level * s1)
                    if tapStep > 1.0 then tapStep = 1.0 end

                    local alphaGain = 1
                    if per > 8 then
                        alphaGain = (per / 12) ^ 2
                        if alphaGain > 64 then alphaGain = 64 end
                        if alphaGain < 1 then alphaGain = 1 end
                    end
                    local perPassGain = math.sqrt(alphaGain)

                    local shaderH, shaderV = getBlurShaders(level)
                    local rt1, rt2, rt3, rt4 = self:_ensureShadowBlurRTs(pw, ph, s1)
                    local aw, ah = math.max(2, math.ceil(pw / s1)), math.max(2, math.ceil(ph / s1))

                    if rt1 and rt2 and rt3 and rt4 and shaderH and shaderV then
                        if dxSetRenderTarget(rt1, true) then
                            self._textShadowPass = true
                            self._textShadowColor = 0xFFFFFFFF
                            self._ox, self._oy = -self.renderX + pad, -self.renderY + pad
                            self:_drawContent(true)
                            self._textShadowPass = false
                            dxSetRenderTarget()
                            self._ox, self._oy = 0, 0
                        end

                        if dxSetRenderTarget(rt2, true) then
                            dxSetBlendMode("overwrite")
                            dxDrawImage(0, 0, aw, ah, rt1)
                            dxSetRenderTarget()
                            dxSetBlendMode("blend")
                        end
                        if dxSetRenderTarget(rt3, true) then
                            dxSetBlendMode("overwrite")
                            dxSetShaderValue(shaderH, "screenSource", rt2)
                            dxSetShaderValue(shaderH, "tapStep", tapStep)
                            dxSetShaderValue(shaderH, "alphaGain", perPassGain)
                            dxDrawImage(0, 0, aw, ah, shaderH)
                            dxSetRenderTarget()
                            dxSetBlendMode("blend")
                        end
                        if dxSetRenderTarget(rt4, true) then
                            dxSetBlendMode("overwrite")
                            dxSetShaderValue(shaderV, "screenSource", rt3)
                            dxSetShaderValue(shaderV, "tapStep", tapStep)
                            dxSetShaderValue(shaderV, "alphaGain", perPassGain)
                            dxDrawImage(0, 0, aw, ah, shaderV)
                            dxSetRenderTarget()
                            dxSetBlendMode("blend")
                        end

                        shadowLayers[#shadowLayers + 1] = {
                            tex = rt4,
                            color = sh.color,
                            blur = sh.blur,
                            pad = pad, pw = pw, ph = ph,
                            x = (gx - self.renderX) + sh.x,
                            y = (gy - self.renderY) + sh.y,
                        }
                    end
                end
            end
            self._suppressTextShadow = false
            self._suppressBg = false
            self._ox, self._oy = 0, 0

            cache.levels = (#shadowLayers > 0) and shadowLayers or nil

            self._textShadowFilter = nil

            -- 正文（恢复原来的路径）
            self._suppressTextShadow = (cache.levels ~= nil)
            self._suppressBg = (cache.levels ~= nil)
            if dxSetRenderTarget(texture, false) then
                self:_drawContent(true)
                cache:endRender()
                cache:clearDirty()
                self.cacheDirty = false
            end

            self._suppressTextShadow, self._suppressBg = false, false
            self._ox, self._oy = 0, 0
            self._alphaOverride = oldAlpha

            self._textShadowFilter = nil
            self._ox, self._oy = 0, 0
            self._alphaOverride = oldAlpha
        end

        self:renderTextShadow(cache)

        -- 内容在 RT 里是满 alpha；这里只乘元素透明度
        dxDrawImage(self.renderX, self.renderY, self.renderW, self.renderH, texture,
            0, 0, 0, _alphaColor(0xFFFFFFFF, self.alpha), clip and true or self.clip, self.postGUI)
        return true
    end,

    render = function(self, clip)
        if self.dirty then
            self:updateLayout()
            self._textShadowDirty = true
        end
        if self.mode == "empty" then return end

        if self:hasTextShadow() then
            if self._textShadowDirty ~= false then
                self:_buildTextShadowLayers()
                self._textShadowDirty = false
            end
            self:renderTextShadow(nil, clip)
            self._suppressTextShadow = true
            self:_drawContent(clip)
            self._suppressTextShadow = false
        else
            self._suppressTextShadow = false
            if self:isCacheEnabled() then
                if not self:_renderWithCache(clip) then
                    self:_drawContent(clip)
                end
            else
                self:_drawContent(clip)
            end
        end

        if self.selectable and self.selStart and self.selEnd then
            self:_drawSelection()
        end
    end,

--------------------------------------------------------------------------------
-- 选择（flow 模式；plain 单次绘制不提供精确命中）
--------------------------------------------------------------------------------

    setSelectable = function(self, selectable)
        self.selectable = selectable and true or false
        return self
    end,

    clearSelection = function(self)
        self.selStart, self.selEnd = nil, nil
        return self
    end,

    getSelectedText = function(self)
        if not self.selStart or not self.selEnd then return "" end
        local a, b = self.selStart, self.selEnd
        if a > b then a, b = b, a end
        return ssub(self.tx:getPlain(), a + 1, b)
    end,

    _offsetAt = function(self, mx, my)
        if self.dirty then self:updateLayout() end
        if self.mode ~= "flow" or not self.lines then return nil end

        local offset = 0
        for li = 1, #self.lines do
            local line = self.lines[li]
            for k = 1, #line.atoms do
                local atom = line.atoms[k]
                if atom.obj then
                    offset = offset + (atom.rawLen or 0)
                elseif mx >= atom.x and mx <= atom.x + atom.w
                     and my >= atom.y and my <= atom.y + atom.h then
                    local ratio = atom.w > 0 and ((mx - atom.x) / atom.w) or 0
                    local chars = dgsUtf8Len(atom.text)
                    local index = mathfloor(ratio * chars + 0.5)
                    -- 把字符下标换算回字节
                    local bytes = 0
                    local pos = 1
                    for _ = 1, index do
                        local b = sbyte(atom.text, pos)
                        if not b then break end
                        local step = (b < 0x80) and 1 or (b < 0xE0 and 2 or (b < 0xF0 and 3 or 4))
                        pos = pos + step
                        bytes = bytes + step
                    end
                    return offset + bytes
                end
                offset = offset + #(atom.text or "")
            end
        end
        return nil
    end,

    onMouseDown = function(self, mx, my)
        if not self.selectable then return end
        local offset = self:_offsetAt(mx, my)
        if offset then
            self.selStart, self.selEnd = offset, offset
        end
    end,

    onMouseMove = function(self, mx, my)
        if not self.selectable or not self.selStart then return end
        local offset = self:_offsetAt(mx, my)
        if offset then self.selEnd = offset end
    end,

    onMouseUp = function(self) end,

    _drawSelection = function(self)
        local a, b = self.selStart, self.selEnd
        if a == b then return end
        if a > b then a, b = b, a end

        local offset = 0
        for li = 1, #self.lines do
            local line = self.lines[li]
            for k = 1, #line.atoms do
                local atom = line.atoms[k]
                local len = #(atom.text or "")
                if not atom.obj and offset < b and offset + len > a then
                    local from = mathmax(a, offset) - offset
                    local to = mathmin(b, offset + len) - offset
                    local ratioS = len > 0 and (from / len) or 0
                    local ratioE = len > 0 and (to / len) or 0
                    dxDrawRectangle(atom.x + atom.w * ratioS, atom.y, atom.w * (ratioE - ratioS), atom.h,
                        tocolor(0, 120, 215, 160))
                end
                offset = offset + len
            end
        end
    end,
}

--------------------------------------------------------------------------------
-- dgsRichText —— 独立的富文本控件（可选：label 已经内置同样的渲染器）
--------------------------------------------------------------------------------

class "dgsRichText" {
    extends = {dgsElement2D},

    dgsRichText = function(self, x, y, width, height, text)
        dgsElement2D.dgsElement2D(self, "dgs-richtext")

        self.dt.position = { x = x or 0, y = y or 0 }
        self.dt.size = { w = width or 200, h = height or 100 }

        self.dt.textRenderer = dgsTextRenderer(nil, {
            width = width, height = height, selectable = true,
            wordBreak = true,
        })

        self.dt.focusable = true
    end,

    destroy = function(self)
        if self.dt.textRenderer then
            self.dt.textRenderer:destroy()
            self.dt.textRenderer = nil
        end
        dgsElement2D.destroy(self)
    end,

    getTextRenderer = function(self)
        return self.dt.textRenderer
    end,

    setText = function(self, data)
        self.dt.text = data
        self.dt.textRenderer:setText(data)
        self:markDirty()
        return true
    end,

    getText = function(self)
        return self.dt.text
    end,

    getSelectedText = function(self)
        return self.dt.textRenderer:getSelectedText()
    end,

    update = function(self)
        dgsElement2D.update(self)
        local cache = self.dt.cache
        local pos, size = cache.position, cache.size
        if pos and size and self.dt.textRenderer then
            self.dt.textRenderer:setRenderArea(pos.x, pos.y, size.w, size.h)
        end
    end,

    render = function(self)
        if not self:isVisible() then return end
        if self.dt.textRenderer then
            self.dt.textRenderer:render(self.dt.clip)
        end
    end,

    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end
        local cache = self.dt.cache
        local pos, size = cache.position, cache.size
        if not pos or not size then return false end
        return mouseX >= pos.x and mouseX <= pos.x + size.w
           and mouseY >= pos.y and mouseY <= pos.y + size.h
    end,

    onMouseDown = function(self, button, mouseX, mouseY)
        if button == "left" and self.dt.textRenderer then
            self.dt.textRenderer:onMouseDown(mouseX, mouseY)
        end
    end,

    onMouseMove = function(self, mouseX, mouseY)
        if self.dt.textRenderer then
            self.dt.textRenderer:onMouseMove(mouseX, mouseY)
        end
    end,

    onMouseUp = function(self, button, mouseX, mouseY)
        if button == "left" and self.dt.textRenderer then
            self.dt.textRenderer:onMouseUp(mouseX, mouseY)
        end
    end,
}

return {
    dgsTextRenderer = dgsTextRenderer,
    dgsRichText = dgsRichText,
}

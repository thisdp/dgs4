--[[
================================================================================
DGS4 Arabic / Bidi Text Utilities
================================================================================

职责（全部是纯函数，不碰渲染状态，可无头测试）：

  1. UTF-8 解码 / 编码        —— 不依赖 MTA 的 utf8 库，Lua 5.1 原生字节操作
  2. 阿拉伯字母识别            —— 主区 + Supplement + Extended-A + 表现形
  3. 连接类型 (joining type)   —— D(双向连接) / R(只连前) / U(不连) / C(连接符) / T(透明)
  4. 段间连接判定              —— dgsArabicCanJoin("ال", "رحمن") → 需要在边界插入 ZWJ
  5. 双向分段 (bidi-lite)      —— 把一行拆成 LTR / RTL 的连续段，供排版定序

为什么是 bidi-lite 而不是完整 UAX#9：
  MTA 的 dxDrawText 走 GDI/Uniscribe，**单次调用**本身就能正确处理阿拉伯文的
  连写与双向排序（这也是 test_richtext 里 [1] 的 gold 标准）。只有当富文本被
  拆成多个 run（不同颜色/字体）而必须分多次 dxDrawText 时，DGS 才需要自己决定
  "谁在左谁在右"。本模块只解决这个定位问题，字形的连写仍交给 GDI：
    · 同方向 run 的先后顺序        → bidi 段定序
    · 跨 run 的词内连写            → ZWJ 补位（见 dgsArabicCanJoin）
  因此不需要（也不应该）把文本转换成 Arabic Presentation Forms 再反转 ——
  那会破坏 GDI 自己的 shaping。

================================================================================
]]

local strbyte, strsub, strchar, strlen = string.byte, string.sub, string.char, string.len
local strfind = string.find

--------------------------------------------------------------------------------
-- 常量
--------------------------------------------------------------------------------

dgsZWJ  = "\226\128\141"   -- U+200D ZERO WIDTH JOINER
dgsZWNJ = "\226\128\140"   -- U+200C ZERO WIDTH NON-JOINER
dgsTATWEEL = "\217\128"    -- U+0640 ARABIC TATWEEL

local ZWJ_CP  = 0x200D
local ZWNJ_CP = 0x200C

--------------------------------------------------------------------------------
-- 1. UTF-8 编解码（纯 Lua，容错：坏字节记为 U+FFFD 并前进 1 字节）
--------------------------------------------------------------------------------

--[[
把字符串解码成码点数组：
  { {cp=0x0628, s=1, e=2}, {cp=0x0633, s=3, e=4}, ... }
s/e 是字符在原始字符串中的字节起止位置（含），排版/切片都要用到。
]]
function dgsUtf8Decode(text)
    local out, n, i, len = {}, 0, 1, #text
    while i <= len do
        local b = strbyte(text, i)
        local cp, nextPos

        if b < 0x80 then
            cp, nextPos = b, i + 1
        elseif b < 0xC0 then
            cp, nextPos = 0xFFFD, i + 1                        -- 游离的续字节
        elseif b < 0xE0 then
            local b2 = strbyte(text, i + 1)
            if b2 and b2 >= 0x80 and b2 < 0xC0 then
                cp, nextPos = (b - 0xC0) * 0x40 + (b2 - 0x80), i + 2
            else
                cp, nextPos = 0xFFFD, i + 1
            end
        elseif b < 0xF0 then
            local b2, b3 = strbyte(text, i + 1), strbyte(text, i + 2)
            if b2 and b2 >= 0x80 and b2 < 0xC0 and b3 and b3 >= 0x80 and b3 < 0xC0 then
                cp = (b - 0xE0) * 0x1000 + (b2 - 0x80) * 0x40 + (b3 - 0x80)
                nextPos = i + 3
            else
                cp, nextPos = 0xFFFD, i + 1
            end
        else
            local b2, b3, b4 = strbyte(text, i + 1), strbyte(text, i + 2), strbyte(text, i + 3)
            if b2 and b3 and b4 and b2 >= 0x80 and b2 < 0xC0 and b3 >= 0x80 and b3 < 0xC0 and b4 >= 0x80 and b4 < 0xC0 then
                cp = (b - 0xF0) * 0x40000 + (b2 - 0x80) * 0x1000 + (b3 - 0x80) * 0x40 + (b4 - 0x80)
                nextPos = i + 4
            else
                cp, nextPos = 0xFFFD, i + 1
            end
        end

        n = n + 1
        out[n] = { cp = cp, s = i, e = nextPos - 1 }
        i = nextPos
    end
    return out
end

function dgsUtf8Encode(cp)
    if cp < 0x80 then
        return strchar(cp)
    elseif cp < 0x800 then
        return strchar(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    elseif cp < 0x10000 then
        return strchar(0xE0 + math.floor(cp / 0x1000),
                       0x80 + math.floor(cp / 0x40) % 0x40,
                       0x80 + cp % 0x40)
    else
        return strchar(0xF0 + math.floor(cp / 0x40000),
                       0x80 + math.floor(cp / 0x1000) % 0x40,
                       0x80 + math.floor(cp / 0x40) % 0x40,
                       0x80 + cp % 0x40)
    end
end

-- 字符数（不是字节数）。CJK / 阿拉伯都算 1。
function dgsUtf8Len(text)
    if not text then return 0 end
    local n, i, len = 0, 1, #text
    local byte = strbyte
    while i <= len do
        local b = byte(text, i)
        if b < 0x80 then i = i + 1
        elseif b < 0xE0 then i = i + 2
        elseif b < 0xF0 then i = i + 3
        else i = i + 4 end
        n = n + 1
    end
    return n
end

--------------------------------------------------------------------------------
-- 2. 字符分类
--------------------------------------------------------------------------------

local function inRanges(cp, ranges)
    for i = 1, #ranges, 2 do
        if cp >= ranges[i] and cp <= ranges[i + 1] then return true end
    end
    return false
end

-- 阿拉伯字母（含 Supplement / Extended-A / 表现形）
local ARABIC_LETTER_RANGES = {
    0x0621, 0x063F,   -- 主区字母
    0x0641, 0x064A,
    0x066E, 0x066F,
    0x0671, 0x06D3,
    0x06D5, 0x06D5,
    0x06E5, 0x06E6,
    0x06EE, 0x06EF,
    0x0750, 0x077F,   -- Arabic Supplement
    0x08A0, 0x08FF,   -- Arabic Extended-A
    0xFB50, 0xFDFF,   -- Presentation Forms-A
    0xFE70, 0xFEFF,   -- Presentation Forms-B
}

-- 阿拉伯附加符号（harakat 等）：对连接是"透明"的
local ARABIC_MARK_RANGES = {
    0x0610, 0x061A,
    0x064B, 0x065F,
    0x0670, 0x0670,
    0x06D6, 0x06DC,
    0x06DF, 0x06E4,
    0x06E7, 0x06E8,
    0x06EA, 0x06ED,
    0x08D3, 0x08E1,
    0x08E3, 0x08FF,
}

-- 只从右侧（前一个字母）连接的字母
--   0622-0625 آأؤإ · 0627 ا · 0629 ة · 062F-0632 دذرز
--   0648 و · 0649 ى · 0671-0673 ٱٲٳ · 0688-0699 扩展区右连字母
local JOIN_RIGHT_ONLY = {
    0x0622, 0x0625, 0x0627, 0x0627, 0x0629, 0x0629,
    0x062F, 0x0632, 0x0648, 0x0648, 0x0649, 0x0649,
    0x0671, 0x0673, 0x0688, 0x0699, 0x06C0, 0x06C0,
    0x06C3, 0x06CB, 0x06CD, 0x06CD, 0x06CF, 0x06CF,
    0x06D2, 0x06D3, 0x06D5, 0x06D5, 0x06EE, 0x06EF,
}

-- 不连接的字母
local JOIN_NONE = {
    [0x0621] = true,   -- ء hamza
    [0x0674] = true,   -- ٴ
    [0x06DD] = true,   -- ۝ end of ayah
    [0x06DE] = true,
}

function dgsIsArabicChar(cp)
    return inRanges(cp, ARABIC_LETTER_RANGES)
end

function dgsIsArabicMark(cp)
    return inRanges(cp, ARABIC_MARK_RANGES)
        or cp == ZWJ_CP or cp == ZWNJ_CP
        or (cp >= 0x200B and cp <= 0x200F)
end

function dgsIsHebrewChar(cp)
    return cp >= 0x0590 and cp <= 0x05FF
end

--------------------------------------------------------------------------------
-- 3. 连接类型
--------------------------------------------------------------------------------

--[[
返回 "D" | "R" | "U" | "C" | "T" | nil
  D 双向连接（ب ت ن …）
  R 只连前一个字母（ا د ر و …）
  U 不连接（ء）
  C 连接符（ـ tatweel / ZWJ）
  T 透明（音符、harakat、格式符）—— 判定连接时跳过
]]
function dgsArabicJoiningType(cp)
    if dgsIsArabicMark(cp) then return "T" end
    if cp == 0x0640 then return "C" end          -- tatweel
    if cp == ZWJ_CP then return "C" end
    if cp == ZWNJ_CP then return "U" end
    if JOIN_NONE[cp] then return "U" end
    if inRanges(cp, JOIN_RIGHT_ONLY) then return "R" end
    if dgsIsArabicChar(cp) then return "D" end
    return nil
end

-- 解码 text 中从 pos 开始的一个字符（返回 cp）
local function _decodeCharAt(text, pos)
    local b = strbyte(text, pos)
    if not b then return nil end
    if b < 0x80 then return b end
    local b2 = strbyte(text, pos + 1)
    if b < 0xE0 then
        if not b2 then return nil end
        return (b - 0xC0) * 0x40 + (b2 - 0x80)
    elseif b < 0xF0 then
        local b3 = strbyte(text, pos + 2)
        if not b2 or not b3 then return nil end
        return (b - 0xE0) * 0x1000 + (b2 - 0x80) * 0x40 + (b3 - 0x80)
    else
        local b3, b4 = strbyte(text, pos + 2), strbyte(text, pos + 3)
        if not b2 or not b3 or not b4 then return nil end
        return (b - 0xF0) * 0x40000 + (b2 - 0x80) * 0x1000 + (b3 - 0x80) * 0x40 + (b4 - 0x80)
    end
end

-- 码点占用的字节数
local function _charBytes(cp)
    if cp < 0x80 then return 1
    elseif cp < 0x800 then return 2
    elseif cp < 0x10000 then return 3
    else return 4 end
end

-- 从"某个字符的最后一个字节"反推出它的首字节位置
local function _charStartEndingAt(text, i)
    local p, n = i, 0
    local b = strbyte(text, p)
    while p > 1 and n < 3 and b and b >= 0x80 and b < 0xC0 do
        p = p - 1
        n = n + 1
        b = strbyte(text, p)
    end
    return p
end

-- 前一个"实质"字母（跳过透明字符；遇到非阿拉伯立即返回 nil）
local function _lastBaseLetter(text)
    if not text or #text == 0 then return nil end
    local i = #text
    while i >= 1 do
        local startPos = _charStartEndingAt(text, i)
        local cp = _decodeCharAt(text, startPos)
        if not cp then return nil end
        local jt = dgsArabicJoiningType(cp)
        if jt == "T" then
            i = startPos - 1
        elseif jt then
            return cp
        else
            return nil
        end
    end
    return nil
end

-- 后一个"实质"字母
local function _firstBaseLetter(text)
    if not text or #text == 0 then return nil end
    local pos = 1
    while pos <= #text do
        local cp = _decodeCharAt(text, pos)
        if not cp then return nil end
        local jt = dgsArabicJoiningType(cp)
        if jt == "T" then
            pos = pos + _charBytes(cp)
        elseif jt then
            return cp
        else
            return nil
        end
    end
    return nil
end

--[[
两段文本在拼接处是否需要 ZWJ。
例：("ال", "رحمن") → true      —— 词内拆段，必须补 ZWJ 才能保持连写
    ("بسم ", "الله") → false   —— 边界是空格，本来就是两个词
    ("Hello", "عالم") → false  —— 拉丁/阿拉伯交界不连写
]]
function dgsArabicCanJoin(leftText, rightText)
    if not leftText or not rightText or #leftText == 0 or #rightText == 0 then return false end
    local cpLeft = _lastBaseLetter(leftText)
    local cpRight = _firstBaseLetter(rightText)
    if not cpLeft or not cpRight then return false end

    local j1 = dgsArabicJoiningType(cpLeft)
    local j2 = dgsArabicJoiningType(cpRight)
    if not j1 or not j2 then return false end

    local leftCanForward = (j1 == "D" or j1 == "C")
    local rightCanBackward = (j2 == "D" or j2 == "R" or j2 == "C")
    return leftCanForward and rightCanBackward
end

--------------------------------------------------------------------------------
-- 4. 快速检测（不分配表）
--------------------------------------------------------------------------------

--[[
是否含阿拉伯文字。用字节首字节做快速筛选，避免为每个 label 建字符串索引。
覆盖：U+0600-06FF、U+0750-077F、U+08A0-08FF、U+FB50-FDFF、U+FE70-FEFF、U+1EE00+。
]]
function dgsHasArabic(text)
    if not text or #text == 0 then return false end
    local i = 1
    while true do
        local a = strfind(text, "[\216-\219\221\224\239\240]", i)
        if not a then return false end
        local b = strbyte(text, a)
        if b <= 0xDB then
            return true                                     -- U+0600-06FF
        end
        local b2 = strbyte(text, a + 1)
        if b == 0xDD then                                   -- U+0750-077F
            if b2 and b2 >= 0x90 and b2 <= 0x9F then return true end
        elseif b == 0xE0 then                               -- U+08A0-08FF
            local b3 = strbyte(text, a + 2)
            if b2 == 0xA2 and b3 and b3 >= 0xA0 then return true end
            if b2 == 0xA3 and b3 and b3 <= 0xBF then return true end
        elseif b == 0xEF then                               -- FB50-FDFF / FE70-FEFF
            if b2 and ((b2 >= 0xAD and b2 <= 0xB7) or (b2 >= 0xB9 and b2 <= 0xBB)) then
                return true
            end
        elseif b == 0xF0 then                               -- U+1EE00-1EEFF
            local b3, b4 = strbyte(text, a + 2), strbyte(text, a + 3)
            if b2 == 0x9E and b3 and b3 >= 0xB8 and b4 then return true end
        end
        i = a + 1
    end
end

function dgsHasHebrew(text)
    if not text then return false end
    return strfind(text, "[\215]") ~= nil
end

--------------------------------------------------------------------------------
-- 5. 方向检测
--------------------------------------------------------------------------------

local function _strongDir(cp)
    if dgsIsArabicChar(cp) or dgsIsHebrewChar(cp) then return "rtl" end
    -- 拉丁 / 希腊 / 西里尔 / CJK / 其它字母一律视为 LTR
    if cp >= 0x41 and cp <= 0x5A then return "ltr" end
    if cp >= 0x61 and cp <= 0x7A then return "ltr" end
    if cp >= 0xC0 and cp <= 0x24F then return "ltr" end
    if cp >= 0x370 and cp <= 0x4FF then return "ltr" end
    if cp >= 0x2E80 and cp <= 0x9FFF then return "ltr" end
    if cp >= 0xAC00 and cp <= 0xD7AF then return "ltr" end
    if cp >= 0xFF00 and cp <= 0xFFEF then return "ltr" end
    return nil
end

-- 段落基方向：第一个强方向字符决定；没有强字符时 LTR
function dgsDetectDirection(text)
    if not text or #text == 0 then return "LTR" end
    local chars = dgsUtf8Decode(text)
    for i = 1, #chars do
        local d = _strongDir(chars[i].cp)
        if d then return d == "rtl" and "RTL" or "LTR" end
    end
    return "LTR"
end

function dgsIsRtl(text)
    return dgsDetectDirection(text) == "RTL"
end

--------------------------------------------------------------------------------
-- 6. 双向分段 (bidi-lite)
--------------------------------------------------------------------------------

--[[
把一行文本拆成方向连续的段（逻辑顺序），供排版决定视觉顺序。

返回： { {s=1, e=7, dir="rtl"}, {s=8, e=20, dir="ltr"}, ... }
  · s/e 是字节位置（含），与 dgsUtf8Decode 对齐
  · 中性字符（空格、标点、数字）跟随前一个强方向；段首跟随段落基方向
  · 数字（EN/AN）刻意不单独成段：让 GDI 在同一个字符串内部处理数字的 LTR 顺序，
    这正是单次 dxDrawText 的 gold 行为

注意：这是给"分 run 绘制"用的定序器，不改变字符顺序，不做镜像。
]]
function dgsArabicBidiSegments(text)
    local chars = dgsUtf8Decode(text)
    local n = #chars
    if n == 0 then return {} end

    -- 1. 强方向（nil = 中性）
    local strong = {}
    local base = nil
    local baseCount = 0
    for i = 1, n do
        local d = _strongDir(chars[i].cp)
        strong[i] = d
        if d then
            baseCount = baseCount + 1
            if not base then base = d end
        end
    end
    base = base or "LTR"

    -- 2. 中性字符跟随前一个强方向；段首跟随基方向
    local resolved = {}
    local prevDir = base
    for i = 1, n do
        if strong[i] then
            prevDir = strong[i]
            resolved[i] = prevDir
        else
            resolved[i] = prevDir
        end
    end

    -- 3. 合并连续同向字符
    local segs, cur = {}, nil
    for i = 1, n do
        local dir = resolved[i]
        if cur and cur.dir == dir then
            cur.e = chars[i].e
        else
            cur = { s = chars[i].s, e = chars[i].e, dir = dir }
            segs[#segs + 1] = cur
        end
    end

    return segs
end

function dgsArabicBaseDirection(text)
    return dgsDetectDirection(text)
end

--------------------------------------------------------------------------------
-- 7. 兼容层：旧 API（旧 text.lua / 外部插件可能还在用）
--------------------------------------------------------------------------------

-- 旧接口：按字符类型粗略分段（阿拉伯 / 其他），排版已不再依赖它
function dgsSplitMixedText(text)
    if not text or #text == 0 then return {} end
    local result = {}
    local chars = dgsUtf8Decode(text)
    local buf, bufType = "", nil
    for i = 1, #chars do
        local c = chars[i]
        local t = dgsIsArabicChar(c.cp) and "arabic" or "ltr"
        if t ~= bufType then
            if #buf > 0 then result[#result + 1] = { text = buf, type = bufType } end
            buf, bufType = "", t
        end
        buf = buf .. strsub(text, c.s, c.e)
    end
    if #buf > 0 then result[#result + 1] = { text = buf, type = bufType } end
    return result
end

--[[
解析 #RRGGBB 颜色代码字符串 → 分段表
"#FF6464بسم #FFC864الله" → {{text="بسم ", color=0xFFFF6464}, {text="الله", color=0xFFFFC864}}
（保留旧签名 / 兼容外部插件；新的 dgsText 模型在 set() 时就把颜色码解析成 run，
 渲染路径不再依赖 dxDrawText 的 colorCoded）
]]
function dgsParseColorCoded(text, defaultColor, defaultFont, defaultScale)
    if not text or #text == 0 then return {} end
    local result = {}
    local pos = 1
    local curColor = defaultColor or tocolor(255, 255, 255, 255)
    local buf = ""

    while pos <= #text do
        if strbyte(text, pos) == 0x23 and pos + 6 <= #text then
            local hex = strsub(text, pos + 1, pos + 6)
            local r, g, b = tonumber(strsub(hex, 1, 2), 16), tonumber(strsub(hex, 3, 4), 16), tonumber(strsub(hex, 5, 6), 16)
            if r and g and b then
                if #buf > 0 then
                    result[#result + 1] = { text = buf, color = curColor }
                end
                buf = ""
                curColor = tocolor(r, g, b, 255)
                pos = pos + 7
            else
                buf = buf .. strsub(text, pos, pos)
                pos = pos + 1
            end
        else
            buf = buf .. strsub(text, pos, pos)
            pos = pos + 1
        end
    end
    if #buf > 0 then
        result[#result + 1] = { text = buf, color = curColor }
    end
    return result
end

--------------------------------------------------------------------------------
-- 8. 阿拉伯文整形：转成 Presentation Forms（仅用于"拆成多次绘制"的 run）
--------------------------------------------------------------------------------
--[[
为什么需要：
  dxDrawText 绘制时 GDI 会做连写（shaping），但 dxGetTextWidth 测的是
  isolated 字形，宽度偏大。flow 模式下每个 run 是独立的 dxDrawText + 独立
  测量框，于是框比实际字宽 → 词间出现大空隙。

  解决办法：把 RTL run 自己转成 Presentation Forms-B（连写后的字形码点），
  按视觉顺序（LTR）排列，再测量/绘制同一个字符串 —— 测量与绘制完全一致。
  plain / single 路径（整行一次 dxDrawText）仍然用原始文本，保持 GDI 的 gold 行为。

  只覆盖阿拉伯文主区（0621-064A）；其它扩展字母没有映射时返回 nil，
  调用方回退到原始文本 + ZWJ。
]]

local PF_FORMS = {
    [0x0621] = {0xFE80},
    [0x0622] = {0xFE81, 0xFE82},
    [0x0623] = {0xFE83, 0xFE84},
    [0x0624] = {0xFE85, 0xFE86},
    [0x0625] = {0xFE87, 0xFE88},
    [0x0626] = {0xFE89, 0xFE8A, 0xFE8B, 0xFE8C},
    [0x0627] = {0xFE8D, 0xFE8E},
    [0x0628] = {0xFE8F, 0xFE90, 0xFE91, 0xFE92},
    [0x0629] = {0xFE93, 0xFE94},
    [0x062A] = {0xFE95, 0xFE96, 0xFE97, 0xFE98},
    [0x062B] = {0xFE99, 0xFE9A, 0xFE9B, 0xFE9C},
    [0x062C] = {0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0},
    [0x062D] = {0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4},
    [0x062E] = {0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8},
    [0x062F] = {0xFEA9, 0xFEAA},
    [0x0630] = {0xFEAB, 0xFEAC},
    [0x0631] = {0xFEAD, 0xFEAE},
    [0x0632] = {0xFEAF, 0xFEB0},
    [0x0633] = {0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4},
    [0x0634] = {0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8},
    [0x0635] = {0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC},
    [0x0636] = {0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0},
    [0x0637] = {0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4},
    [0x0638] = {0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8},
    [0x0639] = {0xFEC9, 0xFECA, 0xFECB, 0xFECC},
    [0x063A] = {0xFECD, 0xFECE, 0xFECF, 0xFED0},
    [0x0641] = {0xFED1, 0xFED2, 0xFED3, 0xFED4},
    [0x0642] = {0xFED5, 0xFED6, 0xFED7, 0xFED8},
    [0x0643] = {0xFED9, 0xFEDA, 0xFEDB, 0xFEDC},
    [0x0644] = {0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0},
    [0x0645] = {0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4},
    [0x0646] = {0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8},
    [0x0647] = {0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC},
    [0x0648] = {0xFEED, 0xFEEE},
    [0x0649] = {0xFEEF, 0xFEF0},
    [0x064A] = {0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4},
}

local LAM_ALEF = {
    [0x0622] = {0xFEF5, 0xFEF6},
    [0x0623] = {0xFEF7, 0xFEF8},
    [0x0625] = {0xFEF9, 0xFEFA},
    [0x0627] = {0xFEFB, 0xFEFC},
}

local ZWJ_CP, ZWNJ_CP = 0x200D, 0x200C

local function _canForward(t) return t == "D" or t == "C" end
local function _canBackward(t) return t == "D" or t == "R" or t == "C" end

--[[
把一段 RTL 文本整形成 Presentation Forms，并按 LTR 视觉顺序排列。
joinL/joinR 表示与相邻 run 在词内相连（由 dgsArabicCanJoin 决定）。
找不到任何映射时返回 nil（调用方应回退到原始文本）。
]]
function dgsArabicShapeToPF(text, joinL, joinR)
    if not text or #text == 0 or not dgsHasArabic(text) then return nil end

    local chars = dgsUtf8Decode(text)

    -- 1. 归并成 cluster：基字母 + 其后的透明符号（音符）
    local items = {}
    for i = 1, #chars do
        local cp = chars[i].cp
        local jt = dgsArabicJoiningType(cp)

        if cp == ZWJ_CP or cp == ZWNJ_CP then
            -- 连接控制符：参与连接判定，但不输出
            items[#items + 1] = { cp = cp, type = jt, output = false }
        elseif jt == "T" then
            local last = items[#items]
            if last and last.type ~= "T" then
                last.marks = last.marks or {}
                last.marks[#last.marks + 1] = cp
            else
                items[#items + 1] = { cp = cp, type = "T", output = false }
            end
        else
            items[#items + 1] = { cp = cp, type = jt, output = true }
        end
    end

    -- 2. 输出基字母的下标序列
    local bases = {}
    for i = 1, #items do
        if items[i].output then bases[#bases + 1] = i end
    end
    if #bases == 0 then return nil end

    -- 3. 选形（isolated / final / initial / medial）
    local clusters = {}
    local shapedAny = false
    local k = 1

    while k <= #bases do
        local it = items[bases[k]]
        local prev = k > 1 and items[bases[k - 1]] or nil
        local nxt = (k < #bases) and items[bases[k + 1]] or nil

        local prevJoin = prev and _canForward(prev.type) and _canBackward(it.type) or false
        local nextJoin = nxt and _canForward(it.type) and _canBackward(nxt.type) or false
        if not prev and joinL then prevJoin = true end
        if not nxt and joinR then nextJoin = true end

        local cpOut = it.cp

        if it.cp == 0x0644 and nxt and LAM_ALEF[nxt.cp] and nextJoin then
            -- lam-alef 连字
            local lig = LAM_ALEF[nxt.cp]
            cpOut = prevJoin and lig[2] or lig[1]
            shapedAny = true
            k = k + 1                     -- 吞掉 alef
        else
            local forms = PF_FORMS[it.cp]
            if forms then
                if it.type == "D" and prevJoin and nextJoin and forms[4] then
                    cpOut = forms[4]
                elseif prevJoin and forms[2] then
                    cpOut = forms[2]
                elseif nextJoin and forms[3] then
                    cpOut = forms[3]
                else
                    cpOut = forms[1]
                end
                shapedAny = true
            end
        end

        clusters[#clusters + 1] = {
            cp = cpOut,
            marks = it.marks,
            rtl = (it.type ~= nil),       -- 阿拉伯字母/附加符号为 RTL
        }
        k = k + 1
    end

    if not shapedAny then return nil end

    -- 4. 按 RTL 基准做视觉排序：段整体逆序，RTL 段内 cluster 逆序，LTR 段保持
    local runs = {}
    for i = 1, #clusters do
        local c = clusters[i]
        local last = runs[#runs]
        if last and last.rtl == c.rtl then
            last.items[#last.items + 1] = c
        else
            runs[#runs + 1] = { rtl = c.rtl, items = { c } }
        end
    end

    local orderedClusters = {}
    for r = #runs, 1, -1 do
        local run = runs[r]
        if run.rtl then
            for j = #run.items, 1, -1 do orderedClusters[#orderedClusters + 1] = run.items[j] end
        else
            for j = 1, #run.items do orderedClusters[#orderedClusters + 1] = run.items[j] end
        end
    end

    --[[
    5. 用 LRM (U+200E) 把相邻字形隔开。

    PF 码点的 bidi class 仍是 AL（阿拉伯字母）。如果整串直接交给 dxDrawText，
    GDI 会把它们当成一个 RTL run 再反转一次，把我们排好的视觉顺序又倒回去，
    并且按错误上下文选形 —— 表现就是"字母分离/顺序错乱"。
    LRM 是强 LTR 字符且零宽：每个 PF 字形被夹成独立的 LTR run，
    顺序不再被 bidi 改写，测量宽度也不变。
    ]]
    local LRM = "\226\128\142"   -- U+200E LEFT-TO-RIGHT MARK
    local buf = {}

    for i = 1, #orderedClusters do
        local c = orderedClusters[i]
        buf[#buf + 1] = dgsUtf8Encode(c.cp)
        if c.marks then
            for m = 1, #c.marks do buf[#buf + 1] = dgsUtf8Encode(c.marks[m]) end
        end
        if i < #orderedClusters then buf[#buf + 1] = LRM end
    end

    return table.concat(buf)
end

--[[
================================================================================
DGS4 paragraph layout: line breaking, mixed-direction runs, cursor and click positions
================================================================================

A paragraph (a run of characters without newline) is represented by one table:

  text      source text              n        character count (Unicode characters, not bytes)
  spans     styles, optional: { { from character, to character, style }, ... }, in order, non-overlapping
  lines     laid-out lines, nil means it needs relayout
  height    total height

Style: { color, font, scaleX, scaleY, bg, image, w, h, alt }. image is an image inserted in the text
(texture, shader or animated-image plugin all work); it occupies one character (U+FFFC); alt is the text that replaces it when extracting plain text.

A line: { from, to, y, h, w, runs }. runs are the segments to draw left to right, split only when actually drawing or computing positions.

Plain text without Arabic or Hebrew paragraphs take the shortcut: the whole line is one segment, one dxDrawText.

Cursor position i means after the i-th character (0 is before the first).
================================================================================
]]

local byte, find, sub, gsub = string.byte, string.find, string.sub, string.gsub
local floor, max, min = math.floor, math.max, math.min
local concat = table.concat
local textWidth, fontHeight = dxGetTextWidth, dxGetFontHeight

dgsObjectChar = "\239\191\188"      -- U+FFFC, the position an image occupies in the source text
local OBJECT = 0xFFFC
local LRM = "\226\128\142"

function dgsUtf8Length(text)
    if not find(text, "[\128-\255]") then return #text end
    return select(2, gsub(text, "[^\128-\191]", ""))
end

--[[
All rich-text forms are normalized to text + style runs. Each run can be a string, or
  { text = , color = , font = , scale = (or scaleX, scaleY), background = , shadow = CSS shadow, bold = true, link = target }
  { image = , width = , height = , color = , alt = text to use when extracting plain text }
Colors can be numbers, or "#FF0000", "rgba(...)". When coded is true, #RRGGBB inside a run is treated as a color code.
]]
local colorOf = dgsReadColor
function dgsParseRichText(value, coded)
    if type(value) ~= "table" then return tostring(value == nil and "" or value) end
    if value.text or value.image or value.texture then value = { value } end
    local out, spans, at = {}, {}, 0
    for i = 1, #value do
        local e = value[i]
        if type(e) ~= "table" then e = { text = e } end
        local image = e.image or e.texture
        local link = e.link ~= nil and e.link ~= false and tostring(e.link) or nil
        local text = image and dgsObjectChar or tostring(e.text or e[1] or "")
        local count = image and 1 or dgsUtf8Length(text)
        local style
        if image then
            style = { image = image, w = e.width or e.iw or 20, h = e.height or e.ih or 20, alt = e.alt, color = colorOf(e.color),
                link = link, linkRef = link and {} or nil }
        else
            local font = dgsCSSResolveFont(e.font)
            local sx, sy = e.scaleX or e.scale, e.scaleY or e.scale
            local bg, shadow = e.bg or e.background or e.backgroundColor, e.shadow and dgsTextShadow.parseText(e.shadow) or nil
            if e.color or font or e.bold or sx or sy or bg or shadow or link then
                style = { color = colorOf(e.color), font = font, bold = e.bold and true or nil, scaleX = sx, scaleY = sy or sx, bg = colorOf(bg), shadow = shadow,
                    link = link, linkRef = link and {} or nil }
            end
        end
        if coded and not image and find(text, "#%x%x%x%x%x%x") then
            local parts
            text, parts = dgsParseColorCodes(text)
            count = dgsUtf8Length(text)
            local done = 0
            for _, part in ipairs(parts or {}) do       -- Color codes override the run's color; other styles stay
                if style and part[1] > done + 1 then spans[#spans + 1] = { at + done + 1, at + part[1] - 1, style } end
                local mixed = { color = part[3].color }
                for k, v in pairs(style or {}) do if k ~= "color" then mixed[k] = v end end
                spans[#spans + 1] = { at + part[1], at + part[2], mixed }
                done = part[2]
            end
            if style and count > done then spans[#spans + 1] = { at + done + 1, at + count, style } end
        elseif style and count > 0 then
            spans[#spans + 1] = { at + 1, at + count, style }
        end
        out[#out + 1] = text
        at = at + count
    end
    return concat(out), spans[1] and spans or nil
end

function dgsParagraph(text, spans)
    return { text = text, spans = spans }
end

-- "plain#FF0000red" → "plainred" and styles. Color codes carry no alpha; they inherit the alpha of the text they appear in
function dgsParseColorCodes(text)
    local out, spans, count, at, style = {}, {}, 0, 1, nil
    local function add(to)
        if to < at then return end
        local part = sub(text, at, to)
        local n = select(2, gsub(part, "[^\128-\191]", ""))
        if style then spans[#spans + 1] = { count + 1, count + n, style } end
        out[#out + 1], count = part, count + n
    end
    for start, code, stop in text:gmatch("()#(%x%x%x%x%x%x)()") do
        add(start - 1)
        style, at = { color = 0xFF000000 + tonumber(code, 16) }, stop
    end
    add(#text)
    return concat(out), spans[1] and spans or nil
end

-- ==================== Character access ====================

-- Byte offset where each character starts; returns false for pure ASCII (characters and bytes correspond one to one)
local function offsets(p)
    local off = p.off
    if off ~= nil then return off end
    local text = p.text
    if not find(text, "[\128-\255]") then
        p.off, p.n = false, #text
        return false
    end
    off = {}
    local i, n, size = 1, 0, #text
    while i <= size do
        n = n + 1
        off[n] = i
        local b = byte(text, i)
        i = i + (b < 0xC0 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4)
    end
    off[n + 1] = size + 1
    p.off, p.n = off, n
    return off
end

function dgsParagraphLength(p)
    if not p.n then offsets(p) end
    return p.n
end

-- Characters i through j
local function slice(p, i, j)
    if i > j then return "" end
    local off = offsets(p)
    if not off then return sub(p.text, i, j) end
    return sub(p.text, off[i] or #p.text + 1, (off[j + 1] or #p.text + 1) - 1)
end
dgsParagraphSlice = slice

local function codepoints(p)
    if p.cps then return p.cps end
    local cps, text, off = {}, p.text, offsets(p)
    if not off then
        for i = 1, p.n do cps[i] = byte(text, i) end
    else
        for i = 1, p.n do
            local a, b, c, d = byte(text, off[i], off[i + 1] - 1)
            if not b then cps[i] = a
            elseif not c then cps[i] = (a % 32) * 64 + b % 64
            elseif not d then cps[i] = (a % 16) * 4096 + (b % 64) * 64 + c % 64
            else cps[i] = (a % 8) * 262144 + (b % 64) * 4096 + (c % 64) * 64 + d % 64 end
        end
    end
    p.cps = cps
    return cps
end
dgsParagraphCodepoints = codepoints

-- Whether there is any right-to-left character. D6–DF are the leading bytes of Hebrew and the Arabic main block; the rest cover supplementary, presentation and direction-sign blocks
function dgsHasRtl(text)
    if not find(text, "[\214-\239]") then return false end
    return (find(text, "[\214-\223][\128-\191]") or find(text, "\224[\160-\163]") or find(text, "\239[\172-\187]") or find(text, "\226\128\143")) and true or false
end
local hasRtl = dgsHasRtl

local function analyse(p, base)
    if p.rtl ~= nil and p.baseAsked == base then return end
    p.baseAsked = base
    offsets(p)
    local text = p.text
    p.rtl = p.off and hasRtl(text) or false
    if base == 1 and p.n > 0 then p.rtl = true end
    if p.rtl then
        p.levels, p.base, p.classes = dgsBidiLevels(codepoints(p), p.n, base)
        p.glyphs, p.joined, p.joining = dgsShapeGlyphs(p.cps, p.n, p.levels)
    else
        p.base = 0
    end
end

-- Whether a character can stop the caret by itself: combining marks follow the previous character
function dgsIsCaretStop(p, i)
    if i <= 0 or i >= p.n or not offsets(p) then return true end
    local cp = codepoints(p)[i + 1]
    if cp < 0x300 then return true end
    return not (dgsBidiClass(cp) == "NSM" or cp == 0x200D or codepoints(p)[i] == 0x200D)
end

-- ==================== Styles ====================

local function styleAt(p, i, from)
    local spans = p.spans
    if not spans then return nil, p.n end
    for k = from or 1, #spans do
        local span = spans[k]
        if i < span[1] then return nil, span[1] - 1, k end
        if i <= span[2] then return span[3], span[2], k end
    end
    return nil, p.n, #spans + 1
end
dgsParagraphStyleAt = styleAt

-- After replacing a range of characters, styles shift along. count is the new character count, added is the style of the new characters (optional, counted from 1)
function dgsShiftSpans(spans, from, to, count, added)
    local out = {}
    local delta = count - (to - from + 1)
    local function push(a, b, style)
        if a > b then return end
        local last = out[#out]
        if last and last[3] == style and last[2] == a - 1 and not style.image then last[2] = b return end
        out[#out + 1] = { a, b, style }
    end
    local placed = false
    local function place()
        placed = true
        for _, span in ipairs(added or {}) do push(span[1] + from - 1, span[2] + from - 1, span[3]) end
    end
    for _, span in ipairs(spans or {}) do
        local a, b, style = span[1], span[2], span[3]
        if a < from then push(a, min(b, from - 1), style) end
        if b >= from and not placed then place() end
        if b > to then push(max(a, to + 1) + delta, b + delta, style) end
    end
    if not placed then place() end
    return out[1] and out or nil
end

-- ==================== Measure width ====================

--[[
Default style for layout: { font, sx, sy }. Font height for the same font and scale is measured only once.
]]
local heights = setmetatable({}, { __mode = "k" })
local function heightOf(font, sy)
    local byScale = heights[font]
    if not byScale then byScale = {}; heights[font] = byScale end
    local h = byScale[sy]
    if not h then h = fontHeight(sy, font) or 15; byScale[sy] = h end
    return h
end
dgsFontHeight = heightOf

-- The font of a run: its own or the one of the element, in bold when asked for
local function fontOf(style, base)
    if not style then return base.font end
    local font = style.font or base.font
    if not style.bold then return font end
    if style.boldFrom ~= font or not dgsFont.isAlive(style.boldFont) then style.boldFrom, style.boldFont = font, dgsFont.weight(font, true) end
    return style.boldFont
end

local function plainWidth(text, sx, font)
    if text == "" then return 0 end
    if find(text, "\t", 1, true) then text = gsub(text, "\t", "    ") end
    return textWidth(text, sx, font) or 0
end

-- A right-to-left run, characters i through j, assembled in display order (left to right) into the string to draw.
-- Inserting a zero-width LRM between the start and the glyphs stops the system from reversing it again.
-- No insertion after a space: when measuring width the system ignores trailing spaces, and MTA only adds back trailing consecutive spaces, so anything inserted in between would be undercounted
local function visual(p, i, j)
    local glyphs, joining = p.glyphs, p.joining
    local out, n = { LRM }, 1
    local k = j
    while k >= i do
        local first = k
        while first > i and joining[first] == "T" do first = first - 1 end      -- Combining marks are drawn after their letter
        for m = first, k do
            if glyphs[m] ~= "" then n = n + 1; out[n] = glyphs[m] end
        end
        if first > i and glyphs[k] ~= " " and glyphs[k] ~= "\t" then n = n + 1; out[n] = LRM end
        k = first - 1
    end
    return concat(out)
end

local function runText(p, i, j, level)
    if level % 2 == 1 then return visual(p, i, j) end
    return slice(p, i, j)
end

-- Width of characters i through j, measured separately by style and direction
local function rangeWidth(p, i, j, base)
    if not p.spans and not p.rtl then return plainWidth(slice(p, i, j), base.sx, base.font) end
    local total, span = 0, 1
    local levels = p.levels
    while i <= j do
        local style, stop, k = styleAt(p, i, span)
        span = k or span
        stop = min(stop, j)
        local level = 0
        if levels then
            level = levels[i]
            local e = i
            while e < stop and levels[e + 1] == level do e = e + 1 end
            stop = e
        end
        if style and style.image then
            total = total + (style.w or 16) * (stop - i + 1)
        else
            total = total + plainWidth(runText(p, i, stop, level), style and style.scaleX or base.sx, fontOf(style, base))
        end
        i = stop + 1
    end
    return total
end

-- ==================== Line breaking ====================

local function isWide(cp)      -- Lines can break between CJK characters
    return cp >= 0x2E80 and cp <= 0x9FFF or cp >= 0xAC00 and cp <= 0xD7AF or cp >= 0xF900 and cp <= 0xFAFF or cp >= 0xFF00 and cp <= 0xFFEF or cp >= 0x20000
end
local NO_START = {}            -- Punctuation that cannot be placed at the start of a line
for _, cp in ipairs({
    -- Chinese punctuation
    0x3001, 0x3002, 0xFF0C, 0xFF0E, 0xFF01, 0xFF1F, 0xFF1B, 0xFF1A,
    0xFF09, 0x300D, 0x300F, 0x3011, 0x300B, 0x3009, 0x201D, 0x2019,
    0x2026, 0x30FC, 0x3005,
    -- English/half-width punctuation (straight quotes/apostrophes have no opening/closing distinction, so no kinsoku rule)
    0x21, 0x29, 0x2C, 0x2E, 0x3A, 0x3B, 0x3F, 0x3E, 0x5D, 0x7D,
}) do NO_START[cp] = true end

local NO_END = {}              -- Opening brackets and quotes that cannot be placed at the end of a line
for _, cp in ipairs({
    0xFF08, 0x300C, 0x300E, 0x3010, 0x300A, 0x3008, 0x3014, 0x3016,
    0x201C, 0x2018,
    0x28, 0x3C, 0x5B, 0x7B,
}) do NO_END[cp] = true end

local function canBreakAfter(p, i)
    local cps = codepoints(p)
    local a, b = cps[i], cps[i + 1]
    if not b then return true end
    if b == 32 or NO_START[b] then return false end
    if NO_END[a] then return false end
    if a == 32 or a == 45 or a == 0x3000 or a == OBJECT or b == OBJECT then return true end
    return isWide(a) or isWide(b)
end

-- Starting at character from, the largest character index that still fits in width
local function fit(p, from, width, base)
    local n = p.n
    local limit = min(n, from + max(32, floor(width / 2)))
    local total = rangeWidth(p, from, limit, base)
    if total <= width then
        while limit < n do      -- Very narrow characters: loosen a little at a time
            local further = min(n, limit + 64)
            if rangeWidth(p, from, further, base) > width then break end
            limit = further
        end
        if limit == n then return n end
        total = rangeWidth(p, from, min(n, limit + 64), base)
    end
    local low, high = from - 1, min(n, limit + (total > width and 64 or 0))
    local lowW, highW = 0, total
    if rangeWidth(p, from, high, base) <= width then return high end
    while high - low > 1 do
        local guess = low + floor((high - low) * (width - lowW) / max(1, highW - lowW))
        guess = min(high - 1, max(low + 1, guess))
        local w = rangeWidth(p, from, guess, base)
        if w <= width then low, lowW = guess, w else high, highW = guess, w end
    end
    return low
end

--[[
Break a paragraph into lines. width nil means no wrapping. wrap: "char" breaks anywhere, otherwise by word.
base = { font, sx, sy, direction }, direction: 0 left to right, 1 right to left, nil auto-detect.
]]
function dgsLayoutParagraph(p, width, base, wrap)
    analyse(p, base.direction)
    local lines, n = {}, p.n
    local lineHeight = heightOf(base.font, base.sy)
    local from, y = 1, 0
    repeat
        local to = n
        if width and n >= from then
            to = max(from, fit(p, from, width, base))
            if to < n then
                local naturalBreak = true
                if wrap ~= "char" then
                    local k = to
                    while k >= from and not canBreakAfter(p, k) do k = k - 1 end
                    if k >= from then
                        to = k
                    else
                        naturalBreak = false
                    end
                end
                local text = p.off and codepoints(p) or nil
                while to < n and (text and text[to + 1] or byte(p.text, to + 1)) == 32 do to = to + 1 end   -- Trailing spaces stay on this line
                while to < n and to > from and not dgsIsCaretStop(p, to) do to = to - 1 end
                if not naturalBreak and to < n and to > from then
                    -- When no natural break point exists (e.g. a long English word), it would rather move one character back than let forbidden punctuation
                    -- land at the start/end of a line (bringing the previous character to the next line).
                    local cps, k = codepoints(p), to
                    while k > from and (NO_END[cps[k]] or NO_START[cps[k + 1]] or not dgsIsCaretStop(p, k)) do
                        k = k - 1
                    end
                    if not (NO_END[cps[k]] or NO_START[cps[k + 1]]) then to = k end     -- A line made entirely of punctuation ("!!!!!") still fills up, otherwise a line would hold only one character
                end
            end
        end
        local h = lineHeight
        if p.spans then
            local i, k = from, 1
            while i <= to do
                local style, stop
                style, stop, k = styleAt(p, i, k)
                if style then
                    h = max(h, style.image and (style.h or 16) or heightOf(fontOf(style, base), style.scaleY or base.sy))
                end
                i = stop + 1
            end
        end
        lines[#lines + 1] = { from = from, to = to, y = y, h = h, index = #lines + 1 }
        y = y + h
        from = to + 1
    until from > n
    p.lines, p.height = lines, y
    return lines
end

-- ==================== Runs within a line ====================

local function buildRuns(p, line, base)
    local runs = {}
    if not p.spans and not p.rtl then
        if line.to >= line.from then
            local text = slice(p, line.from, line.to)
            local w = plainWidth(text, base.sx, base.font)
            runs[1] = { from = line.from, to = line.to, level = 0, text = text, x = 0, w = w }
            line.w = w
        else
            line.w = 0
        end
        line.runs = runs
        return runs
    end
    local levels = p.levels
    local last = line.to
    if levels then      -- L1: trailing spaces take the paragraph direction
        while last >= line.from and (p.classes[last] == "WS" or p.classes[last] == "S") do last = last - 1 end
    end
    local i, k = line.from, 1
    while i <= line.to do
        local style, stop
        style, stop, k = styleAt(p, i, k)
        stop = min(stop, line.to)
        local level = 0
        if levels then
            level = i > last and p.base or levels[i]
            if i <= last then
                local e = i
                while e < stop and e < last and levels[e + 1] == level do e = e + 1 end
                stop = e
            end
        end
        if style and style.image then
            for m = i, stop do
                runs[#runs + 1] = { from = m, to = m, level = level, style = style, image = style.image, w = style.w or 16 }
            end
        else
            local text = runText(p, i, stop, level)
            runs[#runs + 1] = { from = i, to = stop, level = level, style = style, text = text,
                w = plainWidth(text, style and style.scaleX or base.sx, fontOf(style, base)) }
        end
        i = stop + 1
    end
    if levels then dgsBidiReorder(runs) end
    local x = 0
    for r = 1, #runs do
        runs[r].x = x
        x = x + runs[r].w
    end
    line.runs, line.w = runs, x
    return runs
end

function dgsLineRuns(p, line, base) return line.runs or buildRuns(p, line, base) end
function dgsLineWidth(p, line, base)
    if not line.runs then buildRuns(p, line, base) end
    return line.w
end

-- Within a run, how far the position after character i is from the run's left edge
local function offsetInRun(p, run, i, base)
    if run.image then
        local after = i >= run.to
        return (after ~= (run.level % 2 == 1)) and run.w or 0
    end
    local style = run.style
    local sx, font = style and style.scaleX or base.sx, fontOf(style, base)
    if run.level % 2 == 0 then
        if i >= run.to then return run.w end
        if i < run.from then return 0 end
        return plainWidth(slice(p, run.from, i), sx, font)
    end
    -- Right to left: later characters are on the left
    if i < run.from then return run.w end
    if i >= run.to then return 0 end
    local x = plainWidth(visual(p, i + 1, run.to), sx, font)
    local first = p.joined[i + 1]
    if first and first <= i then       -- The caret is between the two letters of one glyph
        x = x + plainWidth(p.glyphs[first], sx, font) / 2
    end
    return x
end

-- X coordinate of cursor position i on this line. When it falls on a run boundary, it follows the preceding character
function dgsLineCaretX(p, line, i, base)
    local runs = dgsLineRuns(p, line, base)
    if not runs[1] then return 0 end
    if i < line.from then i = line.from - 1 end
    if i > line.to then i = line.to end
    local target = i >= line.from and i or line.from
    for r = 1, #runs do
        local run = runs[r]
        if target >= run.from and target <= run.to then return run.x + offsetInRun(p, run, i, base) end
    end
    return line.w
end

-- Which cursor position is nearest to x. Second return value: whether the click is on the previous character (-1) or next (1)
function dgsLineHit(p, line, x, base)
    local runs = dgsLineRuns(p, line, base)
    local count = #runs
    if count == 0 then return line.from - 1, 1 end
    local run = runs[1]
    for r = 1, count do
        run = runs[r]
        if x < run.x + run.w then break end
    end
    local rtl = run.level % 2 == 1
    local lx = min(run.w, max(0, x - run.x))
    -- Binary search: low is to the left of the mouse (to the right in RTL), high is on the other side
    local low, high = run.from - 1, run.to
    local lowX, highX = offsetInRun(p, run, low, base), offsetInRun(p, run, high, base)
    while high - low > 1 do
        local mid = floor((low + high) / 2)
        local mx = offsetInRun(p, run, mid, base)
        if rtl == (mx > lx) then low, lowX = mid, mx else high, highX = mid, mx end
    end
    local nearer, side = low, 1
    if math.abs(highX - lx) < math.abs(lx - lowX) then nearer, side = high, -1 end
    while nearer > run.from - 1 and nearer < run.to and not dgsIsCaretStop(p, nearer) do nearer = nearer + 1 end
    return nearer, side
end

-- Rectangles to highlight on this line when selecting characters from through to: { x, w, x, w, ... }
function dgsLineSelection(p, line, from, to, base)
    local out = {}
    for _, run in ipairs(dgsLineRuns(p, line, base)) do
        local a, b = max(from, run.from), min(to, run.to)
        if a <= b then
            local x1, x2 = offsetInRun(p, run, a - 1, base), offsetInRun(p, run, b, base)
            if x1 > x2 then x1, x2 = x2, x1 end
            local n = #out
            if n > 0 and math.abs(out[n - 1] + out[n] - (run.x + x1)) < 0.5 then
                out[n] = run.x + x2 - out[n - 1]
            elseif x2 > x1 then
                out[n + 1], out[n + 2] = run.x + x1, x2 - x1
            end
        end
    end
    return out
end

-- Move the caret one cell left or right. Direction follows the paragraph direction (like Windows and browsers):
-- In a left-to-right paragraph, right always goes to the next character, even with Arabic in between it does not bounce back and forth. Returns the new position; nil at the edge
function dgsLineStep(p, i, left)
    local step = left and -1 or 1
    if p.base == 1 then step = -step end
    local target = i + step
    while target > 0 and target < p.n and not dgsIsCaretStop(p, target) do target = target + step end
    if target < 0 or target > p.n then return nil, step end
    return target, step
end

-- ==================== Words ====================

local function kindOf(cp)
    if not cp then return 0 end
    if cp == 32 or cp == 9 or cp == 0x3000 then return 1 end
    if cp >= 48 and cp <= 57 or cp >= 65 and cp <= 90 or cp >= 97 and cp <= 122 or cp == 95 then return 2 end
    if cp < 0xC0 or cp >= 0x2000 and cp <= 0x206F or cp >= 0x3001 and cp <= 0x3020 or cp >= 0xFF01 and cp <= 0xFF0F or cp >= 0xFF1A and cp <= 0xFF20 then return 3 end
    if cp >= 0x3040 and cp <= 0x309F then return 4 end
    if cp >= 0x30A0 and cp <= 0x30FF then return 5 end
    if cp >= 0x3400 and cp <= 0x9FFF then return 6 end
    if cp == OBJECT then return 7 end
    return 2
end

-- The word containing position i: returns its start and end cursor positions. side 1 looks at the following characters, -1 at the preceding ones
function dgsWordAt(p, i, side)
    dgsParagraphLength(p)
    local cps = codepoints(p)
    local at = (side or 1) > 0 and i + 1 or i
    at = max(1, min(p.n, at))
    local kind = kindOf(cps[at])
    local a, b = at, at
    while a > 1 and kindOf(cps[a - 1]) == kind do a = a - 1 end
    while b < p.n and kindOf(cps[b + 1]) == kind do b = b + 1 end
    return a - 1, b
end

-- Move by word: step is -1 or 1
function dgsWordStep(p, i, step)
    dgsParagraphLength(p)
    local cps = codepoints(p)
    if step < 0 then
        while i > 0 and kindOf(cps[i]) == 1 do i = i - 1 end
        local kind = kindOf(cps[i])
        while i > 0 and kindOf(cps[i]) == kind do i = i - 1 end
    else
        local kind = kindOf(cps[i + 1])
        while i < p.n and kindOf(cps[i + 1]) == kind do i = i + 1 end
        while i < p.n and kindOf(cps[i + 1]) == 1 do i = i + 1 end
    end
    return i
end

-- ==================== Draw a line ====================

-- Place a run of text at x and draw only the part inside L, T, R, B. dxDrawText's clipping always lays out from the box edge,
-- so when the left half sticks out, align right instead; when the top half sticks out, align bottom; this avoids a separate canvas.
local function put(text, x, y, w, h, L, T, R, B, color, sx, sy, font, postGUI)
    local alignX, left, right, alignY, top, bottom, clip = "left", x, x + w, "top", y, y + h, false
    if x < L then
        local body = find(text, " +$")
        if body then            -- With right alignment the system does not count trailing spaces
            right = right - plainWidth(sub(text, body), sx, font)
            text = sub(text, 1, body - 1)
        end
        alignX, left, clip = "right", L, true
    elseif x + w > R then
        right, clip = R, true
    end
    if y < T then alignY, top, clip = "bottom", T, true elseif y + h > B then bottom, clip = B, true end
    if right <= left or bottom <= top or text == "" then return end
    dgsDrawPlainText(text, left, top, right, bottom, color, sx, sy, font, alignX, alignY, clip, postGUI)
end

-- fontOverride: the old shadow can use a different font
local function drawRunText(p, run, x, y, h, L, T, R, B, color, base, postGUI, fontOverride)
    local style = run.style
    local sx, sy, font = style and style.scaleX or base.sx, style and style.scaleY or base.sy, fontOverride or fontOf(style, base)
    if x >= L and x + run.w <= R then
        put(run.text, x, y, run.w, h, L, T, R, B, color, sx, sy, font, postGUI)
        return
    end
    -- Part is outside: k is the boundary of the k-th character from the left
    local rtl, count = run.level % 2 == 1, run.to - run.from + 1
    local function edge(k) return offsetInRun(p, run, rtl and run.to - k or run.from - 1 + k, base) end
    local function firstPast(limit, low)       -- The first character whose right edge exceeds limit
        local high = count
        while low < high do
            local mid = floor((low + high) / 2)
            if edge(mid) > limit then high = mid else low = mid + 1 end
        end
        return low
    end
    local function part(a, b)
        if rtl then return visual(p, run.to - b + 1, run.to - a + 1) end
        return slice(p, run.from + a - 1, run.from + b - 1)
    end
    local a = x < L and firstPast(L - x, 1) or 1
    local b = x + run.w > R and firstPast(R - x, a) or count
    local xa = edge(a - 1)
    if x + xa < L and b > a then        -- Draw the character whose left half sticks out separately
        local x1 = edge(a)
        put(part(a, a), x + xa, y, x1 - xa, h, L, T, R, B, color, sx, sy, font, postGUI)
        a, xa = a + 1, x1
    end
    put(part(a, b), x + xa, y, edge(b) - xa, h, L, T, R, B, color, sx, sy, font, postGUI)
end

-- The image's original size; nil if unknown
function dgsGetImageSize(image)
    if type(image) == "table" then
        if image.dt then return image.getImageSize and image:getImageSize() end
        return image[4], image[5]
    end
    if isElement(image) then
        local kind = getElementType(image)
        if kind == "texture" or kind == "render-target-texture" or kind == "svg" or kind == "screen-source-texture" then return dxGetMaterialSize(image) end
        local instance = gElementsByMTAElement[image]
        if instance and instance.getImageSize then return instance:getImageSize() end
    end
    return nil
end

function dgsDrawClippedFill(image, x, y, w, h, L, T, R, B, color, postGUI)
    if not image then
        local x1, y1, x2, y2 = max(x, L), max(y, T), min(x + w, R), min(y + h, B)
        if x2 > x1 and y2 > y1 then dgsDrawFill(nil, x1, y1, x2 - x1, y2 - y1, color, postGUI) end
        return
    end
    if x >= L and y >= T and x + w <= R and y + h <= B then return dgsDrawFill(image, x, y, w, h, color, postGUI) end
    local mw, mh = dgsGetImageSize(image)
    if not mw then return end               -- If the original image size is unknown, wait until it is fully exposed before drawing
    local x1, y1, x2, y2 = max(x, L), max(y, T), min(x + w, R), min(y + h, B)
    if x2 <= x1 or y2 <= y1 then return end
    local u, v = 0, 0
    if type(image) == "table" and not image.dt then u, v, image = image[2], image[3], image[1] end
    dgsDrawImageSection(x1, y1, x2 - x1, y2 - y1, u + (x1 - x) / w * mw, v + (y1 - y) / h * mh, (x2 - x1) / w * mw, (y2 - y1) / h * mh,
        image, 0, 0, 0, color, postGUI)
end

-- Text background. Rotation cannot rotate rectangles, so draw a 1×1 white image instead
function dgsDrawTextBackground(x, y, w, h, L, T, R, B, color, options)
    if options.rotation then
        dxDrawImage(x, y, w, h, DGSBuiltInTex.white_1x1, options.rotation, options.cx - x - w / 2, options.cy - y - h / 2, color, options.postGUI)
        return
    end
    local x1, y1, x2, y2 = max(x, L), max(y, T), min(x + w, R), min(y + h, B)
    if x2 > x1 and y2 > y1 then dxDrawRectangle(x1, y1, x2 - x1, y2 - y1, color, options.postGUI) end
end

local OUTLINE4 = { 1, 1, -1, 1, -1, -1, 1, -1 }
local OUTLINE8 = { 1, 1, -1, 1, -1, -1, 1, -1, 0, 1, -1, 0, 0, -1, 1, 0 }
local SINGLE = { 1, 1 }

--[[
Draw a line. x, y are the line's top-left; L, T, R, B are the visible bounds. options:
  color, alpha, postGUI
  shadow = { horizontal, vertical, color, outline }
  rotation, cx, cy      rotate around this screen point; clipping is disabled then
  tint                  draw text only, all in this color (used for shadows)
  only                  draw only characters of this style; false draws only characters without their own shadow
  linkColor             color for link runs without their own color
  hoverLinkRef          link whose part is under the mouse; only that one is underlined
]]
function dgsDrawLine(p, line, x, y, base, L, T, R, B, options)
    local runs = dgsLineRuns(p, line, base)
    local alpha, postGUI, shadow, tint, only = options.alpha or 1, options.postGUI, options.shadow, options.tint, options.only
    local rotation, cx, cy = options.rotation, options.cx, options.cy
    local linkColor, hoverLink = options.linkColor, options.hoverLinkRef
    local normal = applyColorAlpha(tint or options.color, alpha)
    for r = 1, #runs do
        local run = runs[r]
        local rx, style = x + run.x, run.style
        local wanted = only == nil or only == style or only == false and not (style and style.shadow)
        if wanted and (rotation or rx < R and rx + run.w > L) then
            if style and style.bg and not tint then dgsDrawTextBackground(rx, y, run.w, line.h, L, T, R, B, applyColorAlpha(style.bg, alpha), options) end
            if run.image then
                local h = style.h or 16
                local ix, iy = floor(rx), floor(y + (line.h - h) / 2)
                if tint then        -- Images have no shadow
                elseif rotation then dgsDrawFill(run.image, ix, iy, run.w, h, applyColorAlpha(style.color or 0xFFFFFFFF, alpha), postGUI, rotation, cx - ix - run.w / 2, cy - iy - h / 2)
                else dgsDrawClippedFill(run.image, ix, iy, run.w, h, L, T, R, B, applyColorAlpha(style.color or 0xFFFFFFFF, alpha), postGUI) end
            else
                local h = heightOf(fontOf(style, base), style and style.scaleY or base.sy)
                local ry = floor(y + (line.h - h) / 2)
                local styleColor = style and (style.color or style.link and linkColor)
                local color = not tint and styleColor and applyColorAlpha(styleColor, alpha) or normal
                local function draw(dx, dy, c, other)
                    if not rotation then return drawRunText(p, run, rx + dx, ry + dy, h, L, T, R, B, c, base, postGUI, other) end
                    dxDrawText(run.text, rx + dx, ry + dy, rx + dx + run.w, ry + dy + h, c, style and style.scaleX or base.sx, style and style.scaleY or base.sy,
                        other or fontOf(style, base), "left", "top", false, false, postGUI, false, false, rotation, cx, cy)
                end
                if shadow then
                    local around = shadow[4] == 2 and OUTLINE8 or shadow[4] and shadow[4] ~= 0 and OUTLINE4 or SINGLE
                    local dark = applyColorAlpha(shadow[3] or 0xFF000000, alpha)
                    for i = 1, #around, 2 do draw(shadow[1] * around[i], (shadow[2] or 0) * around[i + 1], dark, shadow[5]) end
                end
                draw(0, 0, color)
                if hoverLink and style and style.linkRef == hoverLink then
                    local thick = max(1, floor(h / 14))
                    local uy = ry + h - thick
                    if rotation then
                        dxDrawImage(rx, uy, run.w, thick, DGSBuiltInTex.white_1x1, rotation, cx - rx - run.w / 2, cy - uy - thick / 2, color, postGUI)
                    else
                        local x1, y1, x2, y2 = max(rx, L), max(uy, T), min(rx + run.w, R), min(uy + thick, B)
                        if x2 > x1 and y2 > y1 then dxDrawRectangle(x1, y1, x2 - x1, y2 - y1, color, postGUI) end
                    end
                end
            end
        end
    end
end

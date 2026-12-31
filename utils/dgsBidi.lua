--[[
================================================================================
DGS4 bidirectional text: each character's direction level, and which glyph an Arabic letter should use
================================================================================

When dxDrawText draws a whole line at once, the system handles direction and joining itself. But input fields need to know where each character is drawn
(cursor, selection, which character the mouse is on), and rich text splits a line into runs, so this has to be computed here.

  dgsBidiLevels(cps, n, base)      Compute each character's level using the Unicode Bidirectional Algorithm (the implicit part of UAX #9).
                                   Odd levels go right to left. If base is omitted, the first directional character decides.
  dgsBidiReorder(runs)             Order the runs of a line for left-to-right display according to level
  dgsShapeGlyphs(cps, n, levels)   The string actually drawn for each character: Arabic letters become the glyph for
                                   their position, and mirrored brackets are swapped in right-to-left runs. Characters merged into the previous one return an empty string.
================================================================================
]]

local encode = dgsUtf8Encode
local isMark = dgsIsArabicMark

-- Bidi class of each character. Check the common ones first
local function class(cp)
    if cp < 0x80 then
        if cp >= 65 and cp <= 90 or cp >= 97 and cp <= 122 then return "L" end
        if cp >= 48 and cp <= 57 then return "EN" end
        if cp == 32 then return "WS" end
        if cp == 9 then return "S" end
        if cp == 43 or cp == 45 then return "ES" end
        if cp == 44 or cp == 46 or cp == 47 or cp == 58 then return "CS" end
        if cp >= 35 and cp <= 37 then return "ET" end
        return "ON"
    end
    if cp < 0x300 then
        if cp == 0xA0 then return "CS" end
        if cp >= 0xA2 and cp <= 0xA5 or cp == 0xB0 or cp == 0xB1 then return "ET" end
        if cp == 0xAA or cp == 0xB5 or cp == 0xBA or cp >= 0xC0 and cp ~= 0xD7 and cp ~= 0xF7 then return "L" end
        if cp == 0xB2 or cp == 0xB3 or cp == 0xB9 then return "EN" end
        return "ON"
    end
    if cp <= 0x36F then return "NSM" end
    if cp >= 0x590 and cp <= 0x8FF then
        if isMark(cp) or cp >= 0x591 and cp <= 0x5BD or cp == 0x5BF or cp == 0x5C1 or cp == 0x5C2 or cp == 0x5C4 or cp == 0x5C5 or cp == 0x5C7 then
            return "NSM"
        end
        if cp < 0x600 or cp >= 0x7C0 and cp < 0x8A0 then return "R" end
        if cp >= 0x660 and cp <= 0x669 or cp == 0x66B or cp == 0x66C or cp <= 0x605 or cp == 0x6DD then return "AN" end
        if cp >= 0x6F0 and cp <= 0x6F9 then return "EN" end
        if cp == 0x60C then return "CS" end
        if cp == 0x66A then return "ET" end
        if cp == 0x606 or cp == 0x607 or cp == 0x60E or cp == 0x60F or cp == 0x6DE or cp == 0x6E9 then return "ON" end
        return "AL"
    end
    if cp >= 0x2000 and cp <= 0x2BFF then
        if cp <= 0x200A or cp == 0x2028 or cp == 0x205F then return "WS" end
        if cp == 0x200B or cp == 0x200C or cp == 0x200D or cp >= 0x2060 and cp <= 0x206F then return "BN" end
        if cp == 0x200E then return "L" elseif cp == 0x200F then return "R" end
        if cp >= 0x20A0 and cp <= 0x20CF or cp >= 0x2030 and cp <= 0x2034 then return "ET" end
        if cp >= 0x20D0 and cp <= 0x20FF then return "NSM" end
        return "ON"
    end
    if cp >= 0x3000 and cp <= 0x3020 then return cp == 0x3000 and "WS" or cp >= 0x3005 and cp <= 0x3007 and "L" or "ON" end
    if cp >= 0xFB1D and cp <= 0xFB4F then return "R" end
    if cp >= 0xFB50 and cp <= 0xFDFF or cp >= 0xFE70 and cp <= 0xFEFE then return "AL" end
    if cp >= 0xFE00 and cp <= 0xFE0F then return "NSM" end
    if cp >= 0xFF01 and cp <= 0xFF20 then return cp >= 0xFF10 and cp <= 0xFF19 and "EN" or "ON" end
    if cp == 0xFFFC or cp >= 0x1F000 and cp <= 0x1FAFF then return "ON" end      -- Images, emoji
    return "L"
end
dgsBidiClass = class

-- The first directional character decides the paragraph direction: 0 left to right, 1 right to left
function dgsBidiBase(cps, n)
    for i = 1, n do
        local c = class(cps[i])
        if c == "L" then return 0 elseif c == "R" or c == "AL" then return 1 end
    end
    return 0
end

local OPEN, CLOSE = { [40] = 41, [91] = 93, [123] = 125, [0x3008] = 0x3009, [0x300A] = 0x300B, [0x300C] = 0x300D, [0x3010] = 0x3011, [0xFF08] = 0xFF09 }, {}
for _, b in pairs(OPEN) do CLOSE[b] = true end

function dgsBidiLevels(cps, n, base)
    base = base or dgsBidiBase(cps, n)
    local t, original = {}, {}
    for i = 1, n do t[i] = class(cps[i]); original[i] = t[i] end
    local edge = base % 2 == 1 and "R" or "L"

    -- W1 diacritics follow the previous character; W2, W3: numbers after Arabic letters are Arabic numbers and the letters count as R; W7 see below
    local previous, strong = edge, edge
    for i = 1, n do
        local c = t[i]
        if c == "NSM" or c == "BN" then c = previous end
        previous = c
        if c == "L" or c == "R" or c == "AL" then strong = c
        elseif c == "EN" and strong == "AL" then c = "AN"; previous = c end
        t[i] = c
    end
    for i = 1, n do if t[i] == "AL" then t[i] = "R" end end
    -- W4 one separator between numbers counts as a number
    for i = 2, n - 1 do
        local a, c, b = t[i - 1], t[i], t[i + 1]
        if a == b and (c == "ES" and a == "EN" or c == "CS" and (a == "EN" or a == "AN")) then t[i] = a end
    end
    -- W5 currency and percent signs next to numbers count as numbers; W6 remaining separators are neutral
    local i = 1
    while i <= n do
        if t[i] == "ET" then
            local j = i
            while j < n and t[j + 1] == "ET" do j = j + 1 end
            local kind = (t[i - 1] == "EN" or t[j + 1] == "EN") and "EN" or "ON"
            for k = i, j do t[k] = kind end
            i = j
        elseif t[i] == "ES" or t[i] == "CS" then
            t[i] = "ON"
        end
        i = i + 1
    end
    -- W7 numbers after left-to-right characters also count as L
    strong = edge
    for k = 1, n do
        local c = t[k]
        if c == "L" or c == "R" then strong = c elseif c == "EN" and strong == "L" then t[k] = "L" end
    end
    -- N0 paired brackets decide direction as a unit
    local stack, pairsFound = {}, {}
    for k = 1, n do
        if original[k] == "ON" then
            local close = OPEN[cps[k]]
            if close then
                stack[#stack + 1] = { close, k }
            elseif CLOSE[cps[k]] then
                for d = #stack, 1, -1 do
                    if stack[d][1] == cps[k] then
                        pairsFound[#pairsFound + 1] = { stack[d][2], k }
                        for x = #stack, d, -1 do stack[x] = nil end
                        break
                    end
                end
            end
        end
    end
    table.sort(pairsFound, function(a, b) return a[1] < b[1] end)
    local function direction(c) return (c == "EN" or c == "AN" or c == "R") and "R" or c == "L" and "L" or nil end
    for _, pair in ipairs(pairsFound) do
        local same, other
        for k = pair[1] + 1, pair[2] - 1 do
            local d = direction(t[k])
            if d == edge then same = true break elseif d then other = d end
        end
        local kind = same and edge or nil
        if not kind and other then
            local before = edge
            for k = pair[1] - 1, 1, -1 do
                local d = direction(t[k])
                if d then before = d break end
            end
            kind = before == other and other or edge
        end
        if kind then t[pair[1]], t[pair[2]] = kind, kind end
    end
    -- N1, N2 neutral characters between same-direction text follow it, otherwise use the paragraph direction
    i = 1
    while i <= n do
        local c = t[i]
        if c == "ON" or c == "WS" or c == "S" then
            local j = i
            while j < n and (t[j + 1] == "ON" or t[j + 1] == "WS" or t[j + 1] == "S") do j = j + 1 end
            local before, after = t[i - 1] or edge, t[j + 1] or edge
            if before == "EN" or before == "AN" then before = "R" end
            if after == "EN" or after == "AN" then after = "R" end
            local kind = before == after and before or edge
            for k = i, j do t[k] = kind end
            i = j
        end
        i = i + 1
    end
    -- I1、I2
    local levels = {}
    for k = 1, n do
        local c = t[k]
        if base % 2 == 0 then
            levels[k] = c == "L" and base or c == "R" and base + 1 or base + 2
        else
            levels[k] = c == "R" and base or base + 1
        end
    end
    return levels, base, original
end

-- runs are in source order, each has a level; returns the left-to-right display order (L2)
function dgsBidiReorder(runs)
    local highest, lowest = 0, 99
    for i = 1, #runs do
        local level = runs[i].level
        if level > highest then highest = level end
        if level % 2 == 1 and level < lowest then lowest = level end
    end
    for level = highest, lowest, -1 do
        local i = 1
        while i <= #runs do
            if runs[i].level >= level then
                local j = i
                while j < #runs and runs[j + 1].level >= level do j = j + 1 end
                local a, b = i, j
                while a < b do
                    runs[a], runs[b] = runs[b], runs[a]
                    a, b = a + 1, b - 1
                end
                i = j
            end
            i = i + 1
        end
    end
    return runs
end

-- ==================== Glyphs ====================

local MIRROR = {}
for a, b in pairs({ [40] = 41, [60] = 62, [91] = 93, [123] = 125, [0xAB] = 0xBB, [0x2039] = 0x203A, [0x2264] = 0x2265,
    [0x3008] = 0x3009, [0x300A] = 0x300B, [0x300C] = 0x300D, [0x300E] = 0x300F, [0x3010] = 0x3011, [0xFF08] = 0xFF09 }) do
    MIRROR[a], MIRROR[b] = b, a
end

local ZWJ, ZWNJ, TATWEEL = 0x200D, 0x200C, 0x640
local forward = { D = true, C = true }
local backward = { D = true, R = true, C = true }

function dgsShapeGlyphs(cps, n, levels)
    local joining = dgsArabicJoiningType
    local forms, lamAlef = dgsArabicForms, dgsArabicLamAlef
    local glyphs, joined = {}, {}
    local types = {}
    for i = 1, n do types[i] = cps[i] >= 0x600 and joining(cps[i]) or "U" end

    local function neighbour(i, step)
        i = i + step
        while i >= 1 and i <= n and types[i] == "T" do i = i + step end
        return i >= 1 and i <= n and i or nil
    end
    local i = 1
    while i <= n do
        local cp, kind = cps[i], types[i]
        if cp == ZWJ or cp == ZWNJ or cp == 0x200E or cp == 0x200F then
            glyphs[i] = ""
        elseif kind == "D" or kind == "R" then
            local before, after = neighbour(i, -1), neighbour(i, 1)
            local linkBefore = before and forward[types[before]] or false
            local linkAfter = kind == "D" and after and backward[types[after]] or false
            local ligature = cp == 0x644 and after and lamAlef[cps[after]]
            local form = forms[cp]
            if ligature then
                glyphs[i], glyphs[after] = encode(linkBefore and ligature[2] or ligature[1]), ""
                joined[after] = i           -- Two characters drawn as one
                for k = i + 1, after - 1 do glyphs[k] = encode(cps[k]) end
                i = after
            elseif form then
                glyphs[i] = encode(linkBefore and linkAfter and form[4] or linkBefore and form[2] or linkAfter and form[3] or form[1])
            else        -- Letters with no isolated glyph: a zero-width joiner tells the system whether to join left/right
                glyphs[i] = (linkBefore and dgsZWJ or "") .. encode(cp) .. (linkAfter and dgsZWJ or "")
            end
        elseif levels[i] % 2 == 1 and MIRROR[cp] then
            glyphs[i] = encode(MIRROR[cp])
        else
            glyphs[i] = encode(cp)
        end
        i = i + 1
    end
    return glyphs, joined, types
end

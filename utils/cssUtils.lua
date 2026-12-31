--[[
================================================================================
DGS4 CSS utilities (generic parsing, independent of specific components)
================================================================================

Only "CSS syntax" level things:
  · splitTopLevel(str, sep)  split on the top-level separator, ignoring separators inside parentheses
  · parseLength(token)       length token → number (px / unitless)
  · parseColor(token)        color token → 0xAARRGGBB

Concrete semantics such as shadows/borders/layout stay in their own modules.
================================================================================
]]



-- Split on the separator, ignoring separators inside parentheses (e.g. the commas in rgba(0,0,0,.5))
function dgsCSSSplitTopLevel(str, sep)
    local parts, buf, depth, n = {}, {}, 0, 0
    for i = 1, #str do
        local c = str:sub(i, i)
        if c == "(" then
            depth = depth + 1
        elseif c == ")" and depth > 0 then
            depth = depth - 1
        end
        if c == sep and depth == 0 then
            n = n + 1
            parts[n] = table.concat(buf)
            buf = {}
        else
            buf[#buf + 1] = c
        end
    end
    n = n + 1
    parts[n] = table.concat(buf)
    return parts
end

-- Length token → number (px / unitless; suffixes of other units are ignored)
function dgsCSSParseLength(token)
    local num = token:match("^(%-?%d+%.?%d*)")
    if not num then num = token:match("^(%-?%.%d+)") end
    if not num then return nil end
    return tonumber(num)
end

-- Color token → 0xAARRGGBB (standard parsing is in utils/color.lua)
local COLOR_NAMES = { transparent = 0x00000000 }
for name, hex in ([[
    aliceblue f0f8ff antiquewhite faebd7 aqua 00ffff aquamarine 7fffd4 azure f0ffff beige f5f5dc bisque ffe4c4
    black 000000 blanchedalmond ffebcd blue 0000ff blueviolet 8a2be2 brown a52a2a burlywood deb887 cadetblue 5f9ea0
    chartreuse 7fff00 chocolate d2691e coral ff7f50 cornflowerblue 6495ed cornsilk fff8dc crimson dc143c
    cyan 00ffff darkblue 00008b darkcyan 008b8b darkgoldenrod b8860b darkgray a9a9a9 darkgreen 006400
    darkgrey a9a9a9 darkkhaki bdb76b darkmagenta 8b008b darkolivegreen 556b2f darkorange ff8c00 darkorchid 9932cc
    darkred 8b0000 darksalmon e9967a darkseagreen 8fbc8f darkslateblue 483d8b darkslategray 2f4f4f
    darkslategrey 2f4f4f darkturquoise 00ced1 darkviolet 9400d3 deeppink ff1493 deepskyblue 00bfff dimgray 696969
    dimgrey 696969 dodgerblue 1e90ff firebrick b22222 floralwhite fffaf0 forestgreen 228b22 fuchsia ff00ff
    gainsboro dcdcdc ghostwhite f8f8ff gold ffd700 goldenrod daa520 gray 808080 green 008000 greenyellow adff2f
    grey 808080 honeydew f0fff0 hotpink ff69b4 indianred cd5c5c indigo 4b0082 ivory fffff0 khaki f0e68c
    lavender e6e6fa lavenderblush fff0f5 lawngreen 7cfc00 lemonchiffon fffacd lightblue add8e6 lightcoral f08080
    lightcyan e0ffff lightgoldenrodyellow fafad2 lightgray d3d3d3 lightgreen 90ee90 lightgrey d3d3d3
    lightpink ffb6c1 lightsalmon ffa07a lightseagreen 20b2aa lightskyblue 87cefa lightslategray 778899
    lightslategrey 778899 lightsteelblue b0c4de lightyellow ffffe0 lime 00ff00 limegreen 32cd32 linen faf0e6
    magenta ff00ff maroon 800000 mediumaquamarine 66cdaa mediumblue 0000cd mediumorchid ba55d3 mediumpurple 9370db
    mediumseagreen 3cb371 mediumslateblue 7b68ee mediumspringgreen 00fa9a mediumturquoise 48d1cc
    mediumvioletred c71585 midnightblue 191970 mintcream f5fffa mistyrose ffe4e1 moccasin ffe4b5 navajowhite ffdead
    navy 000080 oldlace fdf5e6 olive 808000 olivedrab 6b8e23 orange ffa500 orangered ff4500 orchid da70d6
    palegoldenrod eee8aa palegreen 98fb98 paleturquoise afeeee palevioletred db7093 papayawhip ffefd5
    peachpuff ffdab9 peru cd853f pink ffc0cb plum dda0dd powderblue b0e0e6 purple 800080 rebeccapurple 663399
    red ff0000 rosybrown bc8f8f royalblue 4169e1 saddlebrown 8b4513 salmon fa8072 sandybrown f4a460 seagreen 2e8b57
    seashell fff5ee sienna a0522d silver c0c0c0 skyblue 87ceeb slateblue 6a5acd slategray 708090 slategrey 708090
    snow fffafa springgreen 00ff7f steelblue 4682b4 tan d2b48c teal 008080 thistle d8bfd8 tomato ff6347
    turquoise 40e0d0 violet ee82ee wheat f5deb3 white ffffff whitesmoke f5f5f5 yellow ffff00 yellowgreen 9acd32
]]):gmatch("(%a+) (%x+)") do COLOR_NAMES[name] = tonumber("ff" .. hex, 16) end

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- Channels: 0~255 or 0%~100%
local function parseChannel(str)
    local n
    if str:sub(-1) == "%" then
        n = (tonumber(str:sub(1, -2)) or 0) * 255 / 100
    else
        n = tonumber(str)
    end
    if not n then return nil end
    return clamp(n, 0, 255)
end

-- CSS alpha: 0~1 or 0%~100%
local function parseAlphaCSS(str)
    local n
    if str:sub(-1) == "%" then
        n = (tonumber(str:sub(1, -2)) or 100) / 100
    else
        n = tonumber(str)
    end
    return clamp(n or 1, 0, 1) * 255
end

--[[
Standard color token. Accepts:
  #RGB / #RGBA / #RRGGBB / #RRGGBBAA
  rgb()/rgba(): comma or space separated, optional "/ alpha" (CSS Color 4)
  tocolor(r,g,b[,a]): MTA rules, all 0~255
  named colors / numbers / "0xRRGGBB"
Always returns 0xAARRGGBB; returns nil on failure.
]]
function dgsCSSParseColor(token)
    -- Numbers are also normalized to 0x00000000~0xFFFFFFFF: MTA's tocolor may return -1 (signed 32-bit)
    if type(token) == "number" then return token % 4294967296 end
    if not token or token == "" then return nil end

    local s = tostring(token):match("^%s*(.-)%s*$"):lower()

    -- Numeric strings / 0x prefix
    local num = tonumber(s)
    if num then return num % 4294967296 end
    if s:sub(1, 2) == "0x" then
        local n = tonumber(s:sub(3), 16)
        if n then return n % 4294967296 end
    end

    -- Hexadecimal
    local hex = s:match("^#(%x+)$")
    if hex then
        local n = #hex
        if n == 3 or n == 4 then
            local r = tonumber(hex:sub(1, 1):rep(2), 16)
            local g = tonumber(hex:sub(2, 2):rep(2), 16)
            local b = tonumber(hex:sub(3, 3):rep(2), 16)
            local a = (n == 4) and tonumber(hex:sub(4, 4):rep(2), 16) or 255
            if r and g and b then return dgsColorFromARGB(r, g, b, a) end
        elseif n == 6 or n == 8 then
            local r = tonumber(hex:sub(1, 2), 16)
            local g = tonumber(hex:sub(3, 4), 16)
            local b = tonumber(hex:sub(5, 6), 16)
            local a = (n == 8) and tonumber(hex:sub(7, 8), 16) or 255
            if r and g and b then return dgsColorFromARGB(r, g, b, a) end
        end
        return nil
    end

    -- tocolor(r,g,b[,a])：0~255
    local mta = s:match("^tocolor%s*%((.-)%)$")
    if mta then
        local parts = {}
        for p in mta:gmatch("[^,/%s]+") do parts[#parts + 1] = p end
        if #parts >= 3 then
            local r = parseChannel(parts[1])
            local g = parseChannel(parts[2])
            local b = parseChannel(parts[3])
            if r and g and b then return dgsColorFromARGB(r, g, b, tonumber(parts[4]) or 255) end
        end
        return nil
    end

    -- rgb()/rgba()：CSS
    local fn, body = s:match("^(rgba?)%s*%((.-)%)$")
    if fn then
        body = body:gsub(",", " ")
        local colorPart, alphaPart = body:match("^(.-)%s*/%s*(.-)$")
        local parts = {}
        for p in (colorPart or body):gmatch("%S+") do parts[#parts + 1] = p end
        if #parts < 3 then return nil end
        local r = parseChannel(parts[1])
        local g = parseChannel(parts[2])
        local b = parseChannel(parts[3])
        local a = 255
        if alphaPart then
            a = parseAlphaCSS(alphaPart)
        elseif parts[4] then
            a = parseAlphaCSS(parts[4])
        end
        if r and g and b then return dgsColorFromARGB(r, g, b, a) end
        return nil
    end

    return COLOR_NAMES[s]
end

-- A color, or a list of colors, as scripts give it: "#73E2C9", "rgba(...)" and "gold" become numbers.
-- Anything that is not a string stays as it is. Unknown colors are reported and give nil.
function dgsReadColor(value)
    if type(value) == "string" then
        local color = dgsCSSParseColor(value)
        if not color then outputDebugString("[DGS] '" .. value .. "' is not a color", 2) end
        return color
    end
    if type(value) ~= "table" then return value end
    local out
    for key, item in pairs(value) do
        if type(item) == "string" then
            if not out then
                out = {}
                for k, v in pairs(value) do out[k] = v end
            end
            out[key] = dgsReadColor(item)
        end
    end
    return out or value
end


local parseMath

-- CSS unit parsing: number / auto / px / % / fr / vw / vh / em / rem / calc() / function
-- Returns {u = unit number, v = value}; u: 0=number 1=auto 2=% 3=px 4=fr 5=vw 6=vh 7=em 8=rem 9=fn 10=calc (see below)
-- A string that is no length gives the number 0 ("0" itself gives { u = 3, v = 0 })
function dgsCSSParseUnit(value)
    if value == nil then return nil end
    if type(value) == "number" then return value end
    if type(value) == "function" then return value end
    if type(value) == "table" and value.u then return value end
    if type(value) ~= "string" then return 0 end

    local v = value:lower()
    if v == "auto" then return { u = 1 } end

    local num, suffix = v:match("^([+-]?[%d.]+)([%a%%]*)$")
    local n = num and tonumber((num:gsub("^%+", "")))
    if n then
        if suffix == "" or suffix == "px" then return { u = 3, v = n } end
        if suffix == "%" then return { u = 2, v = n } end
        if suffix == "fr" then return { u = 4, v = n } end
        if suffix == "vw" then return { u = 5, v = n } end
        if suffix == "vh" then return { u = 6, v = n } end
        if suffix == "em" then return { u = 7, v = n } end
        if suffix == "rem" then return { u = 8, v = n } end
    end
    if v:find("(", 1, true) then return parseMath(v) or 0 end

    return 0
end

--[[
calc(), min(), max() and clamp(). They may be nested; a number without a unit counts as pixels where a length is needed.
The result is { u = 10, op, a, b, ..., number = true when it has no unit, relative = true when it contains a percentage };
a, b, ... are numbers, { u =, v = } or further operations. dgsCSSCompute turns it into a number.
]]
local FUNCTIONS = { calc = 1, min = 1, max = 1, clamp = 3 }

function parseMath(text)
    local at = 1
    local readSum

    local function isNumber(item) return type(item) == "number" or item.number end
    local function join(op, a, b)
        local number, relative = true, false
        for _, item in ipairs({ a, b }) do
            number = number and isNumber(item)
            relative = relative or type(item) == "table" and (item.relative or item.u == 2)
        end
        return { u = 10, op, a, b, number = number or nil, relative = relative or nil }
    end

    local function readOne()
        at = text:find("%S", at) or #text + 1
        local name, after = text:match("^(%a*)%(()", at)
        if name then
            if name ~= "" and not FUNCTIONS[name] then return end
            at = after
            local result, count = nil, 0
            local low
            while true do
                local item = readSum()
                if not item then return end
                count = count + 1
                if name == "clamp" then             -- clamp(low, value, high) = max(low, min(value, high))
                    if count == 1 then low = item elseif count == 2 then result = item else result = join("min", result, item) end
                else
                    result = result and join(name, result, item) or item
                end
                at = text:find("%S", at) or #text + 1
                local mark = text:sub(at, at)
                at = at + 1
                if mark == ")" then break end
                if mark ~= "," or name == "" or name == "calc" then return end
            end
            if count < (FUNCTIONS[name] or 1) or name == "clamp" and count > 3 then return end
            return low and join("max", low, result) or result
        end
        local token, finish = text:match("^([+-]?[%d.]+[%a%%]*)()", at)
        if not token then return end
        at = finish
        local item = dgsCSSParseUnit(token)
        if type(item) ~= "table" or item.u == 1 or item.u == 4 then return end      -- auto and fr have no place here
        return token:find("[%a%%]$") and item or item.v
    end

    local function readProduct()
        local left = readOne()
        while left do
            local mark, after = text:match("^%s*([*/])()", at)
            if not mark then return left end
            at = after
            local right = readOne()
            if not right then return end
            if mark == "*" and not isNumber(left) and not isNumber(right) then return end
            if mark == "/" and (not isNumber(right) or dgsCSSCompute(right) == 0) then return end
            left = join(mark, left, right)
        end
    end

    function readSum()
        local left = readProduct()
        while left do
            local mark, after = text:match("^%s*([+-])()", at)
            if not mark then return left end
            at = after
            local right = readProduct()
            if not right then return end
            left = join(mark, left, right)
        end
    end

    local result = readOne()
    if not result or text:find("%S", at) then return end
    if type(result) == "number" then return { u = 10, "+", result, 0, number = true } end
    return result
end

-- resolve(unit) gives the pixels of a { u =, v = }; only needed when there are any
function dgsCSSCompute(item, resolve)
    if type(item) == "number" then return item end
    if item.u ~= 10 then return resolve(item) end
    local op, a, b = item[1], dgsCSSCompute(item[2], resolve), dgsCSSCompute(item[3], resolve)
    if op == "+" then return a + b elseif op == "-" then return a - b
    elseif op == "*" then return a * b elseif op == "/" then return a / b
    elseif op == "min" then return a < b and a or b end
    return a > b and a or b
end

-- ==================== CSS generic font names ====================

-- CSS generic font names are mapped to the nearest built-in font; case and leading/trailing spaces do not affect matching; other names are returned as is.
-- MTA has no serif font suitable for body text (diploma is a decorative font and hard to read), so serif also uses sans.
-- Every text segment asks this; cache the result so strings are not processed repeatedly
local cssFonts = setmetatable({}, { __index = function(known, font)
    local name = font:match("^%s*(.-)%s*$"):lower()
    if name == "sans-serif" or name == "serif" then name = "sans" elseif name == "monospace" then name = "unifont" else name = font end
    known[font] = name
    return name
end })

function dgsCSSResolveFont(font)
    if type(font) ~= "string" then return font end
    return cssFonts[font]
end

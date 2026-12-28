--[[
================================================================================
DGS4 CSS 工具（与具体组件无关的通用解析）
================================================================================

只放"CSS 语法"层面的东西：
  · splitTopLevel(str, sep)  按顶层分隔符切分，忽略括号内的分隔符
  · parseLength(token)       长度 token → 数字（px / 无单位）
  · parseColor(token)        颜色 token → 0xAARRGGBB

阴影/边框/布局等具体语义留在各自模块里。
================================================================================
]]



-- 按分隔符切分，忽略括号内的分隔符（例如 rgba(0,0,0,.5) 里的逗号）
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

-- 长度 token → 数字（px / 无单位；其它单位忽略后缀）
function dgsCSSParseLength(token)
    local num = token:match("^(%-?%d+%.?%d*)")
    if not num then num = token:match("^(%-?%.%d+)") end
    if not num then return nil end
    return tonumber(num)
end

-- 颜色 token → 0xAARRGGBB（标准解析在 utils/color.lua）
local COLOR_NAMES = {
    black = 0xFF000000, white = 0xFFFFFFFF, red = 0xFFFF0000,
    green = 0xFF008000, lime = 0xFF00FF00, blue = 0xFF0000FF,
    yellow = 0xFFFFFF00, cyan = 0xFF00FFFF, aqua = 0xFF00FFFF,
    magenta = 0xFFFF00FF, fuchsia = 0xFFFF00FF, gray = 0xFF808080,
    grey = 0xFF808080, silver = 0xFFC0C0C0, maroon = 0xFF800000,
    olive = 0xFF808000, purple = 0xFF800080, teal = 0xFF008080,
    navy = 0xFF000080, orange = 0xFFFFA500, rebeccapurple = 0xFF663399,
    transparent = 0x00000000,
}

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- 通道：0~255 或 0%~100%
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

-- CSS alpha：0~1 或 0%~100%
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
标准颜色 token。接受：
  #RGB / #RGBA / #RRGGBB / #RRGGBBAA
  rgb()/rgba()：逗号或空格分隔，可选 "/ alpha"（CSS Color 4）
  tocolor(r,g,b[,a])：MTA 规则，全部 0~255
  命名色 / 数字 / "0xRRGGBB"
统一返回 0xAARRGGBB；失败返回 nil。
]]
function dgsCSSParseColor(token)
    -- 数字也归一到 0x00000000~0xFFFFFFFF：MTA 的 tocolor 可能返回 -1（有符号 32 位）
    if type(token) == "number" then return token % 4294967296 end
    if not token or token == "" then return nil end

    local s = tostring(token):match("^%s*(.-)%s*$"):lower()

    -- 数字字符串 / 0x 前缀
    local num = tonumber(s)
    if num then return num % 4294967296 end
    if s:sub(1, 2) == "0x" then
        local n = tonumber(s:sub(3), 16)
        if n then return n % 4294967296 end
    end

    -- 十六进制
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


-- CSS 单位解析：数字 / auto / px / % / fr / vw / vh / em / rem / 函数
-- 返回 {u = 单位编号, v = 数值}；u: 0=数字 1=auto 2=% 3=px 4=fr 5=vw 6=vh 7=em 8=rem 9=fn
function dgsCSSParseUnit(value)
    if value == nil then return nil end
    if type(value) == "number" then return value end
    if type(value) == "function" then return value end
    if type(value) == "table" and value.u then return value end
    if type(value) ~= "string" then return 0 end

    local v = value:lower()
    if v == "auto" then return { u = 1 } end

    local num, suffix = v:match("^([%d.]+)([%a%%]*)$")
    if num then
        local n = tonumber(num)
        if suffix == "" or suffix == "px" then return { u = 3, v = n } end
        if suffix == "%" then return { u = 2, v = n } end
        if suffix == "fr" then return { u = 4, v = n } end
        if suffix == "vw" then return { u = 5, v = n } end
        if suffix == "vh" then return { u = 6, v = n } end
        if suffix == "em" then return { u = 7, v = n } end
        if suffix == "rem" then return { u = 8, v = n } end
    end

    return 0
end

-- ==================== CSS 通用字体名 ====================

-- CSS 的通用字体名换成最接近的内置字体，大小写和首尾空格不影响判断，其它名字原样返回。
-- MTA 没有适合正文的衬线体（diploma 是花体字，看不清），serif 也用 sans。
-- 画每段文字都会来问，结果记下来，不重复处理字符串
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

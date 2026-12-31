--[[
================================================================================
dgsTextShadow — CSS shadow value parsing (shared by text-shadow / box-shadow)
================================================================================

Goal: align DGS4 shadow behavior with CSS.

  text-shadow: offset-x offset-y blur color
  box-shadow:  [inset] offset-x offset-y blur [spread] color

Two input forms are supported:

  1. CSS string (same as browser syntax, comma-separated for multiple):
       "2px 2px 4px #000"
       "0 4px 12px 2px rgba(0,0,0,0.4), inset 0 0 0 1px #fff"

  2. table:
       {x=, y=, blur=, spread=, color=, inset=}       single
       {{x=,…}, {x=,…}}                                multiple
       {{x, y, blur, color}}    CSS order for text-shadow
       {{x, y, blur, spread, color}} CSS order for box-shadow

Colors: #RGB / #RRGGBB / #RRGGBBAA / rgb() / rgba() / a few named colors.
Lengths: number or px (other units treated as numbers; percentages not supported).

Returns a unified spec:
  { x, y, blur, spread, color, inset }
================================================================================
]]

dgsTextShadow = {}

-- The standard color function is in utils/color.lua; alias it directly here to avoid an extra function call
dgsTextShadow.colorFromARGB = dgsColorFromARGB
dgsTextShadow.parseColor = dgsCSSParseColor

-- Generic CSS syntax is in utils/cssUtils.lua (upvalue, avoiding a global lookup each round)
local splitTopLevel = dgsCSSSplitTopLevel
local parseLength = dgsCSSParseLength

--[[
Parse one CSS shadow.
forBox = true allows spread and inset; text-shadow has only 3 lengths + color.
]]
function dgsTextShadow.parseOne(str, forBox)
    if not str or str == "" then return nil end

    local spec = { x = 0, y = 0, blur = 0, spread = 0, color = nil, inset = false }
    local lengths, color = {}, nil

    for token in str:gmatch("[^%s]+") do
        local lower = token:lower()
        if lower == "inset" then
            if forBox then spec.inset = true end
        else
            local len = parseLength(token)
            if len ~= nil then
                lengths[#lengths + 1] = len
            else
                local c = dgsTextShadow.parseColor(token)
                if c then color = c end
            end
        end
    end

    spec.x = lengths[1] or 0
    spec.y = lengths[2] or 0
    spec.blur = lengths[3] or 0
    if forBox then
        spec.spread = lengths[4] or 0
    end
    spec.color = color or 0x80000000

    if spec.blur < 0 then spec.blur = 0 end
    return spec
end

function dgsTextShadow.parseCSS(str, forBox)
    local result = {}
    local parts = splitTopLevel(str, ",")
    for i = 1, #parts do
        local spec = dgsTextShadow.parseOne(parts[i], forBox)
        if spec then result[#result + 1] = spec end
    end
    if #result == 0 then return nil end
    return result
end

--------------------------------------------------------------------------------
-- Normalize table
--------------------------------------------------------------------------------

local function normalizeSpec(s, forBox)
    if type(s) ~= "table" then return nil end

    if s[1] ~= nil then
        local x, y, blur = s[1], s[2], s[3]
        local spread, color
        if forBox then
            spread, color = s[4], s[5]
        else
            color = s[4]
        end
        return {
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
            blur = math.max(0, tonumber(blur) or 0),
            spread = forBox and (tonumber(spread) or 0) or 0,
            color = color or 0x80000000,
            inset = forBox and (s.inset == true) or false,
        }
    end

    return {
        x = tonumber(s.x) or 0,
        y = tonumber(s.y) or 0,
        blur = math.max(0, tonumber(s.blur) or 0),
        spread = forBox and (tonumber(s.spread) or 0) or 0,
        color = s.color or 0x80000000,
        inset = forBox and (s.inset == true) or false,
    }
end

--[[
Unified entry.
  forBox = true  → box-shadow semantics (spread / inset)
  forBox = false → text-shadow semantics (no spread / inset)
Returns a spec array or nil.
]]
function dgsTextShadow.parse(value, forBox)
    if value == nil then return nil end

    if type(value) == "string" then
        return dgsTextShadow.parseCSS(value, forBox)
    end

    if type(value) ~= "table" then return nil end

    -- Multiple: { {…}, {…} }
    if type(value[1]) == "table" then
        local result = {}
        for i = 1, #value do
            local spec = normalizeSpec(value[i], forBox)
            if spec then result[#result + 1] = spec end
        end
        return #result > 0 and result or nil
    end

    -- Single (array or named)
    local spec = normalizeSpec(value, forBox)
    if not spec then return nil end
    return { spec }
end

function dgsTextShadow.parseText(value)
    return dgsTextShadow.parse(value, false)
end

function dgsTextShadow.parseBox(value)
    return dgsTextShadow.parse(value, true)
end

-- Cache key (for box-shadow; color/alpha are multiplied when blitting and do not participate in the key)
function dgsTextShadow.cacheKey(spec, w, h, radius)
    return string.format("%d|%d|%d|%.2f|%.2f|%s",
        math.floor(w + 0.5), math.floor(h + 0.5), math.floor(radius + 0.5),
        spec.blur, spec.spread, tostring(spec.inset))
end

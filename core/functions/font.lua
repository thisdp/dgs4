--[[
================================================================================
Fonts: where they come from, sharing, and bold
================================================================================

MTA only offers a bold face for "default"; "sans" is bold anyway. Every other font gets its bold version here,
in the best way there is:

  a font whose file is known    the same file once more with bold = true, made when first needed.
                                Known are fonts from dgsCreateFont, style folders and dgsSmartFont.
  any other font                drawn several times, a little to the side each time: "arial-bold", "clear-bold" ...
                                and fonts a resource has made itself with dxCreateFont

The second kind is only a name (an alias) that MTA does not know. dxDrawText (renderer.lua) and the measuring
functions below replace it by the real font, so the rest of DGS treats it like any other font.
Its text is as wide as in the normal weight.

This file has to be loaded before renderer.lua and before anything keeps a copy of the measuring functions.
]]

dgsFont = {}

local rawCreate, rawWidth, rawHeight, rawSize = dxCreateFont, dxGetTextWidth, dxGetFontHeight, dxGetTextSize
local isElement, type, floor, max, min = isElement, type, math.floor, math.max, math.min

local weakKeys = { __mode = "k" }
local known = {}            -- font -> { path, size, bold, quality, file = path + size + quality, owner, key, given = how many times it was handed out }
local shared = {}           -- resource -> { key = font }: what dgsCreateFont has made for it
local pool = {}             -- key -> font made here (false: could not be made)
local names, count = setmetatable({}, weakKeys), 0  -- font without a known file -> the name of its bold version

-- What stands for another font -> { font = the real one, thick = draw it bold, dead = the real one is gone }
local aliases = setmetatable({}, weakKeys)
dgsFontAliases = aliases

local BOLD, NORMAL = { default = "default-bold", ["default-bold"] = "default-bold", sans = "sans" }, { ["default-bold"] = "default" }
for name in ("clear arial pricedown bankgothic diploma beckett unifont"):gmatch("%S+") do
    local bold = name .. "-bold"
    BOLD[name], BOLD[bold], NORMAL[bold] = bold, bold, name
    aliases[bold] = { font = name, thick = true }
end

-- ==================== Making fonts ====================

local function describe(path, size, bold, quality)
    size, bold, quality = tonumber(size) or 9, bold and true or false, quality or "proof"
    local file = path .. "|" .. size .. "|" .. quality
    return { path = path, size = size, bold = bold, quality = quality, file = file, key = file .. (bold and "|bold" or "") }
end

local function make(info)
    local font = rawCreate(info.path, info.size, info.bold, info.quality)
    if not isElement(font) then return false end
    known[font] = info
    return font
end

-- Like dxCreateFont, but DGS remembers the file and can make it bold
function dgsFont.create(path, size, bold, quality) return make(describe(path, size, bold, quality)) end

-- For scripts: a resource that asks for the same font again gets the one it already has
function dgsFont.share(path, size, bold, quality, owner)
    local info = describe(path, size, bold, quality)
    local mine = shared[owner] or {}
    shared[owner] = mine
    local font = mine[info.key]
    if font and isElement(font) and known[font] then
        known[font].given = known[font].given + 1
        return font
    end
    info.owner, info.given = owner, 1
    font = make(info)
    mine[info.key] = font or nil
    return font
end

-- One of its own for DGS, used wherever this file is needed in this weight
local function fromPool(info, bold)
    local own = describe(info.path, info.size, bold, info.quality)
    local font = pool[own.key]
    if font == nil or font and not isElement(font) then
        own.pool = true
        font = make(own)
        pool[own.key] = font
    end
    return font
end

-- Fonts of the pool that nothing refers to any more
local function sweep()
    local used, unused = {}, {}
    for _, info in pairs(known) do
        if not info.pool then used[info.file] = true end
    end
    for _, alias in pairs(aliases) do
        local info = known[alias.font]
        used[alias.font] = true
        if info then used[info.file] = true end
    end
    for key, font in pairs(pool) do
        if not font or not isElement(font) then pool[key] = nil
        elseif not used[known[font].file] and not used[font] then unused[key] = font end
    end
    for key, font in pairs(unused) do
        pool[key] = nil
        destroyElement(font)
    end
end

-- ==================== Weight ====================

--[[
The bold (or normal) version of a font. Returns the font itself when it already is, or when there is nothing to change.
Other weights do not exist.
]]
function dgsFont.weight(font, bold)
    if type(font) == "string" then
        local alias = aliases[font]
        if alias and type(alias.font) ~= "string" then return bold and font or alias.font end       -- made below
        local name = dgsCSSResolveFont(font):lower()
        return (bold and BOLD or NORMAL)[name] or font
    end
    if font and aliases[font] then font = aliases[font].font end
    if not font or not isElement(font) then return font end
    local info = known[font]
    if info then
        if info.bold == bold then return font end
        local other = fromPool(info, bold)
        if other then return other end
    end
    if not bold then return font end
    local name = names[font]
    if not name then
        count = count + 1
        name = "bold:" .. count
        names[font], aliases[name] = name, { font = font, thick = true }
    end
    return name
end

-- What a script gets when it asks an element for its font: one it can use with MTA's own functions
function dgsFont.real(font)
    local alias = font and aliases[font]
    return alias and alias.font or font
end

function dgsFont.isAlive(font)
    local alias = aliases[font]
    if alias then return not alias.dead end
    return type(font) == "string" or isElement(font)
end

-- How far the copies of bold text are moved at scale 1, about 1/24 of the height, and how many there are
function dgsFont.getSteps(font)
    local reach = max(1, floor(rawHeight(1, font) / 24 + 0.5))
    return reach, min(reach, 4)
end

-- ==================== Fonts that go ====================

local stopping = false          -- DGS itself is being stopped: nothing needs to be replaced any more

addEventHandler("onClientElementDestroy", root, function()
    if stopping or getElementType(source) ~= "dx-font" then return end
    local info = known[source]
    known[source], names[source] = nil, nil
    for _, alias in pairs(aliases) do
        if alias.font == source then alias.dead, alias.font = true, "default" end
    end
    if info and info.owner then
        if shared[info.owner] then shared[info.owner][info.key] = nil end
        if info.given > 1 then              -- Another part of the script still counts on it: go on with a copy
            local font = fromPool(info, info.bold)
            if font then aliases[source] = { font = font } end
        end
    end
    if info and not info.pool then sweep() end
    -- What has been drawn with it is recorded and would be drawn again every frame
    for _, element in pairs(gElements or {}) do
        if element.markPaint and element.dt.valid then element:markPaint() end
    end
end)

addEventHandler("onClientResourceStop", root, function(stopped)
    if stopped == resource then stopping = true return end
    local fonts = shared[stopped]
    if not fonts then return end
    shared[stopped] = nil
    for _, font in pairs(fonts) do
        if isElement(font) then
            if known[font] then known[font].given = 1 end
            destroyElement(font)
        end
    end
end)

-- ==================== Measuring ====================

function dxGetTextWidth(text, scale, ...)
    local font = ...
    local alias = font and aliases[font]
    if alias then return rawWidth(text, scale, alias.font, select(2, ...)) end
    return rawWidth(text, scale, ...)
end

function dxGetFontHeight(scale, ...)
    local font = ...
    local alias = font and aliases[font]
    if alias then return rawHeight(scale, alias.font) end
    return rawHeight(scale, ...)
end

-- The font comes after one or two scales
function dxGetTextSize(text, width, scale, ...)
    local a, b = ...
    if a and aliases[a] then return rawSize(text, width, scale, aliases[a].font, select(2, ...)) end
    if type(a) == "number" and b and aliases[b] then return rawSize(text, width, scale, a, aliases[b].font, select(3, ...)) end
    return rawSize(text, width, scale, ...)
end

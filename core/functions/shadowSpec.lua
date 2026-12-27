--[[
================================================================================
dgsTextShadow — CSS 阴影值解析（text-shadow / box-shadow 共用）
================================================================================

目标：DGS4 的阴影行为与 CSS 对齐。

  text-shadow: offset-x offset-y blur color
  box-shadow:  [inset] offset-x offset-y blur [spread] color

支持两种输入：

  1. CSS 字符串（和浏览器写法一致，逗号分隔多条）：
       "2px 2px 4px #000"
       "0 4px 12px 2px rgba(0,0,0,0.4), inset 0 0 0 1px #fff"

  2. table：
       {x=, y=, blur=, spread=, color=, inset=}       单条
       {{x=,…}, {x=,…}}                                多条
       {{x, y, blur, color}}    text-shadow 的 CSS 顺序
       {{x, y, blur, spread, color}} box-shadow 的 CSS 顺序

颜色支持：#RGB / #RRGGBB / #RRGGBBAA / rgb() / rgba() / 少量命名色。
长度支持：数字或 px（其它单位按数字处理；百分比不支持）。

返回统一的 spec：
  { x, y, blur, spread, color, inset }
================================================================================
]]

dgsTextShadow = {}

-- 标准颜色函数在 utils/color.lua；这里直接别名，避免多一层函数调用
dgsTextShadow.colorFromARGB = dgsColorFromARGB
dgsTextShadow.parseColor = dgsCSSParseColor

-- 通用 CSS 语法在 utils/cssUtils.lua（upvalue，避免每轮全局查找）
local splitTopLevel = dgsCSSSplitTopLevel
local parseLength = dgsCSSParseLength

--[[
解析一条 CSS 阴影。
forBox = true 时允许 spread 与 inset；text-shadow 只有 3 个长度 + 颜色。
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
-- table 归一化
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
统一入口。
  forBox = true  → box-shadow 语义（spread / inset）
  forBox = false → text-shadow 语义（无 spread / inset）
返回 spec 数组或 nil。
]]
function dgsTextShadow.parse(value, forBox)
    if value == nil then return nil end

    if type(value) == "string" then
        return dgsTextShadow.parseCSS(value, forBox)
    end

    if type(value) ~= "table" then return nil end

    -- 多条：{ {…}, {…} }
    if type(value[1]) == "table" then
        local result = {}
        for i = 1, #value do
            local spec = normalizeSpec(value[i], forBox)
            if spec then result[#result + 1] = spec end
        end
        return #result > 0 and result or nil
    end

    -- 单条（数组或具名）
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

-- 缓存键（box-shadow 用；颜色/透明度在贴图时乘，不参与键）
function dgsTextShadow.cacheKey(spec, w, h, radius)
    return string.format("%d|%d|%d|%.2f|%.2f|%s",
        math.floor(w + 0.5), math.floor(h + 0.5), math.floor(radius + 0.5),
        spec.blur, spec.spread, tostring(spec.inset))
end

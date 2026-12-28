--[[
================================================================================
DGS4 animation: dgsAnimTo and its shorthands (MoveTo / SizeTo / AlphaTo)
================================================================================

Usage matches the old version:
    dgsAnimTo(element or element array, property name, target value, easing, milliseconds [, delay, reverse]) → animation id
    dgsMoveTo(element, x, y, relative, easing, milliseconds [, delay])
    dgsAlphaTo(element, alpha, easing, milliseconds [, delay])
The target can be a number or an array ({x, y}, padding, ...); arrays transition per item.

Differences from the old version:
  · each element remembers its own running animations, so stop/query does not scan the whole queue
  · each step reuses the same result table, so long animations produce no garbage
  · invisible elements still advance (event times unchanged) but trigger no layout or drawing
]]

local animations = {}           -- Running animations, array
local byElement = {}            -- element -> { animation = true }
local nextID = 0
local getTickCount, getEasingValue, type = getTickCount, getEasingValue, type

-- ==================== Easing functions ====================

local builtin = {}
for _, name in ipairs({ "Linear", "InQuad", "OutQuad", "InOutQuad", "OutInQuad", "InElastic", "OutElastic", "InOutElastic",
    "OutInElastic", "InBack", "OutBack", "InOutBack", "OutInBack", "InBounce", "OutBounce", "InOutBounce", "OutInBounce",
    "SineCurve", "CosineCurve" }) do builtin[name] = true end

dgsEasingFunction = {}

-- Define an easing function with a piece of code. The code can use progress, setting = {property name, target, start, item index}, self.
function dgsAddEasingFunction(name, code)
    if type(name) ~= "string" or type(code) ~= "string" or builtin[name] or dgsEasingFunction[name] then return false end
    local make, err = loadstring("local progress, setting, self = ...\nlocal propertyTable = dgsElementData and dgsElementData[self]\n" .. code)
    if not make then
        outputDebugString("[DGS4] 缓动函数 " .. name .. " 有错: " .. tostring(err), 1)
        return false
    end
    dgsEasingFunction[name] = make
    return true
end

function dgsRemoveEasingFunction(name)
    if not dgsEasingFunction[name] then return false end
    dgsEasingFunction[name] = nil
    return true
end

function dgsEasingFunctionExists(name)
    return builtin[name] or dgsEasingFunction[name] ~= nil
end

-- ==================== Start and end ====================

local stopEvent = {
    rltPos = "onDgsStopMoving", absPos = "onDgsStopMoving",
    rltSize = "onDgsStopSizing", absSize = "onDgsStopSizing", alpha = "onDgsStopAlphaing",
}

local function remove(anim)
    if anim.done then return end
    anim.done = true                -- Actual removal from the array happens in dgsStepAnimations
    local set = byElement[anim.element]
    if set then
        set[anim] = nil
        if next(set) == nil then byElement[anim.element] = nil end
    end
end

local function finish(anim)
    remove(anim)
    local element, property = anim.element, anim.property
    if not element.dt.valid then return end
    dgsTriggerEvent("onDgsStopAniming", element, anim.id, property, anim.from, anim.to, anim.easing, anim.start, anim.duration, getTickCount())
    if stopEvent[property] and element.dt.valid then dgsTriggerEvent(stopEvent[property], element, anim.id) end
end

local named = {
    element = { "ele", "dgsEle", "element", "dgsElement", "source" }, easing = { "easing", "easingFunction" },
    duration = { "duration", "time" }, reversed = { "reversed" }, delay = { "delay" }, property = { "property" },
    to = { "target", "targetValue" }, x = { "x" }, y = { "y" }, w = { "w", "width" }, h = { "h", "height" },
    alpha = { "a", "alpha" }, relative = { "rlt", "relative" },
}
-- The old version also accepts just one table: { ele = …, x = …, duration = … }
local function fromTable(args, ...)
    local out = {}
    for i = 1, select("#", ...) do
        local field = select(i, ...)
        for _, key in ipairs(named[field]) do
            if args[key] ~= nil then out[i] = args[key] break end
        end
        if out[i] == nil then out[i] = args[i] end
    end
    return unpack(out, 1, select("#", ...))
end
local function packed(first, second)
    return type(first) == "table" and second == nil and not first.dt and not dgsResolveInstance(first[2] or false)
end

function dgsAnimTo(target, property, to, easing, duration, delay, reversed, split)
    if packed(target, property) then
        target, property, to, easing, duration, delay, reversed, split = fromTable(target, "element", "property", "to", "easing", "duration", "delay", "reversed")
    end
    if type(target) == "table" and not target.dt then
        local ids = {}
        for index, item in pairs(target) do ids[index] = dgsAnimTo(item, property, to, easing, duration, delay, reversed, split) end
        return ids
    end
    local element = dgsResolveInstanceStrict(target)
    assert(element, "Bad argument @dgsAnimTo at argument 1, expected dgs element")
    assert(type(property) == "string", "Bad argument @dgsAnimTo at argument 2, expected string")
    easing = easing or "Linear"
    assert(dgsEasingFunctionExists(easing), "Bad argument @dgsAnimTo at argument 4, easing function doesn't exist (" .. tostring(easing) .. ")")
    assert(type(duration) == "number", "Bad argument @dgsAnimTo at argument 5, expected number")
    nextID = nextID + 1
    local anim = { id = nextID, element = element, property = property, to = to, easing = easing, duration = duration,
        start = getTickCount() + (tonumber(delay) or 0), reversed = reversed }
    animations[#animations + 1] = anim
    local set = byElement[element]
    if not set then set = {}; byElement[element] = set end
    set[anim] = true
    return nextID
end

function dgsMoveTo(target, x, y, relative, easing, duration, delay, reversed)
    if packed(target, x) then target, x, y, relative, easing, duration, delay, reversed = fromTable(target, "element", "x", "y", "relative", "easing", "duration", "delay", "reversed") end
    return dgsAnimTo(target, relative and "rltPos" or "absPos", { x, y }, easing, duration, delay, reversed, true)
end

function dgsSizeTo(target, w, h, relative, easing, duration, delay, reversed)
    if packed(target, w) then target, w, h, relative, easing, duration, delay, reversed = fromTable(target, "element", "w", "h", "relative", "easing", "duration", "delay", "reversed") end
    return dgsAnimTo(target, relative and "rltSize" or "absSize", { w, h }, easing, duration, delay, reversed, true)
end

function dgsAlphaTo(target, alpha, easing, duration, delay, reversed)
    if packed(target, alpha) then target, alpha, easing, duration, delay, reversed = fromTable(target, "element", "alpha", "easing", "duration", "delay", "reversed") end
    return dgsAnimTo(target, "alpha", alpha, easing, duration, delay, reversed)
end

local function matches(anim, property)
    if property == nil then return true end
    if type(property) == "string" then return anim.property == property end
    for i = 1, #property do
        if property[i] == anim.property then return true end
    end
    return false
end

-- The argument can be an animation id, or an element (plus one or more property names)
function dgsStopAniming(target, property)
    if type(target) == "number" then
        for i = 1, #animations do
            local anim = animations[i]
            if anim.id == target and not anim.done then finish(anim) return true end
        end
        return false
    end
    if type(target) == "table" and not target.dt then
        for i = 1, #target do dgsStopAniming(target[i], property) end
        return true
    end
    local element = dgsResolveInstanceStrict(target)
    local set = element and byElement[element]
    if not set then return element ~= nil end
    local list = {}
    for anim in pairs(set) do
        if matches(anim, property) then list[#list + 1] = anim end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    for i = 1, #list do
        if not list[i].done then finish(list[i]) end
    end
    return true
end

function dgsIsAniming(target, property)
    local element = dgsResolveInstanceStrict(target)
    for anim in pairs(element and byElement[element] or {}) do
        if matches(anim, property) then return true end
    end
    return false
end

local MOVING, SIZING = { "absPos", "rltPos" }, { "absSize", "rltSize" }
function dgsStopMoving(target) return dgsStopAniming(target, MOVING) end
function dgsStopSizing(target) return dgsStopAniming(target, SIZING) end
function dgsStopAlphaing(target) return dgsStopAniming(target, "alpha") end
function dgsIsMoving(target) return dgsIsAniming(target, MOVING) end
function dgsIsSizing(target) return dgsIsAniming(target, SIZING) end
function dgsIsAlphaing(target) return dgsIsAniming(target, "alpha") end

-- ==================== Advance each frame ====================

local setting = {}

local function step(anim, now)
    local element, property = anim.element, anim.property
    local from, to = anim.from, anim.to
    if from == nil then
        from = dgsGetProperty(element, property)
        if type(from) == "table" then
            local copy = {}
            for i = 1, #from do copy[i] = from[i] end
            from = copy
            anim.value = {}
        end
        if from == nil then from = to end
        anim.from = from
    end
    local progress = anim.duration > 0 and (now - anim.start) / anim.duration or 1
    if progress > 1 then progress = 1 end
    local t = anim.reversed and 1 - progress or progress
    local custom = dgsEasingFunction[anim.easing]
    local value
    if type(from) == "table" then
        value = anim.value
        local eased = not custom and getEasingValue(t, anim.easing)
        for i = 1, #from do
            if custom then
                setting[1], setting[2], setting[3], setting[4] = property, to, from, i
                eased = custom(t, setting, element.dt.element) or t
            end
            value[i] = from[i] + ((to[i] or from[i]) - from[i]) * eased
        end
    elseif custom then
        -- Custom functions provide the property value directly
        setting[1], setting[2], setting[3], setting[4] = property, to, from, nil
        value = custom(t, setting, element.dt.element)
    else
        value = from + (to - from) * getEasingValue(t, anim.easing)
    end
    dgsSetProperty(element, property, value)
    if progress >= 1 and not anim.done then finish(anim) end
end

function dgsCountAnimations() return #animations end

function dgsStepAnimations(now)
    local count = #animations
    if count == 0 then return end
    -- Events may add new animations: only handle those present at the start of this frame
    for i = 1, count do
        local anim = animations[i]
        if not anim.done then
            if not anim.element.dt.valid then
                remove(anim)
            elseif now >= anim.start then
                local ok, err = pcall(step, anim, now)
                if not ok then
                    outputDebugString("[DGS4] 动画出错 (" .. tostring(anim.property) .. "): " .. tostring(err), 2)
                    remove(anim)
                end
            end
        end
    end
    local kept = 0
    for i = 1, #animations do
        local anim = animations[i]
        animations[i] = nil
        if not anim.done then
            kept = kept + 1
            animations[kept] = anim
        end
    end
end

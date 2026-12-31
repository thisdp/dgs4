--[==[
================================================================================
Style sheets
================================================================================

    dgsAddStyleSheet([[
        :root            { --accent: #73E2C9 }
        button           { background-color: #2B3040; border-radius: 8px; transition: background-color 150ms }
        button:hover     { background-color: var(--accent); color: black }
        .menu > button   { width: 100%; text-align: left }
    ]])
    dgsAddClass(panel, "menu")

Selectors   type (button, dgs-button), *, .class, #id, [name], [name=value] (also ^= $= *= ~= |=), :not(...),
            descendant, >, +, ~, commas
States      :hover :active :focus :focus-within :enabled :disabled :checked
Structure   :root :first-child :last-child :only-child :nth-child(...) :empty
Values      var(--name, fallback), inherit, !important, @media (min-width: ...), calc(), min(), max(), clamp()

:root is not an element: it is what all top level elements are in. Use it for variables, color and fonts.

A declaration sets the DGS property of the same name in camelCase, so everything dgsSetProperty knows can
be written here; names that mean something else in CSS are translated by TRANSLATE below. When a
declaration no longer applies, the property gets back the value it had before.

The file is loaded when one of its functions is first called. Until then gStyleHook is false and
elements cost nothing extra. Changes are collected and applied right before the next layout.
]==]

local min, max, abs, floor = math.min, math.max, math.abs, math.floor
local NONE = {}                 -- "the property had no value"

local sheets, nextSheet = {}, 0
local rules = {}                -- of all sheets, weakest first
local candidates = {}           -- type name -> the rules whose last part can match it
local uses = {}                 -- which states the selectors mention: "self", or "deep" when others depend on it
local roots = {}                -- resource -> what :root gives to its elements
local queue, pending = {}, false
local processing = false
local transitions = {}          -- element -> { property = transition }

local function camel(name)
    if name:sub(1, 2) == "--" or not name:find("-", 1, true) then return name end
    return (name:lower():gsub("%-(%a)", string.upper))
end

local complained = {}
local function complain(text)
    if complained[text] then return end
    complained[text] = true
    outputDebugString("[DGS] style sheet: " .. text, 2)
end

local function trim(text) return text:match("^%s*(.-)%s*$") end

-- button, dgs-button and dgs-dxbutton are the same type
local typeNames = setmetatable({}, { __index = function(known, name)
    local short = name:lower():gsub("^dgs%-", ""):gsub("^dx", "")
    known[name] = short
    return short
end })

-- ==================== Reading ====================

local STATES = { hover = "hover", active = "active", focus = "focus", ["focus-within"] = "focus", checked = "checked",
    enabled = "enabled", disabled = "enabled", ["first-child"] = "tree", ["last-child"] = "tree", ["only-child"] = "tree",
    ["nth-child"] = "tree", empty = "tree" }

local function readNth(text)
    text = text:lower():gsub("%s", "")
    if text == "odd" then return 2, 1 elseif text == "even" then return 2, 0 end
    local step, start = text:match("^([+-]?%d*)n([+-]?%d*)$")
    if step then
        step = step == "" and 1 or step == "+" and 1 or step == "-" and -1 or tonumber(step)
        return step, tonumber(start) or 0
    end
    if tonumber(text) then return 0, tonumber(text) end
end

-- What stood in the [...] of the selectors being read; there it is replaced by [number], as it may contain anything
local boxed = {}
local function restoreBoxed(text) return (text:gsub("%[(%d+)%]", function(n) return "[" .. (boxed[tonumber(n)] or n) .. "]" end)) end

-- name, name=value, name^="value" i
local function readAttribute(text)
    local name, rest = text:match("^%s*([%w_%-]+)%s*(.-)%s*$")
    if not name then return end
    if rest == "" then return { name = name } end
    local how, value = rest:match("^([~|^$*]?)=%s*(.-)$")
    if not how then return end
    local quote, inner, flag = value:match("^([\"'])(.*)%1%s*([iIsS]?)$")
    if quote then value = inner
    elseif value:find("[%s\"']") then return end
    local ignoreCase = flag == "i" or flag == "I"
    return { name = name, how = how, value = ignoreCase and value:lower() or value, ignoreCase = ignoreCase }
end

local readCompound

-- One part of a selector without combinators: button.primary#ok:hover
function readCompound(text)
    local part = { classes = {}, states = {}, attributes = {}, no = {}, ids = 0, middle = 0, types = 0 }
    local at = 1
    while at <= #text do
        local mark = text:sub(at, at)
        if mark == "*" then
            at = at + 1
        elseif mark == "[" then
            local inside, finish = text:match("^%[([^%]]*)%]()", at)
            if not inside then return end
            local item = readAttribute(boxed[tonumber(inside)] or inside)
            if not item then return end
            part.attributes[#part.attributes + 1] = item
            part.middle, at = part.middle + 1, finish
        else
            local name, finish = text:match("^([%w_%-]+)()", mark:find("[.#:]") and at + 1 or at)
            if not name then return end
            if mark == "." then
                part.classes[#part.classes + 1] = name
                part.middle = part.middle + 1
            elseif mark == "#" then
                part.id, part.ids = name, part.ids + 1
            elseif mark == ":" then
                name = name:lower()
                local argument, after = text:match("^(%b())()", finish)
                if argument then argument, finish = trim(argument:sub(2, -2)), after end
                if name == "not" and argument then
                    for _, item in ipairs(dgsCSSSplitTopLevel(argument, ",")) do
                        local other = readCompound(trim(item))
                        if not other then return end
                        part.no[#part.no + 1] = other
                        part.ids, part.middle, part.types = part.ids + other.ids, part.middle + other.middle, part.types + other.types
                    end
                elseif name == "root" then
                    part.root, part.middle = true, part.middle + 1
                elseif STATES[name] then
                    local state = { name }
                    if name == "nth-child" then
                        state[2], state[3] = readNth(argument or "")
                        if not state[2] then return end
                    end
                    part.states[#part.states + 1] = state
                    part.middle = part.middle + 1
                else
                    complain("unknown state :" .. name)
                    return
                end
            else
                part.type, part.types = typeNames[name], 1
            end
            at = finish
        end
    end
    return part
end

-- Returns the parts from left to right; part.combinator tells how it relates to the part before it
local function readSelector(text)
    local parts, combinator = {}, nil
    text = trim(text):gsub("%s*([>+~])%s*", " %1 ")
    for word in text:gsub("%b()", function(inner) return (inner:gsub(" ", "")) end):gmatch("%S+") do
        if word == ">" or word == "+" or word == "~" then
            combinator = word
        else
            local part = readCompound(word)
            if not part then return end
            part.combinator = parts[1] and (combinator or " ")
            parts[#parts + 1], combinator = part, nil
        end
    end
    if not parts[1] or combinator then return end
    local weight = 0
    for _, part in ipairs(parts) do weight = weight + part.ids * 1e6 + part.middle * 1e3 + part.types end
    parts.weight = weight
    return parts
end

-- Splits at a character outside of quotes and brackets
local function splitOutside(text, separator)
    local kept = {}
    text = text:gsub("([\"'])(.-)%1", function(quote, inner)
        kept[#kept + 1] = quote .. inner .. quote
        return "\1" .. #kept .. "\2"
    end)
    local parts = dgsCSSSplitTopLevel(text, separator)
    for i, part in ipairs(parts) do parts[i] = part:gsub("\1(%d+)\2", function(n) return kept[tonumber(n)] end) end
    return parts
end

local WEIGHT = { normal = true, bold = true, bolder = true, lighter = true }

-- "bold 16px sans" -> { fontWeight = "bold", fontSize = "16px", fontFamily = "sans" }.
-- nil when there is no size in it: then it is the name of a font, as in DGS
local function readFont(value)
    if type(value) ~= "string" then return end
    local out, family = { fontWeight = "normal" }, nil
    for _, token in ipairs(splitOutside(value:gsub("%s+", " "), " ")) do
        local size, lineHeight = token:match("^([^/]+)(/?.*)$")
        if family then family[#family + 1] = token
        elseif WEIGHT[token] or token:find("^%d00$") then out.fontWeight = token
        elseif token == "italic" or token == "oblique" or token == "small-caps" then complain("font: '" .. token .. "' is not supported")
        elseif size and type(dgsCSSParseUnit(size)) == "table" then
            out.fontSize, family = size, {}
            if lineHeight ~= "" then complain("font: a line height is not supported") end
        else return end
    end
    if not family or not family[1] then return end
    out.fontFamily = table.concat(family, " ")
    return out
end

local function addDeclaration(list, name, value, base)
    local important = false
    if type(value) == "string" then
        local plain, count = value:gsub("%s*!%s*[iI]mportant%s*$", "")
        value, important = trim(plain), count > 0
        if base then
            value = value:gsub("url%(%s*[\"']?(.-)[\"']?%s*%)", function(path)
                return "url(" .. (path:find(":", 1, true) and path or base .. path:gsub("^/", "")) .. ")"
            end)
        end
    end
    local parts = name == "font" and readFont(value)
    if parts then
        for key, item in pairs(parts) do list[key] = { item, important } end
        list.font = nil
        return
    end
    list[camel(name)] = { value, important }
end

-- "color: red; width: 50%" or { color = "red", width = "50%" }
local function readDeclarations(source, base)
    local list = {}
    if type(source) == "table" then
        for name, value in pairs(source) do
            if type(name) == "string" then addDeclaration(list, name, value, base) end
        end
        return list
    end
    for _, text in ipairs(splitOutside(source:gsub("/%*.-%*/", ""), ";")) do
        local name, value = text:match("^%s*([%w_%-]+)%s*:%s*(.-)%s*$")
        if name then addDeclaration(list, name, value, base)
        elseif text:find("%S") then complain("cannot read '" .. trim(text) .. "'") end
    end
    return list
end

-- Pixels of a length that does not belong to an element: 40em, 50vw, calc(20px + 1rem). nil when it is none
local function plainPixels(value)
    local unit = dgsCSSParseUnit(value)
    if type(unit) ~= "table" or unit.u == 1 or unit.u == 2 or unit.u == 4 or unit.relative then return end
    return dgsCSSCompute(unit, function(one)
        if one.u == 5 or one.u == 6 then return one.v / 100 * select(one.u - 4, guiGetScreenSize()) end
        return (one.u == 7 or one.u == 8) and one.v * gRootFontSize or one.v
    end)
end

-- (min-width: 800px). nil when it cannot be read
local function mediaFeature(text)
    local width, height = guiGetScreenSize()
    local name, value = text:match("^%(%s*([%w%-]+)%s*:%s*(.-)%s*%)$")
    if name == "orientation" and (value == "portrait" or value == "landscape") then return (value == "portrait") == (height > width) end
    local limit, side = (name or ""):match("^(%a-)%-?(%a+)$")
    local number = value and plainPixels(value)
    if not number or side ~= "width" and side ~= "height" then return end
    local size = side == "width" and width or height
    if limit == "min" then return size >= number elseif limit == "max" then return size <= number
    elseif limit == "" then return size == number end
end

-- "screen and (min-width: 800px)", "not (max-width: 800px)", "not all and (orientation: portrait)". nil when it cannot be read
local function mediaOption(text)
    local negate, rest = false, text:gsub("^only%s+", "")
    local after = rest:match("^not%s+(.*)$") or rest:match("^not(%(.*)$")
    if after then negate, rest = true, after end
    local fits, first = true, true
    while true do
        local part, finish = rest:match("^(%b())%s*()")
        if not part and first then
            part, finish = rest:match("^(%a+)%s*()")
            if part == "print" or part == "speech" then fits = false
            elseif part ~= "screen" and part ~= "all" then return end
        elseif part then
            local found = mediaFeature(part)
            if found == nil then return end
            fits = fits and found
        else return end
        first, rest = false, rest:sub(finish)
        if rest == "" then break end
        rest = rest:match("^and%s*(.*)$")
        if not rest then return end
    end
    return fits ~= negate
end

local function mediaMatches(query)
    query = trim(query:lower():gsub("%s+", " "))
    if query == "" then return true end
    local result = false
    for _, option in ipairs(dgsCSSSplitTopLevel(query, ",")) do
        local fits = mediaOption(trim(option))
        if fits == nil then complain("cannot read '@media " .. trim(option) .. "'") end
        result = result or fits or false
    end
    return result
end

local function addRule(sheet, selectors, declarations)
    boxed = {}
    selectors = selectors:gsub("%b[]", function(inside)
        boxed[#boxed + 1] = inside:sub(2, -2)
        return "[" .. #boxed .. "]"
    end)
    for _, text in ipairs(dgsCSSSplitTopLevel(selectors, ",")) do
        local selector = readSelector(text)
        if selector then
            sheet.rules[#sheet.rules + 1] = { selector = selector, declarations = declarations, sheet = sheet, order = #sheet.rules }
        else
            complain("cannot read the selector '" .. trim(restoreBoxed(text)) .. "'")
        end
    end
end

local function readText(sheet, text, base)
    local at = 1
    while true do
        local statement, after = text:match("^%s*(@[%w%-]+)[^{};]*;()", at)        -- @import url(a.css);
        while statement do
            if statement ~= "@charset" then complain(statement .. " is not supported") end
            at = after
            statement, after = text:match("^%s*(@[%w%-]+)[^{};]*;()", at)
        end
        local head, block, finish = text:match("^%s*([^{}]-)%s*(%b{})()", at)
        if not head then break end
        block = block:sub(2, -2)
        local query = head:match("^@media%s*(.*)$")
        if query then
            if mediaMatches(query) then readText(sheet, block, base) end
        elseif head:sub(1, 1) == "@" then
            complain(head:match("^@[%w%-]+") .. " is not supported")
        else
            addRule(sheet, head, readDeclarations(block, base))
        end
        at = finish
    end
    if text:find("%S", at) then complain("cannot read '" .. trim(text:sub(at, at + 40)) .. "'") end
end

-- ==================== Matching ====================

local function within(element, inner)
    while inner do
        if inner == element then return true end
        inner = inner.parent
    end
    return false
end

local function position(element)
    local siblings = element.parent and element.parent.children
    if not siblings then return 1, 1 end
    for i = 1, #siblings do
        if siblings[i] == element then return i, #siblings end
    end
    return 1, 1
end

local function hasState(element, state)
    local name, now = state[1], gElementState
    if name == "hover" then return within(element, now.hovered)
    elseif name == "active" then
        for _, captured in pairs(now.captured) do
            if within(element, captured) then return true end
        end
        return false
    elseif name == "focus" then return now.focused == element
    elseif name == "focus-within" then return within(element, now.focused)
    elseif name == "checked" then return element.getState and element:getState() == true
    elseif name == "empty" then return not (element.children and element.children[1])
    elseif name == "enabled" or name == "disabled" then
        local enabled, current = true, element
        while current and enabled do enabled, current = current.dt.enabled ~= false, current.parent end
        return enabled == (name == "enabled")
    end
    local index, count = position(element)
    if name == "first-child" then return index == 1 elseif name == "last-child" then return index == count
    elseif name == "only-child" then return count == 1 end
    local step, start = state[2], state[3]
    if step == 0 then return index == start end
    return (index - start) % step == 0 and (index - start) / step >= 0
end

local function attribute(element, name)
    local props = element.dt.props
    if props[name] ~= nil then return props[name] end
    return dgsHasProperty(element, name) and dgsGetProperty(element, name) or nil
end

local function matchesAttribute(value, item)
    if value == nil or value == false then return false end
    if not item.how then return true end
    if type(value) == "table" then return false end
    value = tostring(value)
    if item.ignoreCase then value = value:lower() end
    local how, want = item.how, item.value
    if how == "" then return value == want end
    if want == "" then return false end
    if how == "^" then return value:sub(1, #want) == want
    elseif how == "$" then return value:sub(-#want) == want
    elseif how == "*" then return value:find(want, 1, true) ~= nil
    elseif how == "~" then return not want:find("%s") and (" " .. value:gsub("%s", " ") .. " "):find(" " .. want .. " ", 1, true) ~= nil end
    return value == want or value:sub(1, #want + 1) == want .. "-"         -- |=
end

local function matchesPart(element, part)
    if part.root then return false end
    local dt = element.dt
    if part.type and part.type ~= (element.cssType or typeNames[dt.type]) then return false end
    if part.id and part.id ~= (dt.props.id or getElementID(dt.element)) then return false end
    local classes = dt.classes
    for _, name in ipairs(part.classes) do
        if not (classes and classes[name]) then return false end
    end
    for _, item in ipairs(part.attributes) do
        if not matchesAttribute(attribute(element, item.name), item) then return false end
    end
    for _, state in ipairs(part.states) do
        if not hasState(element, state) then return false end
    end
    for _, other in ipairs(part.no) do
        if matchesPart(element, other) then return false end
    end
    return true
end

local function matches(element, selector, at)
    local part = selector[at]
    if not matchesPart(element, part) then return false end
    if at == 1 then return true end
    local combinator = part.combinator
    local top = at == 2 and selector[1].root
    if combinator == ">" then
        if not element.parent then return top or false end
        return matches(element.parent, selector, at - 1)
    end
    if combinator == " " then
        local above = element.parent
        while above do
            if matches(above, selector, at - 1) then return true end
            above = above.parent
        end
        return top or false
    end
    local siblings = element.parent and element.parent.children
    if not siblings then return false end
    local index = position(element)
    for i = index - 1, combinator == "+" and max(index - 1, 1) or 1, -1 do
        if matches(siblings[i], selector, at - 1) then return true end
    end
    return false
end

-- ==================== The rules in use ====================

local STRENGTH = { self = 1, deep = 2, wide = 3 }
local function use(kind, reach)
    if STRENGTH[reach] > (STRENGTH[uses[kind]] or 0) then uses[kind] = reach end
end

local function noteUses(part, reach)
    for _, state in ipairs(part.states) do use(STATES[state[1]], reach) end
    if part.attributes[1] or part.id then use("attribute", reach) end
    for _, other in ipairs(part.no) do noteUses(other, reach) end
end

local function rebuild()
    rules, candidates, uses, roots = {}, {}, {}, {}
    for _, sheet in pairs(sheets) do
        for _, rule in ipairs(sheet.rules) do rules[#rules + 1] = rule end
    end
    table.sort(rules, function(a, b)
        if a.selector.weight ~= b.selector.weight then return a.selector.weight < b.selector.weight end
        if a.sheet.id ~= b.sheet.id then return a.sheet.id < b.sheet.id end
        return a.order < b.order
    end)
    for _, rule in ipairs(rules) do
        local reach = "self"
        for i = #rule.selector, 1, -1 do
            local part = rule.selector[i]
            noteUses(part, reach)
            if part.combinator == "+" or part.combinator == "~" then
                reach = "wide"
                use("tree", "wide")
            elseif part.combinator and reach == "self" then
                reach = "deep"
            end
        end
    end
    for _, element in pairs(gElements) do queue[element] = true end
    pending = true
end

local function rulesFor(name)
    local list = candidates[name]
    if not list then
        list = {}
        for _, rule in ipairs(rules) do
            local last = rule.selector[#rule.selector]
            if not last.root and (not last.type or last.type == name) then list[#list + 1] = rule end
        end
        candidates[name] = list
    end
    return list
end

local function queueTree(element)
    queue[element] = true
    pending = true
    for _, child in ipairs(element.children or {}) do queueTree(child) end
end

local function queueFor(element, reach)
    if reach == "wide" and element.parent then queueTree(element.parent)
    elseif reach == "self" then queue[element], pending = true, true
    else queueTree(element) end
end

-- Something a selector may depend on has changed
local function hook(kind, element, other)
    if kind == "new" then
        queue[element], pending = true, true
        return
    end
    local reach = uses[kind]
    if kind == "gone" then              -- a child of this element was destroyed
        if uses.tree and element.dt.valid then queueTree(element) end
        return
    end
    if kind == "tree" then
        queueFor(element, reach == "wide" and "wide" or "deep")
        if reach and element.parent then queueTree(element.parent) end
        return
    end
    if not reach then return end
    if kind == "enabled" then return queueFor(element, reach == "wide" and "wide" or "deep") end
    -- hover, press and focus also count for the elements around it: refresh those where it changed
    local current = element
    while current do
        if not other or not within(current, other) then queueFor(current, reach) end
        if kind == "checked" or kind == "attribute" then return end
        current = current.parent
    end
    current = other
    while current do
        if not within(current, element) then queueFor(current, reach) end
        current = current.parent
    end
    if kind == "focus" then         -- :focus is only the innermost one
        if element then queueFor(element, reach) end
        if other then queueFor(other, reach) end
    end
end

-- ==================== From CSS to DGS properties ====================

local function resolveVariables(value, variables, depth)
    if type(value) ~= "string" or not value:find("var(", 1, true) then return value end
    if depth > 8 then return nil end
    local missing = false
    value = value:gsub("var(%b())", function(inner)
        local name, fallback = inner:sub(2, -2):match("^%s*(%-%-[%w_%-]+)%s*,?(.*)$")
        local found = name and variables and variables[name]
        if found == nil and fallback and fallback:find("%S") then found = trim(fallback) end
        found = resolveVariables(found, variables, depth + 1)
        if found == nil then missing = true return "" end
        return type(found) == "number" and ("0x%08X"):format(found) or tostring(found)
    end)
    if missing then return nil end
    return value:find("^0x%x+$") and tonumber(value) or value
end

local function path(value) return type(value) == "string" and value:match("^url%((.*)%)$") or value end

-- The text of these controls is kept in properties with another name
local TEXT = { gridlist = { "row", "column" }, menu = { "item" }, selector = { "item" }, switchbutton = { "" } }

local function textProperty(out, index, kind, suffix, value)
    local found
    for _, prefix in ipairs(TEXT[kind] or { "" }) do
        local name = prefix == "" and suffix:gsub("^%u", string.lower) or prefix .. suffix
        if index[name] then out[name], found = value, true end
    end
    if kind == "switchbutton" and suffix == "TextColor" then out.textColorOn, out.textColorOff, found = value, value, true end
    return found
end

local function unreadable(name, value) complain("cannot read '" .. name .. ": " .. tostring(value) .. "'") end

-- Font sizes: DGS scales a font, 1em is the height of the font at scale 1
local function fontScale(value)
    if type(value) == "number" then return value end
    local unit = dgsCSSParseUnit(value)
    if type(unit) == "table" and unit.u ~= 1 and unit.u ~= 4 then
        local height = dgsCSSCompute(unit, function(one)
            return one.u == 2 and one.v / 100 * gRootFontSize or plainPixels(one)
        end)
        if height >= 0 then return height / gRootFontSize end
    end
    unreadable("font-size", value)
end

-- The first font of the list that exists
local function pickFont(value)
    if type(value) ~= "string" then return value end
    for _, name in ipairs(dgsCSSSplitTopLevel(value, ",")) do
        name = dgsCSSResolveFont(trim(name):gsub("[\"']", ""):lower())
        if fontBuiltIn[name] or name == "unifont" then return name end
    end
    unreadable("font-family", value)
end

-- What calc(), em, rem, vw and vh come to for properties that only know pixels. Percentages stay as they are.
local function toPixels(value, element, all)
    if type(value) ~= "string" or not value:find("[%(ervREV]") then return value end
    local function pixelsOf(unit)
        if unit.u ~= 7 then return plainPixels(unit) end
        local scale = all.fontSize and fontScale(all.fontSize)
        if scale then return unit.v * dxGetFontHeight(scale, "default") end
        return element:resolveValue(unit)
    end
    local out = splitOutside(value, " ")
    for i, token in ipairs(out) do
        local body, comma = token:match("^(.-)(,?)$")
        local unit = body ~= "" and dgsCSSParseUnit(body)
        if type(unit) == "table" and unit.u >= 5 and not unit.relative then
            local number = dgsCSSCompute(unit, pixelsOf)
            out[i] = ("%.6g"):format(number) .. (unit.number and "" or "px") .. comma
        end
    end
    return table.concat(out, " ")
end

local HORIZONTAL = { left = "left", right = "right", center = "center", start = "left", ["end"] = "right" }
local VERTICAL = { top = "top", bottom = "bottom", middle = "center", center = "center" }

-- Anything dgsSetSize and dgsSetPosition understand
local function isLength(value) return type(value) ~= "string" or type(dgsCSSParseUnit(value)) == "table" end

local function edge(axis, side)
    return function(out, value)
        if value == "auto" then return end
        if not isLength(value) then return unreadable(side or axis, value) end
        out[axis] = value
        if side then
            out.positionAlignment = out.positionAlignment or {}
            out.positionAlignment[axis == "left" and 1 or 2] = side
        end
    end
end

local function measure(name)
    return function(out, value)
        local unit = type(value) == "string" and dgsCSSParseUnit(value)
        if not isLength(value) or type(unit) == "table" and unit.v and unit.v < 0 then return unreadable(name, value) end
        out[name] = value
    end
end

-- Pixels as a number; percentages and the like stay text, as they depend on the parent
local function limit(property, slot)
    return function(out, value)
        out[property] = out[property] or {}
        if value == "none" or value == "auto" then return end
        local unit = dgsCSSParseUnit(value)
        if type(value) ~= "number" and (type(unit) ~= "table" or unit.u == 1 or unit.u == 4) then return unreadable(property, value) end
        out[property][slot] = type(unit) == "table" and (unit.u == 3 and unit.v or value) or value
    end
end

-- function(out, value, element, index, all): puts DGS properties into out
local TRANSLATE = {
    left = edge("left"), top = edge("top"), right = edge("left", "right"), bottom = edge("top", "bottom"),
    width = measure("width"), height = measure("height"),
    minWidth = limit("minSize", 1), minHeight = limit("minSize", 2), maxWidth = limit("maxSize", 1), maxHeight = limit("maxSize", 2),
    opacity = function(out, value)
        local text = type(value) == "string" and value:match("^([%d%.]+)%%$")
        local unit = not text and type(value) == "string" and dgsCSSParseUnit(value)
        out.alpha = text and tonumber(text) / 100 or tonumber(value) or type(unit) == "table" and unit.number and dgsCSSCompute(unit) or nil
        if not out.alpha then unreadable("opacity", value) end
    end,
    visibility = function(out, value) if value ~= "visible" then out.visible = false elseif out.visible == nil then out.visible = true end end,
    display = function(out, value, element, index)
        if value == "none" then out.visible = false return end
        if out.visible == nil then out.visible = true end
        if index.layoutType then
            if value == "grid" then out.layoutType = "grid" elseif value == "flex" then out.layoutType = "row" end
        end
    end,
    flexDirection = function(out, value) out.layoutType = value == "column" and "column" or value == "row" and "row" or nil; out.flexDirection = value end,
    color = function(out, value, element, index)
        value = dgsReadColor(value)
        if value and not textProperty(out, index, typeNames[element.dt.type], "TextColor", value) and index.color then out.color = value end
    end,
    fontSize = function(out, value, element, index)
        local scale = fontScale(value)
        if scale then textProperty(out, index, typeNames[element.dt.type], "TextSize", { scale, scale }) end
    end,
    fontFamily = function(out, value, element, index) if index.font then out.font = pickFont(value) or out.font end end,
    font = function(out, value, element, index) if index.font then out.font = out.font or pickFont(value) end end,
    fontWeight = function(out, value, element, index, all)
        if not index.font then return end
        local dt, font = element.dt, out.font
        if not font then            -- the one it has without style sheets
            font = dt.css and dt.css.base.font
            if font == nil then font = dt.font end
            if not font or font == NONE then
                local style = dgsStyleOf(dt.styleOwner)
                local section = dt.styleSection and style[dt.styleSection]
                font = section and section.font or style.systemFontElement
            end
        end
        local bold = value == "bold" or value == "bolder" or (tonumber(value) or 0) >= 600
        if font == "default" and bold then out.font = "default-bold"
        elseif font == "default-bold" and not bold then out.font = "default" end
    end,
    textAlign = function(out, value) out.alignment = out.alignment or {}; out.alignment[1] = HORIZONTAL[value] end,
    verticalAlign = function(out, value) out.alignment = out.alignment or {}; out.alignment[2] = VERTICAL[value] end,
    backgroundColor = function(out, value) out.backgroundColor = value end,
    backgroundImage = function(out, value) out.backgroundImage = path(value) end,
    background = function(out, value)
        if type(value) ~= "string" then out.backgroundColor = value return end
        for _, token in ipairs(dgsCSSSplitTopLevel(value, " ")) do
            if token == "none" then out.backgroundImage, out.backgroundColor = "none", 0
            elseif token:find("gradient%(") or token:find("^url%(") then out.backgroundImage = path(token)
            elseif token ~= "" then
                local color = dgsReadColor(token)
                if color then out.backgroundColor = color end
            end
        end
    end,
    transition = function() end,
}
-- These have to come after the others
local LATE = { fontWeight = 1, visibility = 1, backgroundColor = 1, backgroundImage = 1 }
local STRINGS = { border = true, boxShadow = true, borderRadius = true, margin = true, padding = true, gap = true }
local SIDES = { margin = true, padding = true, gap = true, spacing = true }     -- only pixels
local OWN_UNITS = { flex = true, flexBasis = true, gridTemplateColumns = true, gridTemplateRows = true, columns = true, text = true }
local INHERITED = { "color", "fontFamily", "fontSize", "fontWeight", "textAlign" }

-- "12px" -> 12, "4px 8px" -> { 4, 8 }, "red blue" -> two colors
local function plainValue(value, entry)
    if type(value) ~= "string" then return value end
    if value == "true" then return true elseif value == "false" or value == "none" then return false end
    if value:find("^url%(") then return dxCreateTexture(path(value)) end
    local list = {}
    for _, token in ipairs(dgsCSSSplitTopLevel(value, " ")) do
        if token ~= "" then
            local number = token:match("^(%-?[%d%.]+)$") or token:match("^(%-?[%d%.]+)px$")
            list[#list + 1] = entry.isColor and token or tonumber(number) or token
        end
    end
    if entry.isColor then return #list == 1 and dgsReadColor(list[1]) or dgsReadColor(list) end
    if #list == 1 then return list[1] end
    for i = 1, #list do
        if type(list[i]) ~= "number" then return value end
    end
    return list
end

local function translate(element, all)
    local index = dgsGetPropertyIndex(element.dt.type)
    local out = {}
    local function put(name, value)
        local known = TRANSLATE[name]
        if known then return known(out, value, element, index, all) end
        local entry = index[name]
        if not entry and element.noLifeEvents or element.dt.type == "dgs-combobox-Box" then return end      -- a part of a control
        if not entry then return complain("'" .. name .. "' is not a property of " .. typeNames[element.dt.type]) end
        if not OWN_UNITS[name] then value = toPixels(value, element, all) end
        if SIDES[name] and type(value) == "string" then
            for token in value:gmatch("%S+") do
                if not token:find("^[+-]?%d*%.?%d*p?x?$") then return unreadable(name, value) end
            end
        end
        if entry.plain then value = plainValue(value, entry)
        elseif type(value) == "string" and not STRINGS[name] then
            if value == "true" then value = true elseif value == "false" then value = false
            else value = tonumber(value) or tonumber(value:match("^(%-?[%d%.]+)px$")) or path(value) end
        end
        out[name] = value
    end
    for name, value in pairs(all) do
        if not LATE[name] and name:sub(1, 2) ~= "--" then put(name, value) end
    end
    for name in pairs(LATE) do
        if all[name] ~= nil then put(name, all[name]) end
    end
    return out
end

-- ==================== Setting and restoring properties ====================

local PLACE = { left = { "position", "_rawX", 1 }, top = { "position", "_rawY", 1 }, width = { "size", "_rawW", 2 }, height = { "size", "_rawH", 2 } }

local function read(element, name)
    local place = PLACE[name]
    if place then return element.dt[place[1]][place[2]] end
    local entry = dgsGetTypeProperty(element.dt.type, name)
    if entry and entry.plain then return element.dt[name] end
    return dgsGetProperty(element, name)
end

local function write(element, name, value)
    local place = PLACE[name]
    if not place then return dgsSetProperty(element, name, value) end
    local first = name == "left" or name == "width"
    if type(value) == "string" and tonumber(value) then value = tonumber(value) end
    if place[3] == 1 then return element:setPosition(first and value or nil, not first and value or nil) end
    return element:setSize(first and value or nil, not first and value or nil)
end

local function same(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or a.dt or b.dt then return false end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function pixels(value)
    if type(value) == "number" then return value end
    return type(value) == "string" and tonumber(value:match("^(%-?[%d%.]+)p?x?$")) or nil
end

local function isColorName(name) return name:find("[cC]olor") ~= nil end

-- "background-color 150ms ease-out, opacity .3s"
local EASING = { linear = "Linear", ease = "InOutQuad", ["ease-in"] = "InQuad", ["ease-out"] = "OutQuad", ["ease-in-out"] = "InOutQuad" }
local readTransitions = setmetatable({}, { __mode = "k", __index = function(known, text)
    local list = {}
    for _, item in ipairs(dgsCSSSplitTopLevel(text, ",")) do
        local entry = { name = "all", easing = "InOutQuad", delay = 0 }
        for token in item:gmatch("%S+") do
            local number, unit = token:match("^([%d%.]+)(m?s)$")
            if number then
                number = tonumber(number) * (unit == "s" and 1000 or 1)
                if entry.duration then entry.delay = number else entry.duration = number end
            elseif EASING[token] then entry.easing = EASING[token]
            else entry.name = camel(token) end
        end
        if (entry.duration or 0) > 0 then list[#list + 1] = entry end
    end
    known[text] = list
    return list
end })

local ALSO = { backgroundColor = { background = true }, alpha = { opacity = true }, borderColor = { border = true } }

local function transitionFor(style, name)
    if type(style) ~= "string" or style == "none" then return end
    for _, entry in ipairs(readTransitions[style]) do
        if entry.name == "all" or entry.name == name or ALSO[name] and ALSO[name][entry.name]
            or entry.name == "color" and name:find("[tT]extColor") or entry.name == "fontSize" and name:find("[tT]extSize") then return entry end
    end
end

local function stopTransition(element, name)
    local running = transitions[element]
    if not running then return end
    running[name] = nil
    if not next(running) then transitions[element] = nil end
end

local function numeric(name, value)
    if isColorName(name) then
        if type(value) == "table" then value = value[1] end
        if type(value) == "string" then value = dgsReadColor(value) end
        return type(value) == "number" and value or nil
    end
    if type(value) == "table" then
        for i = 1, #value do if type(value[i]) ~= "number" then return end end
        return #value > 0 and value or nil
    end
    return pixels(value)
end

local function change(element, name, value, style)
    local entry = transitionFor(style, name)
    if entry then
        local from, to = numeric(name, read(element, name)), numeric(name, value)
        if from and to and type(from) == type(to) and (type(from) ~= "table" or #from == #to) then
            if same(from, to) then return end
            local running = transitions[element] or {}
            transitions[element] = running
            running[name] = { from = from, to = to, final = value, start = getTickCount() + entry.delay, duration = entry.duration, easing = entry.easing }
            return
        end
    end
    stopTransition(element, name)
    write(element, name, value)
end

local function stepTransitions()
    if not next(transitions) then return end
    local now = getTickCount()
    local list = {}
    for element, running in pairs(transitions) do list[#list + 1] = element end
    for _, element in ipairs(list) do
        if not element.dt.valid then
            transitions[element] = nil
        else
            local names = {}
            for name in pairs(transitions[element]) do names[#names + 1] = name end
            for _, name in ipairs(names) do
                local item = transitions[element] and transitions[element][name]
                if item and now >= item.start then
                    local progress = min((now - item.start) / item.duration, 1)
                    if progress >= 1 then
                        stopTransition(element, name)
                        write(element, name, item.final)
                        local css = element.dt.css
                        if css and css.applied[name] ~= nil then css.written[name] = read(element, name) end
                    else
                        local eased, from, to = getEasingValue(progress, item.easing), item.from, item.to
                        if isColorName(name) then write(element, name, interpolateColor(from, to, eased))
                        elseif type(from) == "table" then
                            local value = {}
                            for i = 1, #from do value[i] = from[i] + (to[i] - from[i]) * eased end
                            write(element, name, value)
                        else write(element, name, from + (to - from) * eased) end
                    end
                end
            end
        end
    end
end

-- ==================== Computing the style of an element ====================

local function rootOf(owner)
    local context = roots[owner]
    if context == nil then
        context = {}
        for _, rule in ipairs(rules) do
            if rule.selector[1].root and #rule.selector == 1 and (rule.sheet.global or rule.sheet.owner == owner) then
                for name, item in pairs(rule.declarations) do context[name] = item[1] end
            end
        end
        for name, value in pairs(context) do
            if name:sub(1, 2) ~= "--" then context[name] = resolveVariables(value, context, 1) end
        end
        context = next(context) and context or false
        roots[owner] = context
    end
    return context or nil
end

-- Variables and text settings come from the nearest element above that has any
local function contextOf(element, owner)
    while element do
        local css = element.dt.css
        if css and css.context then return css.context end
        element = element.parent
    end
    return rootOf(owner)
end

local function compute(element)
    local dt = element.dt
    local all, important = {}, {}
    local function add(declarations)
        for name, item in pairs(declarations) do
            if item[2] or not important[name] then
                all[name], important[name] = item[1], item[2]
            end
        end
    end
    local kind = element.cssType or typeNames[dt.type]
    for _, rule in ipairs(rulesFor(kind)) do
        local sheet = rule.sheet
        if (sheet.global or sheet.owner == dt.ownerResource) and matches(element, rule.selector, #rule.selector) then add(rule.declarations) end
    end
    if dt.inlineCSS then add(dt.inlineCSS) end
    local above = contextOf(element.parent, dt.ownerResource)
    if not next(all) then return all end

    local own
    for name, value in pairs(all) do            -- variables first: the others may need them
        if name:sub(1, 2) == "--" then
            own = own or setmetatable({}, { __index = above })
            own[name] = value
        end
    end
    local variables = own or above
    for name, value in pairs(all) do
        if value == "inherit" then
            value = above and above[name]
            if value == nil and element.parent then
                local css = element.parent.dt.css
                value = css and css.all and css.all[name]
            end
        else
            value = resolveVariables(value, variables, 1)
        end
        all[name] = value
    end
    local font = readFont(all.font)             -- "bold 16px sans" that came from a variable
    if font then
        all.font = nil
        for name, value in pairs(font) do
            if all[name] == nil then all[name] = value end
        end
    end
    for _, name in ipairs(INHERITED) do
        if all[name] ~= nil then
            own = own or setmetatable({}, { __index = above })
            own[name] = all[name]
        end
    end
    return all, own
end

-- Labels take color and font from the elements around them, unless the script has set its own
local LABEL = { color = "textColor", fontSize = "textSize", fontFamily = "font", fontWeight = "font", textAlign = "alignment" }
local function inheritText(element, all, css)
    local above = contextOf(element.parent, element.dt.ownerResource)
    if not above then return end
    local style = dgsStyleOf(element.dt.styleOwner).label or {}
    for name, property in pairs(LABEL) do
        if all[name] == nil and above[name] ~= nil then
            local before = css and css.base[property]
            if before == nil then before = element.dt[property] elseif before == NONE then before = nil end
            local usual = style[property]
            if usual == nil then usual = property == "font" and "default" or property == "alignment" and { "left", "top" } or nil end
            if before == nil or usual == nil or same(before, usual) then all[name] = above[name] end
        end
    end
end

local function sameContext(a, b)
    if a == b then return true end
    if not a or not b then return false end
    return same(a, b) and getmetatable(a).__index == getmetatable(b).__index
end

local function refresh(element)
    queue[element] = nil
    local dt = element.dt
    if not dt.valid then return end
    if element.parent and queue[element.parent] then refresh(element.parent) end
    local css = dt.css
    local all, own = compute(element)
    if dt.type == "dgs-label" then inheritText(element, all, css) end
    if not css then
        if not next(all) then dt.cssSeen = true return end
        css = { applied = {}, base = {}, written = {} }
        dt.css = css
    end
    if not sameContext(css.context, own) then
        css.context = own
        for _, child in ipairs(element.children or {}) do queueTree(child) end
    end
    css.all = all

    local target, applied, base = translate(element, all), css.applied, css.base
    local style = dt.cssSeen and all.transition
    for name, value in pairs(applied) do
        if target[name] == nil then
            local before = base[name]
            applied[name], base[name] = nil, nil
            if before == NONE then before = nil end
            -- a script that has changed the property since then keeps its value
            if transitions[element] and transitions[element][name] or same(css.written[name], read(element, name)) then change(element, name, before, style) end
        end
        if not dt.valid then return end
    end
    for name, value in pairs(target) do
        if not same(applied[name], value) then
            if applied[name] == nil then
                local before = read(element, name)
                base[name] = before == nil and NONE or before
            end
            if name == "alignment" or name == "minSize" or name == "maxSize" or name == "positionAlignment" then
                local before = base[name] ~= NONE and base[name] or {}      -- only one direction may be given
                value = { value[1] or before[1], value[2] or before[2] }
            end
            applied[name] = target[name]
            change(element, name, value, style)
            if not dt.valid then return end
        end
        if transitions[element] and transitions[element][name] then css.written[name] = nil else css.written[name] = read(element, name) end
    end
    dt.cssSeen = true
    if not next(applied) and not css.context then dt.css = nil end
end

function dgsApplyStyleSheets()
    if not pending or processing then return end
    processing = true
    for _ = 1, 20 do
        local element = next(queue)
        if not element then break end
        local list = {}
        for item in pairs(queue) do list[#list + 1] = item end
        for _, item in ipairs(list) do
            if queue[item] then
                local ok, problem = pcall(refresh, item)
                if not ok then outputDebugString("[DGS] style sheet: " .. tostring(problem), 2) end
            end
        end
    end
    pending, processing = next(queue) ~= nil, false
end

-- ==================== Functions for scripts ====================

local function each(handle, name, work)
    if type(handle) == "table" and not handle.dt then
        for _, item in pairs(handle) do each(item, name, work) end
        return true
    end
    local element = dgsResolveInstanceStrict(handle)
    if not element then error("Bad argument @" .. name .. " at argument 1, expected dgs element", 3) end
    return work(element)
end

local function classChanged(element)
    queueTree(element)
    if uses.tree == "wide" and element.parent then queueTree(element.parent) end
    return true
end

local function setClasses(element, names, on)
    local classes, changed = element.dt.classes or {}, false
    for name in tostring(names):gmatch("[^%s%.]+") do
        local wanted = on
        if on == nil then wanted = not classes[name] end
        if (classes[name] or false) ~= wanted then
            classes[name], changed = wanted or nil, true
        end
    end
    element.dt.classes = next(classes) and classes or nil
    if changed then classChanged(element) end
    return true
end

--[[
css: the rules as text, the path of a .css file, or a table { ["button:hover"] = { backgroundColor = "gold" } }.
They apply to the elements the calling resource creates, or to all elements when everywhere is true.
Returns a number for dgsRemoveStyleSheet.
]]
function dgsAddStyleSheet(css, everywhere)
    local owner = sourceResource or resource
    local base = ":" .. getResourceName(owner) .. "/"
    if type(css) == "string" and not css:find("{", 1, true) then
        local file = dgsGetCallerPath(trim(css))
        local handle = fileExists(file) and fileOpen(file, true)
        if not handle then error("Bad argument @dgsAddStyleSheet at argument 1, cannot open " .. css, 2) end
        css = fileGetContents(handle)
        fileClose(handle)
        base = file:match("^(.*/)") or base
    end
    nextSheet = nextSheet + 1
    local sheet = { id = nextSheet, owner = owner, global = everywhere and true or false, rules = {} }
    if type(css) == "table" then
        local names = {}
        for name in pairs(css) do if type(name) == "string" then names[#names + 1] = name end end
        table.sort(names)           -- a Lua table has no order; equally strong rules follow the alphabet
        for _, name in ipairs(names) do
            if name:find("^@media") then
                if mediaMatches(name:gsub("^@media", "")) then
                    for inner, declarations in pairs(css[name]) do addRule(sheet, inner, readDeclarations(declarations, base)) end
                end
            else
                addRule(sheet, name, readDeclarations(css[name], base))
            end
        end
    elseif type(css) == "string" then
        readText(sheet, css:gsub("/%*.-%*/", ""), base)
    else
        error("Bad argument @dgsAddStyleSheet at argument 1, expected string or table", 2)
    end
    sheets[sheet.id] = sheet
    rebuild()
    return sheet.id
end

function dgsRemoveStyleSheet(id)
    if not sheets[id] then return false end
    sheets[id] = nil
    rebuild()
    return true
end

function dgsAddClass(handle, names) return each(handle, "dgsAddClass", function(element) return setClasses(element, names, true) end) end
function dgsRemoveClass(handle, names) return each(handle, "dgsRemoveClass", function(element) return setClasses(element, names, false) end) end

-- With state: adds or removes the class. Without: the other way round from what it is now.
function dgsToggleClass(handle, names, state)
    if state ~= nil then state = state and true or false end
    return each(handle, "dgsToggleClass", function(element) return setClasses(element, names, state) end)
end

function dgsHasClass(handle, name)
    local element = dgsResolveInstanceStrict(handle)
    return element and element.dt.classes and element.dt.classes[tostring(name):gsub("^%.", "")] or false
end

function dgsGetClass(handle)
    local element = dgsResolveInstanceStrict(handle)
    local names = {}
    for name in pairs(element and element.dt.classes or {}) do names[#names + 1] = name end
    table.sort(names)
    return table.concat(names, " ")
end

-- Declarations for this element alone, stronger than any style sheet: "color: gold; width: 50%". nil removes them.
function dgsSetCSS(handle, css)
    return each(handle, "dgsSetCSS", function(element)
        local owner = element.dt.ownerResource
        local base = ":" .. getResourceName(sourceResource or owner or resource) .. "/"
        element.dt.inlineCSS = css and css ~= "" and readDeclarations(css, base) or nil
        queue[element], pending = true, true
        return true
    end)
end

-- What the rules give this element right now: { color = "gold", ... } or a single value
function dgsGetComputedStyle(handle, name)
    local element = dgsResolveInstanceStrict(handle)
    if not element then return false end
    dgsApplyStyleSheets()
    local css = element.dt.css
    local all = css and css.all or {}
    if name then
        local value = all[camel(name)]
        if value == nil then value = false end
        return value
    end
    local out = {}
    for key, value in pairs(all) do out[key] = value end
    return out
end

addEventHandler("onClientResourceStop", root, function(stopped)
    local changed = false
    for id, sheet in pairs(sheets) do
        if sheet.owner == stopped and stopped ~= resource then
            sheets[id], changed = nil, true
        end
    end
    if changed then rebuild() end
end)

gBeforeRender[#gBeforeRender + 1] = stepTransitions
gStyleHook = hook

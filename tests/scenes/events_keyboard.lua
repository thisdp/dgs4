-- Keyboard events onDgsKey: focus, click, mouse buttons, typing in input fields, cancelEvent.
showCursor(true)
local WATCH = { "onDgsKey", "onDgsEditAccepted" }
local SHORT = { onDgsKey = "Key", onDgsEditAccepted = "Accepted" }
local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. tostring(dgsGetType(v) or getElementType(v)) .. ">"
    elseif t == "table" then return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...) parts[i] = type(v) .. ":" .. value(v) end
    local name = isElement(src) and tostring(dgsGetType(src) or getElementType(src)) or type(src)
    return "src=" .. name .. " args=" .. table.concat(parts, ",")
end
local counts, sigs, order = {}, {}, {}
local function reset() counts, sigs, order = {}, {}, {} end
for _, ev in ipairs(WATCH) do
    addEventHandler(ev, root, function(...)
        counts[ev] = (counts[ev] or 0) + 1
        local sig = signature(source, ...)
        local map = sigs[ev]
        if not map then map = {}; sigs[ev] = map end
        map[sig] = (map[sig] or 0) + 1
        order[#order + 1] = SHORT[ev]
    end)
end
local function report(name)
    local parts = {}
    for _, ev in ipairs(WATCH) do
        local map = sigs[ev]
        if map then
            local list = {}
            for sig, n in pairs(map) do list[#list + 1] = { sig, n } end
            table.sort(list, function(a, b) return a[1] < b[1] end)
            for _, item in ipairs(list) do parts[#parts + 1] = SHORT[ev] .. "×" .. item[2] .. "{" .. item[1] .. "}" end
        end
    end
    note(name, table.concat(parts, "; "))
    local runs = {}
    for i = 1, #order do
        local r = runs[#runs]
        if r and r[1] == order[i] then r[2] = r[2] + 1 else runs[#runs + 1] = { order[i], 1 } end
    end
    local text = {}
    for i, r in ipairs(runs) do text[i] = r[2] > 1 and (r[1] .. "×" .. r[2]) or r[1] end
    note(name .. " order", table.concat(text, " "))
end

local btn = dgsCreateButton(100, 100, 150, 50, "key", false)
local edit = dgsCreateEdit(100, 200, 200, 30, "", false)
local win = dgsCreateWindow(400, 100, 200, 150, "W", false)
local inner = dgsCreateButton(10, 40, 100, 30, "inner", false, win)
Sim.step(3)
reset()

-- 1) No focus: no event
Sim.press("a") report("no focus")
-- 2) Click a button to gain focus; mouse buttons also fire onDgsKey
reset() Sim.click(150, 120) report("click button")
reset() Sim.press("a") report("letter with button focused")
reset() Sim.press("arrow_l") report("arrow with button focused")
-- 3) Child button inside a window: focus is on the child, and the event source is the child too
reset() Sim.click(460, 155) report("click inner button")
reset() Sim.press("b") report("letter with inner focused")
-- 4) Set focus with dgsFocus
reset() dgsFocus(btn) Sim.step(1)
reset() Sim.press("c") report("letter after dgsFocus")
-- 5) Type in an input field
reset() Sim.click(150, 215) report("click edit")
reset() Sim.type("hi") report("type in edit")
-- 6) cancelEvent in onDgsKey does not change keys already handled by the input field
dgsSetText(edit, "")
local cancelKey = function() cancelEvent() end
addEventHandler("onDgsKey", root, cancelKey)
reset() Sim.press("x")
note("edit text after cancelled key", ("%q"):format(dgsGetText(edit)))
report("cancelled key")
removeEventHandler("onDgsKey", root, cancelKey)
-- 7) After clicking blank space to lose focus, keys are no longer sent
reset() Sim.click(700, 500) report("click empty")
reset() Sim.press("z") report("letter after blur")
Sim.step(20) reset() Sim.click(150, 120) reset()
-- 8) Send enter, tab and other keys inside an input field
dgsSetText(edit, "")
Sim.click(150, 215)
reset() Sim.press("enter") report("enter in edit")
reset() Sim.press("tab") report("tab in edit")
note("errors", Sim.errors or 0)

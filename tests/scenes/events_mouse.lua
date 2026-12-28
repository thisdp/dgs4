-- Mouse, cursor events: DGS3 and DGS4 run the same scene, recording each event's count, arguments and order.
-- Only listens to the 19 public mouse/cursor events in DGS3's utility.lua; lifecycle events are in another scene.
showCursor(true)
local WATCH = {
    "onDgsCursorTypeChange", "onDgsCursorStateChange",
    "onDgsMouseEnter", "onDgsMouseLeave", "onDgsMouseMove", "onDgsMouseHover",
    "onDgsMouseStay", "onDgsMouseWheel", "onDgsMousePreClick",
    "onDgsMouseClick", "onDgsMouseClickDown", "onDgsMouseClickUp",
    "onDgsMouseDown", "onDgsMouseUp",
    "onDgsMouseDoubleClick", "onDgsMouseDoubleClickDown", "onDgsMouseDoubleClickUp",
    "onDgsMouseMultiClick", "onDgsMouseDrag",
}
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
local names = {}
local function named(e, n) if isElement(e) then names[e] = n end return e end

local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. (names[v] or tostring(dgsGetType(v) or getElementType(v))) .. ">"
    elseif t == "table" then return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[i] = type(v) .. ":" .. value(v)
    end
    local name = isElement(src) and (names[src] or tostring(dgsGetType(src) or getElementType(src))) or type(src)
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
            for _, item in ipairs(list) do
                parts[#parts + 1] = SHORT[ev] .. "×" .. item[2] .. "{" .. item[1] .. "}"
            end
        end
    end
    note(name, table.concat(parts, "; "))
    -- Merge consecutive identical events into name×count
    local runs = {}
    for i = 1, #order do
        local r = runs[#runs]
        if r and r[1] == order[i] then r[2] = r[2] + 1 else runs[#runs + 1] = { order[i], 1 } end
    end
    local text = {}
    for i, r in ipairs(runs) do text[i] = r[2] > 1 and (r[1] .. "×" .. r[2]) or r[1] end
    note(name .. " order", table.concat(text, " "))
end

local btn = named(dgsCreateButton(100, 100, 200, 100, "Mouse", false), "btn")
local btn2 = named(dgsCreateButton(400, 100, 100, 60, "Mouse2", false), "btn2")
Sim.step(3)
reset()

-- 1) Enter an element
Sim.move(150, 150) Sim.step(1) report("enter")
-- 2) Move inside the element
reset() Sim.move(160, 150) Sim.step(1) report("move")
-- 3) Stay on the element (hover)
reset() Sim.step(2) report("hover")
-- 4) Stay long enough (MouseStay defaults to 1000ms)
reset() Sim.step(70) report("stay")
-- 5) Wheel
reset() Sim.wheel(false, 1) report("wheel down")
reset() Sim.wheel(true, 1) report("wheel up")
-- 6) Single click (down, up)
local function wait(turn) Sim.step(20) reset() end
wait()
Sim.click(150, 150) report("click")
-- 7) Multi-click: click again within 250ms
wait()
Sim.click(150, 150) report("one")
Sim.click(150, 150) report("two")
-- 8) Triple click; the MultiClick count keeps going
Sim.click(150, 150) report("three")
-- 9) Hold and drag
wait()
Sim.move(150, 150) Sim.step(1) Sim.mouse("left", "down") Sim.step(1)
Sim.move(175, 160) Sim.step(1) report("drag start")
Sim.move(180, 165) Sim.step(1) Sim.mouse("left", "up") Sim.step(1) report("drag end")
-- 10) Move from one element to another and back: the third argument of Enter/Leave
Sim.move(150, 150) Sim.step(1)
reset() Sim.move(450, 130) Sim.step(1) report("leave to another element")
reset() Sim.move(150, 150) Sim.step(1) report("enter from another element")
reset() Sim.move(500, 500) Sim.step(1) report("leave")
-- 11) Cursor visibility changes (hide then show)
showCursor(false) Sim.step(2) report("cursor hidden")
showCursor(true) Sim.step(2) report("cursor shown")
-- 12) Cursor type: entering a button is pointer, leaving is arrow
reset() Sim.move(150, 150) Sim.step(2) report("cursor over button")
reset() Sim.move(500, 500) Sim.step(2) report("cursor off button")

-- 13) Whether cancelEvent can stop the click after onDgsMousePreClick
reset()
local cancelPre = function() cancelEvent() end
addEventHandler("onDgsMousePreClick", root, cancelPre)
Sim.click(150, 150) report("preclick cancelled")
removeEventHandler("onDgsMousePreClick", root, cancelPre)

-- 14) Whether cancelEvent can stop the drag-drop data after onDgsDrag
wait()
Sim.move(150, 150) Sim.step(1)
local dragCancelled = function() cancelEvent() end
addEventHandler("onDgsDrag", root, dragCancelled)
Sim.mouse("left", "down") Sim.step(1) Sim.move(175, 160) Sim.step(1)
note("drag data without handler", tostring(dgsIsDragNDropData()))
Sim.mouse("left", "up") Sim.step(1)
removeEventHandler("onDgsDrag", root, dragCancelled)
dgsAddDragHandler(btn, { "payload" })
wait()
Sim.move(150, 150) Sim.step(1)
addEventHandler("onDgsDrag", root, dragCancelled)
Sim.mouse("left", "down") Sim.step(1) Sim.move(175, 160) Sim.step(1)
local cancelled, data = dgsIsDragNDropData(), dgsRetrieveDragNDropData(true)
Sim.mouse("left", "up") Sim.step(1) report("drag cancelled")
removeEventHandler("onDgsDrag", root, dragCancelled)
note("drag data when onDgsDrag cancelled", tostring(cancelled), type(data))
dgsRemoveDragHandler(btn)
note("errors", Sim.errors or 0)

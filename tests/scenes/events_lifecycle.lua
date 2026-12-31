-- Lifecycle, geometry, scrolling, focus, animation, window, translation table events: the same scene for both versions.
showCursor(true)
local WATCH = {
    "onDgsCreate", "onDgsDestroy", "onDgsStart", "onDgsPluginCreate",
    "onDgsPositionChange", "onDgsSizeChange", "onDgsTextChange", "onDgsPropertyChange",
    "onDgsElementMove", "onDgsElementSize", "onDgsElementEnter", "onDgsElementLeave",
    "onDgsElementScroll", "onDgsFocus", "onDgsBlur",
    "onDgsPreRender", "onDgsRender", "onDgsElementRender",
    "onDgsStopMoving", "onDgsStopSizing", "onDgsStopAlphaing", "onDgsStopAniming",
    "onDgsWindowClose", "onDgsTranslationTableChange",
}
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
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

-- Prepare some elements (these creation events are not counted)
local lab = dgsCreateLabel(400, 300, 150, 30, "label", false)
local pane = dgsCreateScrollPane(600, 20, 200, 120, false)
for i = 1, 8 do dgsCreateButton(0, (i - 1) * 50, 180, 44, "row " .. i, false, pane) end
local grid = dgsCreateGridList(650, 200, 220, 140, false)
dgsGridListAddColumn(grid, "Name", 0.8)
for i = 1, 30 do dgsGridListAddRow(grid, "row " .. i) end
local enterEl = dgsCreateButton(100, 450, 150, 60, "enter", false)
local anim = dgsCreateButton(300, 420, 100, 40, "anim", false)
local win = dgsCreateWindow(100, 100, 300, 200, "W", false)
Sim.step(5)
reset()

-- 1) Creation: a plain label and a scroll pane with an internal scrollbar
local lab2 = dgsCreateLabel(400, 340, 150, 30, "label2", false)
report("create label")
reset()
local pane2 = dgsCreateScrollPane(600, 150, 150, 80, false)
report("create scrollpane")
reset()
local rim = dgsCreateRemoteImage()
report("create plugin")
reset()

-- 2) DGS resource start (trigger the resource-start event again; DGS itself fires onDgsStart)
local dgsRes = getResourceFromName("dgs")
local dgsRoot = getResourceRootElement(dgsRes)
triggerEvent("onClientResourceStart", dgsRoot, dgsRes)
report("dgs resource start")
reset()

-- 3) Position, size, text, properties
dgsSetPosition(lab, 200, 150, false) Sim.step(2) report("position")
reset()
dgsSetSize(lab, 120, 40, false) Sim.step(2) report("size")
reset()
dgsSetText(lab, "hello") Sim.step(1) report("text")
reset()
dgsAddPropertyListener(lab, "text") dgsSetProperty(lab, "text", "prop") Sim.step(1)
report("property")
dgsRemovePropertyListener(lab, "text")
reset()

-- 4) Element render event: fires every frame once renderEventCall is on
reset()
dgsSetProperty(lab, "renderEventCall", true) Sim.step(2) report("element render")
dgsSetProperty(lab, "renderEventCall", false) Sim.step(1)
reset()

-- 5) Per-frame Render / PreRender
Sim.step(3) report("three frames")
reset()

-- 6) Element enter, leave: DGS3 needs enableFullEnterLeaveCheck on
dgsSetProperty(enterEl, "enableFullEnterLeaveCheck", true)
Sim.step(2) reset()
Sim.move(150, 470) Sim.step(2) report("element enter")
reset() Sim.move(50, 50) Sim.step(2) report("element leave")
-- Turn it off to avoid DGS3's global hit marker causing other elements to report extra ElementEnter (a DGS3 bug)
dgsSetProperty(enterEl, "enableFullEnterLeaveCheck", false)
Sim.step(2) reset()

-- 7) Focus: gained by click, lost by clicking elsewhere, and function calls
local a = dgsCreateButton(50, 50, 100, 40, "A", false)
local b = dgsCreateButton(170, 50, 100, 40, "B", false)
Sim.step(2) reset()
Sim.click(80, 70) Sim.step(2) report("click A")
reset() Sim.click(200, 70) Sim.step(2) report("click B")
reset() Sim.click(500, 500) Sim.step(2) report("click empty")
reset() dgsFocus(a) Sim.step(1) report("call focus")
reset() dgsBlur(a) Sim.step(1) report("call blur")
reset()
-- For a child element inside a window: the parent window on the focus chain also receives Focus/Blur
local fwin = dgsCreateWindow(300, 220, 200, 120, "focusWin", false)
local fbtn = dgsCreateButton(10, 40, 100, 30, "focusBtn", false, fwin)
Sim.step(2) reset()
Sim.click(360, 275) Sim.step(2) report("focus child in window")
reset() Sim.click(520, 400) Sim.step(2) report("blur child in window")
reset() dgsFocus(fbtn) Sim.step(1) report("call focus child")
reset() dgsBlur(fbtn) Sim.step(1) report("call blur child")
reset()

-- 8) Drag the window title, resize the window edge
Sim.move(150, 110) Sim.step(1) Sim.mouse("left", "down") Sim.step(1)
Sim.move(160, 120) Sim.step(1) Sim.mouse("left", "up") Sim.step(1)
report("window drag")
local wx, wy = dgsGetPosition(win, false)
local ww, wh = dgsGetSize(win, false)
reset()
Sim.move(wx + ww - 1, wy + wh - 1) Sim.step(1) Sim.mouse("left", "down") Sim.step(1)
Sim.move(wx + ww + 29, wy + wh + 19) Sim.step(1) Sim.mouse("left", "up") Sim.step(1)
report("window resize")
reset()

-- 9) Scrolling: scroll pane (wheel and moving the scrollbar directly), table
Sim.move(700, 80) Sim.step(2) Sim.wheel(false, 2) Sim.step(3) report("scrollpane wheel")
local bars = dgsScrollPaneGetScrollBar(pane)
reset() dgsScrollBarSetScrollPosition(bars[2], 5, true) Sim.step(2) report("scrollbar set")
reset() Sim.move(750, 270) Sim.step(2) Sim.wheel(false, 2) Sim.step(3) report("gridlist wheel")
reset()

-- 10) Translation table
dgsSetTranslationTable("event-test", { hello = "world" }) Sim.step(1) report("translation")
reset()

-- 11) Animation: move, resize, alpha
local animID = dgsMoveTo(anim, 320, 440, false, "Linear", 50)
Sim.step(6) report("move animation")
reset()
local sizeID = dgsSizeTo(anim, 120, 50, false, "Linear", 50)
Sim.step(6) report("size animation")
reset()
local alphaID = dgsAlphaTo(anim, 0.5, "Linear", 50)
Sim.step(6) report("alpha animation")
reset()

-- 12) Window close: whether cancel can stop it
local win2 = dgsCreateWindow(450, 300, 200, 150, "close", false)
Sim.step(2) reset()
local keep = function() cancelEvent() end
addEventHandler("onDgsWindowClose", win2, keep)
dgsCloseWindow(win2) Sim.step(1)
note("window kept when close cancelled", tostring(isElement(win2)))
removeEventHandler("onDgsWindowClose", win2, keep)
report("window close cancelled")
reset()
dgsCloseWindow(win2) Sim.step(1)
note("window closed", tostring(isElement(win2)))
report("window close")
reset()

-- 13) Destroy
destroyElement(lab2) Sim.step(1) report("destroy")
reset()
note("errors", Sim.errors or 0, "animation ids", animID, sizeID, alphaID)

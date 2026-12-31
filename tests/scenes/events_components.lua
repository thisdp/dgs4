-- Component events: checkbox/radio/switch/progress/selector/combo/edit/tab/menu/grid.
-- Mouse, keyboard and function-call triggers are all covered; cancelled events are listed separately in the report.
showCursor(true)
local WATCH = {
    "onDgsCheckBoxChange", "onDgsRadioButtonChange", "onDgsSwitchButtonStateChange",
    "onDgsProgressBarChange", "onDgsSelectorSelect", "onDgsComboBoxSelect",
    "onDgsComboBoxStateChange", "onDgsEditPreSwitch", "onDgsEditSwitched", "onDgsEditAccepted",
    "onDgsTabSelect", "onDgsTabPanelTabSelect", "onDgsMenuSelect", "onDgsMenuHover",
    "onDgsGridListSelect", "onDgsGridListHover", "onDgsGridListItemDoubleClick",
}
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
local names = {}
local function named(e, n) if isElement(e) then names[e] = n end return e end
local function nameOf(v)
    if isElement(v) then return names[v] or tostring(dgsGetType(v) or getElementType(v)) end
    if type(v) == "table" and v.dt and v.dt.element then return names[v.dt.element] or "instance" end
    return type(v)
end
local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. nameOf(v) .. ">"
    elseif t == "table" then return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...) parts[i] = type(v) .. ":" .. value(v) end
    return "src=" .. nameOf(src) .. " args=" .. table.concat(parts, ",")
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

local cb = named(dgsCreateCheckBox(50, 40, 160, 24, "cb", false), "cb")
local r1 = named(dgsCreateRadioButton(50, 70, 160, 24, "r1", false), "r1")
local r2 = named(dgsCreateRadioButton(50, 96, 160, 24, "r2", false), "r2")
local sw = named(dgsCreateSwitchButton(50, 125, 80, 30, "on", "off", false, false), "sw")
local pb = named(dgsCreateProgressBar(50, 165, 160, 20, false), "pb")
local sel = named(dgsCreateSelector(50, 195, 160, 28, false), "sel")
for _, text in ipairs({ "A", "B", "C" }) do dgsSelectorAddItem(sel, text) end
local combo = named(dgsCreateComboBox(50, 235, 160, 28, "combo", false), "combo")
for _, text in ipairs({ "a", "b", "c", "d", "e" }) do dgsComboBoxAddItem(combo, text) end
local e1 = named(dgsCreateEdit(550, 40, 160, 28, "one", false), "e1")
local e2 = named(dgsCreateEdit(550, 72, 160, 28, "two", false), "e2")
local tabs = named(dgsCreateTabPanel(250, 40, 250, 160, false), "tabs")
local t1 = named(dgsCreateTab("First", tabs), "t1")
local t2 = named(dgsCreateTab("Second", tabs), "t2")
local grid = named(dgsCreateGridList(50, 280, 300, 180, false), "grid")
dgsGridListAddColumn(grid, "Name", 0.8)
for i = 1, 20 do dgsGridListAddRow(grid, "row " .. i) end
Sim.step(5)
reset()

-- 1) CheckBox: mouse click, function set, cancel
Sim.click(130, 52) Sim.step(2)
note("checkbox click state", tostring(dgsCheckBoxGetSelected(cb)))
report("checkbox click")
reset()
dgsCheckBoxSetSelected(cb, false) Sim.step(1)
note("checkbox set state", tostring(dgsCheckBoxGetSelected(cb)))
report("checkbox set")
reset()
local cancel = function() cancelEvent() end
addEventHandler("onDgsCheckBoxChange", cb, cancel, false, "high")
dgsCheckBoxSetSelected(cb, true) Sim.step(1)
note("checkbox state after cancelled change", tostring(dgsCheckBoxGetSelected(cb)))
report("checkbox cancel")
removeEventHandler("onDgsCheckBoxChange", cb, cancel)

-- 2) RadioButton、SwitchButton、ProgressBar
reset()
dgsRadioButtonSetSelected(r1, true) Sim.step(1)
note("radio states", tostring(dgsRadioButtonGetSelected(r1)), tostring(dgsRadioButtonGetSelected(r2)))
report("radio select r1")
reset()
dgsRadioButtonSetSelected(r2, true) Sim.step(1)
note("radio states", tostring(dgsRadioButtonGetSelected(r1)), tostring(dgsRadioButtonGetSelected(r2)))
report("radio select r2")
reset()
Sim.click(90, 140) Sim.step(2)
note("switch click state", tostring(dgsSwitchButtonGetState(sw)))
report("switch click")
reset()
dgsSwitchButtonSetState(sw, false) Sim.step(1)
note("switch set state", tostring(dgsSwitchButtonGetState(sw)))
report("switch set")
reset()
dgsProgressBarSetProgress(pb, 25) Sim.step(1)
note("progress 25", dgsProgressBarGetProgress(pb))
report("progress 25")
reset()
dgsProgressBarSetProgress(pb, 75) Sim.step(1)
note("progress 75", dgsProgressBarGetProgress(pb))
report("progress 75")
reset()

-- 3) Selector: click the right arrow with the mouse, function set (let the mouse rest on the arrow for two frames first; DGS3 updates arrow state during rendering)
Sim.move(200, 209) Sim.step(2)
reset()
Sim.click(200, 209) Sim.step(2)
note("selector click selected", dgsSelectorGetSelectedItem(sel))
report("selector click")
reset()
dgsSelectorSetSelectedItem(sel, 1) Sim.step(1)
note("selector set selected", dgsSelectorGetSelectedItem(sel))
report("selector set")
reset()

-- 4) ComboBox: function select, function toggle, cancel, mouse toggle
dgsComboBoxSetSelectedItem(combo, 2) Sim.step(1)
note("combo selected 2", dgsComboBoxGetSelectedItem(combo))
report("combo select 2")
reset()
dgsComboBoxSetSelectedItem(combo, -1) Sim.step(1)
note("combo selected -1", dgsComboBoxGetSelectedItem(combo))
report("combo select -1")
reset()
dgsComboBoxSetSelectedItem(combo, 3) Sim.step(1)
note("combo selected 3", dgsComboBoxGetSelectedItem(combo))
report("combo select 3")
reset()
dgsComboBoxSetState(combo, true) Sim.step(2)
note("combo open state", tostring(dgsComboBoxGetState(combo)))
report("combo open")
reset()
dgsComboBoxSetState(combo, false) Sim.step(2)
note("combo close state", tostring(dgsComboBoxGetState(combo)))
report("combo close")
reset()
addEventHandler("onDgsComboBoxStateChange", combo, cancel, false, "high")
dgsComboBoxSetState(combo, true) Sim.step(2)
note("combo state after cancelled open", tostring(dgsComboBoxGetState(combo)))
report("combo open cancelled")
removeEventHandler("onDgsComboBoxStateChange", combo, cancel)
if dgsComboBoxGetState(combo) then dgsComboBoxSetState(combo, false) Sim.step(2) end
reset()
Sim.click(90, 249) Sim.step(3)
note("combo mouse open state", tostring(dgsComboBoxGetState(combo)))
report("combo mouse open")
reset()
Sim.click(800, 550) Sim.step(3)
note("combo mouse close state", tostring(dgsComboBoxGetState(combo)))
report("combo mouse close")
reset()

-- 5) Edit: enter, Tab switch, cancel switch
Sim.click(600, 54) Sim.step(2)
reset()
Sim.press("enter") Sim.step(2)
report("edit accepted")
reset()
Sim.press("tab") Sim.step(2)
note("focus after tab e1/e2", tostring(dgsGetFocusedGUI() == e1), tostring(dgsGetFocusedGUI() == e2))
report("edit tab")
reset()
Sim.press("shift+tab") Sim.step(2)
note("focus after shift tab e1/e2", tostring(dgsGetFocusedGUI() == e1), tostring(dgsGetFocusedGUI() == e2))
report("edit shift tab")
reset()
addEventHandler("onDgsEditPreSwitch", e1, cancel, false, "high")
Sim.press("tab") Sim.step(2)
note("focus after cancelled tab e1/e2", tostring(dgsGetFocusedGUI() == e1), tostring(dgsGetFocusedGUI() == e2))
report("edit tab cancelled")
removeEventHandler("onDgsEditPreSwitch", e1, cancel)
Sim.click(800, 550) Sim.step(2)
reset()

-- 6) Tab: function select, mouse click on the tab
dgsSetSelectedTab(tabs, t2) Sim.step(2)
report("tab function select 2")
reset()
dgsSetSelectedTab(tabs, t1) Sim.step(2)
report("tab function select 1")
reset()
dgsSetSelectedTab(tabs, t2) Sim.step(2)
reset()
Sim.click(270, 48) Sim.step(2)
report("tab click first")
reset()

-- 7) GridList: hover, click, function select, double click
Sim.move(150, 322) Sim.step(2)
report("grid hover")
reset()
Sim.click(150, 322) Sim.step(2)
note("grid click selected", dgsGridListGetSelectedItem(grid))
report("grid click")
reset()
dgsGridListSetSelectedItem(grid, 3, 1) Sim.step(2)
note("grid function selected", dgsGridListGetSelectedItem(grid))
report("grid function select")
reset()
Sim.step(20)
Sim.click(150, 352) Sim.step(1) Sim.click(150, 352) Sim.step(2)
note("grid double selected", dgsGridListGetSelectedItem(grid))
report("grid double click")
reset()

-- 8) Menu: hover and click after showing (build the menu last so a hidden menu does not block earlier clicks)
local menu = named(dgsCreateMenu(200, 200, 200, 400, false), "menu")
dgsMenuAddItem(menu, "One", "one") dgsMenuAddItem(menu, "Two", "two")
Sim.step(2) reset()
dgsMenuShow(menu, 600, 100) Sim.step(2)
reset()
Sim.move(650, 114) Sim.step(2)
report("menu hover")
reset()
Sim.click(650, 114) Sim.step(2)
report("menu select")
dgsMenuHide(menu) Sim.step(2)
note("errors", Sim.errors or 0)

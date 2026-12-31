-- Event order and values that scripts written for DGS 3 rely on; both versions must print the same, except the two "cancelled" lines (DGS 3 ignores the cancel)
showCursor(true)
local log = {}
local function flush(name) note(name, table.concat(log, " ")) log = {} end
local function watch(event, element, name, value) addEventHandler(event, element, function(...) log[#log + 1] = name .. (value and "=" .. tostring(value(...)) or "") end, false) end
local function bars(name, element, get) if type(get[1]) == "table" then get = get[1] end for i, bar in ipairs(get) do if isElement(bar) then watch("onDgsElementScroll", bar, name .. "Bar" .. i) end end watch("onDgsElementScroll", element, name) end

local combo = dgsCreateComboBox(20, 20, 150, 30, "combo", false) for i = 1, 30 do dgsComboBoxAddItem(combo, "item " .. i) end
bars("combo", combo, { dgsComboBoxGetScrollBar(combo) })
watch("onDgsComboBoxStateChange", combo, "comboState", function() return dgsComboBoxGetState(combo) end)
dgsComboBoxSetState(combo, true) Sim.step(3) flush("combo open")
dgsComboBoxSetScrollPosition(combo, 40) Sim.step(3) flush("combo scroll")
local grid = dgsCreateGridList(200, 20, 200, 150, false) dgsGridListAddColumn(grid, "a", 0.9) for i = 1, 40 do dgsGridListAddRow(grid, nil, "row " .. i) end Sim.step(3)
bars("grid", grid, { dgsGridListGetScrollBar(grid) }) dgsGridListSetScrollPosition(grid, 50) Sim.step(3) flush("grid scroll")
local pane = dgsCreateScrollPane(420, 20, 200, 150, false) dgsCreateButton(0, 0, 100, 600, "tall", false, pane) Sim.step(3)
bars("pane", pane, { dgsScrollPaneGetScrollBar(pane) }) dgsScrollPaneSetVerticalScrollPosition(pane, 50) Sim.step(3) flush("pane scroll")
local memo = dgsCreateMemo(640, 20, 200, 100, ("line\n"):rep(40), false) Sim.step(3)
bars("memo", memo, { dgsMemoGetScrollBar(memo) }) dgsMemoSetVerticalScrollPosition(memo, 50) Sim.step(3) flush("memo scroll")

local box = dgsCreateCheckBox(20, 200, 150, 20, "check", false, false)
watch("onDgsCheckBoxChange", box, "check", function() return dgsCheckBoxGetSelected(box) end)
dgsCheckBoxSetSelected(box, true) flush("check set") Sim.click(28, 210) Sim.step(2) flush("check click")
local function cancel() cancelEvent() end
addEventHandler("onDgsCheckBoxChange", box, cancel, false) dgsCheckBoxSetSelected(box, true) note("check cancelled", dgsCheckBoxGetSelected(box)) removeEventHandler("onDgsCheckBoxChange", box, cancel)
addEventHandler("onDgsComboBoxStateChange", combo, cancel, false) dgsComboBoxSetState(combo, not dgsComboBoxGetState(combo)) note("combo cancelled", dgsComboBoxGetState(combo)) log = {}

local win = dgsCreateWindow(20, 250, 300, 200, "window", false) Sim.step(3)
addEventHandler("onDgsPositionChange", win, function() log[#log + 1] = source == win and "window" or dgsGetType(source) end)
dgsSetSize(win, 400, 250, false) Sim.step(3) flush("window resize moves")
-- onDgsGridListSelect: what was selected before is a table, as several items may be selected
local function text(value)
    if type(value) ~= "table" then return tostring(value) end
    local parts = {} for key, item in pairs(value) do parts[#parts + 1] = tostring(key) .. "=" .. text(item) end table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end
for _, multiple in ipairs({ false, true }) do
    for mode = 1, 3 do
        local list = dgsCreateGridList(450, 250, 200, 150, false) dgsGridListAddColumn(list, "a", 0.4) dgsGridListAddColumn(list, "b", 0.4)
        for i = 1, 5 do dgsGridListAddRow(list, nil, "a" .. i, "b" .. i) end
        dgsGridListSetSelectionMode(list, mode) dgsGridListSetMultiSelectionEnabled(list, multiple)
        addEventHandler("onDgsGridListSelect", list, function(...) local got = {} for i = 1, select("#", ...) do got[i] = text((select(i, ...))) end log[#log + 1] = table.concat(got, ",") end, false)
        dgsGridListSetSelectedItem(list, 2, 1) dgsGridListSetSelectedItem(list, 3, 2) dgsGridListSetSelectedItem(list, 4, 1) flush("select, mode " .. mode .. (multiple and " multiple" or ""))
        destroyElement(list) Sim.step(1)
    end
end
note("sim errors", Sim.errors or 0)

-- Hidden controls: give up focus and no longer receive the wheel; when the mouse does not move, a newly appeared grid must immediately know which row the mouse is on
showCursor(true)
local log = {}
for _, name in ipairs({ "onDgsFocus", "onDgsBlur", "onDgsSelectorSelect", "onDgsTextChange" }) do
    addEventHandler(name, root, function() log[#log + 1] = name .. ":" .. dgsGetType(source) end)
end
local function flush(what) note(what, table.concat(log, " ")) log = {} end

local box = dgsCreateCheckBox(20, 20, 200, 30, "box", false, false)
Sim.step(2) Sim.click(40, 35) log = {}
dgsSetVisible(box, false)
flush("hide checkbox") note("focused", dgsGetFocusedGUI() or false)

local edit = dgsCreateEdit(20, 60, 200, 30, "abc", false)
Sim.step(2) Sim.click(40, 75) log = {}
dgsSetVisible(edit, false)
flush("hide edit") note("focused", dgsGetFocusedGUI() or false)
Sim.type("x") Sim.step(1)
note("text", dgsGetText(edit))

local pick = dgsCreateSelector(20, 100, 200, 30, false)
for i = 1, 4 do dgsSelectorAddItem(pick, "item" .. i) end
Sim.step(2) Sim.click(120, 115) log = {}
dgsSetVisible(pick, false)
Sim.step(1)
Sim.wheel(false, 2)
flush("wheel on hidden") note("selected", dgsSelectorGetSelectedItem(pick))

Sim.move(300, 260) Sim.step(2)
local list = dgsCreateGridList(250, 200, 250, 200, false)
dgsGridListAddColumn(list, "A", 0.5)
for i = 1, 6 do dgsGridListAddRow(list, nil, "row " .. i) end
Sim.step(3)
note("hover", dgsGridListGetPreselectedItem(list))
shot("hover")

local label = dgsCreateLabel(20, 200, 100, 30, "c", false)
dgsLabelSetColor(label, 10, 20, 30, 40)
note("color", dgsLabelGetColor(label)) note("whole", dgsLabelGetColor(label, true) == tocolor(10, 20, 30, 40))

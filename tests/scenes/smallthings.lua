-- sim-viewport: 640 360
-- A few small things found by random comparison
showCursor(true) Sim.move(20, 340) Sim.step(2)

-- A small window set in code is not stretched to 60, and proportionally placed controls inside do not misalign
local win = dgsCreateWindow(20, 20, 122, 46, "t", false)
local inner = dgsCreateButton(0.05, 0.25, 0.3, 0.45, "a", true, win)
Sim.step(2)
note("window", dgsGetSize(win, false)) note("inner", dgsGetPosition(inner, false, true)) note("size", dgsGetSize(inner, false))

-- Destroy the control under the mouse that has focus: lose focus first, then leave the mouse, then destroy
local box = dgsCreateCheckBox(200, 20, 100, 30, "box", false, false)
Sim.step(2) Sim.move(210, 35) Sim.step(2) Sim.click(210, 35)
for _, name in ipairs({ "onDgsBlur", "onDgsMouseLeave", "onDgsDestroy" }) do addEventHandler(name, box, function() note(eventName) end) end
destroyElement(box)
Sim.step(2)

-- Table: with nothing selected, the up key selects the first row; moving the mouse onto it before layout after adding columns must not error
Sim.move(20, 340) Sim.step(2)
local list = dgsCreateGridList(320, 20, 200, 150, false)
Sim.step(2)
dgsGridListAddColumn(list, "A", 0.4) dgsGridListAddColumn(list, "B", 0.5)
for i = 1, 4 do dgsGridListAddRow(list, nil, "row " .. i, i) end
Sim.move(420, 80) Sim.step(3)
note("hover", dgsGridListGetPreselectedItem(list))
dgsFocus(list) Sim.press("arrow_u") note("up", dgsGridListGetSelectedItem(list))
Sim.press("arrow_d") note("down", dgsGridListGetSelectedItem(list))
Sim.press("arrow_u") Sim.press("arrow_u") note("up twice", dgsGridListGetSelectedItem(list))

-- The legacy interface's scrollbar does not darken when disabled
local bar = dgsCreateScrollBar(560, 20, 20, 150, false, false)
dgsSetEnabled(bar, false)
-- After a control changes parent, hiding the new parent must still hand over focus
local pane = dgsCreateScrollPane(20, 200, 200, 100, false)
local label = dgsCreateLabel(30, 210, 100, 20, "label", false)
Sim.step(2) Sim.click(40, 215) dgsSetParent(label, pane)
addEventHandler("onDgsBlur", label, function() note("label blur") end)
dgsSetVisible(pane, false)
note("focused", dgsGetFocusedGUI() or false)
Sim.step(2)
shot("end")

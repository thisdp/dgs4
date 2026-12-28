-- ComboBox: expand, collapse, select, scroll, editable, images, color codes, sorting
showCursor(true)
for _, e in ipairs({ "onDgsComboBoxSelect", "onDgsComboBoxStateChange", "onDgsElementScroll" }) do
    addEventHandler(e, root, function(a, b, c) note(e, dgsGetType(source), tostring(a):find("element") and "bar" or a, b, c) end)
end
local combo = dgsCreateComboBox(60, 60, 220, 30, "请选择 Pick", false)
for i = 1, 14 do dgsComboBoxAddItem(combo, "Item " .. i .. (i % 3 == 0 and " #FF0000red" or "")) end
note("count", dgsComboBoxGetItemCount(combo), dgsComboBoxGetSelectedItem(combo), dgsComboBoxGetText(combo), dgsComboBoxGetCaptionText(combo))
note("defaults", dgsGetProperty(combo, "itemHeight"), dgsGetProperty(combo, "scrollBarThick"), dgsGetProperty(combo, "autoHideAfterSelected"), dgsComboBoxGetState(combo), dgsGetProperty(combo, "listState"))
note("height", dgsComboBoxGetBoxHeight(combo, false), dgsComboBoxGetBoxHeight(combo, true))
local under = dgsCreateButton(60, 95, 220, 30, "under", false)
local small = dgsCreateComboBox(320, 60, 160, 40, "Small", false, nil, 26, tocolor(255, 220, 0), 1.2, 1.2, nil, nil, nil, tocolor(40, 80, 40), tocolor(60, 120, 60), tocolor(80, 160, 80))
for _, text in ipairs({ "b", "10", "a", "9" }) do dgsComboBoxAddItem(small, text) end
Sim.step(2) shot("plain")

Sim.move(100, 75) Sim.step(1) shot("hover")
Sim.click(100, 75) Sim.step(30) note("open", dgsComboBoxGetState(combo)) shot("open")
Sim.move(120, 135) Sim.step(1) shot("hoveritem")
Sim.wheel(false, 2) Sim.step(60) note("pos", dgsComboBoxGetScrollPosition(combo)) shot("scrolled")
Sim.click(120, 135) Sim.step(30) note("picked", dgsComboBoxGetSelectedItem(combo), dgsComboBoxGetText(combo), dgsComboBoxGetState(combo)) shot("picked")
Sim.click(270, 75) Sim.step(30) Sim.click(700, 500) Sim.step(30) note("blur", dgsComboBoxGetState(combo))

dgsComboBoxSetScrollPosition(combo, 100) dgsComboBoxSetState(combo, true) Sim.step(60) shot("bottom") dgsComboBoxSetState(combo, false) Sim.step(30)
Sim.click(340, 80) Sim.step(30) shot("small")
dgsSetProperty(small, "autoHideAfterSelected", false) Sim.move(340, 115) Sim.step(1) Sim.click(340, 115) Sim.step(5) note("stay", dgsComboBoxGetState(small), dgsComboBoxGetSelectedItem(small)) shot("stay")
dgsComboBoxSetSelectedItem(small, 2) note("two", dgsComboBoxGetSelectedItem(small)) dgsComboBoxSetSelectedItem(small, -1) note("none", dgsComboBoxGetSelectedItem(small), dgsComboBoxGetText(small))
for _, method in ipairs({ "greaterUpper", "numGreaterUpperNumFirst", "numGreaterLowerStrFirst" }) do
    dgsComboBoxSetSortFunction(small, method) dgsComboBoxSort(small)
    note(method, dgsComboBoxGetItemText(small, 1), dgsComboBoxGetItemText(small, 2), dgsComboBoxGetItemText(small, 3), dgsComboBoxGetItemText(small, 4))
end
dgsComboBoxSetItemData(small, 1, "one") dgsComboBoxSetItemData(small, 1, "key", 5) note("data", dgsComboBoxGetItemData(small, 1), dgsComboBoxGetItemData(small, 1, "key"))
dgsComboBoxSetItemColor(small, 1, tocolor(255, 0, 0)) note("color", dgsComboBoxGetItemColor(small, 1))
dgsComboBoxSetItemBackGroundColor(small, 2, tocolor(0, 0, 120), tocolor(0, 0, 180), tocolor(0, 0, 250))
note("bg", dgsComboBoxGetItemBackGroundColor(small, 2))
local image = dxCreateTexture(8, 8)
dgsComboBoxSetItemImage(small, 3, image, tocolor(0, 255, 0), 100, 3, 20, 20) note("image", select(2, dgsComboBoxGetItemImage(small, 3)))
Sim.step(5) shot("styled")
dgsComboBoxRemoveItemImage(small, 3) dgsComboBoxRemoveItem(small, 1) note("removed", dgsComboBoxGetItemCount(small), dgsComboBoxGetItemText(small, 1)) Sim.step(3) shot("removed")
dgsComboBoxSetViewCount(small, 2) note("view", dgsComboBoxGetViewCount(small), dgsComboBoxGetBoxHeight(small, false)) Sim.step(3) shot("view2")
dgsComboBoxSetScrollBarState(small, false) Sim.step(3) shot("nobar") dgsComboBoxSetState(small, false)
dgsComboBoxClear(small) note("cleared", dgsComboBoxGetItemCount(small), dgsComboBoxGetSelectedItem(small))

local cancel = function() cancelEvent() end addEventHandler("onDgsComboBoxStateChange", combo, cancel)
note("cancel", dgsComboBoxGetState(combo)) removeEventHandler("onDgsComboBoxStateChange", combo, cancel)
dgsComboBoxSetEditEnabled(combo, true) note("edit", dgsComboBoxGetEditEnabled(combo)) Sim.step(3) shot("edit")
Sim.click(270, 75) Sim.step(30) Sim.move(120, 115) Sim.step(1) Sim.click(120, 115) Sim.step(30) note("text", dgsComboBoxGetText(combo)) shot("edited")
dgsComboBoxSetEditEnabled(combo, false) dgsSetProperty(combo, "textBox", false) dgsSetSize(combo, 60, 40, false) Sim.step(3) shot("button")
dgsSetVisible(combo, false) dgsSetEnabled(small, false) Sim.step(3) shot("disabled")
note("destroy", destroyElement(combo), destroyElement(small)) Sim.step(2)

-- Lines and hit areas: polylines, relative coordinates, changing color and thickness; circles and custom shapes, used as shapes for other elements
showCursor(true)
local line = dgsCreateLine(100, 100, 300, 200, false, nil, 2, tocolor(255, 200, 0))
note("add", dgsLineAddItem(line, 0, 0, 0.5, 1, nil, nil, true), dgsLineAddItem(line, nil, nil, 1, 0, 6, tocolor(255, 0, 0), true), dgsLineAddItem(line, 10, 10, 200, 30))
note("pos", dgsLineGetItemPosition(line, 1)) note("width", dgsLineGetItemWidth(line, 1), dgsLineGetItemWidth(line, 2)) note("color", dgsLineGetItemColor(line, 1), dgsLineGetItemColor(line, 2))
local child = dgsCreateLine(0.5, 0.5, 0.5, 0.5, true, line) dgsLineAddItem(child, nil, nil, 1, 1, nil, nil, true) dgsSetAlpha(line, 0.8)
Sim.step(2) shot("lines")
dgsLineSetItemPosition(line, 3, 0, 1, 1, 1, true) dgsLineSetItemWidth(line, 3, 10) dgsLineSetItemColor(line, 3, tocolor(0, 255, 0)) note("removed", dgsLineRemoveItem(line, 1)) dgsSetProperty(line, "lineWidth", 4) dgsSetProperty(line, "color", tocolor(0, 200, 255))
Sim.step(2) shot("changed")
note("range", pcall(dgsLineGetItemColor, line, 9) and "ok" or "error")

local area = dgsCreateDetectArea(500, 100, 200, 200, false) dgsDetectAreaSetFunction(area, "circle")
local corner = dgsCreateDetectArea(800, 100, 200, 100, false) dgsDetectAreaSetFunction(corner, "return mxRlt+myRlt<1")
local shape = dgsCreateDetectArea() dgsDetectAreaSetFunction(shape, "circle")
local button = dgsCreateButton(500, 400, 200, 200, "round", false) note("none", dgsGetDetectArea(button)) dgsApplyDetectArea(button, shape) note("same", dgsGetDetectArea(button) == shape)
local names = { [area] = "area", [corner] = "corner", [button] = "button", [shape] = "shape" }
for _, e in ipairs({ area, corner, button, shape }) do addEventHandler("onDgsMouseClickDown", e, function() note("click", names[source]) end, false) end
Sim.step(2)
for _, p in ipairs({ { 600, 200 }, { 505, 105 }, { 820, 120 }, { 990, 190 }, { 600, 500 }, { 505, 405 } }) do Sim.move(p[1], p[2]) Sim.step(2) note("at", p[1], p[2], names[dgsGetMouseEnterGUI()] or false) Sim.click(p[1], p[2]) Sim.step(1) end
shot("areas") note("debug", dgsDetectAreaGetDebugModeEnabled(area)) dgsRemoveDetectArea(button) Sim.step(2) note("square", names[dgsGetMouseEnterGUI()] or false)
if version == "dgs4" then dgsDetectAreaSetDebugModeEnabled(area, true) dgsDetectAreaSetDebugModeEnabled(corner, true) dgsApplyDetectArea(button, shape) dgsDetectAreaSetDebugModeEnabled(shape, true, 160) Sim.move(600, 200) Sim.step(2) shot("debug") end

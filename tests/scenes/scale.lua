-- Scale pane: scrollbars, zoom in/out, clicking buttons inside, background, scrolling and middle-button dragging
showCursor(true)
local pane = dgsCreateScalePane(100, 80, 400, 300, false, nil, 800, 600)
dgsSetProperty(pane, "bgColor", tocolor(40, 60, 90))
local names, clicks = {}, {}
for i = 0, 3 do for j = 0, 3 do
    local b = dgsCreateButton(20 + i * 200, 20 + j * 150, 160, 60, "B" .. i .. j, false, pane) names[b] = "B" .. i .. j
    addEventHandler("onDgsMouseClickDown", b, function() clicks[#clicks + 1] = names[source] end, false)
end end
local label = dgsCreateLabel(20, 100, 400, 30, "Label 文字 in the pane", false, pane)
local rel = dgsCreateImage(0.5, 0.5, 0.25, 0.1, nil, true, pane, tocolor(255, 160, 0))
local bars = dgsScalePaneGetScrollBar(pane)
local function at(x, y) Sim.move(x, y) Sim.step(3) Sim.click(x, y) Sim.step(2) note("click", x, y, table.concat(clicks, " ")) clicks = {} end
Sim.step(5) shot("start") at(150, 110) at(450, 120) note("bars", dgsGetVisible(bars[1]), dgsGetVisible(bars[2])) note("rel", dgsGetPosition(rel, false), dgsGetSize(rel, false))
dgsScalePaneSetScrollPosition(pane, 100, 50) Sim.step(60) shot("scrolled") note("scroll", dgsScalePaneGetScrollPosition(pane)) at(200, 250) at(470, 300)
note("offset", ("%.1f %.1f"):format(dgsGetProperty(pane, "horizontalMoveOffset"), dgsGetProperty(pane, "verticalMoveOffset")))
dgsScalePaneSetScrollPosition(pane, 0, 0) Sim.step(60)
for _, s in ipairs({ 2, 0.5, 0.25, 1.5 }) do dgsSetProperty(pane, "scale", { s, s }) Sim.step(40) Sim.move(5, 5) Sim.step(2) shot("scale" .. s * 100) at(100 + 60 * s, 80 + 40 * s) at(100 + 260 * s, 80 + 180 * s) note("bars", dgsGetVisible(bars[1]), dgsGetVisible(bars[2])) end
dgsSetProperty(pane, "scale", { 1, 1 }) dgsScalePaneSetScrollBarState(pane, false, true) Sim.step(40) Sim.move(5, 5) Sim.step(2) shot("nobar") note("state", dgsScalePaneGetScrollBarState(pane))
dgsScalePaneSetScrollBarState(pane, nil, nil) Sim.step(5) Sim.move(300, 200) Sim.step(2) Sim.wheel(false) Sim.step(60) note("wheel", ("%.2f %.2f"):format(dgsScalePaneGetScrollPosition(pane)))
local free = dgsCreateScalePane(560, 80, 300, 200, false) dgsCreateButton(200, 150, 200, 100, "cut", false, free) dgsSetProperty(free, "bgColor", tocolor(90, 40, 40, 128)) Sim.step(5) shot("default")
if version == "dgs4" then
    -- Newly correct in this version: the point under the mouse stays put, middle-button dragging, canvas larger than the screen, scroll panes and scale panes nested inside
    dgsScalePaneSetScrollPosition(pane, 0, 0) Sim.step(20) Sim.move(200, 140) Sim.step(2) Sim.keys = Sim.keys or {} local function keyDown(k) Sim.keys[k] = true Sim.trigger("onClientKey", root, k, true) end local function keyUp(k) Sim.keys[k] = nil Sim.trigger("onClientKey", root, k, false) end keyDown("lalt") for i = 1, 3 do Sim.wheel(true) Sim.step(3) end keyUp("lalt")
    note("zoom", dgsGetProperty(pane, "scale")[1], ("%.1f %.1f"):format(dgsScalePaneGetViewOffset(pane))) shot("zoom") at(200, 140)
    dgsSetProperty(pane, "scale", { 1, 1 }) dgsScalePaneSetScrollPosition(pane, 0, 0) Sim.step(5)
    Sim.move(300, 200) keyDown("mouse3") Sim.mouse("middle", "down") Sim.step(2) Sim.move(200, 150) Sim.step(3) note("pan", ("%.1f %.1f"):format(dgsScalePaneGetViewOffset(pane))) keyUp("mouse3") Sim.mouse("middle", "up") Sim.step(2)
    local big = dgsCreateScalePane(100, 420, 760, 280, false, nil, 3000, 2000) dgsSetProperty(big, "scale", { 0.5, 0.5 })
    local list = dgsCreateScrollPane(2100, 100, 300, 300, false, big) for i = 1, 12 do dgsCreateButton(5, (i - 1) * 50, 250, 44, "Row " .. i, false, list) end
    local inner = dgsCreateScalePane(1700, 100, 300, 300, false, big, 200, 200) dgsSetProperty(inner, "scale", { 2, 2 }) dgsSetProperty(inner, "bgColor", tocolor(0, 90, 60))
    local deep = dgsCreateButton(20, 20, 100, 30, "Deep", false, inner) addEventHandler("onDgsMouseClickDown", deep, function() clicks[#clicks + 1] = "deep" end, false)
    dgsScalePaneSetScrollPosition(big, 0, 60) Sim.step(20) shot("nested")
    local x, y = dgsGetPosition(deep, false, true) note("deep at", ("%.1f %.1f"):format(x, y)) at(x + 20, y + 10)
    dgsSetPosition(big, 120, 400, false) Sim.step(3) local x2, y2 = dgsGetPosition(deep, false, true) note("moved", ("%.1f %.1f"):format(x2 - x, y2 - y)) shot("moved")
    dgsSetAlpha(big, 0.4) Sim.step(3) shot("faded") dgsSetText(deep, "New") Sim.step(3) shot("changed")
end

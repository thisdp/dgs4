-- Selector switching: arrow tristate, wheel, looping, vertical layout, images, color codes
showCursor(true)
addEventHandler("onDgsSelectorSelect", root, function(...) note("select", ...) end)
local a = dgsCreateSelector(60, 60, 200, 30, false) note("empty", dgsSelectorGetSelectedItem(a)) Sim.step(1) shot("empty")
for _, text in ipairs({ "Low", "Medium", "High", "Ultra" }) do dgsSelectorAddItem(a, text) end
note("first", dgsSelectorGetSelectedItem(a), dgsSelectorGetItemText(a, 1))
local b = dgsCreateSelector(300, 60, 200, 40, false, nil, tocolor(255, 200, 0), 1.5, 1.5, 1, 1, tocolor(0, 0, 0))
for i = 1, 40 do dgsSelectorAddItem(b, "No. " .. i) end
local c = dgsCreateSelector(560, 60, 80, 160, false) dgsSetProperty(c, "isHorizontal", false) dgsSetProperty(c, "circularNavigation", true)
dgsSetProperty(c, "selectorImageColorLeft", { tocolor(80, 0, 0), tocolor(120, 0, 0), tocolor(160, 0, 0) }) dgsSetProperty(c, "selectorImageColorRight", { tocolor(0, 80, 0), tocolor(0, 120, 0), tocolor(0, 160, 0) })
local white = dxCreateTexture(4, 4) dgsSetProperty(c, "selectorImageLeft", { white, white, white }) dgsSetProperty(c, "selectorImageRight", { white, white, white })
for _, text in ipairs({ "A", "B", "C" }) do dgsSelectorAddItem(c, text) end
Sim.step(2) shot("plain")
Sim.move(75, 75) Sim.step(1) shot("hoverleft") Sim.move(250, 75) Sim.step(1) shot("hoverright") Sim.move(150, 75) Sim.step(1) shot("hoveritem")
Sim.move(250, 75) Sim.step(1) Sim.click(250, 75) Sim.step(2) note("next", dgsSelectorGetSelectedItem(a)) Sim.click(250, 75) Sim.step(2) shot("clicked")
Sim.move(75, 75) Sim.step(1) Sim.click(75, 75) Sim.step(2) note("back", dgsSelectorGetSelectedItem(a))
Sim.move(150, 75) Sim.step(1) Sim.click(150, 75) Sim.step(1) note("middle", dgsSelectorGetSelectedItem(a))
Sim.wheel(false, 5) Sim.step(1) note("wheel", dgsSelectorGetSelectedItem(a)) Sim.wheel(true, 1) Sim.step(1) note("wheelup", dgsSelectorGetSelectedItem(a))
dgsSetProperty(a, "isReversed", true) Sim.move(75, 75) Sim.step(1) shot("reversed") Sim.click(75, 75) Sim.step(2) note("reversed", dgsSelectorGetSelectedItem(a))
Sim.move(600, 65) Sim.step(1) Sim.click(600, 65) Sim.step(2) note("circle", dgsSelectorGetSelectedItem(c)) shot("vertical")
dgsSelectorSetItemColor(b, 1, tocolor(255, 0, 0)) dgsSelectorSetItemTextSize(b, 1, 2, 2) dgsSelectorSetItemAlignment(b, 1, "left", "top") dgsSelectorSetItemImage(b, 1, white, tocolor(0, 0, 255), 90, 5, 20, 20)
note("item", dgsSelectorGetItemColor(b, 1)) note("size", dgsSelectorGetItemTextSize(b, 1)) note("align", dgsSelectorGetItemAlignment(b, 1)) note("image", select(2, dgsSelectorGetItemImage(b, 1)))
dgsSelectorSetItemData(b, 1, "x") dgsSelectorSetItemData(b, 1, "k", 7) note("data", dgsSelectorGetItemData(b, 1), dgsSelectorGetItemData(b, 1, "k")) Sim.step(2) shot("styled")
dgsSelectorSetSelectedItem(b, 40) dgsSelectorRemoveItem(b, 40) note("removed", dgsSelectorGetSelectedItem(b)) dgsSelectorClear(b) note("clear", dgsSelectorGetSelectedItem(b)) Sim.step(2) shot("cleared")

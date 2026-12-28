-- Layout: DGS3's horizontal, vertical (add, remove, priority), and CSS flex, grid
showCursor(true)
local function box(parent, w, h, text, x, y) return dgsCreateButton(x or 0, y or 0, w, h, text, false, parent) end
local function at(e) local x, y = dgsGetPosition(e, false) local w, h = dgsGetSize(e, false) return ("%g %g %g %g"):format(x, y, w, h) end
local row = dgsCreateLayout(50, 50, 400, 100, "horizontal", false)
local a, b, c = box(row, 80, 30, "A"), box(row, 120, 50, "B"), box(row, 60, 40, "C")
note("row", at(a), at(b), at(c)) note("index", dgsLayoutGetItemIndex(row, b)) note("priority", dgsLayoutGetItemSortPriority(b))
local column = dgsCreateLayout(50, 200, 100, 300, "vertical", false)
local d, e, f = box(column, 80, 30, "D"), box(column, 120, 50, "E"), box(column, 60, 40, "F")
note("column", at(d), at(e), at(f))
Sim.step(2) shot("start")
note("set", dgsLayoutSetItemSortPriority(c, 5)) note("moved", at(a), at(b), at(c)) note("first", dgsLayoutGetItemIndex(row, c)) note("removed", dgsLayoutRemoveItem(row, a)) note("left", at(b), at(c))
dgsSetPosition(a, 600, 50, false) destroyElement(e) note("closed", at(d), at(f))
local other = box(nil, 90, 20, "G", 700, 50) dgsLayoutAddItem(column, other) note("added", at(other), dgsGetParent(other) == column)
Sim.step(2) shot("changed")
for _, p in ipairs({ { 70, 60 }, { 60, 240 }, { 65, 275 } }) do Sim.move(p[1], p[2]) Sim.step(2) note("hit", p[1], p[2], dgsGetText(dgsGetMouseEnterGUI() or a)) end
if version ~= "dgs4" then return end
for _, x in ipairs({ row, column, a }) do destroyElement(x) end
local function panel(x, y, w, h, style, props)
	local back = dgsCreateImage(x, y, w, h, nil, false, nil, tocolor(40, 60, 90)) local l = dgsCreateLayout(0, 0, 1, 1, style, true, back)
	for k, v in pairs(props or {}) do dgsSetProperty(l, k, v) end return l
end
-- flex: distribute free space, wrapping, individual alignment, margins, order
local l = panel(20, 20, 400, 80, "row", { gap = 10, padding = 10, alignItems = "center" })
local p, q, r = box(l, 60, 20, "fixed"), box(l, 60, 40, "1"), box(l, 60, 40, "2") dgsSetProperty(q, "flex", 1) dgsSetProperty(r, "flex", "2 1 0") dgsSetProperty(p, "alignSelf", "flex-end") note("flex", at(p), at(q), at(r))
l = panel(20, 120, 400, 150, "row", { gap = { 8, 12 }, flexWrap = "wrap", justifyContent = "space-between", alignItems = "flex-start", alignContent = "center" })
for i = 1, 7 do local w = box(l, 90 + i * 5, 30 + i % 3 * 6, "w" .. i) if i == 7 then dgsSetProperty(w, "order", -1) dgsSetProperty(w, "margin", "4 10") note("wrap", at(w)) end end
l = panel(20, 290, 400, 60, "row", { justifyContent = "space-evenly", alignItems = "stretch" }) for i = 1, 3 do box(l, 50, 20, "e" .. i) end
l = panel(20, 370, 400, 60, "row", {}) for i = 1, 3 do local s = box(l, 200, 20, "s" .. i) dgsSetProperty(s, "flexShrink", i) if i == 3 then dgsSetProperty(s, "minSize", { 120, 0 }) note("shrink", at(s)) end end
l = panel(20, 450, 120, 300, "column", { gap = 6, padding = 8 }) for i, h in ipairs({ "1fr", 40, "2fr" }) do local s = box(l, 50, 20, "c" .. i) dgsSetSize(s, 50, h, false) note("fr", at(s)) end
-- grid: mixed column widths, spanning, auto count
l = panel(450, 20, 500, 260, "grid", { gridTemplateColumns = "100px 1fr 2fr", gap = 10, padding = 10, justifyItems = "stretch", alignItems = "stretch" })
for i = 1, 7 do local g = box(l, 40, 30, "g" .. i) if i == 2 then dgsSetProperty(g, "gridColumn", "2 / 4") elseif i == 4 then dgsSetProperty(g, "gridRow", "span 2") elseif i == 5 then dgsSetProperty(g, "alignSelf", "center") dgsSetProperty(g, "justifySelf", "center") end note("g" .. i, at(g)) end
l = panel(450, 300, 500, 200, "grid", { gridTemplateColumns = "repeat(auto-fill, 80px)", gap = 10, justifyContent = "center", alignContent = "flex-start" }) for i = 1, 8 do box(l, 80, 60, "f" .. i) end
-- Nested, growing with content, custom layout functions
l = panel(450, 520, 500, 120, "row", { gap = 10, alignItems = "flex-start" }) local inner = dgsCreateLayout(0, 0, 100, 50, "vertical", false, l) box(inner, 70, 20, "i1") box(inner, 110, 30, "i2") local tail = box(l, 60, 30, "tail") note("nested", at(inner), at(tail)) box(inner, 150, 20, "i3") note("grown", at(inner), at(tail))
l = panel(20, 770, 300, 200, "function(items, w, h) for i, item in ipairs(items) do local t = i / #items * math.pi * 2 item.x, item.y = w / 2 + math.cos(t) * 70 - item.width / 2, h / 2 + math.sin(t) * 70 - item.height / 2 end end") for i = 1, 6 do box(l, 40, 24, "o" .. i) end
local hidden = panel(350, 770, 300, 60, "row", { hideInvisible = true, gap = 5 }) local h1, h2, h3 = box(hidden, 50, 40, "h1"), box(hidden, 50, 40, "h2"), box(hidden, 50, 40, "h3") dgsSetVisible(h2, false) note("hidden", at(h3)) dgsSetProperty(h1, "ignoreLayout", true) dgsSetPosition(h1, 200, 5, false) note("free", at(h1), at(h3))
Sim.step(2) shot("css") note("get", inspect and "" or "", dgsGetProperty(l, "layoutType"), dgsGetProperty(hidden, "gap")[1], #dgsGetProperty(hidden, "layoutData"))
Sim.step(5) local n = Sim.lastCount dgsSetText(h3, "x") Sim.step(2) note("ops same", Sim.lastCount == n)
note("bad", pcall(dgsCreateLayout, 0, 0, 10, 10, "1 +", false) and "ok" or "error", pcall(dgsCreateLayout, 0, 0, 10, 10, "{}", false) and "ok" or "error")

-- Grid scrolled to various half-row, half-column positions: the fast drawing and per-cell drawing must produce the same result
showCursor(true)
local grid = dgsCreateGridList(60, 60, 420, 330, false)
dgsGridListAddColumn(grid, "left", 0.4) dgsGridListAddColumn(grid, "center", 0.3, "center") dgsGridListAddColumn(grid, "right", 0.6, "right")
for i = 1, 60 do dgsGridListAddRow(grid, nil, "row " .. i, i % 7 == 0 and "" or "很长的一格文字 long text " .. i, i * 12345) end
dgsGridListSetSelectedItem(grid, 3)
dgsGridListSetItemColor(grid, 5, 1, 255, 80, 80)
dgsGridListSetItemText(grid, 9, 2, "#FF0000红#00FF00绿")
dgsGridListSetRowAsSection(grid, 12, true)
local plain = dgsCreateGridList(540, 60, 300, 330, false)
dgsGridListAddColumn(plain, "a", 0.5) dgsGridListAddColumn(plain, "b", 0.5, "right")
for i = 1, 300 do dgsGridListAddRow(plain, nil, "p" .. i, i) end
dgsSetProperty(plain, "rowTextPosOffset", { 3, -1 }) dgsSetProperty(plain, "rowTextSize", { 1.2, 1.2 })
Sim.move(120, 180) Sim.step(3) shot("start")
for i, at in ipairs({ 0.7, 3.3, 12.9, 47.2, 100 }) do
    dgsGridListSetScrollPosition(grid, at, at) dgsGridListSetScrollPosition(plain, at)
    Sim.move(120 + i * 3, 150 + i * 31) Sim.step(3) shot("at" .. i)
end
if dgsGridListSetFilter then dgsGridListSetFilter(plain, { "7" }) end Sim.step(3) shot("filtered")
dgsSetProperty(plain, "clip", false) dgsSetProperty(plain, "rowHeight", 11) Sim.step(3) shot("noclip")
local t = dxCreateTexture(8, 8) dgsSetProperty(plain, "rowImage", { t, t, t }) Sim.step(3) shot("image")
dgsSetProperty(plain, "rowImage", { false, false, t }) dgsGridListSetSelectedItem(plain, 297) dgsGridListSetScrollPosition(plain, 100) Sim.step(3) shot("selimage")
dgsSetProperty(grid, "alpha", 0.5) dgsSetProperty(grid, "selectionMode", 2) Sim.step(3) shot("mode2")
note("错误", tostring(Sim.errors or 0))

-- sim-viewport: 640 360
-- Seeds 5052/5104/5114/5199: the arrows consume almost the entire track.
for i, h in ipairs({31,35,36}) do
    local grid = dgsCreateGridList(40 + (i-1)*152, 90, 130, h, false)
    dgsGridListAddColumn(grid, "A", 0.8)
    for row=1,3 do dgsGridListAddRow(grid,nil,tostring(row)) end
    dgsGridListSetScrollBarState(grid, true, false)
    Sim.step(2)
    local bar = dgsGridListGetScrollBar(grid)[1]
    note("grid/vertical bar", h, dgsGetProperty(bar,"cursorLength"), dgsGetSize(bar,false))
end
shot("last")

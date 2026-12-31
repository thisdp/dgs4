-- The 4th optional parameter fastFind of the wiki DgsGridListGetColumnAllWidth must also be recognized.
local grid = dgsCreateGridList(100, 100, 120, 200, false)
local c1 = dgsGridListAddColumn(grid, "a", 0.9)
local c2 = dgsGridListAddColumn(grid, "b", 0.9)

note("normal", dgsGridListGetColumnAllWidth(grid, c1, true),
	dgsGridListGetColumnAllWidth(grid, c2, true))
note("fast", dgsGridListGetColumnAllWidth(grid, c1, true, true),
	dgsGridListGetColumnAllWidth(grid, c2, true, true))
note("errors", tostring(Sim.errors or 0))

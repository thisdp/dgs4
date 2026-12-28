-- sim-viewport: 640 360
-- Inactive pages are not effectively visible; their own visible flag is retained.
local panel = dgsCreateTabPanel(30, 40, 260, 150, false)
local first = dgsCreateTab("First", panel)
local second = dgsCreateTab("Second", panel)
local nested = dgsCreateImage(8, 8, 180, 55, nil, false, first)
local a = dgsCreateLabel(4, 4, 110, 20, "First contents", false, nested)
local b = dgsCreateLabel(8, 8, 110, 20, "Second contents", false, second)
Sim.step(2)
-- DGS3 initially inherits a stale true flag for newly created children of an inactive page.
-- DGS4 reports the effective hidden state immediately instead of copying that stale flag.
note("initial page contents", dgsGetVisible(a), dgsGetVisible(b))
dgsSetSelectedTab(panel, 2)
note("second immediate", dgsGetVisible(a), dgsGetVisible(b), dgsGetVisible(a,true))
note("headers still visible",dgsGetVisible(first),dgsGetVisible(second))
Sim.step(1)
note("second settled", dgsGetVisible(a), dgsGetVisible(b))
dgsSetSelectedTab(panel, 1)
note("first immediate", dgsGetVisible(a), dgsGetVisible(b), dgsGetVisible(b,true))
dgsSetVisible(panel,false)
note("parent hidden", dgsGetVisible(a), dgsGetVisible(b))

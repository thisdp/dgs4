-- sim-viewport: 640 360
-- Seed 5107: narrow the 80×108 dark rectangle to the negative width progress bar.
local bar = dgsCreateProgressBar(474, 143, 85, 120, false)
dgsSetAlpha(bar, 0.59)
dgsSetSize(bar, -0.125, 0.3, true)
Sim.step(2)
note("progress bounds", dgsGetPosition(bar, false, true))
note("progress size", dgsGetSize(bar, false))
shot("last")

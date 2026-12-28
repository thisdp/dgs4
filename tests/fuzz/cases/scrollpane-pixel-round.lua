-- sim-viewport: 640 360
-- Seed 5002: a relative pane leaves a one-pixel vertical scrollbar offset.
local pane = dgsCreateScrollPane(0.45, 0.7, 0.10, 0.30, true)
dgsCreateLabel(160, 31, 163, 66, "", false, pane)
Sim.step(60)
local bar = dgsScrollPaneGetScrollBar(pane)[1]
note("pane", dgsGetPosition(pane, false, true))
note("scrollbar", dgsGetPosition(bar, false, true))
shot("last")

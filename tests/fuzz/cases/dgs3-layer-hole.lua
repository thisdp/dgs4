-- sim-viewport: 640 360
-- DGS differential case, seed 201
-- error:frame
-- DGS3 true
-- DGS4 false
local E = {}
showCursor(true)
Sim.move(580, 340)
Sim.step(2)
E[17] = dgsCreateRadioButton(94, 293, 213, 42, "#FF8000color", false, nil)
E[18] = dgsCreateCheckBox(435, 285, 72, 95, "line\ntwo", false, false, nil)
E[19] = dgsCreateProgressBar(343, 52, 109, 98, false, nil)
if isElement(E[17]) then dgsSetCurrentLayerIndex(E[17], 4) end
note('step',pcall(function() return Sim.step(3) end))
note('sim errors',Sim.errors or 0)
shot('last')

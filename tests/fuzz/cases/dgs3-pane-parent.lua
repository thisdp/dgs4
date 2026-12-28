-- sim-viewport: 640 360
-- DGS differential case, seed 225
-- error:parent
-- DGS3 true
-- DGS4 false
local E = {}
showCursor(true)
Sim.move(580, 340)
Sim.step(2)
E[7] = dgsCreateImage(429, 139, 144, 136, nil, false, nil)
if isElement(E[7]) then E[8] = dgsCreateScrollPane(319, 241, 208, 143, false, E[7]) end
if isElement(E[8]) then E[10] = dgsCreateCheckBox(345, 107, 49, 30, "العربية", false, false, E[8]) end
E[13] = dgsCreateScrollPane(0.8, 0.6, 0.55, 0.4, true, nil)
if isElement(E[13]) then E[15] = dgsCreateMemo(313, 112, 169, 31, "中文换行", false, E[13]) end
if isElement(E[10]) then dgsSetCurrentLayerIndex(E[10], 3) end
if isElement(E[10]) then destroyElement(E[10]) end
if isElement(E[15]) and isElement(E[8]) then note('step',pcall(function() return dgsSetParent(E[15], E[8]) end)) end
note('sim errors',Sim.errors or 0)
shot('last')

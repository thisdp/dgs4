-- sim-viewport: 640 360
-- DGS differential case, seed 5005
-- event:onDgsMouseLeave
-- DGS3 E2(306,44)
-- DGS4: no Leave
local E = {}
showCursor(true)
Sim.move(580, 340)
Sim.step(2)
addEventHandler("onDgsMouseLeave",root,function(...) note(eventName,dgsGetType(source),...) end)
E[2] = dgsCreateScrollPane(86, 253, 74, 86, false, nil); Sim.step(2)
if isElement(E[2]) then E[3] = dgsCreateGridList(301, 18, 80, 31, false, E[2]); Sim.step(2) end
if isElement(E[2]) then dgsSetLayer(E[2], "bottom") end
if isElement(E[2]) then dgsSetSize(E[2], 90, 23, false) end
if isElement(E[2]) then dgsSetLayer(E[2], "center") end
Sim.drag(22, 225, 102, 264, 2)
Sim.move(306, 44)
note('step',pcall(function() return Sim.step(2, 150) end))
note('sim errors',Sim.errors or 0)
shot('last')

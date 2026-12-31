-- Debug layer: three modes; disabled elements; creation locations; pin one element to inspect
showCursor(true) if version ~= "dgs4" then setElementData(getResourceRootElement(getResourceFromName("dgs")), "DGS-enableDebug", 1) end
local w = dgsCreateWindow(500, 300, 500, 300, "Window", false) local b = dgsCreateButton(20, 20, 160, 40, "Button", false, w) local off = dgsCreateButton(20, 80, 160, 40, "Disabled", false, w) dgsSetEnabled(off, false)
dgsCreateEdit(20, 140, 200, 30, "text", false, w)
Sim.step(5) Sim.command("debugdgs") Sim.step(20) shot("one") Sim.command("debugdgs 2") Sim.move(560, 360) Sim.step(20) shot("two")
Sim.command("debugdgs 3") Sim.move(560, 420) Sim.step(20) shot("three") local made = dgsCreateButton(1000, 700, 160, 40, "Traced") Sim.move(1050, 720) Sim.step(20) shot("traced")
Sim.click(1050, 720) Sim.move(560, 360) Sim.step(20) shot("pinned") Sim.command("debugdgs 0") Sim.step(5) shot("off")

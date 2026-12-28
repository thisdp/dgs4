-- sim-viewport: 640 360
-- DGS differential case, seed 201
-- event:onDgsBlur
-- DGS3 dgs-dxcombobox-Box@ComboBox();E13();E13()
-- DGS4 dgs-dxcombobox-Box@ComboBox();E13()
local E = {}
showCursor(true)
Sim.move(580, 340)
Sim.step(2)
addEventHandler("onDgsBlur",root,function(...) note(eventName,dgsGetType(source),...) end)
E[13] = dgsCreateComboBox(0.8, 0, 0.4, 0.15, "#FF8000color", true, nil)
E[15] = dgsCreateWindow(105, 175, 218, 139, "العربية", false, nil)
Sim.click(640, 27, "left")
note('step',pcall(function() return Sim.click(200, 314, "left") end))
note('sim errors',Sim.errors or 0)
shot('last')

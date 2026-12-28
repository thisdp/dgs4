-- Tooltip: appears only after staying still, moves away near the screen edge, disappears when leaving; one tooltip used by several elements
showCursor(true)
local tip = dgsCreateToolTip() note("type", dgsGetPluginType(tip))
local a = dgsCreateButton(200, 200, 120, 40, "A") local b = dgsCreateButton(1860, 1040, 50, 30, "B") local c = dgsCreateButton(500, 200, 120, 40, "C")
dgsTooltipApplyTo(tip, a, "Save the file") dgsTooltipApplyTo(tip, b, "Near the corner\nsecond line")
local red = dgsCreateToolTip(tocolor(255, 220, 220), tocolor(120, 0, 0, 220)) dgsTooltipApplyTo(red, c, "A long text that has to be wrapped because it is limited to two hundred pixels", "default-bold", 200)
Sim.move(260, 220) Sim.step(20) shot("soon") Sim.step(80) shot("save") Sim.move(1880, 1050) Sim.step(3) shot("left") Sim.step(90) shot("corner")
Sim.move(560, 220) Sim.step(90) shot("wrapped") dgsTooltipRemoveFrom(c) Sim.move(260, 230) Sim.step(3) Sim.move(560, 220) Sim.step(90) shot("removed")
Sim.move(260, 220) Sim.step(90) destroyElement(tip) Sim.step(2) shot("destroyed")

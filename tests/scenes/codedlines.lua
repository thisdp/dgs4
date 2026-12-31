-- sim-viewport: 640 360
-- Color codes: labels created with the old interface display them literally by default; several lines of text are vertically centered together in selectors and combo boxes
showCursor(true)
local s = dgsCreateSelector(20, 20, 200, 40, false)
dgsSelectorAddItem(s, "#FF8000color")
local s2 = dgsCreateSelector(20, 80, 200, 60, false)
dgsSelectorAddItem(s2, "line\ntwo")
local c = dgsCreateComboBox(300, 20, 160, 30, "#FF8000color", false)
local c2 = dgsCreateComboBox(300, 80, 160, 50, "line\ntwo", false)
local l = dgsCreateLabel(20, 180, 160, 50, "#FF8000color", false)
local l2 = dgsCreateLabel(20, 230, 160, 50, "line\ntwo", false)
local s3 = dgsCreateSelector(300, 180, 200, 60, false)
dgsSelectorAddItem(s3, "#FF8000color")
dgsSetProperty(s3, "colorCoded", true)
local l3 = dgsCreateLabel(300, 260, 160, 50, "#FF8000color", false)
dgsSetProperty(l3, "colorCoded", true)
Sim.step(4)
shot("last")
for i, e in ipairs { s, c, l } do note(i, dgsGetProperty(e, "colorCoded")) end

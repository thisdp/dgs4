-- Text size: single-line, wrapped, with color codes, buttons and windows
local l = dgsCreateLabel(20, 20, 200, 20, "hello world, hello world, hello world", false) note("line", dgsLabelGetTextSize(l))
dgsSetProperty(l, "wordBreak", true) note("wrap", dgsLabelGetTextSize(l)) dgsSetProperty(l, "colorCoded", true) dgsSetText(l, "#FF0000red") note("coded", dgsLabelGetTextSize(l))
local b = dgsCreateButton(20, 80, 200, 40, "Button", false) dgsSetProperty(b, "textSize", { 2, 2 }) note("button", dgsButtonGetTextSize(b))
note("window", dgsWindowGetTextSize(dgsCreateWindow(20, 200, 300, 100, "Title", false)))
Sim.step(2) shot("textsize")

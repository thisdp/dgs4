-- Old dgsLabelSetColor(element, color, true) overload: the second argument is a packed color and the third is true.
local label = dgsCreateLabel(20, 20, 200, 30, "hello", false)

dgsLabelSetColor(label, tocolor(10, 20, 30, 128), true)
note("legacy overload", dgsLabelGetColor(label, true))
dgsLabelSetColor(label, 40, 50, 60, 128)
note("rgba overload", dgsLabelGetColor(label, true))
note("errors", tostring(Sim.errors or 0))

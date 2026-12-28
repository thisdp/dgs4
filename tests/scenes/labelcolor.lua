-- 旧版 dgsLabelSetColor(元素, color, true) 重载：第二个参数是打包颜色，第三个是 true。
local label = dgsCreateLabel(20, 20, 200, 30, "hello", false)

dgsLabelSetColor(label, tocolor(10, 20, 30, 128), true)
note("legacy overload", dgsLabelGetColor(label, true))
dgsLabelSetColor(label, 40, 50, 60, 128)
note("rgba overload", dgsLabelGetColor(label, true))
note("errors", tostring(Sim.errors or 0))

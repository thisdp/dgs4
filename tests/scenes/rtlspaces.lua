-- 一行里有从右往左的文字、又夹着一长串空格：每一行的空格都应该看得见，最短那行只有一个
local T = "مگه و میانگیaa                    ن حجم"
local short = "مگه و میانگیaa ن حجم"
local memo = dgsCreateMemo(60, 60, 700, 120, T, false)
local wrapped = dgsCreateMemo(60, 200, 260, 160, T, false) dgsMemoSetWordWrapState(wrapped, true)
local broken = dgsCreateMemo(360, 200, 260, 160, T, false) dgsMemoSetWordWrapState(broken, 1)
dgsCreateMemo(60, 380, 700, 80, short, false)
dgsCreateEdit(60, 480, 700, 40, T, false)
dgsCreateLabel(60, 540, 700, 40, T, false)
Sim.step(5) shot("rtlspaces")

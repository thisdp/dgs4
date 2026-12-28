-- sim-viewport: 640 360
-- 随机对比查出来的几处小事
showCursor(true) Sim.move(20, 340) Sim.step(2)

-- 代码里设的小窗口不会被撑到 60，里面按比例放的控件也不会错位
local win = dgsCreateWindow(20, 20, 122, 46, "t", false)
local inner = dgsCreateButton(0.05, 0.25, 0.3, 0.45, "a", true, win)
Sim.step(2)
note("window", dgsGetSize(win, false)) note("inner", dgsGetPosition(inner, false, true)) note("size", dgsGetSize(inner, false))

-- 销毁鼠标下、有焦点的控件：先失去焦点，再离开鼠标，再销毁
local box = dgsCreateCheckBox(200, 20, 100, 30, "box", false, false)
Sim.step(2) Sim.move(210, 35) Sim.step(2) Sim.click(210, 35)
for _, name in ipairs({ "onDgsBlur", "onDgsMouseLeave", "onDgsDestroy" }) do addEventHandler(name, box, function() note(eventName) end) end
destroyElement(box)
Sim.step(2)

-- 表格：没选过时按上键选第一行；加了列还没排版时鼠标移上去不能报错
Sim.move(20, 340) Sim.step(2)
local list = dgsCreateGridList(320, 20, 200, 150, false)
Sim.step(2)
dgsGridListAddColumn(list, "A", 0.4) dgsGridListAddColumn(list, "B", 0.5)
for i = 1, 4 do dgsGridListAddRow(list, nil, "row " .. i, i) end
Sim.move(420, 80) Sim.step(3)
note("hover", dgsGridListGetPreselectedItem(list))
dgsFocus(list) Sim.press("arrow_u") note("up", dgsGridListGetSelectedItem(list))
Sim.press("arrow_d") note("down", dgsGridListGetSelectedItem(list))
Sim.press("arrow_u") Sim.press("arrow_u") note("up twice", dgsGridListGetSelectedItem(list))

-- 旧接口的滚动条停用后不变暗
local bar = dgsCreateScrollBar(560, 20, 20, 150, false, false)
dgsSetEnabled(bar, false)
-- 控件换过上级以后再藏起上级，也要交出焦点
local pane = dgsCreateScrollPane(20, 200, 200, 100, false)
local label = dgsCreateLabel(30, 210, 100, 20, "label", false)
Sim.step(2) Sim.click(40, 215) dgsSetParent(label, pane)
addEventHandler("onDgsBlur", label, function() note("label blur") end)
dgsSetVisible(pane, false)
note("focused", dgsGetFocusedGUI() or false)
Sim.step(2)
shot("end")

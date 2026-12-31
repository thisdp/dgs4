-- enableFullEnterLeaveCheck: moving the mouse onto a button inside still counts as inside the panel; Leave triggers only when leaving the panel; elements with it off do not trigger.
showCursor(true)
local pane = dgsCreateScrollPane(100, 100, 300, 200, false)
local button = dgsCreateButton(50, 50, 100, 40, "in", false, pane)
local other = dgsCreateButton(500, 100, 100, 40, "out", false)
dgsSetProperty(pane, "enableFullEnterLeaveCheck", true)
local log = {}
local names = { [pane] = "面板", [button] = "里面", [other] = "外面" }
addEventHandler("onDgsElementEnter", root, function() log[#log + 1] = "进" .. (names[source] or "?") end)
addEventHandler("onDgsElementLeave", root, function() log[#log + 1] = "出" .. (names[source] or "?") end)
local function at(x, y, text) Sim.move(x, y) Sim.step(3) note(text, table.concat(log, " ")) log = {} end
at(20, 20, "空处") at(120, 280, "面板空处") at(180, 170, "里面的按钮") at(120, 280, "回到空处") at(20, 20, "出去")
at(180, 170, "直接到按钮") at(20, 20, "再出去")
dgsSetProperty(pane, "enableFullEnterLeaveCheck", false)
at(120, 280, "关掉后")
note("错误", tostring(Sim.errors or 0))

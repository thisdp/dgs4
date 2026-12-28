-- dgsTable、dgsGridView 的鼠标输入。
-- 旧实现把实例方法注册成 onDgs* 事件回调：MTA 调用回调时只传事件参数，函数第一个参数
-- 收到的不是元素自己，所以点下去没有反应，滚轮还会报错。下面这些值在修复前都是 0。
-- 这两个元素是 DGS4 才有的，DGS3 没有对应测试。
if version ~= "dgs4" then return end
showCursor(true)
local dgs = Sim.resources.dgs.env

local rows = {}
for i = 1, 20 do rows[i] = { name = "Row " .. i, score = i } end

local tbl = dgs.dgsTable(nil, 100, 100, 300, 200)
tbl:setColumns({ { key = "name", title = "Name", width = "1fr" }, { key = "score", title = "Score", width = 80 } })
tbl:setDataSource(rows)
tbl:setRowHeight(30)
tbl:setHeaderHeight(28)

local gv = dgs.dgsGridView(nil, 500, 100, 300, 200)
gv:setColumns(3)
gv:setItemSize(80, 80)
gv:setSpacing(8, 8)
gv:setDataSource(rows)

local events = {}
addEventHandler("onDgsTableSelect", tbl.dt.element, function(row) events[#events + 1] = "table:" .. tostring(row) end, false)
addEventHandler("onDgsGridViewSelect", gv.dt.element, function(index) events[#events + 1] = "grid:" .. tostring(index) end, false)

Sim.step(5)
local errors0 = Sim.errors or 0
note("table rect", tbl.dt.cache.position.x, tbl.dt.cache.position.y, tbl.dt.cache.size.w, tbl.dt.cache.size.h, tbl.dt._computedRowHeight)
note("grid rect", gv.dt.cache.position.x, gv.dt.cache.position.y, gv.dt.cache.size.w, gv.dt.cache.size.h)

-- 点表格第 2 行
Sim.move(150, 173) Sim.step(2)
Sim.click(150, 173) Sim.step(2)
note("table selected", #tbl:getSelectedRows(), tbl:getSelectedRows()[1] or -1)

-- 点网格第 1 项
Sim.move(544, 144) Sim.step(2)
Sim.click(544, 144) Sim.step(2)
note("grid selected", #gv:getSelectedIndices(), gv:getSelectedIndices()[1] or -1)

-- 滚轮
Sim.move(150, 220) Sim.step(3)
Sim.wheel(false) Sim.step(2)
note("table scroll", ("%.2f"):format(tbl:getScrollPosition()))
Sim.move(560, 220) Sim.step(3)
Sim.wheel(false) Sim.step(2)
note("grid scroll", ("%.2f"):format(gv:getScrollPosition()))

note("events", table.concat(events, " "))
note("errors added", (Sim.errors or 0) - errors0)

-- 模拟器现在对不存在的事件直接报错，这两种调用应该被 pcall 抓住
note("unknown addEventHandler", (pcall(addEventHandler, "onDgsNotAnEvent", tbl.dt.element, function() end)))
note("unknown triggerEvent", (pcall(triggerEvent, "onDgsNotAnEvent", tbl.dt.element)))

Sim.step(2)
shot("tablegrid")

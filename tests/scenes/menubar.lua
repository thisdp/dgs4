-- New in this version: menu bar, icons, shortcuts, checkmarks, disabled, automatic width, flip to the other side at the screen edge
if version ~= "dgs4" then return end
showCursor(true)
local dgs = Sim.resources.dgs.env
local icon = svgCreate(16, 16, '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect x="2" y="2" width="12" height="12" rx="3" fill="#ffffff"/></svg>')
local menu = dgs.dgsMenu(nil, 0, 0, { { text = "文件", children = {
    { text = "新建", icon = icon, iconColor = tocolor(90, 200, 120), shortcut = "Ctrl+N", callback = function(item, id) note("callback", item.text, id) end },
    { text = "打开最近的", icon = icon, iconColor = tocolor(200, 160, 60), children = { { text = "地图一" }, { text = "一张名字很长很长的地图" } } },
    { type = "separator" }, { text = "自动保存", checked = true }, { text = "显示网格", checked = false }, { text = "导出", disabled = true } } },
    { text = "编辑", children = { { text = "撤销", shortcut = "Ctrl+Z" } } }, { text = "帮助" } })
local bar = menu.dt.element
addEventHandler("onDgsMenuSelect", bar, function(where, id) note("select", id, id ~= -1 and dgsMenuGetItemText(bar, id)) end)
Sim.step(2) shot("bar") Sim.move(20, 10) Sim.step(2) note("closed", menu.dt.subMenu) shot("barhover")
Sim.click(20, 10) Sim.step(2) shot("file") note("size", dgsGetSize(menu.dt.subMenu.dt.element, false)) Sim.move(60, 58) Sim.step(3) shot("recent")
Sim.move(60, 131) Sim.step(3) note("disabled", menu.dt.subMenu.dt.preSelect) shot("disabled")
Sim.move(70, 10) Sim.step(3) shot("edit") Sim.move(20, 10) Sim.step(2) Sim.move(60, 38) Sim.step(2) Sim.click(60, 38) Sim.step(2) note("folded", menu.dt.subMenu) shot("picked")
Sim.click(20, 10) Sim.step(2) Sim.click(20, 10) Sim.step(2) note("toggle", menu.dt.subMenu) Sim.click(20, 10) Sim.step(2) Sim.click(600, 400) Sim.step(2) note("outside", menu.dt.subMenu)

local popup = dgs.dgsMenu(nil) local more = popup:addItem("更多") popup:addItem("甲", nil, more) popup:addItem("乙", nil, more) popup:addItem({ { image = icon, w = 16, h = 16 }, { text = " 图文" } }) popup:setItemImage(more, icon, tocolor(255, 90, 90))
popup.dt.autoHide = true local w, h = guiGetScreenSize()
Sim.move(w - 20, h - 10) Sim.step(1) popup:show() Sim.step(3) shot("corner") Sim.move(w - 60, h - 40) Sim.step(3) shot("flipped")
Sim.click(w - 60, h - 14) Sim.step(2) note("hidden", popup.dt.visible)

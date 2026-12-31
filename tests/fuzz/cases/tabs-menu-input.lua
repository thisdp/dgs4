-- sim-viewport: 640 360
-- Standalone companion for --coverage tabs-menu. All clicks use a settled hover.
showCursor(true)
local panel = dgsCreateTabPanel(30, 45, 260, 150, false)
local first = dgsCreateTab("First", panel)
local second = dgsCreateTab("第二页", panel)
dgsCreateLabel(8, 8, 120, 22, "First contents", false, first)
dgsCreateLabel(8, 8, 120, 22, "第二页内容", false, second)
local menu = dgsCreateMenu(350, 95, 150, 120, false)
local item = dgsMenuAddItem(menu, "First entry", "first")
dgsMenuAddSeparator(menu)
dgsMenuAddItem(menu, "Second entry", "second")
Sim.step(3)

local function click(x,y)
    Sim.move(x,y)
    Sim.step(2,150)
    Sim.click(x,y,"left")
end
local function current()
    local tab = dgsGetSelectedTab(panel)
    if tab==first or tab==1 then return "first" end
    if tab==second or tab==2 then return "second" end
    return tab
end
dgsSetSelectedTab(panel, 2)
note("programmatic tab",current())
click(43,53)
note("clicked tab",current())
dgsMenuSetItemText(menu,item,"Edited entry")
addEventHandler("onDgsMenuSelect",menu,function(where,id)
    note("menu selected", where==menu, id, dgsMenuGetItemCommand(menu,id))
end)
dgsMenuShow(menu,350,95)
click(361,103)
note("item text",dgsMenuGetItemText(menu,item))
dgsMenuHide(menu)
Sim.step(2)
shot("last")

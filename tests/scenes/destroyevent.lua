-- Destroying an element must fire onDgsDestroy once per element; same for child elements and when the whole resource stops.
local seen, order = {}, {}
addEventHandler("onDgsDestroy", root, function()
    seen[source] = (seen[source] or 0) + 1
    order[#order + 1] = dgsGetType(source)
end)
local win = dgsCreateWindow(100, 100, 400, 300, "w", false)
local label = dgsCreateLabel(10, 10, 100, 20, "l", false, win)
local pane = dgsCreateScrollPane(10, 40, 200, 100, false, win)
local inner = dgsCreateButton(5, 5, 60, 20, "b", false, pane)
local alone = dgsCreateImage(600, 100, 50, 50, nil, false)
Sim.step(3)
local got
addEventHandler("onDgsDestroy", label, function() got = dgsGetText(source) end, false)
destroyElement(label)
note("单个", tostring(seen[label]), "事件里还能读文字", tostring(got))
destroyElement(alone)
note("顶层", tostring(seen[alone]))
destroyElement(win)
note("父子", tostring(seen[win]), tostring(seen[pane]), tostring(seen[inner]))
Sim.step(3)
-- The element a tooltip points at is gone; the tooltip must be hidden
local tip = dgsCreateToolTip and dgsCreateToolTip()
local button = dgsCreateButton(100, 100, 120, 40, "tip", false)
if tip then
    dgsTooltipApplyTo(tip, button, "hello tip")
    Sim.step(2) Sim.move(150, 120) Sim.step(120)
    shot("tip")
    destroyElement(button)
    Sim.step(60)
    shot("gone")
end
-- Internals DGS 4 adds itself inside tabs (bars, tab headers) do not fire create/destroy events
local kinds = {}
local function count() local t = dgsGetType(source) kinds[t] = (kinds[t] or 0) + 1 end
addEventHandler("onDgsCreate", root, count)
addEventHandler("onDgsDestroy", root, count)
local tabs = dgsCreateTabPanel(100, 400, 300, 150, false)
dgsCreateTab("a", tabs) dgsCreateTab("b", tabs)
Sim.step(2) destroyElement(tabs) Sim.step(2)
local text = {}
for kind, times in pairs(kinds) do text[#text + 1] = kind .. "×" .. times end
table.sort(text)
note("标签页", table.concat(text, " "))
note("错误", tostring(Sim.errors or 0), "次序", table.concat(order, " "))

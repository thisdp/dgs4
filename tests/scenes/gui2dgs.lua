-- Old GUI to DGS: dgsG2DLoadHooker() returns source code; after executing it, gui* globals become DGS versions,
-- native gui functions stay in _gui*, and event names and element types also map according to old script habits.
-- Only tests DGS4 (old DGS3 ships its own dgsG2DLoadHooker implementation).
if version ~= "dgs4" then return end
local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL", name, tostring(got), "应为", tostring(want))
    end
end
local function num(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = ("%g"):format(select(i, ...)) end
    return table.concat(t, ",")
end

eq("hooker returns one value", select("#", exports.dgs:dgsG2DLoadHooker()), 1)
local code = exports.dgs:dgsG2DLoadHooker()
eq("hooker returned", type(code), "string")
eq("hooker not empty", #code > 1000, true)
if #code < 1000 then note("gui2dgs", bad .. " 项没过") return end
local dgsResName = getResourceName(Sim.resources.dgs.handle)
eq("DGS resource name substituted", code:find('exports%["' .. dgsResName .. '"%]:dgsImportFunction') ~= nil, true)
local chunk, loadErr = loadstring(code)
eq("hooker compiles", type(chunk), "function")
if not chunk then note("gui2dgs", bad .. " 项没过") return end
local ok, runErr = pcall(chunk)
eq("hooker runs", ok, true)
if not ok then note("gui2dgs", bad .. " 项没过", tostring(runErr)) return end

eq("loadedG2D", loadedG2D, true)
eq("orig guiCreateButton kept", type(_guiCreateButton), "function")
eq("guiCreateButton replaced", guiCreateButton ~= _guiCreateButton, true)
eq("guiGetScreenSize replaced", guiGetScreenSize == dgsGetScreenSize, true)
-- If the mapping has a wrong function name, gui* becomes nil and scripts error on the first call
local lost = {}
for line in code:gmatch("[^\n]+") do
    local gui, dgs = line:match("^%s*(gui%w+) = (dgs%w+)%s*$")
    if gui and type(_G[gui]) ~= "function" then lost[#lost + 1] = gui .. "=" .. dgs end
end
eq("every gui function mapped", table.concat(lost, " "), "")

-- guiCreateButton now creates a DGS element; getElementType reports the old gui-* type externally
local b = guiCreateButton(10, 20, 100, 30, "G2D")
eq("button element", isElement(b), true)
eq("button raw type", _getElementType(b), "dgs-dxbutton")
eq("button gui type", getElementType(b), "gui-button")
eq("button text", guiGetText(b), "G2D")
eq("button position", num(guiGetPosition(b)), "10,20")
eq("button size", num(guiGetSize(b)), "100,30")
guiSetPosition(b, 40, 50, false)
guiSetSize(b, 120, 36, false)
eq("button moved", num(guiGetPosition(b)), "40,50")
eq("button sized", num(guiGetSize(b)), "120,36")
guiSetText(b, "changed")
eq("button text after set", guiGetText(b), "changed")

-- Old font names passed to guiSetFont must be converted to names DGS recognizes
guiSetFont(b, "default-small")
eq("font mapping", guiGetFont(b), "arial")

-- Old GUI event names map to DGS events
local fired = 0
addEventHandler("onClientGUIChanged", b, function() fired = fired + 1 end, false)
guiSetText(b, "event")
eq("changed event", fired, 1)

-- Property syntax commonly used by old scripts
guiSetProperty(b, "Disabled", "True")
eq("Disabled=True", guiGetEnabled(b), false)
guiSetProperty(b, "Disabled", "False")
eq("Disabled=False", guiGetEnabled(b), true)

-- guiCreateWindow turns off the title bar and close button
local w = guiCreateWindow(300, 100, 200, 150, "W", false)
eq("window gui type", getElementType(w), "gui-window")
eq("window ignore title", dgsGetProperty(w, "ignoreTitle"), true)
eq("window close disabled", dgsWindowGetCloseButtonEnabled(w), false)
eq("window movable", guiWindowIsMovable(w), true)

-- ComboBox height shrinks to 22 by old rules; the popup list is computed separately
local combo = guiCreateComboBox(10, 220, 150, 30, "Combo", false)
local _, comboHeight = guiGetSize(combo)
eq("combo gui type", getElementType(combo), "gui-combobox")
eq("combo height", comboHeight, 22)
guiComboBoxAddItem(combo, "one")
eq("combo count", guiComboBoxGetItemCount(combo), 1)
eq("combo item", guiComboBoxGetItemText(combo, 0), "one")

-- Grid: GUI rows start at 0, DGS rows start at 1 (columns start at 1 on both sides)
local gl = guiCreateGridList(10, 300, 200, 80, false)
guiGridListAddColumn(gl, "A", 0.5)
guiGridListAddColumn(gl, "B", 0.5)
eq("grid add row", guiGridListAddRow(gl, "a", "b"), 0)
eq("grid rows", guiGridListGetRowCount(gl), 1)
guiGridListSetItemText(gl, 0, 1, "A1", false, false)
eq("grid cell", guiGridListGetItemText(gl, 0, 1), "A1")
guiGridListSetSelectedItem(gl, 0, 1)
eq("grid selected", num(guiGridListGetSelectedItem(gl)), "0,1")

note("gui2dgs", bad == 0 and "全部通过" or (bad .. " 项没过"))

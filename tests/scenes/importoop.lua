-- Old object-oriented syntax: dgsImportOOPClass() returns the source of compat/import/classlib.lua,
-- after loadstring executes it you get dgsOOP; elements can be used as instances to read/write methods and properties.
-- Only tests DGS4 (old DGS3 ships its own classlib.lua and does not need this import).
if version ~= "dgs4" then return end
local dgs = Sim.resources.dgs.env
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

local code = exports.dgs:dgsImportOOPClass()
eq("classlib returned", type(code), "string")
eq("classlib not empty", #code > 1000, true)
if #code < 1000 then note("import oop", bad .. " 项没过") return end
local chunk, loadErr = loadstring(code)
eq("classlib compiles", type(chunk), "function")
if not chunk then note("import oop", bad .. " 项没过") return end
local ok, runErr = pcall(chunk)
eq("classlib runs", ok, true)
if not ok then note("import oop", bad .. " 项没过", tostring(runErr)) return end

eq("dgsOOP exists", type(dgsOOP), "table")
eq("root export saved", getElementData(root, "__DGSRes") == Sim.resources.dgs.handle, true)

-- DGS3's global constructors now return OOP instances
local win = dgsWindow(100, 100, 320, 240, "OOP window")
eq("window instance", type(win), "table")
eq("window element", type(win.dgsElement), "userdata")
eq("window type", win:getType(), "dgs-dxwindow")
eq("window text", win:getText(), "OOP window")
eq("window chaining", win:setText("OOP changed") == win, true)
eq("window text after set", win:getText(), "OOP changed")

local btn = win:dgsButton(10, 50, 90, 30, "Click")
eq("child instance", type(btn), "table")
eq("child type", btn:getType(), "dgs-dxbutton")
eq("child text", btn:getText(), "Click")
eq("child parent", btn.parent == win, true)
eq("child getParent", btn:getParent() == win, true)
eq("getInstance", dgsGetInstance(btn.dgsElement) == btn, true)
eq("getInstanceByType", dgsGetInstanceByType(btn.dgsElement, "dgsButton") == btn, true)

-- Property read/write and methods
eq("property read", btn.text, "Click")
btn.text = "From property"
eq("property write", btn:getText(), "From property")
eq("setProperty chaining", btn:setProperty("text", "From setProperty") == btn, true)
eq("getProperty", btn:getProperty("text"), "From setProperty")

btn:setPosition(30, 40)
btn:setSize(95, 35)
eq("getPosition", num(btn:getPosition()), "30,40")
eq("getSize", num(btn:getSize()), "95,35")

-- position / size interface
eq("position interface read", btn.position.x, 30)
btn.position.x = 50
eq("position interface write", num(btn:getPosition()), "50,40")
local p = btn.position()
eq("position interface callable", p[1], 50)
eq("size interface read", btn.size.w, 95)
btn.size.w = 105
eq("size interface write", num(btn:getSize()), "105,35")

-- Events: source / this in callbacks are OOP instances
local fired, sourceInstance = 0, nil
btn:on("dgsTextChange", function()
    fired = fired + 1
    sourceInstance = source
end)
btn:setText("Event text")
eq("event fired", fired, 1)
eq("event source", sourceInstance == btn, true)

-- Methods of each component can be called through OOP
local check = win:dgsCheckBox(10, 90, 20, 20, "C", false)
eq("checkbox set", check:setSelected(true) == check, true)
eq("checkbox get", check:getSelected(), true)

local combo = win:dgsComboBox(10, 120, 100, 24, "CB", false)
combo:addItem("first")
eq("combo item", combo:getItemText(1), "first")

local grid = win:dgsGridList(10, 160, 200, 60)
grid:addColumn("Name", 0.5)
grid:addRow()
grid:setItemText(1, 1, "Cell", false, false)
eq("grid item", grid:getItemText(1, 1), "Cell")
grid:setSelectedItem(1, 1)
eq("grid selected", num(grid:getSelectedItem()), "1,1")

-- Plugin elements use the same instance model
local svg = dgsSVG(120, 80)
eq("svg instance", type(svg), "table")
local doc = svg:getDocument()
eq("svg document", doc and doc:getName(), "svg")

local iface = dgs3DInterface(0, 0, 10, 200, 100, 400, 200)
eq("3d instance", type(iface), "table")
eq("3d type", iface:getType(), "dgs-dx3dinterface")

local picker = win:dgsColorPicker("HSVRing", 10, 200, 80, 80)
eq("color picker instance", type(picker), "table")
eq("color picker value", picker:getColor(), 0)

win:destroy()
eq("window destroyed", isElement(win.dgsElement), false)
eq("child destroyed", isElement(btn.dgsElement), false)

-- A resource that has not imported DGS functions calls dgsImportOOPClass() directly: classlib itself must be able to import
local fresh = Sim.load("oopfresh", ".", {scripts = {}})
local freshOk, dgsName, freshText = Sim.run(fresh, [[
    local source = assert(exports.dgs:dgsImportOOPClass())
    assert(loadstring(source))()
    local window = dgsWindow(10, 10, 200, 100, "fresh")
    return tostring(dgsImportHead and dgsImportHead.dgsName or "?"), window:getText()
]], "=fresh")
eq("fresh resource import", freshOk, true)
eq("fresh resource dgs name", dgsName, "dgs")
eq("fresh resource window", freshText, "fresh")

note("import oop", bad == 0 and "全部通过" or (bad .. " 项没过"))

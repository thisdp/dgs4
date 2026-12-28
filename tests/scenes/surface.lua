-- 3D elements: two panels (one facing the camera, one angled), 3D text, 3D image, 3D lines, then click a button inside a panel with the mouse
local dgs = exports.dgs
local log = {}
local function listen(name, element)
	addEventHandler(name, element, function(...)
		local args = {}
		for i, v in ipairs({...}) do args[i] = tostring(v) end
		log[#log + 1] = name:gsub("onDgs", "") .. "(" .. table.concat(args, ",") .. ")"
	end, false)
end
local function flush(what) note(what, table.concat(log, " ")) log = {} end

local board = dgs:dgsCreate3DInterface(-1.5, 10, 5.5, 4, 2, 512, 256, tocolor(255, 255, 255, 255))
local back = dgs:dgsCreateImage(0, 0, 1, 1, nil, true, board, tocolor(20, 30, 45, 230))
local button = dgs:dgsCreateButton(20, 20, 160, 50, "Click me", false, board)
local label = dgs:dgsCreateLabel(200, 20, 280, 50, "Hello world 3D", false, board, tocolor(255, 200, 80))
local pane = dgs:dgsCreateScrollPane(20, 90, 220, 140, false, board)
for i = 1, 10 do dgs:dgsCreateButton(5, (i - 1) * 40, 180, 34, "Row " .. i, false, pane) end
local edit = dgs:dgsCreateEdit(260, 100, 220, 36, "", false, board)

local tilted = dgs:dgsCreate3DInterface(2.6, 9, 5.5, 2, 2, 256, 256, tocolor(255, 255, 255, 220), -0.6, -1, 0.3, 200)
dgs:dgsCreateImage(0, 0, 256, 256, nil, false, tilted, tocolor(120, 40, 60, 255))
dgs:dgsCreateLabel(10, 10, 236, 40, "Tilted panel", false, tilted)
local inner = dgs:dgsCreateButton(28, 100, 200, 60, "Inner", false, tilted)

local rolled = dgs:dgsCreate3DInterface(2.6, 12, 2.2, 3, 1, 300, 100, tocolor(255, 255, 255, 255), 0, -1, 0, 200, 0.4)
dgs:dgsCreateImage(0, 0, 300, 100, nil, false, rolled, tocolor(40, 120, 60, 255))
dgs:dgsCreateLabel(10, 10, 280, 80, "Rolled 0.4", false, rolled)

local text = dgs:dgsCreate3DText(-3, 20, 9, "3D text", tocolor(255, 255, 0), "default-bold", 2, 2, 60)
dgs:dgsSetProperty(text, "shadow", {1, 1, tocolor(0, 0, 0), true})
local far = dgs:dgsCreate3DText(1, 40, 13, "Fading", tocolor(255, 255, 255), "default-bold", 2, 2, 60)
dgs:dgsSetProperty(far, "fadeDistance", 30)
local image = dgs:dgsCreate3DImage(3, 20, 9, nil, tocolor(0, 160, 255), 60, 30, 60)
dgs:dgsSetProperty(image, "outline", {"out", 4, tocolor(255, 255, 255)})
local line = dgs:dgsCreate3DLine(-4, 15, 1, 0, 0, 0, 2, tocolor(255, 80, 80), 100)
dgs:dgs3DLineAddItem(line, 0, 0, 0, 2, 0, 0, 2, nil, true)
dgs:dgs3DLineAddItem(line, nil, nil, nil, 2, 0, 1.5, 2, tocolor(80, 255, 80), true)

for name, element in pairs({button = button, inner = inner, edit = edit}) do
	listen("onDgsMouseClickDown", element)
	listen("onDgsMouseEnter", element)
end
listen("onDgsMouseDoubleClick", button)
showCursor(true)
Sim.step(5)
shot("surface")

-- Screen position of a world point (camera at 0,0,5, looking toward +y)
local function onBoard(px, py) return getScreenFromWorldPosition(-1.5 - 2 + px / 512 * 4, 10, 5.5 + 1 - py / 256 * 2) end
local x, y = onBoard(100, 45)
Sim.move(x, y) Sim.step(3) flush("hover")
shot("surface_hover")
Sim.click(x, y) Sim.step(2) flush("click")
local cx, cy = dgs:dgsGetCursorPosition(button)
note("cursor in button", tostring(cx) .. "," .. tostring(cy))
x, y = onBoard(100, 150)
Sim.move(x, y) Sim.step(2)
Sim.wheel(false) Sim.step(2) Sim.wheel(false) Sim.step(30)
note("pane scroll", ("%.3f"):format(dgs:dgsScrollBarGetScrollPosition(dgs:dgsScrollPaneGetScrollBar(pane)[1])))
x, y = onBoard(300, 118)
Sim.click(x, y) Sim.step(2) Sim.type("abc") Sim.step(5)
note("edit", dgs:dgsGetText(edit)) flush("edit events")
shot("surface_used")
local hx, hy = getScreenFromWorldPosition(2.6, 9, 5.5)
Sim.click(hx, hy) Sim.step(2) flush("inner")
local hit = {dgs:dgs3DInterfaceProcessLineOfSight(board, 0, 0, 5, -1.5, 10, 5.5)}
for i, v in ipairs(hit) do hit[i] = type(v) == "number" and ("%.3f"):format(v) or tostring(v) end
note("line of sight", table.concat(hit, " "))
note("face", table.concat({dgs:dgs3DInterfaceGetFaceTo(tilted)}, ","))
note("size", table.concat({dgs:dgs3DInterfaceGetSize(board)}, ",") .. " " .. table.concat({dgs:dgs3DInterfaceGetResolution(board)}, ","))
note("position", table.concat({dgs:dgs3DGetPosition(text)}, ","))
dgs:dgsSetVisible(board, false) Sim.step(3)
shot("surface_hidden")
destroyElement(board) Sim.step(3)
note("child gone", tostring(isElement(button)))

-- Drag and drop
showCursor(true)
local from, live, to = dgsCreateButton(100, 100, 120, 60, "From", false), dgsCreateButton(100, 200, 120, 60, "Live", false), dgsCreateButton(400, 100, 200, 160, "To", false)
local log = {} local function flush(name) note(name, table.concat(log, " | ")) log = {} end
local function on(e, name, event) addEventHandler(event, e, function(data) log[#log + 1] = name .. ":" .. event .. " " .. tostring(type(data) == "table" and data[1] or data) end, false) end
on(from, "from", "onDgsDrag") on(from, "from", "onDgsDrop") on(to, "to", "onDgsDrop") on(live, "live", "onDgsDrag")
note("add", dgsAddDragHandler(from, { "apple" }, nil, tocolor(255, 200, 0, 200), 10, 6, 40, 30, "left", "top"))
addEventHandler("onDgsDrag", live, function() dgsSendDragNDropData({ "pear" }) end, false)
local function drag(x1, y1, x2, y2, name) Sim.move(x1, y1) Sim.step(2) Sim.mouse("left", "down") Sim.step(1) Sim.move(x1 + 5, y1) Sim.step(2) note("early", dgsIsDragNDropData()) Sim.move((x1 + x2) / 2, (y1 + y2) / 2) Sim.step(2) note("holding", dgsIsDragNDropData()) Sim.move(x2, y2) Sim.step(3) shot(name) Sim.mouse("left", "up") Sim.step(2) flush(name) note("left", dgsIsDragNDropData()) end
drag(150, 130, 500, 180, "static") drag(150, 230, 520, 200, "dynamic") drag(150, 130, 700, 500, "nowhere") drag(120, 110, 200, 150, "self")
dgsSendDragNDropData("kept") note("keep", dgsRetrieveDragNDropData(true)) note("keep", dgsRetrieveDragNDropData()) note("keep", dgsRetrieveDragNDropData())
dgsRemoveDragHandler(from) drag(150, 130, 500, 180, "removed")

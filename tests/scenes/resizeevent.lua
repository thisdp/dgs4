-- When the parent element changes size, child elements with relative size/relative position/anchors must fire onDgsSizeChange and
-- onDgsPositionChange; if the numbers do not change (fixed children, moving only the parent, setting the same value again) it is not fired.
-- DGS4 layout is deferred; events are triggered by actual pixel changes during layout; DGS3 has no such new semantics, so only DGS4 is tested here.
if version ~= "dgs4" then return end
local dgs = Sim.resources.dgs.env
local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL", name, tostring(got), "应为", tostring(want))
    end
end
local function fmt(...)
    local t = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        t[i] = type(v) == "number" and ("%g"):format(v) or tostring(v)
    end
    return table.concat(t, ",")
end
local function joined(log) return table.concat(log, " ") end

local parent = dgs.dgsImage(nil, 100, 100, 400, 300, nil, false)
local rel = dgs.dgsButton(parent, "50%", "50%", "40%", "10%", "rel")
local fixed = dgs.dgsButton(parent, 10, 10, 80, 30, "fixed")
local anchor = dgs.dgsLabel(parent, 10, 10, 80, 20, "anchor")
dgs.dgsSetProperty(anchor, "positionAlignment", { "right", "bottom" })
local sizeOnly = dgs.dgsButton(parent, 10, 10, "20%", 30, "size")

Sim.step(3)

local childLogs = { rel = {}, fixed = {}, anchor = {}, sizeOnly = {} }
local parentLog = {}
local function listen(elem, log)
    addEventHandler("onDgsPositionChange", elem.dt.element, function(...)
        log[#log + 1] = "pos(" .. fmt(...) .. ")"
    end, false)
    addEventHandler("onDgsSizeChange", elem.dt.element, function(...)
        log[#log + 1] = "size(" .. fmt(...) .. ")"
    end, false)
end
listen(rel, childLogs.rel)
listen(fixed, childLogs.fixed)
listen(anchor, childLogs.anchor)
listen(sizeOnly, childLogs.sizeOnly)
listen(parent, parentLog)
local function clearLogs()
    for _, log in pairs(childLogs) do for i = #log, 1, -1 do log[i] = nil end end
    for i = #parentLog, 1, -1 do parentLog[i] = nil end
end
Sim.step(2)
clearLogs()

-- 1) Parent really grows: relative children change position and size, anchored children change position, fixed children do not change
parent:resizeTo(600, 400)
Sim.step(2)
note("rel", joined(childLogs.rel))
note("fixed", joined(childLogs.fixed))
note("anchor", joined(childLogs.anchor))
note("sizeOnly", joined(childLogs.sizeOnly))
note("parent", joined(parentLog))
eq("rel events", joined(childLogs.rel), "pos(200,150,0.5,0.5) size(160,30,0.4,0.1)")
eq("fixed events", joined(childLogs.fixed), "")
eq("anchor events", joined(childLogs.anchor), "pos(310,270,0.775,0.9)")
eq("sizeOnly events", joined(childLogs.sizeOnly), "size(80,30,0.2,0.1)")
eq("parent resize event count", #parentLog, 1)
eq("parent resize event", parentLog[1] and parentLog[1]:find("^size%(400,300,", 1) ~= nil, true)

local rx, ry = rel:getLocalPosition()
local rw, rh = rel:getPixelSize()
eq("rel new position", ("%g,%g"):format(rx, ry), "300,200")
eq("rel new size", ("%g,%g"):format(rw, rh), "240,40")

-- 2) Move only the parent: child relative coordinates do not change, no child events; the parent's own moveTo fires only once
clearLogs()
parent:moveTo(160, 160)
Sim.step(2)
eq("parent moved child events", joined(childLogs.rel) .. "|" .. joined(childLogs.fixed) .. "|" .. joined(childLogs.anchor) .. "|" .. joined(childLogs.sizeOnly), "|||")
eq("parent move event count", #parentLog, 1)
eq("parent move event", parentLog[1] and parentLog[1]:find("^pos%(100,100,", 1) ~= nil, true)

-- 3) Set the same value again: the parent itself still fires as in DGS3, but children do not fire if unchanged
clearLogs()
parent:moveTo(160, 160)
parent:resizeTo(600, 400)
Sim.step(2)
eq("no-op parent events", #parentLog, 2)
eq("no-op child events", joined(childLogs.rel) .. "|" .. joined(childLogs.anchor), "|")

-- 4) Parent uses setSize with the same value; children should not have events either
clearLogs()
parent:setSize(600, 400)
Sim.step(2)
eq("same size parent events", #parentLog, 0)
eq("same size child events", joined(childLogs.rel) .. "|" .. joined(childLogs.sizeOnly), "|")

-- 5) In the handler delete a sibling, read position, then change parent size again: must not corrupt layout or loop forever
local box = dgs.dgsImage(nil, 0, 0, 200, 200, nil, false)
local kids, fired = {}, 0
for i = 1, 6 do kids[i] = dgs.dgsButton(box, "10%", (i * 10) .. "%", "50%", "5%", "k" .. i) end
Sim.step(3)
local errorsBefore = Sim.errors or 0
addEventHandler("onDgsSizeChange", kids[2].dt.element, function()
    fired = fired + 1
    for i = 3, 5 do if kids[i] then kids[i]:destroy() kids[i] = nil end end
    kids[6]:getLocalPosition()
    box:resizeTo(box:getPixelSize() + 10, 200)
end, false)
box:resizeTo(400, 200)
Sim.step(1)
eq("fired once per frame", fired, 1)
eq("reads new size", ("%g"):format((kids[6]:getPixelSize())), "205")
eq("errors in handler", (Sim.errors or 0) - errorsBefore, 0)
box:destroy()

note("resize event", bad == 0 and "全部通过" or (bad .. " 项没过"))

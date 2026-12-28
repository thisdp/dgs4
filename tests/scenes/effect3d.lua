-- Effect3D: the scroll pane's filter follows the mouse, window moves and scrolling
showCursor(true)
Sim.move(100, 100)

local function filterState(pane, label)
    local f = dgsGetProperty(pane, "filter")
    if type(f) ~= "table" then note(label, tostring(f)) return end
    note(label, dgsGetPluginType(f[1]), ("%.3f"):format(f[2] or 0), ("%.3f"):format(f[3] or 0))
end

-- The shader on the scroll pane: the last transform segment is the value after filter[2]
local function shaderState(label)
    local last
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            last = nil
        elseif o.material and o.material.transform then
            last = o
        end
    end
    if not last then note(label, "none") return end
    local t = last.material.transform
    note(label, math.floor(last.x + 0.5), math.floor(last.y + 0.5), last.w, last.h,
        ("%.3f"):format(t[1] or 0), ("%.3f"):format(t[2] or 0), ("%.3f"):format(t[3] or 0))
end

local pane = dgsCreateScrollPane(700, 400, 300, 200, false)
dgsCreateImage(0, 0, 281, 603, nil, false, pane, tocolor(80, 160, 220, 255))
Sim.step(3)

local fx = dgsCreateEffect3D(2)
note("fx", dgsGetPluginType(fx), dgsEffect3DGetRotationFactor(fx), dgsEffect3DGetAlwaysEnabled(fx))
local applied = pcall(dgsEffect3DApplyToScrollPane, fx, pane)
note("apply", applied)
Sim.step(3)
filterState(pane, "filter outside")
shaderState("shader outside")

Sim.move(900, 500)
Sim.step(3)
filterState(pane, "filter inside")
shaderState("shader inside")
shot("filtered")

Sim.move(100, 100)
Sim.step(3)
filterState(pane, "filter left")
shaderState("shader left")

dgsEffect3DSetAlwaysEnabled(fx, true)
Sim.step(3)
filterState(pane, "filter always")
shaderState("shader always")
dgsEffect3DSetRotationFactor(fx, 3)
Sim.step(3)
note("factor", dgsEffect3DGetRotationFactor(fx))
filterState(pane, "filter factor3")
shaderState("shader factor3")
dgsEffect3DSetRotationFactor(fx, 2)
dgsEffect3DSetAlwaysEnabled(fx, false)
note("settings", dgsEffect3DGetRotationFactor(fx), dgsEffect3DGetAlwaysEnabled(fx))

Sim.move(900, 500)
Sim.step(3)
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(3)
filterState(pane, "filter scrolled")
shaderState("shader scrolled")

local removed = pcall(dgsEffect3DRemoveFromScrollPane, fx)
note("remove", removed)
Sim.step(3)
filterState(pane, "filter removed")
shaderState("shader removed")

-- Put it in a window; after moving the window, the computed position must follow
local window = dgsCreateWindow(600, 300, 360, 300, "", false)
local pane2 = dgsCreateScrollPane(10, 10, 300, 200, false, window)
dgsCreateImage(0, 0, 281, 603, nil, false, pane2, tocolor(80, 160, 220, 255))
Sim.step(3)
local fx2 = dgsCreateEffect3D(2)
dgsEffect3DApplyToScrollPane(fx2, pane2)
local px, py = dgsGetPosition(pane2, false, true)
local w, h = dgsGetSize(pane2, false)
Sim.move(px + w / 2 + 10, py + h / 2)
Sim.step(3)
filterState(pane2, "window")
shaderState("shader window")
dgsSetPosition(window, 650, 360, false)
Sim.step(3)
note("window moved", dgsGetPosition(pane2, false, true))
Sim.move(px + w / 2 + 10, py + h / 2)
Sim.step(3)
filterState(pane2, "window moved")
shaderState("shader window moved")
pcall(dgsEffect3DRemoveFromScrollPane, pane2)
Sim.step(3)
filterState(pane2, "window removed")
shaderState("shader window removed")

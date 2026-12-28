-- Global postGUI: elements follow the global when they have not set their own; ones that have set their own are unaffected; drawing into a canvas is still not postGUI
local texture = dxCreateTexture(4, 4)
local unset = dgsCreateImage(100, 100, 37, 41, texture, false)
local forcedFalse = dgsCreateImage(200, 100, 43, 47, texture, false)
dgsSetPostGUI(forcedFalse, false)
local forcedTrue = dgsCreateImage(300, 100, 53, 59, texture, false)
dgsSetPostGUI(forcedTrue, true)
local cleared = dgsCreateImage(400, 100, 61, 67, texture, false)
dgsSetPostGUI(cleared, false)
dgsSetPostGUI(cleared, nil)     -- Clear own setting to go back to following global

local pane = dgsCreateScalePane(600, 100, 400, 300, false, nil, 800, 600)
local inCanvas = dgsCreateImage(10, 10, 33, 33, texture, false, pane)
dgsSetPostGUI(inCanvas, true)

local function state(tag)
    Sim.step(3)
    local flags = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then flags = {} end
        if o.kind == "image" then flags[o.w .. "x" .. o.h] = o.post and "post" or "normal" end
    end
    note(tag,
        "unset=" .. tostring(flags["37x41"]),
        "false=" .. tostring(flags["43x47"]),
        "true=" .. tostring(flags["53x59"]),
        "cleared=" .. tostring(flags["61x67"]),
        "late=" .. tostring(flags["63x71"]))
end

note("default setting", dgsGetRenderSetting("postGUI"))
state("default")
dgsSetRenderSetting("postGUI", true)
note("setting true", dgsGetRenderSetting("postGUI"))
state("global true")
local late = dgsCreateImage(500, 100, 63, 71, texture, false)
state("late created while true")
dgsSetRenderSetting("postGUI", false)
note("setting false", dgsGetRenderSetting("postGUI"))
state("global false")
dgsSetRenderSetting("postGUI", true)
state("global true again")

-- Content drawn into a scale pane canvas must not be drawn as postGUI even if it sets postGUI itself
local targetOps, targetPost, canvasImage, canvasImagePost = 0, 0, 0, 0
for _, o in ipairs(Sim.ops) do
    if o.target and o.target ~= 0 then
        targetOps = targetOps + 1
        if o.post then targetPost = targetPost + 1 end
        if o.kind == "image" and o.w == 33 and o.h == 33 then canvasImage = canvasImage + 1 end
    end
    if o.kind == "image" and o.w == 33 and o.h == 33 and o.post then canvasImagePost = canvasImagePost + 1 end
end
note("canvas", targetOps > 0, targetPost, canvasImage > 0, canvasImagePost)
note("errors", Sim.errors or 0)

-- LabelBlurEffect: blurred backing for label text; follows window movement and scrolling
-- The old dgs meta.xml did not load this plugin; for old-version comparison, the old source is executed into DGS 3 below temporarily
local createBlurTextEffect = dgsCreateBlurTextEffect
if not createBlurTextEffect then
    Sim.listed[Sim.resources.dgs.path]["plugin/labelBlurEffect.lua"] = true
    local f = assert(fileOpen(":dgs/plugin/labelBlurEffect.lua"))
    local source = fileRead(f, fileGetSize(f))
    fileClose(f)
    local fn = assert(loadstring(source, "@labelBlurEffect.lua"))
    setfenv(fn, Sim.resources.dgs.env)
    fn()
    createBlurTextEffect = Sim.resources.dgs.env.dgsCreateBlurTextEffect
end

local function blurImageState(width, height, name)
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.kind == "image" and o.w == width and o.h == height and o.material and not o.material.shader then
            list[#list + 1] = ("%d,%d"):format(math.floor(o.x + 0.5), math.floor(o.y + 0.5))
        end
    end
    note(name, table.concat(list, " | "))
end

local function blurShaderState(name)
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.material and o.material.values and o.material.values.brightness then
            list[#list + 1] = ("%.1f/%.1f"):format(o.material.values.brightness, o.material.values.intensity or 0)
        end
    end
    note(name, table.concat(list, " "))
end

local label = dgsCreateLabel(100, 100, 400, 160, "BlurText", false, nil, tocolor(255, 255, 255, 255))
local blurbox = createBlurTextEffect(label, 0, 0, 5, 1.0, 1.5)
note("types", dgsGetPluginType(blurbox), dgsGetPluginType(dgsGetProperty(label, "blurBox")), dgsGetPluginType(dgsGetProperty(label, "blurEffect")))
note("params", dgsBlurBoxGetLevel(blurbox), dgsBlurBoxGetIntensity(blurbox), dgsBlurBoxGetBrightness(blurbox))
Sim.step(3)
shot("labelblur")
blurImageState(400, 160, "root blur")
blurShaderState("root shader")

-- The old customRenderer's resize check was inverted; comparing sizes shows the difference between the two versions
dgsSetSize(label, 300, 100, false)
Sim.step(3)
local effect = dgsGetProperty(label, "blurEffect")
local res = dgsGetProperty(effect, "renderTargetResolution")
note("rt size", res and res[1], res and res[2])
note("bb size", dgsBlurBoxGetResolution(blurbox))
destroyElement(label)
note("destroyed", isElement(blurbox), isElement(effect))

-- Put it in a window; after moving the window the blur layer position must follow
local window = dgsCreateWindow(600, 300, 460, 260, "", false)
local winLabel = dgsCreateLabel(10, 10, 400, 160, "Window", false, window)
local winBlur = createBlurTextEffect(winLabel, 0, 0, 5, 1.0, 1.5)
Sim.step(3)
note("window", dgsGetPosition(winLabel, false, true))
blurImageState(400, 160, "window blur")
dgsSetPosition(window, 650, 360, false)
Sim.step(3)
note("window moved", dgsGetPosition(winLabel, false, true))
blurImageState(400, 160, "window moved blur")
destroyElement(window)

-- Put it in a scroll pane; after scrolling, the label and blur layer inside move together
local pane = dgsCreateScrollPane(0, 0, 500, 300, false)
local paneLabel = dgsCreateLabel(0, 20, 400, 160, "Pane", false, pane)
local paneBlur = createBlurTextEffect(paneLabel, 0, 0, 5, 1.0, 1.5)
dgsCreateLabel(0, 620, 400, 160, "Bottom", false, pane)
Sim.step(3)
note("pane", dgsGetPosition(paneLabel, false, true))
blurImageState(400, 160, "pane blur")
dgsScrollPaneSetScrollPosition(pane, 10, 0)
Sim.step(3)
note("pane moved", dgsGetPosition(paneLabel, false, true))
blurImageState(400, 160, "pane moved blur")

-- LabelBlurEffect：给 label 文字加模糊垫底；窗口移动、滚动时跟着走
-- 旧版 dgs 的 meta.xml 没加载这个插件；为了旧版对照，下面临时把旧源码执行进 DGS 3
local createBlurTextEffect = dgsCreateBlurTextEffect
if not createBlurTextEffect then
    local f = assert(fileOpen("../w/old_dgs/dgs/plugin/labelBlurEffect.lua"))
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

-- 旧版 customRenderer 的 resize 判断写反了；比较尺寸能看出两版差异
dgsSetSize(label, 300, 100, false)
Sim.step(3)
local effect = dgsGetProperty(label, "blurEffect")
local res = dgsGetProperty(effect, "renderTargetResolution")
note("rt size", res and res[1], res and res[2])
note("bb size", dgsBlurBoxGetResolution(blurbox))
destroyElement(label)
note("destroyed", isElement(blurbox), isElement(effect))

-- 放进窗口，移动窗口后模糊层的位置要跟着变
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

-- 放进滚动面板，滚动后面板里的标签和模糊层一起移动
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

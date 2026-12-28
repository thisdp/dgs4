-- Screenshot: full screen, specified region, relative/absolute conversion; when no region is given, capture at the image's position
local bg = dgsCreateImage(0, 0, 1, 1, nil, true, nil, tocolor(28, 64, 128, 255))
dgsCreateImage(80, 60, 560, 240, nil, false, nil, tocolor(220, 70, 50, 255))
dgsCreateImage(80, 300, 560, 240, nil, false, nil, tocolor(60, 200, 90, 255))
dgsCreateImage(80, 540, 560, 240, nil, false, nil, tocolor(230, 210, 60, 255))

local full = dgsCreateScreenSource()
dgsCreateImage(1000, 60, 480, 270, full, false)
Sim.step(4) shot("full")

local area = dgsCreateScreenSource(80, 60, 560, 480, false)
note("area pos abs", dgsScreenSourceGetUVPosition(area, false))
note("area pos rel", dgsScreenSourceGetUVPosition(area, true))
note("area size abs", dgsScreenSourceGetUVSize(area, false))
note("area size rel", dgsScreenSourceGetUVSize(area, true))
dgsCreateImage(1000, 400, 280, 240, area, false)
Sim.step(4) shot("area")

dgsScreenSourceSetUVPosition(area, 0.1, 0.2, true)
note("set pos rel", dgsScreenSourceGetUVPosition(area, true))
note("set pos abs", dgsScreenSourceGetUVPosition(area, false))
dgsScreenSourceSetUVSize(area, 200, 100, false)
note("set size abs", dgsScreenSourceGetUVSize(area, false))
note("set size rel", dgsScreenSourceGetUVSize(area, true))
Sim.step(4) shot("changed")

local rel = dgsCreateScreenSource(0.25, 0.25, 0.5, 0.25, true)
note("rel pos abs", dgsScreenSourceGetUVPosition(rel, false))
note("rel size abs", dgsScreenSourceGetUVSize(rel, false))
note("rel pos rel", dgsScreenSourceGetUVPosition(rel, true))
note("rel size rel", dgsScreenSourceGetUVSize(rel, true))
dgsCreateImage(1000, 720, 320, 160, rel, false)
Sim.step(4) shot("relative")

local partial = dgsCreateScreenSource(10, 20)
note("partial pos", dgsScreenSourceGetUVPosition(partial, false))
note("partial size", dgsScreenSourceGetUVSize(partial, false))
dgsCreateImage(600, 60, 300, 200, partial, false)
Sim.step(4) shot("partial")

dgsScreenSourceSetUVPosition(area, nil, nil, false)
dgsScreenSourceSetUVSize(area, nil, nil, false)
note("cleared pos", dgsScreenSourceGetUVPosition(area, false))
note("cleared size", dgsScreenSourceGetUVSize(area, true))
Sim.step(3) shot("cleared")

-- When no capture region is set, the position must follow window movement and scroll pane scrolling
local function drawnUV(name, width, height)
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.kind == "image" and o.w == width and o.h == height and (o.u ~= 0 or o.uw ~= 1) then
            list[#list + 1] = ("画在 %d,%d 取 %d,%d %dx%d"):format(
                math.floor(o.x + 0.5), math.floor(o.y + 0.5),
                math.floor(o.u * Sim.width + 0.5), math.floor(o.v * Sim.height + 0.5),
                math.floor(o.uw * Sim.width + 0.5), math.floor(o.vh * Sim.height + 0.5))
        end
    end
    note(name, table.concat(list, " | "))
end

local window = dgsCreateWindow(900, 60, 340, 260, "w", false)
dgsCreateImage(10, 10, 311, 199, full, false, window)
Sim.step(4) Sim.step(1) drawnUV("window", 311, 199)
dgsSetPosition(window, 200, 200, false)
Sim.step(4) Sim.step(1) drawnUV("window moved", 311, 199)

local pane = dgsCreateScrollPane(0, 0, 300, 200, false)
dgsCreateImage(0, 0, 281, 603, dgsCreateScreenSource(), false, pane)
Sim.step(4) Sim.step(1) drawnUV("pane", 281, 603)
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(4) Sim.step(1) drawnUV("pane scrolled", 281, 603)

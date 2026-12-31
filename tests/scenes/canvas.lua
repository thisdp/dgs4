-- Canvas: draw custom-renderer content into a RenderTarget and use it as an image; also tests back-end rendering.
-- The old dgsCustomTexture only refreshed the RenderTarget and never drew it, so the old version's records show no canvas drawing position.
local source = dgsCreateCustomRenderer([[
    dxDrawRectangle(0, 0, width, height, tocolor(200, 40, 40, 255))
    dxDrawRectangle(width / 4, height / 4, width / 2, height / 2, tocolor(255, 255, 255, 255))
]], 200, 120)

local function canvasOps(canvas, width, height)
    local id = Sim.info[canvas].serial
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.kind == "image" and o.material and o.material.texture == id and o.w == width and o.h == height then
            list[#list + 1] = ("画在 %d,%d target %s"):format(math.floor(o.x + 0.5), math.floor(o.y + 0.5), tostring(o.target))
        end
    end
    return table.concat(list, " | ")
end

local canvas = dgsCreateCanvas(source, 200, 120)
note("canvas", dgsGetPluginType(canvas))
dgsCreateImage(100, 100, 200, 120, canvas, false)
Sim.step(3) shot("canvas")

dgsCanvasSetBackEndFunction(canvas, [[
    dxDrawRectangle(0, 0, 50, 50, tocolor(0, 255, 0, 255))
]])
note("backend", pcall(dgsAddToBackEndRenderList, canvas))
Sim.step(3) shot("backend")
dgsRemoveFromBackEndRenderList(canvas)

-- Put it in a window; after moving the window, the draw position must follow
local window = dgsCreateWindow(900, 60, 340, 260, "", false)
local winCanvas = dgsCreateCanvas(source, 311, 199)
dgsCreateImage(10, 10, 311, 199, winCanvas, false, window)
Sim.step(4) Sim.step(1)
note("window", canvasOps(winCanvas, 311, 199))
dgsSetPosition(window, 200, 200, false)
Sim.step(4) Sim.step(1)
note("window moved", canvasOps(winCanvas, 311, 199))

-- Put it in a scroll pane; after scrolling, the draw position must also follow
local pane = dgsCreateScrollPane(0, 0, 300, 200, false)
local paneCanvas = dgsCreateCanvas(source, 281, 603)
dgsCreateImage(0, 0, 281, 603, paneCanvas, false, pane)
Sim.step(4) Sim.step(1)
note("pane", canvasOps(paneCanvas, 281, 603))
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(4) Sim.step(1)
note("pane scrolled", canvasOps(paneCanvas, 281, 603))

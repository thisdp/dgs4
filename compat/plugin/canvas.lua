--[[
================================================================================
DGS 3 compatibility: canvas (draw a drawable asset into a RenderTarget, then use it as an image)
================================================================================

The old dgsCustomTexture only refreshed the RenderTarget and did not draw the canvas onto the image, so a canvas
inside an image showed nothing. Here, after refreshing, the RenderTarget is drawn at the image's position. Back-end
callbacks are still invoked by the back-end render list in compat/plugin/customRenderer.lua.
]]
dgsRegisterPluginType("dgs-dxcanvas")
DGSI_RegisterMaterialType("dgs-dxcanvas", "texture")

local function check(canvas, name)
    if dgsGetPluginType(canvas) ~= "dgs-dxcanvas" then error(dgsGenAsrt(canvas, name, 1, "dgs-dxcanvas"), 3) end
    return dgsElementData[canvas]
end

local function isRenderSource(src)
    if isMaterial(src) then return true end
    if isElement(src) then
        local elemType = getElementType(src)
        if elemType == "render-target-texture" or elemType == "screen-source-texture" then return true end
    end
    return dgsGetPluginType(src) == "dgs-dxcustomrenderer"
end

g_DGSCanvasIndex = 0

function dgsCreateCanvas(renderSource, w, h)
    if not isRenderSource(renderSource) then
        error(dgsGenAsrt(renderSource, "dgsCreateCanvas", 1, "material/dgs-dxcustomrenderer"), 2)
    end
    if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateCanvas", 2, "number"), 2) end
    if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateCanvas", 3, "number"), 2) end
    local canvas = dgsCreateRenderTarget(w, h, true)
    dgsElementData[canvas] = {
        blendMode = "blend",
        renderSource = renderSource,
        resolution = { w, h },
    }
    dgsSetType(canvas, "dgs-dxcanvas")
    dgsSetData(canvas, "asPlugin", "dgs-dxcanvas")
    dgsSetData(canvas, "disableCustomTexture", false)
    dgsTriggerEvent("onDgsPluginCreate", canvas, sourceResource)
    return canvas
end

function dgsCanvasSetBackEndFunction(canvas, fncStr)
    check(canvas, "dgsCanvasSetBackEndFunction")
    local fnc
    if type(fncStr) == "function" then
        fnc = fncStr
    elseif type(fncStr) == "string" then
        local err
        fnc, err = loadstring("local self = ...\n" .. fncStr)
        if not fnc then
            error(dgsGenAsrt(fncStr, "dgsCanvasSetBackEndFunction", 2, nil, nil, nil, "Failed to load function:" .. tostring(err)), 2)
        end
    else
        error(dgsGenAsrt(fncStr, "dgsCanvasSetBackEndFunction", 2, "string"), 2)
    end
    return dgsSetData(canvas, "canvasBackEnd", fnc)
end

function dgsCanvasRender(canvas)
    local data = dgsElementData[canvas]
    if not data then return end
    local resolution = data.resolution
    dxSetRenderTarget(canvas, true)
    dgsDrawImage(0, 0, resolution[1], resolution[2], data.renderSource)
    dxSetRenderTarget()
end

-- After the image moves, the position must follow, so use dgsDrawCall to draw at playback time
local function draw(canvas, area)
    local x, y, w, h, rotation, rotationX, rotationY, color, postGUI = unpack(area)
    dgsCanvasRender(canvas)
    dxDrawImage(x, y, w, h, canvas, rotation, rotationX, rotationY, color, postGUI)
end

dgsCustomTexture["dgs-dxcanvas"] = function(posX, posY, width, height, _, _, _, _, image, rotation, rotationX, rotationY, color, postGUI)
    dgsDrawCall(draw, image, {
        posX, posY, width, height,
        rotation or 0, rotationX or 0, rotationY or 0, color or 0xFFFFFFFF, postGUI or false,
    })
end

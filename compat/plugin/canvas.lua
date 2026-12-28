--[[
================================================================================
兼容 DGS 3：画布（把一张可绘制素材画进 RenderTarget，再当图片用）
================================================================================

旧版的 dgsCustomTexture 只刷新 RenderTarget，没有把画布画到图片上，所以 canvas
放在图片里看不到东西。这里刷新后会把 RenderTarget 按图片的位置画出来。后端
回调仍由 compat/plugin/customRenderer.lua 的后端渲染列表调用。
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

-- 图片移动后位置要跟着变，所以用 dgsDrawCall 在播放时再画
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

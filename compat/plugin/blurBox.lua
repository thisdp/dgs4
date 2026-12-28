--[[
================================================================================
DGS 3 compatibility: blur box (used as an image: draws what is behind it, or a given texture, after blurring)
================================================================================
]]
dgsRegisterPluginType("dgs-dxblurbox")

local FACTOR = 1 / 2            -- Scale the screen down to half first, then blur
local screenW, screenH = guiGetScreenSize()
local screenSource

local function check(box, name)
    if dgsGetPluginType(box) ~= "dgs-dxblurbox" then error(dgsGenAsrt(box, name, 1, "dgs-dxblurbox"), 3) end
    return dgsElementData[box]
end

-- The screen is captured once per frame before the UI is drawn and shared by all blur boxes; captured only when a blur box is being drawn.
-- Those with updateScreenSource true capture again before drawing, so the DGS UI below them is blurred too
local used, captured = false, false
gBeforeRender[#gBeforeRender + 1] = function()
    captured = used and isElement(screenSource)
    if captured then dxUpdateScreenSource(screenSource, true) end
    used = false
end

-- Content differs every frame, so run it at draw time (dgsDrawCall)
local function draw(box, area)
    local data = dgsElementData[box]
    if not data or not isElement(data.bufferRTV) then return end
    local x, y, w, h, color, postGUI = unpack(area)
    local shaders, size = data.shaders, data.resolution
    dxSetBlendMode("add")
    if data.sourceTexture then
        dxSetShaderValue(shaders[1], "screenSource", data.sourceTexture)
        dxSetRenderTarget(data.bufferRTH, true)
        dxDrawImage(0, 0, size[1], size[2], shaders[1])
    else
        if data.updateScreenSource or not captured then dxUpdateScreenSource(screenSource, true) end
        used, captured = true, true
        dxSetShaderValue(shaders[1], "screenSource", screenSource)
        dxSetRenderTarget(data.bufferRTH, true)
        dxDrawImageSection(0, 0, size[1], size[2], x * FACTOR, y * FACTOR, w * FACTOR, h * FACTOR, shaders[1])
    end
    dxSetShaderValue(shaders[2], "screenSource", data.bufferRTH)
    dxSetRenderTarget(data.bufferRTV, true)
    dxDrawImage(0, 0, size[1], size[2], shaders[2])
    dxSetRenderTarget()
    local image = data.bufferRTV
    if data.filter and isElement(data.filter) then
        dxSetShaderValue(data.filter, "sourceTexture", image)
        dxSetShaderValue(data.filter, "textureLoad", true)
        image = data.filter
    end
    dxSetBlendMode("blend")
    dxDrawImage(x, y, w, h, image, 0, 0, 0, color, postGUI or false)
end
dgsCustomTexture["dgs-dxblurbox"] = function(x, y, w, h, _, _, _, _, box, _, _, _, color, postGUI)
    dgsDrawCall(draw, box, { x, y, w, h, color, postGUI })
end

local function makeShaders(box, data, level)
    dgsDestroyAttached(data.shaders)
    local macros = { MACRO_IsHorizontal = 1, MACRO_Level = level }
    data.shaders = { dxCreateShader("compat/plugin/shaders/blurBox.fx", macros), dxCreateShader("compat/plugin/shaders/blurBox.fx", { MACRO_Level = level }) }
    data.level = level
    for i = 1, 2 do
        dgsAttachToAutoDestroy(data.shaders[i], box, i)
        if data.intensity then dxSetShaderValue(data.shaders[i], "intensity", data.intensity) end
        if data.brightness then dxSetShaderValue(data.shaders[i], "brightness", data.brightness) end
    end
end

function dgsCreateBlurBox(w, h, sourceTexture, level)
    if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateBlurBox", 1, "number"), 2) end
    if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateBlurBox", 2, "number"), 2) end
    local box = createElement("dgs-dxblurbox")
    dgsSetData(box, "asPlugin", "dgs-dxblurbox")
    local data = dgsElementData[box]
    data.intensity, data.blendMode = 1, "blend"
    if isElement(sourceTexture) then
        data.sourceTexture = sourceTexture
    elseif not isElement(screenSource) then
        screenSource = dxCreateScreenSource(screenW * FACTOR, screenH * FACTOR)
    end
    makeShaders(box, data, math.floor(tonumber(level) or 5))
    dgsBlurBoxSetResolution(box, w, h)
    dgsTriggerEvent("onDgsPluginCreate", box, sourceResource)
    return box
end

function dgsBlurBoxSetResolution(box, w, h)
    local data = check(box, "dgsBlurBoxSetResolution")
    for index, key in ipairs({ "bufferRTH", "bufferRTV" }) do
        if isElement(data[key]) then destroyElement(data[key]) end
        data[key] = dxCreateRenderTarget(w, h, true)
        if data[key] then
            dxSetTextureEdge(data[key], "mirror")
            dgsAttachToAutoDestroy(data[key], box, index + 2)
        end
    end
    data.resolution = { w, h }
    return true
end
function dgsBlurBoxGetResolution(box)
    local size = check(box, "dgsBlurBoxGetResolution").resolution
    return size[1], size[2]
end

function dgsBlurBoxSetLevel(box, level)
    local data = check(box, "dgsBlurBoxSetLevel")
    if type(level) ~= "number" or level < 0 or level > 15 then error(dgsGenAsrt(level, "dgsBlurBoxSetLevel", 2, "number", "0~15"), 2) end
    makeShaders(box, data, math.floor(level))
    return true
end
function dgsBlurBoxGetLevel(box) return check(box, "dgsBlurBoxGetLevel").level end

for method, key in pairs({ Intensity = "intensity", Brightness = "brightness" }) do
    _G["dgsBlurBoxSet" .. method] = function(box, value)
        local data = check(box, "dgsBlurBoxSet" .. method)
        if type(value) ~= "number" then error(dgsGenAsrt(value, "dgsBlurBoxSet" .. method, 2, "number"), 2) end
        data[key] = value
        dxSetShaderValue(data.shaders[1], key, value)
        dxSetShaderValue(data.shaders[2], key, value)
        return true
    end
    _G["dgsBlurBoxGet" .. method] = function(box) return check(box, "dgsBlurBoxGet" .. method)[key] or 1 end
end

function dgsBlurBoxSetFilter(box, shader)
    check(box, "dgsBlurBoxSetFilter").filter = shader
    return true
end
function dgsBlurBoxSetTexture(box, texture)
    check(box, "dgsBlurBoxSetTexture").sourceTexture = texture or nil
    if not texture and not isElement(screenSource) then screenSource = dxCreateScreenSource(screenW * FACTOR, screenH * FACTOR) end
    return true
end
function dgsBlurBoxGetTexture(box) return check(box, "dgsBlurBoxGetTexture").sourceTexture or false end

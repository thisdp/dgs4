--[[
================================================================================
DGS 3 compatibility: custom drawing (used as an image; runs the given code when drawing)
================================================================================
]]
dgsRegisterPluginType("dgs-dxcustomrenderer")

local HEAD = "local posX,posY,width,height,self,rotation,rotationCenterOffsetX,rotationCenterOffsetY,color,postGUI = ...\n"

local function check(handle, name)
    local data = dgsElementData[handle]
    if not data or not isElement(handle) or getElementType(handle) ~= "dgs-dxcustomrenderer" then
        error(dgsGenAsrt(handle, name, 1, "dgs-dxcustomrenderer"), 3)
    end
    return data
end
local function compile(code, name, head)
    if type(code) == "function" then return code end
    if type(code) ~= "string" then error(dgsGenAsrt(code, name, 2, "string"), 3) end
    local fn, err = loadstring(head .. code)
    if not fn then error("[DGS]Bad argument @'" .. name .. "' at argument 2, failed to load function: " .. tostring(err), 3) end
    return fn
end

-- Content may differ every frame, so run it every frame
local function run(handle, a)
    local data = dgsElementData[handle]
    if data and data.customRenderer then data.customRenderer(a[1], a[2], a[3], a[4], handle, a[5], a[6], a[7], a[8], a[9]) end
end
local function drawer(x, y, w, h, _, _, _, _, handle, rotation, rx, ry, color, postGUI)
    dgsDrawCall(run, handle, { x, y, w, h, rotation or 0, rx or 0, ry or 0, color, postGUI or false })
end
dgsCustomTexture["dgs-dxcustomrenderer"] = drawer
dgsCustomTexture["dgs-dxnineslice"] = drawer

function dgsCreateCustomRenderer(code, width, height, useRT)
    local handle = createElement("dgs-dxcustomrenderer")
    dgsSetData(handle, "asPlugin", "dgs-dxcustomrenderer")
    if code then dgsCustomRendererSetFunction(handle, code) end
    if useRT then
        dgsSetData(handle, "useRenderTarget", true)
        dgsCustomRendererSetRenderTargetSize(handle, width, height)
    end
    dgsTriggerEvent("onDgsCreate", handle, sourceResource or resource)
    return handle
end
function dgsCustomRendererSetFunction(handle, code)
    check(handle, "dgsCustomRendererSetFunction").customRenderer = compile(code, "dgsCustomRendererSetFunction", HEAD)
    return true
end
function dgsCustomRendererSetBackEndFunction(handle, code)
    check(handle, "dgsCustomRendererSetBackEndFunction").customRendererBackEnd = compile(code, "dgsCustomRendererSetBackEndFunction", "local self = ...\n")
    return true
end
function dgsCustomRendererSetRenderTargetSize(handle, width, height)
    local data = check(handle, "dgsCustomRendererSetRenderTargetSize")
    if isElement(data.renderTarget) then destroyElement(data.renderTarget) end
    data.renderTarget, data.renderTargetResolution = nil, { width or 0, height or 0 }
    if (width or 0) > 0 and (height or 0) > 0 then
        data.renderTarget = dxCreateRenderTarget(width, height, true)
        dgsAttachToAutoDestroy(data.renderTarget, handle, -1)
    end
    return true
end
function dgsCustomRendererGetRenderTargetSize(handle)
    local size = check(handle, "dgsCustomRendererGetRenderTargetSize").renderTargetResolution or { 0, 0 }
    return size[1], size[2]
end
function dgsCustomRendererGetRenderTarget(handle) return check(handle, "dgsCustomRendererGetRenderTarget").renderTarget or false end

-- The part executed before the UI is drawn. The old version had one shared list for all types with back-end functions; canvas is included here too
local backEnd = {}
local backEndKeys = { ["dgs-dxcustomrenderer"] = "customRendererBackEnd", ["dgs-dxcanvas"] = "canvasBackEnd" }
local function backEndKey(handle)
    return backEndKeys[dgsGetPluginType(handle)] or backEndKeys[dgsGetType(handle)]
end
function dgsAddToBackEndRenderList(handle)
    if not backEndKey(handle) then
        error(dgsGenAsrt(handle, "dgsAddToBackEndRenderList", 1, nil, nil, nil,
            "Type " .. tostring(dgsGetPluginType(handle)) .. " (" .. tostring(dgsGetType(handle)) .. ") doesn't have back-end renderer"), 3)
    end
    if not table.find(backEnd, handle) then backEnd[#backEnd + 1] = handle end
    return true
end
function dgsRemoveFromBackEndRenderList(handle)
    local index = table.find(backEnd, handle)
    if index then table.remove(backEnd, index) end
    return true
end
gBeforeRender[#gBeforeRender + 1] = function()
    for i = #backEnd, 1, -1 do
        local handle = backEnd[i]
        if not isElement(handle) then
            table.remove(backEnd, i)
        else
            local data = dgsElementData[handle]
            local key = data and backEndKey(handle)
            if key and data[key] then data[key](handle) end
        end
    end
end

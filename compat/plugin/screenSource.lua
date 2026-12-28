--[[
================================================================================
DGS 3 compatibility: screenshot (used as an image: capture part of the screen, or the screen content at the image's position)
================================================================================

The old dgsScreenSourceSetUVSize type check was written as dgs-dxblurbox; it is restored to
dgs-dxscreensource here. The shared screenshot is updated only on frames where a screen source is drawn; with no capture
area set, the captured position is computed at playback, following window moves and scrolling.
]]
dgsRegisterPluginType("dgs-dxscreensource")
GlobalScreenSource = false
GlobalScreenSourceWidthFactor = 1
GlobalScreenSourceHeightFactor = 1

DGSI_RegisterMaterialType("dgs-dxscreensource","texture")

local function check(ss, name)
    if dgsGetPluginType(ss) ~= "dgs-dxscreensource" then error(dgsGenAsrt(ss, name, 1, "dgs-dxscreensource"), 3) end
    return dgsElementData[ss]
end

-- The old version used sW, sH maintained by the main program; in DGS 4 the current resolution is read directly
local function screenSize()
    local sw, sh = guiGetScreenSize()
    return sw * GlobalScreenSourceWidthFactor, sh * GlobalScreenSourceHeightFactor
end

local used, captured = false, false
gBeforeRender[#gBeforeRender + 1] = function()
    captured = used and isElement(GlobalScreenSource)
    if captured then dxUpdateScreenSource(GlobalScreenSource, true) end
    used = false
end

function dgsCreateScreenSource(uPos,vPos,uSize,vSize,relative)
    local ss = createElement("dgs-dxscreensource")
    dgsSetData(ss,"asPlugin","dgs-dxscreensource")
    if not uPos or not vPos or not uSize or not vSize then
        dgsSetData(ss,"uvPos",{nil,nil,false})
        dgsSetData(ss,"uvSize",{nil,nil,false})
    else
        dgsSetData(ss,"uvPos",{uPos,vPos,relative or false})
        dgsSetData(ss,"uvSize",{uSize,vSize,relative or false})
    end
    dgsTriggerEvent("onDgsPluginCreate",ss,sourceResource)
    if not isElement(GlobalScreenSource) then
        local sw,sh = screenSize()
        GlobalScreenSource = dxCreateScreenSource(sw,sh)
    end
    dgsSetData(ss, "screenSourceTexture", GlobalScreenSource)

    return ss
end

function dgsScreenSourceSetUVPosition(ss,uPos,vPos,relative)
    check(ss, "dgsScreenSourceSetUVPosition")
    dgsSetData(ss,"uvPos",{uPos,vPos,relative or false})
    return true
end

function dgsScreenSourceGetUVPosition(ss,relative)
    local data = check(ss, "dgsScreenSourceGetUVPosition")
    relative = relative or false
    local uvPos = data.uvPos
    if uvPos[1] and uvPos[2] then
        if relative then
            if uvPos[3] == relative then
                return uvPos[1],uvPos[2]
            else
                local sw,sh = screenSize()
                return uvPos[1]/sw,uvPos[2]/sh
            end
        else
            if uvPos[3] == relative then
                return uvPos[1],uvPos[2]
            else
                local sw,sh = screenSize()
                return uvPos[1]*sw,uvPos[2]*sh
            end
        end
    end
    return false,false
end

function dgsScreenSourceSetUVSize(ss,uSize,vSize,relative)
    check(ss, "dgsScreenSourceSetUVSize")
    dgsSetData(ss,"uvSize",{uSize,vSize,relative or false})
    return true
end

function dgsScreenSourceGetUVSize(ss,relative)
    local data = check(ss, "dgsScreenSourceGetUVSize")
    relative = relative or false
    local uvSize = data.uvSize
    if uvSize[1] and uvSize[2] then
        if relative then
            if uvSize[3] == relative then
                return uvSize[1],uvSize[2]
            else
                local sw,sh = screenSize()
                return uvSize[1]/sw,uvSize[2]/sh
            end
        else
            if uvSize[3] == relative then
                return uvSize[1],uvSize[2]
            else
                local sw,sh = screenSize()
                return uvSize[1]*sw,uvSize[2]*sh
            end
        end
    end
    return false,false
end

-- After the image moves, coordinates must follow, so use dgsDrawCall to compute the capture position at playback
local function draw(ss, area)
    local data = dgsElementData[ss]
    if not data or not isElement(GlobalScreenSource) then return end
    local x, y, w, h, rotation, rotationX, rotationY, color, postGUI = unpack(area)
    if not captured then dxUpdateScreenSource(GlobalScreenSource, true) end
    used, captured = true, true
    local uvPos = data.uvPos
    local uvSize = data.uvSize
    if uvPos[1] and uvPos[2] and uvSize[1] and uvSize[2] then
        local uPos,vPos = uvPos[3] and uvPos[1]*GlobalScreenSourceWidthFactor or uvPos[1], uvPos[3] and uvPos[2]*GlobalScreenSourceHeightFactor or uvPos[2]
        local uSize,vSize = uvSize[3] and uvSize[1]*GlobalScreenSourceWidthFactor or uvSize[1], uvSize[3] and uvSize[2]*GlobalScreenSourceHeightFactor or uvSize[2]
        dxDrawImageSection(x,y,w,h,uPos,vPos,uSize,vSize,GlobalScreenSource,rotation,rotationX,rotationY,color,postGUI)
    else
        dxDrawImageSection(x,y,w,h,x*GlobalScreenSourceWidthFactor,y*GlobalScreenSourceHeightFactor,w*GlobalScreenSourceWidthFactor,h*GlobalScreenSourceHeightFactor,GlobalScreenSource,rotation,rotationX,rotationY,color,postGUI)
    end
end

dgsCustomTexture["dgs-dxscreensource"] = function(posX,posY,width,height,_,_,_,_,image,rotation,rotationX,rotationY,color,postGUI)
    dgsDrawCall(draw, image, {posX,posY,width,height,rotation,rotationX,rotationY,color,postGUI})
end

--[[
================================================================================
兼容 DGS 3：屏幕截图（当图片用：截取屏幕的一部分，或图片所在位置的屏幕内容）
================================================================================

旧版 dgsScreenSourceSetUVSize 的类型检查写成了 dgs-dxblurbox，这里改回
dgs-dxscreensource。共享截图的更新改成只在有屏幕源要画的帧更新；没设截取
区域时，取的位置在播放时计算，跟着窗口移动和滚动。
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

-- 旧版用主程序维护的 sW、sH；DGS 4 里直接取当前分辨率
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

-- 图片移动后坐标要跟着变，所以用 dgsDrawCall 在播放时再算截取位置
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

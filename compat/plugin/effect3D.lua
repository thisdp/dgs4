--[[
================================================================================
DGS 3 compatibility: Effect3D (turns the scroll pane's contents into a shader that tilts with the mouse)
================================================================================

The old version used the scroll pane's filter table and the onDgsElementRender event to compute the tilt. DGS 4's scroll
pane already has filter and renderEventCall; here only the event registration is changed to dgsAddEventHandler.
]]
dgsRegisterPluginType("dgs-dxeffect3d")

local effect3DShader = [[
texture sourceTexture;
technique effect3D {
    pass p0 {
        Texture[0] = sourceTexture;
    }
}
]]

local function checkEffect3D(effect3d, name)
    if dgsGetPluginType(effect3d) ~= "dgs-dxeffect3d" then
        error(dgsGenAsrt(effect3d, name, 1, "plugin dgs-dxeffect3d"), 3)
    end
    return dgsElementData[effect3d]
end

function dgsCreateEffect3D(rotFactor)
    local effect3d = dxCreateShader(effect3DShader)
    if not effect3d then return false end
    dgsSetData(effect3d, "asPlugin", "dgs-dxeffect3d")
    dgsSetData(effect3d, "rotFactor", rotFactor or 2)
    dgsSetData(effect3d, "alwaysEnable", false)
    dgsSetData(effect3d, "applyToScrollPane", nil)
    dgsTriggerEvent("onDgsPluginCreate", effect3d, sourceResource)
    return effect3d
end

function dgsEffect3DMouseMoveCheck()
    local sp = source
    local filter = dgsElementData[sp].filter
    if type(filter) ~= "table" or not isElement(filter[1]) then
        dgsEffect3DRemoveFromScrollPane(sp)
        return false
    end
    local alwaysEnable = dgsElementData[filter[1]].alwaysEnable
    if not isCursorShowing() then return false end
    if dgsIsMouseWithinGUI(sp) or alwaysEnable then
        local x,y = dgsGetCursorPosition()
        local spx,spy = dgsGetPosition(sp,false,true)
        local w,h = dgsGetSize(sp,false)
        local rotFactor = dgsElementData[filter[1]].rotFactor
        local dx,dy = (spx+w/2)-x,(spy+h/2)-y
        filter[2],filter[3] = -dx/w*rotFactor,dy/h*rotFactor
    end
end

function dgsEffect3DApplyToScrollPane(effect3d, scrollpane)
    checkEffect3D(effect3d, "dgsEffect3DApplyToScrollPane")
    if dgsGetType(scrollpane) ~= "dgs-dxscrollpane" then
        error(dgsGenAsrt(scrollpane, "dgsEffect3DApplyToScrollPane", 2, "dgs-dxscrollpane"), 3)
    end
    dgsEffect3DRemoveFromScrollPane(effect3d)
    dgsSetData(effect3d, "applyToScrollPane", scrollpane)
    dgsSetData(scrollpane, "filter", {effect3d,0,0,0,0,0})
    dgsSetData(scrollpane, "enableFullEnterLeaveCheck", true)
    dgsSetData(scrollpane, "renderEventCall", true)
    dgsAddEventHandler("onDgsElementRender", scrollpane, dgsEffect3DMouseMoveCheck, true)
    return true
end

function dgsEffect3DRemoveFromScrollPane(effect3d)
    if dgsGetPluginType(effect3d) == "dgs-dxeffect3d" then
        local sp = dgsElementData[effect3d].applyToScrollPane
        if sp and dgsGetType(sp) == "dgs-dxscrollpane" then
            dgsRemoveEventHandler("onDgsElementRender", sp, dgsEffect3DMouseMoveCheck)
            dgsSetData(sp, "renderEventCall", false)
            dgsSetData(sp, "enableFullEnterLeaveCheck", false)
            dgsSetData(sp, "filter", nil)
        end
        dgsSetData(effect3d, "applyToScrollPane", nil)
        return true
    elseif dgsGetType(effect3d) == "dgs-dxscrollpane" then
        local sp = effect3d
        local filter = dgsElementData[sp].filter
        if type(filter) == "table" and isElement(filter[1]) then
            dgsSetData(filter[1], "applyToScrollPane", nil)
        end
        dgsRemoveEventHandler("onDgsElementRender", sp, dgsEffect3DMouseMoveCheck)
        dgsSetData(sp, "renderEventCall", false)
        dgsSetData(sp, "enableFullEnterLeaveCheck", false)
        return dgsSetData(sp, "filter", nil)
    end
    return false
end

function dgsEffect3DSetRotationFactor(effect3d, rotFactor)
    checkEffect3D(effect3d, "dgsEffect3DSetRotationFactor")
    assert(type(rotFactor) == "number", "Bad argument @dgsEffect3DSetRotationFactor at argument 2, expect number got " .. type(rotFactor))
    return dgsSetData(effect3d, "rotFactor", rotFactor)
end

function dgsEffect3DGetRotationFactor(effect3d)
    return checkEffect3D(effect3d, "dgsEffect3DGetRotationFactor").rotFactor
end

function dgsEffect3DSetAlwaysEnabled(effect3d, state)
    checkEffect3D(effect3d, "dgsEffect3DSetAlwaysEnabled")
    assert(type(state) == "boolean", "Bad argument @dgsEffect3DSetAlwaysEnabled at argument 2, expect boolean got " .. type(state))
    return dgsSetData(effect3d, "alwaysEnable", state)
end

function dgsEffect3DGetAlwaysEnabled(effect3d)
    return checkEffect3D(effect3d, "dgsEffect3DGetAlwaysEnabled").alwaysEnable
end

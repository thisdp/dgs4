--[[
================================================================================
DGS 3 compatibility: masking (rounded corners / texture mask / color inversion, etc.; returns a Shader element)
================================================================================

dgsCreateMask returned a Shader with asPlugin = "dgs-dxmask", and images drew it directly
as a texture source; here the same interface and Shader parameters are kept, with only the .fx path moved to the compat directory.
]]
dgsRegisterPluginType("dgs-dxmask")

local MASK_SHADERS = {
    circle = "compat/plugin/shaders/mask-Circle.fx",
    backgroundFilter = "compat/plugin/shaders/mask-BackGroundFilter.fx",
    colorInverter = "compat/plugin/shaders/mask-ColorInverter.fx",
}

local function check(mask, name)
    if dgsGetPluginType(mask) ~= "dgs-dxmask" then error(dgsGenAsrt(mask, name, 1, "dgs-dxmask"), 3) end
    return dgsElementData[mask]
end

function dgsCreateMask(texture1, texture2, settings)
    settings = settings or {}
    if isMaterial(texture1) ~= "texture" then error(dgsGenAsrt(texture1, "dgsCreateMask", 1, "texture"), 2) end
    local tex2Type = dgsGetType(texture2)
    local maskResult
    if tex2Type == "string" then
        local shaderPath = MASK_SHADERS[texture2]
        if not shaderPath then
            error(dgsGenAsrt(texture2, "dgsCreateMask", 2, "texture", nil, nil, "unsupported type"), 2)
        end
        maskResult = dxCreateShader(shaderPath)
        if not maskResult then return false end
        dgsSetData(maskResult, "sourceTexture", texture1)
        dxSetShaderValue(maskResult, "sourceTexture", texture1)
        for key, value in pairs(settings) do
            dxSetShaderValue(maskResult, key, value)
            dgsSetData(maskResult, key, value)
        end
        dgsSetData(maskResult, "asPlugin", "dgs-dxmask")
        dgsTriggerEvent("onDgsPluginCreate", maskResult, sourceResource)
    elseif tex2Type == "texture" or tex2Type == "svg" then
        maskResult = dxCreateShader("compat/plugin/shaders/maskTexture.fx")
        if not maskResult then return false end
        dgsSetData(maskResult, "sourceTexture", texture1)
        dxSetShaderValue(maskResult, "sourceTexture", texture1)
        dgsSetData(maskResult, "maskTexture", texture2)
        dxSetShaderValue(maskResult, "maskTexture", texture2)
        dgsSetData(maskResult, "asPlugin", "dgs-dxmask")
        dgsTriggerEvent("onDgsPluginCreate", maskResult, sourceResource)
    elseif tex2Type == "shader" then
        maskResult = texture2
        for key, value in pairs(settings) do
            dxSetShaderValue(maskResult, key, value)
            dgsSetData(maskResult, key, value)
        end
        dgsSetData(maskResult, "asPlugin", "dgs-dxmask")
        dgsTriggerEvent("onDgsPluginCreate", maskResult, sourceResource)
    end
    return maskResult
end

function dgsMaskSetTexture(mask, texture)
    check(mask, "dgsMaskSetTexture")
    dxSetShaderValue(mask, "sourceTexture", texture)
    return dgsSetData(mask, "sourceTexture", texture)
end

function dgsMaskGetTexture(mask)
    return check(mask, "dgsMaskGetTexture").sourceTexture
end

function dgsMaskGetSetting(mask, settingName)
    return check(mask, "dgsMaskGetSetting")[settingName]
end

function dgsMaskSetSetting(mask, settingName, value)
    check(mask, "dgsMaskSetSetting")
    dgsSetData(mask, settingName, value)
    dxSetShaderValue(mask, settingName, value)
    return true
end

function dgsMaskCenterTexturePosition(mask, w, h)
    check(mask, "dgsMaskCenterTexturePosition")
    local ratio = w / h
    local scaleW, scaleH = (ratio > 1 and ratio or 1), (1 / ratio > 1 and 1 / ratio or 1)
    dgsMaskSetSetting(mask, "offset", { scaleW / 2 - 0.5, scaleH / 2 - 0.5, 1 })
end

function dgsMaskAdaptTextureSize(mask, w, h)
    check(mask, "dgsMaskAdaptTextureSize")
    local ratio = w / h
    local scaleW, scaleH = (ratio > 1 and ratio or 1), (1 / ratio > 1 and 1 / ratio or 1)
    dgsMaskSetSetting(mask, "scale", { scaleW, scaleH, 1 })
end

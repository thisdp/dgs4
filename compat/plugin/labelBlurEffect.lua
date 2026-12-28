--[[
================================================================================
兼容 DGS 3：标签文字模糊垫底（先把文字画进 RenderTarget，再用 BlurBox 模糊）
================================================================================

旧版把渲染函数挂在 label.functions 上；DGS 4 的 label 用 customRenderers.preRender。
旧版在 functionRunBefore=true 时实际是画在文字之后（变量名和真实顺序反了），
这里按本意画在清晰文字下面。标签尺寸变化时才重建 RT 和 BlurBox。
]]

local function drawLabelText(posX, posY, width, height, self)
    local data = dgsElementData[self]
    if not data then return end
    local label = data.parentLabel
    local renderTarget = data.renderTarget
    if not renderTarget or not label or not label.dt then return end
    local dt = label.dt
    local rtSize = data.renderTargetResolution or { width, height }
    dxSetRenderTarget(renderTarget, true)
    if type(dt.text) == "string" and dt.text ~= "" then
        local textSize = dt.textSize or { 1, 1 }
        local alignment = dt.alignment or { "left", "top" }
        local rotationCenter = dt.textRotationCenter
        local textOffset = dt.textOffset
        local offsetX, offsetY = 0, 0
        if type(textOffset) == "table" then offsetX, offsetY = textOffset[1] or 0, textOffset[2] or 0 end
        local centerX, centerY = 0, 0
        if type(rotationCenter) == "table" then centerX, centerY = rotationCenter[1] or 0, rotationCenter[2] or 0 end
        dxDrawText(dt.text, 0, 0, rtSize[1], rtSize[2], dt.textColor, textSize[1], textSize[2], dt.font,
            alignment[1], alignment[2], dt.clip, dt.wordBreak, false, dt.colorCoded, dt.subPixelPositioning,
            dt.textRotation, offsetX + centerX, offsetY + centerY)
    end
    dxSetRenderTarget()
end

function dgsCreateBlurTextEffect(label, offsetx, offsety, level, intensity, brightness)
    -- 导出函数传进来的是 MTA 元素，这里换回 DGS 4 的 label 实例
    local labelInstance = dgsResolveInstanceStrict(label)
    if labelInstance and labelInstance.dt and labelInstance.dt.element then
        labelInstance = gElementsByMTAElement[labelInstance.dt.element] or labelInstance
    end
    if not labelInstance or not labelInstance.dt or labelInstance.dt.type ~= "dgs-label" then
        error(dgsGenAsrt(label, "dgsCreateBlurTextEffect", 1, "dgs-dxlabel"), 2)
    end
    local w, h = dgsGetSize(labelInstance)
    w, h = math.floor(w), math.floor(h)
    local customRenderer = dgsCreateCustomRenderer(drawLabelText, w, h, true)
    local renderTarget = dgsCustomRendererGetRenderTarget(customRenderer)
    local blurbox = dgsCreateBlurBox(w, h, renderTarget, level)
    if intensity then dgsBlurBoxSetIntensity(blurbox, intensity) end
    if brightness then dgsBlurBoxSetBrightness(blurbox, brightness) end
    dgsSetData(customRenderer, "parentLabel", labelInstance)
    dgsSetData(labelInstance, "blurBox", blurbox)
    dgsSetData(labelInstance, "blurEffect", customRenderer)

    local rtW, rtH = w, h
    local function renderBlur(x, y, width, height, element)
        width, height = math.floor(width), math.floor(height)
        if width <= 0 or height <= 0 then return end
        if width ~= rtW or height ~= rtH or not isElement(dgsCustomRendererGetRenderTarget(customRenderer)) then
            rtW, rtH = width, height
            dgsCustomRendererSetRenderTargetSize(customRenderer, width, height)
            dgsBlurBoxSetResolution(blurbox, width, height)
            dgsBlurBoxSetTexture(blurbox, dgsCustomRendererGetRenderTarget(customRenderer))
        end
        dgsDrawImage(x, y, width, height, customRenderer)
        dgsDrawImage(x, y, width, height, blurbox)
    end
    labelInstance:setCustomPreRender(renderBlur)
    dgsAttachToAutoDestroy(customRenderer, labelInstance)
    dgsAttachToAutoDestroy(blurbox, labelInstance)
    return blurbox
end

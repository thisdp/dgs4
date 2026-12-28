--[[
================================================================================
DGS 3 compatibility: blurred backing for label text (draw the text into a RenderTarget first, then blur with BlurBox)
================================================================================

The old version attached the render function to label.functions; DGS 4's label uses customRenderers.preRender.
The old version actually drew after the text when functionRunBefore=true (the variable name was opposite to the real order);
here it is drawn under the sharp text as intended. The RT and BlurBox are rebuilt only when the label size changes.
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
    -- Exported functions receive MTA elements; convert back to the DGS 4 label instance here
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

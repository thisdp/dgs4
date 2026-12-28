--[[
================================================================================
DGS4 3D text: text at a point in the world, smaller when farther
================================================================================

At 50 meters from the camera it is the size written in textSize; when fixTextSize is true it is the same size regardless of distance.
]]
dgsNeed("dgsElement3D")

local shadow = {}           -- Shadow scaled by distance, refilled on every draw

class "dgs3DText" { extends = { dgsElement3D },
    dgs3DText = function(self, x, y, z, text, color, font, scaleX, scaleY, maxDistance, colorCoded)
        dgsElement3D.dgsElement3D(self, "dgs-3dtext", x, y, z, maxDistance)
        local style = self:useStyle("text3D")
        local dt = self.dt
        dt.color = color or 0xFFFFFFFF
        dt.colorCoded = colorCoded or false
        dt.textSize, dt.textOffset = { scaleX or 1, scaleY or scaleX or 1 }, { 0, 0 }
        dt.alignment, dt.fixTextSize = { "center", "center" }, false
        dt.subPixelPositioning = true
        if font then dt.font = font elseif style and style.font then dt.styleFont = style.font end
        dgsAttachToResourceTranslation(self)
        self:setText(text or "")
        return self
    end,

    drawScreen = function(self, distance, alpha)
        local x, y = self:screenPlace()
        if not x then return end
        local dt = self.dt
        if dt.text == "" then return end
        local near = 50 / (dt.fixTextSize and 50 or distance)
        local size, offset, align = dt.textSize, dt.textOffset, dt.alignment
        local sx, sy = size[1] * size[1] * near, size[2] * size[2] * near       -- The old version just squares it
        local font = dgsGetElementFont(self)
        x, y = x + offset[1], y + offset[2]
        local own = dt.shadow
        if own then
            shadow[1], shadow[2], shadow[3], shadow[4], shadow[5] = own[1] * near, own[2] * near, own[3], own[4], own[5]
        end
        dgsDrawShadowedText(dt.text, x, y, x, y, applyColorAlpha(dt.color, alpha), sx, sy, font, align[1], align[2], false, false, false,
            dt.colorCoded, dt.subPixelPositioning, own and shadow or nil, alpha)
        if dt.outline then
            local w, h = dxGetTextWidth(dt.text, sx, font, dt.colorCoded), dxGetFontHeight(sy, font)
            dgsDrawOutline(dt.outline, x - w / 2, y - h / 2, w, h, alpha, near / 2)
        end
    end,
}

dgsTextMethods(dgs3DText)
dgsRegisterProperties("dgs-3dtext", dgsMergeProperties(dgsTextProperties(), dgsPlainProperties("none", "fixTextSize")))

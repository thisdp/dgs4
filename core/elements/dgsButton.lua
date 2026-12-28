--[[
================================================================================
DGS4 button
================================================================================

color, image, textColor, textOffset can each be one value or { normal, hover, pressed }.
  colorTransitionPeriod   how long the color fades on state change (milliseconds)
  clickOffset             how much the text moves when pressed
  iconImage etc           small icon next to the text (iconRelative = true) or inside the button (false)
]]

local function place(align, near, inner, far, before, size)
    if align == "left" or align == "top" then return near - before end
    if align == "right" or align == "bottom" then return far end
    return inner - size / 2
end

class "dgsButton" { extends = { dgsElement2D },
    dgsButton = function(self, parent, x, y, w, h, text, color)
        dgsElement2D.dgsElement2D(self, "dgs-button")
        local style, owner = self:useStyle("button")
        local dt = self.dt
        local base = style.color or {}
        dt.color = { color or base[1], base[2], base[3] }
        local images = style.image or {}
        local normal = dgsCreateTextureFromStyle(nil, owner, images[1])
        dt.image = { normal, dgsCreateTextureFromStyle(nil, owner, images[2]) or normal,
            dgsCreateTextureFromStyle(nil, owner, images[3]) or normal }
        dt.textColor = style.textColor or 0xFFFFFFFF
        dt.textSize = { style.textSize[1], style.textSize[2] }
        dt.alignment = { "center", "center" }
        dt.colorCoded = false
        dt.textPadding, dt.clickOffset = { 0, 0, false }, { 0, 0 }
        dt.colorTransitionPeriod = 0
        dt.iconColor, dt.iconAlignment, dt.iconRelative = 0xFFFFFFFF, { "left", "center" }, true
        dt.iconOffset, dt.iconSize = { 0, 0, false }, { 1, 1, "text" }
        dt.focusable = true
        dt.text = ""
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 100, h or 30)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if text then self:setText(text) end
        return self
    end,

    destroy = function(self)
        dgsReleaseRichText(self)
        return dgsElement2D.destroy(self)
    end,

    setBgColor = function(self, r, g, b, a, state)
        local color = type(r) == "number" and g and tocolor(r, g, b, a or 255) or r
        local old = self.dt.color
        if type(old) ~= "table" then old = { old, old, old } end
        local new = { old[1], old[2], old[3] }
        new[state or 1] = color
        self.dt.color = new
        self:markPaint()
        return true
    end,

    drawIcon = function(self, state, x, y, w, h, tox, toy, alpha)
        local dt = self.dt
        local image = dgsPickState(dt.iconImage, state)
        if not image then return end
        local iconSize, align, iconAlign = dt.iconSize, dt.alignment, dt.iconAlignment
        local textW = dt.text ~= "" and dgsMeasureElementText(self, w) or 0
        local lineH = self:getFontHeight()
        local iw, ih = iconSize[1], iconSize[2]
        if iconSize[3] == "text" then iw, ih = lineH * iw, lineH * ih elseif iconSize[3] == true then iw, ih = w * iw, h * ih end
        local ix, iy
        if dt.iconRelative then
            local left = align[1] == "left" and 0 or align[1] == "right" and w - textW or (w - textW) / 2
            local top = align[2] == "top" and 0 or align[2] == "bottom" and h - lineH or (h - lineH) / 2
            ix = tox + place(iconAlign[1], left, left + textW / 2, left + textW, iw, iw)
            iy = toy + place(iconAlign[2], top, top + lineH / 2, top + lineH, ih, ih)
        else
            ix = iconAlign[1] == "right" and w - iw or iconAlign[1] == "center" and (w - iw) / 2 or 0
            iy = iconAlign[2] == "bottom" and h - ih or iconAlign[2] == "center" and (h - ih) / 2 or 0
        end
        if type(dt.iconOffset) == "table" then
            local ox, oy = dgsResolvePair(dt.iconOffset, w, h)
            ix, iy = ix + ox, iy + oy
        end
        ix, iy = x + ix, y + iy
        local shadow = dt.iconShadow
        if shadow and shadow[1] and shadow[3] then
            local tint = applyColorAlpha(shadow[3], alpha)
            dgsDrawFill(image, ix + shadow[1], iy + shadow[2], iw, ih, tint, dt.postGUI)
            if shadow[4] then
                dgsDrawFill(image, ix - shadow[1], iy + shadow[2], iw, ih, tint, dt.postGUI)
                dgsDrawFill(image, ix - shadow[1], iy - shadow[2], iw, ih, tint, dt.postGUI)
                dgsDrawFill(image, ix + shadow[1], iy - shadow[2], iw, ih, tint, dt.postGUI)
            end
        end
        dgsDrawFill(image, ix, iy, iw, ih, applyColorAlpha(dgsPickState(dt.iconColor, state), alpha), dt.postGUI)
    end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h, alpha = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha
        local state = dgsGetElementState(self)
        local color = dgsPickState(dt.color, state) or 0
        local textColor = dgsPickState(dt.textColor, state)
        if dt.colorTransitionPeriod > 0 then
            color = dgsTransitionColor(self, "color", color)
            textColor = dgsTransitionColor(self, "textColor", textColor)
        end
        color = dgsDisabledColor(self, color)
        dgsDrawFill(dgsPickState(dt.image, state), x, y, w, h, applyColorAlpha(color, alpha), dt.postGUI)

        local tox, toy = dgsResolvePair(dt.textOffset, w, h)
        if dt.iconImage then self:drawIcon(state, x, y, w, h, tox, toy, alpha) end
        if dt.text ~= "" then
            local px, py = dgsResolvePair(dt.textPadding, w, h)
            if state == 3 then x, y = x + dt.clickOffset[1], y + dt.clickOffset[2] end
            dgsDrawElementText(self, x + px, y + py, w - px * 2, h - py * 2, textColor, alpha)
        end
    end,
}
dgsTextMethods(dgsButton)

dgsRegisterProperties("dgs-button", dgsMergeProperties(dgsTextProperties(),
    dgsPlainProperties("paint", "color", "image", "textPadding", "clickOffset", "iconImage", "iconColor", "iconAlignment",
        "iconRelative", "iconOffset", "iconSize", "iconShadow"),
    dgsPlainProperties("none", "colorTransitionPeriod", "imageTransformTime"),
    { bgColor = { alias = "color" }, textOffset = { plain = "paint", default = function() return { 0, 0, false } end } }))

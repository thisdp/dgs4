--[[
================================================================================
DGS4 label
================================================================================

  setText("Hello")                       one block of text
  setText({ {text="A", color=red}, … })    segmented rich text; each segment can have its own color, font, size, background
  setText({ {image=tex, width=20} })     place an image in the middle of the text
  setText(dgsHTMLLoader.parse("<b>X</b>")) write in HTML

Color codes #RRGGBB: colorCoded = true interprets them, false displays literally, unset (nil) auto-detects.
Arabic and Hebrew are automatically laid out right to left.
]]

class "dgsLabel" { extends = { dgsElement2D },
    dgsLabel = function(self, parent, x, y, w, h, text, color)
        dgsElement2D.dgsElement2D(self, "dgs-label")
        local style = self:useStyle("label")
        local dt = self.dt
        dt.textColor = color or style.textColor or 0xFFFFFFFF
        dt.textSize = { style.textSize[1], style.textSize[2] }
        dt.alignment = { "left", "top" }
        dt.passDrag = true
        dt.text = ""
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 100, h or 20)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if text then self:setText(text) end
        return self
    end,

    destroy = function(self)
        dgsReleaseRichText(self)
        return dgsElement2D.destroy(self)
    end,

    -- Background color behind the text, following the text's size
    setBackgroundColor = function(self, color)
        self.dt.textBackground = color or nil
        self:markPaint()
        return true
    end,
    getBackgroundColor = function(self) return self.dt.textBackground end,

    -- How dense the CSS blurred shadow is, default 1
    setTextShadowIntensity = function(self, value)
        self.dt.textShadowIntensity = tonumber(value) or 1
        self:markPaint()
        return self
    end,
    getTextShadowIntensity = function(self) return self.dt.textShadowIntensity or 1 end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local p, s = c.position, c.size
        dgsDrawElementText(self, p.x, p.y, s.w, s.h, dgsPickState(dt.textColor, 1), c.alpha)
    end,
}
dgsTextMethods(dgsLabel)

dgsRegisterProperties("dgs-label", dgsMergeProperties(dgsTextProperties(), {
    rotation = { alias = "textRotation" },
    rotationCenter = { alias = "textRotationCenter" },
    textRotation = { plain = "paint", default = 0 },
    textOffset = { plain = "paint", default = function() return { 0, 0, false } end },
}))

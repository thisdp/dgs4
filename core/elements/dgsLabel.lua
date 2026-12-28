--[[
================================================================================
DGS4 标签
================================================================================

  setText("Hello")                       一段文字
  setText({ {text="A", color=红}, … })    分段的富文本，每段可以有自己的颜色、字体、大小、背景
  setText({ {image=贴图, width=20} })     文字中间放图片
  setText(dgsHTMLLoader.parse("<b>X</b>")) 用 HTML 写

颜色码 #RRGGBB：colorCoded = true 按颜色码解释，false 原样显示，不设（nil）时自动识别。
阿拉伯文、希伯来文自动按从右往左排。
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

    -- 文字后面的底色，跟着文字的大小走
    setBackgroundColor = function(self, color)
        self.dt.textBackground = color or nil
        self:markPaint()
        return true
    end,
    getBackgroundColor = function(self) return self.dt.textBackground end,

    -- CSS 模糊阴影有多浓，默认 1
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

--[[
================================================================================
DGS4 提示框：鼠标停在一个元素上时，在旁边显示一段文字
================================================================================

  local tip = dgsCreateToolTip(文字颜色, 背景色, 背景图)       一个提示框可以给很多元素用
  dgsTooltipApplyTo(tip, 按钮, "保存", 字体, 最大宽度)          文字可以是翻译表的键，也可以是富文本
  dgsTooltipRemoveFrom(按钮)

多久算停住：dgsSetMouseStayDelay。它是一个普通的元素，平时藏着，所以外观都是属性，也能缓存。
]]

local min, max = math.min, math.max
local screenW, screenH = guiGetScreenSize()
local BELOW = 18                -- 在鼠标下面多远
local showing                   -- 正在显示的提示框

class "dgsTooltip" { extends = { dgsElement2D },
    dgsTooltip = function(self, textColor, bgColor, bgImage)
        dgsElement2D.dgsElement2D(self, "dgs-tooltip")
        local dt = self.dt
        dt.asPlugin = "dgs-tooltip"
        dt.text, dt.font, dt.textColor, dt.textSize = "", "default", textColor or 0xFFFFFFFF, { 1, 1 }
        dt.alignment, dt.wordBreak = { "left", "top" }, true
        dt.bgColor, dt.bgImage = bgColor or 0x80000000, bgImage
        dt.padding, dt.minSize, dt.maxWidth = { 10, 10, false }, { 10, 10 }, screenW
        dt.stayPosition = { 0, 0 }
        dt.internalPart = true
        self:setParent(nil)
        dgsSetElementLayer(self, "top")
        self:setEnabled(false)              -- 鼠标穿过去
        self:setVisible(false)
        return self
    end,

    applyTo = function(self, target, text, font, maxWidth)
        target.dt.tooltip = { self, text or "", font, maxWidth }
        return true
    end,

    show = function(self, target, x, y)
        local dt = self.dt
        local _, text, font, maxWidth = unpack(target.dt.tooltip, 1, 4)
        local translation = dgsGetTranslationName(target)
        if type(text) == "table" and type(text[1]) == "string" and translation then text = dgsTranslateText(text, translation) end
        dt.ownFont = dt.ownFont or dt.font
        dt.text, dt.font = text, font or dt.ownFont
        dt.stayPosition = { x, y }
        local padX, padY = dt.padding[1], dt.padding[2]
        local w, h = dgsMeasureElementText(self, min(maxWidth or dt.maxWidth, screenW) - padX * 2)
        w, h = max(w + padX * 2, dt.minSize[1]), max(h + padY * 2, dt.minSize[2])
        self:setSize(w, h)
        self:setPosition(max(0, min(x - w / 2, screenW - w)), y + BELOW + h > screenH and screenH - h or y + BELOW)
        self:setVisible(true)
        self:markPaint()
        showing = self
    end,
    hide = function(self)
        if showing == self then showing = nil end
        self:setVisible(false)
    end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local p, s = c.position, c.size
        dgsDrawFill(dt.bgImage, p.x, p.y, s.w, s.h, applyColorAlpha(dt.bgColor, c.alpha))
        local padX, padY = dt.padding[1], dt.padding[2]
        dgsDrawElementText(self, p.x + padX, p.y + padY, s.w - padX * 2, s.h - padY * 2, dt.textColor, c.alpha)
    end,
}
dgsTextMethods(dgsTooltip)
dgsRegisterProperties("dgs-tooltip", dgsMergeProperties(dgsTextProperties(),
    dgsPlainProperties("paint", "bgColor", "bgImage", "padding", "minSize", "maxWidth"), { stayPosition = { readOnly = true } }))

function dgsTooltipStay(target, x, y)
    local applied = target.dt.tooltip
    if applied and applied[1].dt.valid then applied[1]:show(target, x, y) end
end
function dgsTooltipLeave(target)
    local applied = target.dt.tooltip
    if applied and applied[1] == showing then showing:hide() end
end
dgsRegisterFastEventHandler("onDgsMouseStay", "dgsTooltipStay")
dgsRegisterFastEventHandler("onDgsMouseLeave", "dgsTooltipLeave")
dgsRegisterFastEventHandler("onDgsDestroy", "dgsTooltipLeave")

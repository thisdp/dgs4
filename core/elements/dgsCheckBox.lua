--[[
================================================================================
DGS4 checkbox (radio button dgsRadioButton inherits from here)
================================================================================

state: true checked, false unchecked, nil indeterminate.
  buttonSide        whether the box is left or right of the text
  buttonAlignment   whether the box sits next to the text or against the element's edge
  buttonSize        { size, is ratio of height } or { width, height, is ratio }
onDgsCheckBoxChange(new state, old state): handlers already read the new state, as in DGS 3; cancelling the event puts the old state back.
]]

class "dgsCheckBox" { extends = { dgsElement2D },
    dgsCheckBox = function(self, parent, x, y, w, h, text, state)
        self:setup("dgs-checkbox", "checkbox", parent, x, y, w, h, text)
        local style, owner = self:useStyle("checkbox")
        self.dt.imageIndeterminate = dgsStyleImages(style, owner, "imageIndeterminate")
        self.dt.colorIndeterminate = style.colorIndeterminate
        self.dt.state = state
        return self
    end,

    setup = function(self, typeName, section, parent, x, y, w, h, text)
        dgsElement2D.dgsElement2D(self, typeName)
        local style, owner = self:useStyle(section)
        local dt = self.dt
        dt.imageChecked, dt.imageUnchecked = dgsStyleImages(style, owner, "imageChecked"), dgsStyleImages(style, owner, "imageUnchecked")
        dt.colorChecked, dt.colorUnchecked = style.colorChecked, style.colorUnchecked
        dt.textColor = style.textColor or 0xFFFFFFFF
        dt.textSize = { style.textSize[1], style.textSize[2] }
        dt.textPadding = style.textPadding or { 2, false }
        dt.buttonSize = style.buttonSize or { 16, false }
        dt.buttonSide, dt.buttonAlignment = "left", "left"
        dt.alignment = { "left", "center" }
        dt.colorCoded = false
        dt.text = ""
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 100, h or 20)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if text then self:setText(text) end
    end,

    destroy = function(self)
        dgsReleaseRichText(self)
        return dgsElement2D.destroy(self)
    end,

    getState = function(self) return self.dt.state end,
    setState = function(self, state)
        local old = self.dt.state
        if state == old then return true end
        local dt = self.dt
        dt.state = state
        local accepted = dgsTriggerEvent("onDgsCheckBoxChange", self, state, old)
        if not dt.valid then return false end
        if not accepted and dt.state == state then dt.state = old end       -- A handler may have set another state itself
        self:markPaint()
        if gStyleHook then gStyleHook("checked", self) end
        return accepted
    end,

    onMouseDown = function(self, button)
        if dgsIsButtonAllowed(self, button) then self:setState(not self.dt.state) end
    end,

    -- Which set of images and colors to use now
    getLook = function(self)
        local dt = self.dt
        if dt.state == nil then return dt.imageIndeterminate, dt.colorIndeterminate end
        if dt.state then return dt.imageChecked, dt.colorChecked end
        return dt.imageUnchecked, dt.colorUnchecked
    end,

    getBoxSize = function(self, w, h)
        local size = self.dt.buttonSize
        if type(size[2]) == "number" then
            return size[3] and size[1] * w or size[1], size[3] and size[2] * h or size[2]
        end
        local side = size[2] and size[1] * h or size[1]
        return side, side
    end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h, alpha = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha
        local state = dgsGetElementState(self)
        local image, color = self:getLook()
        local bw, bh = self:getBoxSize(w, h)
        local gap = dgsResolveLength(dt.textPadding, w)
        local textW = dt.text ~= "" and dgsMeasureElementText(self, w - bw) or 0

        local align, onRight, tight = dt.alignment[1], dt.buttonSide == "right", dt.buttonAlignment == "right"
        local bx, tx, tw = x, x + bw + gap, w - bw - gap
        if onRight then
            tx, bx = x, x + w - bw
            if align == "left" and not tight then bx = x + textW + gap
            elseif align == "center" and not tight then bx = x + (w - bw + textW) / 2 end
        elseif tight then
            if align == "right" then bx = x + w - textW - gap - bw
            elseif align == "center" then bx = x + (w - bw - textW) / 2 end
        end

        color = applyColorAlpha(dgsDisabledColor(self, dgsPickState(color, state) or 0xFFFFFFFF), alpha)
        dgsDrawFill(dgsPickState(image, state), bx, y + (h - bh) / 2, bw, bh, color, dt.postGUI)
        if dt.text ~= "" then
            dgsDrawElementText(self, tx, y, tw, h, dgsPickState(dt.textColor, state), alpha)
        end
    end,
}
dgsTextMethods(dgsCheckBox)

dgsThreeStateMethods(dgsCheckBox, "colorChecked", "colorUnchecked", "colorIndeterminate",
    "imageChecked", "imageUnchecked", "imageIndeterminate")
dgsPlainMethods(dgsCheckBox, "paint", "buttonSide", "buttonAlignment", "buttonSize", "textPadding")

dgsRegisterProperties("dgs-checkbox", dgsMergeProperties(dgsTextProperties(),
    dgsPlainProperties("paint", "imageChecked", "imageUnchecked", "imageIndeterminate", "colorChecked", "colorUnchecked",
        "colorIndeterminate", "textPadding", "buttonSize", "buttonSide", "buttonAlignment", "state")))

--[[
================================================================================
DGS4 window
================================================================================

The title bar can be dragged, edges can be resized, and there is a close button at the top-right. Contents start below the title bar.

  titleColor / titleColorBlur   title bar color when focused and unfocused
  titleHeight                   title bar height
  borderSize                    how close to an edge resizing starts
  movable / sizable             whether it can be dragged / resized
  moveType                      when true, dragging the window anywhere works, not just the title bar
  ignoreTitle                   contents start at the window's very top, not below the title bar
                                (for one element, set its own ignoreParentTitle)

Clicking the close button fires onDgsWindowClose first; cancelling the event prevents closing.
]]

-- @dgsLazy this file is loaded only on first call (tools/scan_lazy.py scans to generate wake)
class "dgsWindow" { extends = { dgsElement2D },
    dgsWindow = function(self, parent, x, y, w, h, title, closable)
        dgsElement2D.dgsElement2D(self, "dgs-window")
        local style, owner = self:useStyle("window")
        local dt = self.dt
        dt.color, dt.textColor = style.color, style.textColor
        dt.titleColor, dt.titleColorBlur = style.titleColor, style.titleColorBlur
        dt.image = dgsCreateTextureFromStyle(nil, owner, style.image) or nil
        dt.titleImage = dgsCreateTextureFromStyle(nil, owner, style.titleImage) or nil
        dt.titleHeight, dt.borderSize = style.titleHeight, style.borderSize
        dt.textSize = { style.textSize[1], style.textSize[2] }
        local align = style.alignment or {}
        dt.alignment = { align[1] or "center", align[2] or "center" }
        dt.clip, dt.colorCoded = true, false
        dt.movable, dt.sizable, dt.ignoreTitle = true, true, false
        dt.minSize = { 60, 60 }             -- Only limits mouse resizing; set it as small as you like in code
        dt.focusable = true
        dt.closeButtonSize = { 40, 24, false }
        dt.text = ""
        dt.cache.contentX, dt.cache.contentY = 0, 0
        self:setPosition(x or 100, y or 100)
        self:setSize(w or 400, h or 300)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if title then self:setText(title) end
        if closable == nil then closable = style.closeButton end
        if closable then self:setCloseButtonEnabled(true) end
        return self
    end,

    clampSize = function(self, w, h) return w, h end,

    layout = function(self)
        local dt = self.dt
        dt.cache.contentY = dt.ignoreTitle and 0 or dt.titleHeight
        return dgsElement2D.layout(self)
    end,

    -- ==================== Close ====================

    close = function(self)
        local dt = self.dt
        if dt.closing then return false end
        dt.closing = true
        dgsTriggerEvent("onDgsWindowClose", self)
        if not dt.valid then return true end
        if wasEventCancelled() then dt.closing = nil return false end
        return self:destroy()
    end,

    getCloseButton = function(self)
        local button = self.dt.closeButton
        return button and button.dt.valid and button or false
    end,
    getCloseButtonEnabled = function(self) return self:getCloseButton() ~= false end,

    setCloseButtonEnabled = function(self, enabled)
        local dt = self.dt
        local button = self:getCloseButton()
        if not enabled then
            dt.closeButton = nil
            if button then button:destroy() end
            return true
        elseif button then
            return true
        end
        local style = dgsStyleOf(dt.styleOwner).window
        local size = dt.closeButtonSize
        button = dgsButton(self, 0, 0, 1, 1, "")
        button:setSize(size[1], size[2], size[3])
        button.cssType = "closebutton"          -- "button { ... }" in a style sheet does not mean this one
        local b = button.dt
        b.color = { style.closeButtonColor[1], style.closeButtonColor[2], style.closeButtonColor[3] }
        b.font = "default-bold"
        b.positionAlignment = { "right" }
        b.ignoreParentTitle = true
        b.quietMove = true                       -- Follows the window's right edge; DGS 3 fires no onDgsPositionChange for it
        local icon = type(style.closeIconImage) == "table" and dgsCreateTextureFromStyle(nil, dt.styleOwner, style.closeIconImage)
        if icon then
            local image = dgsImage(button, 0, 0, 16, 16, icon)
            image:setEnabled(false)
            image.dt.positionAlignment = { "center", "center" }
        else
            button:setText(style.closeButtonText)
        end
        button.onClick = function(_, pressed)
            if pressed == "left" then self:close() end
        end
        dt.closeButton = button
        return true
    end,

    setCloseButtonSize = function(self, w, h, relative)
        local button = self:getCloseButton()
        if not button then return false end
        self.dt.closeButtonSize = { w, h, relative and true or false }
        return button:setSize(w, h, relative and true or false)
    end,
    getCloseButtonSize = function(self, relative)
        local button = self:getCloseButton()
        if not button then return false end
        local w, h = button:getPixelSize()
        if not relative then return w, h end
        local pw, ph = self:getPixelSize()
        return w / pw, h / ph
    end,

    -- ==================== Dragging ====================

    canMoveAt = function(self, _, y) return self.dt.movable and (self.dt.moveType or y <= self.dt.titleHeight) end,
    getSizeBorder = function(self) return self.dt.sizable and self.dt.borderSize or false end,
    onFocusChange = function(self, focused) self.dt.isFocused = focused end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h, alpha = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha
        local titleHeight = dt.titleHeight
        dgsDrawFill(dt.image, x, y + titleHeight, w, h - titleHeight, applyColorAlpha(dt.color, alpha), dt.postGUI)
        local color = dt.isFocused and dt.titleColor or dt.titleColorBlur or dt.titleColor
        dgsDrawFill(dt.titleImage, x, y, w, titleHeight, applyColorAlpha(color, alpha), dt.postGUI)
        dgsDrawElementText(self, x, y, w, titleHeight, dt.textColor, alpha)
    end,
}
dgsTextMethods(dgsWindow)
dgsPlainMethods(dgsWindow, "layout", "titleHeight", "ignoreTitle")
dgsPlainMethods(dgsWindow, "paint", "titleColor", "titleColorBlur", "titleImage")
dgsPlainMethods(dgsWindow, "none", "movable", "sizable", "borderSize")

dgsRegisterProperties("dgs-window", dgsMergeProperties(dgsTextProperties(),
    dgsPlainProperties("layout", "titleHeight", "ignoreTitle"),
    dgsPlainProperties("paint", "color", "image", "titleColor", "titleColorBlur", "titleImage"),
    dgsPlainProperties("none", "movable", "sizable", "borderSize", "moveType", "closeButtonSize"), {
        closeButtonEnabled = {
            onSet = function(self, enabled) self:setCloseButtonEnabled(enabled) end,
            onGet = function(self) return self:getCloseButtonEnabled() end, dirty = false,
        },
        closeButton = {
            onGet = function(self) return self:getCloseButton() and self.dt.closeButton.dt.element or nil end, readOnly = true,
        },
    }))

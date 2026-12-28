--[[
================================================================================
DGS4 窗口
================================================================================

标题栏可以拖动，四边可以拉大小，右上角有关闭按钮。里面的东西从标题栏下面开始摆。

  titleColor / titleColorBlur   得到焦点时和失去焦点时标题栏的颜色
  titleHeight                   标题栏多高
  borderSize                    离边多近可以拉大小
  movable / sizable             能不能拖动、改大小
  moveType                      true 时按住窗口任何地方都能拖动，不只是标题栏
  ignoreTitle                   里面的东西从窗口最上面开始摆，不让开标题栏
                                （单个元素不想让开，设它自己的 ignoreParentTitle）

点关闭按钮时先触发 onDgsWindowClose，取消事件就不关。
]]

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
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
        dt.minSize = { 60, 60 }             -- 只限制用鼠标拉大小；代码里设多小就多小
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

    -- ==================== 关闭 ====================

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
        local b = button.dt
        b.color = { style.closeButtonColor[1], style.closeButtonColor[2], style.closeButtonColor[3] }
        b.font = "default-bold"
        b.positionAlignment = { "right" }
        b.ignoreParentTitle = true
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

    -- ==================== 拖动 ====================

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

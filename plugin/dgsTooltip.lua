--[[
================================================================================
DGS4 Tooltip Element - dgsTooltip
================================================================================

Hover tooltip that displays when the mouse stays over a target element.
Supports auto-positioning, text wrapping, and styled background.

Inheritance chain: dgsElement -> dgsElement2D -> dgsTooltip
]]

-- @dgsLazy 首次调用 dgsTooltip 才加载
class "dgsTooltip" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsTooltip = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-tooltip")

        x = x or 0
        y = y or 0
        w = w or 150
        h = h or 40

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Tooltip-specific properties
        self.dt.text = ""
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.textSize = {1, 1}
        self.dt.font = "default"
        self.dt.shadow = nil                -- {offX, offY, color, isOutline}
        self.dt.alignment = {"left", "top"} -- {horizontal, vertical}
        self.dt.maxWidth = 400
        self.dt.minSize = {10, 10}

        -- Background
        self.dt.bgColor = tocolor(0, 0, 0, 200)
        self.dt.bgImage = nil
        self.dt.padding = {10, 10, false}  -- {padX, padY, relative}

        -- Attachment
        self.dt.attachedTo = nil            -- target element
        self.dt.hoverDelay = 500            -- delay in ms before showing
        self.dt.hoverTimer = nil
        self.dt.hoverStartTime = 0
        self.dt.isShowing = false
        self.dt.mouseX = 0
        self.dt.mouseY = 0

        -- Auto-hide
        self.dt.autoHide = true
        self.dt.followMouse = false

        -- Initially hidden
        self.dt.visible = false

        -- Register global event handlers
        self:registerEventHandlers()

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        self:unregisterEventHandlers()
        if self.dt.hoverTimer and isTimer(self.dt.hoverTimer) then
            killTimer(self.dt.hoverTimer)
        end
        self.dt.hoverTimer = nil
        self.dt.attachedTo = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Event Handlers
================================================================================
]]
    registerEventHandlers = function(self)
        -- Using MTA event system on the element
        self:addEventListener("onDgsMouseEnter", function(target)
            if target == self.dt.attachedTo then
                self:onTargetMouseEnter(target)
            end
        end)

        self:addEventListener("onDgsMouseLeave", function(target)
            if target == self.dt.attachedTo then
                self:onTargetMouseLeave(target)
            end
        end)

        self:addEventListener("onDgsMouseMove", function(target, mx, my)
            if target == self.dt.attachedTo then
                self.dt.mouseX = mx
                self.dt.mouseY = my
            end
        end)
    end,

    unregisterEventHandlers = function(self)
        -- The MTA element destruction handles event cleanup automatically
    end,

--[[
================================================================================
Attach to Target Element
================================================================================
]]
    attachTo = function(self, target)
        if not target or not target.isValid or not target:isValid() then
            return false
        end
        self.dt.attachedTo = target
        return true
    end,

    detach = function(self)
        self.dt.attachedTo = nil
        self:hideTooltip()
        return true
    end,

    getAttachedTo = function(self)
        return self.dt.attachedTo
    end,

--[[
================================================================================
Text
================================================================================
]]
    setText = function(self, text)
        self.dt.text = tostring(text or "")
        self:markDirty()
        return true
    end,

    getText = function(self)
        return self.dt.text
    end,

--[[
================================================================================
Text Appearance
================================================================================
]]
    setTextColor = function(self, r, g, b, a)
        self.dt.textColor = tocolor(r, g, b, a or 255)
        self:markDirty()
        return true
    end,

    getTextColor = function(self)
        return self.dt.textColor
    end,

    setTextSize = function(self, scaleX, scaleY)
        self.dt.textSize = {scaleX or 1, scaleY or 1}
        self:markDirty()
        return true
    end,

    getTextSize = function(self)
        return self.dt.textSize[1], self.dt.textSize[2]
    end,

    setFont = function(self, font)
        self.dt.font = font or "default"
        self:markDirty()
        return true
    end,

    getFont = function(self)
        return self.dt.font
    end,

    setShadow = function(self, offX, offY, color, isOutline)
        if offX and offY and color then
            self.dt.shadow = {offX, offY, color, isOutline or false}
        else
            self.dt.shadow = nil
        end
        self:markDirty()
        return true
    end,

    getShadow = function(self)
        return self.dt.shadow
    end,

    setAlignment = function(self, horizontal, vertical)
        self.dt.alignment = {horizontal or "left", vertical or "top"}
        self:markDirty()
        return true
    end,

    getAlignment = function(self)
        return self.dt.alignment[1], self.dt.alignment[2]
    end,

--[[
================================================================================
Max Width (text wrapping)
================================================================================
]]
    setMaxWidth = function(self, maxWidth)
        self.dt.maxWidth = maxWidth
        self:markDirty()
        return true
    end,

    getMaxWidth = function(self)
        return self.dt.maxWidth
    end,

--[[
================================================================================
Background
================================================================================
]]
    setBackgroundColor = function(self, r, g, b, a)
        self.dt.bgColor = tocolor(r, g, b, a or 255)
        self:markDirty()
        return true
    end,

    getBackgroundColor = function(self)
        return self.dt.bgColor
    end,

    setBackgroundImage = function(self, image)
        self.dt.bgImage = image
        self:markDirty()
        return true
    end,

    getBackgroundImage = function(self)
        return self.dt.bgImage
    end,

    setPadding = function(self, padX, padY, relative)
        self.dt.padding = {padX or 10, padY or 10, relative or false}
        self:markDirty()
        return true
    end,

    getPadding = function(self)
        local p = self.dt.padding
        return p[1], p[2], p[3]
    end,

--[[
================================================================================
Behavior
================================================================================
]]
    setHoverDelay = function(self, delayMs)
        self.dt.hoverDelay = math.max(0, delayMs or 500)
    end,

    getHoverDelay = function(self)
        return self.dt.hoverDelay
    end,

    setAutoHide = function(self, enabled)
        self.dt.autoHide = enabled and true or false
    end,

    getAutoHide = function(self)
        return self.dt.autoHide
    end,

    setFollowMouse = function(self, enabled)
        self.dt.followMouse = enabled and true or false
        self:markDirty()
    end,

    getFollowMouse = function(self)
        return self.dt.followMouse
    end,

--[[
================================================================================
Show/Hide Tooltip
================================================================================
]]
    showTooltip = function(self, mouseX, mouseY)
        self.dt.isShowing = true
        self.dt.visible = true
        self.dt.mouseX = mouseX or self.dt.mouseX
        self.dt.mouseY = mouseY or self.dt.mouseY
        self:markDirty()
    end,

    hideTooltip = function(self)
        self.dt.isShowing = false
        self.dt.visible = false
        if self.dt.hoverTimer and isTimer(self.dt.hoverTimer) then
            killTimer(self.dt.hoverTimer)
            self.dt.hoverTimer = nil
        end
        self:markDirty()
    end,

    isTooltipShowing = function(self)
        return self.dt.isShowing
    end,

--[[
================================================================================
Internal: Target Event Callbacks
================================================================================
]]
    onTargetMouseEnter = function(self, target)
        self.dt.hoverStartTime = getTickCount()
        if self.dt.hoverTimer and isTimer(self.dt.hoverTimer) then
            killTimer(self.dt.hoverTimer)
        end

        local delay = self.dt.hoverDelay
        local mx, my = self.dt.mouseX, self.dt.mouseY

        self.dt.hoverTimer = setTimer(function()
            if self:isValid() and self.dt.attachedTo then
                self:showTooltip(mx, my)
            end
        end, delay, 1)
    end,

    onTargetMouseLeave = function(self, target)
        if self.dt.autoHide then
            self:hideTooltip()
        end
    end,

--[[
================================================================================
Update - Calculate size from text
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        if not self.dt.isShowing then return end

        local text = self.dt.text
        if text == "" then
            self.dt.isShowing = false
            self.dt.visible = false
            return
        end

        -- Calculate text dimensions
        local padding = self.dt.padding
        local padX = padding[1]
        local padY = padding[2]
        local maxWidth = self.dt.maxWidth - padX * 2

        local textW = dxGetTextWidth(text, self.dt.textSize[1], self.dt.font)
        local _, lines = dxGetTextSize(text, maxWidth, self.dt.textSize[1], self.dt.textSize[2], self.dt.font, true)
        local lineHeight = dxGetFontHeight(self.dt.textSize[2], self.dt.font)

        local textH = lineHeight * (lines or 1)

        -- Set tooltip size based on text + padding
        local contentW = math.min(textW, maxWidth)
        local w = math.max(self.dt.minSize[1], contentW + padX * 2)
        local h = math.max(self.dt.minSize[2], textH + padY * 2)

        -- Position based on mouse
        local mouseX = self.dt.mouseX
        local mouseY = self.dt.mouseY
        local screenW, screenH = guiGetScreenSize()

        -- Default: below and centered on cursor
        local posX = mouseX - w / 2
        local posY = mouseY + 18

        -- Clamp to screen edges
        if posX < 0 then posX = 0 end
        if posX + w > screenW then posX = screenW - w end
        if posY + h > screenH then posY = mouseY - h - 5 end
        if posY < 0 then posY = 0 end

        self.dt.cache.tooltipX = posX
        self.dt.cache.tooltipY = posY
        self.dt.cache.tooltipW = w
        self.dt.cache.tooltipH = h
    end,

--[[
================================================================================
Render
================================================================================
]]
    render = function(self)
        if not self:isVisible() or not self.dt.isShowing then return end

        local cache = self.dt.cache
        local x = cache.tooltipX
        local y = cache.tooltipY
        local w = cache.tooltipW
        local h = cache.tooltipH

        if not (x and y and w and h) then return end

        -- Draw background
        local bgAlpha = math.floor(getA(self.dt.bgColor) * self.dt.transparent)
        local bgColor = tocolor(
            getR(self.dt.bgColor),
            getG(self.dt.bgColor),
            getB(self.dt.bgColor),
            bgAlpha)

        if isElement(self.dt.bgImage) then
            dxDrawImage(x, y, w, h, self.dt.bgImage, 0, 0, 0, bgColor, true)
        else
            -- Draw rounded-rect background
            dxDrawRectangle(x, y, w, h, bgColor, true)
        end

        -- Draw border (1px)
        local borderColor = tocolor(100, 100, 100, bgAlpha)
        dxDrawLine(x, y, x + w, y, borderColor, 1, true)
        dxDrawLine(x, y + h, x + w, y + h, borderColor, 1, true)
        dxDrawLine(x, y, x, y + h, borderColor, 1, true)
        dxDrawLine(x + w, y, x + w, y + h, borderColor, 1, true)

        -- Draw text
        local padding = self.dt.padding
        local padX = padding[1]
        local padY = padding[2]
        local textX = x + padX
        local textY = y + padY
        local textW = w - padX * 2
        local textH = h - padY * 2

        local textAlpha = math.floor(getA(self.dt.textColor) * self.dt.transparent)
        local textColor = tocolor(
            getR(self.dt.textColor),
            getG(self.dt.textColor),
            getB(self.dt.textColor),
            textAlpha)

        -- Draw shadow if configured
        local shadow = self.dt.shadow
        if shadow then
            local sox, soy, sc, isOutline = shadow[1], shadow[2], shadow[3], shadow[4]
            local sR, sG, sB = getR(sc), getG(sc), getB(sc)
            local sA = math.floor(getA(sc) * self.dt.transparent)
            local shadowColor = tocolor(sR, sG, sB, sA)

            dxDrawText(self.dt.text,
                textX + sox, textY + soy,
                textX + textW + sox, textY + textH + soy,
                shadowColor, self.dt.textSize[1], self.dt.textSize[2],
                self.dt.font,
                self.dt.alignment[1], self.dt.alignment[2],
                true, true, true)

            if isOutline then
                dxDrawText(self.dt.text,
                    textX - sox, textY + soy,
                    textX + textW - sox, textY + textH + soy,
                    shadowColor, self.dt.textSize[1], self.dt.textSize[2],
                    self.dt.font,
                    self.dt.alignment[1], self.dt.alignment[2],
                    true, true, true)
                dxDrawText(self.dt.text,
                    textX - sox, textY - soy,
                    textX + textW - sox, textY + textH - soy,
                    shadowColor, self.dt.textSize[1], self.dt.textSize[2],
                    self.dt.font,
                    self.dt.alignment[1], self.dt.alignment[2],
                    true, true, true)
                dxDrawText(self.dt.text,
                    textX + sox, textY - soy,
                    textX + textW + sox, textY + textH - soy,
                    shadowColor, self.dt.textSize[1], self.dt.textSize[2],
                    self.dt.font,
                    self.dt.alignment[1], self.dt.alignment[2],
                    true, true, true)
            end
        end

        -- Draw main text
        dxDrawText(self.dt.text,
            textX, textY,
            textX + textW, textY + textH,
            textColor, self.dt.textSize[1], self.dt.textSize[2],
            self.dt.font,
            self.dt.alignment[1], self.dt.alignment[2],
            true, true, true)

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-tooltip", { plugin = true })

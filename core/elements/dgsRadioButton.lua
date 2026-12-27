--[[
================================================================================
DGS4 单选按钮元素 - dgsRadioButton
================================================================================

单选按钮在同一父元素下的兄弟间互斥。
两态：checked(true) / unchecked(false)
继承链：dgsElement → dgsElement2D → dgsRadioButton
]]

-- @dgsLazy 首次调用 dgsRadioButton 才加载
class "dgsRadioButton" { extends = {dgsElement2D},
    dgsRadioButton = function(self, parent, x, y, w, h, text)
        -- 调用父类初始化
        dgsElement2D.dgsElement2D(self, "dgs-radiobutton")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 24

        self.dt.text = text or ""
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.textSize = {1, 1}
        self.dt.textPadding = {2, false}
        self.dt.textOffset = nil
        self.dt.font = "default"
        self.dt.clip = false
        self.dt.wordBreak = false
        self.dt.colorCoded = false
        self.dt.shadow = nil
        self.dt._tr = dgsTextRenderer(nil, { width = w or 100, height = h or 24,
            alignX = self.dt.alignment[1] or "left", alignY = (self.dt.alignment and self.dt.alignment[2]) or "center" })

        -- 按钮布局
        self.dt.buttonSide = "left"
        self.dt.buttonAlignment = "left"
        self.dt.buttonSize = {16, false, false}
        self.dt.alignment = {"left", "center"}

        -- 两态颜色: {normal, hovering, clicked}
        self.dt.colorChecked = {
            tocolor(255, 255, 255, 255),
            tocolor(220, 220, 220, 255),
            tocolor(180, 180, 180, 255)
        }
        self.dt.colorUnchecked = {
            tocolor(255, 255, 255, 255),
            tocolor(220, 220, 220, 255),
            tocolor(180, 180, 180, 255)
        }

        -- 两态图片: {normal, hovering, clicked}
        self.dt.imageChecked = {nil, nil, nil}
        self.dt.imageUnchecked = {nil, nil, nil}

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    -- 辅助函数: 应用透明度
    _applyAlpha = function(self, color)
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * self.dt.transparent)
        return tocolor(r, g, b, a)
    end,

    -- 辅助函数: 计算按钮尺寸
    _calcButtonSize = function(self, w, h)
        local bs = self.dt.buttonSize
        local bw, bh
        if tonumber(bs[2]) then
            bw = bs[3] and bs[1] * w or bs[1]
            bh = bs[3] and bs[2] * h or bs[2]
        else
            bw = bs[2] and bs[1] * h or bs[1]
            bh = bw
        end
        return bw, bh
    end,

    -- 辅助函数: 鼠标状态索引
    _getMouseStateIdx = function(self)
        if gElementState.hovered == self then
            if gElementState.clickCandidates["left"] == self then
                return 3
            end
            return 2
        end
        return 1
    end,

    -- 辅助函数: 获取当前父元素选中了哪个 RadioButton
    _getSelectedRadio = function(self)
        local parent = self.parent
        if parent and parent.dt then
            local group = parent.dt.radioGroup
            if group then
                return group
            end
        end
        return nil
    end,

--[[
================================================================================
状态管理 (通过父元素的 radioGroup 字段实现互斥)
================================================================================
]]
    -- 获取此按钮是否被选中
    isSelected = function(self)
        return self:_getSelectedRadio() == self
    end,

    -- 设置选中状态。选中时会取消同父下其他 RadioButton 的选中。
    setSelected = function(self, selected)
        local parent = self.parent
        if not parent then return false end

        if selected then
            -- 取消旧选中项
            local oldSelected = self:_getSelectedRadio()
            if oldSelected == self then
                -- 已经是选中状态，不做任何事
                return true
            end
            if oldSelected then
                oldSelected:markDirty()
                oldSelected:triggerEvent("onDgsStateChange", false, true)
            end
            parent.dt.radioGroup = self
            self:markDirty()
            self:triggerEvent("onDgsStateChange", true, false)
            return true
        else
            -- 取消选中
            if self:_getSelectedRadio() == self then
                parent.dt.radioGroup = nil
                self:markDirty()
                self:triggerEvent("onDgsStateChange", false, true)
            end
            return true
        end
    end,

--[[
================================================================================
文本管理
================================================================================
]]
    setText = function(self, data)
        local text = dgsTranslateSetText(self, data)
        self.dt.text = text
        self.dt._tr:setText(text, self.dt.textColor, self.dt.font or "default", (self.dt.textSize and self.dt.textSize[1]) or 1)
        self:markDirty()
        return true
    end,
    getText = function(self)
        return self.dt.text
    end,
    getTextData = function(self)
        return self.dt._tr:getTextData()
    end,

    setTextColor = function(self, color)
        self.dt.textColor = color
        self.dt._tr:setDefaultColor(color)
        self:markDirty()
        return true
    end,
    getTextColor = function(self)
        return self.dt.textColor
    end,

    setTextSize = function(self, scaleX, scaleY)
        self.dt.textSize = {scaleX or 1, scaleY or scaleX or 1}
        self.dt._tr:setDefaultScale(self.dt.textSize[1], self.dt.textSize[2])
        self:markDirty()
        return true
    end,
    getTextSize = function(self)
        return self.dt.textSize[1], self.dt.textSize[2]
    end,

    setTextPadding = function(self, padding, relative)
        self.dt.textPadding = {padding or 2, relative or false}
        self:markDirty()
    end,
    getTextPadding = function(self)
        return self.dt.textPadding[1], self.dt.textPadding[2]
    end,

    setFont = function(self, font)
        self.dt.font = dgsTranslateSetFont(self, font) or "default"
        self.dt._tr:setDefaultFont(self.dt.font)
        self:markDirty()
        return true
    end,
    getFont = function(self)
        return self.dt.font
    end,

--[[
================================================================================
布局管理
================================================================================
]]
    setButtonSide = function(self, side)
        if side == "left" or side == "right" then
            self.dt.buttonSide = side
            self:markDirty()
        end
    end,
    getButtonSide = function(self)
        return self.dt.buttonSide
    end,

    setButtonAlignment = function(self, align)
        if align == "left" or align == "right" then
            self.dt.buttonAlignment = align
            self:markDirty()
        end
    end,
    getButtonAlignment = function(self)
        return self.dt.buttonAlignment
    end,

    setButtonSize = function(self, size, heightSize, relative)
        self.dt.buttonSize = {size or 16, heightSize, relative or false}
        self:markDirty()
    end,
    getButtonSize = function(self)
        return self.dt.buttonSize[1], self.dt.buttonSize[2], self.dt.buttonSize[3]
    end,

    setHorizontalAlign = function(self, align)
        if align == "left" or align == "center" or align == "right" then
            self.dt.alignment[1] = align
            self:markDirty()
        end
    end,
    getHorizontalAlign = function(self)
        return self.dt.alignment[1]
    end,

    setVerticalAlign = function(self, align)
        if align == "top" or align == "center" or align == "bottom" then
            self.dt.alignment[2] = align
            self:markDirty()
        end
    end,
    getVerticalAlign = function(self)
        return self.dt.alignment[2]
    end,

--[[
================================================================================
颜色管理
================================================================================
]]
    setColorChecked = function(self, normal, hovering, clicked)
        self.dt.colorChecked = {
            normal or tocolor(255, 255, 255, 255),
            hovering or normal or tocolor(220, 220, 220, 255),
            clicked or normal or tocolor(180, 180, 180, 255)
        }
        self:markDirty()
    end,
    getColorChecked = function(self)
        return self.dt.colorChecked[1], self.dt.colorChecked[2], self.dt.colorChecked[3]
    end,

    setColorUnchecked = function(self, normal, hovering, clicked)
        self.dt.colorUnchecked = {
            normal or tocolor(255, 255, 255, 255),
            hovering or normal or tocolor(220, 220, 220, 255),
            clicked or normal or tocolor(180, 180, 180, 255)
        }
        self:markDirty()
    end,
    getColorUnchecked = function(self)
        return self.dt.colorUnchecked[1], self.dt.colorUnchecked[2], self.dt.colorUnchecked[3]
    end,

--[[
================================================================================
图片管理
================================================================================
]]
    setImageChecked = function(self, normal, hovering, clicked)
        self.dt.imageChecked = {normal, hovering or normal, clicked or normal}
        self:markDirty()
    end,
    getImageChecked = function(self)
        return self.dt.imageChecked[1], self.dt.imageChecked[2], self.dt.imageChecked[3]
    end,

    setImageUnchecked = function(self, normal, hovering, clicked)
        self.dt.imageUnchecked = {normal, hovering or normal, clicked or normal}
        self:markDirty()
    end,
    getImageUnchecked = function(self)
        return self.dt.imageUnchecked[1], self.dt.imageUnchecked[2], self.dt.imageUnchecked[3]
    end,

    destroy = function(self)
        if self.dt._tr then self.dt._tr:destroy(); self.dt._tr = nil end
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
更新与渲染 (与 CheckBox 共享相同的布局逻辑)
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
    end,

    render = function(self)
        if not self:isVisible() then return end
        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        local stateIdx = self:_getMouseStateIdx()

        -- 根据是否选中选择颜色/图片集
        local checked = self:isSelected()
        local images, colors
        if checked then
            images = self.dt.imageChecked
            colors = self.dt.colorChecked
        else
            images = self.dt.imageUnchecked
            colors = self.dt.colorUnchecked
        end

        local finalColor = self:_applyAlpha(colors[stateIdx])
        local finalImage = images[stateIdx]

        -- 计算按钮尺寸
        local btnW, btnH = self:_calcButtonSize(w, h)

        -- 文本间距和宽度
        local txtPadding = self.dt.textPadding[2] and self.dt.textPadding[1] * w or self.dt.textPadding[1]
        local textWidth = 0

        -- 布局计算
        local btnX, textX, textEX
        local ha = self.dt.alignment[1]
        local side = self.dt.buttonSide
        local ba = self.dt.buttonAlignment

        if ha == "right" then
            if side == "right" then
                btnX = x + w - btnW
                textX = x
                textEX = x + w - btnW - txtPadding
            else
                if ba == "right" then
                    btnX = x + w - textWidth - btnW
                else
                    btnX = x
                end
                textX = x + btnW + txtPadding
                textEX = x + w
            end
        elseif ha == "center" then
            if side == "right" then
                if ba == "right" then
                    btnX = x + w - btnW
                    textX = x
                    textEX = x + w - btnW - txtPadding
                else
                    btnX = x + (w - btnW + textWidth) / 2
                    textX = x
                    textEX = x + w - btnW - txtPadding
                end
            else
                if ba == "right" then
                    btnX = x + (w - btnW - textWidth) / 2
                    textX = x + btnW + txtPadding
                    textEX = x + w
                else
                    btnX = x
                    textX = x + btnW + txtPadding
                    textEX = x + w
                end
            end
        else -- "left"
            if side == "right" then
                if ba == "right" then
                    btnX = x + w - btnW
                else
                    btnX = x + textWidth
                end
                textX = x
                textEX = x + w - btnW - txtPadding
            else
                btnX = x
                textX = x + btnW + txtPadding
                textEX = x + w
            end
        end

        -- 绘制按钮
        local btnY = y + h * 0.5 - btnH * 0.5
        if finalImage then
            dxDrawImage(btnX, btnY, btnW, btnH, finalImage, 0, 0, 0, finalColor, self.dt.postGUI)
        else
            dxDrawRectangle(btnX, btnY, btnW, btnH, finalColor, self.dt.postGUI)
        end

        -- 绘制文本
        if self.dt._tr and self.dt._tr:needsDraw() then
            local tr = self.dt._tr
            tr:setRenderArea(textX, y, textEX - textX, h)
            tr:setAlignX(ha)
            tr:setAlignY(self.dt.alignment[2])
            tr:setDefaultColor(self.dt.textColor)
            tr:setDefaultFont(self.dt.font or "default")
            tr:setDefaultScale(self.dt.textSize[1], self.dt.textSize[2])
            tr:setAlpha(self.dt.transparent or 1)
            tr:setPostGUI(self.dt.postGUI)
            tr:render(false)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

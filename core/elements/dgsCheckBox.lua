--[[
================================================================================
DGS4 复选框元素 - dgsCheckBox
================================================================================

三态复选框：checked(true) / unchecked(false) / indeterminate(nil)
每种状态支持三态按钮样式 (normal / hovering / clicked)
继承链：dgsElement → dgsElement2D → dgsCheckBox
]]

-- @dgsLazy 首次调用 dgsCheckBox 才加载
class "dgsCheckBox" { extends = {dgsElement2D},
    dgsCheckBox = function(self, parent, x, y, w, h, text, state)
        -- 调用父类初始化
        dgsElement2D.dgsElement2D(self, "dgs-checkbox")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 24

        -- 核心状态: true=选中, false=未选中, nil=不确定
        self.dt.state = state or false
        self.dt.text = text or ""
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.textSize = {1, 1}
        self.dt.textPadding = {2, false}     -- {size, isRelative}
        self.dt.textOffset = nil
        self.dt.font = "default"
        self.dt.clip = false
        self.dt.wordBreak = false
        self.dt.colorCoded = false
        self.dt.shadow = nil

        -- 按钮布局
        self.dt.buttonSide = "left"          -- "left" or "right"
        self.dt.buttonAlignment = "left"     -- "left" or "right"
        self.dt.buttonSize = {16, false, false} -- {size, heightOrNil, isRelative}
        self.dt.alignment = {"left", "center"}  -- {horizontal, vertical}

        -- 三态颜色: {normal, hovering, clicked}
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
        self.dt.colorIndeterminate = {
            tocolor(255, 255, 255, 255),
            tocolor(220, 220, 220, 255),
            tocolor(180, 180, 180, 255)
        }

        -- 三态图片: {normal, hovering, clicked}
        self.dt.imageChecked = {nil, nil, nil}
        self.dt.imageUnchecked = {nil, nil, nil}
        self.dt.imageIndeterminate = {nil, nil, nil}

        self.dt._tr = dgsTextRenderer(nil, { width = w, height = h,
            alignX = self.dt.alignment[1], alignY = self.dt.alignment[2] })
        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    -- 辅助函数: 应用透明度到颜色
    _applyAlpha = function(self, color)
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * self.dt.transparent)
        return tocolor(r, g, b, a)
    end,

    -- 辅助函数: 计算按钮实际像素尺寸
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

    -- 辅助函数: 获取鼠标交互状态索引 (1=normal, 2=hovering, 3=clicked)
    _getMouseStateIdx = function(self)
        if gElementState.hovered == self then
            if gElementState.clickCandidates["left"] == self then
                return 3
            end
            return 2
        end
        return 1
    end,

    -- 辅助函数: 获取当前状态的图片集和颜色集
    _getStateAssets = function(self)
        local st = self.dt.state
        if st == true then
            return self.dt.imageChecked, self.dt.colorChecked
        elseif st == false then
            return self.dt.imageUnchecked, self.dt.colorUnchecked
        else
            return self.dt.imageIndeterminate, self.dt.colorIndeterminate
        end
    end,

--[[
================================================================================
状态管理
================================================================================
]]
    setState = function(self, state)
        local oldState = self.dt.state
        if state ~= oldState then
            self.dt.state = state
            self:markDirty()
            self:triggerEvent("onDgsStateChange", state, oldState)
        end
    end,
    getState = function(self)
        return self.dt.state
    end,

--[[
================================================================================
文本管理
================================================================================
]]
    setText = function(self, data)
        local text = dgsTranslateSetText(self, data)
        self.dt.text = text
        self.dt._tr:setText(text, self.dt.textColor, self.dt.font or "default", self.dt.textSize[1])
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

    setColorIndeterminate = function(self, normal, hovering, clicked)
        self.dt.colorIndeterminate = {
            normal or tocolor(255, 255, 255, 255),
            hovering or normal or tocolor(220, 220, 220, 255),
            clicked or normal or tocolor(180, 180, 180, 255)
        }
        self:markDirty()
    end,
    getColorIndeterminate = function(self)
        return self.dt.colorIndeterminate[1], self.dt.colorIndeterminate[2], self.dt.colorIndeterminate[3]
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

    setImageIndeterminate = function(self, normal, hovering, clicked)
        self.dt.imageIndeterminate = {normal, hovering or normal, clicked or normal}
        self:markDirty()
    end,
    getImageIndeterminate = function(self)
        return self.dt.imageIndeterminate[1], self.dt.imageIndeterminate[2], self.dt.imageIndeterminate[3]
    end,

--[[
================================================================================
更新与渲染
================================================================================
]]
    destroy = function(self)
        if self.dt._tr then self.dt._tr:destroy(); self.dt._tr = nil end
        dgsElement2D.destroy(self)
    end,

    update = function(self)
        dgsElement2D.update(self)
    end,

    render = function(self)
        if not self:isVisible() then return end
        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        local stateIdx = self:_getMouseStateIdx()
        local images, colors = self:_getStateAssets()

        local finalColor = colors[stateIdx]
        local finalImage = images[stateIdx]

        -- 应用透明度
        finalColor = self:_applyAlpha(finalColor)

        -- 计算按钮尺寸
        local btnW, btnH = self:_calcButtonSize(w, h)

        -- 计算文本间距和宽度
        local txtPadding = self.dt.textPadding[2] and self.dt.textPadding[1] * w or self.dt.textPadding[1]
        local textWidth = 0
        if self.dt.text and #self.dt.text > 0 then
            textWidth = dxGetTextWidth(self.dt.text, self.dt.textSize[1], self.dt.font, self.dt.colorCoded)
        end

        -- 布局计算 (按钮位置、文本区域)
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

        -- 绘制按钮图片或矩形
        local btnY = y + h * 0.5 - btnH * 0.5
        if finalImage then
            dxDrawImage(btnX, btnY, btnW, btnH, finalImage, 0, 0, 0, finalColor, self.dt.postGUI)
        else
            dxDrawRectangle(btnX, btnY, btnW, btnH, finalColor, self.dt.postGUI)
        end

        -- 文本 (dgsTextRenderer)
        if self.dt._tr then
            local tr = self.dt._tr
            tr:setRenderArea(textX, y, textEX - textX, h)
            tr:setAlignX(ha)
            tr:setAlignY(self.dt.alignment[2])
            tr:setClip(self.dt.clip)
            tr:setWordBreak(self.dt.wordBreak)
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

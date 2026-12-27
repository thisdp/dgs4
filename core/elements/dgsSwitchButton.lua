--[[
================================================================================
DGS4 开关按钮元素 - dgsSwitchButton
================================================================================

开关按钮（类似 iOS 的 toggle switch），支持滑轨+滑块的滑动动画。
两态：on(true) / off(false)
继承链：dgsElement → dgsElement2D → dgsSwitchButton
]]

-- @dgsLazy 首次调用 dgsSwitchButton 才加载
class "dgsSwitchButton" { extends = {dgsElement2D},
    dgsSwitchButton = function(self, parent, x, y, w, h, state, textOn, textOff)
        -- 调用父类初始化
        dgsElement2D.dgsElement2D(self, "dgs-switchbutton")

        x = x or 0
        y = y or 0
        w = w or 60
        h = h or 30

        -- 核心状态
        self.dt.state = state or false
        self.dt.stateAnim = state and 1 or -1   -- 动画进度: 1=on, -1=off
        self.dt.isReverse = false

        -- 动画
        self.dt.cursorMoveSpeed = 0.2            -- 每帧插值速度

        -- 文本
        self.dt.textOn = textOn or ""
        self.dt.textOff = textOff or ""
        self.dt.textColorOn = tocolor(250, 250, 250, 255)
        self.dt.textColorOff = tocolor(250, 250, 250, 255)
        self.dt.textSize = {1, 1}
        self.dt.textOffset = {0.25, true}        -- {offset, isRelative}
        self.dt.font = "default"
        self.dt.clip = false
        self.dt.wordBreak = false
        self.dt.colorCoded = false
        self.dt.shadow = nil
        self.dt._tr = dgsTextRenderer(nil, { width = w or 60, height = h or 30,
            alignX = "center", alignY = "center" })

        -- 视觉样式: 1=经典开关, 2=纹理开关
        self.dt.style = 1

        -- 滑轨 (trough) 颜色: {normal, hovering, clicked}
        self.dt.colorOn = {
            tocolor(60, 120, 220, 255),
            tocolor(80, 140, 240, 255),
            tocolor(40, 100, 200, 255)
        }
        self.dt.colorOff = {
            tocolor(60, 60, 60, 255),
            tocolor(80, 80, 80, 255),
            tocolor(40, 40, 40, 255)
        }

        -- 滑块 (thumb/cursor) 颜色
        self.dt.cursorColor = {
            tocolor(255, 255, 255, 255),
            tocolor(240, 240, 240, 255),
            tocolor(200, 200, 200, 255)
        }

        -- 滑轨图片
        self.dt.imageOn = {nil, nil, nil}
        self.dt.imageOff = {nil, nil, nil}

        -- 滑块图片
        self.dt.cursorImage = {nil, nil, nil}

        -- 尺寸
        self.dt.cursorLength = {0.5, true}       -- {size, isRelative}
        self.dt.cursorWidth = {1, true}          -- {size, isRelative}
        self.dt.troughWidth = {0.6, true}        -- {size, isRelative}

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    -- 辅助函数: 解析相对尺寸
    _resolveSize = function(self, value, base)
        if type(value) == "table" then
            return value[2] and value[1] * base or value[1]
        end
        return value or 0
    end,

    -- 辅助函数: 应用透明度
    _applyAlpha = function(self, color)
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * self.dt.transparent)
        return tocolor(r, g, b, a)
    end,

    -- 辅助函数: 鼠标状态索引
    _getMouseStateIdx = function(self, cx, cw)
        if gElementState.hovered == self then
            -- 检测鼠标是否在滑块上
            if cx and cw then
                -- 简化：悬停时默认为滑块区域 hover，实际需检测坐标
                -- gElementState.mouseX/gElementState.mouseY 可用于精确检测
                if gElementState.clickCandidates["left"] == self then
                    return 3
                end
                return 1  -- 悬停在轨道但不在滑块上时保持 normal
            end
            if gElementState.clickCandidates["left"] == self then
                return 3
            end
            return 1
        end
        return 1
    end,

--[[
================================================================================
状态管理
================================================================================
]]
    setState = function(self, state)
        state = state and true or false
        if self.dt.state ~= state then
            local oldState = self.dt.state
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
    setText = function(self, textOn, textOff)
        if textOn ~= nil then self.dt.textOn = tostring(textOn) end
        if textOff ~= nil then self.dt.textOff = tostring(textOff) end
        local activeText = self.dt.state and self.dt.textOn or self.dt.textOff
        local activeColor = self.dt.state and self.dt.textColorOn or self.dt.textColorOff
        self.dt._tr:setText(activeText, activeColor, self.dt.font or "default", (self.dt.textSize and self.dt.textSize[1]) or 1)
        self:markDirty()
    end,
    getText = function(self)
        return self.dt.textOn, self.dt.textOff
    end,

    setTextColorOn = function(self, color)
        self.dt.textColorOn = color
        self:markDirty()
    end,
    getTextColorOn = function(self)
        return self.dt.textColorOn
    end,

    setTextColorOff = function(self, color)
        self.dt.textColorOff = color
        self:markDirty()
    end,
    getTextColorOff = function(self)
        return self.dt.textColorOff
    end,

    setTextSize = function(self, scaleX, scaleY)
        self.dt.textSize = {scaleX or 1, scaleY or scaleX or 1}
        self:markDirty()
    end,
    getTextSize = function(self)
        return self.dt.textSize[1], self.dt.textSize[2]
    end,

    setFont = function(self, font)
        self.dt.font = font
        self:markDirty()
    end,
    getFont = function(self)
        return self.dt.font
    end,

    setTextOffset = function(self, offset, relative)
        self.dt.textOffset = {offset or 0.25, relative or true}
        self:markDirty()
    end,
    getTextOffset = function(self)
        return self.dt.textOffset[1], self.dt.textOffset[2]
    end,

--[[
================================================================================
样式与尺寸管理
================================================================================
]]
    setStyle = function(self, style)
        if style >= 1 and style <= 2 then
            self.dt.style = style
            self:markDirty()
        end
    end,
    getStyle = function(self)
        return self.dt.style
    end,

    setColorOn = function(self, normal, hovering, clicked)
        self.dt.colorOn = {
            normal or tocolor(60, 120, 220, 255),
            hovering or normal or tocolor(80, 140, 240, 255),
            clicked or normal or tocolor(40, 100, 200, 255)
        }
        self:markDirty()
    end,
    getColorOn = function(self)
        return self.dt.colorOn[1], self.dt.colorOn[2], self.dt.colorOn[3]
    end,

    setColorOff = function(self, normal, hovering, clicked)
        self.dt.colorOff = {
            normal or tocolor(60, 60, 60, 255),
            hovering or normal or tocolor(80, 80, 80, 255),
            clicked or normal or tocolor(40, 40, 40, 255)
        }
        self:markDirty()
    end,
    getColorOff = function(self)
        return self.dt.colorOff[1], self.dt.colorOff[2], self.dt.colorOff[3]
    end,

    setCursorColor = function(self, normal, hovering, clicked)
        self.dt.cursorColor = {
            normal or tocolor(255, 255, 255, 255),
            hovering or normal or tocolor(240, 240, 240, 255),
            clicked or normal or tocolor(200, 200, 200, 255)
        }
        self:markDirty()
    end,
    getCursorColor = function(self)
        return self.dt.cursorColor[1], self.dt.cursorColor[2], self.dt.cursorColor[3]
    end,

    setCursorLength = function(self, length, relative)
        self.dt.cursorLength = {length or 0.5, relative or true}
        self:markDirty()
    end,
    getCursorLength = function(self)
        return self.dt.cursorLength[1], self.dt.cursorLength[2]
    end,

    setCursorWidth = function(self, width, relative)
        self.dt.cursorWidth = {width or 1, relative or true}
        self:markDirty()
    end,
    getCursorWidth = function(self)
        return self.dt.cursorWidth[1], self.dt.cursorWidth[2]
    end,

    setTroughWidth = function(self, width, relative)
        self.dt.troughWidth = {width or 0.6, relative or true}
        self:markDirty()
    end,
    getTroughWidth = function(self)
        return self.dt.troughWidth[1], self.dt.troughWidth[2]
    end,

    setCursorMoveSpeed = function(self, speed)
        self.dt.cursorMoveSpeed = speed or 0.2
        self:markDirty()
    end,
    getCursorMoveSpeed = function(self)
        return self.dt.cursorMoveSpeed
    end,

    setImageOn = function(self, normal, hovering, clicked)
        self.dt.imageOn = {normal, hovering or normal, clicked or normal}
        self:markDirty()
    end,
    getImageOn = function(self)
        return self.dt.imageOn[1], self.dt.imageOn[2], self.dt.imageOn[3]
    end,

    setImageOff = function(self, normal, hovering, clicked)
        self.dt.imageOff = {normal, hovering or normal, clicked or normal}
        self:markDirty()
    end,
    getImageOff = function(self)
        return self.dt.imageOff[1], self.dt.imageOff[2], self.dt.imageOff[3]
    end,

    setCursorImage = function(self, normal, hovering, clicked)
        self.dt.cursorImage = {normal, hovering or normal, clicked or normal}
        self:markDirty()
    end,
    getCursorImage = function(self)
        return self.dt.cursorImage[1], self.dt.cursorImage[2], self.dt.cursorImage[3]
    end,

    setIsReverse = function(self, reverse)
        self.dt.isReverse = reverse and true or false
        self:markDirty()
    end,
    getIsReverse = function(self)
        return self.dt.isReverse
    end,

--[[
================================================================================
更新与渲染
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

        -- 计算尺寸
        local cursorLen = self:_resolveSize(self.dt.cursorLength, w)
        local cursorWid = self:_resolveSize(self.dt.cursorWidth, h)
        local troughWid = self:_resolveSize(self.dt.troughWidth, h)

        -- 动画进度: animProgress 0=on, 1=off
        local animProgress = (-self.dt.stateAnim + 1) * 0.5

        -- 滑块位置
        local cursorX = x + animProgress * (w - cursorLen)
        local cursorY = y + h / 2 - cursorWid / 2

        -- 当前显示状态（考虑 isReverse）
        local isReverse = self.dt.isReverse
        local displayedOn = self.dt.state ~= isReverse
        local text, textColor
        local xAdd = self.dt.textOffset[2] and w * self.dt.textOffset[1] or self.dt.textOffset[1]
        if displayedOn then
            text = self.dt.textOn
            textColor = self.dt.textColorOn
            if isReverse then xAdd = xAdd end  -- keep direction
        else
            text = self.dt.textOff
            textColor = self.dt.textColorOff
            if not isReverse then xAdd = xAdd end
        end

        -- 鼠标状态
        local stateIdx = self:_getMouseStateIdx(cursorX, cursorLen)

        -- 颜色
        local colOn = self.dt.colorOn[stateIdx]
        local colOff = self.dt.colorOff[stateIdx]
        local colCursor = self.dt.cursorColor[stateIdx]

        colOn = self:_applyAlpha(colOn)
        colOff = self:_applyAlpha(colOff)
        colCursor = self:_applyAlpha(colCursor)

        local imgOn = self.dt.imageOn[stateIdx]
        local imgOff = self.dt.imageOff[stateIdx]
        local imgCursor = self.dt.cursorImage[stateIdx]

        local txtColor = self:_applyAlpha(textColor)

        if self.dt.style == 1 then
            -- 经典开关: On/Off 分段轨道 + 滑块
            local xOn, xOff, yOn, yOff, wOn, wOff, hOn, hOff
            local troughY = y + h / 2 - troughWid / 2

            if isReverse then
                xOff = cursorX + cursorLen / 2
                wOff = w - (cursorX - x + cursorLen / 2)
                xOn = x
                wOn = cursorX - x + cursorLen / 2
            else
                xOn = cursorX + cursorLen / 2
                wOn = w - (cursorX - x + cursorLen / 2)
                xOff = x
                wOff = cursorX - x + cursorLen / 2
            end

            -- 绘制 On 段
            if wOn > 0 then
                if imgOn then
                    dxDrawImage(xOn, troughY, wOn, troughWid, imgOn, 0, 0, 0, colOn, self.dt.postGUI)
                else
                    dxDrawRectangle(xOn, troughY, wOn, troughWid, colOn, self.dt.postGUI)
                end
            end

            -- 绘制 Off 段
            if wOff > 0 then
                if imgOff then
                    dxDrawImage(xOff, troughY, wOff, troughWid, imgOff, 0, 0, 0, colOff, self.dt.postGUI)
                else
                    dxDrawRectangle(xOff, troughY, wOff, troughWid, colOff, self.dt.postGUI)
                end
            end

            -- 绘制滑块
            if imgCursor then
                dxDrawImage(cursorX, cursorY, cursorLen, cursorWid, imgCursor, 0, 0, 0, colCursor, self.dt.postGUI)
            else
                dxDrawRectangle(cursorX, cursorY, cursorLen, cursorWid, colCursor, self.dt.postGUI)
            end

        elseif self.dt.style == 2 then
            -- 纹理开关: UV 分段
            local troughY = y + h / 2 - troughWid / 2
            local xOn, xOff, wOn, wOff

            if isReverse then
                xOff = cursorX + cursorLen / 2
                wOff = w - (cursorX - x + cursorLen / 2)
                xOn = x
                wOn = cursorX - x + cursorLen / 2
            else
                xOn = cursorX + cursorLen / 2
                wOn = w - (cursorX - x + cursorLen / 2)
                xOff = x
                wOff = cursorX - x + cursorLen / 2
            end

            if wOn > 0 then
                if imgOn then
                    local matW, matH = dxGetMaterialSize(imgOn)
                    dxDrawImageSection(xOn, troughY, wOn, troughWid,
                        (xOn - x) / w * matW, 0, wOn / w * matW, matH,
                        imgOn, 0, 0, 0, colOn, self.dt.postGUI)
                else
                    dxDrawRectangle(xOn, troughY, wOn, troughWid, colOn, self.dt.postGUI)
                end
            end

            if wOff > 0 then
                if imgOff then
                    local matW, matH = dxGetMaterialSize(imgOff)
                    dxDrawImageSection(xOff, troughY, wOff, troughWid,
                        (xOff - x) / w * matW, 0, wOff / w * matW, matH,
                        imgOff, 0, 0, 0, colOff, self.dt.postGUI)
                else
                    dxDrawRectangle(xOff, troughY, wOff, troughWid, colOff, self.dt.postGUI)
                end
            end

            -- 滑块
            if imgCursor then
                dxDrawImage(cursorX, cursorY, cursorLen, cursorWid, imgCursor, 0, 0, 0, colCursor, self.dt.postGUI)
            else
                dxDrawRectangle(cursorX, cursorY, cursorLen, cursorWid, colCursor, self.dt.postGUI)
            end
        end

        -- 绘制文本
        if text and #text > 0 then
            local dir = isReverse and -1 or 1
            local textOffset = xAdd * dir * (displayedOn and 1 or -1)
            local textX = x + w * 0.5 + textOffset - cursorLen
            local textEX = x + w * 0.5 + textOffset + cursorLen
            dxDrawText(text, textX, y, textEX, y + h, txtColor,
                self.dt.textSize[1], self.dt.textSize[2], self.dt.font,
                "center", "center", self.dt.clip, self.dt.wordBreak,
                self.dt.postGUI, self.dt.colorCoded)
        end

        -- 更新动画 (每帧插值)
        if self.dt.stateAnim ~= (self.dt.state and 1 or -1) then
            local target = self.dt.state and 1 or -1
            local speed = self.dt.cursorMoveSpeed
            local newAnim = self.dt.stateAnim + target * speed
            if target == 1 then
                self.dt.stateAnim = math.min(newAnim, 1)
            else
                self.dt.stateAnim = math.max(newAnim, -1)
            end
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

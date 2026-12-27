--[[
================================================================================
DGS4 滚动条元素 - dgsScrollBar
================================================================================

三段式结构：[箭头] [轨道前段] [滑块(Cursor)] [轨道后段] [箭头]
交互区域索引：1=左/上箭头, 2=轨道前段, 3=滑块, 4=轨道后段, 5=右/下箭头

继承链：dgsElement → dgsElement2D → dgsScrollBar
类型名: "dgs-scrollbar"
================================================================================
]]

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsScrollBar" { extends = {dgsElement2D},
--[[
================================================================================
构造函数
================================================================================
]]
    dgsScrollBar = function(self, parent, x, y, w, h, isHorizontal)
        dgsElement2D.dgsElement2D(self, "dgs-scrollbar")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 20
        isHorizontal = isHorizontal or false

        -- 核心属性
        self.dt.isHorizontal = isHorizontal
        self.dt.scrollPosition = 0

        -- 尺寸属性: {value, isRelative} 模式
        self.dt.cursorWidth = {20, false}
        self.dt.cursorLength = {30, false}
        self.dt.arrowWidth = {15, false}
        self.dt.troughWidth = {8, false}

        -- 行为属性
        self.dt.grades = -1              -- -1 = 禁用分级, >0 = 启用N级
        self.dt.multiplier = {1, false}  -- {value, isRelative} 滚轮倍率
        self.dt.locked = false
        self.dt.scrollArrow = true
        self.dt.wheelReversed = false
        self.dt.troughClickAction = "step"  -- "jump" / "step" / "none"
        self.dt.map = {0, 100}
        self.dt.minLength = 5

        -- 三态颜色: {normal, hovering, clicked}
        self.dt.arrowColor = {
            tocolor(180, 180, 180, 255),
            tocolor(220, 220, 220, 255),
            tocolor(255, 255, 255, 255)
        }
        self.dt.cursorColor = {
            tocolor(140, 140, 140, 255),
            tocolor(180, 180, 180, 255),
            tocolor(220, 220, 220, 255)
        }
        -- 轨道两段颜色: {前半段, 后半段}
        self.dt.troughColor = {
            tocolor(60, 60, 60, 255),
            tocolor(60, 60, 60, 255)
        }

        -- 可选图片
        self.dt.arrowImage = nil
        self.dt.cursorImage = nil
        self.dt.troughImage = nil
        self.dt.bgColor = nil
        self.dt.bgImage = nil

        -- 鼠标交互状态
        self.dt._mouse = {
            hoveredSection = 0,   -- 0=none, 1-5=sections
            clickSection = 0,     -- 当前被按下的区域
            isDragging = false,
            dragStartPos = 0,     -- 拖动起始的鼠标位置(沿滚动轴)
            dragStartScroll = 0,  -- 拖动起始的scrollPosition
            dragMoveHandler = nil,-- 全局 onClientCursorMove handler
        }

        -- 上一帧计算的布局缓存(用于事件处理)
        self.dt._layout = {
            arrowSize = 0,
            slotRange = 0,
            cursorLen = 0,
            csRange = 0,
        }

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)

        -- 绑定事件(通过DGS4事件系统, 绑定到self.dt.element)
        self:addEventListener("onDgsMouseDown", self._onMouseDown)
        self:addEventListener("onDgsMouseUp", self._onMouseUp)
        self:addEventListener("onDgsMouseWheel", self._onMouseWheel)
        self:addEventListener("onDgsMouseEnter", self._onMouseEnter)
        self:addEventListener("onDgsMouseLeave", self._onMouseLeave)

        return self
    end,

--[[
================================================================================
内部辅助函数
================================================================================
]]

    -- 解析 {value, isRelative} 属性
    -- perpendicularSize: 垂直方向的尺寸(用于宽度类属性)
    -- baseRange: 基准范围(用于长度类属性, 如cursorLength相对于slotRange)
    _resolveRelValue = function(self, valTbl, perpendicularSize, baseRange)
        local value, isRelative = valTbl[1], valTbl[2]
        if isRelative and baseRange then
            return value * baseRange
        elseif isRelative then
            return value * (perpendicularSize or 100)
        else
            return value
        end
    end,

    -- 应用全局透明度到颜色
    _applyAlpha = function(self, color)
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * self.dt.transparent)
        return tocolor(r, g, b, a)
    end,

    -- 检测鼠标在哪个交互区域(1-5), 0=不在任何区域
    _detectSection = function(self, localX, localY, layout, w, h)
        if localX < 0 or localY < 0 then return 0 end
        local isH = self.dt.isHorizontal
        local arrowSize = layout.arrowSize
        local slotRange = layout.slotRange
        local cursorLen = layout.cursorLen
        local csRange = layout.csRange
        local cursorPos = arrowSize + self.dt.scrollPosition * 0.01 * csRange

        local troughWidth = self:_resolveRelValue(self.dt.troughWidth, isH and h or w)
        local cursorWidth = self:_resolveRelValue(self.dt.cursorWidth, isH and h or w)

        local halfTotal, halfTrough, halfCursor, halfArrow
        if isH then
            if localX > w or localY > h then return 0 end
            halfTotal = h / 2
            halfArrow = arrowSize / 2
            halfTrough = troughWidth / 2
            halfCursor = cursorWidth / 2

            if localX >= 0 and localX <= arrowSize then
                if math.abs(halfTotal - localY) <= halfArrow then return 1 end
            elseif localX < cursorPos then
                if math.abs(halfTotal - localY) <= halfTrough then return 2 end
            elseif localX <= cursorPos + cursorLen then
                if math.abs(halfTotal - localY) <= halfCursor then return 3 end
            elseif localX < w - arrowSize then
                if math.abs(halfTotal - localY) <= halfTrough then return 4 end
            elseif localX <= w then
                if math.abs(halfTotal - localY) <= halfArrow then return 5 end
            end
        else
            if localX > w or localY > h then return 0 end
            halfTotal = w / 2
            halfArrow = arrowSize / 2
            halfTrough = troughWidth / 2
            halfCursor = cursorWidth / 2

            if localY >= 0 and localY <= arrowSize then
                if math.abs(halfTotal - localX) <= halfArrow then return 1 end
            elseif localY < cursorPos then
                if math.abs(halfTotal - localX) <= halfTrough then return 2 end
            elseif localY <= cursorPos + cursorLen then
                if math.abs(halfTotal - localX) <= halfCursor then return 3 end
            elseif localY < h - arrowSize then
                if math.abs(halfTotal - localX) <= halfTrough then return 4 end
            elseif localY <= h then
                if math.abs(halfTotal - localX) <= halfArrow then return 5 end
            end
        end
        return 0
    end,

    -- 获取区域的当前颜色索引: 1=normal, 2=hovering, 3=clicked
    _getSectionColorIdx = function(self, section)
        local mouse = self.dt._mouse
        if section == mouse.clickSection then
            -- 检查全局点击状态: 如果是拖动滑块, 保持clicked状态
            if section == 3 and mouse.isDragging then
                return 3
            end
            -- 检查该区域是否仍然被按下 (通过全局clickCandidates)
            if gElementState.clickCandidates["left"] == self then
                return 3
            end
        end
        if section == mouse.hoveredSection then
            -- 如果该区域被点击中, 但鼠标移动到了其他区域, 且全局仍认为按下的是我们
            if mouse.clickSection == section and gElementState.clickCandidates["left"] == self then
                return 3
            end
            return 2
        end
        return 1
    end,

--[[
================================================================================
属性 Getter/Setter
================================================================================
]]

    setScrollPosition = function(self, pos)
        if not self:isValid() then return false end
        pos = math.clamp(tonumber(pos) or 0, 0, 100)
        local grades = self.dt.grades
        if grades and grades > 0 then
            pos = math.floor(pos / 100 * grades + 0.5) / grades * 100
        end
        if self.dt.scrollPosition ~= pos then
            local oldPos = self.dt.scrollPosition
            if not self.dt.locked then
                self.dt.scrollPosition = pos
                self:markDirty()
                self:triggerEvent("onDgsScroll", pos, oldPos)
            end
        end
        return true
    end,
    getScrollPosition = function(self)
        return self.dt.scrollPosition
    end,

    setCursorWidth = function(self, width, relative)
        self.dt.cursorWidth = {tonumber(width) or 20, relative or false}
        self:markDirty()
        return true
    end,
    getCursorWidth = function(self, relative)
        return self:_resolveRelValue(self.dt.cursorWidth, nil, nil)
    end,

    setCursorLength = function(self, length, relative)
        length = tonumber(length) or 30
        if length < self.dt.minLength then length = self.dt.minLength end
        self.dt.cursorLength = {length, relative or false}
        self:markDirty()
        return true
    end,
    getCursorLength = function(self, relative)
        return self:_resolveRelValue(self.dt.cursorLength, nil, nil)
    end,

    setArrowWidth = function(self, width, relative)
        self.dt.arrowWidth = {tonumber(width) or 15, relative or false}
        self:markDirty()
        return true
    end,
    getArrowWidth = function(self)
        return self:_resolveRelValue(self.dt.arrowWidth, nil, nil)
    end,
    -- 别名
    setArrowSize = function(self, size, relative)
        return self:setArrowWidth(size, relative)
    end,
    getArrowSize = function(self)
        return self:getArrowWidth()
    end,

    setTroughWidth = function(self, width, relative)
        self.dt.troughWidth = {tonumber(width) or 8, relative or false}
        self:markDirty()
        return true
    end,
    getTroughWidth = function(self)
        return self:_resolveRelValue(self.dt.troughWidth, nil, nil)
    end,

    setGrades = function(self, grades)
        grades = tonumber(grades) or -1
        self.dt.grades = grades
        -- 重置当前级别
        if grades > 0 then
            local currentGrade = math.floor(self.dt.scrollPosition / 100 * grades + 0.5)
            self.dt._currentGrade = currentGrade
        else
            self.dt._currentGrade = nil
        end
        self:markDirty()
        return true
    end,
    getGrades = function(self)
        return self.dt.grades
    end,

    setLocked = function(self, locked)
        self.dt.locked = locked and true or false
        return true
    end,
    getLocked = function(self)
        return self.dt.locked
    end,

    setScrollArrow = function(self, show)
        self.dt.scrollArrow = show and true or false
        self:markDirty()
        return true
    end,
    getScrollArrow = function(self)
        return self.dt.scrollArrow
    end,

    setWheelReversed = function(self, reversed)
        self.dt.wheelReversed = reversed and true or false
        return true
    end,
    getWheelReversed = function(self)
        return self.dt.wheelReversed
    end,

    setTroughClickAction = function(self, action)
        if action == "jump" or action == "step" or action == "none" then
            self.dt.troughClickAction = action
            return true
        end
        return false
    end,
    getTroughClickAction = function(self)
        return self.dt.troughClickAction
    end,

    setArrowColor = function(self, normal, hovering, clicked)
        self.dt.arrowColor = {
            normal or tocolor(180, 180, 180, 255),
            hovering or normal or tocolor(220, 220, 220, 255),
            clicked or normal or tocolor(255, 255, 255, 255)
        }
        self:markDirty()
        return true
    end,
    getArrowColor = function(self)
        return self.dt.arrowColor[1], self.dt.arrowColor[2], self.dt.arrowColor[3]
    end,

    setCursorColor = function(self, normal, hovering, clicked)
        self.dt.cursorColor = {
            normal or tocolor(140, 140, 140, 255),
            hovering or normal or tocolor(180, 180, 180, 255),
            clicked or normal or tocolor(220, 220, 220, 255)
        }
        self:markDirty()
        return true
    end,
    getCursorColor = function(self)
        return self.dt.cursorColor[1], self.dt.cursorColor[2], self.dt.cursorColor[3]
    end,

    setTroughColor = function(self, color1, color2)
        self.dt.troughColor = {
            color1 or tocolor(60, 60, 60, 255),
            color2 or color1 or tocolor(60, 60, 60, 255)
        }
        self:markDirty()
        return true
    end,
    getTroughColor = function(self)
        return self.dt.troughColor[1], self.dt.troughColor[2]
    end,

    setBackgroundColor = function(self, color)
        self.dt.bgColor = color
        self:markDirty()
        return true
    end,
    getBackgroundColor = function(self)
        return self.dt.bgColor
    end,

--[[
================================================================================
事件处理
================================================================================
]]

    _onMouseDown = function(self, button)
        if button ~= "left" then return end
        if self.dt.locked then return end

        local c = self.dt.cache
        local mx = gInputState.mousePos.x
        local my = gInputState.mousePos.y
        local localX = mx - c.position.x
        local localY = my - c.position.y

        local layout = self.dt._layout
        local section = self:_detectSection(localX, localY, layout, c.size.w, c.size.h)
        self.dt._mouse.clickSection = section

        if section == 0 then return end

        if section == 1 then
            -- 点击左/上箭头: 向负方向步进
            self:_scrollByGrade(-1)
        elseif section == 5 then
            -- 点击右/下箭头: 向正方向步进
            self:_scrollByGrade(1)
        elseif section == 2 or section == 4 then
            -- 点击轨道
            local action = self.dt.troughClickAction
            if action == "jump" then
                -- 跳转到点击位置
                local ratio
                local csRange = layout.csRange
                if csRange > 0 then
                    if self.dt.isHorizontal then
                        ratio = (localX - layout.arrowSize - layout.cursorLen / 2) / csRange
                    else
                        ratio = (localY - layout.arrowSize - layout.cursorLen / 2) / csRange
                    end
                    ratio = math.clamp(ratio, 0, 1)
                    self:setScrollPosition(ratio * 100)
                end
            elseif action == "step" then
                -- 步进: 根据点击位置在轨道前半段还是后半段决定方向
                if section == 2 then
                    self:_scrollByGrade(-1)
                else
                    self:_scrollByGrade(1)
                end
            end
        elseif section == 3 then
            -- 点击滑块: 开始拖动
            self.dt._mouse.isDragging = true
            if self.dt.isHorizontal then
                self.dt._mouse.dragStartPos = mx
            else
                self.dt._mouse.dragStartPos = my
            end
            self.dt._mouse.dragStartScroll = self.dt.scrollPosition

            -- 注册全局鼠标移动监听
            if not self.dt._mouse.dragMoveHandler then
                self.dt._mouse.dragMoveHandler = function(_, _, absX, absY)
                    if not self:isValid() then return end
                    if self.dt._mouse.isDragging then
                        local layout2 = self.dt._layout
                        local csRange = layout2.csRange
                        if csRange > 0 then
                            local currentPos
                            if self.dt.isHorizontal then
                                currentPos = absX
                            else
                                currentPos = absY
                            end
                            local delta = currentPos - self.dt._mouse.dragStartPos
                            local scrollDelta = delta / csRange * 100
                            local newPos = math.clamp(self.dt._mouse.dragStartScroll + scrollDelta, 0, 100)
                            self:setScrollPosition(newPos)
                        end
                    end
                end
                addEventHandler("onClientCursorMove", root, self.dt._mouse.dragMoveHandler)
            end
        end
    end,

    _onMouseUp = function(self, button)
        if button ~= "left" then return end

        self.dt._mouse.clickSection = 0
        self.dt._mouse.isDragging = false

        -- 移除全局鼠标移动监听
        if self.dt._mouse.dragMoveHandler then
            removeEventHandler("onClientCursorMove", root, self.dt._mouse.dragMoveHandler)
            self.dt._mouse.dragMoveHandler = nil
        end
    end,

    _onMouseWheel = function(self, direction)
        if self.dt.locked then return end
        -- direction: "up" or "down"
        local isDown = (direction == "down")
        self:_scrollByWheel(isDown)
    end,

    _onMouseEnter = function(self)
        -- 悬停状态在 render 中根据 _detectSection 更新
    end,

    _onMouseLeave = function(self)
        self.dt._mouse.hoveredSection = 0
    end,

    -- 滚轮滚动
    _scrollByWheel = function(self, isDown)
        local speed = 1
        local multiplier, rltMult = self.dt.multiplier[1], self.dt.multiplier[2]
        local layout = self.dt._layout
        local slotRange = layout.slotRange or 100

        local offsetPercent
        if rltMult then
            offsetPercent = multiplier * slotRange / slotRange * 100
        else
            offsetPercent = multiplier / slotRange * 100
        end

        local grades = self.dt.grades
        if grades and grades > 0 then
            offsetPercent = math.max(100 / grades, offsetPercent)
        end

        local direction = self.dt.wheelReversed and -1 or 1
        local delta
        if isDown then
            delta = offsetPercent * direction
        else
            delta = -offsetPercent * direction
        end

        local newPos = math.clamp(self.dt.scrollPosition + delta, 0, 100)
        self:setScrollPosition(newPos)
    end,

    -- 按级别步进
    _scrollByGrade = function(self, direction)
        local grades = self.dt.grades
        local delta
        if grades and grades > 0 then
            delta = 100 / grades * direction
        else
            delta = 10 * direction  -- 默认每步10%
        end
        local newPos = math.clamp(self.dt.scrollPosition + delta, 0, 100)
        self:setScrollPosition(newPos)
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
        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h

        local isH = self.dt.isHorizontal
        local scrollArrow = self.dt.scrollArrow

        -- 解析尺寸
        local arrowSize
        if not scrollArrow then
            arrowSize = 0
        else
            arrowSize = self:_resolveRelValue(self.dt.arrowWidth, isH and h or w)
        end
        local troughW = self:_resolveRelValue(self.dt.troughWidth, isH and h or w)
        local cursorW = self:_resolveRelValue(self.dt.cursorWidth, isH and h or w)

        local slotRange
        if isH then
            slotRange = w - arrowSize * 2
        else
            slotRange = h - arrowSize * 2
        end
        slotRange = math.max(slotRange, 0)

        local cursorLen
        local cursorLenVal, cursorLenRlt = self.dt.cursorLength[1], self.dt.cursorLength[2]
        if cursorLenRlt then
            cursorLen = cursorLenVal * slotRange
        else
            cursorLen = math.min(cursorLenVal, slotRange)
        end
        if cursorLen < self.dt.minLength then cursorLen = self.dt.minLength end
        if cursorLen > slotRange then cursorLen = slotRange end

        local csRange = slotRange - cursorLen
        if csRange < 0 then csRange = 0 end

        -- 保存布局数据(供事件处理使用)
        local layout = self.dt._layout
        layout.arrowSize = arrowSize
        layout.slotRange = slotRange
        layout.cursorLen = cursorLen
        layout.csRange = csRange

        -- 检测鼠标悬停区域
        local mx = gInputState.mousePos.x
        local my = gInputState.mousePos.y
        local localX = mx - x
        local localY = my - y
        local hoveredSection = self:_detectSection(localX, localY, layout, w, h)
        self.dt._mouse.hoveredSection = hoveredSection

        local cursorPos = arrowSize + self.dt.scrollPosition * 0.01 * csRange

        -- 应用透明度
        local parentAlpha = self.dt.transparent

        -- 绘制背景
        if self.dt.bgColor then
            local bgColor = self:_applyAlpha(self.dt.bgColor)
            if self.dt.bgImage then
                dxDrawImage(x, y, w, h, self.dt.bgImage, 0, 0, 0, bgColor, self.dt.postGUI)
            else
                dxDrawRectangle(x, y, w, h, bgColor, self.dt.postGUI)
            end
        end

        -- 计算各区域的绘制颜色
        local arrowColorIdx1 = self:_getSectionColorIdx(1)
        local arrowColorIdx5 = self:_getSectionColorIdx(5)
        local cursorColorIdx = self:_getSectionColorIdx(3)
        local troughColorIdx2 = self:_getSectionColorIdx(2)
        local troughColorIdx4 = self:_getSectionColorIdx(4)

        if isH then
            -- === 水平模式 ===
            local troughPad = (h - troughW) / 2
            local cursorPad = (h - cursorW) / 2
            local arrowPad = (h - arrowSize) / 2

            -- 轨道前段
            local troughColor1 = self:_applyAlpha(self.dt.troughColor[1])
            local troughImg1 = self.dt.troughImage
            if type(troughImg1) == "table" then troughImg1 = troughImg1[1] end
            local trough1X = x + arrowSize
            local trough1W = cursorPos
            if trough1W > 0 then
                if troughImg1 then
                    dxDrawImage(trough1X, y + troughPad, trough1W, troughW, troughImg1, 0, 0, 0, troughColor1, self.dt.postGUI)
                else
                    dxDrawRectangle(trough1X, y + troughPad, trough1W, troughW, troughColor1, self.dt.postGUI)
                end
            end

            -- 轨道后段
            local troughColor2 = self:_applyAlpha(self.dt.troughColor[2])
            local troughImg2 = self.dt.troughImage
            if type(troughImg2) == "table" then troughImg2 = troughImg2[2] or troughImg2[1] end
            local trough2X = x + arrowSize + cursorPos + cursorLen
            local trough2W = w - arrowSize * 2 - cursorPos - cursorLen
            if trough2W > 0 then
                if troughImg2 then
                    dxDrawImage(trough2X, y + troughPad, trough2W, troughW, troughImg2, 0, 0, 0, troughColor2, self.dt.postGUI)
                else
                    dxDrawRectangle(trough2X, y + troughPad, trough2W, troughW, troughColor2, self.dt.postGUI)
                end
            end

            -- 左箭头
            if scrollArrow then
                local arrowColor1 = self:_applyAlpha(self.dt.arrowColor[arrowColorIdx1])
                local arrowX1 = x
                local arrowY = y + arrowPad
                if self.dt.arrowImage then
                    dxDrawImage(arrowX1, arrowY, arrowSize, arrowSize, self.dt.arrowImage, 0, 0, 0, arrowColor1, self.dt.postGUI)
                else
                    dxDrawRectangle(arrowX1, arrowY, arrowSize, arrowSize, arrowColor1, self.dt.postGUI)
                    -- 绘制箭头三角(左指)
                    local arrowCX = arrowX1 + arrowSize / 2
                    local arrowCY = arrowY + arrowSize / 2
                    local ah = arrowSize * 0.3
                    dxDrawLine(arrowCX + ah, arrowCY - ah, arrowCX - ah, arrowCY, tocolor(255,255,255,getA(arrowColor1)), 2, self.dt.postGUI)
                    dxDrawLine(arrowCX - ah, arrowCY, arrowCX + ah, arrowCY + ah, tocolor(255,255,255,getA(arrowColor1)), 2, self.dt.postGUI)
                end

                -- 右箭头
                local arrowColor5 = self:_applyAlpha(self.dt.arrowColor[arrowColorIdx5])
                local arrowX5 = x + w - arrowSize
                if self.dt.arrowImage then
                    dxDrawImage(arrowX5, arrowY, arrowSize, arrowSize, self.dt.arrowImage, 180, 0, 0, arrowColor5, self.dt.postGUI)
                else
                    dxDrawRectangle(arrowX5, arrowY, arrowSize, arrowSize, arrowColor5, self.dt.postGUI)
                    -- 绘制箭头三角(右指)
                    local arrowCX = arrowX5 + arrowSize / 2
                    local arrowCY = arrowY + arrowSize / 2
                    local ah = arrowSize * 0.3
                    dxDrawLine(arrowCX - ah, arrowCY - ah, arrowCX + ah, arrowCY, tocolor(255,255,255,getA(arrowColor5)), 2, self.dt.postGUI)
                    dxDrawLine(arrowCX + ah, arrowCY, arrowCX - ah, arrowCY + ah, tocolor(255,255,255,getA(arrowColor5)), 2, self.dt.postGUI)
                end
            end

            -- 滑块(Cursor)
            local cursorColor = self:_applyAlpha(self.dt.cursorColor[cursorColorIdx])
            local cursorX = x + arrowSize + cursorPos
            local cursorY = y + cursorPad
            if self.dt.cursorImage then
                dxDrawImage(cursorX, cursorY, cursorLen, cursorW, self.dt.cursorImage, 0, 0, 0, cursorColor, self.dt.postGUI)
            else
                dxDrawRectangle(cursorX, cursorY, cursorLen, cursorW, cursorColor, self.dt.postGUI)
            end
        else
            -- === 垂直模式 ===
            local troughPad = (w - troughW) / 2
            local cursorPad = (w - cursorW) / 2
            local arrowPad = (w - arrowSize) / 2

            -- 轨道前段(上方)
            local troughColor1 = self:_applyAlpha(self.dt.troughColor[1])
            local troughImg1 = self.dt.troughImage
            if type(troughImg1) == "table" then troughImg1 = troughImg1[1] end
            local trough1Y = y + arrowSize
            local trough1H = cursorPos
            if trough1H > 0 then
                if troughImg1 then
                    dxDrawImage(x + troughPad, trough1Y, troughW, trough1H, troughImg1, 0, 0, 0, troughColor1, self.dt.postGUI)
                else
                    dxDrawRectangle(x + troughPad, trough1Y, troughW, trough1H, troughColor1, self.dt.postGUI)
                end
            end

            -- 轨道后段(下方)
            local troughColor2 = self:_applyAlpha(self.dt.troughColor[2])
            local troughImg2 = self.dt.troughImage
            if type(troughImg2) == "table" then troughImg2 = troughImg2[2] or troughImg2[1] end
            local trough2Y = y + arrowSize + cursorPos + cursorLen
            local trough2H = h - arrowSize * 2 - cursorPos - cursorLen
            if trough2H > 0 then
                if troughImg2 then
                    dxDrawImage(x + troughPad, trough2Y, troughW, trough2H, troughImg2, 0, 0, 0, troughColor2, self.dt.postGUI)
                else
                    dxDrawRectangle(x + troughPad, trough2Y, troughW, trough2H, troughColor2, self.dt.postGUI)
                end
            end

            -- 上箭头
            if scrollArrow then
                local arrowColor1 = self:_applyAlpha(self.dt.arrowColor[arrowColorIdx1])
                local arrowX = x + arrowPad
                local arrowY1 = y
                if self.dt.arrowImage then
                    dxDrawImage(arrowX, arrowY1, arrowSize, arrowSize, self.dt.arrowImage, 0, 0, 0, arrowColor1, self.dt.postGUI)
                else
                    dxDrawRectangle(arrowX, arrowY1, arrowSize, arrowSize, arrowColor1, self.dt.postGUI)
                    -- 绘制箭头三角(上指)
                    local arrowCX = arrowX + arrowSize / 2
                    local arrowCY = arrowY1 + arrowSize / 2
                    local ah = arrowSize * 0.3
                    dxDrawLine(arrowCX - ah, arrowCY + ah, arrowCX, arrowCY - ah, tocolor(255,255,255,getA(arrowColor1)), 2, self.dt.postGUI)
                    dxDrawLine(arrowCX, arrowCY - ah, arrowCX + ah, arrowCY + ah, tocolor(255,255,255,getA(arrowColor1)), 2, self.dt.postGUI)
                end

                -- 下箭头
                local arrowColor5 = self:_applyAlpha(self.dt.arrowColor[arrowColorIdx5])
                local arrowY5 = y + h - arrowSize
                if self.dt.arrowImage then
                    dxDrawImage(arrowX, arrowY5, arrowSize, arrowSize, self.dt.arrowImage, 180, 0, 0, arrowColor5, self.dt.postGUI)
                else
                    dxDrawRectangle(arrowX, arrowY5, arrowSize, arrowSize, arrowColor5, self.dt.postGUI)
                    -- 绘制箭头三角(下指)
                    local arrowCX = arrowX + arrowSize / 2
                    local arrowCY = arrowY5 + arrowSize / 2
                    local ah = arrowSize * 0.3
                    dxDrawLine(arrowCX - ah, arrowCY - ah, arrowCX, arrowCY + ah, tocolor(255,255,255,getA(arrowColor5)), 2, self.dt.postGUI)
                    dxDrawLine(arrowCX, arrowCY + ah, arrowCX + ah, arrowCY - ah, tocolor(255,255,255,getA(arrowColor5)), 2, self.dt.postGUI)
                end
            end

            -- 滑块(Cursor)
            local cursorColor = self:_applyAlpha(self.dt.cursorColor[cursorColorIdx])
            local cursorX = x + cursorPad
            local cursorY = y + arrowSize + cursorPos
            if self.dt.cursorImage then
                dxDrawImage(cursorX, cursorY, cursorW, cursorLen, self.dt.cursorImage, 0, 0, 0, cursorColor, self.dt.postGUI)
            else
                dxDrawRectangle(cursorX, cursorY, cursorW, cursorLen, cursorColor, self.dt.postGUI)
            end
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
销毁
================================================================================
]]
    destroy = function(self)
        -- 清理全局事件监听
        if self.dt._mouse.dragMoveHandler then
            removeEventHandler("onClientCursorMove", root, self.dt._mouse.dragMoveHandler)
            self.dt._mouse.dragMoveHandler = nil
        end
        -- 调用父类销毁
        return dgsElement2D.destroy(self)
    end,
}

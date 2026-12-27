--[[
================================================================================
DGS4 组合框元素 - dgsComboBox
================================================================================

下拉选择框控件，包含:
  - 主框体: 显示当前选中项文本
  - 下拉箭头: 点击展开/收起下拉列表
  - 下拉列表: 弹出显示所有选项，鼠标点击选择

继承链: dgsElement -> dgsElement2D -> dgsComboBox

事件:
  - onDgsComboBoxSelect (selectedIndex, oldIndex): 选中项变更时触发
  - onDgsComboBoxStateChange (expanded): 下拉列表展开/收起时触发
]]

local dxDrawText = dxDrawText
local dxDrawRectangle = dxDrawRectangle
local getCursorPosition = getCursorPosition
local getKeyState = getKeyState
local tocolor = tocolor
local math_min = math.min
local math_max = math.max
local math_floor = math.floor
local table_insert = table.insert
local table_remove = table.remove

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsComboBox" { extends = {dgsElement2D},

--[[
================================================================================
构造函数
================================================================================
]]
    dgsComboBox = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-combobox")

        x = x or 0
        y = y or 0
        w = w or 150
        h = h or 30

        -- ---- 项数据 ----
        self.dt.items = {}              -- 文本数组
        self.dt.selectedIndex = -1       -- 选中项索引 (-1 = 无选中)

        -- ---- 下拉状态 ----
        self.dt.expanded = false         -- 下拉列表是否展开
        self.dt.editable = false         -- 是否可编辑

        -- ---- 项外观 ----
        self.dt.itemHeight = 25          -- 每个项的高度（像素）
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.textSize = {1, 1}
        self.dt.font = "default"

        -- ---- 主框体外观 ----
        self.dt.bgColor = tocolor(40, 40, 40, 255)
        self.dt.borderColor = tocolor(100, 100, 100, 255)
        self.dt.arrowColor = tocolor(200, 200, 200, 255)

        -- ---- 下拉列表外观 ----
        self.dt.dropDownHeight = 150     -- 下拉列表最大高度
        self.dt.dropDownWidth = nil      -- 下拉列表宽度 (nil = 与主框同宽)
        self.dt.dropDownBgColor = tocolor(45, 45, 45, 255)
        self.dt.hoverColor = tocolor(60, 60, 60, 255)
        self.dt.selectedItemColor = tocolor(60, 100, 180, 255)

        -- ---- 内部状态 ----
        self.dt._prevMouseDown = false
        self.dt._hoveredIndex = -1

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

--[[
================================================================================
项管理
================================================================================
]]

    -- 添加项，返回新项索引
    addItem = function(self, text)
        local idx = #self.dt.items + 1
        self.dt.items[idx] = tostring(text or "")
        self:markDirty()
        return idx
    end,

    -- 删除指定索引的项
    removeItem = function(self, index)
        if index < 1 or index > #self.dt.items then return false end
        table_remove(self.dt.items, index)
        -- 调整选中索引
        if self.dt.selectedIndex > #self.dt.items then
            self.dt.selectedIndex = #self.dt.items > 0 and #self.dt.items or -1
        elseif self.dt.selectedIndex == index then
            self.dt.selectedIndex = -1
        elseif self.dt.selectedIndex > index then
            self.dt.selectedIndex = self.dt.selectedIndex - 1
        end
        self:markDirty()
        return true
    end,

    -- 清除所有项
    clear = function(self)
        self.dt.items = {}
        self.dt.selectedIndex = -1
        self:markDirty()
        return true
    end,

    -- 设置项文本
    setItemText = function(self, index, text)
        if index < 1 or index > #self.dt.items then return false end
        self.dt.items[index] = tostring(text or "")
        self:markDirty()
        return true
    end,

    -- 获取项文本
    getItemText = function(self, index)
        if index < 1 or index > #self.dt.items then return nil end
        return self.dt.items[index]
    end,

    -- 获取项数量
    getItemCount = function(self)
        return #self.dt.items
    end,

--[[
================================================================================
选中管理
================================================================================
]]

    -- 设置选中项索引 (-1 表示清除选中)
    setSelectedIndex = function(self, index)
        local oldIndex = self.dt.selectedIndex
        index = index or -1
        if index < -1 or index > #self.dt.items then return false end
        if index == oldIndex then return true end
        self.dt.selectedIndex = index
        self:markDirty()
        self:triggerEvent("onDgsComboBoxSelect", index, oldIndex)
        return true
    end,

    -- 获取选中项索引
    getSelectedIndex = function(self)
        return self.dt.selectedIndex
    end,

    -- 获取当前选中的文本
    getSelectedItem = function(self)
        if self.dt.selectedIndex > 0 and self.dt.selectedIndex <= #self.dt.items then
            return self.dt.items[self.dt.selectedIndex]
        end
        return nil
    end,

--[[
================================================================================
状态管理
================================================================================
]]

    -- 设置下拉列表展开/收起
    setExpanded = function(self, expanded)
        if self.dt.expanded ~= expanded then
            self.dt.expanded = expanded
            self:markDirty()
            self:triggerEvent("onDgsComboBoxStateChange", expanded)
        end
    end,

    -- 获取下拉列表展开状态
    getExpanded = function(self)
        return self.dt.expanded
    end,

    -- 设置是否可编辑
    setEditable = function(self, editable)
        self.dt.editable = editable and true or false
        self:markDirty()
    end,

    -- 获取是否可编辑
    getEditable = function(self)
        return self.dt.editable
    end,

--[[
================================================================================
下拉列表尺寸
================================================================================
]]

    -- 设置下拉列表高度
    setDropDownHeight = function(self, height)
        self.dt.dropDownHeight = math_max(20, height or 150)
        self:markDirty()
    end,

    -- 获取下拉列表高度
    getDropDownHeight = function(self)
        return self.dt.dropDownHeight
    end,

    -- 设置下拉列表宽度 (nil = 与主框同宽)
    setDropDownWidth = function(self, width)
        self.dt.dropDownWidth = width
        self:markDirty()
    end,

    -- 获取下拉列表宽度
    getDropDownWidth = function(self)
        return self.dt.dropDownWidth
    end,

--[[
================================================================================
外观属性
================================================================================
]]

    setItemHeight = function(self, height)
        self.dt.itemHeight = math_max(10, height or 25)
        self:markDirty()
    end,

    getItemHeight = function(self)
        return self.dt.itemHeight
    end,

    setTextColor = function(self, color)
        self.dt.textColor = color
        self:markDirty()
    end,

    getTextColor = function(self)
        return self.dt.textColor
    end,

    setTextSize = function(self, scaleX, scaleY)
        self.dt.textSize = {scaleX or 1, scaleY or scaleX or 1}
        self:markDirty()
    end,

    getTextSize = function(self)
        return self.dt.textSize[1], self.dt.textSize[2]
    end,

    setFont = function(self, font)
        self.dt.font = font or "default"
        self:markDirty()
    end,

    getFont = function(self)
        return self.dt.font
    end,

    setBgColor = function(self, color)
        self.dt.bgColor = color
        self:markDirty()
    end,

    getBgColor = function(self)
        return self.dt.bgColor
    end,

    setBorderColor = function(self, color)
        self.dt.borderColor = color
        self:markDirty()
    end,

    getBorderColor = function(self)
        return self.dt.borderColor
    end,

    setArrowColor = function(self, color)
        self.dt.arrowColor = color
        self:markDirty()
    end,

    getArrowColor = function(self)
        return self.dt.arrowColor
    end,

    setDropDownBgColor = function(self, color)
        self.dt.dropDownBgColor = color
        self:markDirty()
    end,

    getDropDownBgColor = function(self)
        return self.dt.dropDownBgColor
    end,

    setHoverColor = function(self, color)
        self.dt.hoverColor = color
        self:markDirty()
    end,

    getHoverColor = function(self)
        return self.dt.hoverColor
    end,

    setSelectedItemColor = function(self, color)
        self.dt.selectedItemColor = color
        self:markDirty()
    end,

    getSelectedItemColor = function(self)
        return self.dt.selectedItemColor
    end,

--[[
================================================================================
更新逻辑
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
    end,

--[[
================================================================================
渲染逻辑
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        if not (x and y and w and h and w > 0 and h > 0) then return end

        -- ---- 1. 绘制主框体背景 ----
        dxDrawRectangle(x, y, w, h, self.dt.bgColor, self.dt.postGUI)

        -- ---- 2. 绘制边框 ----
        local borderCol = self.dt.borderColor
        dxDrawRectangle(x, y, w, 1, borderCol, self.dt.postGUI)            -- top
        dxDrawRectangle(x, y + h - 1, w, 1, borderCol, self.dt.postGUI)    -- bottom
        dxDrawRectangle(x, y, 1, h, borderCol, self.dt.postGUI)            -- left
        dxDrawRectangle(x + w - 1, y, 1, h, borderCol, self.dt.postGUI)    -- right

        -- ---- 3. 计算箭头按钮区域 (右侧正方形) ----
        local arrowW = h
        local arrowX = x + w - arrowW

        -- ---- 4. 绘制箭头按钮分隔线 ----
        dxDrawRectangle(arrowX, y, 1, h, borderCol, self.dt.postGUI)

        -- ---- 5. 绘制箭头三角形 ----
        local arrowCX = arrowX + arrowW / 2
        local arrowCY = y + h / 2
        local ahw = 5   -- 箭头半宽
        local ahh = 3   -- 箭头半高
        local arrowCol = self.dt.arrowColor

        if self.dt.expanded then
            -- 上指三角：顶部窄，底部宽
            dxDrawRectangle(arrowCX - ahw,     arrowCY + ahh - 1, ahw * 2,     2, arrowCol, self.dt.postGUI)
            dxDrawRectangle(arrowCX - ahw + 1, arrowCY + ahh - 3, ahw * 2 - 2, 2, arrowCol, self.dt.postGUI)
        else
            -- 下指三角：顶部宽，底部窄
            dxDrawRectangle(arrowCX - ahw,     arrowCY - ahh,     ahw * 2,     2, arrowCol, self.dt.postGUI)
            dxDrawRectangle(arrowCX - ahw + 1, arrowCY - ahh + 2, ahw * 2 - 2, 2, arrowCol, self.dt.postGUI)
        end

        -- ---- 6. 绘制选中项文本 ----
        local textX = x + 5
        local textEX = arrowX - 5
        local selectedText = ""
        if self.dt.selectedIndex > 0 and self.dt.selectedIndex <= #self.dt.items then
            selectedText = self.dt.items[self.dt.selectedIndex]
        end

        local r = getR(self.dt.textColor)
        local g = getG(self.dt.textColor)
        local b = getB(self.dt.textColor)
        local a = math_floor(getA(self.dt.textColor) * self.dt.transparent)
        local finalTextColor = tocolor(r, g, b, a)

        if #selectedText > 0 then
            dxDrawText(selectedText, textX, y, textEX, y + h, finalTextColor,
                self.dt.textSize[1], self.dt.textSize[2], self.dt.font,
                "left", "center", true, false, self.dt.postGUI)
        end

        -- ---- 7. 鼠标交互：主框体点击 ----
        local mouseX = gInputState.mousePos.x
        local mouseY = gInputState.mousePos.y
        local inMainBox = mouseX >= x and mouseX <= x + w and mouseY >= y and mouseY <= y + h
        local inArrow = mouseX >= arrowX and mouseX <= x + w and mouseY >= y and mouseY <= y + h

        local leftDown = getKeyState("mouse1")
        local isNewClick = leftDown and not self.dt._prevMouseDown

        -- ---- 8. 计算下拉列表区域和预计算悬停项索引 ----
        local ddW = self.dt.dropDownWidth or w
        local ddH = self.dt.dropDownHeight
        local ddX = x
        local ddY = y + h
        local inDropdown = self.dt.expanded and
            mouseX >= ddX and mouseX <= ddX + ddW and
            mouseY >= ddY and mouseY <= ddY + ddH

        -- 预计算悬停项索引（在点击处理之前）
        self.dt._dropdownClickedIndex = -1
        if self.dt.expanded and inDropdown then
            local iHeight = self.dt.itemHeight
            local relY = mouseY - ddY
            local idx = math_floor(relY / iHeight) + 1
            local visibleCount = math_floor(ddH / iHeight)
            if idx >= 1 and idx <= math_min(#self.dt.items, visibleCount) then
                self.dt._dropdownClickedIndex = idx
            end
        end

        -- ---- 9. 处理点击 ----
        if isNewClick then
            -- 点击下拉列表中的某项
            if self.dt.expanded and inDropdown and self.dt._dropdownClickedIndex > 0 then
                local oldIndex = self.dt.selectedIndex
                self.dt.selectedIndex = self.dt._dropdownClickedIndex
                self.dt.expanded = false
                self:markDirty()
                self:triggerEvent("onDgsComboBoxSelect", self.dt._dropdownClickedIndex, oldIndex)
                self:triggerEvent("onDgsComboBoxStateChange", false)
            -- 点击箭头切换展开/收起
            elseif inArrow then
                self:setExpanded(not self.dt.expanded)
            -- 展开状态下点击外部区域（不在下拉列表也不在主框），关闭列表
            elseif self.dt.expanded and not inMainBox and not inDropdown then
                self:setExpanded(false)
            end
        end

        self.dt._prevMouseDown = leftDown

        -- ---- 10. 绘制下拉列表 ----
        if self.dt.expanded then
            -- 下拉列表背景
            dxDrawRectangle(ddX, ddY, ddW, ddH, self.dt.dropDownBgColor, self.dt.postGUI)

            -- 下拉列表边框
            dxDrawRectangle(ddX, ddY, ddW, 1, borderCol, self.dt.postGUI)           -- top (与主框底部重叠)
            dxDrawRectangle(ddX, ddY + ddH - 1, ddW, 1, borderCol, self.dt.postGUI) -- bottom
            dxDrawRectangle(ddX, ddY, 1, ddH, borderCol, self.dt.postGUI)           -- left
            dxDrawRectangle(ddX + ddW - 1, ddY, 1, ddH, borderCol, self.dt.postGUI) -- right

            -- 渲染可见项
            local iHeight = self.dt.itemHeight
            local visibleCount = math_floor(ddH / iHeight)
            local totalItems = #self.dt.items
            local renderCount = math_min(totalItems, visibleCount)

            for i = 1, renderCount do
                local iY = ddY + (i - 1) * iHeight
                local isHovered = (i == self.dt._dropdownClickedIndex)
                local isSelected = i == self.dt.selectedIndex

                -- 项背景
                local itemBg
                if isSelected then
                    itemBg = self.dt.selectedItemColor
                elseif isHovered then
                    itemBg = self.dt.hoverColor
                else
                    itemBg = self.dt.dropDownBgColor
                end
                dxDrawRectangle(ddX, iY, ddW, iHeight, itemBg, self.dt.postGUI)

                -- 项文本
                local itemText = self.dt.items[i] or ""
                if #itemText > 0 then
                    dxDrawText(itemText,
                        ddX + 5, iY,
                        ddX + ddW - 5, iY + iHeight,
                        finalTextColor,
                        self.dt.textSize[1], self.dt.textSize[2],
                        self.dt.font,
                        "left", "center",
                        true, false, self.dt.postGUI)
                end

                -- 项之间分隔线
                if i < renderCount then
                    dxDrawRectangle(ddX + 1, iY + iHeight, ddW - 2, 1, tocolor(55, 55, 55, 255), self.dt.postGUI)
                end
            end

            -- 如果项数超出可见范围，显示提示
            if totalItems > visibleCount then
                local moreText = "(" .. (totalItems - visibleCount) .. " more...)"
                local moreY = ddY + ddH - iHeight
                dxDrawText(moreText,
                    ddX + 5, moreY,
                    ddX + ddW - 5, moreY + iHeight,
                    tocolor(150, 150, 150, 255),
                    self.dt.textSize[1] * 0.8, self.dt.textSize[2] * 0.8,
                    self.dt.font,
                    "center", "center",
                    true, false, self.dt.postGUI)
            end
        end

        -- ---- 11. 更新渲染统计 ----
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
命中测试：展开时也需要检测下拉列表区域
================================================================================
]]
    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end
        local hit = dgsElement2D.isHit(self, mouseX, mouseY)
        if hit then return true end

        -- 扩展命中区域：下拉列表
        if self.dt.expanded then
            local c = self.dt.cache
            local ddX = c.position.x
            local ddY = c.position.y + c.size.h
            local ddW = self.dt.dropDownWidth or c.size.w
            local ddH = self.dt.dropDownHeight
            if mouseX >= ddX and mouseX <= ddX + ddW and mouseY >= ddY and mouseY <= ddY + ddH then
                return true
            end
        end

        return false
    end,
}

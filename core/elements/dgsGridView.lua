--[[
================================================================================
DGS4 网格视图元素 - dgsGridView (HTML-like GridView / CSS Flexbox Wrap)
================================================================================

核心理念：借鉴 CSS `flex-wrap: wrap` + 虚拟滚动的设计思想。
  与 dgsTable 互补 —— Table 处理结构化列数据，GridView 处理自由网格布局。

特性：
  1. 项导向（item-based）：每项是独立渲染单元
  2. 自动换行流式布局：固定列数 或 自适应列数
  3. 自定义 item renderer：每个项完全自由渲染
  4. 虚拟渲染：仅渲染可见项，支持海量数据
  5. 等宽/等高 或 自适应项尺寸
  6. 内边距 + 间距控制
  7. 单选/多选
  8. 垂直/水平滚动

继承链：dgsElement → dgsElement2D → dgsGridView
类型名: "dgs-gridview"

使用示例:
  local gv = dgsGridView(parent, 10, 10, 400, 300)
  gv:setColumns(5)                    -- 固定5列
  gv:setItemSize(72, 88)              -- 每项 72x88
  gv:setSpacing(8, 8)                 -- 间距
  gv:setItemRenderer(function(gv, item, x, y, w, h, index, state)
      -- 选中高亮
      if state.selected then
          dxDrawRectangle(x, y, w, h, tocolor(60, 100, 160, 200))
      end
      -- 图标
      if item.icon then
          dxDrawImage(x+4, y+4, w-8, h-28, item.icon)
      end
      -- 名称
      dxDrawText(item.name or "", x+2, y+h-22, x+w-2, y+h-4,
          tocolor(255,255,255,255), 0.8, 0.8, "default", "center", "center", ...)
  end)
  gv:setDataSource({
      { name = "AK-47",    icon = texAk },
      { name = "M4A1",     icon = texM4 },
      { name = "AWP",      icon = texAwp },
      -- ... more items
  })
================================================================================
]]

-- Localize MTA dx functions
local dxDrawText = dxDrawText
local dxDrawRectangle = dxDrawRectangle
local dxDrawImage = dxDrawImage
local dxGetTextWidth = dxGetTextWidth
local dxGetFontHeight = dxGetFontHeight
local getTickCount = getTickCount

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsGridView" { extends = {dgsElement2D},

--[[
================================================================================
构造函数
================================================================================
]]
    dgsGridView = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-gridview")

        x = x or 0; y = y or 0; w = w or 400; h = h or 300

        -- ==================== 布局配置 ====================
        self.dt._columns = 5                    -- 列数（nil=自适应, number=固定）
        self.dt._itemWidth = 72                 -- 项宽度（nil=自适应）
        self.dt._itemHeight = 88                -- 项高度（nil=自适应）
        self.dt._spacingX = 8                   -- 水平间距
        self.dt._spacingY = 8                   -- 垂直间距
        self.dt._padding = { left = 4, top = 4, right = 4, bottom = 4 }

        -- ==================== 计算后的布局数据 ====================
        self.dt._computedCols = 5               -- 实际计算的列数
        self.dt._computedItemW = 72
        self.dt._computedItemH = 88
        self.dt._computedRows = 0               -- 总行数

        -- ==================== 数据 ====================
        self.dt._dataSource = {}
        self.dt._dataLength = 0

        -- ==================== 外观 ====================
        self.dt.bgColor = tocolor(30, 30, 30, 255)
        self.dt._itemBgColor = tocolor(45, 45, 45, 255)
        self.dt._itemHoverColor = tocolor(65, 65, 80, 255)
        self.dt._itemSelectedColor = tocolor(60, 100, 160, 255)
        self.dt.textColor = tocolor(220, 220, 220, 255)
        self.dt.font = "default"
        self.dt.clip = true

        -- ==================== 选择 ====================
        self.dt._selectionMode = "single"       -- "single" | "multi" | "none"
        self.dt._selectedIndices = {}           -- {[index] = true}
        self.dt._lastSelected = -1

        -- ==================== 滚动 ====================
        self.dt._scrollOffsetY = 0
        self.dt._scrollSensitivity = 40
        self.dt._scrollBarThick = 10
        self.dt._scrollBarDragging = false
        self.dt._scrollBarDragStartY = 0
        self.dt._scrollBarDragStartOffset = 0

        -- ==================== 渲染器 ====================
        -- 内置默认渲染器
        self.dt._itemRenderer = nil             -- nil = 使用内置默认
        -- 注：如果外面调用了 setItemRenderer，这里会被覆盖

        -- 鼠标状态
        self.dt._mouse = {
            hoverIndex = -1,
            isDown = false,
            clickIndex = -1,
            lastClickTime = 0,
            lastClickIndex = -1,
        }

        -- 滚动条可见性
        self.dt._scrollBarVisible = false

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)

        -- 事件
        self:addEventListener("onDgsMouseDown", self._onMouseDown)
        self:addEventListener("onDgsMouseUp", self._onMouseUp)
        self:addEventListener("onDgsMouseWheel", self._onMouseWheel)
        self:addEventListener("onDgsMouseEnter", self._onMouseEnter)
        self:addEventListener("onDgsMouseLeave", self._onMouseLeave)

        return self
    end,

--[[
================================================================================
布局配置 API
================================================================================
]]
    -- 设置列数 (nil = 自适应, number = 固定)
    setColumns = function(self, cols)
        self.dt._columns = cols  -- nil 或 number
        self:markDirty()
        return true
    end,

    getColumns = function(self)
        return self.dt._columns
    end,

    -- 设置项尺寸 (nil = 自适应)
    setItemSize = function(self, w, h)
        self.dt._itemWidth = w
        self.dt._itemHeight = h
        self:markDirty()
        return true
    end,

    getItemSize = function(self)
        return self.dt._itemWidth, self.dt._itemHeight
    end,

    -- 设置间距
    setSpacing = function(self, x, y)
        self.dt._spacingX = tonumber(x) or 8
        self.dt._spacingY = tonumber(y) or self.dt._spacingX
        self:markDirty()
        return true
    end,

    getSpacing = function(self)
        return self.dt._spacingX, self.dt._spacingY
    end,

    -- 设置内边距
    setPadding = function(self, left, top, right, bottom)
        self.dt._padding = {
            left = tonumber(left) or 0,
            top = tonumber(top) or 0,
            right = tonumber(right) or 0,
            bottom = tonumber(bottom) or 0,
        }
        self:markDirty()
        return true
    end,

    getPadding = function(self)
        local p = self.dt._padding
        return p.left, p.top, p.right, p.bottom
    end,

--[[
================================================================================
数据 API
================================================================================
]]
    setDataSource = function(self, dataSource, preserveSelection)
        if not self:isValid() then return false end
        self.dt._dataSource = dataSource or {}
        self.dt._dataLength = #self.dt._dataSource
        if not preserveSelection then
            self.dt._selectedIndices = {}
        end
        self:markDirty()
        return true
    end,

    getDataSource = function(self)
        return self.dt._dataSource
    end,

    getItemCount = function(self)
        return self.dt._dataLength
    end,

    getItemData = function(self, index)
        if index < 1 or index > self.dt._dataLength then return nil end
        return self.dt._dataSource[index]
    end,

    -- 添加项
    addItem = function(self, itemData, index)
        index = index or (self.dt._dataLength + 1)
        table.insert(self.dt._dataSource, math.min(index, self.dt._dataLength + 1), itemData)
        self.dt._dataLength = #self.dt._dataSource
        self:markDirty()
        return math.min(index, self.dt._dataLength)
    end,

    -- 删除项
    removeItem = function(self, index)
        if index < 1 or index > self.dt._dataLength then return false end
        table.remove(self.dt._dataSource, index)
        self.dt._dataLength = #self.dt._dataSource
        self.dt._selectedIndices[index] = nil
        -- 调整后面选中索引
        local newSel = {}
        for idx in pairs(self.dt._selectedIndices) do
            if idx > index then newSel[idx - 1] = true
            elseif idx < index then newSel[idx] = true
            end
        end
        self.dt._selectedIndices = newSel
        self:markDirty()
        return true
    end,

    -- 清空
    clear = function(self)
        self.dt._dataSource = {}
        self.dt._dataLength = 0
        self.dt._selectedIndices = {}
        self.dt._scrollOffsetY = 0
        self:markDirty()
        return true
    end,

--[[
================================================================================
渲染器 API
================================================================================
]]
    -- 设置自定义项渲染器
    -- fn(gv, itemData, x, y, w, h, index, state)
    -- state: { hovered, selected, pressed }
    setItemRenderer = function(self, renderFn)
        if type(renderFn) ~= "function" then return false end
        self.dt._itemRenderer = renderFn
        self:markDirty()
        return true
    end,

    getItemRenderer = function(self)
        return self.dt._itemRenderer
    end,

--[[
================================================================================
选择 API
================================================================================
]]
    setSelectionMode = function(self, mode)
        -- "single" | "multi" | "none"
        if mode == "single" or mode == "multi" or mode == "none" then
            self.dt._selectionMode = mode
            if mode == "none" then
                self.dt._selectedIndices = {}
            end
            self:markDirty()
            return true
        end
        return false
    end,

    selectItem = function(self, index, additive)
        if not additive then self.dt._selectedIndices = {} end
        if index >= 1 and index <= self.dt._dataLength then
            self.dt._selectedIndices[index] = true
            self.dt._lastSelected = index
        end
        self:markDirty()
        return true
    end,

    deselectItem = function(self, index)
        self.dt._selectedIndices[index] = nil
        self:markDirty()
    end,

    getSelectedIndices = function(self)
        local result = {}
        for idx in pairs(self.dt._selectedIndices) do
            result[#result + 1] = idx
        end
        table.sort(result)
        return result
    end,

    getSelectedData = function(self)
        local result = {}
        for idx in pairs(self.dt._selectedIndices) do
            result[#result + 1] = self.dt._dataSource[idx]
        end
        return result
    end,

    clearSelection = function(self)
        self.dt._selectedIndices = {}
        self:markDirty()
    end,

    selectAll = function(self)
        self.dt._selectedIndices = {}
        for i = 1, self.dt._dataLength do
            self.dt._selectedIndices[i] = true
        end
        self:markDirty()
    end,

--[[
================================================================================
外观 API
================================================================================
]]
    setItemBgColor = function(self, color) self.dt._itemBgColor = color; self:markDirty() end,
    setItemHoverColor = function(self, color) self.dt._itemHoverColor = color; self:markDirty() end,
    setItemSelectedColor = function(self, color) self.dt._itemSelectedColor = color; self:markDirty() end,
    setScrollSensitivity = function(self, px) self.dt._scrollSensitivity = tonumber(px) or 40 end,

    -- 滚动到指定项
    scrollToItem = function(self, index)
        if self.dt._computedCols <= 0 then return end
        local cols = self.dt._computedCols
        local row = math.ceil(index / cols)
        local rowH = self.dt._computedItemH + self.dt._spacingY
        self.dt._scrollOffsetY = math.max(0, (row - 1) * rowH - self.dt._padding.top)
        self:markDirty()
    end,

    setScrollPosition = function(self, pos)
        local maxScroll = self:_getMaxScrollY()
        self.dt._scrollOffsetY = math.max(0, maxScroll * math.min(100, math.max(0, tonumber(pos) or 0)) / 100)
        self:markDirty()
    end,

    getScrollPosition = function(self)
        local maxScroll = self:_getMaxScrollY()
        if maxScroll <= 0 then return 0 end
        return self.dt._scrollOffsetY / maxScroll * 100
    end,

--[[
================================================================================
内部：布局计算
================================================================================
]]
    _computeLayout = function(self, viewW, viewH)
        local pad = self.dt._padding
        local availW = viewW - pad.left - pad.right

        -- 计算列数
        local cols = self.dt._columns
        if self.dt._itemWidth then
            -- 固定项宽：计算能放多少列
            local itemW = self.dt._itemWidth + self.dt._spacingX
            local computedCols = math.floor((availW + self.dt._spacingX) / itemW)
            computedCols = math.max(1, computedCols)
            if cols then
                -- 用户指定了列数 → 取最小值
                computedCols = math.min(computedCols, cols)
            end
            self.dt._computedCols = computedCols
            self.dt._computedItemW = self.dt._itemWidth
        elseif cols then
            -- 固定列数：计算项宽
            local totalSpacing = self.dt._spacingX * (cols - 1)
            self.dt._computedItemW = math.floor((availW - totalSpacing) / cols)
            self.dt._computedCols = cols
        else
            -- 完全自适应：默认4列
            local c = 4
            local totalSpacing = self.dt._spacingX * (c - 1)
            self.dt._computedItemW = math.floor((availW - totalSpacing) / c)
            self.dt._computedCols = c
        end

        -- 计算项高度
        self.dt._computedItemH = self.dt._itemHeight or self.dt._computedItemW  -- 默认正方形

        -- 计算总行数
        if self.dt._computedCols > 0 then
            self.dt._computedRows = math.ceil(self.dt._dataLength / self.dt._computedCols)
        else
            self.dt._computedRows = 0
        end
    end,

--[[
================================================================================
内部：获取项在视图中的位置
================================================================================
]]
    _getItemRect = function(self, index)
        if self.dt._computedCols <= 0 then return nil end

        local pad = self.dt._padding
        local cols = self.dt._computedCols
        local itemW = self.dt._computedItemW
        local itemH = self.dt._computedItemH
        local sx = self.dt._spacingX
        local sy = self.dt._spacingY

        local col = (index - 1) % cols
        local row = math.floor((index - 1) / cols)

        local x = pad.left + col * (itemW + sx)
        local y = pad.top + row * (itemH + sy)

        return x, y, itemW, itemH, row, col
    end,

    _getMaxScrollY = function(self)
        local pad = self.dt._padding
        local itemH = self.dt._computedItemH
        local sy = self.dt._spacingY
        local rows = self.dt._computedRows
        local totalH = pad.top + rows * (itemH + sy) - sy + pad.bottom
        local viewH = self.dt.cache.size.h or 300
        return math.max(0, totalH - viewH)
    end,

    _getVisibleRange = function(self)
        local itemH = self.dt._computedItemH
        local sy = self.dt._spacingY
        local rowH = itemH + sy
        if rowH <= 0 then return 1, 0 end

        local cols = self.dt._computedCols
        local pad = self.dt._padding
        local viewH = self.dt.cache.size.h or 300
        local scrollY = self.dt._scrollOffsetY

        local firstRow = math.floor((scrollY - pad.top) / rowH)
        local lastRow = math.ceil((scrollY + viewH - pad.top) / rowH)

        firstRow = math.max(0, firstRow - 1)
        lastRow = math.min(self.dt._computedRows - 1, lastRow + 1)

        local firstIndex = firstRow * cols + 1
        local lastIndex = math.min(self.dt._dataLength, (lastRow + 1) * cols)

        return firstIndex, lastIndex
    end,

--[[
================================================================================
update() - 计算布局
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
        local s = self.dt.cache.size
        self:_computeLayout(s.w, s.h)
    end,

--[[
================================================================================
render() - 主渲染
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h
        if w <= 0 or h <= 0 then return end

        local dataLen = self.dt._dataLength
        if dataLen == 0 then
            -- 空状态提示
            dxDrawRectangle(x, y, w, h, self.dt.bgColor, self.dt.postGUI)
            local emptyText = self.dt._emptyText or "(无数据)"
            local tw = dxGetTextWidth(emptyText, 1, "default", false)
            local th = dxGetFontHeight(1, "default")
            dxDrawText(emptyText,
                x + (w - tw) / 2, y + (h - th) / 2, x + w, y + h,
                tocolor(150, 150, 150, 200), 1, 1, "default",
                "left", "top", false, false, false, false)
            return
        end

        -- 背景
        dxDrawRectangle(x, y, w, h, self.dt.bgColor, self.dt.postGUI)

        -- 可见范围
        local firstIdx, lastIdx = self:_getVisibleRange()
        local scrollY = self.dt._scrollOffsetY

        -- 鼠标状态
        local mx = gInputState and gInputState.mousePos and gInputState.mousePos.x or 0
        local my = gInputState and gInputState.mousePos and gInputState.mousePos.y or 0
        local hoverIdx = -1

        -- 确定鼠标悬停项
        if mx >= x and mx <= x + w and my >= y and my <= y + h then
            local relX = mx - x
            local relY = my - y + scrollY
            local pad = self.dt._padding
            local itemW = self.dt._computedItemW
            local itemH = self.dt._computedItemH
            local sx = self.dt._spacingX
            local sy = self.dt._spacingY
            local cols = self.dt._computedCols

            if relX >= pad.left then
                local col = math.floor((relX - pad.left) / (itemW + sx))
                local colX = pad.left + col * (itemW + sx)
                if relX >= colX and relX < colX + itemW and col < cols then
                    local row = math.floor((relY - pad.top) / (itemH + sy))
                    local rowY = pad.top + row * (itemH + sy)
                    if relY >= rowY and relY < rowY + itemH then
                        local idx = row * cols + col + 1
                        if idx >= 1 and idx <= dataLen then
                            hoverIdx = idx
                        end
                    end
                end
            end
        end
        self.dt._mouse.hoverIndex = hoverIdx

        -- 渲染可见项
        local renderer = self.dt._itemRenderer or self._defaultItemRenderer
        for idx = firstIdx, lastIdx do
            if idx >= 1 and idx <= dataLen then
                local itemX, itemY, itemW, itemH = self:_getItemRect(idx)
                if itemX then
                    local drawY = y + itemY - scrollY
                    -- 检查是否在可视区域内
                    if drawY + itemH >= y and drawY <= y + h then
                        local itemData = self.dt._dataSource[idx]
                        local isSelected = self.dt._selectedIndices[idx] == true
                        local isHovered = (idx == hoverIdx)
                        local isPressed = isHovered and self.dt._mouse.isDown

                        local state = {
                            hovered = isHovered,
                            selected = isSelected,
                            pressed = isPressed,
                            index = idx,
                            row = math.floor((idx - 1) / self.dt._computedCols),
                            col = (idx - 1) % self.dt._computedCols,
                        }

                        renderer(self, itemData,
                            x + itemX, drawY, itemW, itemH,
                            idx, state)
                    end
                end
            end
        end

        -- 滚动条
        self:_renderScrollBar(x + w - self.dt._scrollBarThick, y,
            self.dt._scrollBarThick, h)
    end,

--[[
================================================================================
内置默认项渲染器
================================================================================
]]
    _defaultItemRenderer = function(gv, item, x, y, w, h, index, state)
        -- 背景
        local bgColor
        if state.pressed then
            bgColor = gv.dt._itemSelectedColor
        elseif state.selected then
            bgColor = gv.dt._itemSelectedColor
        elseif state.hovered then
            bgColor = gv.dt._itemHoverColor
        else
            bgColor = gv.dt._itemBgColor
        end
        dxDrawRectangle(x, y, w, h, bgColor, gv.dt.postGUI)

        -- 边框（选中）
        if state.selected then
            dxDrawRectangle(x, y, w, 2, tocolor(255, 255, 255, 200), gv.dt.postGUI)
            dxDrawRectangle(x, y + h - 2, w, 2, tocolor(255, 255, 255, 200), gv.dt.postGUI)
        end

        -- 文本（默认用 item 的 text/name 字段，或 item 本身如果是字符串）
        local displayText = item
        if type(item) == "table" then
            displayText = item.text or item.name or item.title or tostring(index)
        end
        displayText = tostring(displayText)

        local tw = dxGetTextWidth(displayText, 0.8, "default", false)
        local th = dxGetFontHeight(0.8, "default")
        local textColor = gv.dt.textColor

        dxDrawText(displayText,
            x + (w - tw) / 2, y + (h - th) / 2,
            x + w, y + h,
            textColor, 0.8, 0.8, "default",
            "left", "top", true, false, false, false, gv.dt.postGUI)
    end,

--[[
================================================================================
内部：滚动条
================================================================================
]]
    _renderScrollBar = function(self, sbX, sbY, sbW, sbH)
        local maxScroll = self:_getMaxScrollY()
        if maxScroll <= 0 then
            self.dt._scrollBarVisible = false
            return
        end
        self.dt._scrollBarVisible = true

        local totalH = self.dt._computedRows * (self.dt._computedItemH + self.dt._spacingY)
            + self.dt._padding.top + self.dt._padding.bottom

        local thumbH = math.max(20, sbH * sbH / math.max(totalH, sbH))
        local thumbTravel = sbH - thumbH
        local scrollRatio = self.dt._scrollOffsetY / maxScroll
        local thumbY = sbY + thumbTravel * scrollRatio

        -- 轨道
        dxDrawRectangle(sbX, sbY, sbW, sbH,
            tocolor(25, 25, 25, 180), self.dt.postGUI)

        -- 滑块
        local thumbColor = self.dt._scrollBarDragging
            and tocolor(150, 150, 150, 255)
            or tocolor(90, 90, 90, 255)
        dxDrawRectangle(sbX + 1, thumbY, sbW - 2, thumbH,
            thumbColor, self.dt.postGUI)
    end,

--[[
================================================================================
事件处理
================================================================================
]]
    _onMouseDown = function(self, button, absX, absY)
        if button ~= "left" then return end
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        -- 滚动条拖动
        local sbX = x + w - self.dt._scrollBarThick
        if self.dt._scrollBarVisible and absX >= sbX and absX <= sbX + self.dt._scrollBarThick
            and absY >= y and absY <= y + h then
            self.dt._scrollBarDragging = true
            self.dt._scrollBarDragStartY = absY
            self.dt._scrollBarDragStartOffset = self.dt._scrollOffsetY
            return
        end

        -- 点击项
        local hoverIdx = self.dt._mouse.hoverIndex
        if hoverIdx >= 1 then
            self.dt._mouse.isDown = true
            self.dt._mouse.clickIndex = hoverIdx

            -- 双击检测
            local now = getTickCount()
            if hoverIdx == self.dt._mouse.lastClickIndex
                and now - self.dt._mouse.lastClickTime < 400 then
                self:triggerEvent("onDgsGridViewDoubleClick", hoverIdx,
                    self.dt._dataSource[hoverIdx])
            end
            self.dt._mouse.lastClickTime = now
            self.dt._mouse.lastClickIndex = hoverIdx

            -- 选择处理
            local mode = self.dt._selectionMode
            if mode == "single" then
                self.dt._selectedIndices = { [hoverIdx] = true }
                self.dt._lastSelected = hoverIdx
            elseif mode == "multi" then
                -- 切换选中
                if self.dt._selectedIndices[hoverIdx] then
                    self.dt._selectedIndices[hoverIdx] = nil
                else
                    self.dt._selectedIndices[hoverIdx] = true
                end
                self.dt._lastSelected = hoverIdx
            end

            self:triggerEvent("onDgsGridViewSelect", hoverIdx,
                self.dt._dataSource[hoverIdx])
            self:triggerEvent("onDgsGridViewClick", hoverIdx,
                self.dt._dataSource[hoverIdx])
            self:markDirty()
        end
    end,

    _onMouseUp = function(self, button, absX, absY)
        if button == "left" then
            self.dt._scrollBarDragging = false
            self.dt._mouse.isDown = false
            self.dt._mouse.clickIndex = -1
        end
    end,

    _onMouseWheel = function(self, direction)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        local mx = gInputState.mousePos.x
        local my = gInputState.mousePos.y
        if mx >= x and mx <= x + w and my >= y and my <= y + h then
            local delta = self.dt._scrollSensitivity
            if direction == "up" then delta = -delta end
            self.dt._scrollOffsetY = math.max(0, math.min(
                self:_getMaxScrollY(),
                self.dt._scrollOffsetY + delta
            ))
            self:markDirty()
        end
    end,

    _onMouseEnter = function(self) end,

    _onMouseLeave = function(self)
        self.dt._mouse.hoverIndex = -1
        self:markDirty()
    end,

--[[
================================================================================
覆盖 isHit - 整个视图区域可交互
================================================================================
]]
    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end
        local cache = self.dt.cache
        local pos, size = cache.position, cache.size
        if not pos or not size then return false end
        return mouseX >= pos.x and mouseX <= pos.x + size.w
           and mouseY >= pos.y and mouseY <= pos.y + size.h
    end,

--[[
================================================================================
销毁
================================================================================
]]
    destroy = function(self)
        self.dt._dataSource = {}
        self.dt._selectedIndices = {}
        dgsElement2D.destroy(self)
    end,
}

--[[
================================================================================
DGS4 grid view element - dgsGridView (HTML-like GridView / CSS Flexbox Wrap)
================================================================================

Core idea: borrow CSS `flex-wrap: wrap` + virtual scrolling.
  Complements dgsTable — Table handles structured column data, GridView handles free grid layout.

Features:
  1. Item-based: each item is an independent render unit
  2. Auto-wrapping flow layout: fixed or adaptive column count
  3. Custom item renderer: each item is rendered completely freely
  4. Virtual rendering: only visible items are rendered, supporting huge data
  5. Equal width/height or adaptive item sizes
  6. Padding + spacing control
  7. Single/multi selection
  8. Vertical/horizontal scrolling

Inheritance chain: dgsElement → dgsElement2D → dgsGridView
Type name: "dgs-gridview"

Usage example:
  local gv = dgsGridView(parent, 10, 10, 400, 300)
  gv:setColumns(5)                    -- fixed 5 columns
  gv:setItemSize(72, 88)              -- each item 72x88
  gv:setSpacing(8, 8)                 -- spacing
  gv:setItemRenderer(function(gv, item, x, y, w, h, index, state)
      -- selection highlight
      if state.selected then
          dxDrawRectangle(x, y, w, h, tocolor(60, 100, 160, 200))
      end
      -- icon
      if item.icon then
          dxDrawImage(x+4, y+4, w-8, h-28, item.icon)
      end
      -- name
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

-- @dgsLazy this file is loaded only on first call (tools/scan_lazy.py scans to generate wake)
class "dgsGridView" { extends = {dgsElement2D},

--[[
================================================================================
Constructor
================================================================================
]]
    dgsGridView = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-gridview")

        x = x or 0; y = y or 0; w = w or 400; h = h or 300

        -- ==================== Layout configuration ====================
        self.dt._columns = 5                    -- Columns (nil=adaptive, number=fixed)
        self.dt._itemWidth = 72                 -- Item width (nil=adaptive)
        self.dt._itemHeight = 88                -- Item height (nil=adaptive)
        self.dt._spacingX = 8                   -- Horizontal spacing
        self.dt._spacingY = 8                   -- Vertical spacing
        self.dt._padding = { left = 4, top = 4, right = 4, bottom = 4 }

        -- ==================== Computed layout data ====================
        self.dt._computedCols = 5               -- Actual computed column count
        self.dt._computedItemW = 72
        self.dt._computedItemH = 88
        self.dt._computedRows = 0               -- Total rows

        -- ==================== Data ====================
        self.dt._dataSource = {}
        self.dt._dataLength = 0

        -- ==================== Appearance ====================
        self.dt.bgColor = tocolor(30, 30, 30, 255)
        self.dt._itemBgColor = tocolor(45, 45, 45, 255)
        self.dt._itemHoverColor = tocolor(65, 65, 80, 255)
        self.dt._itemSelectedColor = tocolor(60, 100, 160, 255)
        self.dt.textColor = tocolor(220, 220, 220, 255)
        self.dt.font = "default"
        self.dt.clip = true

        -- ==================== Selection ====================
        self.dt._selectionMode = "single"       -- "single" | "multi" | "none"
        self.dt._selectedIndices = {}           -- {[index] = true}
        self.dt._lastSelected = -1

        -- ==================== Scrolling ====================
        self.dt._scrollOffsetY = 0
        self.dt._scrollSensitivity = 40
        self.dt._scrollBarThick = 10
        self.dt._scrollBarDragging = false
        self.dt._scrollBarDragStartY = 0
        self.dt._scrollBarDragStartOffset = 0

        -- ==================== Renderers ====================
        -- Built-in default renderer
        self.dt._itemRenderer = nil             -- nil = use the built-in default
        -- Note: if setItemRenderer is called from outside, this is overridden

        -- Mouse state
        self.dt._mouse = {
            hoverIndex = -1,
            isDown = false,
            clickIndex = -1,
            lastClickTime = 0,
            lastClickIndex = -1,
        }

        -- Scrollbar visibility
        self.dt._scrollBarVisible = false

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)


        return self
    end,

--[[
================================================================================
Layout configuration API
================================================================================
]]
    -- Set columns (nil = adaptive, number = fixed)
    setColumns = function(self, cols)
        self.dt._columns = cols  -- nil or number
        self:markDirty()
        return true
    end,

    getColumns = function(self)
        return self.dt._columns
    end,

    -- Set item size (nil = adaptive)
    setItemSize = function(self, w, h)
        self.dt._itemWidth = w
        self.dt._itemHeight = h
        self:markDirty()
        return true
    end,

    getItemSize = function(self)
        return self.dt._itemWidth, self.dt._itemHeight
    end,

    -- Set spacing
    setSpacing = function(self, x, y)
        self.dt._spacingX = tonumber(x) or 8
        self.dt._spacingY = tonumber(y) or self.dt._spacingX
        self:markDirty()
        return true
    end,

    getSpacing = function(self)
        return self.dt._spacingX, self.dt._spacingY
    end,

    -- Set padding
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
Data API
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

    -- Add an item
    addItem = function(self, itemData, index)
        index = index or (self.dt._dataLength + 1)
        table.insert(self.dt._dataSource, math.min(index, self.dt._dataLength + 1), itemData)
        self.dt._dataLength = #self.dt._dataSource
        self:markDirty()
        return math.min(index, self.dt._dataLength)
    end,

    -- Remove an item
    removeItem = function(self, index)
        if index < 1 or index > self.dt._dataLength then return false end
        table.remove(self.dt._dataSource, index)
        self.dt._dataLength = #self.dt._dataSource
        self.dt._selectedIndices[index] = nil
        -- Adjust later selected indices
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

    -- Clear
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
Renderer API
================================================================================
]]
    -- Set a custom item renderer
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
Selection API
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
Appearance API
================================================================================
]]
    setItemBgColor = function(self, color) self.dt._itemBgColor = color; self:markDirty() end,
    setItemHoverColor = function(self, color) self.dt._itemHoverColor = color; self:markDirty() end,
    setItemSelectedColor = function(self, color) self.dt._itemSelectedColor = color; self:markDirty() end,
    setScrollSensitivity = function(self, px) self.dt._scrollSensitivity = tonumber(px) or 40 end,

    -- Scroll to a given item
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
Internal: layout calculation
================================================================================
]]
    _computeLayout = function(self, viewW, viewH)
        local pad = self.dt._padding
        local availW = viewW - pad.left - pad.right

        -- Compute column count
        local cols = self.dt._columns
        if self.dt._itemWidth then
            -- Fixed item width: compute how many columns fit
            local itemW = self.dt._itemWidth + self.dt._spacingX
            local computedCols = math.floor((availW + self.dt._spacingX) / itemW)
            computedCols = math.max(1, computedCols)
            if cols then
                -- User specified a column count → take the minimum
                computedCols = math.min(computedCols, cols)
            end
            self.dt._computedCols = computedCols
            self.dt._computedItemW = self.dt._itemWidth
        elseif cols then
            -- Fixed column count: compute item width
            local totalSpacing = self.dt._spacingX * (cols - 1)
            self.dt._computedItemW = math.floor((availW - totalSpacing) / cols)
            self.dt._computedCols = cols
        else
            -- Fully adaptive: default 4 columns
            local c = 4
            local totalSpacing = self.dt._spacingX * (c - 1)
            self.dt._computedItemW = math.floor((availW - totalSpacing) / c)
            self.dt._computedCols = c
        end

        -- Compute item height
        self.dt._computedItemH = self.dt._itemHeight or self.dt._computedItemW  -- Square by default

        -- Compute total rows
        if self.dt._computedCols > 0 then
            self.dt._computedRows = math.ceil(self.dt._dataLength / self.dt._computedCols)
        else
            self.dt._computedRows = 0
        end
    end,

--[[
================================================================================
Internal: get item position in the view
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
update() - compute layout
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
        local s = self.dt.cache.size
        self:_computeLayout(s.w, s.h)
    end,

--[[
================================================================================
render() - main rendering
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
            -- Empty state message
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

        -- Background
        dxDrawRectangle(x, y, w, h, self.dt.bgColor, self.dt.postGUI)

        -- Visible range
        local firstIdx, lastIdx = self:_getVisibleRange()
        local scrollY = self.dt._scrollOffsetY

        -- Mouse state
        local mx = gInputState and gInputState.mousePos and gInputState.mousePos.x or 0
        local my = gInputState and gInputState.mousePos and gInputState.mousePos.y or 0
        local hoverIdx = -1

        -- Determine hovered item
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

        -- Render visible items
        local renderer = self.dt._itemRenderer or self._defaultItemRenderer
        for idx = firstIdx, lastIdx do
            if idx >= 1 and idx <= dataLen then
                local itemX, itemY, itemW, itemH = self:_getItemRect(idx)
                if itemX then
                    local drawY = y + itemY - scrollY
                    -- Check whether inside the visible area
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

        -- Scrollbar
        self:_renderScrollBar(x + w - self.dt._scrollBarThick, y,
            self.dt._scrollBarThick, h)
    end,

--[[
================================================================================
Built-in default item renderer
================================================================================
]]
    _defaultItemRenderer = function(gv, item, x, y, w, h, index, state)
        -- Background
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

        -- Border (selected)
        if state.selected then
            dxDrawRectangle(x, y, w, 2, tocolor(255, 255, 255, 200), gv.dt.postGUI)
            dxDrawRectangle(x, y + h - 2, w, 2, tocolor(255, 255, 255, 200), gv.dt.postGUI)
        end

        -- Text (by default uses the item's text/name field, or the item itself if it is a string)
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
Internal: scrollbar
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

        -- Track
        dxDrawRectangle(sbX, sbY, sbW, sbH,
            tocolor(25, 25, 25, 180), self.dt.postGUI)

        -- Thumb
        local thumbColor = self.dt._scrollBarDragging
            and tocolor(150, 150, 150, 255)
            or tocolor(90, 90, 90, 255)
        dxDrawRectangle(sbX + 1, thumbY, sbW - 2, thumbH,
            thumbColor, self.dt.postGUI)
    end,

--[[
================================================================================
Event handling
================================================================================
]]
    onMouseDown = function(self, button, absX, absY)
        if button ~= "left" then return end
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        -- Scrollbar dragging
        local sbX = x + w - self.dt._scrollBarThick
        if self.dt._scrollBarVisible and absX >= sbX and absX <= sbX + self.dt._scrollBarThick
            and absY >= y and absY <= y + h then
            self.dt._scrollBarDragging = true
            self.dt._scrollBarDragStartY = absY
            self.dt._scrollBarDragStartOffset = self.dt._scrollOffsetY
            return
        end

        -- Item click
        local hoverIdx = self.dt._mouse.hoverIndex
        if hoverIdx >= 1 then
            self.dt._mouse.isDown = true
            self.dt._mouse.clickIndex = hoverIdx

            -- Double-click detection
            local now = getTickCount()
            if hoverIdx == self.dt._mouse.lastClickIndex
                and now - self.dt._mouse.lastClickTime < 400 then
                self:triggerEvent("onDgsGridViewDoubleClick", hoverIdx,
                    self.dt._dataSource[hoverIdx])
            end
            self.dt._mouse.lastClickTime = now
            self.dt._mouse.lastClickIndex = hoverIdx

            -- Selection handling
            local mode = self.dt._selectionMode
            if mode == "single" then
                self.dt._selectedIndices = { [hoverIdx] = true }
                self.dt._lastSelected = hoverIdx
            elseif mode == "multi" then
                -- Toggle selection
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

    onMouseUp = function(self, button, absX, absY)
        if button == "left" then
            self.dt._scrollBarDragging = false
            self.dt._mouse.isDown = false
            self.dt._mouse.clickIndex = -1
        end
    end,

    onScroll = function(self, down)
        if not self:isVisible() then return false end
        local maxScroll = self:_getMaxScrollY()
        if maxScroll <= 0 then return false end
        local delta = self.dt._scrollSensitivity
        if not down then delta = -delta end
        self.dt._scrollOffsetY = math.max(0, math.min(maxScroll, self.dt._scrollOffsetY + delta))
        self:markDirty()
        return true
    end,

    onMouseEnter = function(self) end,

    onMouseLeave = function(self)
        self.dt._mouse.hoverIndex = -1
        self:markDirty()
    end,

--[[
================================================================================
Override isHit - the whole view area is interactive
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
Destroy
================================================================================
]]
    destroy = function(self)
        self.dt._dataSource = {}
        self.dt._selectedIndices = {}
        dgsElement2D.destroy(self)
    end,
}

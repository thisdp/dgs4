--[[
================================================================================
DGS4 通用表格元素 - dgsTable (HTML-like 设计)
================================================================================

核心理念：借鉴 HTML <table> 的设计思想，将传统 GUI GridList 改造为：
  1. 单元格 = 渲染槽 (slot)，而非纯文本数据槽
  2. 每列可定义独立的 cell renderer（内置类型或自定义函数）
  3. 支持 colspan / rowspan 单元格合并
  4. CSS-like 列宽策略: auto / px / fr(fraction) / %
  5. 行高支持 auto（自适应内容）或固定值
  6. 虚拟渲染：只渲染可见行，支持海量数据

继承链：dgsElement → dgsElement2D → dgsTable
类型名: "dgs-table"

使用示例:
  local tbl = dgsTable(parent, 10, 10, 400, 300)
  tbl:setColumns({
      { key = "name",  title = "名称",   width = "1fr" },
      { key = "icon",  title = "图标",   width = 40,   renderer = "image" },
      { key = "hp",    title = "血量",   width = 100,  renderer = "progressBar" },
      { key = "action",title = "",       width = 60,   renderer = function(cell, x, y, w, h, rowIdx, colIdx, state)
          -- 自定义渲染
      end},
  })
  tbl:setDataSource({
      { name = "Item A", icon = tex1, hp = 75 },
      { name = "Item B", icon = tex2, hp = 30, _rowspan = { hp = 2 } },
  })
================================================================================
]]

-- Localize MTA dx functions
local dxDrawText = dxDrawText
local dxDrawRectangle = dxDrawRectangle
local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxGetTextWidth = dxGetTextWidth
local dxGetFontHeight = dxGetFontHeight
local dxGetTextSize = dxGetTextSize
local getTickCount = getTickCount

--------------------------------------------------------------------------------
-- Built-in Cell Renderers (内置单元格渲染器)
--------------------------------------------------------------------------------

-- 每个 renderer 是一个函数: function(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
-- cellData: 从 dataSource[rowIdx][colKey] 获取的值
-- state: { hovered, selected, focused, isHeader, rowHeight, colDef }

local BuiltinRenderers = {}

-- 文本渲染器
function BuiltinRenderers.text(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
    local text = cellData
    if type(text) == "table" then text = text.value or text.text or "" end
    if text == nil then text = "" end
    text = tostring(text)

    local colDef = state.colDef or {}
    local alignX = colDef.alignment or "left"
    local alignY = "center"
    local color = colDef.textColor or tocolor(255, 255, 255, 255)
    local font = colDef.font or tbl.dt.font or "default"
    local scaleX = colDef.textScaleX or tbl.dt.textScale[1] or 1
    local scaleY = colDef.textScaleY or tbl.dt.textScale[2] or 1

    -- 应用选择/悬停颜色
    if state.selected and tbl.dt._selTextColor then
        color = tbl.dt._selTextColor
    elseif state.hovered and tbl.dt._hoverTextColor then
        color = tbl.dt._hoverTextColor
    end

    -- 计算垂直居中
    local textH = dxGetFontHeight(scaleY, font)
    local textY = y + (h - textH) / 2

    -- 计算水平位置
    local textX = x + (colDef.padding or 4)
    local textW = w - (colDef.padding or 4) * 2

    if alignX == "center" then
        local tw = dxGetTextWidth(text, scaleX, font, false)
        textX = x + (w - tw) / 2
    elseif alignX == "right" then
        local tw = dxGetTextWidth(text, scaleX, font, false)
        textX = x + w - tw - (colDef.padding or 4)
    end

    dxDrawText(text, textX, textY, textX + textW, textY + textH,
        color, scaleX, scaleY, font, "left", "top",
        true, false, false, false)
end

-- 图片渲染器
function BuiltinRenderers.image(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
    local texture = cellData
    if type(cellData) == "table" then
        texture = cellData.value or cellData.texture or cellData.image
    end
    if not texture then return end

    local colDef = state.colDef or {}
    local color = colDef.imageColor or tocolor(255, 255, 255, 255)
    local imgW = colDef.imageWidth or (h - 4)
    local imgH = colDef.imageHeight or (h - 4)
    local cx = x + (w - imgW) / 2
    local cy = y + (h - imgH) / 2

    dxDrawImage(cx, cy, imgW, imgH, texture, 0, 0, 0, color)
end

-- 进度条渲染器
function BuiltinRenderers.progressBar(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
    local value = cellData
    if type(cellData) == "table" then value = cellData.value or cellData.progress end
    value = tonumber(value) or 0

    local colDef = state.colDef or {}
    local barH = colDef.barHeight or (h - 6)
    local barY = y + (h - barH) / 2
    local barX = x + 4
    local barW = w - 8
    local fillW = math.max(0, math.min(barW, barW * value / 100))

    -- 背景
    local bgColor = colDef.barBgColor or tocolor(60, 60, 60, 255)
    dxDrawRectangle(barX, barY, barW, barH, bgColor)

    -- 填充（颜色根据值变化）
    local fillColor = colDef.barColor
    if not fillColor then
        if value > 66 then fillColor = tocolor(80, 200, 80, 255)
        elseif value > 33 then fillColor = tocolor(220, 180, 40, 255)
        else fillColor = tocolor(200, 60, 60, 255)
        end
    end
    if fillW > 0 then
        dxDrawRectangle(barX, barY, fillW, barH, fillColor)
    end

    -- 文字
    local text = tostring(math.floor(value)) .. "%"
    local tw = dxGetTextWidth(text, 0.7, "default", false)
    local th = dxGetFontHeight(0.7, "default")
    dxDrawText(text, barX + (barW - tw) / 2, barY + (barH - th) / 2,
        barX + barW, barY + barH, tocolor(255, 255, 255, 255), 0.7, 0.7, "default",
        "left", "top", false, false, false, false)
end

-- 复选框渲染器
function BuiltinRenderers.checkbox(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
    local checked = cellData
    if type(cellData) == "table" then checked = cellData.value or cellData.checked end

    local size = math.min(h - 4, 16)
    local cx = x + (w - size) / 2
    local cy = y + (h - size) / 2
    local color = state.hovered and tocolor(120, 180, 240, 255) or tocolor(180, 180, 180, 255)

    -- 框
    dxDrawRectangle(cx, cy, size, size, tocolor(40, 40, 40, 255))
    -- 边框
    dxDrawRectangle(cx, cy, size, 1, color)
    dxDrawRectangle(cx, cy + size - 1, size, 1, color)
    dxDrawRectangle(cx, cy, 1, size, color)
    dxDrawRectangle(cx + size - 1, cy, 1, size, color)

    -- 勾选标记
    if checked then
        dxDrawText("✓", cx, cy, cx + size, cy + size,
            tocolor(255, 255, 255, 255), 1, 1, "default", "center", "center",
            false, false, false, false)
    end
end


--------------------------------------------------------------------------------
-- dgsTable Class
--------------------------------------------------------------------------------

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsTable" { extends = {dgsElement2D},

--[[
================================================================================
构造函数
================================================================================
]]
    dgsTable = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-table")

        x = x or 0; y = y or 0; w = w or 400; h = h or 300

        -- ==================== 列定义 ====================
        -- 每列: { key, title, width, minWidth, maxWidth, renderer, alignment,
        --         textColor, font, textScaleX, textScaleY, sortable, headerRenderer,
        --         padding, imageColor, imageWidth, imageHeight, barColor, barBgColor,
        --         barHeight, visible }
        self.dt._columns = {}

        -- ==================== 数据源 ====================
        -- 数组: [{colKey: value, ...}, ...]
        -- cell 级覆盖: { value = ..., _colspan = {...}, _rowspan = {...}, _renderer = ..., _style = {...} }
        self.dt._dataSource = {}
        self.dt._dataLength = 0

        -- ==================== 计算后的布局数据 ====================
        self.dt._computedWidths = {}     -- 每列的计算宽度
        self.dt._totalComputedWidth = 0
        self.dt._computedRowHeight = 20  -- 计算后的行高
        self.dt._colXPositions = {}      -- 每列的X起始位置(相对于元素)

        -- ==================== 行高策略 ====================
        self.dt._rowHeightMode = "auto"  -- "auto" 或 number(固定px)
        self.dt._minRowHeight = 18
        self.dt._maxRowHeight = 200      -- auto 模式下的最大行高

        -- ==================== 表头 ====================
        self.dt._headerHeight = 28       -- 表头行高
        self.dt._headerVisible = true
        self.dt._headerBgColor = tocolor(55, 55, 55, 255)
        self.dt._headerTextColor = tocolor(220, 220, 220, 255)
        self.dt._headerFont = "default-bold"

        -- ==================== 颜色和样式 ====================
        self.dt.bgColor = tocolor(35, 35, 35, 255)
        self.dt._rowColor = tocolor(42, 42, 42, 255)            -- 普通行
        self.dt._rowAltColor = tocolor(48, 48, 48, 255)         -- 交替行
        self.dt._rowHoverColor = tocolor(65, 65, 75, 255)       -- 悬停行
        self.dt._rowSelectedColor = tocolor(60, 100, 160, 255)  -- 选中行
        self.dt._gridLineColor = tocolor(55, 55, 55, 255)       -- 网格线

        self.dt._textColor = tocolor(220, 220, 220, 255)
        self.dt._selTextColor = tocolor(255, 255, 255, 255)
        self.dt._hoverTextColor = tocolor(255, 255, 255, 255)

        self.dt.font = "default"
        self.dt.textSize = {1, 1}
        self.dt.clip = true

        -- ==================== 选择 ====================
        self.dt._selectionMode = "row"   -- "row" | "cell" | "none" | "multi-row"
        self.dt._selectedRows = {}       -- {[rowIdx] = true}
        self.dt._selectedCells = {}      -- {[rowIdx] = {[colIdx] = true}}
        self.dt._anchorRow = -1          -- Shift+Click 锚点

        -- ==================== 排序 ====================
        self.dt._sortEnabled = true
        self.dt._sortColumn = nil        -- column key
        self.dt._sortDirection = "asc"   -- "asc" | "desc"
        self.dt._sortFunction = nil      -- 自定义排序函数(key, a, b, direction)

        -- ==================== 滚动 ====================
        self.dt._scrollOffsetY = 0
        self.dt._scrollBarThick = 10
        self.dt._scrollBarVisible = false
        self.dt._scrollBarDragging = false
        self.dt._scrollBarDragStartY = 0
        self.dt._scrollBarDragStartOffset = 0
        self.dt._scrollSensitivity = 30   -- 滚轮灵敏度(像素)

        -- ==================== 鼠标状态 ====================
        self.dt._mouse = {
            hoverRow = -1,
            hoverCol = -1,
            isDown = false,
            lastClickTime = 0,
            lastClickRow = -1,
        }

        -- ==================== 渲染器注册表(可扩展) ====================
        self.dt._renderers = {}
        for name, fn in pairs(BuiltinRenderers) do
            self.dt._renderers[name] = fn
        end

        -- ==================== colspan / rowspan 合并单元格追踪 ====================
        -- { [rowIdx] = { [colIdx] = { colspan = n, rowspan = n } } }
        self.dt._spans = {}

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)

        -- 事件绑定
        self:addEventListener("onDgsMouseDown", self._onMouseDown)
        self:addEventListener("onDgsMouseUp", self._onMouseUp)
        self:addEventListener("onDgsMouseWheel", self._onMouseWheel)
        self:addEventListener("onDgsMouseEnter", self._onMouseEnter)
        self:addEventListener("onDgsMouseLeave", self._onMouseLeave)

        return self
    end,

--[[
================================================================================
列定义 API
================================================================================
]]
    -- 设置列定义
    -- columns: {
    --   { key = "id", title = "ID", width = 50 },
    --   { key = "name", title = "名称", width = "1fr", renderer = "text", alignment = "left" },
    --   { key = "icon", title = "", width = 32, renderer = "image", sortable = false },
    --   { key = "hp", title = "HP", width = "20%", renderer = "progressBar" },
    --   { key = "action", title = "", width = 60, renderer = myCustomFunc },
    -- }
    -- width 支持: number(px), "auto", "Nfr"(fraction), "N%"(percentage)
    setColumns = function(self, columns)
        if not self:isValid() then return false end
        if type(columns) ~= "table" then return false end

        self.dt._columns = {}
        for i, col in ipairs(columns) do
            local colDef = {
                key = col.key or ("col_" .. i),
                title = col.title or col.key or ("Col " .. i),
                width = col.width or "1fr",
                minWidth = col.minWidth or 20,
                maxWidth = col.maxWidth or 2000,
                renderer = col.renderer or "text",
                alignment = col.alignment or "left",
                textColor = col.textColor,
                font = col.font,
                textScaleX = col.textScaleX,
                textScaleY = col.textScaleY,
                sortable = col.sortable ~= false,   -- 默认可排序
                headerRenderer = col.headerRenderer,
                visible = col.visible ~= false,
                padding = col.padding or 4,
                -- 图片渲染器属性
                imageColor = col.imageColor,
                imageWidth = col.imageWidth,
                imageHeight = col.imageHeight,
                -- 进度条属性
                barColor = col.barColor,
                barBgColor = col.barBgColor,
                barHeight = col.barHeight,
            }
            self.dt._columns[i] = colDef
        end

        self:markDirty()
        return true
    end,

    -- 获取列定义
    getColumns = function(self)
        return self.dt._columns
    end,

    -- 动态添加/移除列
    addColumn = function(self, colDef)
        if not self:isValid() then return false end
        self.dt._columns[#self.dt._columns + 1] = {
            key = colDef.key or ("col_" .. (#self.dt._columns + 1)),
            title = colDef.title or colDef.key or "",
            width = colDef.width or "1fr",
            minWidth = colDef.minWidth or 20,
            maxWidth = colDef.maxWidth or 2000,
            renderer = colDef.renderer or "text",
            alignment = colDef.alignment or "left",
            textColor = colDef.textColor,
            font = colDef.font,
            sortable = colDef.sortable ~= false,
            visible = colDef.visible ~= false,
            padding = colDef.padding or 4,
            imageColor = colDef.imageColor,
            imageWidth = colDef.imageWidth,
            imageHeight = colDef.imageHeight,
            barColor = colDef.barColor,
            barBgColor = colDef.barBgColor,
            barHeight = colDef.barHeight,
        }
        self:markDirty()
        return #self.dt._columns
    end,

    removeColumn = function(self, colKey)
        for i, col in ipairs(self.dt._columns) do
            if col.key == colKey then
                table.remove(self.dt._columns, i)
                self:markDirty()
                return true
            end
        end
        return false
    end,

    -- 注册自定义渲染器
    registerRenderer = function(self, name, renderFn)
        if type(name) ~= "string" or type(renderFn) ~= "function" then
            return false
        end
        self.dt._renderers[name] = renderFn
        return true
    end,

--[[
================================================================================
数据源 API
================================================================================
]]
    -- 设置数据源
    -- dataSource: 数组 [{key: value, ...}, ...]
    -- 支持 cell 级覆盖: { value = "text", _colspan = {key=n}, _rowspan={key=n}, _renderer={key=fn} }
    setDataSource = function(self, dataSource, preserveSelection)
        if not self:isValid() then return false end
        self.dt._dataSource = dataSource or {}
        self.dt._dataLength = #self.dt._dataSource

        if not preserveSelection then
            self.dt._selectedRows = {}
            self.dt._selectedCells = {}
        end

        -- 如果已排序列，应用排序
        if self.dt._sortEnabled and self.dt._sortColumn then
            self:_applySort()
        end

        -- 重建 spans 缓存
        self:_rebuildSpans()

        self:markDirty()
        return true
    end,

    -- 获取数据源
    getDataSource = function(self)
        return self.dt._dataSource
    end,

    -- 获取数据行数
    getRowCount = function(self)
        return self.dt._dataLength
    end,

    -- 获取某行数据
    getRowData = function(self, rowIndex)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return nil end
        return self.dt._dataSource[rowIndex]
    end,

    -- 获取单元格数据
    getCellData = function(self, rowIndex, colKey)
        local row = self:getRowData(rowIndex)
        if not row then return nil end
        return row[colKey]
    end,

    -- 更新单个单元格
    setCellData = function(self, rowIndex, colKey, value)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return false end
        self.dt._dataSource[rowIndex][colKey] = value
        self:markDirty()
        return true
    end,

    -- 更新整行
    setRowData = function(self, rowIndex, rowData)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return false end
        self.dt._dataSource[rowIndex] = rowData
        self:markDirty()
        return true
    end,

    -- 添加行
    addRow = function(self, rowData, index)
        index = index or (self.dt._dataLength + 1)
        table.insert(self.dt._dataSource, math.min(index, self.dt._dataLength + 1), rowData)
        self.dt._dataLength = #self.dt._dataSource
        self:markDirty()
        return math.min(index, self.dt._dataLength)
    end,

    -- 删除行
    removeRow = function(self, rowIndex)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return false end
        table.remove(self.dt._dataSource, rowIndex)
        self.dt._dataLength = #self.dt._dataSource
        self.dt._selectedRows[rowIndex] = nil
        self:markDirty()
        return true
    end,

    -- 清空数据
    clear = function(self)
        self.dt._dataSource = {}
        self.dt._dataLength = 0
        self.dt._selectedRows = {}
        self.dt._selectedCells = {}
        self.dt._scrollOffsetY = 0
        self:markDirty()
        return true
    end,

--[[
================================================================================
选择 API
================================================================================
]]
    setSelectionMode = function(self, mode)
        -- "row" | "cell" | "multi-row" | "none"
        if mode == "row" or mode == "cell" or mode == "multi-row" or mode == "none" then
            self.dt._selectionMode = mode
            if mode ~= "multi-row" then
                self.dt._selectedRows = {}
                self.dt._selectedCells = {}
            end
            self:markDirty()
            return true
        end
        return false
    end,

    getSelectionMode = function(self)
        return self.dt._selectionMode
    end,

    -- 选中行(1-based index)
    selectRow = function(self, rowIndex, additive)
        if not additive then self.dt._selectedRows = {} end
        if rowIndex >= 1 and rowIndex <= self.dt._dataLength then
            self.dt._selectedRows[rowIndex] = true
        end
        self:markDirty()
        return true
    end,

    -- 获取选中的行索引列表
    getSelectedRows = function(self)
        local result = {}
        for idx in pairs(self.dt._selectedRows) do
            result[#result + 1] = idx
        end
        table.sort(result)
        return result
    end,

    -- 获取选中行的数据
    getSelectedData = function(self)
        local result = {}
        for idx in pairs(self.dt._selectedRows) do
            result[#result + 1] = self.dt._dataSource[idx]
        end
        return result
    end,

    -- 清除选择
    clearSelection = function(self)
        self.dt._selectedRows = {}
        self.dt._selectedCells = {}
        self:markDirty()
    end,

    -- 全选
    selectAll = function(self)
        self.dt._selectedRows = {}
        for i = 1, self.dt._dataLength do
            self.dt._selectedRows[i] = true
        end
        self:markDirty()
    end,

--[[
================================================================================
排序 API
================================================================================
]]
    setSortEnabled = function(self, enabled)
        self.dt._sortEnabled = enabled
        return true
    end,

    -- 按列排序 (colKey: 列key, direction: "asc"/"desc")
    sortBy = function(self, colKey, direction)
        direction = direction or "asc"
        if direction ~= "asc" and direction ~= "desc" then
            direction = "asc"
        end

        if self.dt._sortColumn == colKey then
            -- 切换方向
            direction = (self.dt._sortDirection == "asc") and "desc" or "asc"
        end

        self.dt._sortColumn = colKey
        self.dt._sortDirection = direction
        self:_applySort()
        self:markDirty()
        return true
    end,

    getSortColumn = function(self)
        return self.dt._sortColumn, self.dt._sortDirection
    end,

    -- 设置自定义排序函数
    -- fn(colKey, a, b, direction) 返回 true 表示 a 应在 b 前面
    setSortFunction = function(self, fn)
        self.dt._sortFunction = fn
        return true
    end,

    -- 内部排序实现
    _applySort = function(self)
        local colKey = self.dt._sortColumn
        local dir = self.dt._sortDirection
        local customFn = self.dt._sortFunction

        if not colKey then return end

        local function defaultCompare(a, b)
            local va = a[colKey]; local vb = b[colKey]
            if type(va) == "table" then va = va.value or va.text end
            if type(vb) == "table" then vb = vb.value or vb.text end

            local ta, tb = type(va), type(vb)
            if ta == "number" and tb == "number" then
                return va < vb
            elseif ta == "string" and tb == "string" then
                return va:lower() < vb:lower()
            else
                return tostring(va):lower() < tostring(vb):lower()
            end
        end

        table.sort(self.dt._dataSource, function(a, b)
            if customFn then
                return customFn(colKey, a, b, dir)
            end
            local result = defaultCompare(a, b)
            return dir == "asc" and result or not result
        end)
    end,

--[[
================================================================================
外观 API
================================================================================
]]
    setRowHeight = function(self, height)
        if height == "auto" then
            self.dt._rowHeightMode = "auto"
        elseif type(height) == "number" and height > 0 then
            self.dt._rowHeightMode = height
        end
        self:markDirty()
        return true
    end,

    getRowHeight = function(self)
        return self.dt._rowHeightMode
    end,

    setHeaderHeight = function(self, height)
        self.dt._headerHeight = tonumber(height) or 28
        self:markDirty()
        return true
    end,

    setHeaderVisible = function(self, visible)
        self.dt._headerVisible = visible and true or false
        self:markDirty()
        return true
    end,

    setGridLineVisible = function(self, visible)
        self.dt._gridLinesVisible = visible and true or false
        self:markDirty()
    end,

    -- 颜色设置
    setRowColor = function(self, color) self.dt._rowColor = color; self:markDirty() end,
    setRowAltColor = function(self, color) self.dt._rowAltColor = color; self:markDirty() end,
    setRowHoverColor = function(self, color) self.dt._rowHoverColor = color; self:markDirty() end,
    setRowSelectedColor = function(self, color) self.dt._rowSelectedColor = color; self:markDirty() end,
    setHeaderBgColor = function(self, color) self.dt._headerBgColor = color; self:markDirty() end,
    setTextColor = function(self, color) self.dt._textColor = color; self:markDirty() end,
    setFont = function(self, font) self.dt.font = font; self:markDirty() end,
    setTextSize = function(self, sx, sy)
        self.dt.textSize = {sx or 1, sy or sx or 1}
        self:markDirty()
    end,

    -- 滚动
    setScrollPosition = function(self, pos)
        pos = math.max(0, math.min(100, tonumber(pos) or 0))
        local maxScroll = self:_getMaxScrollY()
        self.dt._scrollOffsetY = maxScroll * pos / 100
        self:markDirty()
    end,
    getScrollPosition = function(self)
        local maxScroll = self:_getMaxScrollY()
        if maxScroll <= 0 then return 0 end
        return self.dt._scrollOffsetY / maxScroll * 100
    end,

    -- 滚动到指定行
    scrollToRow = function(self, rowIndex)
        rowIndex = math.max(1, math.min(self.dt._dataLength, rowIndex or 1))
        local rowH = self.dt._computedRowHeight
        local bodyH = self:_getBodyHeight()
        self.dt._scrollOffsetY = (rowIndex - 1) * rowH
        self:markDirty()
    end,

--[[
================================================================================
内部：列宽计算（CSS-like）
================================================================================
]]
    -- 计算所有列的最终宽度
    -- 支持: number(px), "auto", "Nfr", "N%"
    _computeColumnWidths = function(self, totalWidth)
        local cols = self.dt._columns
        if #cols == 0 then
            self.dt._computedWidths = {}
            self.dt._totalComputedWidth = 0
            return
        end

        local computed = {}
        local remainingWidth = totalWidth
        local totalFr = 0
        local autoColumns = {}

        -- 第一遍：处理固定宽度和百分比
        for i, col in ipairs(cols) do
            if not col.visible then
                computed[i] = 0
            elseif type(col.width) == "number" then
                -- 固定像素
                computed[i] = math.max(col.minWidth, math.min(col.maxWidth, col.width))
                remainingWidth = remainingWidth - computed[i]
            elseif type(col.width) == "string" then
                local pct = col.width:match("^(%d+%.)?%d+%%$")
                if pct then
                    -- 百分比
                    computed[i] = totalWidth * tonumber(pct) / 100
                    computed[i] = math.max(col.minWidth, math.min(col.maxWidth, computed[i]))
                    remainingWidth = remainingWidth - computed[i]
                elseif col.width == "auto" then
                    autoColumns[#autoColumns + 1] = i
                else
                    -- fr 单位
                    local fr = tonumber(col.width:match("^([%d.]+)fr$")) or 1
                    totalFr = totalFr + fr
                    computed[i] = {_fr = fr}  -- 标记为 fr 列，待分配
                end
            else
                computed[i] = 100  -- fallback
                remainingWidth = remainingWidth - 100
            end
        end

        -- 第二遍：处理 auto 列（测量内容宽度）
        for _, i in ipairs(autoColumns) do
            local col = cols[i]
            local maxW = col.minWidth

            -- 测量列标题
            local titleW = dxGetTextWidth(col.title, 1, self.dt._headerFont or "default-bold", false) + col.padding * 2
            maxW = math.max(maxW, titleW)

            -- 抽样测量数据行（最多测20行，性能优化）
            local sampleCount = math.min(self.dt._dataLength, 20)
            for r = 1, sampleCount do
                local row = self.dt._dataSource[r]
                if row then
                    local cellData = row[col.key]
                    local text = cellData
                    if type(text) == "table" then text = text.value or text.text or "" end
                    if text == nil then text = "" end
                    text = tostring(text)
                    local textW = dxGetTextWidth(text, col.textScaleX or 1, col.font or self.dt.font, false) + col.padding * 2
                    maxW = math.max(maxW, textW)
                end
            end

            computed[i] = math.max(col.minWidth, math.min(col.maxWidth, maxW))
            remainingWidth = remainingWidth - computed[i]
        end

        -- 第三遍：分配 fr 列
        if totalFr > 0 and remainingWidth > 0 then
            for i, c in ipairs(computed) do
                if type(c) == "table" and c._fr then
                    local w = remainingWidth * c._fr / totalFr
                    local col = cols[i]
                    w = math.max(col.minWidth, math.min(col.maxWidth, w))
                    computed[i] = math.floor(w)
                end
            end
        end

        self.dt._computedWidths = computed

        -- 计算每列的 X 起始位置
        self.dt._colXPositions = {}
        local cx = 0
        for i = 1, #cols do
            self.dt._colXPositions[i] = cx
            cx = cx + (computed[i] or 0)
        end
        self.dt._totalComputedWidth = cx
    end,

--[[
================================================================================
内部：行高计算
================================================================================
]]
    _computeRowHeight = function(self)
        if self.dt._rowHeightMode == "auto" then
            -- 根据字体高度 + padding 计算
            local fontH = dxGetFontHeight(self.dt.textSize[2] or 1, self.dt.font)
            local h = fontH + 8  -- 上下各4px padding
            h = math.max(self.dt._minRowHeight, math.min(self.dt._maxRowHeight, h))
            self.dt._computedRowHeight = math.floor(h)
        else
            self.dt._computedRowHeight = self.dt._rowHeightMode
        end
    end,

--[[
================================================================================
内部：colspan/rowspan 缓存
================================================================================
]]
    _rebuildSpans = function(self)
        self.dt._spans = {}
        for r = 1, self.dt._dataLength do
            local row = self.dt._dataSource[r]
            if row then
                local colspanMap = row._colspan or {}
                local rowspanMap = row._rowspan or {}
                if next(colspanMap) or next(rowspanMap) then
                    self.dt._spans[r] = {}
                    for colIdx = 1, #self.dt._columns do
                        local key = self.dt._columns[colIdx].key
                        self.dt._spans[r][colIdx] = {
                            colspan = tonumber(colspanMap[key]) or 1,
                            rowspan = tonumber(rowspanMap[key]) or 1,
                        }
                    end
                end
            end
        end
    end,

--[[
================================================================================
内部：计算身体区高度和最大滚动
================================================================================
]]
    _getBodyHeight = function(self)
        local totalH = self.dt.cache.size.h
        if self.dt._headerVisible then
            totalH = totalH - self.dt._headerHeight
        end
        return math.max(0, totalH)
    end,

    _getMaxScrollY = function(self)
        local totalRowsH = self.dt._dataLength * self.dt._computedRowHeight
        local bodyH = self:_getBodyHeight()
        return math.max(0, totalRowsH - bodyH)
    end,

    _getVisibleRowRange = function(self)
        local rowH = self.dt._computedRowHeight
        if rowH <= 0 then return 1, 0 end
        local bodyH = self:_getBodyHeight()
        local scrollY = self.dt._scrollOffsetY

        local firstRow = math.floor(scrollY / rowH) + 1
        local lastRow = math.ceil((scrollY + bodyH) / rowH)

        -- 多渲染一行防止空白
        firstRow = math.max(1, firstRow - 1)
        lastRow = math.min(self.dt._dataLength, lastRow + 1)

        return firstRow, lastRow
    end,

--[[
================================================================================
内部：判断某单元格是否被 colspan/rowspan 占据
================================================================================
]]
    _isCellCovered = function(self, rowIdx, colIdx)
        -- 检查是否被前面的 rowspan 覆盖
        for r = math.max(1, rowIdx - 10), rowIdx - 1 do
            local spans = self.dt._spans[r]
            if spans and spans[colIdx] then
                local rs = spans[colIdx].rowspan or 1
                if r + rs - 1 >= rowIdx then
                    return true
                end
            end
        end
        -- 检查是否被前面的 colspan 覆盖（同行）
        local spans = self.dt._spans[rowIdx]
        if spans then
            for c = 1, colIdx - 1 do
                if spans[c] then
                    local cs = spans[c].colspan or 1
                    if c + cs - 1 >= colIdx then
                        return true
                    end
                end
            end
        end
        return false
    end,

--[[
================================================================================
内部：获取单元格的合并尺寸
================================================================================
]]
    _getCellSpan = function(self, rowIdx, colIdx)
        local spans = self.dt._spans[rowIdx]
        if spans and spans[colIdx] then
            return spans[colIdx].colspan or 1, spans[colIdx].rowspan or 1
        end
        return 1, 1
    end,

    _getCellRect = function(self, rowIdx, colIdx, bodyX, bodyY)
        local colX = self.dt._colXPositions[colIdx] or 0
        local colW = self.dt._computedWidths[colIdx] or 0
        local rowH = self.dt._computedRowHeight
        local scrollY = self.dt._scrollOffsetY

        local cs, rs = self:_getCellSpan(rowIdx, colIdx)
        local totalW = colW
        for c = colIdx + 1, colIdx + cs - 1 do
            totalW = totalW + (self.dt._computedWidths[c] or 0)
        end
        local totalH = rowH * rs

        local x = bodyX + colX
        local y = bodyY + (rowIdx - 1) * rowH - scrollY

        return x, y, totalW, totalH
    end,

--[[
================================================================================
update() - 计算列宽、行高、选择渲染器
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        local cache = self.dt.cache
        local w = cache.size.w
        if w <= 0 then return end

        -- 计算列宽
        self:_computeColumnWidths(w)

        -- 计算行高
        self:_computeRowHeight()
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

        local headerH = self.dt._headerVisible and self.dt._headerHeight or 0
        local bodyY = y + headerH
        local bodyH = h - headerH
        local rowH = self.dt._computedRowHeight
        if rowH <= 0 then return end

        local cols = self.dt._columns
        local colCount = #cols
        if colCount == 0 then return end

        -- ========== 1. 渲染背景 ==========
        dxDrawRectangle(x, y, w, h, self.dt.bgColor, self.dt.postGUI)

        -- ========== 2. 渲染表头 ==========
        if self.dt._headerVisible then
            self:_renderHeader(x, y, w, headerH)
        end

        -- ========== 3. 渲染表体 ==========
        if bodyH <= 0 then return end

        -- 设置 scissor/clip 区域
        -- MTA 的 dxDrawRectangle 等函数本身不支持 clip，通过计算可见行来模拟
        local firstRow, lastRow = self:_getVisibleRowRange()
        local scrollY = self.dt._scrollOffsetY
        local mouseX = gInputState and gInputState.mousePos and gInputState.mousePos.x or 0
        local mouseY = gInputState and gInputState.mousePos and gInputState.mousePos.y or 0

        -- 更新鼠标悬停状态
        local hoverRow = -1
        local hoverCol = -1
        if mouseX >= x and mouseX <= x + w and mouseY >= bodyY and mouseY <= bodyY + bodyH then
            local relY = mouseY - bodyY + scrollY
            hoverRow = math.floor(relY / rowH) + 1
            if hoverRow < 1 or hoverRow > self.dt._dataLength then
                hoverRow = -1
            else
                local relX = mouseX - x
                for ci = 1, colCount do
                    local colX = self.dt._colXPositions[ci] or 0
                    local colW = self.dt._computedWidths[ci] or 0
                    if relX >= colX and relX < colX + colW then
                        hoverCol = ci
                        break
                    end
                end
            end
        end
        self.dt._mouse.hoverRow = hoverRow
        self.dt._mouse.hoverCol = hoverCol

        -- 遍历可见行
        for ri = firstRow, lastRow do
            local rowData = self.dt._dataSource[ri]
            if rowData then
                local rowY = bodyY + (ri - 1) * rowH - scrollY
                -- 跳过完全不可见的行
                if rowY + rowH >= bodyY and rowY <= bodyY + bodyH then
                    self:_renderRow(ri, rowData, x, rowY, w, rowH, hoverRow, hoverCol, bodyY, bodyH)
                end
            end
        end

        -- ========== 4. 渲染滚动条 ==========
        self:_renderScrollBar(x + w - self.dt._scrollBarThick, bodyY,
            self.dt._scrollBarThick, bodyH)

        -- ========== 5. 空数据提示 ==========
        if self.dt._dataLength == 0 then
            local emptyText = self.dt._emptyText or "(无数据)"
            local tw = dxGetTextWidth(emptyText, 1, self.dt.font, false)
            local th = dxGetFontHeight(1, self.dt.font)
            dxDrawText(emptyText,
                x + (w - tw) / 2, bodyY + (bodyH - th) / 2,
                x + w, bodyY + bodyH,
                tocolor(150, 150, 150, 200), 1, 1, self.dt.font,
                "left", "top", false, false, false, false)
        end
    end,

--[[
================================================================================
内部：渲染表头
================================================================================
]]
    _renderHeader = function(self, x, y, w, h)
        -- 背景
        dxDrawRectangle(x, y, w, h, self.dt._headerBgColor, self.dt.postGUI)

        -- 列标题
        local cols = self.dt._columns
        for ci = 1, #cols do
            local col = cols[ci]
            if col.visible then
                local colX = x + (self.dt._colXPositions[ci] or 0)
                local colW = self.dt._computedWidths[ci] or 0

                -- 列分隔线
                if ci > 1 then
                    dxDrawRectangle(colX, y + 4, 1, h - 8,
                        tocolor(80, 80, 80, 200), self.dt.postGUI)
                end

                -- 排序图标
                local sortIcon = ""
                if self.dt._sortEnabled and self.dt._sortColumn == col.key then
                    sortIcon = self.dt._sortDirection == "asc" and " ▲" or " ▼"
                end

                local titleText = col.title .. sortIcon
                local textColor = col.textColor or self.dt._headerTextColor
                local font = col.font or self.dt._headerFont or "default-bold"

                -- 使用 headerRenderer 或默认渲染
                if col.headerRenderer and type(col.headerRenderer) == "function" then
                    col.headerRenderer(self, col, colX, y, colW, h, ci)
                else
                    local tw = dxGetTextWidth(titleText, 1, font, false)
                    local th = dxGetFontHeight(1, font)
                    local tx = colX + col.padding
                    local ty = y + (h - th) / 2

                    if col.alignment == "center" then
                        tx = colX + (colW - tw) / 2
                    elseif col.alignment == "right" then
                        tx = colX + colW - tw - col.padding
                    end

                    dxDrawText(titleText, tx, ty, colX + colW, ty + th,
                        textColor, 1, 1, font, "left", "top",
                        false, false, false, false, self.dt.postGUI)
                end
            end
        end

        -- 底部分隔线
        dxDrawRectangle(x, y + h - 1, w, 1,
            tocolor(80, 80, 80, 255), self.dt.postGUI)
    end,

--[[
================================================================================
内部：渲染单行
================================================================================
]]
    _renderRow = function(self, ri, rowData, x, y, w, h, hoverRow, hoverCol, bodyY, bodyH)
        local cols = self.dt._columns
        local isSelected = self.dt._selectedRows[ri] == true
        local isHovered = (ri == hoverRow)
        local isAlt = (ri % 2 == 0)

        -- 确定行背景色
        local rowBgColor
        if isSelected then
            rowBgColor = self.dt._rowSelectedColor
        elseif isHovered then
            rowBgColor = self.dt._rowHoverColor
        elseif isAlt then
            rowBgColor = self.dt._rowAltColor
        else
            rowBgColor = self.dt._rowColor
        end

        -- 行背景（使用 clip 确保不超出 body 区域）- 简化处理
        local clipY = math.max(y, bodyY)
        local clipH = math.min(y + h, bodyY + bodyH) - clipY
        if clipH > 0 then
            -- 渲染行背景（裁剪到可视区域）
            dxDrawRectangle(x, clipY, w, clipH, rowBgColor, self.dt.postGUI)
        end

        -- 渲染每个可见单元格
        for ci = 1, #cols do
            local col = cols[ci]
            if col.visible and not self:_isCellCovered(ri, ci) then
                local cellX, cellY, cellW, cellH = self:_getCellRect(ri, ci, x, bodyY)

                -- 裁剪到可视区域
                if cellY + cellH > bodyY and cellY < bodyY + bodyH then
                    -- 网格线 (可选)
                    if self.dt._gridLinesVisible then
                        dxDrawRectangle(cellX, cellY, cellW, 1,
                            self.dt._gridLineColor, self.dt.postGUI)
                        dxDrawRectangle(cellX, cellY, 1, cellH,
                            self.dt._gridLineColor, self.dt.postGUI)
                    end

                    -- 获取单元格数据
                    local cellData = rowData[col.key]

                    -- 获取渲染器
                    local renderer = col.renderer
                    -- cell 级 renderer 覆盖
                    if type(cellData) == "table" and cellData._renderer then
                        renderer = cellData._renderer
                    end
                    -- row 级 renderer 覆盖
                    if rowData._renderer and rowData._renderer[col.key] then
                        renderer = rowData._renderer[col.key]
                    end

                    -- 准备状态表
                    local state = {
                        hovered = isHovered and (ci == hoverCol),
                        selected = isSelected,
                        focused = false,
                        rowIndex = ri,
                        colIndex = ci,
                        colDef = col,
                    }

                    -- 调用渲染器
                    local renderFn = nil
                    if type(renderer) == "function" then
                        renderFn = renderer
                    elseif type(renderer) == "string" then
                        renderFn = self.dt._renderers[renderer]
                    end

                    if renderFn then
                        renderFn(self, cellData, cellX, cellY, cellW, cellH, ri, ci, state)
                    else
                        -- 默认文本渲染
                        BuiltinRenderers.text(self, cellData, cellX, cellY, cellW, cellH, ri, ci, state)
                    end
                end
            end
        end
    end,

--[[
================================================================================
内部：渲染滚动条
================================================================================
]]
    _renderScrollBar = function(self, sbX, sbY, sbW, sbH)
        local maxScroll = self:_getMaxScrollY()
        if maxScroll <= 0 then
            self.dt._scrollBarVisible = false
            return
        end

        self.dt._scrollBarVisible = true
        local bodyH = self:_getBodyHeight()
        local totalRowsH = self.dt._dataLength * self.dt._computedRowHeight

        -- 滑块高度
        local thumbH = math.max(20, sbH * bodyH / totalRowsH)
        local thumbTravel = sbH - thumbH
        local scrollRatio = self.dt._scrollOffsetY / maxScroll
        local thumbY = sbY + thumbTravel * scrollRatio

        -- 轨道背景
        dxDrawRectangle(sbX, sbY, sbW, sbH,
            tocolor(30, 30, 30, 200), self.dt.postGUI)

        -- 滑块
        local thumbColor = self.dt._scrollBarDragging
            and tocolor(140, 140, 140, 255)
            or tocolor(100, 100, 100, 255)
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
        local headerH = self.dt._headerVisible and self.dt._headerHeight or 0
        local bodyY = y + headerH
        local bodyH = h - headerH

        -- 检查是否点击了滚动条
        local sbX = x + w - self.dt._scrollBarThick
        if self.dt._scrollBarVisible and absX >= sbX and absX <= sbX + self.dt._scrollBarThick
            and absY >= bodyY and absY <= bodyY + bodyH then
            -- 开始拖动滚动条
            self.dt._scrollBarDragging = true
            self.dt._scrollBarDragStartY = absY
            self.dt._scrollBarDragStartOffset = self.dt._scrollOffsetY
            return
        end

        -- 检查是否点击了表头（排序）
        if self.dt._headerVisible and absY >= y and absY <= y + headerH then
            if self.dt._sortEnabled and absX >= x and absX <= x + w then
                local relX = absX - x
                for ci = 1, #self.dt._columns do
                    local col = self.dt._columns[ci]
                    if col.visible and col.sortable then
                        local colX = self.dt._colXPositions[ci] or 0
                        local colW = self.dt._computedWidths[ci] or 0
                        if relX >= colX and relX < colX + colW then
                            self:sortBy(col.key)
                            -- 触发列点击事件
                            self:triggerEvent("onDgsTableColumnClick", col.key, ci)
                            return
                        end
                    end
                end
            end
        end

        -- 检查是否点击了表体的行
        if bodyH > 0 and absX >= x and absX <= x + w and absY >= bodyY and absY <= bodyY + bodyH then
            local rowH = self.dt._computedRowHeight
            local relY = absY - bodyY + self.dt._scrollOffsetY
            local clickedRow = math.floor(relY / rowH) + 1

            if clickedRow >= 1 and clickedRow <= self.dt._dataLength then
                self.dt._mouse.isDown = true

                -- 双击检测
                local now = getTickCount()
                if clickedRow == self.dt._mouse.lastClickRow
                    and now - self.dt._mouse.lastClickTime < 400 then
                    self:triggerEvent("onDgsTableDoubleClick", clickedRow,
                        self.dt._dataSource[clickedRow])
                end
                self.dt._mouse.lastClickTime = now
                self.dt._mouse.lastClickRow = clickedRow

                -- 选择处理
                local mode = self.dt._selectionMode
                if mode == "multi-row" then
                    -- Ctrl+Click 多选
                    self.dt._selectedRows[clickedRow] = not self.dt._selectedRows[clickedRow]
                    if self.dt._selectedRows[clickedRow] == nil then
                        self.dt._selectedRows[clickedRow] = nil
                    end
                elseif mode == "row" or mode == "cell" then
                    self.dt._selectedRows = { [clickedRow] = true }
                end

                self:triggerEvent("onDgsTableSelect", clickedRow,
                    self.dt._dataSource[clickedRow])
                self:triggerEvent("onDgsTableClick", clickedRow,
                    self.dt._dataSource[clickedRow])
                self:markDirty()
            end
        end
    end,

    _onMouseUp = function(self, button, absX, absY)
        if button == "left" and self.dt._scrollBarDragging then
            self.dt._scrollBarDragging = false
        end
        self.dt._mouse.isDown = false
    end,

    _onMouseWheel = function(self, direction)
        if not self:isVisible() then return end

        -- 检查鼠标是否在表格上方
        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        local mx = gInputState and gInputState.mousePos and gInputState.mousePos.x or 0
        local my = gInputState and gInputState.mousePos and gInputState.mousePos.y or 0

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

    _onMouseEnter = function(self)
        -- 可触发 onDgsTableHover 事件
    end,

    _onMouseLeave = function(self)
        self.dt._mouse.hoverRow = -1
        self.dt._mouse.hoverCol = -1
        self:markDirty()
    end,

--[[
================================================================================
覆盖 isHit - 让整个表格区域接收鼠标事件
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
        self.dt._columns = {}
        self.dt._selectedRows = {}
        self.dt._spans = {}
        dgsElement2D.destroy(self)
    end,
}

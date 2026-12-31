--[[
================================================================================
DGS4 generic table element - dgsTable (HTML-like design)
================================================================================

Core idea: borrow HTML <table>'s design to turn the traditional GUI GridList into:
  1. a cell = a render slot, not a plain-text data slot
  2. each column can define its own cell renderer (built-in type or custom function)
  3. support colspan / rowspan cell merging
  4. CSS-like column width strategies: auto / px / fr(fraction) / %
  5. row height supports auto (fits content) or a fixed value
  6. virtual rendering: render only visible rows, supporting huge data

Inheritance chain: dgsElement → dgsElement2D → dgsTable
Type name: "dgs-table"

Usage example:
  local tbl = dgsTable(parent, 10, 10, 400, 300)
  tbl:setColumns({
      { key = "name",  title = "Name",   width = "1fr" },
      { key = "icon",  title = "Icon",   width = 40,   renderer = "image" },
      { key = "hp",    title = "HP",     width = 100,  renderer = "progressBar" },
      { key = "action",title = "",       width = 60,   renderer = function(cell, x, y, w, h, rowIdx, colIdx, state)
          -- custom render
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
-- Built-in Cell Renderers (built-in cell renderers)
--------------------------------------------------------------------------------

-- Each renderer is a function: function(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
-- cellData: the value from dataSource[rowIdx][colKey]
-- state: { hovered, selected, focused, isHeader, rowHeight, colDef }

local BuiltinRenderers = {}

-- Text renderer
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
    local scaleX = colDef.textScaleX or tbl.dt.textSize[1] or 1
    local scaleY = colDef.textScaleY or tbl.dt.textSize[2] or 1

    -- Apply selection/hover colors
    if state.selected and tbl.dt._selTextColor then
        color = tbl.dt._selTextColor
    elseif state.hovered and tbl.dt._hoverTextColor then
        color = tbl.dt._hoverTextColor
    end

    -- Compute vertical centering
    local textH = dxGetFontHeight(scaleY, font)
    local textY = y + (h - textH) / 2

    -- Compute horizontal position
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

-- Image renderer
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

-- Progress bar renderer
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

    -- Background
    local bgColor = colDef.barBgColor or tocolor(60, 60, 60, 255)
    dxDrawRectangle(barX, barY, barW, barH, bgColor)

    -- Fill (color varies by value)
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

    -- Text
    local text = tostring(math.floor(value)) .. "%"
    local tw = dxGetTextWidth(text, 0.7, "default", false)
    local th = dxGetFontHeight(0.7, "default")
    dxDrawText(text, barX + (barW - tw) / 2, barY + (barH - th) / 2,
        barX + barW, barY + barH, tocolor(255, 255, 255, 255), 0.7, 0.7, "default",
        "left", "top", false, false, false, false)
end

-- Checkbox renderer
function BuiltinRenderers.checkbox(tbl, cellData, x, y, w, h, rowIdx, colIdx, state)
    local checked = cellData
    if type(cellData) == "table" then checked = cellData.value or cellData.checked end

    local size = math.min(h - 4, 16)
    local cx = x + (w - size) / 2
    local cy = y + (h - size) / 2
    local color = state.hovered and tocolor(120, 180, 240, 255) or tocolor(180, 180, 180, 255)

    -- Box
    dxDrawRectangle(cx, cy, size, size, tocolor(40, 40, 40, 255))
    -- Border
    dxDrawRectangle(cx, cy, size, 1, color)
    dxDrawRectangle(cx, cy + size - 1, size, 1, color)
    dxDrawRectangle(cx, cy, 1, size, color)
    dxDrawRectangle(cx + size - 1, cy, 1, size, color)

    -- Check mark
    if checked then
        dxDrawText("✓", cx, cy, cx + size, cy + size,
            tocolor(255, 255, 255, 255), 1, 1, "default", "center", "center",
            false, false, false, false)
    end
end


--------------------------------------------------------------------------------
-- dgsTable Class
--------------------------------------------------------------------------------

-- @dgsLazy this file is loaded only on first call (tools/scan_lazy.py scans to generate wake)
class "dgsTable" { extends = {dgsElement2D},

--[[
================================================================================
Constructor
================================================================================
]]
    dgsTable = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-table")

        x = x or 0; y = y or 0; w = w or 400; h = h or 300

        -- ==================== Column definitions ====================
        -- Each column: { key, title, width, minWidth, maxWidth, renderer, alignment,
        --         textColor, font, textScaleX, textScaleY, sortable, headerRenderer,
        --         padding, imageColor, imageWidth, imageHeight, barColor, barBgColor,
        --         barHeight, visible }
        self.dt._columns = {}

        -- ==================== Data source ====================
        -- Array: [{colKey: value, ...}, ...]
        -- cell-level overrides: { value = ..., _colspan = {...}, _rowspan = {...}, _renderer = ..., _style = {...} }
        self.dt._dataSource = {}
        self.dt._dataLength = 0

        -- ==================== Computed layout data ====================
        self.dt._computedWidths = {}     -- Computed width of each column
        self.dt._totalComputedWidth = 0
        self.dt._computedRowHeight = 20  -- Computed row heights
        self.dt._colXPositions = {}      -- X start position of each column (relative to the element)

        -- ==================== Row height strategy ====================
        self.dt._rowHeightMode = "auto"  -- "auto" or number (fixed px)
        self.dt._minRowHeight = 18
        self.dt._maxRowHeight = 200      -- Maximum row height in auto mode

        -- ==================== Header ====================
        self.dt._headerHeight = 28       -- Header row height
        self.dt._headerVisible = true
        self.dt._headerBgColor = tocolor(55, 55, 55, 255)
        self.dt._headerTextColor = tocolor(220, 220, 220, 255)
        self.dt._headerFont = "default-bold"

        -- ==================== Colors and styles ====================
        self.dt.bgColor = tocolor(35, 35, 35, 255)
        self.dt._rowColor = tocolor(42, 42, 42, 255)            -- Normal row
        self.dt._rowAltColor = tocolor(48, 48, 48, 255)         -- Alternating row
        self.dt._rowHoverColor = tocolor(65, 65, 75, 255)       -- Hovered row
        self.dt._rowSelectedColor = tocolor(60, 100, 160, 255)  -- Selected row
        self.dt._gridLineColor = tocolor(55, 55, 55, 255)       -- Grid lines

        self.dt._textColor = tocolor(220, 220, 220, 255)
        self.dt._selTextColor = tocolor(255, 255, 255, 255)
        self.dt._hoverTextColor = tocolor(255, 255, 255, 255)

        self.dt.font = "default"
        self.dt.textSize = {1, 1}
        self.dt.clip = true

        -- ==================== Selection ====================
        self.dt._selectionMode = "row"   -- "row" | "cell" | "none" | "multi-row"
        self.dt._selectedRows = {}       -- {[rowIdx] = true}
        self.dt._selectedCells = {}      -- {[rowIdx] = {[colIdx] = true}}
        self.dt._anchorRow = -1          -- Shift+Click anchor

        -- ==================== Sorting ====================
        self.dt._sortEnabled = true
        self.dt._sortColumn = nil        -- column key
        self.dt._sortDirection = "asc"   -- "asc" | "desc"
        self.dt._sortFunction = nil      -- Custom sort function (key, a, b, direction)

        -- ==================== Scrolling ====================
        self.dt._scrollOffsetY = 0
        self.dt._scrollBarThick = 10
        self.dt._scrollBarVisible = false
        self.dt._scrollBarDragging = false
        self.dt._scrollBarDragStartY = 0
        self.dt._scrollBarDragStartOffset = 0
        self.dt._scrollSensitivity = 30   -- Wheel sensitivity (pixels)

        -- ==================== Mouse state ====================
        self.dt._mouse = {
            hoverRow = -1,
            hoverCol = -1,
            isDown = false,
            lastClickTime = 0,
            lastClickRow = -1,
        }

        -- ==================== Renderer registry (extensible) ====================
        self.dt._renderers = {}
        for name, fn in pairs(BuiltinRenderers) do
            self.dt._renderers[name] = fn
        end

        -- ==================== colspan / rowspan merged cell tracking ====================
        -- { [rowIdx] = { [colIdx] = { colspan = n, rowspan = n } } }
        self.dt._spans = {}

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)


        return self
    end,

--[[
================================================================================
Column definition API
================================================================================
]]
    -- Set column definitions
    -- columns: {
    --   { key = "id", title = "ID", width = 50 },
    --   { key = "name", title = "Name", width = "1fr", renderer = "text", alignment = "left" },
    --   { key = "icon", title = "", width = 32, renderer = "image", sortable = false },
    --   { key = "hp", title = "HP", width = "20%", renderer = "progressBar" },
    --   { key = "action", title = "", width = 60, renderer = myCustomFunc },
    -- }
    -- width supports: number(px), "auto", "Nfr"(fraction), "N%"(percentage)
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
                sortable = col.sortable ~= false,   -- Sortable by default
                headerRenderer = col.headerRenderer,
                visible = col.visible ~= false,
                padding = col.padding or 4,
                -- Image renderer properties
                imageColor = col.imageColor,
                imageWidth = col.imageWidth,
                imageHeight = col.imageHeight,
                -- Progress bar properties
                barColor = col.barColor,
                barBgColor = col.barBgColor,
                barHeight = col.barHeight,
            }
            self.dt._columns[i] = colDef
        end

        self:markDirty()
        return true
    end,

    -- Get column definitions
    getColumns = function(self)
        return self.dt._columns
    end,

    -- Add/remove columns dynamically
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

    -- Register a custom renderer
    registerRenderer = function(self, name, renderFn)
        if type(name) ~= "string" or type(renderFn) ~= "function" then
            return false
        end
        self.dt._renderers[name] = renderFn
        return true
    end,

--[[
================================================================================
Data source API
================================================================================
]]
    -- Set data source
    -- dataSource: array [{key: value, ...}, ...]
    -- cell-level overrides: { value = "text", _colspan = {key=n}, _rowspan={key=n}, _renderer={key=fn} }
    setDataSource = function(self, dataSource, preserveSelection)
        if not self:isValid() then return false end
        self.dt._dataSource = dataSource or {}
        self.dt._dataLength = #self.dt._dataSource

        if not preserveSelection then
            self.dt._selectedRows = {}
            self.dt._selectedCells = {}
        end

        -- If sorted by a column, apply sorting
        if self.dt._sortEnabled and self.dt._sortColumn then
            self:_applySort()
        end

        -- Rebuild spans cache
        self:_rebuildSpans()

        self:markDirty()
        return true
    end,

    -- Get the data source
    getDataSource = function(self)
        return self.dt._dataSource
    end,

    -- Get the number of data rows
    getRowCount = function(self)
        return self.dt._dataLength
    end,

    -- Get a row's data
    getRowData = function(self, rowIndex)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return nil end
        return self.dt._dataSource[rowIndex]
    end,

    -- Get cell data
    getCellData = function(self, rowIndex, colKey)
        local row = self:getRowData(rowIndex)
        if not row then return nil end
        return row[colKey]
    end,

    -- Update a single cell
    setCellData = function(self, rowIndex, colKey, value)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return false end
        self.dt._dataSource[rowIndex][colKey] = value
        self:markDirty()
        return true
    end,

    -- Update a whole row
    setRowData = function(self, rowIndex, rowData)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return false end
        self.dt._dataSource[rowIndex] = rowData
        self:markDirty()
        return true
    end,

    -- Add a row
    addRow = function(self, rowData, index)
        index = index or (self.dt._dataLength + 1)
        table.insert(self.dt._dataSource, math.min(index, self.dt._dataLength + 1), rowData)
        self.dt._dataLength = #self.dt._dataSource
        self:markDirty()
        return math.min(index, self.dt._dataLength)
    end,

    -- Remove a row
    removeRow = function(self, rowIndex)
        if rowIndex < 1 or rowIndex > self.dt._dataLength then return false end
        table.remove(self.dt._dataSource, rowIndex)
        self.dt._dataLength = #self.dt._dataSource
        self.dt._selectedRows[rowIndex] = nil
        self:markDirty()
        return true
    end,

    -- Clear data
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
Selection API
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

    -- Select a row (1-based index)
    selectRow = function(self, rowIndex, additive)
        if not additive then self.dt._selectedRows = {} end
        if rowIndex >= 1 and rowIndex <= self.dt._dataLength then
            self.dt._selectedRows[rowIndex] = true
        end
        self:markDirty()
        return true
    end,

    -- Get the list of selected row indices
    getSelectedRows = function(self)
        local result = {}
        for idx in pairs(self.dt._selectedRows) do
            result[#result + 1] = idx
        end
        table.sort(result)
        return result
    end,

    -- Get selected rows' data
    getSelectedData = function(self)
        local result = {}
        for idx in pairs(self.dt._selectedRows) do
            result[#result + 1] = self.dt._dataSource[idx]
        end
        return result
    end,

    -- Clear selection
    clearSelection = function(self)
        self.dt._selectedRows = {}
        self.dt._selectedCells = {}
        self:markDirty()
    end,

    -- Select all
    selectAll = function(self)
        self.dt._selectedRows = {}
        for i = 1, self.dt._dataLength do
            self.dt._selectedRows[i] = true
        end
        self:markDirty()
    end,

--[[
================================================================================
Sorting API
================================================================================
]]
    setSortEnabled = function(self, enabled)
        self.dt._sortEnabled = enabled
        return true
    end,

    -- Sort by column (colKey: column key, direction: "asc"/"desc")
    sortBy = function(self, colKey, direction)
        direction = direction or "asc"
        if direction ~= "asc" and direction ~= "desc" then
            direction = "asc"
        end

        if self.dt._sortColumn == colKey then
            -- Toggle direction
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

    -- Set a custom sort function
    -- fn(colKey, a, b, direction) returns true meaning a should come before b
    setSortFunction = function(self, fn)
        self.dt._sortFunction = fn
        return true
    end,

    -- Internal sort implementation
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
Appearance API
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

    -- Color settings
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

    -- Scrolling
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

    -- Scroll to a given row
    scrollToRow = function(self, rowIndex)
        rowIndex = math.max(1, math.min(self.dt._dataLength, rowIndex or 1))
        local rowH = self.dt._computedRowHeight
        local bodyH = self:_getBodyHeight()
        self.dt._scrollOffsetY = (rowIndex - 1) * rowH
        self:markDirty()
    end,

--[[
================================================================================
Internal: column width calculation (CSS-like)
================================================================================
]]
    -- Compute final width of all columns
    -- Supports: number(px), "auto", "Nfr", "N%"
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

        -- First pass: fixed widths and percentages
        for i, col in ipairs(cols) do
            if not col.visible then
                computed[i] = 0
            elseif type(col.width) == "number" then
                -- Fixed pixels
                computed[i] = math.max(col.minWidth, math.min(col.maxWidth, col.width))
                remainingWidth = remainingWidth - computed[i]
            elseif type(col.width) == "string" then
                local pct = col.width:match("^(%d+%.)?%d+%%$")
                if pct then
                    -- Percentage
                    computed[i] = totalWidth * tonumber(pct) / 100
                    computed[i] = math.max(col.minWidth, math.min(col.maxWidth, computed[i]))
                    remainingWidth = remainingWidth - computed[i]
                elseif col.width == "auto" then
                    autoColumns[#autoColumns + 1] = i
                else
                    -- fr units
                    local fr = tonumber(col.width:match("^([%d.]+)fr$")) or 1
                    totalFr = totalFr + fr
                    computed[i] = {_fr = fr}  -- Mark as fr column, to be allocated
                end
            else
                computed[i] = 100  -- fallback
                remainingWidth = remainingWidth - 100
            end
        end

        -- Second pass: auto columns (measure content width)
        for _, i in ipairs(autoColumns) do
            local col = cols[i]
            local maxW = col.minWidth

            -- Measure column title
            local titleW = dxGetTextWidth(col.title, 1, self.dt._headerFont or "default-bold", false) + col.padding * 2
            maxW = math.max(maxW, titleW)

            -- Sample data rows for measurement (at most 20 rows, performance optimization)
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

        -- Third pass: allocate fr columns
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

        -- Compute each column's X start position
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
Internal: row height calculation
================================================================================
]]
    _computeRowHeight = function(self)
        if self.dt._rowHeightMode == "auto" then
            -- Computed from font height + padding
            local fontH = dxGetFontHeight(self.dt.textSize[2] or 1, self.dt.font)
            local h = fontH + 8  -- 4px padding top and bottom
            h = math.max(self.dt._minRowHeight, math.min(self.dt._maxRowHeight, h))
            self.dt._computedRowHeight = math.floor(h)
        else
            self.dt._computedRowHeight = self.dt._rowHeightMode
        end
    end,

--[[
================================================================================
Internal: colspan/rowspan cache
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
Internal: compute body height and maximum scroll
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

        -- Render one extra row to prevent blank space
        firstRow = math.max(1, firstRow - 1)
        lastRow = math.min(self.dt._dataLength, lastRow + 1)

        return firstRow, lastRow
    end,

--[[
================================================================================
Internal: whether a cell is occupied by colspan/rowspan
================================================================================
]]
    _isCellCovered = function(self, rowIdx, colIdx)
        -- Check whether covered by an earlier rowspan
        for r = math.max(1, rowIdx - 10), rowIdx - 1 do
            local spans = self.dt._spans[r]
            if spans and spans[colIdx] then
                local rs = spans[colIdx].rowspan or 1
                if r + rs - 1 >= rowIdx then
                    return true
                end
            end
        end
        -- Check whether covered by an earlier colspan (same row)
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
Internal: get cell merged size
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
update() - compute column widths, row heights, select renderer
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        local cache = self.dt.cache
        local w = cache.size.w
        if w <= 0 then return end

        -- Compute column widths
        self:_computeColumnWidths(w)

        -- Compute row heights
        self:_computeRowHeight()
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

        local headerH = self.dt._headerVisible and self.dt._headerHeight or 0
        local bodyY = y + headerH
        local bodyH = h - headerH
        local rowH = self.dt._computedRowHeight
        if rowH <= 0 then return end

        local cols = self.dt._columns
        local colCount = #cols
        if colCount == 0 then return end

        -- ========== 1. Render background ==========
        dxDrawRectangle(x, y, w, h, self.dt.bgColor, self.dt.postGUI)

        -- ========== 2. Render header ==========
        if self.dt._headerVisible then
            self:_renderHeader(x, y, w, headerH)
        end

        -- ========== 3. Render body ==========
        if bodyH <= 0 then return end

        -- Set scissor/clip area
        -- MTA functions like dxDrawRectangle do not support clip themselves; simulate by computing visible rows
        local firstRow, lastRow = self:_getVisibleRowRange()
        local scrollY = self.dt._scrollOffsetY
        local mouseX = gInputState and gInputState.mousePos and gInputState.mousePos.x or 0
        local mouseY = gInputState and gInputState.mousePos and gInputState.mousePos.y or 0

        -- Update mouse hover state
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

        -- Iterate visible rows
        for ri = firstRow, lastRow do
            local rowData = self.dt._dataSource[ri]
            if rowData then
                local rowY = bodyY + (ri - 1) * rowH - scrollY
                -- Skip fully invisible rows
                if rowY + rowH >= bodyY and rowY <= bodyY + bodyH then
                    self:_renderRow(ri, rowData, x, rowY, w, rowH, hoverRow, hoverCol, bodyY, bodyH)
                end
            end
        end

        -- ========== 4. Render scrollbar ==========
        self:_renderScrollBar(x + w - self.dt._scrollBarThick, bodyY,
            self.dt._scrollBarThick, bodyH)

        -- ========== 5. Empty data message ==========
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
Internal: render header
================================================================================
]]
    _renderHeader = function(self, x, y, w, h)
        -- Background
        dxDrawRectangle(x, y, w, h, self.dt._headerBgColor, self.dt.postGUI)

        -- Column titles
        local cols = self.dt._columns
        for ci = 1, #cols do
            local col = cols[ci]
            if col.visible then
                local colX = x + (self.dt._colXPositions[ci] or 0)
                local colW = self.dt._computedWidths[ci] or 0

                -- Column separators
                if ci > 1 then
                    dxDrawRectangle(colX, y + 4, 1, h - 8,
                        tocolor(80, 80, 80, 200), self.dt.postGUI)
                end

                -- Sort icon
                local sortIcon = ""
                if self.dt._sortEnabled and self.dt._sortColumn == col.key then
                    sortIcon = self.dt._sortDirection == "asc" and " ▲" or " ▼"
                end

                local titleText = col.title .. sortIcon
                local textColor = col.textColor or self.dt._headerTextColor
                local font = col.font or self.dt._headerFont or "default-bold"

                -- Use headerRenderer or the default render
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

        -- Bottom separator
        dxDrawRectangle(x, y + h - 1, w, 1,
            tocolor(80, 80, 80, 255), self.dt.postGUI)
    end,

--[[
================================================================================
Internal: render one row
================================================================================
]]
    _renderRow = function(self, ri, rowData, x, y, w, h, hoverRow, hoverCol, bodyY, bodyH)
        local cols = self.dt._columns
        local isSelected = self.dt._selectedRows[ri] == true
        local isHovered = (ri == hoverRow)
        local isAlt = (ri % 2 == 0)

        -- Determine row background color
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

        -- Row background (use clip to stay within body) - simplified
        local clipY = math.max(y, bodyY)
        local clipH = math.min(y + h, bodyY + bodyH) - clipY
        if clipH > 0 then
            -- Render row background (clipped to visible area)
            dxDrawRectangle(x, clipY, w, clipH, rowBgColor, self.dt.postGUI)
        end

        -- Render each visible cell
        for ci = 1, #cols do
            local col = cols[ci]
            if col.visible and not self:_isCellCovered(ri, ci) then
                local cellX, cellY, cellW, cellH = self:_getCellRect(ri, ci, x, bodyY)

                -- Clip to visible area
                if cellY + cellH > bodyY and cellY < bodyY + bodyH then
                    -- Grid lines (optional)
                    if self.dt._gridLinesVisible then
                        dxDrawRectangle(cellX, cellY, cellW, 1,
                            self.dt._gridLineColor, self.dt.postGUI)
                        dxDrawRectangle(cellX, cellY, 1, cellH,
                            self.dt._gridLineColor, self.dt.postGUI)
                    end

                    -- Get cell data
                    local cellData = rowData[col.key]

                    -- Get renderer
                    local renderer = col.renderer
                    -- cell-level renderer override
                    if type(cellData) == "table" and cellData._renderer then
                        renderer = cellData._renderer
                    end
                    -- row-level renderer override
                    if rowData._renderer and rowData._renderer[col.key] then
                        renderer = rowData._renderer[col.key]
                    end

                    -- Prepare state table
                    local state = {
                        hovered = isHovered and (ci == hoverCol),
                        selected = isSelected,
                        focused = false,
                        rowIndex = ri,
                        colIndex = ci,
                        colDef = col,
                    }

                    -- Call the renderer
                    local renderFn = nil
                    if type(renderer) == "function" then
                        renderFn = renderer
                    elseif type(renderer) == "string" then
                        renderFn = self.dt._renderers[renderer]
                    end

                    if renderFn then
                        renderFn(self, cellData, cellX, cellY, cellW, cellH, ri, ci, state)
                    else
                        -- Default text render
                        BuiltinRenderers.text(self, cellData, cellX, cellY, cellW, cellH, ri, ci, state)
                    end
                end
            end
        end
    end,

--[[
================================================================================
Internal: render scrollbar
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

        -- Thumb height
        local thumbH = math.max(20, sbH * bodyH / totalRowsH)
        local thumbTravel = sbH - thumbH
        local scrollRatio = self.dt._scrollOffsetY / maxScroll
        local thumbY = sbY + thumbTravel * scrollRatio

        -- Track background
        dxDrawRectangle(sbX, sbY, sbW, sbH,
            tocolor(30, 30, 30, 200), self.dt.postGUI)

        -- Thumb
        local thumbColor = self.dt._scrollBarDragging
            and tocolor(140, 140, 140, 255)
            or tocolor(100, 100, 100, 255)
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
        local headerH = self.dt._headerVisible and self.dt._headerHeight or 0
        local bodyY = y + headerH
        local bodyH = h - headerH

        -- Check whether the scrollbar was clicked
        local sbX = x + w - self.dt._scrollBarThick
        if self.dt._scrollBarVisible and absX >= sbX and absX <= sbX + self.dt._scrollBarThick
            and absY >= bodyY and absY <= bodyY + bodyH then
            -- Start dragging the scrollbar
            self.dt._scrollBarDragging = true
            self.dt._scrollBarDragStartY = absY
            self.dt._scrollBarDragStartOffset = self.dt._scrollOffsetY
            return
        end

        -- Check whether the header was clicked (sort)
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
                            -- Fire column click event
                            self:triggerEvent("onDgsTableColumnClick", col.key, ci)
                            return
                        end
                    end
                end
            end
        end

        -- Check whether a body row was clicked
        if bodyH > 0 and absX >= x and absX <= x + w and absY >= bodyY and absY <= bodyY + bodyH then
            local rowH = self.dt._computedRowHeight
            local relY = absY - bodyY + self.dt._scrollOffsetY
            local clickedRow = math.floor(relY / rowH) + 1

            if clickedRow >= 1 and clickedRow <= self.dt._dataLength then
                self.dt._mouse.isDown = true

                -- Double-click detection
                local now = getTickCount()
                if clickedRow == self.dt._mouse.lastClickRow
                    and now - self.dt._mouse.lastClickTime < 400 then
                    self:triggerEvent("onDgsTableDoubleClick", clickedRow,
                        self.dt._dataSource[clickedRow])
                end
                self.dt._mouse.lastClickTime = now
                self.dt._mouse.lastClickRow = clickedRow

                -- Selection handling
                local mode = self.dt._selectionMode
                if mode == "multi-row" then
                    -- Ctrl+Click multi-select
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

    onMouseUp = function(self, button, absX, absY)
        if button == "left" and self.dt._scrollBarDragging then
            self.dt._scrollBarDragging = false
        end
        self.dt._mouse.isDown = false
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

    onMouseEnter = function(self)
        -- Can fire onDgsTableHover event
    end,

    onMouseLeave = function(self)
        self.dt._mouse.hoverRow = -1
        self.dt._mouse.hoverCol = -1
        self:markDirty()
    end,

--[[
================================================================================
Override isHit - let the whole table area receive mouse events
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
        self.dt._columns = {}
        self.dt._selectedRows = {}
        self.dt._spans = {}
        dgsElement2D.destroy(self)
    end,
}

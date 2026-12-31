--[[
================================================================================
DGS4 grid list
================================================================================

  local grid = dgsGridList(parent, x, y, width, height)
  grid:addColumn("Name", 0.6)                 width is a ratio by default; setColumnRelative(false) switches to pixels
  grid:addRow(nil, "Claude", "12")            the row number may be omitted; appended at the end
  grid:addRows(nil, { { "a", 1 }, { "b", 2 } })
  grid:setItemText(1, 2, "13")
  grid:setItemText(1, 1, { { text = "Hello" }, { image = tex, w = 16, h = 16 } })   cells can hold rich text and emoji too

Internal data:
  dt.columns[c] = { text, width, align, color, coded, scaleX, scaleY, font, source, x, w }
  dt.rows[r]    = { column 1 text, column 2 text, …, cells = { [c] = anything set individually }, id, bgColor, … }
Cells that only changed text do not allocate another table, so thousands of rows use little memory. Colors and fonts that were not set individually follow the grid's settings;
changing the grid's color later also changes existing rows.

Row numbers always mean "which data row". With a filter, dt.view is the list of visible row numbers, used when drawing and finding which row the mouse is on.
Selected rows follow the data: after sorting or inserting/deleting a row before it, the same row stays selected.

Scrolling, scrollbar, content offset are shared with scroll panes (dgsScrollPane). Only visible rows are drawn; half-visible rows are clipped by themselves,
no canvas needed; only elements attached inside cells that overflow the bounds use the shared clip canvas.
]]

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local type, tostring, tonumber = type, tostring, tonumber
local insert, remove = table.insert, table.remove

local items = dgsNeed("dgsListItems")
local plainText, outOfRange, colorArguments, splitColors = items.plainText, items.outOfRange, items.colorArguments, items.splitColors

-- Common grids have only plain text, whole-row selection and solid row backgrounds. Column positions are computed once per render,
-- Inside a row only height and color are computed; special cells and partial text still go through the same clipping/rich-text logic.
local function drawPlainRows(self, o, font, originX, originY, step, first, last, topRow, bottomRow)
    local dt = self.dt
    local L, T, R, B = o.L, o.T, o.R, o.B
    local columns, rows, view = dt.columns, dt.rows, dt.view
    local select, hovered, height = dt.rowSelect, dt.hoverRow, dt.rowHeight
    local offset, size = dt.rowTextPosOffset, dt.rowTextSize
    local ox, oy = offset[1], offset[2] or 0
    local sx, sy, rowFont = size[1], size[2] or size[1], dt.rowFont or dt.columnFont or font
    local textHeight = dgsFontHeight(rowFont, sy)
    local alpha, clip, post = o.alpha, dt.clip, o.postGUI
    local textColors = {}
    local geometry = {}
    for c = first, last do
        local column = columns[c]
        local x = originX + column.x
        local l, r = floor(x + dt.defaultColumnOffset) + ox, floor(x + column.w) + ox
        geometry[c] = { l, r, column.align, l >= L and r <= R }
    end
    local bgX = max(L, originX + columns[first].x + (first == 1 and dt.bgOffset or 0))
    local bgW = min(R, originX + columns[last].x + columns[last].w) - bgX

    for place = topRow, bottomRow do
        local r = view and view[place] or place
        local row, y = rows[r], originY + (place - 1) * step
        if row.cells or row.section or row.bgImage then
            self:drawRow(o, font, r, place, originX, y, first, last)
        else
            local picked = select[r]
            local state = picked and picked[1] and 3 or hovered == r and 2 or 1
            local bg = dgsPickState(row.bgColor or dt.rowColor, state)
            if bg and bgW > 0 then
                local t, b = max(T, y), min(B, y + height)
                if b > t then dgsDrawFill(nil, bgX, t, bgW, b - t, applyColorAlpha(bg, alpha), post) end
            end
            local y1, y2 = floor(y) + oy, floor(y + height) + oy
            local spare = y2 - y1 - textHeight
            local full = y1 >= T and y2 <= B and (spare >= 0 or not clip)
            local textY = y1 + floor(spare * 0.5)
            local color = textColors[state]
            for c = first, last do
                local text, g = row[c], geometry[c]
                if text ~= "" then
                    if full and g[4] and type(text) == "string" then
                        if not color then
                            color = applyColorAlpha(dgsPickState(dt.rowTextColor, state), alpha)
                            textColors[state] = color
                        end
                        dgsDrawPlainText(text, g[1], textY, g[2], y2, color, sx, sy, rowFont, g[3], "top", clip, post)
                    else
                        o.color, o.font, o.sx, o.sy = dgsPickState(dt.rowTextColor, state), rowFont, sx, sy
                        o.align, o.coded = g[3], false
                        items.drawText(dt, text, g[1], y1, g[2], y2, o)
                    end
                end
            end
        end
    end
end

dgsNeed("dgsScrollPane")
class "dgsGridList" { extends = { dgsScrollPane },
    dgsGridList = function(self, parent, x, y, w, h)
        local style = self:initScrollArea("dgs-gridlist", "gridlist")
        local dt = self.dt
        local owner = dt.styleOwner
        dt.columns, dt.rows, dt.view = {}, {}, false
        dt.bgColor = style.bgColor
        dt.bgImage = dgsCreateTextureFromStyle(nil, owner, style.bgImage) or false
        dt.bgOffset = style.bgOffset or 0
        dt.columnColor, dt.columnTextColor = style.columnColor, style.columnTextColor
        dt.columnImage = dgsCreateTextureFromStyle(nil, owner, style.columnImage) or false
        dt.columnHeight, dt.columnOffset = style.columnHeight, style.columnOffset or 0
        dt.columnTextSize = { style.columnTextSize[1], style.columnTextSize[2] }
        dt.columnTextPosOffset, dt.columnRelative = { 0, 0 }, true
        dt.rowColor = { style.rowColor[1], style.rowColor[2], style.rowColor[3] }
        dt.rowImage = dgsStyleImages(style, owner, "rowImage")
        dt.rowHeight, dt.leading = style.rowHeight, 0
        dt.rowTextColor = style.rowTextColor
        dt.rowTextSize = { style.rowTextSize[1], style.rowTextSize[2] }
        dt.rowTextPosOffset, dt.itemPadding = { 0, 0 }, { 0, 0 }
        dt.sectionColumnOffset, dt.defaultColumnOffset = style.sectionColumnOffset or 0, style.defaultColumnOffset or 0
        dt.clip, dt.colorCoded = true, false
        dt.scrollBarCoverColumn, dt.rowShowUnclippedOnly = true, false
        dt.sortEnabled, dt.autoSort = true, true
        dt.defaultSortFunctions, dt.defaultSortIcons = { "greaterLower", "greaterUpper" }, { "▲", "▼" }
        dt.filterLogic = "or"
        dt.selectionMode, dt.multiSelection, dt.enableNavigation = 1, false, true
        dt.rowSelect, dt.itemClick = {}, {}
        dt.hoverRow, dt.hoverColumn, dt.selectedColumn = -1, -1, -1
        dt.parsed = {}
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 200, h or 200)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        return self
    end,

    -- Rows, columns or text changed: recompute on the next layout
    refresh = function(self, structure)
        local dt = self.dt
        if structure then
            dt.placesStale = true
            if dt.filter then dt.viewStale = true end
            if dt.autoSort and dt.sortColumn then dt.sortPending = true end
        end
        self:markDirty()
    end,

    -- ==================== Argument checks ====================

    checkRow = function(self, r)
        local rows = self.dt.rows
        r = tonumber(r)
        if not r or r < 1 or r > #rows then outOfRange("Row", r, #rows) end
        r = floor(r)
        return rows[r], r
    end,

    checkColumn = function(self, c)
        local columns = self.dt.columns
        c = tonumber(c)
        if not c or c < 1 or c > #columns then outOfRange("Column", c, #columns) end
        c = floor(c)
        return columns[c], c
    end,

    -- Things set individually for this cell; create if absent
    cellOf = function(self, r, c, create)
        local row = self:checkRow(r)
        local _, column = self:checkColumn(c)
        local cells = row.cells
        if not cells then
            if not create then return nil, row, column end
            cells = {}
            row.cells = cells
        end
        local cell = cells[column]
        if not cell and create then cell = {}; cells[column] = cell end
        return cell, row, column
    end,

    -- Set the same value for one cell, a whole row (c = -1), a whole column (r = -1), or all
    setCells = function(self, r, c, key, value)
        local dt = self.dt
        local rowCount, columnCount = #dt.rows, #dt.columns
        if rowCount == 0 or columnCount == 0 then return false end
        local r1, r2, c1, c2, _ = 1, rowCount, 1, columnCount
        if r ~= -1 then _, r1 = self:checkRow(r); r2 = r1 end
        if c ~= -1 then _, c1 = self:checkColumn(c); c2 = c1 end
        for i = r1, r2 do
            local row = dt.rows[i]
            local cells = row.cells
            if not cells and value ~= nil then cells = {}; row.cells = cells end
            if cells then
                for j = c1, c2 do
                    local cell = cells[j]
                    if not cell and value ~= nil then cell = {}; cells[j] = cell end
                    if cell then cell[key] = value end
                end
            end
        end
        self:markPaint()
        return true
    end,

    getCell = function(self, r, c, key)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return nil end
        local cell, row, column = self:cellOf(r, c)
        return cell and cell[key], row, column
    end,

    readText = items.readText,

    -- ==================== Columns ====================

    addColumn = function(self, name, width, c, align)
        if type(width) ~= "number" then error(dgsGenAsrt(width, "dgsGridListAddColumn", 3, "number"), 2) end
        local dt = self.dt
        local count = #dt.columns
        c = max(1, min(count + 1, floor(tonumber(c) or count + 1)))
        local text, source = self:readText(name)
        insert(dt.columns, c, { text = text, source = source, width = width, align = HorizontalAlign[align] or "left" })
        for i = 1, #dt.rows do self:shiftCells(dt.rows[i], c, count, true) end
        self:refresh(true)
        return c
    end,

    removeColumn = function(self, c)
        local dt = self.dt
        local count = #dt.columns
        if count == 0 then return false end
        local _
        _, c = self:checkColumn(c)
        remove(dt.columns, c)
        for i = 1, #dt.rows do self:shiftCells(dt.rows[i], c, count, false) end
        if dt.selectionMode ~= 1 then
            for _, picked in pairs(dt.rowSelect) do
                picked[c] = nil
                for i = c + 1, count do picked[i - 1], picked[i] = picked[i], nil end
            end
        end
        if dt.sortColumn == c then dt.sortColumn = nil elseif dt.sortColumn and dt.sortColumn > c then dt.sortColumn = dt.sortColumn - 1 end
        self:refresh(true)
        return true
    end,

    -- Insert or remove one cell at column c; later cells shift
    shiftCells = function(self, row, c, count, adding)
        if adding then insert(row, c, "") else remove(row, c) end
        local cells = row.cells
        if not cells then return end
        if adding then
            for i = count, c, -1 do cells[i + 1] = cells[i] end
            cells[c] = nil
        else
            for i = c, count do cells[i] = cells[i + 1] end
        end
    end,

    clearColumn = function(self, keepSelected, keepScroll)
        local dt = self.dt
        if not keepSelected then self:setSelectedItem(-1) end
        dt.columns, dt.sortColumn = {}, nil
        for i = 1, #dt.rows do
            local row = dt.rows[i]
            for c = #row, 1, -1 do row[c] = nil end
            row.cells = nil
        end
        if not keepScroll then self:resetScrollBarPosition(true, false) end
        self:refresh(true)
        return true
    end,

    getColumnCount = function(self) return #self.dt.columns end,

    setColumnTitle = function(self, c, name)
        if #self.dt.columns == 0 then return false end
        local column = self:checkColumn(c)
        column.text, column.source = self:readText(name)
        self:markPaint()
        return true
    end,
    getColumnTitle = function(self, c)
        if #self.dt.columns == 0 then return false end
        return self:checkColumn(c).text
    end,

    setColumnFont = function(self, c, font, affectRow)
        if #self.dt.columns == 0 then return false end
        local column, index = self:checkColumn(c)
        column.fontSource = type(font) == "table" and font or nil
        if column.fontSource then font = dgsGetTranslationFont(self, font, sourceResource) end
        column.font = font
        if affectRow and #self.dt.rows > 0 then self:setCells(-1, index, "font", font) end
        self:markPaint()
        return true
    end,
    getColumnFont = function(self, c)
        if #self.dt.columns == 0 then return false end
        return self:checkColumn(c).font
    end,

    setColumnAlignment = function(self, c, align, affectRow)
        if #self.dt.columns == 0 then return false end
        local column, index = self:checkColumn(c)
        column.align = HorizontalAlign[align] or "left"
        if affectRow and #self.dt.rows > 0 then self:setCells(-1, index, "align", nil) end
        self:markPaint()
        return true
    end,
    getColumnAlignment = function(self, c)
        if #self.dt.columns == 0 then return false end
        return self:checkColumn(c).align
    end,

    setColumnTextSize = function(self, c, sx, sy)
        if #self.dt.columns == 0 then return false end
        local column = self:checkColumn(c)
        column.scaleX, column.scaleY = sx, sy or sx
        self:markPaint()
        return true
    end,
    getColumnTextSize = function(self, c)
        if #self.dt.columns == 0 then return false end
        local column, size = self:checkColumn(c), self.dt.columnTextSize
        return column.scaleX or size[1], column.scaleY or size[2] or size[1]
    end,

    setColumnTextColor = function(self, c, r, g, b, a)
        if #self.dt.columns == 0 then return false end
        self:checkColumn(c).color = g and tocolor(r, g, b, a or 255) or r
        self:markPaint()
        return true
    end,
    getColumnTextColor = function(self, c, whole)
        if #self.dt.columns == 0 then return false end
        local color = self:checkColumn(c).color or self.dt.columnTextColor
        if whole then return color end
        return fromcolor(color)
    end,

    -- ==================== Column widths ====================

    -- When column width is a ratio, how many pixels 1 equals (the old version always converted by "leaving room for the scrollbar")
    columnUnit = function(self) return max(1, self:getPixelSize() - self.dt.scrollBarThick) end,

    setColumnWidth = function(self, c, width, relative)
        local dt = self.dt
        if #dt.columns == 0 then return false end
        local column = self:checkColumn(c)
        if relative ~= nil and (relative and true or false) ~= dt.columnRelative then
            width = relative and width * self:columnUnit() or width / self:columnUnit()
        end
        column.width = width
        self:refresh()
        dt.placesStale = true
        return true
    end,

    getColumnWidth = function(self, c, relative)
        local dt = self.dt
        if #dt.columns == 0 then return false end
        local width = self:checkColumn(c).width
        if dt.columnRelative == (relative and true or false) then return width end
        return relative and width / self:columnUnit() or width * self:columnUnit()
    end,

    -- Total width of columns 1 through c
    -- fastFind is the old switch to use the widthSum cache; DGS4 sums directly and accepts the argument with the same result
    getColumnAllWidth = function(self, c, relative, fastFind)
        local dt = self.dt
        if #dt.columns == 0 then return 0 end
        local _
        _, c = self:checkColumn(c or #dt.columns)
        local sum = 0
        for i = 1, c do sum = sum + dt.columns[i].width end
        if dt.columnRelative == (relative and true or false) then return sum end
        return relative and sum / self:columnUnit() or sum * self:columnUnit()
    end,

    -- With transform true, convert existing column widths so they look unchanged
    setColumnRelative = function(self, relative, transform)
        local dt = self.dt
        relative = relative and true or false
        if transform and relative ~= dt.columnRelative then
            local unit = self:columnUnit()
            for i = 1, #dt.columns do
                local column = dt.columns[i]
                column.width = relative and column.width / unit or column.width * unit
            end
        end
        dt.columnRelative = relative
        self:refresh()
        dt.placesStale = true
        return true
    end,

    -- Size columns by header (or by each row's content)
    autoSizeColumn = function(self, c, extra, relative, byItem)
        local dt = self.dt
        if #dt.columns == 0 then return false end
        local column, index = self:checkColumn(c)
        local font = dgsGetElementFont(self)
        local width = 0
        if byItem then
            local size = dt.rowTextSize
            for i = 1, #dt.rows do
                local row = dt.rows[i]
                local cell = row.cells and row.cells[index]
                local coded = cell and cell.coded
                if coded == nil then coded = dt.colorCoded end
                width = max(width, dxGetTextWidth(plainText(row[index]), cell and cell.scaleX or size[1], self:itemFont(row, cell, font), coded))
            end
            extra = relative and (extra or 0) * self:columnUnit() or extra or 0
        else
            local coded = column.coded
            if coded == nil then coded = dt.colorCoded end
            width = dxGetTextWidth(plainText(column.text), column.scaleX or dt.columnTextSize[1], column.font or dt.columnFont or font, coded)
            extra = relative and (extra or 0) * width or extra or 0
        end
        return self:setColumnWidth(index, width + extra, false)
    end,

    -- ==================== Rows ====================

    makeRow = function(self, ...)
        local row = {}
        for c = 1, #self.dt.columns do
            local text, source = self:readText((select(c, ...)))
            row[c] = text
            if source then
                row.cells = row.cells or {}
                row.cells[c] = { source = source }
            end
        end
        return row
    end,

    -- Row numbers from row r onward are shifted by by (so selected rows follow after insert/delete)
    shiftSelection = function(self, r, by)
        local dt = self.dt
        if dt.selectionMode == 2 or next(dt.rowSelect) == nil then return end
        local moved = {}
        for index, picked in pairs(dt.rowSelect) do
            if index < r then moved[index] = picked elseif index + by >= r then moved[index + by] = picked end
        end
        dt.rowSelect = moved
        for _, key in ipairs({ "itemClick", "lastSelected" }) do
            local item = dt[key]
            if item and item[1] and item[1] >= r then item[1] = max(1, item[1] + by) end
        end
    end,

    addRow = function(self, r, ...)
        local dt = self.dt
        if #dt.columns == 0 then error("[DGS] dgsGridListAddRow: no columns in the grid list", 2) end
        local count = #dt.rows
        r = max(1, min(count + 1, floor(tonumber(r) or count + 1)))
        insert(dt.rows, r, self:makeRow(...))
        if r <= count then self:shiftSelection(r, 1) end
        self:refresh(true)
        return r
    end,

    insertRowAfter = function(self, r, ...) return self:addRow((tonumber(r) or #self.dt.rows) + 1, ...) end,

    -- Append after row r. When raw is true each row is in the old row structure
    addRows = function(self, r, list, raw)
        local dt = self.dt
        if #dt.columns == 0 then error("[DGS] dgsGridListAddRows: no columns in the grid list", 2) end
        local rows, count, added = dt.rows, #dt.rows, #list
        r = max(0, min(count, floor(tonumber(r) or count)))
        for i = count, r + 1, -1 do rows[i + added] = rows[i] end       -- Move in one go; do not insert row by row
        local columns = #dt.columns
        for i = 1, added do rows[r + i] = raw and self:fromRaw(list[i]) or self:makeRow(unpack(list[i], 1, columns)) end
        if r < count then self:shiftSelection(r + 1, added) end
        self:refresh(true)
        return true
    end,

    removeRow = function(self, r)
        local dt = self.dt
        if #dt.rows == 0 then return false end
        local row, index = self:checkRow(r)
        if dt.selectionMode ~= 2 and dt.rowSelect[index] then
            dt.rowSelect[index] = nil
            dgsTriggerEvent("onDgsGridListSelect", self, index, 1)
            if not dt.valid or dt.rows[index] ~= row then return true end
        end
        remove(dt.rows, index)
        self:shiftSelection(index, -1)
        self:refresh(true)
        return true
    end,

    clearRow = function(self, keepSelected, keepScroll)
        local dt = self.dt
        if not keepSelected then self:setSelectedItem(-1) end
        dt.rows, dt.view, dt.parsed = {}, false, {}
        if not keepScroll then self:resetScrollBarPosition(false, true) end
        self:refresh(true)
        return true
    end,

    clear = function(self, rows, columns)
        if rows ~= false then self:clearRow() end
        if columns then self:clearColumn() end
        return true
    end,

    getRowCount = function(self) return #self.dt.rows end,

    setRowID = function(self, r, id)
        if #self.dt.rows == 0 then return false end
        self:checkRow(r).id = id
        return true
    end,
    getRowID = function(self, r)
        if #self.dt.rows == 0 then return false end
        return self:checkRow(r).id
    end,
    -- When several rows share the same number/id, skip means skip that many earlier ones
    findRowByID = function(self, id, skip)
        local rows = self.dt.rows
        skip = skip or 0
        for i = 1, #rows do
            if rows[i].id == id then
                if skip == 0 then return i end
                skip = skip - 1
            end
        end
        return false
    end,

    setRowSelectable = function(self, r, state)
        if #self.dt.rows == 0 then return false end
        self:checkRow(r).fixed = not state or nil
        return true
    end,
    getRowSelectable = function(self, r)
        if #self.dt.rows == 0 then return false end
        return not self:checkRow(r).fixed
    end,
    setRowHoverable = function(self, r, state)
        if #self.dt.rows == 0 then return false end
        self:checkRow(r).dull = not state or nil
        return true
    end,
    getRowHoverable = function(self, r)
        if #self.dt.rows == 0 then return false end
        return not self:checkRow(r).dull
    end,

    setRowBackGroundColor = function(self, r, normal, hover, click)
        if #self.dt.rows == 0 then return false end
        normal = normal or 0xFFFFFFFF
        self:checkRow(r).bgColor = { normal, hover or normal, click or normal }
        self:markPaint()
        return true
    end,
    getRowBackGroundColor = function(self, r)
        if #self.dt.rows == 0 then return false end
        return splitColors(self:checkRow(r).bgColor or self.dt.rowColor, true)
    end,
    setRowBackGroundImage = function(self, r, normal, hover, click)
        if #self.dt.rows == 0 then return false end
        self:checkRow(r).bgImage = { normal or false, hover or normal or false, click or normal or false }
        self:markPaint()
        return true
    end,
    getRowBackGroundImage = function(self, r)
        if #self.dt.rows == 0 then return false end
        return splitColors(self:checkRow(r).bgImage or self.dt.rowImage or {}, true)
    end,

    -- Section header row: uses sectionFont, shifted left by sectionColumnOffset, not selectable by default
    setRowAsSection = function(self, r, enabled, canSelect)
        if #self.dt.rows == 0 then return false end
        local row = self:checkRow(r)
        row.section = enabled and true or nil
        row.dull = enabled and not canSelect or nil
        row.fixed = row.dull
        if row.cells then for _, cell in pairs(row.cells) do cell.section = nil end end
        self:markPaint()
        return true
    end,

    -- ==================== Cells ====================

    setItemText = function(self, r, c, text, isSection)
        local dt = self.dt
        if #dt.rows == 0 or #dt.columns == 0 then return false end
        local cell, row, column = self:cellOf(r, c)
        local shown, source = self:readText(text)
        if source then
            cell = self:cellOf(r, c, true)
            cell.source = source
        elseif cell then
            cell.source = nil
        end
        local changed = row[column] ~= shown
        row[column] = shown
        if isSection then self:setRowAsSection(r, true) end
        if not changed then return true end
        if dt.filter or dt.autoSort and dt.sortColumn == column then self:refresh(true) else self:markPaint() end
        return true
    end,
    getItemText = function(self, r, c)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local _, row, column = self:cellOf(r, c)
        return row[column]
    end,

    -- setItemData(r, c, data) or setItemData(r, c, key, data)
    setItemData = function(self, r, c, data, ...)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local cell = self:cellOf(r, c, true)
        if select("#", ...) == 0 then
            cell.data = data
        else
            cell.keyed = cell.keyed or {}
            cell.keyed[data] = (...)
        end
        return true
    end,
    getItemData = function(self, r, c, key)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local cell = self:cellOf(r, c)
        if key == nil then return cell and cell.data end
        local value = cell and cell.keyed and cell.keyed[key]
        if value == nil then return false end
        return value
    end,

    setItemFont = function(self, r, c, font)
        if type(font) == "table" then
            self:setCells(r, c, "fontSource", font)
            font = dgsGetTranslationFont(self, font, sourceResource)
        end
        return self:setCells(r, c, "font", font)
    end,
    getItemFont = function(self, r, c) return (self:getCell(r, c, "font")) end,

    setItemTextSize = function(self, r, c, sx, sy)
        return self:setCells(r, c, "scaleX", sx) and self:setCells(r, c, "scaleY", sy or sx)
    end,
    getItemTextSize = function(self, r, c)
        local size = self.dt.rowTextSize
        return self:getCell(r, c, "scaleX") or size[1], self:getCell(r, c, "scaleY") or size[2] or size[1]
    end,

    setItemAlignment = function(self, r, c, align) return self:setCells(r, c, "align", HorizontalAlign[align]) end,
    getItemAlignment = function(self, r, c)
        local align, row, column = self:getCell(r, c, "align")
        return align or row and self.dt.columns[column].align or false
    end,

    setItemSelectable = function(self, r, c, state) return self:setCells(r, c, "selectable", state) end,
    getItemSelectable = function(self, r, c)
        local state, row = self:getCell(r, c, "selectable")
        if state == nil then return row and not row.fixed or false end
        return state
    end,
    setItemHoverable = function(self, r, c, state) return self:setCells(r, c, "hoverable", state) end,
    getItemHoverable = function(self, r, c)
        local state, row = self:getCell(r, c, "hoverable")
        if state == nil then return row and not row.dull or false end
        return state
    end,

    setItemColor = function(self, r, c, ...) return self:setCells(r, c, "color", colorArguments(...)) end,
    getItemColor = function(self, r, c, whole)
        local colors, row = self:getCell(r, c, "color")
        if not row then return false end
        return splitColors(colors or self.dt.rowTextColor, whole)
    end,
    setItemBackGroundColor = function(self, r, c, ...) return self:setCells(r, c, "bgColor", colorArguments(...)) end,
    getItemBackGroundColor = function(self, r, c, whole)
        local colors, row = self:getCell(r, c, "bgColor")
        if not row then return false end
        return splitColors(colors or row.bgColor or self.dt.rowColor, whole)
    end,
    setItemBackGroundImage = function(self, r, c, normal, hover, click)
        return self:setCells(r, c, "bgImage", { normal or false, hover or normal or false, click or normal or false })
    end,
    getItemBackGroundImage = function(self, r, c)
        local images, row = self:getCell(r, c, "bgImage")
        if not row then return false end
        return splitColors(images or row.bgImage or self.dt.rowImage or {}, true)
    end,
    -- Alternating background colors by row/column: template[row][column] = { normal, hover, selected }, for zebra striping
    setItemBackGroundColorTemplate = function(self, template, applyToAll)
        self.dt.itemColorTemplate = template or nil
        if applyToAll then self:setCells(-1, -1, "bgColor", nil) end
        self:markPaint()
        return true
    end,

    setItemTextOffset = function(self, r, c, x, y, relative)
        return self:setCells(r, c, "offset", x and { x, y or 0, relative } or nil)
    end,
    getItemTextOffset = function(self, r, c)
        local offset = self:getCell(r, c, "offset")
        if not offset then return 0, 0, false end
        return offset[1], offset[2], offset[3]
    end,

    setItemImage = function(self, r, c, image, color, x, y, w, h, relative)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local cell = self:cellOf(r, c, true)
        cell.image = items.mergeImage(cell.image, image, color, x, y, w, h, relative, self:getColumnWidth(c, false), self.dt.rowHeight)
        self:markPaint()
        return true
    end,
    getItemImage = function(self, r, c)
        local image = self:getCell(r, c, "image")
        if image then return unpack(image, 1, 7) end
    end,
    removeItemImage = function(self, r, c)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        return self:setCells(r, c, "image", nil)
    end,

    setItemAsSection = function(self, r, c, enabled, canSelect)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local cell = self:cellOf(r, c, true)
        cell.section = enabled and true or nil
        if enabled and not canSelect then cell.hoverable, cell.selectable = false, false
        else cell.hoverable, cell.selectable = nil, nil end
        self:markPaint()
        return true
    end,

    -- ==================== Sorting and filtering ====================

    -- A method name (see SORTS in listItems.lua), a function, or a piece of Lua code. The function receives (row, row); a row is in the old structure: row[column][1] is text
    setSortFunction = function(self, method)
        items.setSortMethod(self, method, "dgsGridListSetSortFunction")
        self:refresh(true)
        return true
    end,
    getSortFunction = function(self) return self.dt.sortName or self.dt.sortCustom end,

    setSortColumn = function(self, c)
        -- The old version allows setting the sort column before adding columns; sort() checks whether the column exists when actually sorting
        self.dt.sortColumn = c or nil
        self:refresh(true)
        return true
    end,
    getSortColumn = function(self) return self.dt.sortColumn end,

    sort = function(self, c)
        local dt = self.dt
        dt.sortPending = false
        c = tonumber(c) or dt.sortColumn
        local rows = dt.rows
        if not c or not dt.columns[c] or #rows < 2 then return c and true or false end
        local now = items.sort(self, rows, function(row) return plainText(row[c]) or "" end, function(row) return self:toRaw(row) end)
        if not now then return false end
        if dt.selectionMode ~= 2 then
            local moved = {}
            for old, picked in pairs(dt.rowSelect) do moved[now[old] or old] = picked end
            dt.rowSelect = moved
        end
        for _, item in pairs({ dt.itemClick, dt.lastSelected }) do item[1] = now[item[1]] or item[1] end
        dt.placesStale = true
        if dt.filter then dt.viewStale = true end
        self:markPaint()
        return true
    end,

    --[[
    Show only rows matching the condition:
      { [column] = "text" }     a column contains this text (utf8.find syntax); columns not written inherit the previous column's condition; false means ignore this column
      function or Lua code      receives (text of this row's columns, row number); returns true to show
      nil                       show all
    When filterLogic is "or" (default), one matching column is enough; with "and", every column must match.
    ]]
    setFilter = function(self, filter)
        if type(filter) == "string" then
            local fn, problem = loadstring(filter)
            if not fn then error("[DGS] dgsGridListSetFilter: " .. problem, 2) end
            filter = fn
        end
        self.dt.filter = filter or nil
        self.dt.viewStale = true
        self:refresh(true)
        return true
    end,
    getFilter = function(self) return self.dt.filter end,

    buildView = function(self)
        local dt = self.dt
        dt.viewStale = false
        dt.placesStale = true
        local filter = dt.filter
        if not filter then dt.view = false return end
        local view, rows, count = {}, dt.rows, #dt.columns
        local every = dt.filterLogic == "and"
        for r = 1, #rows do
            local row, shown = rows[r], every
            if type(filter) == "function" then
                local ok, result = pcall(filter, row, r)
                shown = not ok or result
                if not ok then outputDebugString("[DGS] filter: " .. tostring(result), 2) end
            else
                local wanted
                for c = 1, count do
                    if filter[c] ~= false then
                        wanted = filter[c] or wanted
                        local hit = wanted and utf8.find(plainText(row[c]), wanted) and true or false
                        if every then shown = shown and hit else shown = shown or hit end
                    end
                end
            end
            if shown then view[#view + 1] = r end
        end
        dt.view = view
    end,

    -- The visible i-th row is which data row; row r is which visible position
    rowAt = function(self, i)
        local view = self.dt.view
        if view then return view[i] end
        return self.dt.rows[i] and i or nil
    end,
    placeOf = function(self, r)
        local view = self.dt.view
        if not view then return r end
        for i = 1, #view do if view[i] == r then return i end end
    end,
    -- If sorting/filtering has not run yet, do it now
    ensureView = function(self)
        if self.dt.sortPending then self:sort() end
        if self.dt.viewStale then self:buildView() end
    end,

    -- ==================== Selection ====================

    --[[
    dt.rowSelect format is the same as the old version:
      1 select whole rows   { [row] = { [1] = true } }
      2 select whole columns   { [1] = { [column] = true } }
      3 select cells   { [row] = { [column] = true } }
    ]]
    setSelectionMode = function(self, mode)
        if mode ~= 1 and mode ~= 2 and mode ~= 3 then return false end
        self.dt.selectionMode = mode
        self.dt.rowSelect = {}
        self:markPaint()
        return true
    end,

    mark = function(self, r, c, state)
        local dt = self.dt
        local mode, select = dt.selectionMode, dt.rowSelect
        if mode == 1 then c = 1 elseif mode == 2 then r = 1 end
        local picked = select[r]
        if state then
            if not picked then picked = {}; select[r] = picked end
            picked[c] = true
        elseif picked then
            picked[c] = nil
            if next(picked) == nil then select[r] = nil end
        end
        self:markPaint()
    end,

    itemIsSelected = function(self, r, c)
        local mode = self.dt.selectionMode
        if mode == 1 then c = 1 elseif mode == 2 then r = 1 end
        local picked = self.dt.rowSelect[r]
        return picked and picked[c or 1] and true or false
    end,

    -- Add or remove one from the selection
    selectItem = function(self, r, c, state)
        local dt = self.dt
        if #dt.rows == 0 or #dt.columns == 0 then return false end
        local _
        _, r = self:checkRow(r)
        _, c = self:checkColumn(c or 1)
        if not dt.multiSelection then dt.rowSelect = {} end
        self:mark(r, c, state)
        dgsTriggerEvent("onDgsGridListSelect", self, r, c)
        return true
    end,

    -- Select only this one; r = -1 deselects
    setSelectedItem = function(self, r, c, scrollTo)
        local dt = self.dt
        r, c = r or -1, c or -1
        if #dt.rows == 0 or #dt.columns == 0 then
            dt.rowSelect = {}
            return false
        end
        local _
        if r ~= -1 then _, r = self:checkRow(r) end
        if c ~= -1 then _, c = self:checkColumn(c) end
        local old = dt.rowSelect
        local oldRow, oldColumn = self:getSelectedItem()
        dt.rowSelect = {}
        if dt.selectionMode == 3 and r ~= -1 and c == -1 then c = oldColumn ~= -1 and oldColumn or 1 end
        if (r ~= -1 or dt.selectionMode == 2) and (c ~= -1 or dt.selectionMode == 1) then self:mark(r, c, true) end
        dt.itemClick = { r, c }
        local last = dt.lastSelected or {}
        dt.lastSelected = { r ~= -1 and r or last[1] or 0, c ~= -1 and c or last[2] or 1 }
        self:markPaint()
        -- As in DGS 3. multiSelection: (row, column, old selection { [row] = { [column] = true } });
        -- otherwise (row, column, old row, old columns { [column] = true }), both -1 when nothing was selected
        if dt.multiSelection then dgsTriggerEvent("onDgsGridListSelect", self, r, c, old)
        else dgsTriggerEvent("onDgsGridListSelect", self, r, c, oldRow, old[oldRow] or -1) end
        if scrollTo and dt.valid then self:scrollTo(r, c) end
        return true
    end,

    -- When raw is true, return the visible row number, not converted to a data row
    getSelectedItem = function(self, raw)
        local r, picked = next(self.dt.rowSelect)
        if not r then return -1, -1 end
        if raw then r = self:placeOf(r) or -1 end
        return r, next(picked) or -1
    end,

    clearSelectedItem = function(self)
        self.dt.rowSelect = {}
        self:markPaint()
        return true
    end,

    -- { { row = , column = }, … }; when raw is true, return the dt.rowSelect format
    getSelectedItems = function(self, raw)
        local dt = self.dt
        if raw then return dt.rowSelect end
        local out, mode, columns = {}, dt.selectionMode, #dt.columns
        if mode == 2 then
            for c in pairs(dt.rowSelect[1] or {}) do
                for r = 1, #dt.rows do out[#out + 1] = { row = r, column = c } end
            end
            return out
        end
        local order = {}
        for r in pairs(dt.rowSelect) do order[#order + 1] = r end
        table.sort(order)
        for i = 1, #order do
            local r = order[i]
            for c = 1, columns do
                if mode == 1 or dt.rowSelect[r][c] then out[#out + 1] = { row = r, column = c } end
            end
        end
        return out
    end,

    setSelectedItems = function(self, items)
        local dt = self.dt
        dt.rowSelect = {}
        for key, item in pairs(items) do
            if item.row then
                self:mark(item.row, item.column or 1, true)
            else
                for c, state in pairs(item) do self:mark(key, c, state) end
            end
        end
        self:markPaint()
        dgsTriggerEvent("onDgsGridListSelect", self, items)
        return true
    end,

    getSelectedCount = function(self, r, c)
        r, c = r or -1, c or -1
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local count, items = 0, self:getSelectedItems()
        for i = 1, #items do
            if (r == -1 or items[i].row == r) and (c == -1 or items[i].column == c) then count = count + 1 end
        end
        return count
    end,

    -- Row and column under the mouse; -1 if none
    getPreselectedItem = function(self, raw)
        local r = self.dt.hoverRow
        if raw and r ~= -1 then r = self:placeOf(r) or -1 end
        return r, self.dt.hoverColumn
    end,
    -- Which column's header the mouse is over
    getEnterColumn = function(self) return self.dt.selectedColumn end,

    canSelect = function(self, r, c)
        local row = self.dt.rows[r]
        if not row or row.fixed then return false end
        local cell = self.dt.selectionMode == 3 and row.cells and row.cells[c]
        return not cell or cell.selectable ~= false
    end,

    -- ==================== Layout ====================

    -- Its own child elements do not scroll or clip; only those attached to cells follow
    onChildAdded = function(self, child)
        child.dt.outsideClip, child.dt.ignoreContentOffset = true, true
    end,
    onChildRemoved = function(self, child)
        local dt = child.dt
        if dt.cell then self.dt.attachedCount = self.dt.attachedCount - 1 end
        dt.outsideClip, dt.ignoreContentOffset, dt.slot, dt.cell = nil, nil, nil, nil
        self:markDirty()
    end,

    -- Put an element into a cell: position starts at the cell's top-left
    attachElement = function(self, child, r, c)
        if #self.dt.rows == 0 or #self.dt.columns == 0 then return false end
        local row = self:checkRow(r)
        local column = self:checkColumn(c)
        child:setParent(self)               -- If it was already inside, place it again; the old cell is cleared
        child.dt.cell, child.dt.slot = { row, column }, { 0, 0 }
        child.dt.outsideClip, child.dt.ignoreContentOffset = nil, nil
        self.dt.attachedCount = (self.dt.attachedCount or 0) + 1
        self.dt.placesStale = true
        self:markDirty()
        return true
    end,
    getAttachedCell = function(self, child)
        local cell = child.dt.cell
        if not cell then return false, false end
        return table.find(self.dt.rows, cell[1]) or false, table.find(self.dt.columns, cell[2]) or false
    end,

    -- Where each column starts and how wide it is; where attached elements should be
    arrange = function(self)
        local dt = self.dt
        local unit = dt.columnRelative and dt.viewW or 1
        local x, count = 0, #dt.columns
        for c = 1, count do
            local column = dt.columns[c]
            column.x, column.w = x, column.width * unit
            x = x + column.w
        end
        if (dt.attachedCount or 0) == 0 then return end
        local places, step = {}, dt.rowHeight + dt.leading
        for i = 1, dt.view and #dt.view or #dt.rows do places[dt.rows[self:rowAt(i)]] = i end
        for _, child in ipairs(self.children) do
            local cell = child.dt.cell
            if cell then
                local place, exists = places[cell[1]], table.find(dt.columns, cell[2])
                local slot = { exists and cell[2].x or 0, place and (place - 1) * step or 0, hidden = not (place and exists) }
                local old = child.dt.slot
                if old[1] ~= slot[1] or old[2] ~= slot[2] or old.hidden ~= slot.hidden then
                    child.dt.slot = slot
                    child:markDirty()
                end
            end
        end
    end,

    configure = function(self)
        local dt = self.dt
        self:ensureView()
        local w, h = dt.cache.exactW, dt.cache.exactH
        local thick, head = dt.scrollBarThick, dt.columnHeight
        local rowsH = (dt.view and #dt.view or #dt.rows) * (dt.rowHeight + dt.leading)
        local columnsW = self:getColumnAllWidth(nil, false)
        local showV, showH
        if columnsW > w then showH = true elseif columnsW < w - thick then showH = false end
        if rowsH > h - head then showV = true elseif rowsH < h - head - thick then showV = false end
        if showH == nil then showH = showV end
        if showV == nil then showV = showH end
        local forced = dt.scrollBarState
        if forced[1] ~= nil then showV = forced[1] end
        if forced[2] ~= nil then showH = forced[2] end
        showV, showH = showV and true or false, showH and true or false

        local viewW, viewH = max(0, w - (showV and thick or 0)), max(0, h - head - (showH and thick or 0))
        dt.viewW, dt.viewH = viewW, viewH
        self:arrange()
        local last = dt.columns[#dt.columns]
        columnsW = (last and last.x + last.w or 0) + dt.columnOffset
        self:setRoom((showH or forced[2] == false) and max(0, columnsW - viewW) or 0, max(0, rowsH - viewH))

        local vertical, horizontal = dt.scrollbars[1], dt.scrollbars[2]
        local left = dt.scrollBarAlignment[1] == "left"
        local top = dt.scrollBarCoverColumn and 0 or head
        vertical:setVisible(showV)
        horizontal:setVisible(showH)
        vertical:setPosition(left and 0 or w - thick, top)
        vertical:setSize(thick, h - top - (showH and thick or 0))
        horizontal:setPosition(left and showV and thick or 0, h - thick)
        horizontal:setSize(viewW, thick)
        vertical:setEnabled(dt.maxY > 0)
        horizontal:setEnabled(dt.maxX > 0)
        self:fitBar(vertical, viewH, rowsH, dt.maxY, dt.scrollBarLength[1], dt.scrollSize)
        self:fitBar(horizontal, viewW, columnsW, dt.maxX, dt.scrollBarLength[2], dt.scrollSize * 5)
    end,

    -- Offset of the content's top-left (first row, first column) relative to the grid's top-left
    applyOffset = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y = dt.horizontalMoveOffset, dt.verticalMoveOffset
        if dt.rowShowUnclippedOnly then
            local step = dt.rowHeight + dt.leading
            y = -floor(-y / step + 0.001) * step
        end
        x = floor(x) + dt.columnOffset
        if dt.scrollBarAlignment[1] == "left" and dt.scrollbars[1].dt.visible then x = x + dt.scrollBarThick end
        y = floor(y) + dt.columnHeight
        local dx, dy = x - c.contentX, y - c.contentY
        if dx == 0 and dy == 0 then return end
        c.contentX, c.contentY = x, y
        self:moveChildren(dx, dy, true)
        self:markPaint()
        self:hoverChanged()
    end,

    -- The mouse did not move but the row under it changed: re-check which row next frame
    hoverChanged = function(self)
        local dt = self.dt
        if dt.hoverRow == -1 and dt.hoverColumn == -1 and gElementState.hovered ~= self then return end
        dt.hoverStale = true
        dgsRequestFrame(self)
    end,

    onFrame = function(self, now)
        dgsScrollPane.onFrame(self, now)
        local dt = self.dt
        if dt.hoverStale then
            dt.hoverStale = false
            self:updateHover()
        end
    end,

    onChildLayout = function() end,

    update = function(self)
        local dt = self.dt
        dgsElement2D.update(self)
        self:configure()
        if not gLiveElements[self] then dt.horizontalMoveOffset, dt.verticalMoveOffset = self:targetOffset() end
        self:applyOffset()
        self:updateChildren(false)
        dt.placesStale = false
        self:hoverChanged()

        local c = dt.cache
        if (dt.attachedCount or 0) == 0 then
            if c.clip then c.clip = nil; gTreeChanged = true end
            return
        end
        local clip = c.clip
        if not clip then clip = {}; c.clip = clip; gTreeChanged = true end
        clip[1], clip[2], clip[3], clip[4] = self:rowArea()
        gLayoutChanged = true
    end,

    -- Where a row can be drawn: left, top, right, bottom
    rowArea = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y = c.position.x, c.position.y + dt.columnHeight
        if dt.scrollBarAlignment[1] == "left" and dt.scrollbars[1].dt.visible then x = x + dt.scrollBarThick end
        local bottom = y + floor(dt.viewH)
        if dt.rowShowUnclippedOnly then
            local step = dt.rowHeight + dt.leading
            bottom = y + floor(dt.viewH / step + 0.001) * step
        end
        return x, y, x + floor(dt.viewW), bottom
    end,

    -- ==================== Scrolling ====================

    -- Pass true to mean do not move in this direction
    resetScrollBarPosition = function(self, keepVertical, keepHorizontal)
        local dt = self.dt
        if not keepVertical then
            dt.scrollbars[1]:_moveTo(0, "fast")
            dt.verticalMoveOffset = 0
        end
        if not keepHorizontal then
            dt.scrollbars[2]:_moveTo(0, "fast")
            dt.horizontalMoveOffset = 0
        end
        return true
    end,

    -- Scroll until this row.column is visible; do nothing if already visible
    scrollTo = function(self, r, c, smooth)
        local dt = self.dt
        if dt.isDirty or dt.placesStale or dt.sortPending then dgsUpdateDirtyElements() end
        if not dt.viewH then return false end
        local how = smooth and "slow" or "fast"
        if r and r ~= -1 then
            if #dt.rows == 0 then return false end
            local _
            _, r = self:checkRow(r)
            local place = self:placeOf(r)
            if place and dt.maxY > 0 then
                local top = (place - 1) * (dt.rowHeight + dt.leading)
                local now = dt.maxY * dt.scrollbars[1].dt.scrollPosition / 100
                local target = max(top + dt.rowHeight - dt.viewH, min(top, now))
                if target ~= now then dt.scrollbars[1]:_moveTo(target / dt.maxY * 100, how) end
            end
        end
        if c and c ~= -1 then
            if #dt.columns == 0 then return false end
            local column = self:checkColumn(c)
            if dt.maxX > 0 then
                local now = dt.maxX * dt.scrollbars[2].dt.scrollPosition / 100
                local target = max(column.x + column.w + dt.columnOffset - dt.viewW, min(column.x, now))
                if target ~= now then dt.scrollbars[2]:_moveTo(target / dt.maxX * 100, how) end
            end
        end
        return true
    end,

    -- ==================== Mouse and keyboard ====================

    -- Which row (data row), column and whether on the header the screen coordinates are at
    itemAt = function(self, mx, my)
        local dt = self.dt
        if not dt.viewH then return -1, -1, false end
        local L, T, R, B = self:rowArea()
        local c = dt.cache
        if mx < L or mx > R or my < c.position.y or my > B then return -1, -1, false end
        local column, x = -1, mx - c.position.x - c.contentX
        for i = 1, #dt.columns do
            local place = dt.columns[i]
            if not place.x then return -1, -1, false end        -- A freshly added column has not been laid out; re-check after layout
            if x <= place.x + place.w then column = i break end
        end
        if my <= T then return -1, column, true end
        local step = dt.rowHeight + dt.leading
        local y = my - c.position.y - c.contentY
        local place = floor(y / step) + 1
        if y - (place - 1) * step >= dt.rowHeight then return -1, column, false end
        return self:rowAt(place) or -1, column, false
    end,

    updateHover = function(self, gone)
        local dt = self.dt
        local r, c, onTitle = -1, -1, false
        if not gone and gCursorShowing then r, c, onTitle = self:itemAt(gInputState.mousePos.x, gInputState.mousePos.y) end
        dt.selectedColumn = onTitle and c or -1
        if r ~= -1 then
            local row = dt.rows[r]
            local cell = row.cells and row.cells[c]
            if row.dull or cell and cell.hoverable == false then r, c = -1, -1 end
        end
        local oldRow, oldColumn = dt.hoverRow, dt.hoverColumn
        if r == oldRow and c == oldColumn then return end
        dt.hoverRow, dt.hoverColumn = r, c
        if r ~= oldRow or dt.selectionMode ~= 1 then self:markPaint() end
        dgsTriggerEvent("onDgsGridListHover", self, r, c, oldRow, oldColumn)
    end,

    onMouseEnter = function(self) self:updateHover() end,       -- The mouse did not move; the grid itself appeared under the mouse
    onMouseMove = function(self) self:updateHover() end,
    onInnerMouseMove = function(self) self:updateHover() end,
    onMouseLeave = function(self) self:checkLeave() end,
    onInnerMouseLeave = function(self) self:checkLeave() end,
    -- Entering a button inside a cell does not count as leaving
    checkLeave = function(self)
        local element = gElementState.hovered
        while element and element ~= self do element = element.parent end
        self:updateHover(not element)
    end,

    onMouseDown = function(self, button, mx, my)
        if not dgsIsButtonAllowed(self, button) then return end
        local dt = self.dt
        local r, c, onTitle = self:itemAt(mx, my)
        if onTitle then
            if dt.sortEnabled and c ~= -1 then
                local names = dt.defaultSortFunctions
                self:setSortFunction((dt.sortName == names[1] or dt.sortColumn ~= c) and names[2] or names[1])
                self:setSortColumn(c)
            end
            dt.itemClick = {}
        elseif r == -1 or self:canSelect(r, c) then
            self:clickItem(r, c)
        else
            dt.itemClick = {}
        end
        if dt.valid then self:checkDoubleClick(button, "down") end
    end,
    onClick = function(self, button) self:checkDoubleClick(button, "up") end,

    clickItem = function(self, r, c)
        local dt = self.dt
        local from = dt.itemClick
        local shift = getKeyState("lshift") or getKeyState("rshift")
        local ctrl = getKeyState("lctrl") or getKeyState("rctrl")
        if dt.multiSelection and r ~= -1 and ctrl then
            dt.itemClick = { r, c }
            self:selectItem(r, max(1, c), not self:itemIsSelected(r, c))
        elseif dt.multiSelection and r ~= -1 and shift and (from[1] or -1) ~= -1 then
            local r1, r2 = self:placeOf(from[1]) or 1, self:placeOf(r)
            local c1, c2 = max(1, from[2] or 1), max(1, c)
            dt.rowSelect = {}
            for place = min(r1, r2), max(r1, r2) do
                local row = self:rowAt(place)
                for column = min(c1, c2), max(c1, c2) do
                    if self:canSelect(row, column) then self:mark(row, column, true) end
                end
            end
            dgsTriggerEvent("onDgsGridListSelect", self, r, c)
        else
            self:setSelectedItem(r, c)
        end
    end,

    -- Click the same row (same cell) twice in a row; report once on down and once on up
    checkDoubleClick = function(self, button, press)
        local dt = self.dt
        local r, c = dt.itemClick[1] or -1, dt.itemClick[2] or -1
        local clicks = dt.doubleClicks
        if not clicks then clicks = {}; dt.doubleClicks = clicks end
        local last, now = clicks[press], getTickCount()
        local mode = dt.selectionMode
        clicks[press] = r ~= -1 and { button, r, c, now } or nil
        if not last or r == -1 or last[1] ~= button or now - last[4] > gMultiClickInterval then return end
        if mode ~= 2 and last[2] ~= r or mode ~= 1 and last[3] ~= c then return end
        clicks[press] = nil
        dgsTriggerEvent("onDgsGridListItemDoubleClick", self, button, press, r, c)
    end,

    repeatsKey = function(self, button)
        return self.dt.enableNavigation and (button == "arrow_u" or button == "arrow_d" or button == "arrow_l" or button == "arrow_r" or button == "pgup" or button == "pgdn")
    end,

    onKey = function(self, button, press)
        local dt = self.dt
        if not press or not dt.enableNavigation or #dt.rows == 0 or #dt.columns == 0 then return false end
        local last = dt.lastSelected or { 0, 1 }
        self:ensureView()
        local count = dt.view and #dt.view or #dt.rows
        local place = self:placeOf(last[1]) or 0
        local page = max(1, floor((dt.viewH or 0) / (dt.rowHeight + dt.leading)) - 1)
        local step
        if button == "arrow_u" then place, step = max(1, place - 1), place > 1 and -1 or 1      -- When nothing has been selected yet, both up and down keys start from the first row
        elseif button == "arrow_d" then place, step = place + 1, 1
        elseif button == "pgup" then place, step = max(1, place - page), 1
        elseif button == "pgdn" then place, step = min(count, place + page), -1
        elseif button == "home" then place, step = 1, 1
        elseif button == "end" then place, step = count, -1 end
        if step then
            if dt.selectionMode == 2 then return false end
            while place >= 1 and place <= count and not self:canSelect(self:rowAt(place), last[2]) do place = place + step end
            if place >= 1 and place <= count then self:setSelectedItem(self:rowAt(place), last[2], true) end
            return true
        end
        if button == "arrow_l" or button == "arrow_r" then
            if dt.selectionMode == 1 then return false end
            local column = max(1, min(#dt.columns, last[2] + (button == "arrow_l" and -1 or 1)))
            self:setSelectedItem(last[1] >= 1 and last[1] or 1, column, true)
            return true
        end
        return false
    end,

    -- ==================== Drawing ====================

    itemFont = function(self, row, cell, font)
        local dt = self.dt
        if cell and cell.font then return cell.font end
        local section = cell and cell.section
        if section == nil then section = row.section end
        if section then return dt.sectionFont or font end
        return dt.rowFont or dt.columnFont or font
    end,

    render = function(self)
        local dt = self.dt
        if not dt.viewW then return end
        local cache = dt.cache
        local alpha, postGUI = cache.alpha, dt.postGUI
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local head = dt.columnHeight
        dgsDrawFill(dt.bgImage or nil, x, y + head, w, h - head, applyColorAlpha(dt.bgColor, alpha), postGUI)
        if head > 0 then dgsDrawFill(dt.columnImage or nil, x, y, w, head, applyColorAlpha(dt.columnColor, alpha), postGUI) end

        local L, T, R, B = self:rowArea()
        local originX = x + cache.contentX
        local font = dgsGetElementFont(self)
        local columns = dt.columns
        local first, last
        for c = 1, #columns do
            local left = originX + columns[c].x
            if left <= R and left + columns[c].w >= L then first, last = first or c, c end
        end
        if not first then return end
        local o = { L = L, T = y, R = R, B = T, alpha = alpha, postGUI = postGUI, parsed = {}, wordBreak = dt.columnWordBreak,
            shadow = dt.columnShadow }
        if head > 0 then self:drawTitles(o, font, originX, y, first, last) end

        o.T, o.B, o.shadow, o.wordBreak = T, B, dt.rowShadow, dt.rowWordBreak
        local step = dt.rowHeight + dt.leading
        local originY = y + cache.contentY
        local view = dt.view
        local count = view and #view or #dt.rows
        local topRow = max(1, floor((T - originY) / step) + 1)
        local bottomRow = min(count, ceil((B - originY) / step))
        local images, pad = dt.rowImage, dt.itemPadding
        if type(images) == "table" then images = images[1] or images[2] or images[3] end
        if topRow <= bottomRow and dt.selectionMode == 1 and not dt.itemColorTemplate and not o.shadow
            and not o.wordBreak and not dt.colorCoded and pad[1] == 0 and (pad[2] or 0) == 0
            and not images then
            drawPlainRows(self, o, font, originX, originY, step, first, last, topRow, bottomRow)
        else
            for place = topRow, bottomRow do
                self:drawRow(o, font, view and view[place] or place, place, originX, originY + (place - 1) * step, first, last)
            end
        end
        dt.parsed = o.parsed
    end,

    drawTitles = function(self, o, font, originX, y, first, last)
        local dt = self.dt
        local head, offset, size = dt.columnHeight, dt.columnTextPosOffset, dt.columnTextSize
        local names, icon = dt.defaultSortFunctions, nil
        if dt.sortEnabled and dt.sortColumn and dt.sortName then
            icon = dt.sortName == names[1] and dt.defaultSortIcons[1] or dt.sortName == names[2] and dt.defaultSortIcons[2] or nil
        end
        for c = first, last do
            local column = dt.columns[c]
            local left = originX + column.x
            local x1, x2 = floor(left) + offset[1], left + column.w + offset[1]
            local y1, y2 = y + offset[2], y + head + offset[2]
            o.color, o.font = column.color or dt.columnTextColor, column.font or dt.columnFont or font
            o.sx, o.sy = column.scaleX or size[1], column.scaleY or size[2] or size[1]
            o.coded = column.coded
            if o.coded == nil then o.coded = dt.colorCoded end
            if icon and dt.sortColumn == c then
                local sx, sy = o.sx, o.sy
                o.sx, o.sy, o.align = sx * 0.8, sy * 0.8, "left"
                local wide = dxGetTextWidth(icon, o.sx, o.font) + 1
                items.drawText(dt, icon, x1 - wide, y1, x2 - wide, y2, o)
                o.sx, o.sy = sx, sy
            end
            o.align = column.align
            items.drawText(dt, column.text, x1, y1, x2, y2, o)
        end
    end,

    drawRow = function(self, o, font, r, place, originX, y1, first, last)
        local dt = self.dt
        local L, T, R, B, alpha, postGUI = o.L, o.T, o.R, o.B, o.alpha, o.postGUI
        local row, columns, cells = dt.rows[r], dt.columns, dt.rows[r].cells
        local rowHeight, padX, padY = dt.rowHeight, dt.itemPadding[1], dt.itemPadding[2] or 0
        local mode, select, template = dt.selectionMode, dt.rowSelect, dt.itemColorTemplate
        local hoverRow, hoverColumn = dt.hoverRow, dt.hoverColumn
        local style = dt.rowImageStyle or 1

        local rowState = 1
        if mode == 1 then rowState = select[r] and select[r][1] and 3 or hoverRow == r and 2 or 1 end
        local function stateOf(c)
            if mode == 1 then return rowState end
            local picked = select[mode == 2 and 1 or r]
            if picked and picked[c] then return 3 end
            return hoverColumn == c and (mode == 2 or hoverRow == r) and 2 or 1
        end

        -- Background color: merge adjacent cells with the same color into one draw
        local runColor, runX, runEnd, runImage
        local function flush()
            if not runColor then return end
            local top, height = y1 + padY, rowHeight - padY * 2
            local color = applyColorAlpha(runColor, alpha)
            if not runImage or style == 1 then
                dgsDrawClippedFill(runImage or nil, runX, top, runEnd - runX, height, L, T, R, B, color, postGUI)
            else        -- 2 image fills all columns, 3 image fills the visible width: draw each segment's own part
                local wide, start = R - L, L
                if style == 2 then
                    local lastColumn = columns[#columns]
                    start = originX + dt.bgOffset
                    wide = max(lastColumn.x + lastColumn.w - dt.bgOffset, R - start)
                end
                if last == #columns and runEnd < R then runEnd = R end
                local x1, x2 = max(runX, start, L), min(runEnd, start + wide, R)
                local mw, mh = dgsGetImageSize(runImage)
                local t, b = max(top, T), min(top + height, B)
                if x2 > x1 and b > t then
                    if mw then
                        dgsDrawImageSection(x1, t, x2 - x1, b - t, (x1 - start) / wide * mw, (t - top) / height * mh,
                            (x2 - x1) / wide * mw, (b - t) / height * mh, runImage, 0, 0, 0, color, postGUI)
                    else
                        dgsDrawFill(runImage, x1, top, x2 - x1, height, color, postGUI)
                    end
                end
            end
            runColor = nil
        end
        for c = first, last do
            local column, cell, state = columns[c], cells and cells[c], stateOf(c)
            local colors = cell and cell.bgColor
            if not colors and template then
                local line = template[(place - 1) % #template + 1]
                colors = line and line[(c - 1) % #line + 1]
            end
            local color = dgsPickState(colors or row.bgColor or dt.rowColor, state)
            local images = cell and cell.bgImage or row.bgImage or dt.rowImage
            local image = images and dgsPickState(images, state) or false
            local x1 = originX + column.x + (c == 1 and dt.bgOffset or 0) + padX
            local x2 = originX + column.x + column.w - padX
            if runColor == color and runImage == image and padX == 0 and (not image or style ~= 1) then
                runEnd = x2
            else
                flush()
                runColor, runImage, runX, runEnd = color, image, x1, x2
            end
        end
        flush()

        local offset, size = dt.rowTextPosOffset, dt.rowTextSize
        for c = first, last do
            local column, cell = columns[c], cells and cells[c]
            local x1, x2 = originX + column.x, originX + column.x + column.w
            if cell and cell.image then items.drawImage(cell.image, x1, y1, column.w, rowHeight, L, T, R, B, alpha, postGUI) end
            local text = row[c]
            if text ~= "" then
                local section = cell and cell.section
                if section == nil then section = row.section end
                x1 = x1 + (section and dt.sectionColumnOffset or cell and cell.columnOffset or dt.defaultColumnOffset)
                local ox, oy = offset[1], offset[2] or 0
                local move = cell and cell.offset
                if move then
                    ox = ox + (move[3] and move[1] * column.w or move[1])
                    oy = oy + (move[3] and move[2] * rowHeight or move[2])
                end
                o.color = dgsPickState(cell and cell.color or dt.rowTextColor, stateOf(c))
                o.font = self:itemFont(row, cell, font)
                o.sx, o.sy = cell and cell.scaleX or size[1], cell and cell.scaleY or size[2] or size[1]
                o.align = cell and cell.align or column.align
                o.coded = cell and cell.coded
                if o.coded == nil then o.coded = dt.colorCoded end
                items.drawText(dt, text, floor(x1) + ox, floor(y1) + oy, floor(x2) + ox, floor(y1 + rowHeight) + oy, o)
            end
        end
    end,

    -- ==================== Old-version row/column structure ====================

    -- row[column] = { text, color, … }, used by custom sort functions and dgsSetProperty(…, "rowData")
    toRaw = function(self, row)
        local raw = { [0] = row.bgColor, [-1] = not row.fixed, [-2] = not row.dull, [-3] = row.bgImage, [-4] = row.id, [-5] = row.section }
        for c = 1, #self.dt.columns do
            local item = { row[c] or "" }
            local cell = row.cells and row.cells[c]
            if cell then
                for key, index in pairs(self.RAW_ITEM) do item[index] = cell[key] end
            end
            raw[c] = item
        end
        return raw
    end,
    fromRaw = function(self, raw)
        local row = { bgColor = raw[0], fixed = raw[-1] == false or nil, dull = raw[-2] == false or nil, bgImage = raw[-3],
            id = raw[-4], section = raw[-5] }
        for c = 1, #self.dt.columns do
            local item = raw[c] or {}
            local cell = {}
            for key, index in pairs(self.RAW_ITEM) do cell[key] = item[index] end
            row[c] = item[1] ~= nil and item[1] or ""
            if type(row[c]) ~= "string" and type(row[c]) ~= "table" then row[c] = tostring(row[c]) end
            if next(cell) ~= nil then
                row.cells = row.cells or {}
                row.cells[c] = cell
            end
        end
        return row
    end,

    getRawColumns = function(self)
        local out, sum = {}, 0
        for c, column in ipairs(self.dt.columns) do
            out[c] = { column.text, column.width, sum, column.align, column.color, column.coded, column.scaleX, column.scaleY, column.font,
                _translation_text = column.source }
            sum = sum + column.width
        end
        return out
    end,
    setRawColumns = function(self, raw)
        local columns = {}
        for c, item in ipairs(raw) do
            columns[c] = { text = tostring(item[1] or ""), width = item[2], align = item[4] or "left", color = item[5], coded = item[6],
                scaleX = item[7], scaleY = item[8], font = item[9], source = item._translation_text }
        end
        self.dt.columns = columns
        for _, row in ipairs(self.dt.rows) do for c = #row + 1, #columns do row[c] = "" end end
        self:refresh(true)
    end,

    -- Language changed: retranslate headers, cell text and fonts
    retranslate = function(self)
        local dt = self.dt
        local function again(item)
            if item.fontSource then item.font = dgsGetTranslationFont(self, item.fontSource) end
            return item.source and dgsTranslate(self, item.source)
        end
        for _, column in ipairs(dt.columns) do column.text = again(column) or column.text end
        for _, row in ipairs(dt.rows) do
            for c, cell in pairs(row.cells or {}) do row[c] = again(cell) or row[c] end
        end
        if dt._translation_font then dt.font = dgsGetTranslationFont(self, dt._translation_font) or dt.font end
        self:refresh(true)
    end,

    setFont = function(self, font)
        self.dt.font = dgsTranslateSetFont(self, font)
        self:markPaint()
        return true
    end,
    getFont = function(self) return dgsGetElementFont(self) end,
}

dgsGridList.RAW_ITEM = {
    color = 2, coded = 3, scaleX = 4, scaleY = 5, font = 6, image = 7, hoverable = 8, selectable = 9, align = 11, offset = 12,
    bgColor = 13, bgImage = 14, section = 15, columnOffset = 16, data = -1, keyed = -2, source = "_translation_text",
}

dgsPlainMethods(dgsGridList, "layout", "columnHeight", "rowHeight", "leading", "columnOffset")
dgsPlainMethods(dgsGridList, "paint", "bgOffset", "rowColor", "rowTextColor", "columnColor", "columnImage", "bgColor", "bgImage",
    "sectionColumnOffset", "sectionFont")
for method, property in pairs({ MultiSelectionEnabled = "multiSelection", NavigationEnabled = "enableNavigation",
    AutoSortEnabled = "autoSort", SortEnabled = "sortEnabled" }) do
    dgsGridList["set" .. method] = function(self, state) return dgsSetProperty(self, property, state and true or false) end
    dgsGridList["get" .. method] = function(self) return self.dt[property] end
end
dgsGridList.getSelectionMode = function(self) return self.dt.selectionMode end
dgsGridList.getColumnRelative = function(self) return self.dt.columnRelative end

dgsOnTranslationUpdate["dgs-gridlist"] = function(instance) instance:retranslate() end

local function through(setter, getter)
    return { dirty = false, onSet = function(instance, ...) instance[setter](instance, ...) end, onGet = function(instance) return instance[getter](instance) end }
end
dgsRegisterProperties("dgs-gridlist", dgsMergeProperties(
    dgsPlainProperties("layout", "columnHeight", "rowHeight", "leading", "columnOffset", "scrollBarCoverColumn", "rowShowUnclippedOnly"),
    dgsPlainProperties("paint", "bgOffset", "bgColor", "bgImage", "columnColor", "columnImage", "columnTextColor", "columnTextSize",
        "columnTextPosOffset", "columnShadow", "columnWordBreak", "columnFont", "rowColor", "rowImage", "rowTextColor", "rowTextSize",
        "rowTextPosOffset", "rowShadow", "rowWordBreak", "rowFont", "rowImageStyle", "itemPadding", "itemColorTemplate", "sectionFont",
        "sectionColumnOffset", "defaultColumnOffset", "colorCoded", "clip", "sortEnabled", "defaultSortFunctions", "defaultSortIcons", "rowSelect"),
    dgsPlainProperties("none", "multiSelection", "enableNavigation", "autoSort", "itemClick"), {
        font = { dirty = false, onSet = function(instance, font) instance:setFont(font) end, onGet = function(instance) return dgsFont.real(instance.dt.font) end },
        selectionMode = through("setSelectionMode", "getSelectionMode"),
        sortColumn = through("setSortColumn", "getSortColumn"),
        sortFunction = through("setSortFunction", "getSortFunction"),
        columnRelative = through("setColumnRelative", "getColumnRelative"),
        filter = through("setFilter", "getFilter"),
        filterLogic = { plain = "layout", changed = function(instance) instance.dt.viewStale = true end },
        columnData = through("setRawColumns", "getRawColumns"),
        rowData = { dirty = false,
            onSet = function(instance, value)
                local rows = {}
                for i = 1, #value do rows[i] = instance:fromRaw(value[i]) end
                instance.dt.rows = rows
                instance:refresh(true)
            end,
            onGet = function(instance)
                local out = {}
                for i, row in ipairs(instance.dt.rows) do out[i] = instance:toRaw(row) end
                return out
            end },
        preSelect = { readOnly = true, onGet = function(instance) return { instance.dt.hoverRow, instance.dt.hoverColumn } end },
    }))

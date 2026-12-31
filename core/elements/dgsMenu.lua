--[[
================================================================================
DGS4 menu
================================================================================

Popup menu (right-click menu):
  local menu = dgsMenu(parent)                 width is computed from text; if a width is given use it; height always follows content
  local time = menu:addItem("Time", "time")    returns this item's id
  menu:addItem("Day", "day", time)            the third argument is which item to put it under; can nest level by level
  menu:addSeparator()   menu:addSeparator("Group title")
  menu:show()                                  opens next to the mouse; clicking elsewhere collapses it

Menu bar, always shown, clicking opens below:
  dgsMenu(parent, x, y, {
      { text = "File", children = {
          { text = "New", icon = tex, shortcut = "Ctrl+N", callback = function(item, id) end },
          { type = "separator" },
          { text = "Auto Save", checked = true }, { text = "Export", disabled = true },
      } },
  })

The whole menu tree shares one data set, with unique ids. An expanded level is a real child element; its look follows the parent level and it is deleted when the mouse leaves.

Events fire on the outermost menu; the first argument is the level the mouse is in:
  onDgsMenuHover(menu, id, this item's y)     -1, -1 when not over any item
  onDgsMenuSelect(menu, id)                   on mouse release
When autoHide is true, clicking an item with no content below collapses the menu.
]]

local floor, max, min = math.floor, math.max, math.min
local type, ipairs, pairs = type, ipairs, pairs

local items = dgsNeed("dgsListItems")
local EVERYWHERE = 1e6

-- Appearance copied when expanding the next level
local LOOK = { "bgColor", "bgImage", "itemHeight", "itemGap", "itemColor", "itemTextColor", "itemTextOffset", "itemImage", "itemTextSize",
    "itemIconSize", "itemIconOffset", "padding", "colorCoded", "separatorHeight", "separatorTextColor", "separatorGap", "separatorLine",
    "font", "arrowOffset", "shadow", "postGUI", "styleOwner", "styleSection" }

local function separator(item) return item.command == true end
local function expandable(item) return item.children[1] ~= nil and not item.disabled end

class "dgsMenu" { extends = { dgsElement2D },
    -- w can be the menu bar's contents; above is the parent menu, internal only
    dgsMenu = function(self, parent, x, y, w, h, above)
        dgsElement2D.dgsElement2D(self, "dgs-menu")
        local dt = self.dt
        local bar = type(w) == "table" and w
        dt.itemAlignment, dt.clip, dt.parsed = { "left", "center" }, false, {}
        dt.preSelect, dt.childOutsideHit = -1, true
        if above then
            for i = 1, #LOOK do dt[LOOK[i]] = above.dt[LOOK[i]] end
            dt.root, dt.tree = above.dt.root, above.dt.tree
        else
            local style = self:useStyle("menu")
            local owner = dt.styleOwner
            dt.bgColor, dt.bgImage = style.bgColor, dgsCreateTextureFromStyle(nil, owner, style.bgImage) or false
            dt.itemColor, dt.itemImage = { style.itemColor[1], style.itemColor[2] }, dgsStyleImages(style, owner, "itemImage")
            dt.itemHeight, dt.itemGap = style.itemHeight, style.itemGap
            dt.itemTextColor, dt.itemTextSize = style.itemTextColor, { style.itemTextSize[1], style.itemTextSize[2] }
            dt.itemTextOffset = { style.itemTextOffset[1], style.itemTextOffset[2] }
            dt.itemIconSize, dt.itemIconOffset, dt.arrowOffset = { 1, 1, true }, { 0, 0, false }, { 0, false }
            dt.padding, dt.colorCoded, dt.autoHide = { style.padding[1], style.padding[2] }, false, false
            dt.separatorHeight, dt.separatorGap = style.separatorHeight, style.separatorGap
            dt.separatorTextColor, dt.separatorLine = style.separatorTextColor, { style.separatorLine[1], style.separatorLine[2], style.separatorLine[3] }
            dt.root, dt.tree = self, { last = 0, map = {}, top = {} }
        end
        dt.items, dt.rows = dt.tree.top, {}
        dt.bar, dt.autoWidth = bar and true or false, bar and true or w == nil
        dt.visible = dt.bar or above ~= nil
        self:setPosition(x or 0, y or 0)
        self:setSize(not bar and w or 0, h or 0)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if bar then self:setMenuItems(bar) end
        return self
    end,

    -- ==================== Content ====================

    -- Content or appearance changed: relayout every expanded level
    itemsChanged = function(self)
        local menu = self.dt.root
        while menu do
            menu.dt.stale = true
            menu:markDirty()
            menu:markPaint()
            menu = menu.dt.subMenu
        end
    end,
    markItems = function(self)
        local menu = self.dt.root
        while menu do
            menu:markPaint()
            menu = menu.dt.subMenu
        end
    end,
    getItemRoom = function(self) return self.dt.itemHeight, self.dt.itemHeight end,

    -- The item for an id
    checkItem = function(self, id)
        local item = self.dt.tree.map[id]
        if not item then error("[DGS] Menu: invalid item '" .. tostring(id) .. "'", 3) end
        return item
    end,

    insertItem = function(self, item, parentId, pos)
        local tree = self.dt.tree
        local above = parentId and parentId ~= 0 and tree.map[parentId] or nil
        if parentId and parentId ~= 0 and not above then return false end
        local list = above and above.children or tree.top
        tree.last = tree.last + 1
        item.id, item.above, item.children = tree.last, above, {}
        pos = max(1, min(#list + 1, floor(tonumber(pos) or #list + 1)))
        table.insert(list, pos, item)
        tree.map[item.id] = item
        self:itemsChanged()
        return item.id, pos
    end,

    addItem = function(self, text, command, parentId, pos)
        local shown, source = items.readText(self, text)
        return self:insertItem({ text = shown, source = source, command = command }, parentId, pos)
    end,
    -- A line when there is no text
    addSeparator = function(self, text, parentId, pos)
        local shown, source
        if text ~= nil then shown, source = items.readText(self, text) end
        return self:insertItem({ text = shown, source = source, command = true }, parentId, pos)
    end,

    -- A group like { text, command, children, icon, shortcut, checked, disabled, callback, type = "separator" }
    addItems = function(self, list, parentId)
        for _, data in ipairs(list) do
            local id
            if data.type == "separator" then
                id = self:addSeparator(data.text, parentId)
            else
                id = self:addItem(data.text, data.command, parentId)
            end
            if not id then return false end
            local item = self.dt.tree.map[id]
            item.shortcut, item.checked, item.disabled, item.callback = data.shortcut, data.checked, data.disabled, data.callback
            if data.icon then item.image = items.mergeImage(nil, data.icon, data.iconColor, 0, 0, 1, 1, true) end
            if data.children then self:addItems(data.children, id) end
        end
        return true
    end,
    setMenuItems = function(self, list)
        local tree, root = self.dt.tree, self.dt.root
        root:clean()
        tree.top, tree.map = {}, {}
        root.dt.items = tree.top
        self:addItems(list)
        self:itemsChanged()
        return true
    end,

    removeItem = function(self, id)
        local map = self.dt.tree.map
        local item = map[id]
        if not item then return false end
        local function forget(one)
            map[one.id] = nil
            for _, child in ipairs(one.children) do forget(child) end
        end
        forget(item)
        local list = item.above and item.above.children or self.dt.tree.top
        table.remove(list, table.find(list, item))
        -- The currently expanded level is for its content, or it is already empty: collapse
        local menu = self.dt.root
        while menu do
            local open = menu.dt.openItem
            if open and (not map[open.id] or not open.children[1]) then menu:clean() end
            menu = menu.dt.subMenu
        end
        self:itemsChanged()
        return true
    end,

    getItemCommand = function(self, id) return self:checkItem(id).command end,
    setItemCommand = function(self, id, command)
        self:checkItem(id).command = command
        self:itemsChanged()
        return true
    end,
    setItemText = function(self, id, text)
        local item = self:checkItem(id)
        item.text, item.source = nil, nil
        if text ~= nil or not separator(item) then item.text, item.source = items.readText(self, text) end
        self:itemsChanged()
        return true
    end,
    getItemColor = function(self, id, whole)
        local colors = self:checkItem(id).color or self.dt.itemTextColor
        local a, b = dgsPickState(colors, 1), dgsPickState(colors, 2)
        if whole then return a, b end
        local r, g, blue, alpha = fromcolor(a)
        return r, g, blue, alpha, fromcolor(b)
    end,
    setItemTextSize = function(self, id, sx, sy)
        items.METHODS.setItemTextSize(self, id, sx, sy)
        self:itemsChanged()
        return true
    end,
    setItemFont = function(self, id, font)
        items.METHODS.setItemFont(self, id, font)
        self:itemsChanged()
        return true
    end,
    setItemImage = function(self, id, ...)
        items.METHODS.setItemImage(self, id, ...)
        self:itemsChanged()
        return true
    end,
    removeItemImage = function(self, id)
        self:checkItem(id).image = nil
        self:itemsChanged()
        return true
    end,

    -- Check mark: true / false; nil leaves no room for a check mark
    setItemChecked = function(self, id, checked)
        self:checkItem(id).checked = checked
        self:itemsChanged()
        return true
    end,
    getItemChecked = function(self, id) return self:checkItem(id).checked or false end,
    setItemEnabled = function(self, id, enabled)
        self:checkItem(id).disabled = not enabled
        self:markItems()
        return true
    end,
    getItemEnabled = function(self, id) return not self:checkItem(id).disabled end,
    setItemShortcut = function(self, id, text)
        self:checkItem(id).shortcut = text
        self:itemsChanged()
        return true
    end,
    getItemShortcut = function(self, id) return self:checkItem(id).shortcut or false end,

    retranslateItems = function(self)
        for _, item in pairs(self.dt.tree.map) do
            if item.source then item.text = dgsTranslate(self, item.source) or item.text end
            if item.fontSource then item.font = dgsGetTranslationFont(self, item.fontSource) end
        end
        self:itemsChanged()
    end,

    -- ==================== Layout ====================

    measureText = function(self, item, text)
        local o = self:itemStyle(item, {})
        if type(text) ~= "table" then return dxGetTextWidth(text or "", o.sx, o.font, o.coded and true or false) end
        local p = dgsParagraph(dgsParseRichText(text))
        dgsLayoutParagraph(p, nil, o, nil)
        return p.lines[1] and dgsLineWidth(p, p.lines[1], o) or 0
    end,

    -- Position of each item (menu bar lays out horizontally) and the size of the whole menu
    arrange = function(self)
        local dt = self.dt
        dt.stale = false
        local rows, padding, height = {}, dt.padding, dt.itemHeight
        local pictures, checks = false, false
        for i, item in ipairs(dt.items) do
            rows[i] = { item = item }
            pictures, checks = pictures or item.image, checks or item.checked ~= nil and not separator(item)
        end
        dt.rows = rows
        local iconW = dgsResolvePair(dt.itemIconSize, height, height)
        dt.checkRoom, dt.iconRoom = checks and height or 0, pictures and iconW + 4 or 0
        local offset = dt.itemTextOffset[2] and 0 or dt.itemTextOffset[1]
        if dt.bar then
            local x = padding[1]
            for _, row in ipairs(rows) do
                row.from = x
                row.size = separator(row.item) and dt.separatorGap or self:measureText(row.item, row.item.text) + offset * 2 + (row.item.image and iconW + 4 or 0)
                x = x + row.size
            end
            dt.span = dt.autoWidth and x + padding[1] or nil
            self:setSize(dt.span, height + padding[2] * 2)
            return
        end
        local y, widest, right = padding[2], 0, 0
        for _, row in ipairs(rows) do
            local item, gap, size = row.item, dt.itemGap / 2, height
            if separator(item) then
                gap = dt.separatorGap / 2
                if item.text == nil then size = dt.separatorHeight end
            end
            row.from, row.size = y + gap, size
            y = y + gap + size + gap
            if dt.autoWidth then
                widest = max(widest, item.text and self:measureText(item, item.text) or 0)
                right = max(right, item.shortcut and self:measureText(item, item.shortcut) + offset or 0, item.children[1] and height or 0)
            end
        end
        self:setSize(dt.autoWidth and floor(widest + right + offset * 2 + dt.checkRoom + dt.iconRoom + padding[2] * 2 + 0.5) or nil, y + padding[2])
    end,

    getPixelSize = function(self)
        if self.dt.stale then self:arrange() end
        return dgsElement2D.getPixelSize(self)
    end,
    update = function(self)
        if self.dt.stale then self:arrange() end
        dgsElement2D.update(self)
        if gElementState.hovered == self then
            self.dt.hoverStale = true       -- The mouse did not move but the content below may have changed: re-check next frame
            dgsRequestFrame(self)
        end
    end,
    onFrame = function(self)
        if not self.dt.hoverStale then return end
        self.dt.hoverStale = false
        self:updateHover()
    end,

    -- ==================== Open and collapse ====================

    -- Without a position, open next to the mouse; flip left/up when it does not fit
    show = function(self, x, y)
        local dt = self.dt
        self:setVisible(true)
        if x and y then
            self:setPosition(x, y)
        else
            local w, h = self:getPixelSize()
            local mx, my = gInputState.mousePos.x, gInputState.mousePos.y
            local roomW, roomH = self:getRoom()
            if mx + w > roomW and mx >= w then mx = mx - w end
            if my + h > roomH then my = max(0, my >= h and my - h or roomH - h) end
            dgsUpdateDirtyElements()
            self:setScreenPosition(mx, my)
        end
        dgsRaiseElement(self)
        dgsSetFocusedElement(self)
        dt.preSelect = -1
        return true
    end,

    hide = function(self)
        local dt = self.dt
        if not dt.visible then return true end
        self:clean()
        self:setVisible(false)
        dt.preSelect = -1
        if self:hasFocus() then dgsSetFocusedElement(self.parent) end
        return true
    end,

    -- Collapse the next level
    clean = function(self)
        local dt = self.dt
        local sub = dt.subMenu
        dt.subMenu, dt.openItem = nil, nil
        if not sub or not sub.dt.valid then return true end
        if sub:hasFocus() then dgsSetFocusedElement(self) end       -- If focus is inside the next level, take it back first, otherwise the whole menu collapses
        if sub.dt.valid then sub:destroy() end
        return true
    end,

    open = function(self, row)
        local dt, item = self.dt, row.item
        self:clean()
        local w, h = self:getPixelSize()
        local sub = dgsMenu(self, 0, 0, not dt.autoWidth and w or nil, 0, self)
        sub.dt.items, sub.dt.stale = item.children, true
        dt.subMenu, dt.openItem = sub, item
        local sw, sh = sub:getPixelSize()
        local left, top = dt.cache.exactX, dt.cache.exactY
        local roomW, roomH = self:getRoom()
        local x, y = w, row.from - dt.padding[2]
        if dt.bar then
            x, y = row.from, h
            if left + x + sw > roomW then x = max(-left, roomW - left - sw) end
            if top + y + sh > roomH and top >= sh then y = -sh end
        else
            if left + x + sw > roomW and left >= sw then x = -sw end
            if top + y + sh > roomH then y = max(-top, roomH - top - sh) end
        end
        sub:setPosition(x, y)
    end,

    -- How much room is available: the screen, or the containing 3D panel/canvas. Canvas uses its resolution:
    -- A scale pane's dt.size is its size on screen, not the canvas size inside.
    getRoom = function(self)
        local surface = dgsFindSurface(self)
        if surface then return surface:getResolution() end
        return guiGetScreenSize()
    end,

    hasFocus = function(self)
        local element = gElementState.focused
        while element do
            if element == self then return true end
            element = element.parent
        end
        return false
    end,
    onFocusChange = function(self, focused)
        local dt = self.dt
        if focused or dt.root ~= self then return end
        if not dt.bar then self:hide() return end
        dt.unfolded = false
        self:clean()
        dt.preSelect = -1
    end,

    -- ==================== Mouse ====================

    rowAt = function(self, x, y)
        local dt = self.dt
        local cache = dt.cache
        local at = dt.bar and x - cache.position.x or y - cache.position.y
        for i = #dt.rows, 1, -1 do
            local row = dt.rows[i]
            if at >= row.from and at <= row.from + row.size and not separator(row.item) and not row.item.disabled then return row end
        end
    end,

    updateHover = function(self, gone)
        local dt = self.dt
        if gone and dt.subMenu then return end          -- The mouse went to the next level; this item stays highlighted
        local row = not gone and gCursorShowing and gElementState.hovered == self and self:rowAt(gInputState.mousePos.x, gInputState.mousePos.y)
        local id = row and row.item.id or -1
        if id == dt.preSelect then return end
        dt.preSelect = id
        self:markPaint()
        self:clean()
        if row and expandable(row.item) and (not dt.bar or dt.unfolded) then self:open(row) end
        dgsTriggerEvent("onDgsMenuHover", dt.root, self.dt.element, id, row and row.from or -1)
    end,
    onMouseEnter = function(self) self:updateHover() end,
    onMouseMove = function(self) self:updateHover() end,
    onMouseLeave = function(self) self:updateHover(true) end,

    onMouseDown = function(self, button, x, y)
        local dt = self.dt
        if not dt.bar or not dgsIsButtonAllowed(self, button) then return end
        local row = self:rowAt(x, y)
        local close = dt.openItem and (not row or row.item == dt.openItem)
        dt.unfolded = not close and row ~= nil
        if close then self:clean() elseif row and expandable(row.item) then self:open(row) end
        self:markPaint()
    end,

    onClick = function(self)
        local dt = self.dt
        local menu, item = dt.root, dt.tree.map[dt.preSelect]
        dgsTriggerEvent("onDgsMenuSelect", menu, dt.element, dt.preSelect)
        if not item or item.children[1] then return end
        if type(item.callback) == "function" then item.callback(item, item.id) end
        if not menu.dt.valid then return end
        if menu.dt.bar then
            menu.dt.unfolded = false
            menu:clean()
            if gElementState.hovered ~= menu then menu.dt.preSelect = -1 end
            menu:markPaint()
        elseif menu.dt.autoHide then
            menu:hide()
        end
    end,

    -- ==================== Drawing ====================

    render = function(self)
        local dt = self.dt
        local cache = dt.cache
        local alpha, postGUI = cache.alpha, dt.postGUI
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local padding, bar = dt.padding, dt.bar
        dgsDrawFill(dt.bgImage or nil, x, y, w, h, applyColorAlpha(dt.bgColor, alpha), postGUI)

        local wide = w - padding[2] * 2
        local offset = dt.itemTextOffset[2] and dt.itemTextOffset[1] * w or dt.itemTextOffset[1]
        local arrow = dt.arrowOffset and (dt.arrowOffset[2] and dt.arrowOffset[1] * w or dt.arrowOffset[1]) or 0
        local iconW, iconH = dgsResolvePair(dt.itemIconSize, dt.itemHeight, dt.itemHeight)
        local shiftX, shiftY = dgsResolvePair(dt.itemIconOffset, dt.itemHeight, dt.itemHeight)
        local grey = applyColorAlpha(dgsPickState(dt.separatorTextColor, 1), alpha)
        local o = { L = -EVERYWHERE, T = -EVERYWHERE, R = EVERYWHERE, B = EVERYWHERE, alpha = alpha, postGUI = postGUI, parsed = {}, shadow = dt.shadow }

        for _, row in ipairs(dt.rows) do
            local item = row.item
            local left, top, width, height = x + padding[1], y + row.from, wide, row.size
            if bar then left, top, width, height = x + row.from, y + padding[2], row.size, dt.itemHeight end
            self:itemStyle(item, o)
            if separator(item) then
                if item.text ~= nil then
                    o.color = dgsPickState(dt.separatorTextColor, 1)
                    items.drawText(dt, item.text, left + offset, top, left + offset + width, top + height, o)
                elseif not bar then
                    local line = dt.separatorLine
                    local k = line[3] and width or 1
                    dgsDrawFill(nil, left + line[1] * k, top, (line[2] - line[1]) * k, height, grey, postGUI)
                end
            else
                local state = (dt.preSelect == item.id or dt.openItem == item) and 2 or 1
                local color = item.disabled and dgsPickState(dt.separatorTextColor, 1) or dgsPickState(item.color or dt.itemTextColor, state)
                dgsDrawFill(dgsPickState(dt.itemImage, state) or nil, left, top, width, height, applyColorAlpha(dgsPickState(dt.itemColor, state), alpha), postGUI)
                local textX = left + offset
                if dt.checkRoom > 0 and not bar then
                    if item.checked then self:drawTick(textX, top, dt.itemHeight, applyColorAlpha(color, alpha)) end
                    textX = textX + dt.checkRoom
                end
                if item.image then
                    items.drawImage(item.image, textX + shiftX, top + (height - iconH) / 2 + shiftY, iconW, iconH, o.L, o.T, o.R, o.B, alpha, postGUI)
                end
                if item.image or not bar then textX = textX + dt.iconRoom end
                o.color = color
                items.drawText(dt, item.text, textX, top, textX + width, top + height, o)
                local right, middle = x + w - padding[1] + arrow, top + floor((height - dgsFontHeight(o.font, o.sy)) / 2)
                if not bar and item.children[1] then
                    dgsDrawShadowedText(">", right, middle, right, middle, applyColorAlpha(color, alpha), o.sx, o.sy, o.font, "right", "top",
                        false, false, postGUI, false, false, dt.shadow, alpha)
                elseif not bar and item.shortcut then
                    right = left + width - offset
                    dgsDrawShadowedText(item.shortcut, right, middle, right, middle, grey, o.sx, o.sy, o.font, "right", "top",
                        false, false, postGUI, false, false, dt.shadow, alpha)
                end
            end
        end
        dt.parsed = o.parsed
    end,

    -- Draw a check mark with two strokes instead of a font glyph
    drawTick = function(self, x, y, size, color)
        local postGUI, thick = self.dt.postGUI, max(1, size / 10)
        dxDrawLine(x + size * 0.12, y + size * 0.52, x + size * 0.32, y + size * 0.72, color, thick, postGUI)
        dxDrawLine(x + size * 0.32, y + size * 0.72, x + size * 0.70, y + size * 0.30, color, thick, postGUI)
    end,
}
items.addTo(dgsMenu)
dgsPlainMethods(dgsMenu, nil, "itemHeight", "autoHide")

dgsOnTranslationUpdate["dgs-menu"] = function(self) if self.dt.root == self then self:retranslateItems() end end

-- Old itemData structure: [-7]..[0] are color code, size, color, selectable, command, text, id, parent id; 1, 2, ... are the next level
local function asLegacy(list, above)
    local out = {}
    for i, item in ipairs(list) do
        local one = asLegacy(item.children, item.id)
        one[-7], one[-6], one[-5], one[-4] = item.coded, item.scaleX and { item.scaleX, item.scaleY } or nil, item.color, not item.disabled
        one[-3], one[-2], one[-1], one[0] = item.command, item.text, item.id, above
        out[i] = one
    end
    return out
end
local function handleOf(key)
    return { readOnly = true, onGet = function(self)
        local other = self.dt[key]
        return other and other ~= self and other.dt.element or nil
    end }
end

local layout = {}
for _, name in ipairs({ "itemHeight", "itemGap", "itemTextOffset", "itemTextSize", "itemIconSize", "padding", "separatorHeight", "separatorGap", "colorCoded" }) do
    layout[name] = { plain = "paint", changed = function(self) self:itemsChanged() end }
end
dgsRegisterProperties("dgs-menu", dgsMergeProperties(
    dgsPlainProperties("paint", "bgColor", "bgImage", "itemColor", "itemImage", "itemTextColor", "itemIconOffset", "separatorTextColor",
        "separatorLine", "arrowOffset", "shadow"),
    dgsPlainProperties("none", "autoHide"), layout, {
        font = { onSet = function(self, font) self:setFont(font) self:itemsChanged() end, onGet = function(self) return dgsFont.real(self.dt.font) end, dirty = false },
        preSelect = { readOnly = true, onGet = function(self) return self.dt.preSelect end },
        subMenu = handleOf("subMenu"), rootMenu = handleOf("root"),
        itemData = { readOnly = true, onGet = function(self) return asLegacy(self.dt.items, 0) end },
    }))

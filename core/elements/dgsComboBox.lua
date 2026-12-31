--[[
================================================================================
DGS4 combo box
================================================================================

  local combo = dgsComboBox(parent, x, y, width, height, "Please select")
  combo:addItem("Apple")   combo:addItem({ { image = tex, w = 16, h = 16 }, { text = " Banana" } })
  combo:setSelectedItem(2)
  combo:setEditEnabled(true)            the left side becomes an input field you can type in

Made of three parts: the button on the right (buttonLen wide, with an arrow), the text field on the left, and the expanded list.
The list is a real child element (dgsComboBoxList); hidden and not laid out when collapsed; the scrollbar and smooth scrolling use the scroll pane setup,
and individual rows use listItems.lua. Collapses on focus loss.

Events: onDgsComboBoxStateChange(expand or not)   cancellable
      onDgsComboBoxSelect(selected, previously selected)
]]

local floor, max, min = math.floor, math.max, math.min

local items = dgsNeed("dgsListItems")
local EVERYWHERE = 1e6

-- ==================== Expanded list ====================

dgsNeed("dgsScrollPane")
class "dgsComboBoxList" { extends = { dgsScrollPane },
    dgsComboBoxList = function(self, combo)
        self:initScrollArea("dgs-combobox-Box", "combobox")
        local dt = self.dt
        dt.combo, dt.hoverRow = combo, -1
        dt.parsed, dt.clip, dt.wordBreak = {}, false, false
        dt.visible = false
        self:setPosition(0, 1, true)
        self:setSize(1, 3, true)
        self:setParent(combo)
        return self
    end,

    onChildLayout = function() end,

    update = function(self)
        local dt = self.dt
        dgsElement2D.update(self)
        self:configure()
        if not gLiveElements[self] then dt.verticalMoveOffset = select(2, self:targetOffset()) end
        self:applyOffset()
        self:updateChildren(false)
        self:hoverChanged()
    end,

    configure = function(self)
        local dt, c = self.dt, self.dt.combo.dt
        local w, h = dt.cache.exactW, dt.cache.exactH
        local whole, thick, bar = #c.items * c.itemHeight, c.scrollBarThick, dt.scrollbars[1]
        local shown = whole > h
        if c.scrollBarState ~= nil then shown = c.scrollBarState and true or false end
        dt.viewH, dt.viewW = h, w - (shown and thick or 0)
        self:setRoom(0, max(0, whole - h))
        bar:setVisible(shown)
        bar:setPosition(c.scrollBarAlignment == "left" and 0 or w - thick, 0)
        bar:setSize(thick, h)
        self:fitBar(bar, h, whole, dt.maxY, nil, c.scrollSize)
    end,

    applyOffset = function(self)
        local dt = self.dt
        local y = floor(dt.verticalMoveOffset)
        if y == dt.shift then return end
        dt.shift = y
        self:markPaint()
        self:hoverChanged()
    end,

    onBarMoved = function(self, bar, old)
        self.dt.moveTick = getTickCount()
        dgsRequestFrame(self)
        dgsTriggerEvent("onDgsElementScroll", self.dt.combo, bar.dt.element, bar:getScrollPosition(), old)
    end,

    -- ---------- Mouse ----------

    -- When items do not fill the list, empty space below does not count
    isHit = function(self, x, y)
        local cache, c = self.dt.cache, self.dt.combo.dt
        local left, top = cache.position.x, cache.position.y
        return x >= left and y >= top and x < left + cache.size.w and y < top + min(cache.size.h, #c.items * c.itemHeight)
    end,

    updateHover = function(self, gone)
        local dt, c = self.dt, self.dt.combo.dt
        local row = -1
        if not gone and gCursorShowing and gElementState.hovered == self then
            row = floor((gInputState.mousePos.y - dt.cache.position.y - (dt.shift or 0)) / c.itemHeight) + 1
            if row < 1 or row > #c.items then row = -1 end
        end
        if row == dt.hoverRow then return end
        dt.hoverRow = row
        self:markPaint()
    end,
    -- The mouse did not move but the items under it changed: re-check next frame
    hoverChanged = function(self)
        if self.dt.hoverRow == -1 and gElementState.hovered ~= self then return end
        self.dt.hoverStale = true
        dgsRequestFrame(self)
    end,
    onFrame = function(self, now)
        dgsScrollPane.onFrame(self, now)
        if not self.dt.hoverStale then return end
        self.dt.hoverStale = false
        self:updateHover()
    end,
    onMouseEnter = function(self) self:updateHover() end,
    onMouseMove = function(self) self:updateHover() end,
    onMouseLeave = function(self) self:updateHover(true) end,
    onMouseDown = function(self, button)
        if not dgsIsButtonAllowed(self, button) then return end
        self:updateHover()
        self.dt.combo:pick(self.dt.hoverRow)
    end,

    -- ---------- Drawing ----------

    render = function(self)
        local dt, combo = self.dt, self.dt.combo
        local c, cache = combo.dt, dt.cache
        local alpha, postGUI = cache.alpha, dt.postGUI
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local rowHeight, padding = c.itemHeight, c.itemTextPadding
        local o = { L = x, T = y, R = x + w, B = y + h, alpha = alpha, postGUI = postGUI, parsed = {}, shadow = c.shadow, wordBreak = dt.wordBreak, multiline = true }
        local origin = y + (dt.shift or 0)
        for i = max(1, floor((y - origin) / rowHeight) + 1), min(#c.items, math.ceil((y + h - origin) / rowHeight)) do
            local item, top = c.items[i], origin + (i - 1) * rowHeight
            local state = i == c.select and 3 or i == dt.hoverRow and 2 or 1
            dgsDrawClippedFill(dgsPickState(item.bgImage or c.itemImage, state) or nil, x, top, w, rowHeight, o.L, o.T, o.R, o.B,
                applyColorAlpha(dgsPickState(item.bgColor or c.itemColor, state), alpha), postGUI)
            items.drawImage(item.image, x, top, dt.viewW, rowHeight, o.L, o.T, o.R, o.B, alpha, postGUI)
            o.color = dgsPickState(item.color or c.itemTextColor, state)
            items.drawText(dt, item.text, x + padding[1], top, x + w - padding[2], top + rowHeight, combo:itemStyle(item, o))
        end
        dt.parsed = o.parsed
    end,
}

-- ==================== Combo box ====================

class "dgsComboBox" { extends = { dgsElement2D },
    dgsComboBox = function(self, parent, x, y, w, h, caption)
        dgsElement2D.dgsElement2D(self, "dgs-combobox")
        local style = self:useStyle("combobox")
        local dt, owner = self.dt, self.dt.styleOwner
        dt.items, dt.select, dt.parsed = {}, -1, {}
        dt.color = { style.color[1], style.color[2], style.color[3] }
        dt.image = dgsStyleImages(style, owner, "image")
        dt.bgColor, dt.bgImage = style.bgColor or false, dgsCreateTextureFromStyle(nil, owner, style.bgImage) or false
        dt.textColor, dt.textSize = style.textColor, { style.textSize[1], style.textSize[2] }
        dt.textPadding, dt.textOffset = style.textPadding, { 0, 0, false }
        dt.textBox, dt.buttonLen, dt.textBoundingBoxIncludeArrow = true, { 1, true }, false
        dt.alignment, dt.clip, dt.wordBreak, dt.colorCoded = { "left", "center" }, false, false, false
        dt.arrow = dgsCreateTextureFromStyle(nil, owner, style.arrow) or false
        dt.ownArrow = dt.arrow                      -- One per combo box, deleted together on removal
        dt.arrowSize, dt.arrowSettings = { 1, 1, true }, style.arrowSettings or { 0.3, 0.15, 0.04 }
        dt.arrowColor, dt.arrowOutSideColor = style.arrowColor, style.arrowOutSideColor
        dt.itemColor = { style.itemColor[1], style.itemColor[2], style.itemColor[3] }
        dt.itemImage = dgsStyleImages(style, owner, "itemImage")
        dt.itemTextColor, dt.itemTextSize = style.itemTextColor, { style.itemTextSize[1], style.itemTextSize[2] }
        dt.itemTextPadding, dt.itemAlignment, dt.itemHeight = style.itemTextPadding, { "left", "center" }, style.itemHeight
        dt.scrollBarThick, dt.scrollBarAlignment, dt.scrollSize = style.scrollBarThick or 15, "right", 20
        dt.autoHideAfterSelected = style.autoHideAfterSelected ~= false
        dt.listState, dt.listStateAnim = -1, -1     -- 1 expanded, -1 collapsed; the latter is where the arrow has rotated to
        dt.viewCount, dt.captionEdit, dt.autoSort = false, false, false
        dt.caption = ""
        dt.childOutsideHit = true
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 150, h or 30)
        dt.myBox = dgsComboBoxList(self)
        dt.scrollbar = dt.myBox.dt.scrollbars[1]
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if caption then self:setCaptionText(caption) end
        return self
    end,

    destroy = function(self)
        if isElement(self.dt.ownArrow) then destroyElement(self.dt.ownArrow) end
        return dgsElement2D.destroy(self)
    end,

    -- ---------- Layout ----------

    -- How wide the right button is. Without a text field the whole thing is the button
    getButtonWidth = function(self, w, h)
        if not self.dt.textBox then return w end
        return dgsResolveLength(self.dt.buttonLen, h)
    end,

    update = function(self)
        local dt = self.dt
        if dt.sortPending then dt.sortPending = false; self:sort() end
        dgsElement2D.update(self)
        local edit = dt.captionEdit
        if edit then
            local w, h = dt.cache.exactW, dt.cache.exactH
            edit:setSize(w - self:getButtonWidth(w, h), h)
            edit:setVisible(dt.textBox and true or false)
        end
    end,

    itemsChanged = function(self, structure)
        local dt = self.dt
        if structure and dt.autoSort then dt.sortPending = true end
        self:markDirty()
        dt.myBox:markDirty()
        self:markItems()
    end,
    markItems = function(self)
        self:markPaint()
        self.dt.myBox:markPaint()
    end,
    getItemRoom = function(self) return self.dt.cache.exactW, self.dt.itemHeight end,

    -- ---------- Expand and collapse ----------

    setState = function(self, open)
        local dt = self.dt
        local state = open and 1 or -1
        if dt.listState == state then return true end
        dt.listState = state
        if not dgsTriggerEvent("onDgsComboBoxStateChange", self, open and true or false) then
            if dt.valid then dt.listState = -state end
            return false
        end
        if not dt.valid or dt.listState ~= state then return true end
        dt.myBox:setVisible(open and true or false)
        if open then
            dgsRaiseElement(self)
            dgsSetFocusedElement(dt.myBox)
        end
        dgsRequestFrame(self)
        return true
    end,
    getState = function(self) return self.dt.listState == 1 end,

    onFocusChange = function(self, focused)
        if not focused then self:setState(false) end
    end,

    onMouseDown = function(self, button)
        if dgsIsButtonAllowed(self, button) then self:setState(self.dt.listState ~= 1) end
    end,

    -- The arrow finishes rotating in 0.4 seconds
    onFrame = function(self, now)
        local dt = self.dt
        local step = (now - (dt.arrowTick or now - 1000 / 60)) * 0.0048 * dt.listState
        dt.arrowTick = now
        dt.listStateAnim = max(-1, min(1, dt.listStateAnim + step))
        if dt.listStateAnim ~= dt.listState then dgsRequestFrame(self) else dt.arrowTick = nil end
        self:markPaint()
    end,

    -- ---------- Selection ----------

    -- Item i clicked in the list; -1 means empty space
    pick = function(self, i)
        local dt = self.dt
        local old = dt.select
        dt.select = i
        self:showSelected()
        if dt.autoHideAfterSelected then self:setState(false) end
        if dt.valid then dgsTriggerEvent("onDgsComboBoxSelect", self, i, old) end
    end,
    showSelected = function(self)
        local dt = self.dt
        local item = dt.items[dt.select]
        if dt.captionEdit then dt.captionEdit:setText(item and items.plainText(item.text) or "") end
        self:markItems()
    end,
    setSelectedItem = function(self, i)
        local dt = self.dt
        local count = #dt.items
        if type(i) ~= "number" or i ~= -1 and (i < 1 or i >= count + 1) then
            error(dgsGenAsrt(i, "dgsComboBoxSetSelectedItem", 2, "number", "-1,1~" .. count, type(i) == "number" and "Out Of Range" or nil), 3)
        end
        local old = dt.select
        dt.select = floor(i)
        self:showSelected()
        dgsTriggerEvent("onDgsComboBoxSelect", self, dt.select, old)
        return true
    end,
    getSelectedItem = function(self) return self.dt.select end,

    -- ---------- Text ----------

    setCaptionText = function(self, text)
        local dt = self.dt
        dt.caption = dgsTranslateSetText(self, text)
        if type(dt.caption) ~= "table" then dt.caption = tostring(dt.caption or "") end
        self:markPaint()
        return true
    end,
    getCaptionText = function(self) return self.dt.caption end,
    -- Text in the input field → the selected item → placeholder text
    getText = function(self)
        local dt = self.dt
        if dt.captionEdit then return dt.captionEdit:getText() end
        local item = dt.items[dt.select]
        return item and item.text or dt.caption
    end,

    setEditEnabled = function(self, enabled)
        local dt = self.dt
        if enabled and not dt.captionEdit then
            local edit = dgsEdit(self, 0, 0, 1, 1, self:getText())
            local e = edit.dt
            e.bgColor, e.bgColorBlur, e.padding = 0, 0, dt.textPadding
            e.alignment = { dt.alignment[1], dt.alignment[2] }
            dt.captionEdit = edit
        elseif not enabled and dt.captionEdit then
            dt.captionEdit:destroy()
            dt.captionEdit = false
        end
        self:markDirty()
        self:markPaint()
        return true
    end,
    getEditEnabled = function(self) return self.dt.captionEdit and true or false end,

    setTextSize = function(self, sx, sy)
        self.dt.textSize = { sx or 1, sy or sx or 1 }
        self:markPaint()
        return true
    end,

    -- ---------- Background of each item ----------

    -- Normal, hover, selected colors; if the last two are omitted they are the same
    setItemBackGroundColor = function(self, i, normal, hover, selected)
        self:checkItem(i).bgColor = type(normal) == "table" and normal or normal and { normal, hover or normal, selected or normal } or nil
        self:markItems()
        return true
    end,
    getItemBackGroundColor = function(self, i) return items.splitColors(self:checkItem(i).bgColor or self.dt.itemColor, true) end,
    setItemBackGroundImage = function(self, i, normal, hover, selected)
        self:checkItem(i).bgImage = { normal or false, hover or normal or false, selected or normal or false }
        self:markItems()
        return true
    end,
    getItemBackGroundImage = function(self, i)
        local images = self:checkItem(i).bgImage or self.dt.itemImage
        return images[1], images[2], images[3]
    end,

    -- ---------- Sorting ----------

    setSortFunction = function(self, method)
        items.setSortMethod(self, method, "dgsComboBoxSetSortFunction")
        if self.dt.autoSort then self:itemsChanged(true) end
        return true
    end,
    sort = function(self)
        local dt = self.dt
        if not dt.sortName and not dt.sortCustom then dt.sortName = "greaterLower" end
        local now = items.sort(self, dt.items, function(item) return items.plainText(item.text) end,
            function(item) return items.asLegacy(self, item) end)
        if now then dt.select = now[dt.select] or -1 end
        self:markItems()
        return true
    end,
    sortSetAutoSortEnabled = function(self, enabled)
        self.dt.autoSort = enabled and true or false
        if enabled then self:itemsChanged(true) end
        return true
    end,
    sortGetAutoSortEnabled = function(self) return self.dt.autoSort end,

    -- ---------- List size and scrolling ----------

    setBoxHeight = function(self, height, relative)
        if type(height) ~= "number" then error(dgsGenAsrt(height, "dgsComboBoxSetBoxHeight", 2, "number"), 3) end
        self.dt.boxHeight = { height, relative and true or false }
        return self.dt.myBox:setSize(function(_, width) return width end, relative and function(_, whole) return whole * height end or height)
    end,
    getBoxHeight = function(self, relative)
        dgsUpdateDirtyElements()
        local dt = self.dt
        local size = dt.boxHeight or { 3, true }
        local whole = dt.cache.exactH
        if size[2] == (relative and true or false) then return size[1] end
        return relative and size[1] / whole or size[1] * whole
    end,
    setViewCount = function(self, count)
        if count and type(count) ~= "number" then error(dgsGenAsrt(count, "dgsComboBoxSetViewCount", 2, "nil/number"), 3) end
        self.dt.viewCount = count or false
        if count then self:setBoxHeight(count * self.dt.itemHeight, false) end
        return true
    end,
    getViewCount = function(self) return self.dt.viewCount end,
    setItemHeight = function(self, height)
        self.dt.itemHeight = height
        if self.dt.viewCount then self:setViewCount(self.dt.viewCount) end
        self:itemsChanged()
        return true
    end,
    getItemHeight = function(self) return self.dt.itemHeight end,

    getScrollBar = function(self) return self.dt.scrollbar end,
    setScrollPosition = function(self, position)
        if position then self.dt.scrollbar:setScrollPosition(position) end
        return true
    end,
    getScrollPosition = function(self) return self.dt.scrollbar:getScrollPosition() end,
    setScrollBarState = function(self, state)
        self.dt.scrollBarState = state
        self:itemsChanged()
        return true
    end,
    getScrollBarState = function(self) return self.dt.scrollBarState end,

    -- ---------- Drawing ----------

    render = function(self)
        local dt = self.dt
        local cache = dt.cache
        local alpha, postGUI = cache.alpha, dt.postGUI
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local state = dgsGetElementState(self)
        local color = applyColorAlpha(dgsDisabledColor(self, dgsPickState(dt.color, state)), alpha)
        local button = self:getButtonWidth(w, h)
        local box = w - button
        dgsDrawFill(dgsPickState(dt.image, state) or nil, x + box, y, button, h, color, postGUI)
        dgsDrawFill(dt.bgImage or nil, x, y, box, h, dt.bgColor and applyColorAlpha(dt.bgColor, alpha) or color, postGUI)
        self:drawArrow(x + box, y, button, h, alpha, postGUI)
        if not dt.textBox or dt.captionEdit then return end

        local item = dt.items[dt.select]
        local padding = dt.itemTextPadding
        local dx, dy = dgsResolvePair(dt.textOffset, w, h)
        local o = { L = -EVERYWHERE, T = -EVERYWHERE, R = EVERYWHERE, B = EVERYWHERE, alpha = alpha, postGUI = postGUI, parsed = {},
            shadow = dt.shadow, wordBreak = dt.wordBreak, multiline = true }
        if item then
            items.drawImage(item.image, x, y, box, h, o.L, o.T, o.R, o.B, alpha, postGUI)
            self:itemStyle(item, o)
            o.color = dgsPickState(item.color or dt.itemTextColor, 1)
        else
            o.font, o.sx, o.sy = dgsGetElementFont(self), dt.textSize[1], dt.textSize[2] or dt.textSize[1]
            o.coded, o.color = dt.colorCoded, dt.textColor
        end
        o.align, o.valign = dt.alignment[1], dt.alignment[2]
        items.drawText(dt, item and item.text or dt.caption, x + padding[1] + dx, y + dy,
            x + (dt.textBoundingBoxIncludeArrow and w or box) - padding[2] + dx, y + h + dy, o)
        dt.parsed = o.parsed
    end,

    -- When the arrow is a shader, the expand amount is passed to it directly; if it is an image, rotate it 180 degrees
    drawArrow = function(self, x, y, w, h, alpha, postGUI)
        local dt = self.dt
        local arrow, size = dt.arrow, dt.arrowSize
        if not arrow then return end
        local aw, ah = dgsResolvePair(size, w, h)
        local ax, ay = x + (w - aw) / 2, y + (h - ah) / 2
        if isElement(arrow) and getElementType(arrow) == "shader" then
            local set = arrow == dt.ownArrow and dgsSetShaderValueNow or dxSetShaderValue      -- Shared by several combo boxes; must be set again every frame
            local settings = dt.arrowSettings
            if settings then
                set(arrow, "width", settings[1])
                set(arrow, "height", settings[2] * dt.listStateAnim)
                set(arrow, "linewidth", settings[3])
            end
            local r, g, b, a = fromcolor(dt.arrowColor, true)
            set(arrow, "_color", r, g, b, a * alpha)
            r, g, b, a = fromcolor(dt.arrowOutSideColor, true)
            set(arrow, "ocolor", r, g, b, a * alpha)
            dgsDrawFill(arrow, ax, ay, aw, ah, 0xFFFFFFFF, postGUI)
        else
            dgsDrawFill(arrow, ax, ay, aw, ah, applyColorAlpha(dt.arrowColor, alpha), postGUI, 90 * dt.listStateAnim - 90)
        end
    end,
}
items.addTo(dgsComboBox)

dgsOnTranslationUpdate["dgs-combobox"] = function(self)
    self:retranslateItems()
    if self.dt._translation_text then self:setCaptionText(self.dt._translation_text) end
end

-- The name used by earlier dgs4
local OLD_NAMES = {
    setSelectedIndex = "setSelectedItem", getSelectedIndex = "getSelectedItem", setExpanded = "setState", isExpanded = "getState",
    setEditable = "setEditEnabled", isEditable = "getEditEnabled", setDropDownHeight = "setBoxHeight", getDropDownHeight = "getBoxHeight",
}
for old, name in pairs(OLD_NAMES) do dgsComboBox[old] = dgsComboBox[name] end

dgsPlainMethods(dgsComboBox, "paint", "textColor", "arrowColor", "bgColor", "itemTextColor", "alignment", "itemAlignment", "colorCoded")
dgsThreeStateMethods(dgsComboBox, "color", "image")          -- setItemColor, setItemImage are for a single item

local function repaint(self) self:markItems() end
local function place(self) self:itemsChanged() end
local function watched(changed, ...)
    local list = dgsPlainProperties("paint", ...)
    for _, entry in pairs(list) do entry.changed = changed end
    return list
end

dgsRegisterProperties("dgs-combobox", dgsMergeProperties(
    dgsPlainProperties("paint", "color", "image", "bgColor", "bgImage", "textColor", "textSize", "textOffset", "textBoundingBoxIncludeArrow",
        "alignment", "clip", "wordBreak", "arrow", "arrowSize", "arrowColor", "arrowOutSideColor", "arrowSettings"),
    watched(repaint, "itemColor", "itemImage", "itemTextColor", "itemTextSize", "itemTextPadding", "itemAlignment", "colorCoded", "shadow", "font"),
    watched(place, "scrollBarThick", "scrollBarAlignment", "scrollBarState", "scrollSize", "textBox", "buttonLen", "textPadding"),
    dgsPlainProperties("none", "autoHideAfterSelected", "autoSort"), {
        caption = { onSet = function(self, text) self:setCaptionText(text) end, onGet = function(self) return self.dt.caption end, dirty = false },
        text = { onSet = function(self, text) self:setCaptionText(text) end, onGet = function(self) return self:getText() end, dirty = false },
        select = { onSet = function(self, i) self.dt.select = i; self:showSelected() end, onGet = function(self) return self.dt.select end, dirty = false },
        itemHeight = { onSet = function(self, height) self:setItemHeight(height) end, onGet = function(self) return self.dt.itemHeight end, dirty = false },
        viewCount = { onSet = function(self, count) self:setViewCount(count) end, onGet = function(self) return self.dt.viewCount end, dirty = false },
        moveHardness = { onSet = function(self, value) self.dt.myBox.dt.moveHardness = value end,
            onGet = function(self) return self.dt.myBox.dt.moveHardness end, dirty = false },
        listState = { onSet = function(self, state) self:setState(state == 1 or state == true) end, onGet = function(self) return self.dt.listState end, dirty = false },
        sortFunction = { onSet = function(self, method) self:setSortFunction(method) end,
            onGet = function(self) return self.dt.sortName or self.dt.sortCustom end, dirty = false },
        myBox = { readOnly = true, onGet = function(self) return self.dt.myBox.dt.element end },
        scrollbar = { readOnly = true, onGet = function(self) return self.dt.scrollbar.dt.element end },
        captionEdit = { readOnly = true, onGet = function(self) return self.dt.captionEdit and self.dt.captionEdit.dt.element end },
        itemData = { readOnly = true, onGet = function(self)
            local out = {}
            for i, item in ipairs(self.dt.items) do out[i] = items.asLegacy(self, item) end
            return out
        end },
    }))
dgsRegisterProperties("dgs-combobox-Box", dgsPlainProperties("paint", "clip", "wordBreak"))

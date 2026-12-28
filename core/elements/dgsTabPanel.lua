--[[
================================================================================
DGS4 tab panel
================================================================================

  local panel = dgsTabPanel(parent, x, y, w, h)
  local tab = panel:addTab("First page")
  dgsButton(tab, 10, 10, 100, 30, "…")          put things inside the tab; coordinates start below the tab header

Three kinds of elements:
  dgsTabPanel   the whole panel. It manages header height, spacing, alignment and scroll position
  dgsTab        one page. When not selected it and its contents are hidden, not laid out, not drawn
  tab header    internal part drawn in a clip strip. Clicking it clicks that page: the event's element is the dgsTab

  tabHeight / tabMinWidth / tabMaxWidth / tabPadding / tabGapSize / tabOffset   { value, is ratio of panel }
  tabAlignment   headers align "left", "center" or "right"
  showPos        where headers scroll to when too many fit, 0 to 1. Changes when the wheel scrolls over headers
  tabColor / tabImage / textColor   { normal, hover, selected }; the tab's own wins, otherwise the panel's

Switching pages fires onDgsTabPanelTabSelect (panel) and onDgsTabSelect (new page), both with arguments new index, old index, new page, old page.
]]

local max, min, floor = math.max, math.min, math.floor

-- The tab's own → the panel's, selected by state
local function pick(own, inherited, state)
    if type(own) == "table" then own = own[state] end
    if own ~= nil and own ~= false then return own end
    return dgsPickState(inherited, state)
end

local function inherit(own, inherited)
    if own ~= nil then return own end
    return inherited
end

-- ==================== Tab headers ====================

-- The strip holding headers; clipped to the panel
class "dgsTabStrip" { extends = { dgsElement2D },
    noLifeEvents = true,       -- DGS 3 did not have this part; it does not fire onDgsCreate/onDgsDestroy
    dgsTabStrip = function(self, panel)
        dgsElement2D.dgsElement2D(self, "dgs-tabstrip")
        self.dt.internalPart = true
        self:setParent(panel)
        return self
    end,
    layout = function(self)
        local changed, onlyMoved = dgsElement2D.layout(self)
        local c = self.dt.cache
        local clip = c.clip
        if not clip then clip = {}; c.clip = clip; gTreeChanged = true end
        clip[1], clip[2] = c.position.x, c.position.y
        clip[3], clip[4] = clip[1] + c.size.w, clip[2] + c.size.h
        return changed, onlyMoved
    end,
    isHit = function(self, x, y)            -- Empty space counts as the panel; only headers count as the tab page
        local clip = self.dt.cache.clip
        return clip and x >= clip[1] and y >= clip[2] and x < clip[3] and y < clip[4]
    end,
    render = function() end,
}

class "dgsTabHeader" { extends = { dgsElement2D },
    noLifeEvents = true,
    dgsTabHeader = function(self, strip, tab)
        dgsElement2D.dgsElement2D(self, "dgs-tabheader")
        local dt = self.dt
        dt.internalPart, dt.eventTarget = true, tab
        dt.alignment = { "center", "center" }
        self:setParent(strip)
        return self
    end,

    render = function(self)
        local dt = self.dt
        local tab, panel = dt.eventTarget, dt.eventTarget.parent
        local t, p, c = tab.dt, panel.dt, dt.cache
        local x, y, w, h, alpha = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha
        local state = panel:getActiveTab() == tab and 3 or gElementState.hovered == tab and 2 or 1
        local color = dgsDisabledColor(panel, pick(t.tabColor, p.tabColor, state) or 0)
        dgsDrawFill(pick(t.tabImage, p.tabImage, state), x, y, w, h, applyColorAlpha(color, alpha), p.postGUI)
        -- Text borrows the shared draw function; unset settings follow the panel
        dt.text, dt.textSize, dt.font = t.text, t.textSize, tab:getFont()
        dt.colorCoded, dt.shadow = inherit(t.colorCoded, p.colorCoded), inherit(t.shadow, p.shadow)
        dt.clip, dt.wordBreak, dt.postGUI = inherit(t.clip, p.clip), inherit(t.wordBreak, p.wordBreak), p.postGUI
        dgsDrawElementText(self, x, y, w, h, pick(t.textColor, p.textColor, state) or 0xFFFFFFFF, alpha)
        self:drawIcon(tab, state, x, y, w, h, alpha)
    end,

    drawIcon = function(self, tab, state, x, y, w, h, alpha)
        local t = tab.dt
        local image = dgsPickState(t.iconImage, state)
        if not image then return end
        local size, line = t.iconSize, dxGetFontHeight(t.textSize[2] or t.textSize[1], tab:getFont())
        local iw, ih = size[1], size[2]
        if size[3] then iw, ih = line * iw, line * ih end
        local half = (t.text ~= "" and dgsMeasureElementText(self) or 0) / 2
        local ix = t.iconDirection == "right" and x + w / 2 + half + t.iconOffset or x + w / 2 - half - t.iconOffset - iw
        dgsDrawFill(image, floor(ix), floor(y + (h - ih) / 2), iw, ih, applyColorAlpha(dgsPickState(t.iconColor, state), alpha), tab.parent.dt.postGUI)
    end,
}

-- ==================== One page ====================

class "dgsTab" { extends = { dgsElement2D },
    dgsTab = function(self, panel, text)
        dgsElement2D.dgsElement2D(self, "dgs-tab")
        local style, owner = self:useStyle("tab")
        local dt = self.dt
        dt.textColor, dt.textSize = style.textColor, { style.textSize[1], style.textSize[2] }
        dt.tabColor = style.tabColor and { style.tabColor[1], style.tabColor[2], style.tabColor[3] } or {}
        local images = style.tabImage
        dt.tabImage = images and { dgsCreateTextureFromStyle(nil, owner, images[1]), dgsCreateTextureFromStyle(nil, owner, images[2]),
            dgsCreateTextureFromStyle(nil, owner, images[3]) } or {}
        dt.iconColor, dt.iconDirection, dt.iconOffset, dt.iconSize = 0xFFFFFFFF, "left", 5, { 1, 1, true }
        dt.childOutsideHit = true
        dt.text = ""
        self:setSize(function(_, whole) return whole end, function(_, whole) return whole - panel:getTabHeight() end)
        dt.header = dgsTabHeader(panel.dt.strip, self)
        self:setParent(panel)
        dgsAttachToResourceTranslation(self)
        if text then self:setText(text) end
        return self
    end,

    destroy = function(self)
        local dt, panel = self.dt, self.parent
        if dt.valid and panel and panel.dt.valid then panel:forget(self) end
        if dt.header.dt.valid then dt.header:destroy() end
        return dgsElement2D.destroy(self)
    end,

    getPixelSize = function(self)
        local w, h = self.parent:getPixelSize()
        return w, h - self.parent:getTabHeight()
    end,
    getLocalPosition = function(self) return 0, self.parent:getTabHeight() end,

    getFont = function(self)
        local font = self.dt.font
        if font and (type(font) == "string" or isElement(font)) then return font end
        return dgsStyleOf(self.dt.styleOwner).tab.font or dgsGetElementFont(self.parent)
    end,

    -- How wide the header is (without the padding on both sides). Uses the explicit width if set; recomputed when the text changes
    getWidth = function(self)
        local dt, panel = self.dt, self.parent
        if dt.fixedWidth then return dt.fixedWidth end
        local whole = panel:getPixelSize()
        local text = dt.text
        local w
        if type(text) == "table" then
            w = dgsMeasureElementText(self)
        else
            w = dxGetTextWidth(text, dt.textSize[1], self:getFont(), inherit(dt.colorCoded, panel.dt.colorCoded) and true or false)
        end
        return min(max(w, dgsResolveLength(panel.dt.tabMinWidth, whole)), dgsResolveLength(panel.dt.tabMaxWidth, whole))
    end,

    -- The header needs updating
    markDirty = function(self)
        dgsElement2D.markDirty(self)
        if self.parent then self.parent:markDirty() end
    end,
    markPaint = function(self)
        dgsElement2D.markPaint(self)
        if self.dt.header then self.dt.header:markPaint() end
    end,

    isHit = function() return false end,        -- Empty space counts as the panel
    getIndex = function(self) return self.parent:getTabIndex(self) end,
    select = function(self) return self.parent:setActiveTab(self) end,

    onMouseDown = function(self, button)
        if dgsIsButtonAllowed(self, button) then self:select() end
    end,
    onScroll = function(self, down)
        return gElementState.hovered == self and self.parent:scrollHeaders(down)
    end,

    render = function(self)
        local dt, p, c = self.dt, self.parent.dt, self.dt.cache
        dgsDrawFill(dt.bgImage or p.bgImage, c.position.x, c.position.y, c.size.w, c.size.h,
            applyColorAlpha(dt.bgColor or p.bgColor, c.alpha), p.postGUI)
    end,
}
dgsTextMethods(dgsTab)
do
    local setText = dgsTab.setText
    dgsTab.setText = function(self, text)
        self.dt.fixedWidth = nil
        return setText(self, text)
    end
    local function relayout(name)
        local set = dgsTab[name]
        dgsTab[name] = function(self, ...)
            local result = set(self, ...)
            self:markDirty()
            return result
        end
    end
    relayout("setFont")
    relayout("setTextSize")
end

-- ==================== Panel ====================

-- @dgsLazy this file is loaded only on first call (tools/scan_lazy.py scans to generate wake)
class "dgsTabPanel" { extends = { dgsElement2D },
    dgsTabPanel = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-tabpanel")
        local style, owner = self:useStyle("tabpanel")
        local dt = self.dt
        dt.bgColor, dt.bgImage = style.bgColor, dgsCreateTextureFromStyle(nil, owner, style.bgImage) or nil
        dt.tabColor = { style.tabColor[1], style.tabColor[2], style.tabColor[3] }
        dt.tabImage = dgsStyleImages(style, owner, "tabImage")
        dt.textColor = { style.textColor[1], style.textColor[2], style.textColor[3] }
        dt.tabHeight, dt.tabMinWidth, dt.tabMaxWidth = { style.tabHeight, false }, { 10, false }, { 10000, false }
        dt.tabPadding, dt.tabGapSize, dt.scrollSpeed = style.tabPadding, style.tabGapSize, style.scrollSpeed
        dt.tabAlignment, dt.tabOffset, dt.showPos = "left", { 0, false }, 0
        dt.tabs, dt.selected = {}, -1
        dt.colorCoded = false
        dt.focusable = true
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 300, h or 200)
        self:setParent(parent)
        dt.strip = dgsTabStrip(self)
        return self
    end,

    -- ==================== Adding/removing and selecting tabs ====================

    addTab = function(self, text)
        local tab = dgsTab(self, text)
        local tabs = self.dt.tabs
        tabs[#tabs + 1] = tab
        if self.dt.selected == -1 then self.dt.selected = #tabs end
        self:markDirty()
        return tab
    end,

    getTab = function(self, index) return self.dt.tabs[index] end,
    getTabCount = function(self) return #self.dt.tabs end,
    getTabIndex = function(self, tab)
        for i, other in ipairs(self.dt.tabs) do
            if other == tab then return i end
        end
        return false
    end,
    removeTab = function(self, tab)
        tab = type(tab) == "number" and self.dt.tabs[tab] or tab
        return tab and tab:destroy() or false
    end,

    -- A tab is gone: later ones shift forward; if the selected one is gone, switch to the previous page
    forget = function(self, tab)
        local dt = self.dt
        local index = self:getTabIndex(tab)
        if not index then return end
        table.remove(dt.tabs, index)
        if dt.selected > index then
            dt.selected = dt.selected - 1
        elseif dt.selected == index then
            local new = min(max(index - 1, 1), #dt.tabs)
            self:announce(new > 0 and new or -1, index, tab)
        end
        self:markDirty()
    end,

    moveTab = function(self, from, to)
        local dt = self.dt
        local tab = dt.tabs[from]
        if not tab then return false end
        local active = self:getActiveTab()
        table.remove(dt.tabs, from)
        table.insert(dt.tabs, min(max(to, 1), #dt.tabs + 1), tab)
        dt.selected = active and self:getTabIndex(active) or dt.selected
        self:markDirty()
        return true
    end,

    getActiveTab = function(self) return self.dt.tabs[self.dt.selected] or false end,
    setActiveTab = function(self, tab)          -- Index or tab
        local index = type(tab) == "number" and tab or self:getTabIndex(tab)
        if not index or not self.dt.tabs[index] then return false end
        if index ~= self.dt.selected then self:announce(index, self.dt.selected, self:getActiveTab()) end
        return true
    end,

    announce = function(self, new, old, oldTab)
        local dt = self.dt
        dt.selected = new
        self:markDirty()
        local tab = dt.tabs[new]
        local a, b = tab and tab.dt.element, oldTab and oldTab.dt.element
        dgsTriggerEvent("onDgsTabPanelTabSelect", self, new, old, a, b)
        if tab and tab.dt.valid then dgsTriggerEvent("onDgsTabSelect", tab, new, old, a, b) end
    end,

    -- ==================== Layout ====================

    getTabHeight = function(self)
        local _, h = self:getPixelSize()
        local height = dgsResolveLength(self.dt.tabHeight, h)
        return self.dt.PixelInt ~= false and height - height % 1 or height
    end,

    -- Total width of all headers
    getHeadersWidth = function(self, includeInvisible)
        local dt = self.dt
        local whole = self:getPixelSize()
        local total, count = 0, 0
        for _, tab in ipairs(dt.tabs) do
            if includeInvisible or tab.dt.visible then total, count = total + tab:getWidth(), count + 1 end
        end
        if count == 0 then return 0 end
        return total + (count - 1) * dgsResolveLength(dt.tabGapSize, whole) + dgsResolveLength(dt.tabPadding, whole) * 2 * count
    end,

    update = function(self)
        dgsMarkElementPaint(self)
        self:layout()
        self:arrange()
        self:updateChildren(true)
    end,

    arrange = function(self)
        local dt = self.dt
        local w = dt.cache.exactW
        local height = self:getTabHeight()
        local gap, padding = dgsResolveLength(dt.tabGapSize, w), dgsResolveLength(dt.tabPadding, w)
        local spare = w - self:getHeadersWidth()
        local shift = dt.tabAlignment == "right" and 1 - dt.showPos or dt.tabAlignment == "center" and 0.5 - dt.showPos or dt.showPos
        local x = dgsResolveLength(dt.tabOffset, w) + spare * shift
        dt.strip:setSize(w, height)
        for i, tab in ipairs(dt.tabs) do
            local t = tab.dt
            local slot = t.slot or {}
            t.slot = slot
            slot[1], slot[2], slot.hidden = 0, height, i ~= dt.selected
            local header = t.header
            header:setVisible(t.visible)
            if t.visible then
                local width = tab:getWidth() + padding * 2
                header:setPosition(x, 0)
                header:setSize(width, height)
                x = x + width + gap
            end
            header:markPaint()
        end
    end,

    markPaint = function(self)
        dgsElement2D.markPaint(self)
        for _, tab in ipairs(self.dt.tabs or {}) do tab:markPaint() end
    end,

    scrollHeaders = function(self, down)
        local dt = self.dt
        local w = self:getPixelSize()
        local width = self:getHeadersWidth()
        if width <= w then return false end
        local step = dt.scrollSpeed[2] and dt.scrollSpeed[1] or dt.scrollSpeed[1] / width
        dgsSetProperty(self, "showPos", min(max(dt.showPos + (down and step or -step), 0), 1))
        return true
    end,
    onScroll = function(self, down)
        local cache = self.dt.cache
        if gInputState.mousePos.y >= cache.position.y + self:getTabHeight() then return false end
        return self:scrollHeaders(down)
    end,

    render = function(self)
        if self:getActiveTab() then return end          -- Background is drawn by the selected page
        local dt, c = self.dt, self.dt.cache
        local height = self:getTabHeight()
        dgsDrawFill(dt.bgImage, c.position.x, c.position.y + height, c.size.w, c.size.h - height, applyColorAlpha(dt.bgColor, c.alpha), dt.postGUI)
    end,
}
dgsPlainMethods(dgsTabPanel, "layout", "tabAlignment", "tabPadding", "tabGapSize", "tabMinWidth", "tabMaxWidth", "tabOffset")
dgsTabPanel.setTabHeight = function(self, height, relative)
    return dgsSetProperty(self, "tabHeight", type(height) == "table" and height or { height, relative or false })
end
dgsTabPanel.setFont = function(self, font) return dgsSetProperty(self, "font", font) end
dgsTabPanel.getFont = function(self) return dgsGetElementFont(self) end

dgsRegisterProperties("dgs-tabpanel", dgsMergeProperties(
    dgsPlainProperties("layout", "tabHeight", "tabMinWidth", "tabMaxWidth", "tabPadding", "tabGapSize", "tabOffset", "showPos",
        "font", "colorCoded"),
    dgsPlainProperties("paint", "bgColor", "bgImage", "tabColor", "tabImage", "textColor", "clip", "wordBreak", "shadow"),
    dgsPlainProperties("none", "scrollSpeed"), {
        tabAlignment = { plain = "layout", changed = function(self) self.dt.showPos = 0 end },
        selected = {
            onSet = function(self, index) if not self:setActiveTab(index) then self:announce(-1, self.dt.selected, self:getActiveTab()) end end,
            onGet = function(self) return self.dt.selected end, dirty = false,
        },
        preSelect = { readOnly = true, onGet = function(self) return self:getTabIndex(gElementState.hovered) or -1 end },
        tabs = { readOnly = true, onGet = function(self)
            local list = {}
            for i, tab in ipairs(self.dt.tabs) do list[i] = tab.dt.element end
            return list
        end },
        tabLengthAll = { readOnly = true, onGet = function(self) return self:getHeadersWidth() end },
    }))
dgsRegisterProperties("dgs-tab", dgsMergeProperties(dgsTextProperties(),
    dgsPlainProperties("paint", "bgColor", "bgImage", "tabColor", "tabImage", "iconImage", "iconColor", "iconDirection", "iconOffset", "iconSize"), {
        colorCoded = { plain = "layout" },
        width = {
            onSet = function(self, width) self.dt.fixedWidth = width end,
            onGet = function(self) return self:getWidth() end,
        },
        id = { readOnly = true, onGet = function(self) return self:getIndex() end },
    }))

--[[
================================================================================
DGS4 scroll pane
================================================================================

Children are placed as usual at their "unscrolled" coordinates; scrolling changes only a content offset (cache.contentX / contentY),
so contents shift without relayout or repaint. The visible area is reported to the render pipeline via cache.clip:
draw directly when nothing overflows; only when something overflows does it go through the shared clip canvas (see renderer.lua).

  scrollBarState      { vertical, horizontal }: true always shown, false always hidden, nil shown when needed
  scrollBarAlignment  { "right" | "left", "bottom" | "top" }
  moveHardness        { wheel, drag }: how fast content catches up with the scrollbar, 1 is immediate
  minViewSize         minimum content size
  filter              shader; content is drawn on its own canvas then passed through it (parameter name sourceTexture)
]]

local abs, max, ceil = math.abs, math.max, math.ceil

class "dgsScrollPane" { extends = { dgsElement2D },
    dgsScrollPane = function(self, parent, x, y, w, h)
        self:initScrollArea("dgs-scrollpane", "scrollpane")
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 200, h or 200)
        self:setParent(parent)
        return self
    end,

    -- Tables use this too: two scrollbars, smooth scrolling, content offset. Returns this component's style
    initScrollArea = function(self, typeName, section)
        dgsElement2D.dgsElement2D(self, typeName)
        local style = self:useStyle(section)
        local dt = self.dt
        dt.scrollBarThick = style.scrollBarThick or 15
        dt.scrollBarAlignment, dt.scrollBarState, dt.scrollBarLength = { "right", "bottom" }, {}, {}
        dt.scrollSize = 60
        dt.moveHardness = { 0.1, 0.9 }
        dt.padding, dt.minViewSize, dt.basePointOffset = { 0, 0, true }, { 0, 0, true }, { 0, 0, true }
        dt.maxChildSize = { 0, 0 }
        dt.horizontalMoveOffset, dt.verticalMoveOffset = 0, 0
        dt.horizontalMoveOffsetRelative, dt.verticalMoveOffsetRelative = 0, 0
        dt.bgColor, dt.bgImage = false, false
        dt.cache.contentX, dt.cache.contentY = 0, 0

        local function bar(horizontal, kind)
            local element = dgsScrollBar(self, 0, 0, 1, 1, horizontal)
            local b = element.dt
            b.outsideClip, b.ignoreContentOffset, b.internalPart = true, true, true
            b.ownerPane, b.scrollType, b.minLength = self, kind, 10
            b.cursorLength, b.multiplier = { 1, true }, { 1, true }
            b.visible = false
            return element
        end
        dt.scrollbars = { bar(false, "Vertical"), bar(true, "Horizontal") }
        return style
    end,

    destroy = function(self)
        if isElement(self.dt.filterRT) then destroyElement(self.dt.filterRT) end
        return dgsElement2D.destroy(self)
    end,

    -- ==================== Layout ====================

    onChildLayout = function(self)
        if not self.dt.measuring then
            self.dt.needMeasure = true
            self:markDirty()
        end
    end,

    onChildRemoved = function(self, child)
        if not child.dt.internalPart then self:onChildLayout() end
    end,

    -- How much total space the contents take (unscrolled coordinates)
    measure = function(self)
        local dt = self.dt
        local c = dt.cache
        local originX, originY = c.exactX + c.contentX, c.exactY + c.contentY
        local w, h = 0, 0
        local children = self.children
        for i = 1, #children do
            local child = children[i]
            local cc = child.dt.cache
            if not child.dt.internalPart and cc.exactX then
                w, h = max(w, cc.exactX - originX + cc.exactW), max(h, cc.exactY - originY + cc.exactH)
            end
        end
        dt.maxChildSize = { w, h }
    end,

    -- Total content size and padding
    getContentSize = function(self)
        local dt = self.dt
        local w, h = dt.cache.exactW, dt.cache.exactH
        local px, py = dgsResolvePair(dt.padding, w, h)
        local mw, mh = dgsResolvePair(dt.minViewSize, w, h)
        return max(dt.maxChildSize[1], mw) + px * 2, max(dt.maxChildSize[2], mh) + py * 2, px, py
    end,

    -- Whether scrollbars are shown, where, and thumb length
    configure = function(self)
        local dt = self.dt
        local w, h = dt.cache.exactW, dt.cache.exactH
        local thick = dt.scrollBarThick
        local contentW, contentH = self:getContentSize()
        local showV, showH
        if contentW > w then showH = true elseif contentW < w - thick then showH = false end
        if contentH > h then showV = true elseif contentH < h - thick then showV = false end
        -- Almost full: only when the other bar is shown is this one needed
        if showH == nil then showH = showV end
        if showV == nil then showV = showH end
        local forced = dt.scrollBarState
        if forced[1] ~= nil then showV = forced[1] end
        if forced[2] ~= nil then showH = forced[2] end
        showV, showH = showV and true or false, showH and true or false

        local viewW, viewH = w - (showV and thick or 0), h - (showH and thick or 0)
        dt.viewW, dt.viewH = viewW, viewH
        self:setRoom(max(0, contentW - viewW), max(0, contentH - viewH))
        local vertical, horizontal = dt.scrollbars[1], dt.scrollbars[2]
        vertical:setVisible(showV)
        horizontal:setVisible(showH)
        vertical:setPosition(dt.scrollBarAlignment[1] == "left" and 0 or w - thick, 0)
        vertical:setSize(thick, viewH)
        horizontal:setPosition(0, dt.scrollBarAlignment[2] == "top" and 0 or h - thick)
        horizontal:setSize(viewW, thick)
        vertical:setEnabled(dt.maxY > 0)
        horizontal:setEnabled(dt.maxX > 0)
        self:fitBar(vertical, viewH, contentH, dt.maxY, dt.scrollBarLength[1], dt.scrollSize)
        self:fitBar(horizontal, viewW, contentW, dt.maxX, dt.scrollBarLength[2], dt.scrollSize * 5)
    end,

    -- Thumb length, how far one step moves
    fitBar = function(self, bar, view, content, room, length, amount)
        dgsSetProperty(bar, "cursorLength", length or { math.min(0.95, content > 0 and view / content or 1), true })
        bar.dt.multiplier = { room > 0 and amount / room or 1, true }
    end,

    -- How much further it can scroll. When content grows or shrinks it stays where it was looking; if already at the bottom it stays at the bottom
    setRoom = function(self, maxX, maxY)
        local dt = self.dt
        local function keep(bar, old, new)
            local b = bar.dt
            if not old or old <= 0 or new <= 0 or old == new or b.scrollPosition <= 0 or b.scrollPosition >= 100
                or b.grades and b.grades > 0 then return end
            b.scrollPosition = math.min(100, old * b.scrollPosition / new)
            bar:markPaint()
        end
        keep(dt.scrollbars[1], dt.maxY, maxY)
        keep(dt.scrollbars[2], dt.maxX, maxX)
        dt.maxX, dt.maxY = maxX, maxY
    end,

    -- Compute how much content should shift from the scrollbar position. instant snaps in one step; otherwise onFrame catches up gradually
    targetOffset = function(self)
        local dt = self.dt
        return -(dt.maxX or 0) * dt.scrollbars[2].dt.scrollPosition / 100, -(dt.maxY or 0) * dt.scrollbars[1].dt.scrollPosition / 100
    end,

    applyOffset = function(self)
        local dt = self.dt
        local c = dt.cache
        local w, h = c.exactW, c.exactH
        local px, py = dgsResolvePair(dt.padding, w, h)
        local bx, by = dgsResolvePair(dt.basePointOffset, w, h)
        local x = ceil(dt.horizontalMoveOffset - 0.5) + math.floor(bx + px)
        local y = ceil(dt.verticalMoveOffset - 0.5) + math.floor(by + py)
        dt.horizontalMoveOffsetRelative = dt.maxX and dt.maxX > 0 and -dt.horizontalMoveOffset / dt.maxX or 0
        dt.verticalMoveOffsetRelative = dt.maxY and dt.maxY > 0 and -dt.verticalMoveOffset / dt.maxY or 0
        local dx, dy = x - c.contentX, y - c.contentY
        if dx == 0 and dy == 0 then return end
        c.contentX, c.contentY = x, y
        self:moveChildren(dx, dy, true)
    end,

    onBarMoved = function(self, bar, old)
        self.dt.moveTick = getTickCount()
        dgsRequestFrame(self)
        dgsTriggerEvent("onDgsElementScroll", self, bar.dt.element, bar:getScrollPosition(), old)
    end,

    onFrame = function(self, now)
        local dt = self.dt
        local tx, ty = self:targetOffset()
        local frames = (now - (dt.moveTick or now)) * 0.06       -- How many 1/60 seconds passed
        dt.moveTick = now
        local done = true
        local function chase(value, goal, how)
            local hardness = how == "slow" and dt.moveHardness[1] or how == "fast" and dt.moveHardness[2] or 1
            if hardness < 1 then
                value = value + (goal - value) * (1 - (1 - hardness) ^ frames)
                if abs(goal - value) > 0.5 then done = false return value end
            end
            return goal
        end
        dt.horizontalMoveOffset = chase(dt.horizontalMoveOffset, tx, dt.scrollbars[2].dt.moveType)
        dt.verticalMoveOffset = chase(dt.verticalMoveOffset, ty, dt.scrollbars[1].dt.moveType)
        self:applyOffset()
        if done then
            dt.scrollbars[1].dt.moveType, dt.scrollbars[2].dt.moveType = nil, nil
        else
            dgsRequestFrame(self)
        end
    end,

    update = function(self)
        local dt = self.dt
        dt.measuring = true
        dgsElement2D.update(self)
        self:measure()
        dt.measuring, dt.needMeasure = false, false
        self:configure()
        if not gLiveElements[self] then      -- Content grew or shrank: align immediately, do not slide slowly
            dt.horizontalMoveOffset, dt.verticalMoveOffset = self:targetOffset()
        end
        self:applyOffset()
        self:updateChildren(false)

        local c = dt.cache
        local x, y = c.position.x, c.position.y
        if dt.scrollBarAlignment[1] == "left" and dt.scrollbars[1].dt.visible then x = x + dt.scrollBarThick end
        if dt.scrollBarAlignment[2] == "top" and dt.scrollbars[2].dt.visible then y = y + dt.scrollBarThick end
        local clip = c.clip
        if not clip then clip = {}; c.clip = clip; gTreeChanged = true end
        clip[1], clip[2], clip[3], clip[4] = x, y, x + math.floor(dt.viewW), y + math.floor(dt.viewH)
        clip.always = dt.filter and true or false
        gLayoutChanged = true
    end,

    -- ==================== Public ====================

    getScrollBar = function(self) return self.dt.scrollbars[1], self.dt.scrollbars[2] end,
    setScrollPosition = function(self, vertical, horizontal)
        if vertical then self.dt.scrollbars[1]:setScrollPosition(vertical) end
        if horizontal then self.dt.scrollbars[2]:setScrollPosition(horizontal) end
        return true
    end,
    getScrollPosition = function(self)
        return self.dt.scrollbars[1]:getScrollPosition(), self.dt.scrollbars[2]:getScrollPosition()
    end,

    -- How many pixels the content moved toward the top-left
    getViewOffset = function(self)
        local x, y = self:targetOffset()
        return -x, -y
    end,
    setViewOffset = function(self, x, y)
        dgsUpdateDirtyElements()        -- Newly added content has not been measured yet
        local dt = self.dt
        if x and dt.maxX > 0 then dt.scrollbars[2]:_moveTo(x / dt.maxX * 100, "fast") end
        if y and dt.maxY > 0 then dt.scrollbars[1]:_moveTo(y / dt.maxY * 100, "fast") end
        return true
    end,

    setScrollBarState = function(self, vertical, horizontal)
        self.dt.scrollBarState = { vertical, horizontal }
        self:markDirty()
        return true
    end,
    getScrollBarState = function(self) return self.dt.scrollBarState[1], self.dt.scrollBarState[2] end,

    onScroll = function(self, down)
        local dt = self.dt
        local bar = dt.scrollbars[1].dt.visible and dt.scrollbars[1] or dt.scrollbars[2].dt.visible and dt.scrollbars[2]
        if not bar or (dt.maxX or 0) <= 0 and (dt.maxY or 0) <= 0 then return false end
        bar:step(down, 1, "slow")
        return true
    end,

    render = function(self)
        local dt = self.dt
        if not dt.bgColor then return end
        local c = dt.cache
        dgsDrawFill(dt.bgImage or nil, c.position.x, c.position.y, dt.viewW or c.size.w, dt.viewH or c.size.h,
            applyColorAlpha(dt.bgColor, c.alpha), dt.postGUI)
    end,

    -- With a filter: copy from the shared canvas to its own canvas, then draw through the shader
    drawClip = function(self, sheet, x, y, w, h, back)
        local dt = self.dt
        local filter = dt.filter
        local shader = type(filter) == "table" and filter[1] or filter
        if not shader or not isElement(shader) then
            dxDrawImageSection(x, y, w, h, x, y, w, h, sheet, 0, 0, 0, 0xFFFFFFFF, dt.postGUI)
            return
        end
        local rt = dt.filterRT
        local rw, rh = 0, 0
        if isElement(rt) then rw, rh = dxGetMaterialSize(rt) end
        if rw ~= w or rh ~= h then
            if isElement(rt) then destroyElement(rt) end
            rt = dxCreateRenderTarget(w, h, true)
            dt.filterRT = rt
            if not rt then return end
            dxSetShaderValue(shader, "sourceTexture", rt)
            dxSetShaderValue(shader, "textureLoad", true)
        end
        if dt.filterUsed ~= shader then
            dt.filterUsed = shader
            dxSetShaderValue(shader, "sourceTexture", rt)
            dxSetShaderValue(shader, "textureLoad", true)
        end
        if type(filter) == "table" then dxSetShaderTransform(shader, unpack(filter, 2, 11)) end
        dgsCopyClip(sheet, rt, x, y, w, h)
        dxDrawImage(x, y, w, h, shader, 0, 0, 0, 0xFFFFFFFF, dt.postGUI)
    end,
}
dgsNeed("dgsScrollBar")

dgsPlainMethods(dgsScrollPane, "layout", "scrollBarThick")
dgsScrollPane.setMoveHardness = function(self, slow, fast) return dgsSetProperty(self, "moveHardness", { slow, fast or slow }) end
dgsScrollPane.getMoveHardness = function(self) return self.dt.moveHardness[1], self.dt.moveHardness[2] end
dgsScrollPane.setPadding = function(self, x, y, relative) return dgsSetProperty(self, "padding", { x, y, relative or false }) end
dgsScrollPane.getPadding = function(self) return self.dt.padding[1], self.dt.padding[2], self.dt.padding[3] end
dgsScrollPane.setScrollBarAlignment = function(self, horizontal, vertical)
    return dgsSetProperty(self, "scrollBarAlignment", { horizontal, vertical })
end
dgsScrollPane.getScrollBarAlignment = function(self) return self.dt.scrollBarAlignment[1], self.dt.scrollBarAlignment[2] end
dgsScrollPane.setBackgroundColor = function(self, color) return dgsSetProperty(self, "bgColor", color) end
dgsScrollPane.getBackgroundColor = function(self) return self.dt.bgColor end
dgsScrollPane.setBackgroundImage = function(self, image) return dgsSetProperty(self, "bgImage", image) end
dgsScrollPane.getBackgroundImage = function(self) return self.dt.bgImage end

dgsRegisterProperties("dgs-scrollpane", dgsMergeProperties(
    dgsPlainProperties("layout", "scrollBarThick", "scrollBarAlignment", "scrollBarState", "scrollBarLength", "scrollSize",
        "padding", "minViewSize", "basePointOffset", "filter"),
    dgsPlainProperties("paint", "bgColor", "bgImage"),
    dgsPlainProperties("none", "moveHardness", "maxChildSize", "horizontalMoveOffset", "verticalMoveOffset",
        "horizontalMoveOffsetRelative", "verticalMoveOffsetRelative", "scrollbars")))

--[[
================================================================================
DGS4 multi-line memo box
================================================================================

  local memo = dgsMemo(parent, x, y, width, height, "Default text")
  memo:setWordWrap("word")      wrapping: "word" by word, "char" anywhere, false no wrap
  memo:setReadOnly(true)        view only, but still selectable and copyable
  memo:insertImage(tex, 20, 20, ":smile:")   emoji; animated images work too
  memo:appendText("new line\n") good for chat logs and journals
  memo:setShowLineNumbers(true) line numbers

Invisible lines are not drawn; changing one character relayouts only that paragraph, so thousands of lines stay fast.
Typing, IME, selection and undo are in dgsTextField.lua.
]]

local floor, max, min = math.floor, math.max, math.min

local WRAP = { [true] = "char", [1] = "char", [2] = "word", char = "char", word = "word" }

dgsNeed("dgsTextField")
class "dgsMemo" { extends = { dgsTextField },
    dgsMemo = function(self, parent, x, y, w, h, text)
        self:initTextField("dgs-memo", "memo", true)
        local dt = self.dt
        local style = self:useStyle("memo")
        dt.alignment = { "left", "top" }
        dt.colorCoded = true      -- DGS3's memo parses color codes by default
        dt.selectVisible = style.selectVisible ~= false
        dt.scrollBarThick = style.scrollBarThick or 15
        dt.scrollBarState, dt.scrollBarLength, dt.scrollBarAlignment = {}, {}, { "right", "bottom" }
        dt.scrollSize = 3
        dt.wordWrap = false
        dt.scrollX, dt.scrollY, dt.maxX, dt.maxY = 0, 0, 0, 0
        dt.showLineNumbers, dt.lineNumberColor = false, 0xFF808080
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 200, h or 100)
        self:setParent(parent)

        local function bar(horizontal, kind)
            local element = dgsScrollBar(self, 0, 0, 1, 1, horizontal)
            local b = element.dt
            b.internalPart, b.ownerPane, b.scrollType, b.minLength = true, self, kind, 10
            b.cursorLength, b.multiplier, b.visible = { 1, true }, { 1, true }, false
            return element
        end
        dt.scrollbars = { bar(false, "Vertical"), bar(true, "Horizontal") }
        if text and text ~= "" then self:setText(text) end
        return self
    end,

    -- ==================== Layout ====================

    getLineHeight = function(self)
        local dt = self.dt
        return dgsFontHeight(dgsGetElementFont(self), dt.textSize[2] or dt.textSize[1])
    end,

    gutter = function(self)
        local dt = self.dt
        if not dt.showLineNumbers then return 0 end
        return dxGetTextWidth(tostring(max(10, #dt.paragraphs)), dt.textSize[1], dgsGetElementFont(self)) + 10
    end,

    -- Layout, scrollbar, maximum scroll distance
    configure = function(self)
        local dt = self.dt
        local w, h = dt.cache.exactW, dt.cache.exactH
        local px, py = floor(dt.padding[1]), floor(dt.padding[2] or 0)
        local thick = dt.scrollBarThick
        local wrap = WRAP[dt.wordWrap]
        local forced = dt.scrollBarState
        local lineHeight = self:getLineHeight()
        local gutter = self:gutter()
        local showV = forced[1]
        if showV == nil then showV = dt.scrollbars[1].dt.visible or false end

        local base, showH, viewH
        for _ = 1, 2 do
            local bar = showV and thick + 2 or 4
            base = self:layoutText(wrap and max(1, floor(w - px * 2 - bar - gutter)) or nil, wrap)
            showH = false
            if not wrap then
                if not dt.textWidth then
                    local widest = 0
                    for l = 1, #dt.paragraphs do
                        local p = self:shown(l)
                        widest = max(widest, dgsLineWidth(p, p.lines[1], base))
                    end
                    dt.textWidth = widest
                end
                showH = dt.textWidth > w - px * 2 - (showV and thick or 0) - gutter
            end
            if forced[2] ~= nil then showH = forced[2] and true or false end
            viewH = h - py * 2 - (showH and thick or 0)
            local need = dt.textHeight > viewH
            if forced[1] ~= nil or need == showV then break end
            showV = need
        end
        dt.viewW, dt.viewH = max(1, w - px * 2 - (showV and thick or 0) - gutter), max(1, viewH)
        -- Scroll only by whole lines; the top line is always complete
        local pageH = max(lineHeight, floor(dt.viewH / lineHeight) * lineHeight)
        dt.maxY = max(0, dt.textHeight - pageH)
        dt.maxX = wrap and 0 or max(0, (dt.textWidth or 0) + 4 - dt.viewW)

        local vertical, horizontal = dt.scrollbars[1], dt.scrollbars[2]
        vertical:setVisible(showV)
        horizontal:setVisible(showH)
        local barH, barW = h - (showH and thick or 0), w - (showV and thick or 0)
        vertical:setPosition(dt.scrollBarAlignment[1] == "left" and 0 or w - thick, 0)
        vertical:setSize(thick, barH)
        horizontal:setPosition(0, dt.scrollBarAlignment[2] == "top" and 0 or h - thick)
        horizontal:setSize(barW, thick)
        dgsSetProperty(vertical, "cursorLength", dt.scrollBarLength[1] or { min(1, max(0, 1 - dt.maxY / max(1, dt.textHeight))), true })
        dgsSetProperty(horizontal, "cursorLength", dt.scrollBarLength[2] or { min(1, max(0, 1 - dt.maxX / max(1, dt.textWidth or 1))), true })
        vertical.dt.multiplier = { dt.maxY > 0 and dt.scrollSize * lineHeight / dt.maxY or 1, true }
        horizontal.dt.multiplier = { dt.maxX > 0 and dt.scrollSize * 5 / dt.maxX or 1, true }
    end,

    update = function(self)
        local dt = self.dt
        dgsElement2D.update(self)
        self:configure()
        if dt.followCaret then
            if dt.toCaret or gElementState.focused == self or dt.byInput or dt.stickToEnd then self:scrollToCaret() end
            dt.followCaret, dt.toCaret = false, nil
        end
        self:setView(dt.scrollX, dt.scrollY)
        self:updateChildren(false)
    end,

    ensureText = function(self)
        if self.dt.textDirty or not self.dt.textBase then dgsUpdateDirtyElements() end
        if self.dt.textDirty or not self.dt.textBase then self:configure() end
        return self.dt.textBase
    end,

    onCaretMoved = function(self)
        if self.dt.textDirty then return end        -- Text also changed; scroll after layout
        self.dt.followCaret = false
        self:scrollToCaret()
    end,

    -- ==================== Scrolling ====================

    -- Scroll to the given pixel; the scrollbar follows
    setView = function(self, x, y)
        local dt = self.dt
        x, y = max(0, min(dt.maxX, x)), max(0, min(dt.maxY, y))
        if x ~= dt.scrollX or y ~= dt.scrollY then
            dt.scrollX, dt.scrollY = x, y
            self:markPaint()
        end
        local vertical, horizontal = dt.scrollbars[1], dt.scrollbars[2]
        dt.settingBar = true
        local v, h = dt.maxY > 0 and y / dt.maxY * 100 or 0, dt.maxX > 0 and x / dt.maxX * 100 or 0
        if math.abs(vertical.dt.scrollPosition - v) > 0.001 then vertical:setScrollPosition(v) end
        if math.abs(horizontal.dt.scrollPosition - h) > 0.001 then horizontal:setScrollPosition(h) end
        dt.settingBar = nil
    end,

    onBarMoved = function(self)
        local dt = self.dt
        if dt.settingBar then return end
        local lineHeight = self:getLineHeight()
        local y = dt.maxY * dt.scrollbars[1].dt.scrollPosition / 100
        if y < dt.maxY - 0.5 then y = floor(y / lineHeight + 0.001) * lineHeight end
        dt.scrollX, dt.scrollY = floor(dt.maxX * dt.scrollbars[2].dt.scrollPosition / 100), floor(y + 0.5)
        self:markPaint()
    end,

    onScroll = function(self, down)
        local dt = self.dt
        if not dt.scrollbars[1].dt.visible or dt.maxY <= 0 then return false end
        dt.scrollbars[1]:step(down, 1, "slow")
        return true
    end,

    -- Caret position in the content (when not scrolled)
    caretPoint = function(self)
        local dt = self.dt
        local base = dt.textBase
        local p = self:shown(dt.cl)
        local line = self:caretLine(dt.cl, dt.cc, dt.caretEnd)
        return dgsLineCaretX(p, line, dt.cc, base) + self:lineIndent(p, line, base), p.y + line.y, line, p
    end,

    scrollToCaret = function(self)
        self:ensureText()
        local dt = self.dt
        local x, y, line = self:caretPoint()
        local lineHeight = self:getLineHeight()
        local pageH = max(line.h, floor(dt.viewH / lineHeight) * lineHeight)
        local sx = max(x - dt.viewW + 4, min(x, dt.scrollX))
        local sy = max(y + line.h - pageH, min(y, dt.scrollY))
        self:setView(sx, sy)
        return true
    end,

    -- Percentage
    setScrollPosition = function(self, vertical, horizontal)
        self:ensureText()
        local bars = self.dt.scrollbars
        if vertical then bars[1]:setScrollPosition(vertical) end
        if horizontal then bars[2]:setScrollPosition(horizontal) end
        return true
    end,
    getScrollPosition = function(self)
        self:ensureText()
        return self.dt.scrollbars[1]:getScrollPosition(), self.dt.scrollbars[2]:getScrollPosition()
    end,
    getScrollBar = function(self) return self.dt.scrollbars[1], self.dt.scrollbars[2] end,
    setScrollBarState = function(self, vertical, horizontal)
        self.dt.scrollBarState = { vertical, horizontal }
        self:markDirty()
        return true
    end,
    getScrollBarState = function(self) return self.dt.scrollBarState[1], self.dt.scrollBarState[2] end,

    -- ==================== Clicking and moving ====================

    textBox = function(self)
        local dt = self.dt
        local c = dt.cache
        local px, py = floor(dt.padding[1]), floor(dt.padding[2] or 0)
        local x, y = c.position.x + px + self:gutter(), c.position.y + py
        if dt.scrollbars[1].dt.visible and dt.scrollBarAlignment[1] == "left" then x = x + dt.scrollBarThick end
        if dt.scrollbars[2].dt.visible and dt.scrollBarAlignment[2] == "top" then y = y + dt.scrollBarThick end
        return x, y, x + dt.viewW, y + dt.viewH
    end,

    -- Which paragraph is at height y in the content
    paragraphAt = function(self, y)
        local ps = self.dt.paragraphs
        local low, high = 1, #ps
        while low < high do
            local mid = floor((low + high + 1) / 2)
            if self:shown(mid).y <= y then low = mid else high = mid - 1 end
        end
        return low
    end,

    hitContent = function(self, x, y)
        local base = self:ensureText()
        local l = self:paragraphAt(max(0, y))
        local p = self:shown(l)
        local lines = p.lines
        local line = lines[#lines]
        for i = 1, #lines do
            if y - p.y < lines[i].y + lines[i].h then line = lines[i] break end
        end
        local c, side = dgsLineHit(p, line, x - self:lineIndent(p, line, base), base)
        return l, c, side, line.index < #lines and c == line.to
    end,

    hit = function(self, mx, my)
        self:ensureText()
        local L, T = self:textBox()
        return self:hitContent(mx - L + self.dt.scrollX, my - T + self.dt.scrollY)
    end,

    moveVertical = function(self, count, select)
        self:ensureText()
        local dt = self.dt
        local x, y, line = self:caretPoint()
        x = dt.goalX or x
        local target
        if count < 0 then target = y + (count + 1) * line.h - 1 else target = y + line.h + (count - 1) * line.h end
        if target < 0 then
            if y > 0 then target = 0 else return self:moveCaretTo(1, 0, select) end
        elseif target >= dt.textHeight then
            if y + line.h < dt.textHeight then target = dt.textHeight - 1
            else return self:moveCaretTo(#dt.paragraphs, dgsParagraphLength(dt.paragraphs[#dt.paragraphs]), select) end
        end
        local l, c, _, atEnd = self:hitContent(x, target)
        dt.caretEnd = atEnd
        self:moveCaretTo(l, c, select, true)
        dt.goalX = x
        return true
    end,

    moveToEdge = function(self, toEnd, ctrl, shift)
        self:ensureText()
        local dt = self.dt
        if ctrl then
            local last = #dt.paragraphs
            return self:moveCaretTo(toEnd and last or 1, toEnd and dgsParagraphLength(dt.paragraphs[last]) or 0, shift)
        end
        local line = self:caretLine(dt.cl, dt.cc, dt.caretEnd)
        dt.caretEnd = toEnd or nil
        return self:moveCaretTo(dt.cl, toEnd and line.to or line.from - 1, shift)
    end,

    -- Ctrl+Up/Down: to the start of this paragraph (if already there, the previous paragraph), to the start of the next paragraph
    moveByParagraph = function(self, up, select)
        local dt = self.dt
        local l, count = dt.cl, #dt.paragraphs
        if up then return self:moveCaretTo(dt.cc > 0 and l or max(1, l - 1), 0, select) end
        if l < count then return self:moveCaretTo(l + 1, 0, select) end
        return self:moveCaretTo(count, dgsParagraphLength(dt.paragraphs[count]), select)
    end,

    onSpecialKey = function(self, button, shift, ctrl)
        if ctrl and (button == "arrow_u" or button == "arrow_d") then return self:moveByParagraph(button == "arrow_u", shift) end
        if button == "arrow_u" then return self:moveVertical(-1, shift) end
        if button == "arrow_d" then return self:moveVertical(1, shift) end
        if button == "pgup" or button == "pgdn" then
            local page = max(1, floor(self.dt.viewH / self:getLineHeight()) - 1)
            return self:moveVertical(button == "pgup" and -page or page, shift)
        end
        return nil
    end,

    -- ==================== Drawing ====================

    render = function(self)
        local dt = self.dt
        local focused = gElementState.focused == self
        local alpha, postGUI = dt.cache.alpha, dt.postGUI
        self:drawBackground(focused)
        local base = self:ensureText()
        local L, T, R, B = self:textBox()
        L, T, R, B = floor(L), floor(T), floor(R), floor(B)
        local originX, originY = L - floor(dt.scrollX), T - floor(dt.scrollY)
        if self:showsPlaceHolder(focused) then self:drawPlaceHolder(L, T, R, T + self:getLineHeight(), "left", "top") end

        local selecting = dt.selectVisible and self:hasSelection()
        local l1, c1, l2, c2
        if selecting then l1, c1, l2, c2 = self:orderedSelection() end
        local selectColor = applyColorAlpha(focused and dt.selectColor or dt.selectColorBlur, alpha)
        local options = { color = dgsDisabledColor(self, dt.textColor), alpha = alpha, postGUI = postGUI, shadow = self:textShadow() }
        local extra = dt.caretHeight - 1

        local ps = dt.paragraphs
        for l = self:paragraphAt(max(0, dt.scrollY)), #ps do
            local p = self:shown(l)
            if originY + p.y >= B then break end
            for i = 1, #p.lines do
                local line = p.lines[i]
                local y = originY + p.y + line.y
                if y >= B then break end
                if y + line.h > T then
                    local x = originX + self:lineIndent(p, line, base)
                    if selecting and l >= l1 and l <= l2 then
                        local from, to = l == l1 and c1 + 1 or 1, l == l2 and c2 or dgsParagraphLength(p)
                        local boxes = dgsLineSelection(p, line, max(from, line.from), min(to, line.to), base)
                        for k = 1, #boxes, 2 do
                            local x1, x2 = max(L, x + boxes[k]), min(R, x + boxes[k] + boxes[k + 1])
                            local y1, y2 = max(T, y - extra * line.h), min(B, y + line.h)
                            if x2 > x1 and y2 > y1 then dxDrawRectangle(x1, y1, x2 - x1, y2 - y1, selectColor, postGUI) end
                        end
                    end
                    dgsDrawLine(p, line, x, y, base, L, T, R, B, options)
                    if dt.showLineNumbers and i == 1 and y >= T then
                        dxDrawText(tostring(l), L - self:gutter(), y, L - 6, min(B, y + line.h), applyColorAlpha(dt.lineNumberColor, alpha),
                            base.sx, base.sy, base.font, "right", "top", true, false, postGUI)
                    end
                end
            end
        end

        if focused and self:caretVisible() then
            local cx, cy, line, p = self:caretPoint()
            cx, cy = floor(originX + cx), originY + cy - dt.caretOffset
            if cx >= L - 1 and cx <= R + 1 and cy + line.h > T and cy < B then
                if dt.caretStyle == 1 then
                    self:drawCaret(cx, cy + line.h * 0.85, dgsEditCaretWidth(self, p, line, base), dt.caretThick)
                else
                    local y1, y2 = max(T, cy), min(B, cy + line.h * dt.caretHeight)
                    self:drawCaret(cx, y1, dt.caretThick, y2 - y1)
                end
            end
        end
    end,

    -- Right-aligned, centered, or right-to-left paragraphs: how much to shift this line right
    lineIndent = function(self, p, line, base)
        local dt = self.dt
        local align = dt.alignment[1]
        if dt.rtlAutoDetect and p.base == 1 and align == "left" then align = "right" end
        if align == "left" then return 0 end
        local room = max(dt.viewW, dt.textWidth or 0) - dgsLineWidth(p, line, base)
        return floor(align == "center" and room / 2 or room)
    end,

    -- ==================== Public ====================

    appendText = function(self, value, keepCaret)
        dgsSyncTextInput(self)
        local dt = self.dt
        local last = #dt.paragraphs
        local length = dgsParagraphLength(dt.paragraphs[last])
        -- Only when the caret is already at the end (a log box nobody clicked is like that) does it follow, and the view scrolls to the bottom
        if dt.cl == last and dt.cc == length and not keepCaret then dt.toCaret = true else keepCaret = true end
        return self:insertText(value, last, length, keepCaret)
    end,
    -- For chat logs and journals: append a line; over limit lines delete from the top; if it was at the bottom it stays at the bottom
    appendLine = function(self, value, limit)
        dgsSyncTextInput(self)
        self:ensureText()
        local dt = self.dt
        local atEnd = dt.scrollY >= dt.maxY - 1
        local text, spans = dgsParseRichText(value)
        local ps = dt.paragraphs
        if #ps == 1 and ps[1].text == "" then
            self:replaceRange(1, 0, 1, 0, text, spans)
        else
            if spans then for _, s in ipairs(spans) do s[1], s[2] = s[1] + 1, s[2] + 1 end end
            self:replaceRange(#ps, dgsParagraphLength(ps[#ps]), #ps, dgsParagraphLength(ps[#ps]), "\n" .. text, spans)
        end
        ps = dt.paragraphs
        local removed = 0
        while limit and #ps > limit do
            removed = removed + self:shownHeight(1)
            table.remove(ps, 1)
        end
        dt.cl, dt.cc = self:clampPosition(dt.cl, dt.cc)
        dt.al, dt.ac = self:clampPosition(dt.al, dt.ac)
        dt.wholeText, dt.textDirty = nil, true
        self:configure()
        self:setView(dt.scrollX, atEnd and dt.maxY or max(0, dt.scrollY - removed))
        self:markDirty()
        return true
    end,
    shownHeight = function(self, l) return self:shown(l).height or 0 end,

    setWordWrap = function(self, mode)
        self.dt.wordWrap = mode == "word" and 2 or mode == "char" and 1 or mode == "none" and false or mode or false
        self:markDirty()
        return true
    end,
    getWordWrap = function(self) return self.dt.wordWrap end,

    -- Caret: paragraph, after character
    setCaretPosition = function(self, line, index, select)
        dgsSyncTextInput(self)
        return self:moveCaretTo(line or self.dt.cl, index or 0, select)
    end,
    getCaretPosition = function(self)
        dgsSyncTextInput(self)
        return self.dt.cl, self.dt.cc
    end,
    getLineCount = function(self, paragraphsOnly)
        dgsSyncTextInput(self)
        if paragraphsOnly or not self.dt.wordWrap then return #self.dt.paragraphs end
        self:ensureText()
        local count = 0
        for l = 1, #self.dt.paragraphs do count = count + #self:shown(l).lines end
        return count
    end,
    getLineText = function(self, l)
        dgsSyncTextInput(self)
        local p = self.dt.paragraphs[l]
        return p and (self:getRange(l, 0, l, dgsParagraphLength(p))) or false
    end,
    getTextLines = function(self)
        local out = {}
        for l = 1, #self.dt.paragraphs do out[l] = self:getLineText(l) end
        return out
    end,
    getTextBoundingBox = function(self, excludePadding)
        self:ensureText()
        local dt = self.dt
        local w = dt.wordWrap and dt.cache.exactW or dt.textWidth or 0
        if excludePadding then return w, dt.textHeight end
        return w + dt.padding[1] * 2, dt.textHeight + (dt.padding[2] or 0) * 2
    end,
}
dgsNeed("dgsScrollBar")

function dgsEditCaretWidth(self, p, line, base)
    local own = self.dt.cc < line.to and math.abs(dgsLineCaretX(p, line, self.dt.cc + 1, base) - dgsLineCaretX(p, line, self.dt.cc, base)) or 0
    return own > 0 and own or base.sx * 8
end

dgsPlainMethods(dgsMemo, "layout", "scrollBarThick", "scrollSize", "showLineNumbers")
dgsPlainMethods(dgsMemo, "paint", "lineNumberColor")

dgsRegisterProperties("dgs-memo", dgsMergeProperties(
    dgsTextFieldProperties("layout"),
    dgsPlainProperties("layout", "wordWrap", "scrollBarThick", "scrollBarState", "scrollBarLength", "scrollBarAlignment", "scrollSize",
        "showLineNumbers"),
    dgsPlainProperties("paint", "alignment", "lineNumberColor"), { rtlAutoDetect = { plain = "paint", default = false } },
    dgsPlainProperties("none", "scrollbars"), {
    caretPos = {
        onSet = function(instance, pos) instance:moveCaretTo(pos[2], pos[1], true) end,
        onGet = function(instance) local l, c = instance:getCaretPosition() return { c, l } end, dirty = false,
    },
    selectFrom = {
        onSet = function(instance, pos)
            instance.dt.al, instance.dt.ac = instance:clampPosition(pos[2], pos[1])
            dgsTextInputStale(instance)
            instance:markPaint()
        end,
        onGet = function(instance) return { instance.dt.ac, instance.dt.al } end, dirty = false,
    },
    showPos = {
        onSet = function(instance, value) instance:ensureText(); instance:setView(value, instance.dt.scrollY) end,
        onGet = function(instance) return instance.dt.scrollX end, dirty = false,
    },
    showLine = {
        onSet = function(instance, line)
            instance:ensureText()
            instance:setView(instance.dt.scrollX, instance:shown(max(1, min(#instance.dt.paragraphs, floor(line)))).y)
        end,
        onGet = function(instance) instance:ensureText() return instance:paragraphAt(instance.dt.scrollY) end, dirty = false,
    },
}))

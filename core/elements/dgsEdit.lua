--[[
================================================================================
DGS4 single-line edit box
================================================================================

  local edit = dgsEdit(parent, x, y, width, height, "Default text")
  edit:setPlaceHolder("Say something…")
  edit:setMasked(true)                       password box
  edit:setTextFilter("[^%d]")                digits only (matching characters are removed)
  edit:insertImage(tex, 20, 20, ":smile:")  place an emoji at the caret
  edit:getText()                             plain text, emoji become ":smile:"
  edit:getRichText()                         content with emoji and colors, directly usable for a label's setText

Events: onDgsTextChange(old text)   onDgsEditAccepted()   enter pressed

Typing, IME, selection and undo are in dgsTextField.lua; here only single-line horizontal scrolling, completion and Tab focus switching.
]]

local floor, max, min = math.floor, math.max, math.min

local editCount = 0

dgsNeed("dgsTextField")
class "dgsEdit" { extends = { dgsTextField },
    dgsEdit = function(self, parent, x, y, w, h, text)
        self:initTextField("dgs-edit", "edit", false)
        local dt = self.dt
        dt.alignment = { "left", "center" }
        dt.scrollX = 0
        dt.enableTabSwitch, dt.rtlAutoDetect = true, false
        dt.autoComplete, dt.autoCompleteConfirmKey = {}, "tab"
        dt.underline, dt.underlineOffset, dt.underlineWidth = false, 0, 1
        editCount = editCount + 1
        dt.editCounts = editCount
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 100, h or 25)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        if text and text ~= "" then self:setText(text) end
        return self
    end,

    ensureText = function(self) return self:layoutText(nil) end,

    -- For right-to-left text, swap left and right alignment
    horizontalAlign = function(self)
        local dt = self.dt
        local align = dt.alignment[1]
        local rtl = dt.rtl or dt.rtlAutoDetect and self:shown(1).base == 1
        if rtl then return align == "left" and "right" or align == "right" and "left" or align end
        return align
    end,

    -- Visible text range: left, top, right, bottom
    textBox = function(self)
        local dt = self.dt
        local c = dt.cache
        local px, py = floor(dt.padding[1]), floor(dt.padding[2] or 0)
        local x, y = c.position.x, c.position.y
        return x + px, y + py, x + c.size.w - px, y + c.size.h - py
    end,

    -- Screen position of the text's top-left. Scrolls horizontally with the caret when it does not fit
    textOrigin = function(self)
        local dt = self.dt
        local base = self:ensureText()
        local L, T, R, B = self:textBox()
        local p = self:shown(1)
        local line = p.lines[1]
        local width, room = dgsLineWidth(p, line, base), R - L
        local x
        if width <= room - 1 then
            dt.scrollX = 0
            local align = self:horizontalAlign()
            x = align == "center" and floor((L + R - width) / 2) or align == "right" and R - width or L
        else
            local scroll = dt.scrollX
            if dt.followCaret then
                local caret = dgsLineCaretX(p, line, dt.cc, base)
                scroll = max(caret - room + 2, min(caret, scroll))
            end
            scroll = floor(max(0, min(width - room + 2, scroll)))
            dt.scrollX = scroll
            x = L - scroll
        end
        dt.followCaret = false
        local align, h = dt.alignment[2], line.h
        local y = align == "top" and T or align == "bottom" and B - h or T + floor((B - T - h) / 2)
        return x, y, p, line, base, L, T, R, B
    end,

    hit = function(self, mx)
        local x, _, p, line, base = self:textOrigin()
        local c, side = dgsLineHit(p, line, mx - x, base)
        return 1, c, side
    end,

    moveToEdge = function(self, toEnd, ctrl, shift)
        return self:moveCaretTo(1, toEnd and dgsParagraphLength(self.dt.paragraphs[1]) or 0, shift)
    end,

    render = function(self)
        local dt = self.dt
        local focused = gElementState.focused == self
        local alpha, postGUI = dt.cache.alpha, dt.postGUI
        self:drawBackground(focused)
        local x, y, p, line, base, L, T, R, B = self:textOrigin()
        if R <= L or B <= T then return end

        if dt.selectVisible and self:hasSelection() then
            local h = (B - T) * dt.caretHeight
            local top = (T + B - h) / 2
            local color = applyColorAlpha(focused and dt.selectColor or dt.selectColorBlur, alpha)
            local boxes = dgsLineSelection(p, line, min(dt.cc, dt.ac) + 1, max(dt.cc, dt.ac), base)
            for i = 1, #boxes, 2 do
                local x1, x2 = max(L, x + boxes[i]), min(R, x + boxes[i] + boxes[i + 1])
                if x2 > x1 then dxDrawRectangle(x1, top, x2 - x1, h, color, postGUI) end
            end
        end
        if dt.underline and line.w > 0 then
            local lineY = dt.underlineOffset + (T + B) / 2 + line.h / 2
            local x1, x2 = max(L, x), min(R, x + line.w)
            dxDrawRectangle(x1, lineY, x2 - x1, dt.underlineWidth, applyColorAlpha(dt.textColor, alpha), postGUI)
        end
        if self:showsPlaceHolder(focused) then
            local align = self:horizontalAlign()
            self:drawPlaceHolder(L, T, R, B, align, dt.alignment[2])
        end
        local hint = dt.completion
        if hint and hint ~= "" and hint ~= p.text and not dt.masked then
            dxDrawText(hint, x, y, R, y + line.h, applyColorAlpha(dt.autoCompleteTextColor or dt.textColor, dt.autoCompleteTextColor and alpha or 0.7 * alpha),
                base.sx, base.sy, base.font, "left", "top", true, false, postGUI)
        end
        dgsDrawLine(p, line, x, y, base, L, T, R, B, { color = dgsDisabledColor(self, dt.textColor), alpha = alpha, postGUI = postGUI, shadow = self:textShadow() })

        if focused and self:caretVisible() then
            local cx = floor(x + dgsLineCaretX(p, line, dt.cc, base))
            if dt.caretStyle == 1 then
                local width = self:caretUnderWidth(p, line, base)
                local cy = (T + B) / 2 + line.h / 2 - dt.caretOffset
                if cx >= L - 1 and cx + width <= R + 1 then self:drawCaret(cx, cy, width, dt.caretThick) end
            elseif cx >= L - 1 and cx <= R + 1 then
                local h = (B - T) * dt.caretHeight
                self:drawCaret(cx, (T + B - h) / 2 - dt.caretOffset, dt.caretThick, h)
            end
        end
    end,

    -- Width of the underline caret: caretWidth = { multiplier, width when no character follows, whether to use the next character's width }
    caretUnderWidth = function(self, p, line, base)
        local dt = self.dt
        local width = dt.caretWidth
        if type(width) ~= "table" then return tonumber(width) or 8 end
        if not width[3] then return width[1] end
        local own = dt.cc < line.to and math.abs(dgsLineCaretX(p, line, dt.cc + 1, base) - dgsLineCaretX(p, line, dt.cc, base)) or 0
        if own == 0 then own = base.sx * (width[2] or 8) end
        return own * width[1]
    end,

    -- ==================== Auto-complete ====================

    --[[
    dt.autoComplete: { ["full word"] = case sensitive?, … },
    or { ["command"] = { case sensitive?, "arg1", "arg2" } }; argument names can register a function for completion.
    dt.completion is the whole completed line, accepted by autoCompleteConfirmKey.
    ]]
    complete = function(self)
        local dt = self.dt
        dt.completion = nil
        local list = dt.autoComplete
        local text = dt.paragraphs[1].text
        if dt.autoCompleteSkip or text == "" or not list or next(list) == nil then return end
        local lower, count = utf8.lower(text), utf8.len(text)
        local words = {}
        for word in text:gmatch("[^ ]+") do words[#words + 1] = word end
        local first = words[1]
        if not first then return end
        local firstLower, firstCount = utf8.lower(first), utf8.len(first)
        local whole, command
        for key, value in pairs(list) do
            local exact = value
            if type(value) == "table" then exact = value[1] end
            local head = utf8.sub(key, 1, count)
            if type(value) ~= "table" and (exact and head == text or not exact and utf8.lower(head) == lower) and (not whole or key < whole) then whole = key end
            head = utf8.sub(key, 1, firstCount)
            if (exact and head == first or not exact and utf8.lower(head) == firstLower) and (not command or key < command) then command = key end
        end
        if whole then
            dt.completion = text .. utf8.sub(whole, count + 1)
            return
        end
        if not command then return end
        local out = { first .. utf8.sub(command, firstCount + 1) }
        local params = type(list[command]) == "table" and list[command] or {}
        if #words == 1 then
            for i = 2, #params do out[i] = params[i] end
        else
            for i = 2, #words do
                out[i] = words[i]
                local name = params[i]
                if name and i == #words then
                    local fn = gAutoCompleteParameters[name]
                    local full
                    if fn then full = fn(words[i])
                    elseif name:sub(1, #words[i]):lower() == words[i]:lower() then full = name end
                    if full then out[i] = words[i] .. utf8.sub(full, utf8.len(words[i]) + 1) end
                end
            end
        end
        dt.completion = table.concat(out, " ")
    end,

    onTextChanged = function(self) self:complete() end,
    setAutoComplete = function(self, list)
        self.dt.autoComplete = type(list) == "table" and list or {}
        self:complete()
        self:markPaint()
        return true
    end,
    getAutoComplete = function(self) return self.dt.autoComplete end,

    -- ==================== Keyboard ====================

    onSpecialKey = function(self, button, shift)
        local dt = self.dt
        if button == "enter" or button == "num_enter" then
            dgsTriggerEvent("onDgsEditAccepted", self, dt.element)
            if dt.valid then
                dgsTextInputFlush(self)
                dgsTextInputSelect(self, 0, 0)      -- guiMemo will replace selected characters with a newline; clear its selection first
            end
            return false
        end
        if button == dt.autoCompleteConfirmKey and dt.completion and dt.completion ~= dt.paragraphs[1].text then
            self:setText(dt.completion)
            return true
        end
        if button == "tab" then
            self:switchEdit(shift)
            return true
        end
        return nil
    end,

    -- Tab goes to the next input field under the same parent (in creation order); Shift+Tab goes to the previous
    switchEdit = function(self, backwards)
        dgsTriggerEvent("onDgsEditPreSwitch", self, backwards and true or false)
        local dt = self.dt
        if wasEventCancelled() or not dt.valid or not dt.enableTabSwitch then return false end
        local siblings = self.parent and self.parent.children or dgsGetRootElements()
        local mine = dt.editCounts
        local nearest, wrap
        for i = 1, #siblings do
            local other = siblings[i]
            local o = other.dt
            if other ~= self and o.type == "dgs-edit" and o.enabled and o.visible and not o.readOnly and o.enableTabSwitch then
                local id = o.editCounts
                if backwards then id = -id end
                local here = backwards and -mine or mine
                if id > here then
                    if not nearest or id < nearest[1] then nearest = { id, other } end
                elseif not wrap or id < wrap[1] then
                    wrap = { id, other }
                end
            end
        end
        local target = nearest or wrap
        if not target then return false end
        target = target[2]
        target:selectAll()
        dgsSetFocusedElement(target)
        dgsRaiseElement(target)
        dgsTriggerEvent("onDgsEditSwitched", target, dt.element)
        return true
    end,

    setCaretPosition = function(self, pos, select)
        dgsSyncTextInput(self)
        return self:moveCaretTo(1, pos or dgsParagraphLength(self.dt.paragraphs[1]), select)
    end,
    getCaretPosition = function(self)
        dgsSyncTextInput(self)
        return self.dt.cc
    end,
    getSelectionRange = function(self)
        dgsSyncTextInput(self)
        return min(self.dt.cc, self.dt.ac), max(self.dt.cc, self.dt.ac)
    end,
    setSelectionRange = function(self, from, to)
        self:setCaretPosition(from)
        return self:setCaretPosition(to, true)
    end,
    setAlignment = function(self, h, v)
        local now = self.dt.alignment
        self.dt.alignment = { h or now[1], v or now[2] }
        self:markPaint()
        return true
    end,
    getAlignment = function(self) return self.dt.alignment[1], self.dt.alignment[2] end,
}

gAutoCompleteParameters = {}         -- Argument name -> function(characters typed so far) returning the full word

dgsPlainMethods(dgsEdit, "paint", "rtlAutoDetect", "underline")

dgsRegisterProperties("dgs-edit", dgsMergeProperties(
    dgsTextFieldProperties("paint"),
    dgsPlainProperties("paint", "alignment", "underline", "underlineOffset", "underlineWidth", "rtlAutoDetect", "autoCompleteTextColor"),
    dgsPlainProperties("none", "enableTabSwitch", "clearSwitchPos", "autoCompleteConfirmKey", "autoCompleteSkip", "editCounts"), {
    autoComplete = {
        onSet = function(instance, list) instance:setAutoComplete(list) end,
        onGet = function(instance) return instance.dt.autoComplete end, dirty = false,
    },
    caretPos = {
        onSet = function(instance, pos) instance:moveCaretTo(1, pos, true) end,
        onGet = function(instance) return instance:getCaretPosition() end, dirty = false,
    },
    selectFrom = {
        onSet = function(instance, pos)
            local _, c = instance:clampPosition(1, pos)
            instance.dt.ac = c
            dgsTextInputStale(instance)
            instance:markPaint()
        end,
        onGet = function(instance) return instance.dt.ac end, dirty = false,
    },
    showPos = {
        onSet = function(instance, value) instance.dt.scrollX = -value; instance:markPaint() end,
        onGet = function(instance) return -instance.dt.scrollX end, dirty = false,
    },
}))

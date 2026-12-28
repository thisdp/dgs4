--[[
================================================================================
DGS4 editable text: the shared part of single-line edit boxes (dgsEdit) and multi-line memo boxes (dgsMemo)
================================================================================

Text is stored as paragraphs (separated by newlines), one table each; see core/functions/textLayout.lua. Changing one character only relayouts that paragraph.

Positions are (paragraph, after character N). The caret is dt.cl, dt.cc; the other end of the selection is dt.al, dt.ac;
when the two ends are equal there is no selection.

Images and animated images occupy one character in the text (U+FFFC), so the caret, selection, backspace and undo need no special handling for them.

See core/functions/textInput.lua for typing, IME and paste.
]]

local floor, max, min = math.floor, math.max, math.min
local sub, find, gsub = string.sub, string.find, string.gsub
local OBJECT = dgsObjectChar
local lengthOf, sliceOf = dgsParagraphLength, dgsParagraphSlice
local MOVES = { arrow_l = true, arrow_r = true, arrow_u = true, arrow_d = true, home = true, ["end"] = true, pgup = true, pgdn = true }

local parseRich, utf8Length = dgsParseRichText, dgsUtf8Length

class "dgsTextField" { extends = { dgsElement2D },
    -- Called in the subclass constructor
    initTextField = function(self, typeName, section, multiline)
        dgsElement2D.dgsElement2D(self, typeName)
        local style = self:useStyle(section)
        local dt = self.dt
        dt.multiline = multiline
        dt.paragraphs = { dgsParagraph("") }
        dt.cl, dt.cc, dt.al, dt.ac = 1, 0, 1, 0
        dt.caretTick = 0
        dt.bgColor, dt.bgColorBlur = style.bgColor, style.bgColorBlur
        dt.bgImage = dgsCreateTextureFromStyle(nil, dt.styleOwner, style.bgImage)
        dt.bgImageBlur = dgsCreateTextureFromStyle(nil, dt.styleOwner, style.bgImageBlur)
        dt.textColor = style.textColor
        dt.textSize = { style.textSize[1], style.textSize[2] }
        dt.caretColor, dt.caretStyle, dt.caretThick = style.caretColor, style.caretStyle, style.caretThick
        dt.caretOffset, dt.caretHeight, dt.caretWidth = style.caretOffset, style.caretHeight, { 1, 8, true }
        dt.selectColor, dt.selectColorBlur, dt.selectVisible = style.selectColor, style.selectColorBlur, true
        dt.padding = { style.padding[1], style.padding[2] }
        dt.maskText, dt.masked = style.maskText or "*", false
        dt.placeHolder, dt.placeHolderColor = style.placeHolder or "", style.placeHolderColor
        dt.placeHolderColorCoded, dt.placeHolderOffset = style.placeHolderColorCoded, style.placeHolderOffset or { 0, 0 }
        dt.placeHolderTextSize, dt.placeHolderVisibleWhenFocus = style.placeHolderTextSize, false
        dt.placeHolderIgnoreRenderTarget = style.placeHolderIgnoreRenderTarget
        dt.typingSound, dt.typingSoundVolume = style.typingSound, style.typingSoundVolume
        dt.readOnly, dt.readOnlyCaretShow, dt.allowCopy = false, false, true
        dt.maxLength = 0x3FFFFFFF
        dt.enableRedoUndoRecord, dt.historyMaxRecords = true, 100
        dt.undoHistory, dt.redoHistory = {}, {}
    end,

    destroy = function(self)
        dgsReleaseTextInput(self)
        return dgsElement2D.destroy(self)
    end,

    -- ==================== Positions ====================

    paragraph = function(self, l) return self.dt.paragraphs[l] end,

    -- The paragraph as drawn: password fields draw asterisks
    shown = function(self, l)
        local p = self.dt.paragraphs[l]
        if not self.dt.masked then return p end
        if not p.mask then p.mask = dgsParagraph((self.dt.maskText or "*"):rep(lengthOf(p))) end
        return p.mask
    end,

    clampPosition = function(self, l, c)
        local ps = self.dt.paragraphs
        l = max(1, min(#ps, floor(tonumber(l) or 1)))
        return l, max(0, min(lengthOf(ps[l]), floor(tonumber(c) or 0)))
    end,

    -- Count count characters from (l, c) forward (newline counts as one); can be negative
    seek = function(self, l, c, count)
        local ps = self.dt.paragraphs
        c = c + count
        while c < 0 and l > 1 do
            l = l - 1
            c = c + lengthOf(ps[l]) + 1
        end
        while l < #ps and c > lengthOf(ps[l]) do
            c = c - lengthOf(ps[l]) - 1
            l = l + 1
        end
        return self:clampPosition(l, c)
    end,

    -- Which character counting from the start
    indexOf = function(self, l, c)
        local ps = self.dt.paragraphs
        for i = 1, l - 1 do c = c + lengthOf(ps[i]) + 1 end
        return c
    end,

    -- Where the offset-th byte of the text is
    positionAtByte = function(self, offset)
        local ps = self.dt.paragraphs
        local l = 1
        while l < #ps and offset > #ps[l].text do
            offset = offset - #ps[l].text - 1
            l = l + 1
        end
        return l, utf8Length(sub(ps[l].text, 1, offset))
    end,

    hasSelection = function(self)
        local dt = self.dt
        return dt.cl ~= dt.al or dt.cc ~= dt.ac
    end,

    -- Selection in order
    orderedSelection = function(self)
        local dt = self.dt
        if dt.cl < dt.al or dt.cl == dt.al and dt.cc < dt.ac then return dt.cl, dt.cc, dt.al, dt.ac end
        return dt.al, dt.ac, dt.cl, dt.cc
    end,

    -- ==================== Get text ====================

    -- Full text with U+FFFC placeholders for images. Needed on every keystroke, so it is kept
    getInputText = function(self)
        local dt = self.dt
        if not dt.wholeText then
            local ps = dt.paragraphs
            if #ps == 1 then
                dt.wholeText = ps[1].text
            else
                local out = {}
                for i = 1, #ps do out[i] = ps[i].text end
                dt.wholeText = table.concat(out, "\n")
            end
        end
        return dt.wholeText
    end,

    getInputCaret = function(self)
        local dt = self.dt
        local caret = self:indexOf(dt.cl, dt.cc)
        if not self:hasSelection() then return caret, caret, 0 end
        local other = self:indexOf(dt.al, dt.ac)
        return caret, min(caret, other), math.abs(caret - other)
    end,

    -- Text between two positions. Images are replaced by their alt. Second return value is the style runs, counted from 1
    getRange = function(self, l1, c1, l2, c2, keepObjects)
        local ps = self.dt.paragraphs
        local out, spans, at = {}, nil, 0
        for l = l1, l2 do
            local p = ps[l]
            local a, b = l == l1 and c1 + 1 or 1, l == l2 and c2 or lengthOf(p)
            local text = sliceOf(p, a, b)
            if p.spans then
                spans = spans or {}
                local replaced, last = {}, a
                for _, span in ipairs(p.spans) do
                    local x, y = max(a, span[1]), min(b, span[2])
                    if x <= y then
                        spans[#spans + 1] = { at + x - a + 1, at + y - a + 1, span[3] }
                        if span[3].image and not keepObjects then
                            replaced[#replaced + 1] = sliceOf(p, last, x - 1)
                            replaced[#replaced + 1] = span[3].alt or ""
                            last = y + 1
                        end
                    end
                end
                if replaced[1] then
                    replaced[#replaced + 1] = sliceOf(p, last, b)
                    text = table.concat(replaced)
                end
            end
            out[#out + 1] = text
            at = at + max(0, b - a + 1) + 1
        end
        return table.concat(out, "\n"), spans and spans[1] and spans or nil
    end,

    getText = function(self)
        dgsSyncTextInput(self)
        local ps = self.dt.paragraphs
        for l = 1, #ps do
            if ps[l].spans then return (self:getRange(1, 0, #ps, lengthOf(ps[#ps]))) end
        end
        return self:getInputText()
    end,

    -- Content with styles and images, same format as setText accepts
    getRichText = function(self)
        dgsSyncTextInput(self)
        local out = {}
        for l, p in ipairs(self.dt.paragraphs) do
            local at, n = 1, lengthOf(p)
            if l > 1 then out[#out + 1] = { text = "\n" } end
            for _, span in ipairs(p.spans or {}) do
                if span[1] > at then out[#out + 1] = { text = sliceOf(p, at, span[1] - 1) } end
                local s = span[3]
                if s.image then
                    out[#out + 1] = { image = s.image, width = s.w, height = s.h, alt = s.alt, color = s.color }
                else
                    out[#out + 1] = { text = sliceOf(p, span[1], span[2]), color = s.color, font = s.font, scaleX = s.scaleX, scaleY = s.scaleY, bg = s.bg }
                end
                at = span[2] + 1
            end
            if at <= n then out[#out + 1] = { text = sliceOf(p, at, n) } end
        end
        return out
    end,

    getSelectedText = function(self)
        dgsSyncTextInput(self)
        return (self:getRange(self:orderedSelection()))
    end,

    getLength = function(self)
        dgsSyncTextInput(self)
        local ps = self.dt.paragraphs
        return self:indexOf(#ps, lengthOf(ps[#ps]))
    end,

    -- ==================== Modify text ====================

    -- Replace between two positions with text, returning the end of the new content
    replaceRange = function(self, l1, c1, l2, c2, text, spans)
        local dt = self.dt
        local ps = dt.paragraphs
        local first, last = ps[l1], ps[l2]
        dt.wholeText, dt.textDirty = nil, true
        if l1 == l2 and not find(text, "\n", 1, true) then
            local count = utf8Length(text)
            ps[l1] = dgsParagraph(sliceOf(first, 1, c1) .. text .. sliceOf(first, c2 + 1, lengthOf(first)),
                (first.spans or spans) and dgsShiftSpans(first.spans, c1 + 1, c2, count, spans))
            return l1, c1 + count
        end

        local pieces = {}
        for piece in (text .. "\n"):gmatch("(.-)\n") do pieces[#pieces + 1] = piece end
        local count = #pieces
        local tail, tailCount = sliceOf(last, c2 + 1, lengthOf(last)), lengthOf(last) - c2
        local tailSpans = last.spans and dgsShiftSpans(last.spans, 1, c2, 0)
        local fresh, at, k = {}, 0, 1
        local endColumn
        for i = 1, count do
            local piece = pieces[i]
            local n = utf8Length(piece)
            local own
            if spans then               -- Styles belonging to this paragraph in the new content
                for j = k, #spans do
                    local s = spans[j]
                    if s[1] > at + n then break end
                    local a, b = max(s[1], at + 1), min(s[2], at + n)
                    if a <= b then own = own or {}; own[#own + 1] = { a - at, b - at, s[3] } end
                    if s[2] <= at + n then k = j + 1 end
                end
            end
            at = at + n + 1
            local before = 0
            if i == 1 then
                own = (first.spans or own) and dgsShiftSpans(first.spans, c1 + 1, lengthOf(first), n, own)
                piece, before = sliceOf(first, 1, c1) .. piece, c1
            end
            if i == count then
                endColumn = before + n
                if tailSpans then
                    own = own or {}
                    for _, s in ipairs(tailSpans) do own[#own + 1] = { s[1] + endColumn, s[2] + endColumn, s[3] } end
                end
                piece = piece .. tail
            end
            fresh[i] = dgsParagraph(piece, own)
        end

        local removed = l2 - l1 + 1
        if removed == count then
            for i = 1, count do ps[l1 + i - 1] = fresh[i] end
        else
            local new = {}
            for i = 1, l1 - 1 do new[i] = ps[i] end
            for i = 1, count do new[l1 + i - 1] = fresh[i] end
            local shift = count - removed
            for i = l2 + 1, #ps do new[i + shift] = ps[i] end
            dt.paragraphs = new
        end
        return l1 + count - 1, endColumn
    end,

    --[[
    Change text and record it in the undo history. When kind is "type", consecutive typed characters (including IME composition) merge into one step.
    ]]
    editRange = function(self, l1, c1, l2, c2, text, spans, kind, keepCaret)
        local dt = self.dt
        if l1 == l2 and c1 == c2 and text == "" then return l1, c1 end
        local old = not dt.multiline and self:getInputText() or nil
        if dt.enableRedoUndoRecord and kind ~= "history" then
            local from = self:indexOf(l1, c1)
            local removed, removedSpans = self:getRange(l1, c1, l2, c2, true)
            local history = dt.undoHistory
            local last = not dt.breakHistory and history[#history] or nil       -- Moving the caret starts a new step
            dt.breakHistory = nil
            local now = getTickCount()
            local offset = last and from - last.from
            if kind == "type" and last and last.kind == "type" and now - last.tick < 1000 and offset >= 0 and not spans and not removedSpans
                and offset + utf8Length(removed) <= utf8Length(last.inserted) and not find(text, "[ \n]") then
                last.inserted = utf8.sub(last.inserted, 1, offset) .. text .. utf8.sub(last.inserted, offset + utf8Length(removed) + 1)
                last.tick = now
            elseif kind == "type" and last and last.kind == "type" and now - last.tick < 1000 and text == "" and last.inserted == ""
                and not spans and not removedSpans and not last.removedSpans and (offset == 0 or offset == -utf8Length(removed)) then
                -- Consecutive backspace or delete
                last.removed = offset == 0 and last.removed .. removed or removed .. last.removed
                last.from, last.tick = from, now
            else
                history[#history + 1] = { from = from, removed = removed, removedSpans = removedSpans, inserted = text, insertedSpans = spans,
                    kind = kind, tick = now }
                if #history > dt.historyMaxRecords then table.remove(history, 1) end
            end
            dt.redoHistory = {}
        end
        local el, ec = self:replaceRange(l1, c1, l2, c2, text, spans)
        if keepCaret then       -- The caret follows the text after it
            local function follow(l, c)
                if l < l1 or l == l1 and c <= c1 then return l, c end
                if l < l2 or l == l2 and c <= c2 then return el, ec end
                if l == l2 then return el, ec + c - c2 end
                return l + el - l2, c
            end
            dt.cl, dt.cc = self:clampPosition(follow(dt.cl, dt.cc))
            dt.al, dt.ac = self:clampPosition(follow(dt.al, dt.ac))
        else
            dt.cl, dt.cc, dt.al, dt.ac = el, ec, el, ec
        end
        dt.goalX, dt.caretEnd = nil, nil
        self:textChanged(old)
        return el, ec
    end,

    textChanged = function(self, old)
        local dt = self.dt
        dt.caretTick, dt.followCaret = getTickCount(), true
        dgsTextInputStale(self)
        if self.onTextChanged then self:onTextChanged(old) end
        if dt.multiline then self:markDirty() else self:markPaint() end
        dgsTriggerEvent("onDgsTextChange", self, old)
    end,

    -- Remove characters this box cannot contain, and cap at the maximum length
    cleanInput = function(self, text, room)
        local dt = self.dt
        text = gsub(text, "[%z\1-\8\11-\31\127]", "")
        text = gsub(text, OBJECT, "")
        if not dt.multiline then text = gsub(text, "[\n\t]", "") end
        if room and utf8Length(text) > room then text = utf8.sub(text, 1, max(0, room)) end
        return text
    end,

    applyTextFilter = function(self, text)
        local filter = self.dt.textFilter
        if not filter or filter == "" then return text end
        if type(filter) == "function" then return tostring(filter(text) or "") end
        return (utf8.gsub(text, filter, ""))
    end,

    -- See textInput.lua
    applyInput = function(self, from, to, inserted, old)
        local dt = self.dt
        if dt.readOnly then return false end
        local current = self:getInputText()
        if not from then            -- Put at the caret
            local l1, c1, l2, c2 = self:orderedSelection()
            local text = self:applyTextFilter(self:cleanInput(inserted, dt.maxLength - self:getLength()))
            if text ~= "" then self:typed(l1, c1, l2, c2, text) end
            return false
        end
        old = old or current
        local room = dt.maxLength < 0x3FFFFFFF and dt.maxLength - utf8Length(old) + utf8Length(sub(old, from + 1, to)) or nil
        local text = self:cleanInput(inserted, room)
        local exact = text == inserted
        if dt.textFilter and dt.textFilter ~= "" or old ~= current then
            local target = sub(old, 1, from) .. text .. sub(old, to + 1)
            local filtered = self:applyTextFilter(target)
            if filtered ~= target then exact = false end
            if filtered == current then return exact end
            local caret = min(#filtered, #self:applyTextFilter(sub(target, 1, from + #text)))
            from, to, text = dgsTextDifference(current, filtered, caret)
        end
        local l1, c1 = self:positionAtByte(from)
        local l2, c2 = self:positionAtByte(to)
        if from ~= to or text ~= "" then self:typed(l1, c1, l2, c2, text) end
        return exact
    end,

    typed = function(self, l1, c1, l2, c2, text)
        local dt = self.dt
        dt.byInput = true
        self:editRange(l1, c1, l2, c2, text, nil, "type")
        dt.byInput = nil
        if dt.typingSound and text ~= "" and fileExists(dt.typingSound) then
            local sound = playSound(dt.typingSound)
            if sound then setSoundVolume(sound, dt.typingSoundVolume or 1) end
        end
    end,

    -- Replace all text: a plain string, or rich text { { text = "A", color = red }, { image = tex, width = 20, height = 20, alt = ":)" } }
    setText = function(self, value)
        dgsSyncTextInput(self)
        local dt = self.dt
        if type(value) ~= "table" then value = tostring(value == nil and "" or value) end
        value = dgsTranslateSetText and dgsTranslateSetText(self, value) or value
        local text, spans = parseRich(value)
        text = gsub(text, "\r\n?", "\n")
        if not spans then
            text = self:applyTextFilter(text)
            if not dt.multiline then text = gsub(text, "\n", " ") end
            if utf8Length(text) > dt.maxLength then text = utf8.sub(text, 1, dt.maxLength) end
        end
        local old = not dt.multiline and self:getInputText() or nil
        -- Single-line box with unchanged text: caret does not move and no event fires
        if text == old and not spans and not dt.paragraphs[1].spans then return true end
        local oldL, oldC = dt.cl, dt.cc
        dt.paragraphs = { dgsParagraph("") }
        local l, c = self:replaceRange(1, 0, 1, 0, text, spans)
        -- Multi-line box: caret stays at its position; if the new text is shorter it stops at the end
        if dt.multiline then l, c = self:clampPosition(oldL, oldC) end
        dt.cl, dt.cc, dt.al, dt.ac = l, c, l, c
        dt.goalX, dt.caretEnd = nil, nil
        dt.undoHistory, dt.redoHistory = {}, {}
        self:textChanged(old)
        if dt.multiline and l == oldL and c == oldC then dt.followCaret = false end     -- Caret did not move and the view does not move either
        return true
    end,

    -- Insert at (l, c); without a position replace the selection. text can be rich text
    insertText = function(self, value, l, c, keepCaret)
        dgsSyncTextInput(self)
        local dt = self.dt
        local text, spans = parseRich(value)
        if not spans then
            text = self:cleanInput(gsub(text, "\r\n?", "\n"), dt.maxLength - self:getLength())
            text = self:applyTextFilter(text)
        end
        local l1, c1, l2, c2
        if l then
            l1, c1 = self:clampPosition(l, c)
            l2, c2 = l1, c1
        else
            l1, c1, l2, c2 = self:orderedSelection()
        end
        self:editRange(l1, c1, l2, c2, text, spans, "insert", keepCaret)
        return true
    end,

    -- Place an image (emoji) at the caret. alt is the text replacing it when extracting plain text, e.g. ":smile:"
    insertImage = function(self, image, width, height, alt, l, c)
        return self:insertText({ { image = image, width = width, height = height, alt = alt } }, l, c)
    end,

    deleteRange = function(self, l1, c1, l2, c2, keepCaret)
        dgsSyncTextInput(self)
        l1, c1 = self:clampPosition(l1, c1)
        l2, c2 = self:clampPosition(l2, c2)
        if l2 < l1 or l2 == l1 and c2 < c1 then l1, c1, l2, c2 = l2, c2, l1, c1 end
        self:editRange(l1, c1, l2, c2, "", nil, "delete", keepCaret)
        return true
    end,

    clearText = function(self) return self:setText("") end,

    -- ==================== Undo ====================

    stepHistory = function(self, from, to, undo)
        dgsSyncTextInput(self)
        local dt = self.dt
        if dt.readOnly then return false end
        local record = table.remove(dt[from])
        if not record then return false end
        dt[to][#dt[to] + 1] = record
        record.kind = nil               -- Do not merge later typed characters into this
        local out, outSpans = record.inserted, nil
        local back, backSpans = record.removed, record.removedSpans
        if not undo then out, back, backSpans = record.removed, record.inserted, record.insertedSpans end
        local l1, c1 = self:seek(1, 0, record.from)
        local l2, c2 = self:seek(l1, c1, utf8Length(out))
        self:editRange(l1, c1, l2, c2, back, backSpans, "history")
        return true
    end,
    undo = function(self) return self:stepHistory("undoHistory", "redoHistory", true) end,
    redo = function(self) return self:stepHistory("redoHistory", "undoHistory", false) end,

    -- ==================== Caret and selection ====================

    -- Move the caret. When select is true the other end of the selection does not move
    moveCaretTo = function(self, l, c, select, keepGoal)
        local dt = self.dt
        l, c = self:clampPosition(l, c)
        dt.cl, dt.cc = l, c
        if not select then dt.al, dt.ac = l, c end
        dt.caretTick, dt.followCaret, dt.breakHistory = getTickCount(), true, true
        if not keepGoal then dt.goalX = nil end
        dgsTextInputStale(self)
        self:markPaint()
        if self.onCaretMoved then self:onCaretMoved() end
        return true
    end,

    selectAll = function(self)
        dgsSyncTextInput(self)
        local dt = self.dt
        local ps = dt.paragraphs
        dt.al, dt.ac = #ps, lengthOf(ps[#ps])
        dt.cl, dt.cc = 1, 0
        dgsTextInputStale(self)
        self:markPaint()
        return true
    end,
    clearSelection = function(self)
        self.dt.al, self.dt.ac = self.dt.cl, self.dt.cc
        dgsTextInputStale(self)
        self:markPaint()
        return true
    end,

    moveHorizontal = function(self, left, byWord, select)
        local dt = self.dt
        self:ensureText()
        if self:hasSelection() and not select and not byWord then
            local l1, c1, l2, c2 = self:orderedSelection()
            local _, step = dgsLineStep(self:shown(dt.cl), dt.cc, left)
            if step < 0 then return self:moveCaretTo(l1, c1) end
            return self:moveCaretTo(l2, c2)
        end
        dt.caretEnd = nil
        local p = self:shown(dt.cl)
        local target, step = dgsLineStep(p, dt.cc, left)
        if not target then      -- At the start or end of this paragraph, go to the adjacent paragraph
            local l = dt.cl + step
            if not dt.paragraphs[l] then return self:moveCaretTo(dt.cl, dt.cc, select) end
            return self:moveCaretTo(l, step > 0 and 0 or lengthOf(dt.paragraphs[l]), select)
        end
        if byWord then target = dgsWordStep(p, dt.cc, step) end
        return self:moveCaretTo(dt.cl, target, select)
    end,

    -- ==================== Clipboard ====================

    copySelection = function(self, cut)
        local dt = self.dt
        if not dt.allowCopy or dt.masked or not self:hasSelection() then return false end
        local l1, c1, l2, c2 = self:orderedSelection()
        setClipboard((self:getRange(l1, c1, l2, c2)))
        if cut and not dt.readOnly then self:editRange(l1, c1, l2, c2, "", nil, "delete") end
        return true
    end,

    -- ==================== Keyboard ====================

    -- Keys that repeat while held. Typing, backspace, delete and paste are repeated by guiMemo itself, see textInput.lua
    repeatsKey = function(self, button)
        if MOVES[button] then return true end
        return (button == "z" or button == "y") and (getKeyState("lctrl") or getKeyState("rctrl"))
    end,

    -- Let guiMemo select one word before or after the caret, so backspace/delete removes it together
    selectWord = function(self, button)
        if self:hasSelection() then return end
        self:ensureText()
        local dt = self.dt
        local target = dgsWordStep(self:shown(dt.cl), dt.cc, button == "delete" and 1 or -1)
        if target == dt.cc then return end
        dgsTextInputSelect(self, self:indexOf(dt.cl, min(target, dt.cc)), math.abs(target - dt.cc))
        dt.breakHistory = true
    end,

    onKey = function(self, button, press)
        if not press then return false end
        local dt = self.dt
        dgsTextInputKey(self)
        local shift = getKeyState("lshift") or getKeyState("rshift")
        local ctrl = getKeyState("lctrl") or getKeyState("rctrl")
        if MOVES[button] then dgsTextInputHeld(self, button, "move") end
        if self.onSpecialKey then
            local used = self:onSpecialKey(button, shift, ctrl)
            if used ~= nil then return used end
        end
        if button == "arrow_l" or button == "arrow_r" then
            self:moveHorizontal(button == "arrow_l", ctrl, shift)
        elseif button == "home" then
            self:moveToEdge(false, ctrl, shift)
        elseif button == "end" then
            self:moveToEdge(true, ctrl, shift)
        elseif (button == "backspace" or button == "delete") and not dt.readOnly then
            if ctrl then
                self:selectWord(button)
                dgsTextInputHeld(self, button, "word")
            elseif shift and button == "delete" then        -- Shift+Delete is cut; the selection is deleted by guiMemo
                self:copySelection()
            end
            return false
        elseif ctrl and button == "insert" then
            self:copySelection()
        elseif ctrl and (button == "c" or button == "x") then
            dgsTextInputHeld(self, button, "copy")
            -- Do not let guiMemo copy by itself: passwords must not be copied, and images must become text
            local caret = self:getInputCaret()
            self:copySelection(button == "x")
            dgsTextInputFlush(self)
            dgsTextInputSelect(self, button == "x" and self:getInputCaret() or caret, 0)
            dgsTextInputStale(self)
        elseif ctrl and button == "a" then
            self:selectAll()
        elseif ctrl and button == "z" then
            if shift then self:redo() else self:undo() end
        elseif ctrl and button == "y" then
            self:redo()
        else
            return false
        end
        return true
    end,

    onFocusChange = function(self, focused)
        local dt = self.dt
        dt.caretTick = getTickCount()
        if focused then
            if gElementState.focused == self then dgsTakeTextInput(self) end
        else
            dgsReleaseTextInput(self)
            dt.selecting = nil
        end
        if dt.acceptFiles then dgsUsePasteHandler(self, focused) end
    end,

    -- ==================== Mouse ====================

    onMouseDown = function(self, button, x, y)
        if not dgsIsButtonAllowed(self, button) then return end
        local dt = self.dt
        if gElementState.focused == self then dgsTakeTextInput(self) end
        dgsSyncTextInput(self)
        self:ensureText()
        local now, last = getTickCount(), dt.lastPress
        local times = last and now - last[1] <= gMultiClickInterval and math.abs(x - last[2]) < 4 and math.abs(y - last[3]) < 4 and last[4] % 3 + 1 or 1
        dt.lastPress = { now, x, y, times }
        local l, c, side, atEnd = self:hit(x, y)
        if times == 1 then
            dt.caretEnd = atEnd
            self:moveCaretTo(l, c, getKeyState("lshift") or getKeyState("rshift"))
        elseif times == 2 then
            local a, b = dgsWordAt(self:shown(l), c, side)
            self:moveCaretTo(l, a)
            self:moveCaretTo(l, b, true)
        elseif dt.multiline then
            self:moveCaretTo(l, 0)
            self:moveCaretTo(l, lengthOf(dt.paragraphs[l]), true)
        else
            self:moveCaretTo(1, lengthOf(dt.paragraphs[1]))
            self:moveCaretTo(1, 0, true)
        end
        -- After double/triple click, dragging selects one more word/paragraph at a time
        dt.selecting = times
        local l1, c1, l2, c2 = self:orderedSelection()
        dt.selectedWord = { l1, c1, l2, c2 }
    end,

    onMouseUp = function(self) self.dt.selecting = nil end,

    onDrag = function(self, x, y)
        local dt = self.dt
        if not dt.selecting then return end
        dt.dragX, dt.dragY = x, y
        local l, c, side, atEnd = self:hit(x, y)
        if dt.selecting > 1 then
            local from = dt.selectedWord
            local first, last = c, c
            if dt.selecting == 2 then first, last = dgsWordAt(self:shown(l), c, side)
            elseif dt.multiline then first, last = 0, lengthOf(dt.paragraphs[l])
            else return end
            if l < from[1] or l == from[1] and first < from[2] then
                dt.al, dt.ac = from[3], from[4]
                self:moveCaretTo(l, first, true)
            else
                dt.al, dt.ac = from[1], from[2]
                if l == from[3] and last < from[4] then last = from[4] end
                self:moveCaretTo(l, last, true)
            end
        elseif l ~= dt.cl or c ~= dt.cc then
            dt.caretEnd = atEnd
            self:moveCaretTo(l, c, true)
        end
        dgsRequestFrame(self)
    end,

    -- Keep scrolling even when dragged outside the box without moving
    onFrame = function(self, now)
        local dt = self.dt
        if not dt.selecting or not dt.dragX then return end
        local L, T, R, B = self:textBox()
        if dt.dragX < L or dt.dragX > R or dt.multiline and (dt.dragY < T or dt.dragY > B) then
            if now - (dt.dragTick or 0) >= 30 then
                dt.dragTick = now
                self:onDrag(dt.dragX, dt.dragY)
            else
                dgsRequestFrame(self)
            end
        end
    end,

    -- ==================== Layout and drawing ====================

    -- Lay out all changed paragraphs. No wrapping when width is nil
    layoutText = function(self, width, wrap)
        local dt = self.dt
        local font = dgsGetElementFont(self)
        local sx, sy = dt.textSize[1], dt.textSize[2] or dt.textSize[1]
        local direction = dt.rtl and 1 or nil
        local base = dt.textBase
        local all = not base or base.font ~= font or base.sx ~= sx or base.sy ~= sy or base.direction ~= direction
            or base.width ~= width or base.wrap ~= wrap or base.masked ~= dt.masked or base.maskText ~= dt.maskText
        if not all and not dt.textDirty then return base end
        if all then
            if base and base.maskText ~= dt.maskText then for _, p in ipairs(dt.paragraphs) do p.mask = nil end end
            base = { font = font, sx = sx, sy = sy, direction = direction, width = width, wrap = wrap, masked = dt.masked, maskText = dt.maskText }
            dt.textBase = base
        end
        local ps, y = dt.paragraphs, 0
        for l = 1, #ps do
            local p = self:shown(l)
            if all or not p.lines then dgsLayoutParagraph(p, width, base, wrap) end
            p.y = y
            y = y + p.height
        end
        dt.textHeight, dt.textDirty, dt.textWidth = y, false, nil
        return base
    end,

    -- Which line of its paragraph the caret is on
    caretLine = function(self, l, c, atEnd)
        local lines = self:shown(l).lines
        for i = 1, #lines do
            local line = lines[i]
            if c < line.to or i == #lines or c == line.to and atEnd then return line end
        end
    end,

    textShadow = function(self)
        local shadow = self.dt.shadow
        return type(shadow) == "table" and type(shadow[1]) == "number" and shadow or nil
    end,

    drawBackground = function(self, focused)
        local dt = self.dt
        local c = dt.cache
        local color = focused and dt.bgColor or dt.bgColorBlur or dt.bgColor
        local image = focused and dt.bgImage or dt.bgImageBlur or dt.bgImage
        dgsDrawFill(image or nil, c.position.x, c.position.y, c.size.w, c.size.h, applyColorAlpha(dgsDisabledColor(self, color), c.alpha), dt.postGUI)
    end,

    showsPlaceHolder = function(self, focused)
        local dt = self.dt
        local ps = dt.paragraphs
        return dt.placeHolder and dt.placeHolder ~= "" and #ps == 1 and ps[1].text == "" and (not focused or dt.placeHolderVisibleWhenFocus)
    end,

    drawPlaceHolder = function(self, left, top, right, bottom, alignX, alignY)
        local dt = self.dt
        local size = dt.placeHolderTextSize or dt.textSize
        local ox, oy = dt.placeHolderOffset[1], dt.placeHolderOffset[2]
        local text = dt.placeHolder
        local color = applyColorAlpha(dt.placeHolderColor, dt.cache.alpha)
        dgsDrawText(text, left + ox, top + oy, right + ox, bottom + oy, color, size[1], size[2] or size[1],
            dt.placeHolderFont or dgsGetElementFont(self), alignX, alignY, not dt.placeHolderIgnoreRenderTarget and not dt.placeHolderColorCoded,
            false, dt.postGUI, dt.placeHolderColorCoded and true or false)
    end,

    caretVisible = function(self)
        local dt = self.dt
        return not dt.readOnly or dt.readOnlyCaretShow
    end,

    -- The caret blinks every half second. Time is checked only when drawing; commands are not re-recorded for it
    drawCaret = function(self, x, y, w, h)
        local dt = self.dt
        dgsDrawCall(dgsDrawBlinkingCaret, dt, { x, y, w, h, applyColorAlpha(dt.caretColor, dt.cache.alpha), dt.postGUI and true or false })
    end,

    getNaturalSize = function(self)
        self:ensureText()
        local dt = self.dt
        local width = 0
        for l = 1, #dt.paragraphs do
            local p = self:shown(l)
            for _, line in ipairs(p.lines) do width = max(width, dgsLineWidth(p, line, dt.textBase)) end
        end
        return width + dt.padding[1] * 2, dt.textHeight + (dt.padding[2] or 0) * 2
    end,

    setReadOnly = function(self, state)
        self.dt.readOnly = state and true or false
        dgsTextInputReadOnly(self, state)
        self:markPaint()
        return true
    end,
    getReadOnly = function(self) return self.dt.readOnly end,
    setMasked = function(self, state)
        self.dt.masked, self.dt.textDirty = state and true or false, true
        self:markPaint()
        return true
    end,
    getMasked = function(self) return self.dt.masked end,
    setMaxLength = function(self, count, keepText)
        self.dt.maxLength = count
        if not keepText and self:getLength() > count then
            local l, c = self:seek(1, 0, count)
            local ps = self.dt.paragraphs
            self:deleteRange(l, c, #ps, lengthOf(ps[#ps]), true)
        end
        return true
    end,
    setTypingSound = function(self, path, volume)
        self.dt.typingSound = path or false
        if volume then self.dt.typingSoundVolume = volume end
        return true
    end,
    setFont = function(self, font)
        self.dt.font = dgsTranslateSetFont(self, font)
        if self.dt.multiline then self:markDirty() else self:markPaint() end
        return true
    end,
    setTextSize = function(self, sx, sy)
        self.dt.textSize = { sx or 1, sy or sx or 1 }
        if self.dt.multiline then self:markDirty() else self:markPaint() end
        return true
    end,
    setCaretStyle = function(self, style) return dgsSetProperty(self, "caretStyle", style == "underline" and 1 or style == "line" and 0 or style) end,
    setBGColor = function(self, color, blurColor)
        self.dt.bgColor = color
        if blurColor ~= nil then self.dt.bgColorBlur = blurColor end
        self:markPaint()
        return true
    end,
    getBGColor = function(self) return self.dt.bgColor, self.dt.bgColorBlur end,
    setBGImage = function(self, image, blurImage)
        self.dt.bgImage = image or false
        if blurImage ~= nil then self.dt.bgImageBlur = blurImage end
        self:markPaint()
        return true
    end,
    getBGImage = function(self) return self.dt.bgImage, self.dt.bgImageBlur end,
    setSelectColor = function(self, color, blurColor)
        self.dt.selectColor = color
        if blurColor then self.dt.selectColorBlur = blurColor end
        self:markPaint()
        return true
    end,
    getSelectColor = function(self) return self.dt.selectColor, self.dt.selectColorBlur end,
    setPadding = function(self, x, y) return dgsSetProperty(self, "padding", { x, y or x }) end,
    getPadding = function(self) return self.dt.padding[1], self.dt.padding[2] end,
    setUndoEnabled = function(self, state) self.dt.enableRedoUndoRecord = state and true or false return true end,
    getUndoEnabled = function(self) return self.dt.enableRedoUndoRecord end,
}

function dgsDrawBlinkingCaret(dt, box)
    if (getTickCount() - dt.caretTick) % 1000 >= 500 then return end
    dxDrawRectangle(box[1], box[2], box[3], box[4], box[5], box[6])
end

dgsTextMethods(dgsTextField)
dgsPlainMethods(dgsTextField, "paint", "placeHolder", "placeHolderColor", "placeHolderFont", "placeHolderOffset", "placeHolderTextSize", "caretColor",
    "caretThick", "caretHeight", "caretOffset", "maskText", "textFilter", "allowCopy", "typingSoundVolume", "maxLength", "typingSound", "caretStyle")

-- Properties shared by Edit and Memo. how is whether to relayout ("layout") or repaint only ("paint") after a change
function dgsTextFieldProperties(how)
    return dgsMergeProperties(
        dgsTextProperties(),
        dgsPlainProperties(how, "padding", "rtl", "maskText"),
        dgsPlainProperties("paint", "bgColor", "bgColorBlur", "bgImage", "bgImageBlur", "caretColor", "caretStyle", "caretThick", "caretOffset",
            "caretHeight", "caretWidth", "selectColor", "selectColorBlur", "selectVisible", "placeHolder", "placeHolderColor",
            "placeHolderColorCoded", "placeHolderOffset", "placeHolderTextSize", "placeHolderFont", "placeHolderVisibleWhenFocus",
            "placeHolderIgnoreRenderTarget", "readOnlyCaretShow"),
        { acceptFiles = { plain = true, dirty = false, changed = function(self, value)     -- Can paste images and files, see plugin/dgsPasteHandler.lua
            if gElementState.focused == self then dgsUsePasteHandler(self, value) end
        end } },
        dgsPlainProperties("none", "allowCopy", "typingSound", "typingSoundVolume", "textFilter", "enableRedoUndoRecord",
            "historyMaxRecords", "undoHistory", "redoHistory", "insertMode"), {
        text = {
            onSet = function(instance, value) instance:setText(value) end,
            onGet = function(instance) return instance:getText() end, dirty = false,
        },
        readOnly = {
            onSet = function(instance, value) instance:setReadOnly(value) end,
            onGet = function(instance) return instance.dt.readOnly end, dirty = false,
        },
        masked = {
            onSet = function(instance, value) instance:setMasked(value) end,
            onGet = function(instance) return instance.dt.masked end, dirty = false,
        },
        maxLength = {
            onSet = function(instance, value) instance:setMaxLength(value) end,
            onGet = function(instance) return instance.dt.maxLength end, dirty = false,
        },
    })
end

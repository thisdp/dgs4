--[[
================================================================================
DGS 3 compatibility: edit boxes, memo boxes, scrollbars
================================================================================

DGS 3 positions are written as (character, line); DGS 4 uses (line, character), so they are swapped here.
Anything not listed here (SetMasked, SetPlaceHolder, ...) is wired by create.lua straight to the method of the same name.
]]

local need = dgsNeedElement
local EDIT, MEMO = "dgs-dxedit", "dgs-dxmemo"

local function number(value, name, argument)
    if type(value) ~= "number" then error(dgsGenAsrt(value, name, argument, "number"), 3) end
    return value
end

-- ==================== Edit boxes ====================

function dgsEditMoveCaret(edit, offset, select)
    local self = need(edit, "dgsEditMoveCaret", 1, EDIT)
    number(offset, "dgsEditMoveCaret", 2)
    return self:setCaretPosition(math.max(0, self:getCaretPosition() + math.floor(offset)), select)
end

function dgsEditInsertText(edit, index, text)
    local self = need(edit, "dgsEditInsertText", 1, EDIT)
    if text == nil then index, text = nil, index end
    return self:insertText(text, index and 1, index, true)
end

function dgsEditReplaceText(edit, from, to, text, keepCaret)
    local self = need(edit, "dgsEditReplaceText", 1, EDIT)
    dgsSyncTextInput(self)
    local _, a = self:clampPosition(1, math.min(from, to))
    local _, b = self:clampPosition(1, math.max(from, to))
    self:editRange(1, a, 1, b, self:applyTextFilter(self:cleanInput(tostring(text))), nil, "insert", keepCaret)
    return true
end

function dgsEditDeleteText(edit, from, to, keepCaret)
    return need(edit, "dgsEditDeleteText", 1, EDIT):deleteRange(1, number(from, "dgsEditDeleteText", 2), 1, number(to, "dgsEditDeleteText", 3), keepCaret)
end

function dgsEditGetPartOfText(edit, from, to, delete)
    local self = need(edit, "dgsEditGetPartOfText", 1, EDIT)
    dgsSyncTextInput(self)
    local _, a = self:clampPosition(1, from or 0)
    local _, b = self:clampPosition(1, to or 0x3FFFFFFF)
    if a > b then a, b = b, a end
    local text = self:getRange(1, a, 1, b)
    if delete then self:deleteRange(1, a, 1, b) end
    return text
end

function dgsEditSetUnderlined(edit, state) return dgsSetProperty(need(edit, "dgsEditSetUnderlined", 1, EDIT), "underline", state and true or false) end
function dgsEditGetUnderlined(edit) return need(edit, "dgsEditGetUnderlined", 1, EDIT).dt.underline or false end

-- autoComplete's format is in dgsEdit.lua
function dgsEditAddAutoComplete(edit, word, sensitive, advanced)
    local self = need(edit, "dgsEditAddAutoComplete", 1, EDIT)
    local list = self.dt.autoComplete
    if type(word) == "table" then
        if advanced then
            local item = { sensitive or false }
            for i = 2, #word do item[i] = word[i] end
            list[word[1]] = item
        else
            for key, value in pairs(word) do
                if sensitive ~= nil then value = sensitive end
                list[key] = value
            end
        end
    elseif type(word) == "string" then
        list[word] = sensitive or false
    else
        return false
    end
    return self:setAutoComplete(list)
end

function dgsEditRemoveAutoComplete(edit, word)
    local self = need(edit, "dgsEditRemoveAutoComplete", 1, EDIT)
    local list = self.dt.autoComplete
    if type(word) == "table" then
        for key in pairs(word) do list[key] = nil end
    elseif type(word) == "string" then
        list[word] = nil
    else
        return false
    end
    return self:setAutoComplete(list)
end
dgsEditDeleteAutoComplete = dgsEditRemoveAutoComplete

function dgsEditAutoCompleteAddParameterFunction(name, code)
    local fn, problem = loadstring(code)
    if not fn then error(dgsGenAsrt(code, "dgsEditAutoCompleteAddParameterFunction", 2, nil, nil, nil, problem), 2) end
    gAutoCompleteParameters[name] = fn
    return true
end
function dgsEditAutoCompleteRemoveParameterFunction(name) gAutoCompleteParameters[name] = nil return true end

-- The sound file path is resolved relative to the resource that made the call
local function typingSound(prefix, typeName)
    _G[prefix .. "SetTypingSound"] = function(handle, path, volume)
        local self = need(handle, prefix .. "SetTypingSound", 1, typeName)
        if path and sourceResource and sourceResource ~= resource and not path:find(":") then path = ":" .. getResourceName(sourceResource) .. "/" .. path end
        if path and not fileExists(path) then error(dgsGenAsrt(path, prefix .. "SetTypingSound", 2, nil, nil, nil, "Couldn't find such file '" .. path .. "'"), 2) end
        return self:setTypingSound(path, volume)
    end
end
typingSound("dgsEdit", EDIT)
typingSound("dgsMemo", MEMO)

-- ==================== Memo boxes ====================

function dgsMemoSetCaretPosition(memo, index, line, select, noChangeLine)
    local self = need(memo, "dgsMemoSetCaretPosition", 1, MEMO)
    dgsSyncTextInput(self)
    local targetLine = self:clampPosition(line or self.dt.cl, 0)
    local targetIndex = index
    if targetIndex == nil then
        local _, length = self:clampPosition(targetLine, 0x3FFFFFFF)
        targetIndex = length
    end
    -- In the old version, an index past this line moves to the next line; with noChangeLine true it stays on this line
    if noChangeLine then return self:moveCaretTo(targetLine, targetIndex, select) end
    local l, c = self:seek(targetLine, 0, targetIndex)
    return self:moveCaretTo(l, c, select)
end

function dgsMemoGetCaretPosition(memo)
    local line, index = need(memo, "dgsMemoGetCaretPosition", 1, MEMO):getCaretPosition()
    return index, line
end

function dgsMemoMoveCaret(memo, indexOffset, lineOffset, select, noChangeLine)
    local self = need(memo, "dgsMemoMoveCaret", 1, MEMO)
    dgsSyncTextInput(self)
    if (lineOffset or 0) ~= 0 then self:moveVertical(lineOffset, select) end
    if (indexOffset or 0) ~= 0 then
        local offset = math.floor(indexOffset)
        if noChangeLine then
            local line = self.dt.cl
            local _, length = self:clampPosition(line, 0x3FFFFFFF)
            self:moveCaretTo(line, math.max(0, math.min(length, self.dt.cc + offset)), select)
        else
            local line, index = self:seek(self.dt.cl, self.dt.cc, offset)
            self:moveCaretTo(line, index, select)
        end
    end
    return true
end

-- Starting from (character, line), text past this line moves to another line; with transformLine false it stays on this line
function dgsMemoSeekPosition(memo, index, line, transformLine)
    local self = need(memo, "dgsMemoSeekPosition", 1, MEMO)
    dgsSyncTextInput(self)
    local targetLine = math.max(1, math.min(#self.dt.paragraphs, line))
    if transformLine == false then
        local _, c = self:clampPosition(targetLine, index)
        return c, targetLine
    end
    local l, c = self:seek(targetLine, 0, index)
    return c, l
end

function dgsMemoGetLineLength(memo, line)
    local self = need(memo, "dgsMemoGetLineLength", 1, MEMO)
    dgsSyncTextInput(self)
    local p = self.dt.paragraphs[line or self.dt.cl]
    return p and dgsParagraphLength(p) or 0
end

function dgsMemoAppendText(memo, text, keepCaret)
    return need(memo, "dgsMemoAppendText", 1, MEMO):appendText(text, keepCaret)
end

function dgsMemoInsertText(memo, index, line, text, keepCaret)
    local self = need(memo, "dgsMemoInsertText", 1, MEMO)
    line, index = number(line, "dgsMemoInsertText", 3), number(index, "dgsMemoInsertText", 2)
    local caretIndex, caretLine = dgsMemoGetCaretPosition(memo)
    -- Inserting after the cursor leaves the cursor unchanged
    return self:insertText(text, line, index, keepCaret or line > caretLine or line == caretLine and index > caretIndex)
end

function dgsMemoDeleteText(memo, fromIndex, fromLine, toIndex, toLine, keepCaret)
    return need(memo, "dgsMemoDeleteText", 1, MEMO):deleteRange(fromLine, fromIndex, toLine, toIndex, keepCaret)
end

function dgsMemoGetPartOfText(memo, fromIndex, fromLine, toIndex, toLine, delete)
    local self = need(memo, "dgsMemoGetPartOfText", 1, MEMO)
    dgsSyncTextInput(self)
    local l1, c1 = self:clampPosition(fromLine or 1, fromIndex or 0)
    local l2, c2 = self:clampPosition(toLine or 0x3FFFFFFF, toIndex or 0x3FFFFFFF)
    if l2 < l1 or l2 == l1 and c2 < c1 then l1, c1, l2, c2 = l2, c2, l1, c1 end
    local text = self:getRange(l1, c1, l2, c2)
    if delete then self:deleteRange(l1, c1, l2, c2) end
    return text
end

function dgsMemoSetSelectedArea(memo, fromIndex, fromLine, a, b)
    local self = need(memo, "dgsMemoSetSelectedArea", 1, MEMO)
    dgsSyncTextInput(self)
    local line, index
    if a == "all" then line, index = 0x3FFFFFFF, 0x3FFFFFFF
    elseif b then line, index = b, a
    else line, index = self:seek(fromLine, fromIndex, a or 0) end
    self:moveCaretTo(line, index)
    return self:moveCaretTo(fromLine, fromIndex, true)
end

function dgsMemoGetSelectedArea(memo)
    local dt = need(memo, "dgsMemoGetSelectedArea", 1, MEMO).dt
    return dt.cc, dt.cl, dt.ac, dt.al
end

function dgsMemoSetWordWrapState(memo, state)
    if state == true then state = 1 elseif state ~= 1 and state ~= 2 then state = false end
    return dgsSetProperty(need(memo, "dgsMemoSetWordWrapState", 1, MEMO), "wordWrap", state)
end
function dgsMemoGetWordWrapState(memo) return need(memo, "dgsMemoGetWordWrapState", 1, MEMO).dt.wordWrap end

-- ==================== Components with scrollbars ====================

for _, name in ipairs({ "ScrollPane", "ScalePane", "Memo", "GridList" }) do
    local prefix, typeName = "dgs" .. name, "dgs-dx" .. name:lower()
    _G[prefix .. "GetScrollBar"] = function(handle)       -- A table: { vertical, horizontal }
        local vertical, horizontal = need(handle, prefix .. "GetScrollBar", 1, typeName):getScrollBar()
        return { vertical.dt.element, horizontal.dt.element }
    end
    _G[prefix .. "GetVerticalScrollPosition"] = function(handle)
        return (need(handle, prefix .. "GetVerticalScrollPosition", 1, typeName):getScrollPosition())
    end
    _G[prefix .. "GetHorizontalScrollPosition"] = function(handle)
        return (select(2, need(handle, prefix .. "GetHorizontalScrollPosition", 1, typeName):getScrollPosition()))
    end
    _G[prefix .. "SetVerticalScrollPosition"] = function(handle, position)
        return need(handle, prefix .. "SetVerticalScrollPosition", 1, typeName):setScrollPosition(position)
    end
    _G[prefix .. "SetHorizontalScrollPosition"] = function(handle, position)
        return need(handle, prefix .. "SetHorizontalScrollPosition", 1, typeName):setScrollPosition(nil, position)
    end
end

-- ==================== Elements attached inside a table ====================

function dgsAttachToGridList(element, gridlist, row, column)
    local child = need(element, "dgsAttachToGridList", 1)
    local grid = need(gridlist, "dgsAttachToGridList", 2, "dgs-dxgridlist")
    dgsDetachElements(child)
    return grid:attachElement(child, number(row, "dgsAttachToGridList", 3), number(column, "dgsAttachToGridList", 4))
end

function dgsGetAttachedGridList(element)
    local child = need(element, "dgsGetAttachedGridList", 1)
    if not child.dt.cell then return false, false, false end
    return child.parent.dt.element, child.parent:getAttachedCell(child)
end

function dgsDetachFromGridList(element)
    local child = need(element, "dgsDetachFromGridList", 1)
    if not child.dt.cell then return false end
    return child:setParent(child.parent)       -- Stay inside the table, but stop following the cell
end

-- ==================== How much space text takes ====================

-- A component's own getTextSize is the text scale factor; these DGS 3 functions are the width and height at which text is drawn
for _, kind in ipairs({ "Label", "Button", "Window" }) do
    local name = "dgs" .. kind .. "GetTextSize"
    _G[name] = function(handle)
        local self = need(handle, name, 1, "dgs-dx" .. kind:lower())
        dgsUpdateDirtyElements()
        return dgsMeasureElementText(self, self.dt.cache.size and self.dt.cache.size.w)
    end
end

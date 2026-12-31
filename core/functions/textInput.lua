--[[
================================================================================
DGS4 typing: all input fields share one hidden GUI text box
================================================================================

In MTA only CEGUI input fields support IME and paste, so an invisible guiMemo is borrowed.

The full text, caret and selection of the DGS input field currently being typed into are kept in this guiMemo at all times:
during IME composition the system first sends backspaces to delete the previous spelling before writing the new one; Japanese IME candidate confirmation does the same.
If guiMemo were cleared on every typed character, those backspaces would have nothing to delete and the spelling would stay in the box.

  Typing, paste, backspace, delete, IME   done by guiMemo itself; we compare text before and after and move the difference into the input field
  Caret move, select, undo, cut/copy       done by the input field itself; it then tells guiMemo before the next frame or next key

Several things found in the MTA source determine the approach below:
  · onClientKey fires first, then guiMemo will always handle the same key too; cancelling the event cannot stop it.
  · during IME composition there is no onClientKey.
  · on paste the text changes first (triggering onClientGUIChanged), then the caret moves, so only mark it in the event and read later.
  · guiGetText returns the memo's text with an extra newline at the end.
  · key repeats while held have no onClientKey, but guiMemo handles them anyway: typing, backspace, delete, paste repeat,
    and arrow keys make its own caret drift. See held below.

When an input field has filter rules (no newline, length limit, textFilter), guiMemo's text differs from the input field's.
It cannot be changed back immediately: composition may be in progress, and after the change the system's following backspaces would delete the wrong thing. Wait for the next real key press.

The input field must provide:
  getInputText()                 all current text
  getInputCaret()                caret, selection start, selection length (in characters)
  applyInput(from, to, text, old)
                                  replace bytes from through to of old (current text if omitted) with text;
                                  if from is omitted put it at the caret. Returns true if inserted as is, false if filtered
================================================================================
]]

local sub, byte = string.sub, string.byte
local min, floor = math.min, math.floor

local holder, memo
local owner                 -- Element currently being typed into
local raw, base = "", ""    -- Current text in guiMemo; text at the last time it matched the input field
local changed = false       -- guiMemo text changed and has not been moved over yet
local stale = false         -- Caret, selection or text was modified by the input field and not yet told to guiMemo
local differs = false       -- The two sides differ after filtering
local keyed = false         -- A real key has been pressed once
local entering = false
--[[
held: keys currently down that guiMemo repeats by itself { key, what to do }; on release tell guiMemo the caret and selection again.
  "move"   move the caret. The real caret is moved by the input field itself
  "copy"   guiMemo cannot copy by itself (passwords, images), so its selection stays empty until release
  "word"   Ctrl+Backspace, Ctrl+Delete: keep selecting the next word for guiMemo so each repeat deletes one
]]
local held

local function create()
    holder = guiCreateLabel(-1, -1, 0, 0, "", true)
    memo = guiCreateMemo(0, 0, 4000, 100, "", false, holder)
    guiSetProperty(memo, "WordWrap", "False")
    addEventHandler("onClientGUIChanged", memo, function() changed = true end, false)
    addEventHandler("onClientGUIBlur", memo, function()
        if not entering and owner and gElementState.focused == owner then dgsClearFocus() end
    end, false)
    addEventHandler("onClientElementDestroy", memo, function() memo = nil end, false)
end

-- Move back from byte i to the start of a character
local function charStart(text, i)
    while i > 0 do
        local b = byte(text, i + 1)
        if not b or b < 128 or b >= 192 then break end
        i = i - 1
    end
    return i
end

--[[
Find which part old → new replaced: returns the replaced start and end (bytes in old), and the new content.
The caret is always after the new content; this distinguishes which "a" was deleted in "aaa".
]]
local function difference(old, new, caret)
    local oldSize, newSize = #old, #new
    local tail = newSize - caret                -- The part after the caret that did not change
    if tail > oldSize or sub(old, oldSize - tail + 1) ~= sub(new, caret + 1) then
        local low, high = 0, min(oldSize, newSize)
        while low < high do                     -- When the caret is uncertain, find the common suffix
            local mid = floor((low + high + 1) / 2)
            if sub(old, oldSize - mid + 1, oldSize - low) == sub(new, newSize - mid + 1, newSize - low) then low = mid else high = mid - 1 end
        end
        tail = low
    end
    local low, high = 0, min(oldSize, newSize) - tail
    if high < 0 then tail, high = tail + high, 0 end
    while low < high do
        local mid = floor((low + high + 1) / 2)
        if sub(old, low + 1, mid) == sub(new, low + 1, mid) then low = mid else high = mid - 1 end
    end
    local from = min(charStart(old, low), charStart(new, low))
    while tail > 0 do                           -- The end must also start at a character boundary
        local b = byte(old, oldSize - tail + 1)
        if b < 128 or b >= 192 then break end
        tail = tail - 1
    end
    return from, oldSize - tail, sub(new, from + 1, newSize - tail)
end
dgsTextDifference = difference

-- Move newly typed characters from guiMemo into the input field
local function pull()
    changed = false
    if not owner or not memo then return end
    local text = guiGetText(memo)
    if byte(text, #text) == 10 then text = sub(text, 1, -2) end
    if text == raw then return end
    raw = text
    local caret = #utf8.sub(text, 1, guiMemoGetCaretIndex(memo))
    local from, to, inserted = difference(base, text, caret)
    -- If the input field's own text was modified by a script meanwhile (e.g. cleared on enter), only insert the newly typed characters at its caret
    if stale then
        owner:applyInput(nil, nil, inserted)
        return
    end
    if owner:applyInput(from, to, inserted, differs and base) then base, differs = text, false else differs = true end
end

-- Tell guiMemo the input field's text, caret and selection
local function push()
    stale, differs = false, false
    if not owner or not memo then return end
    local text = owner:getInputText()
    if text ~= raw then
        guiSetText(memo, text)
        changed = false
    end
    raw, base = text, text
    local caret, from, count = owner:getInputCaret()
    guiMemoSetCaretIndex(memo, caret)
    guiSetProperty(memo, "SelectionStart", tostring(from))
    guiSetProperty(memo, "SelectionLength", tostring(count))
end

-- ==================== For input fields ====================

function dgsTakeTextInput(element)
    if owner == element then return end
    if owner then dgsReleaseTextInput(owner) end
    held = nil
    if not isElement(memo) then create() end
    owner, raw, base, changed = element, "", "", false
    if guiGetText(memo) ~= "\n" then guiSetText(memo, "") end
    guiMemoSetReadOnly(memo, element.dt.readOnly and true or false)
    push()
    entering = true
    guiFocus(memo)
    entering = false
end

function dgsReleaseTextInput(element)
    if owner ~= element then return end
    pull()
    owner = nil
    if isElement(memo) then guiBlur(memo) end
end

function dgsIsTextInputOwner(element) return owner == element end

-- Before a script reads or modifies text, move newly typed characters over first
function dgsSyncTextInput(element)
    if changed and owner == element then pull() end
end

-- Called after the input field itself changed text, caret or selection
function dgsTextInputStale(element)
    if owner == element then stale = true end
end

function dgsTextInputReadOnly(element, readOnly)
    if owner == element and memo then guiMemoSetReadOnly(memo, readOnly and true or false) end
end

-- Called first on a key press: guiMemo is about to handle this key, so its caret and selection must be correct
function dgsTextInputKey(element)
    if owner ~= element then return end
    if changed then pull() end
    if held then held, stale = nil, true end
    if stale or differs then push() end
    keyed = true
end

function dgsTextInputHeld(element, button, kind)
    if owner == element then held = { button, kind } end
end

-- A script changed text during key handling (cleared on enter); guiMemo will still handle the key, so let it see the new text first
function dgsTextInputFlush(element)
    if owner == element and stale then push(); stale = true end
end

-- Let guiMemo handle the key: first select from through from+count characters (used by Ctrl+Backspace to delete a word at a time)
function dgsTextInputSelect(element, from, count)
    if owner ~= element or not memo then return end
    guiSetProperty(memo, "SelectionStart", tostring(from))
    guiSetProperty(memo, "SelectionLength", tostring(count))
end

gBeforeRender[#gBeforeRender + 1] = function()
    if not owner then return end
    if not isElement(memo) then         -- Deleted by another script
        local element = owner
        owner, memo = nil, nil
        dgsTakeTextInput(element)
    end
    if isConsoleActive() or isMainMenuActive() or isChatBoxInputActive() then dgsClearFocus() return end
    if changed then pull() end
    local kind = held and held[2]
    if held and not getKeyState(held[1]) then held, kind, stale = nil, nil, true end
    if kind == "copy" then return end
    if stale or differs and keyed then push() end
    keyed = false
    if kind == "word" and owner then owner:selectWord(held[1]) end
end

--[[
================================================================================
DGS4 打字：所有输入框共用一个隐藏的 GUI 文本框
================================================================================

MTA 里只有 CEGUI 的输入框能用输入法、能粘贴，所以借用一个看不见的 guiMemo。

正在输入的那个 DGS 输入框的全部文字、光标、选区都一直放在这个 guiMemo 里：
输入法组字时，系统会先发几个退格把刚才的拼写删掉再写新的，日语输入法确认候选词时也是这样。
如果每打一个字就把 guiMemo 清空，这些退格就没有东西可删，拼写会留在框里。

  打字、粘贴、退格、删除、输入法   由 guiMemo 自己做，我们比较前后文字，把差异搬到输入框里
  移动光标、选择、撤销、剪切复制   由输入框自己做，做完在下一帧或下一次按键前告诉 guiMemo

几件从 MTA 源码里查到的事，决定了下面的写法：
  · onClientKey 先触发，然后 guiMemo 一定还会处理同一个键，取消事件也拦不住。
  · 输入法组字时没有 onClientKey。
  · 粘贴时先改文字（触发 onClientGUIChanged）再移动光标，所以在事件里只做个记号，之后再读。
  · guiGetText 取 memo 的文字，末尾会多一个换行。
  · 按住不放时系统重发的按键没有 onClientKey，但 guiMemo 照样处理：打字、退格、删除、粘贴会连续，
    方向键这些会让它自己的光标走偏。见下面的 held。

输入框有过滤规则（不许换行、限制长度、textFilter）时，guiMemo 里的文字会和输入框不一样。
这时不能马上改回去：可能正在组字，改了以后系统接下来的退格会删错。要等到下一次真的按键。

输入框要提供：
  getInputText()                 当前全部文字
  getInputCaret()                光标，选区开头，选区长度（按字数）
  applyInput(from, to, text, old)
                                 把 old（不给就是现在的文字）第 from 到 to 个字节之间换成 text；
                                 不给 from 就放到光标处。原样放进去了返回 true，被过滤过返回 false
================================================================================
]]

local sub, byte = string.sub, string.byte
local min, floor = math.min, math.floor

local holder, memo
local owner                 -- 正在输入的元素
local raw, base = "", ""    -- guiMemo 里现在的文字；上一次和输入框一致时的文字
local changed = false       -- guiMemo 的文字变了，还没搬过来
local stale = false         -- 光标、选区或文字被输入框改了，还没告诉 guiMemo
local differs = false       -- 过滤以后两边不一样
local keyed = false         -- 按过一次真的键
local entering = false
--[[
held：正按着的、guiMemo 会自己重复处理的键 { 按键, 做什么 }，松开以后要把光标和选区重新告诉 guiMemo。
  "move"   移动光标。真正的光标由输入框自己移动
  "copy"   guiMemo 不能自己复制（密码、图片），松开前它的选区一直空着
  "word"   Ctrl+退格、Ctrl+删除：一直替 guiMemo 选好下一个词，它每次重复就删掉一个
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

-- 从第 i 个字节往前退到一个字的开头
local function charStart(text, i)
    while i > 0 do
        local b = byte(text, i + 1)
        if not b or b < 128 or b >= 192 then break end
        i = i - 1
    end
    return i
end

--[[
找出 old 变成 new 换掉了哪一段：返回 换掉的开头、结尾（old 里的字节），新的内容。
光标总在新内容的后面，用它能分清 "aaa" 里删的是哪个 a。
]]
local function difference(old, new, caret)
    local oldSize, newSize = #old, #new
    local tail = newSize - caret                -- 光标后面没变的部分
    if tail > oldSize or sub(old, oldSize - tail + 1) ~= sub(new, caret + 1) then
        local low, high = 0, min(oldSize, newSize)
        while low < high do                     -- 光标说不准时，找共同的结尾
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
    while tail > 0 do                           -- 结尾也要从一个字的开头算起
        local b = byte(old, oldSize - tail + 1)
        if b < 128 or b >= 192 then break end
        tail = tail - 1
    end
    return from, oldSize - tail, sub(new, from + 1, newSize - tail)
end
dgsTextDifference = difference

-- 把 guiMemo 里新打的字搬到输入框
local function pull()
    changed = false
    if not owner or not memo then return end
    local text = guiGetText(memo)
    if byte(text, #text) == 10 then text = sub(text, 1, -2) end
    if text == raw then return end
    raw = text
    local caret = #utf8.sub(text, 1, guiMemoGetCaretIndex(memo))
    local from, to, inserted = difference(base, text, caret)
    -- 输入框自己的文字在这期间被脚本改过（比如按回车时清空），就只把新打的字放到它的光标处
    if stale then
        owner:applyInput(nil, nil, inserted)
        return
    end
    if owner:applyInput(from, to, inserted, differs and base) then base, differs = text, false else differs = true end
end

-- 把输入框的文字、光标、选区告诉 guiMemo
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

-- ==================== 给输入框用 ====================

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

-- 脚本要读或改文字之前，先把刚打的字搬过来
function dgsSyncTextInput(element)
    if changed and owner == element then pull() end
end

-- 输入框自己改了文字、光标、选区以后调用
function dgsTextInputStale(element)
    if owner == element then stale = true end
end

function dgsTextInputReadOnly(element, readOnly)
    if owner == element and memo then guiMemoSetReadOnly(memo, readOnly and true or false) end
end

-- 按键时最先调用：guiMemo 马上要处理这个键，它的光标和选区必须是对的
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

-- 按键处理中脚本改了文字（回车时清空），guiMemo 接着还要处理这个键，先让它看到新的文字
function dgsTextInputFlush(element)
    if owner == element and stale then push(); stale = true end
end

-- 让 guiMemo 处理完这个键：先选中 from 到 from+count 个字（用于 Ctrl+退格一次删一个词）
function dgsTextInputSelect(element, from, count)
    if owner ~= element or not memo then return end
    guiSetProperty(memo, "SelectionStart", tostring(from))
    guiSetProperty(memo, "SelectionLength", tostring(count))
end

gBeforeRender[#gBeforeRender + 1] = function()
    if not owner then return end
    if not isElement(memo) then         -- 被别的脚本删掉了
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

-- Long press and other editing keys (dgs4), same as web input fields
local bad = 0
local function eq(name, got, want) if tostring(got) ~= tostring(want) then bad = bad + 1 note("FAIL", name, "得到", tostring(got), "应为", tostring(want)) end end
local function near(name, got, low, high) if got < low or got > high then bad = bad + 1 note("FAIL", name, "得到", got, "应在", low, high) end end
showCursor(true)
local e = dgsCreateEdit(20, 20, 400, 30, "", false)
local function T() return dgsGetText(e) end
local function C() return dgsEditGetCaretPosition(e) end
Sim.click(100, 35)
local long = ("abcdefghij"):rep(10)
dgsSetText(e, long) eq("开头", C(), 100)
Sim.hold("arrow_l", 300) eq("不到半秒只动一下", C(), 99)
Sim.hold("arrow_l", 1000) near("长按左", C(), 80, 85)
local at = C() Sim.type("X") eq("长按后打字的位置", T(), long:sub(1, at) .. "X" .. long:sub(at + 1)) eq("光标在字后", C(), at + 1)
Sim.hold("arrow_r", 5000) eq("长按右到头", C(), 101) Sim.type("Y") eq("到头打字", T():sub(-1), "Y")
Sim.press("home") Sim.hold("shift+arrow_r", 1000) near("长按选择", C(), 15, 20) at = C() Sim.type("Z") eq("替换长按选中的", #T(), 102 - at + 1)
Sim.hold("backspace", 200) eq("退格一下", C(), 0)
dgsSetText(e, long) Sim.hold("backspace", 1000) near("长按退格", #T(), 80, 85)
dgsSetText(e, "one two three four five six seven") Sim.hold("ctrl+backspace", 600) near("长按删词", #T(), 0, 14) eq("删的是整个词", ("one two three four five six seven"):sub(1, #T()), T()) eq("停在词的开头", T() == "" or T():sub(-1) == " ", true)
Sim.type("n") eq("删词后打字", T():sub(-1), "n")
dgsSetText(e, "") for i = 1, 8 do Sim.type(tostring(i)) Sim.press("arrow_l") Sim.press("arrow_r") end eq("分开撤销", T(), "12345678")
Sim.hold("ctrl+z", 1000) eq("长按撤销", T(), "") Sim.hold("ctrl+y", 1000) eq("长按重做", T(), "12345678")
Sim.press("ctrl+a") Sim.press("shift+delete") eq("Shift+Delete 剪切", T() .. "|" .. Sim.clipboard, "|12345678")
Sim.type("copy") Sim.press("ctrl+a") Sim.press("ctrl+insert") eq("Ctrl+Insert 复制", Sim.clipboard, "copy") eq("复制后不变", T(), "copy")
dgsEditSetMasked(e, true) Sim.clipboard = "old" Sim.press("ctrl+a") Sim.hold("ctrl+c", 900) eq("密码长按也不能复制", Sim.clipboard, "old") Sim.type("q") eq("复制后选区还在", T(), "q") dgsEditSetMasked(e, false)
-- Stop after changing focus
dgsSetText(e, long) Sim.key("arrow_l", true) Sim.step(5) local m = dgsCreateMemo(20, 60, 400, 200, "", false) dgsFocus(m) Sim.step(80) eq("换焦点后不再动", C(), 99) Sim.key("arrow_l", false)
-- memo
local lines = {} for i = 1, 60 do lines[i] = "line " .. i end
dgsSetText(m, table.concat(lines, "\n")) Sim.click(200, 100)
local function L() local a, b = dgsMemoGetCaretPosition(m) return b or a end
Sim.press("ctrl+home") Sim.hold("arrow_d", 1000) near("长按下", L(), 15, 20) local l = L() Sim.type("Q") eq("长按后在对的行打字", dgsMemoGetPartOfText and L(), l)
Sim.hold("pgdn", 1500) eq("长按翻页到底", L(), 60) Sim.hold("arrow_u", 700) near("长按上", L(), 50, 56)
Sim.press("ctrl+home") Sim.press("ctrl+arrow_d") eq("Ctrl+下", L(), 2) Sim.press("end") Sim.press("ctrl+arrow_u") eq("Ctrl+上到段首", L(), 2) Sim.press("ctrl+arrow_u") eq("Ctrl+上到上一段", L(), 1)
Sim.hold("enter", 1000) near("长按回车", L(), 15, 20)
-- Double-click then drag: select one word at a time
dgsSetText(e, "alpha beta gamma delta") Sim.step(2)
Sim.move(75, 35) Sim.step(1) Sim.mouse("left", "down") Sim.step(1) Sim.mouse("left", "up") Sim.step(1) Sim.mouse("left", "down") Sim.step(1) Sim.press("ctrl+insert") local first = Sim.clipboard
Sim.move(105, 35) Sim.step(1) Sim.mouse("left", "up") Sim.press("ctrl+insert") note("双击", first, "拖动后", Sim.clipboard)
eq("拖动后是整词", (" alpha beta gamma delta "):find(" " .. Sim.clipboard .. " ", 1, true) ~= nil, true)
note("失败", bad)
Sim.step(2) shot("hold")

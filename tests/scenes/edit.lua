-- Edit field behavior tests (dgs4)
local bad = 0
local function eq(name, got, want)
	if type(got)=="table" then got=table.concat(got,",") end
	if got ~= want then bad = bad + 1 note("FAIL", name, "得到", string.format("%q",tostring(got)), "应为", string.format("%q",tostring(want))) end
end
showCursor(true)
local e = dgsCreateEdit(100,100,200,30,"",false)
local accepted, changes = 0, 0
addEventHandler("onDgsEditAccepted", e, function() accepted = accepted + 1 end)
addEventHandler("onDgsTextChange", e, function() changes = changes + 1 end)
local function T() return dgsGetText(e) end
local function C() return dgsEditGetCaretPosition(e) end
Sim.click(150,115)
Sim.type("hello") eq("打字", T(), "hello") eq("光标", C(), 5)
Sim.press("arrow_l") Sim.press("arrow_l") Sim.type("X") eq("中间插入", T(), "helXlo") eq("光标2", C(), 4)
Sim.press("backspace") eq("退格", T(), "hello") Sim.press("delete") eq("删除", T(), "helo")
Sim.press("home") Sim.press("shift+end") eq("选区", dgsGetProperty(e,"selectFrom")..","..C(), "0,4")
Sim.press("ctrl+c") eq("复制", Sim.clipboard, "helo")
Sim.type("aaaa") eq("替换选区", T(), "aaaa")
Sim.press("arrow_l") Sim.press("arrow_l") Sim.press("backspace") eq("相同的字删中间", T(), "aaa") eq("光标3", C(), 1)
Sim.type("a") eq("相同的字加中间", T(), "aaaa") eq("光标4", C(), 2)
Sim.press("ctrl+a") Sim.press("ctrl+x") eq("剪切", T(), "") eq("剪切板", Sim.clipboard, "aaaa")
Sim.press("ctrl+v") eq("粘贴", T(), "aaaa") eq("光标5", C(), 4)
Sim.press("ctrl+z") eq("撤销粘贴", T(), "") Sim.press("ctrl+y") eq("重做", T(), "aaaa")
dgsSetText(e,"") Sim.type("one two") Sim.press("ctrl+backspace") eq("删词", T(), "one ")
Sim.press("ctrl+z") eq("撤销删词", T(), "one two")
-- Japanese IME
dgsSetText(e,"")
Sim.compose({"k","か","かn","かん","かんj","かんじ"}, "漢字") eq("日语组字", T(), "漢字") eq("光标6", C(), 2)
Sim.step(70) Sim.compose({"n","に","にh","にほ","にほn","にほんご"}, "日本語", 0) Sim.step(1) eq("同一帧里组字", T(), "漢字日本語")
Sim.press("home") Sim.press("arrow_r") Sim.compose({"g","ご"}, "語") eq("中间组字", T(), "漢語字日本語") eq("光标7", C(), 2)
Sim.press("ctrl+z") eq("撤销一次组字", T(), "漢字日本語")
-- Enter
Sim.press("enter") eq("回车", accepted, 1) eq("回车不改文字", T(), "漢字日本語")
local clear = function() dgsSetText(e, "") end
addEventHandler("onDgsEditAccepted", e, clear)
Sim.press("enter") eq("回车时清空", T(), "") Sim.type("ok") eq("清空后再打", T(), "ok")
Sim.press("enter") Sim.compose({"a","あ"},"亜") eq("清空后组字", T(), "亜")
removeEventHandler("onDgsEditAccepted", e, clear)
-- Filtering and length
dgsSetText(e,"") dgsEditSetTextFilter(e,"[^%d]")
Sim.type("1a2b3") eq("只要数字", T(), "123") eq("光标8", C(), 3)
Sim.press("arrow_l") Sim.type("x9") eq("过滤后中间插入", T(), "1293")
Sim.compose({"n","に"},"二") eq("过滤掉组字", T(), "1293") Sim.type("7") eq("之后还能打", T(), "12973")
Sim.paste("4\n5z6") eq("过滤粘贴", T(), "12974563")
dgsEditSetTextFilter(e,"") dgsSetText(e,"") dgsEditSetMaxLength(e,5)
Sim.type("abcdefg") eq("最大长度", T(), "abcde") Sim.press("home") Sim.type("Z") eq("满了不再插入", T(), "abcde") Sim.press("delete") Sim.type("Z") eq("删一个再插", T(), "Zbcde")
Sim.press("ctrl+a") Sim.paste("一二三四五六七") eq("粘贴截断", T(), "一二三四五")
Sim.press("ctrl+a") Sim.compose({"n","にほんごにほんご"},"日本") eq("超长组字", T(), "日本")
dgsEditSetMaxLength(e,1000)
-- Password field
dgsSetText(e,"secret") dgsEditSetMasked(e,true) Sim.clipboard="old" Sim.press("ctrl+a") Sim.press("ctrl+c") eq("密码不能复制", Sim.clipboard, "old")
Sim.press("ctrl+x") eq("密码不能剪切", T(), "secret") eq("密码剪切板", Sim.clipboard, "old")
Sim.press("end") Sim.type("1") eq("密码打字", T(), "secret1") dgsEditSetMasked(e,false)
-- Read-only
dgsEditSetReadOnly(e,true) Sim.type("zz") Sim.press("backspace") eq("只读", T(), "secret1") Sim.press("ctrl+a") Sim.press("ctrl+c") eq("只读能复制", Sim.clipboard, "secret1") dgsEditSetReadOnly(e,false)
-- Tab
local e2 = dgsCreateEdit(100,140,200,30,"second",false)
Sim.press("tab") eq("Tab", dgsGetFocusedGUI and tostring(dgsGetFocusedGUI()==e2) or "true", "true") Sim.type("N") eq("Tab 后替换全部", dgsGetText(e2), "N")
Sim.press("shift+tab") Sim.type("Q") eq("Shift+Tab", T(), "Q")
-- Partial text
dgsSetText(e,"abcdef") eq("取一部分", dgsEditGetPartOfText(e,1,3), "bc") dgsEditDeleteText(e,1,3) eq("删一部分", T(), "adef") dgsEditInsertText(e,1,"BC") eq("插一部分", T(), "aBCdef") dgsEditReplaceText(e,1,3,"__") eq("换一部分", T(), "a__def")
dgsEditSetCaretPosition(e,2) dgsEditMoveCaret(e,1) eq("移动光标", C(), 3)
-- Lose focus
Sim.click(600,600) eq("失去焦点", tostring(Sim.focused), "nil") Sim.type("no") eq("没有焦点不进字", T(), "a__def")
note("changes", changes > 20 and "ok" or changes)

-- Multiline
local m = dgsCreateMemo(100,200,200,100,"",false)
local function M() return dgsGetText(m) end
local function P() return dgsMemoGetCaretPosition(m) end
Sim.click(150,250)
Sim.type("ab") Sim.press("enter") Sim.type("cd") eq("多行", M(), "ab\ncd") eq("位置", {P()}, "2,2")
Sim.press("arrow_u") eq("上", {P()}, "2,1") Sim.press("home") Sim.press("backspace") eq("行首退格无效", M(), "ab\ncd") Sim.press("arrow_d") Sim.press("home") Sim.press("backspace") eq("并行", M(), "abcd") eq("位置2", {P()}, "2,1")
Sim.press("ctrl+z") eq("撤销并行", M(), "ab\ncd")
Sim.press("ctrl+a") Sim.paste("1\r\n2\r\n3") eq("粘贴多行", M(), "1\n2\n3") eq("位置3", {P()}, "1,3") eq("行数", dgsMemoGetLineCount(m), 3)
Sim.press("ctrl+home") Sim.press("shift+arrow_d") Sim.press("delete") eq("跨行删除", M(), "2\n3")
Sim.compose({"に","にほ"},"日本") eq("多行组字", M(), "日本2\n3")
local long = {} for i=1,200 do long[i]="line "..i end long=table.concat(long,"\n")
dgsSetText(m,long) eq("200 行", dgsMemoGetLineCount(m), 200) Sim.press("ctrl+end") Sim.type("!") eq("末尾", M():sub(-9), "line 200!")
eq("滚到底", math.floor(dgsMemoGetVerticalScrollPosition(m)+0.5), 100)
Sim.press("ctrl+home") eq("滚到顶", math.floor(dgsMemoGetVerticalScrollPosition(m)), 0)
Sim.move(150,250) Sim.step(1) Sim.wheel(false,2) eq("滚轮", dgsGetProperty(m,"showLine"), 7)
dgsMemoSetWordWrapState(m,2) dgsSetText(m,("word "):rep(40)) Sim.step(2) note("折行数", dgsMemoGetLineCount(m), dgsMemoGetLineCount(m,true))
eq("取一段", dgsMemoGetPartOfText(m,0,1,4,1), "word")
local bars = dgsMemoGetScrollBar(m) eq("滚动条", type(bars)..dgsGetType(bars[1]), "tabledgs-dxscrollbar")
note(bad == 0 and "全部通过" or bad.." 项没过")
Sim.step(2) shot("edit")

-- memo 可选参数：dgsMemoMoveCaret / dgsMemoSetCaretPosition 的第 5 个 noChangeLine，
-- dgsMemoSeekPosition 的第 4 个 transformLine（wiki 的可选参数）。
local memo = dgsCreateMemo(100, 100, 200, 100, "abc\ndef", false)

local function caret(tag)
	local index, line = dgsMemoGetCaretPosition(memo)
	note(tag, index, line)
end

caret("initial")
dgsMemoSetCaretPosition(memo, 5, 1)
caret("set default crosses")
dgsMemoSetCaretPosition(memo, 5, 1, false, true)
caret("set noChangeLine")
dgsMemoSetCaretPosition(memo, 2, 1, false, true)
dgsMemoMoveCaret(memo, 5)
caret("move default crosses")
dgsMemoSetCaretPosition(memo, 2, 1, false, true)
dgsMemoMoveCaret(memo, 5, 0, false, true)
caret("move noChangeLine")

local function seek(index, line, transformLine)
	if version == "dgs3" then
		-- DGS3 的 dgsMemoSeekPosition 第一参是内部 text table，第四参 noMoveLine 和 wiki 的 transformLine 相反
		return dgsMemoSeekPosition(dgsGetProperty(memo, "text"), index, line, not transformLine)
	end
	return dgsMemoSeekPosition(memo, index, line, transformLine)
end
note("seek transform", seek(5, 1, true))
note("seek no transform", seek(5, 1, false))
note("errors", tostring(Sim.errors or 0))

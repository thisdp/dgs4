-- Memo optional arguments: the 5th noChangeLine of dgsMemoMoveCaret / dgsMemoSetCaretPosition,
-- the 4th transformLine of dgsMemoSeekPosition (the wiki's optional arguments).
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
		-- DGS3's dgsMemoSeekPosition first argument is an internal text table; the fourth argument noMoveLine is opposite to the wiki's transformLine
		return dgsMemoSeekPosition(dgsGetProperty(memo, "text"), index, line, not transformLine)
	end
	return dgsMemoSeekPosition(memo, index, line, transformLine)
end
note("seek transform", seek(5, 1, true))
note("seek no transform", seek(5, 1, false))
note("errors", tostring(Sim.errors or 0))

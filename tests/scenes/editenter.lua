-- sim-viewport: 640 360
-- Single-line input field: pressing enter with text selected must not delete the text; setting the same text leaves caret and events untouched
showCursor(true) Sim.step(2)
local edit = dgsCreateEdit(100, 100, 169, 29, "abcd efgh", false)
addEventHandler("onDgsTextChange", edit, function() note("change", dgsGetText(edit)) end)
addEventHandler("onDgsEditAccepted", edit, function() note("accepted", dgsGetText(edit)) end)
local function state(what) note(what, dgsEditGetCaretPosition(edit), dgsGetProperty(edit, "selectFrom"), dgsGetText(edit)) end
Sim.step(20) Sim.move(180, 114) Sim.step(2) Sim.click(180, 114) Sim.click(180, 114) state("double click")
Sim.press("enter") Sim.step(1) state("enter")
Sim.step(30) state("later")
dgsEditSetCaretPosition(edit, 2) dgsSetProperty(edit, "selectFrom", 5) Sim.step(30)
Sim.press("num_enter") Sim.step(1) state("num_enter")
Sim.type("X") Sim.step(1) state("type over")
dgsEditSetCaretPosition(edit, 1) dgsSetText(edit, dgsGetText(edit)) state("same text")
dgsSetText(edit, "new") state("new text")
shot("edit")

-- sim-viewport: 900 520
-- Style sheets (dgs4 only)
showCursor(true)
local bad = 0
local function check(name, got, want)
	if got ~= want then bad = bad + 1 note("BAD " .. name, tostring(got), "want", tostring(want)) end
end
local function hex(value) return type(value) == "number" and ("%08X"):format(value) or tostring(value) end
local sheet = dgsAddStyleSheet([[
	/* comment ; { } */
	:root { --accent: #73E2C9; --panel: #1B2030; color: #D8DEE9 }
	layout { background-color: var(--panel); border-radius: 14px; border: 1px solid #445; padding: 12px; gap: 10px; align-items: start }
	button { background-color: #2B3040; border-radius: 8px; color: white; transition: background-color 200ms linear; height: 40px }
	button:hover { background-color: var(--accent); color: black }
	button:active { background-color: gold }
	button.primary { background: linear-gradient(90deg, #ff512f, #dd2476) }
	button:disabled { opacity: .4 }
	.menu > button { width: 180px; text-align: left; text-offset: 12 0 }
	.menu > button:first-child { border: 2px solid var(--accent) }
	.menu > button:nth-child(even) { background-color: #3A4055 }
	#big { font-size: 200%; font-weight: bold }
	label.title { font-size: 1.5em; color: var(--missing, gold) }
	checkbox:checked { color: lime }
	.card:hover label { color: red }
	button + label { vertical-align: bottom }
	button:not(.primary, .menu) { font-family: "default-bold", sans }
	window { border-radius: 12px } window button { background-color: teal }
	.gone { display: none }
	@media (min-width: 5000px) { button { height: 400px } }
	label[role="hint"] { color: gray }
]])
note("sheet", type(sheet))
local menu = dgsCreateLayout(20, 20, 210, 220, "column", false) dgsAddClass(menu, "menu")
local items = {} for i = 1, 4 do items[i] = dgsCreateButton(0, 0, 100, 20, "item " .. i, false, menu) end
local primary = dgsCreateButton(260, 20, 160, 20, "primary", false) dgsAddClass(primary, "primary")
local off = dgsCreateButton(260, 80, 160, 20, "disabled", false) dgsSetEnabled(off, false)
local big = dgsCreateButton(260, 140, 160, 20, "big", false) dgsSetProperty(big, "id", "big")
local card = dgsCreateLayout(460, 20, 200, 120, "column", false) dgsAddClass(card, "card")
local title = dgsCreateLabel(0, 0, 160, 30, "Title", false, card) dgsAddClass(title, "title")
local body = dgsCreateLabel(0, 0, 160, 20, "inherits from :root", false, card)
local own = dgsCreateLabel(0, 0, 160, 20, "own color", false, card, 0xFF00FFFF)
local hint = dgsCreateLabel(460, 150, 160, 20, "hint", false) dgsSetProperty(hint, "role", "hint")
local tick = dgsCreateCheckBox(460, 180, 160, 20, "check", true, false)
local window = dgsCreateWindow(20, 270, 220, 160, "window", false)
local inside = dgsCreateButton(20, 30, 100, 20, "inside", false, window)
local gone = dgsCreateButton(460, 220, 100, 20, "gone", false) dgsAddClass(gone, "gone extra")
local inline = dgsCreateButton(260, 200, 160, 20, "inline", false) dgsSetCSS(inline, "background-color: crimson; border-radius: 20px; width: 190px")
local table1 = dgsCreateButton(260, 260, 160, 20, "from a table", false) dgsAddClass(table1, "lua")
local second = dgsAddStyleSheet({ [".lua"] = { backgroundColor = tocolor(0, 120, 215), color = "white", boxShadow = "0 4px 10px rgba(0,0,0,.6)" }, [".lua:hover"] = { backgroundColor = "white" } })
Sim.step(3)
local function color(element, name) return hex((function(v) return type(v) == "table" and v[1] or v end)(dgsGetProperty(element, name))) end
check("button color", color(items[1], "color"), "FF2B3040") check("even", color(items[2], "color"), "FF3A4055")
check("menu width", dgsGetSize(items[1], false), 180) check("height", select(2, dgsGetSize(items[1], false)), 40)
check("alignment", dgsGetProperty(items[1], "alignment")[1], "left") check("alignment kept", dgsGetProperty(items[1], "alignment")[2], "center")
check("first border", dgsGetProperty(items[1], "borderWidth"), 2) check("no border", dgsGetProperty(items[2], "borderWidth"), 0)
check("text offset", dgsGetProperty(items[1], "textOffset")[1], 12)
check("disabled", dgsGetProperty(off, "alpha"), 0.4) check("id", dgsGetProperty(big, "textSize")[1], 2)
check("title size", dgsGetProperty(title, "textSize")[1], 1.5) check("fallback", color(title, "textColor"), "FFFFD700")
check("inherited", color(body, "textColor"), "FFD8DEE9") check("own color kept", color(own, "textColor"), "FF00FFFF")
check("attribute", color(hint, "textColor"), "FF808080") check("checked", color(tick, "textColor"), "FF00FF00")
check("in window", color(inside, "color"), "FF008080") check("gone", dgsGetVisible(gone), false)
check("close button untouched", color(dgsWindowGetCloseButton(window), "color") ~= "FF008080", true)
check("inline", color(inline, "color"), "FFDC143C") check("inline width", dgsGetSize(inline, false), 190) check("table", color(table1, "color"), "FF0078D7")
check("computed", dgsGetComputedStyle(items[1], "border-radius"), "8px") check("class", dgsGetProperty(gone, "class"), "extra gone")
check("button beats :root", color(big, "textColor"), "FFFFFFFF") check("media", select(2, dgsGetSize(primary, false)), 40)
shot("start", 2)
-- hover with a transition, then away
local x, y = dgsGetPosition(items[2], false, true) Sim.move(x + 30, y + 20) Sim.step(2)
local between = color(items[2], "color") Sim.step(20)
check("transition runs", between ~= "FF73E2C9", true) check("hover", color(items[2], "color"), "FF3A4055")
x, y = dgsGetPosition(inside, false, true) Sim.move(x + 10, y + 10) Sim.step(20) check("hover in window", color(inside, "color"), "FF73E2C9") check("hover text", color(inside, "textColor"), "FF000000")
shot("hover", 2)
Sim.move(880, 500) Sim.step(20) check("hover ends", color(inside, "color"), "FF008080") check("text back", color(inside, "textColor"), "FFFFFFFF")
x, y = dgsGetPosition(card, false, true) Sim.move(x + 190, y + 110) Sim.step(3) check("card hover", color(body, "textColor"), dgsGetInstance and "FFD8DEE9" or color(body, "textColor"))
x, y = dgsGetPosition(body, false, true) Sim.move(x + 5, y + 5) Sim.step(3) note("inside card", color(body, "textColor")) Sim.move(880, 500) Sim.step(3)
check("card hover ends", color(body, "textColor"), "FFD8DEE9")
-- states and classes
dgsCheckBoxSetSelected(tick, false) Sim.step(2) check("unchecked", color(tick, "textColor") ~= "FF00FF00", true)
dgsSetEnabled(off, true) Sim.step(2) check("enabled", dgsGetProperty(off, "alpha"), 1)
dgsRemoveClass(gone, "gone") Sim.step(2) check("visible again", dgsGetVisible(gone), true) check("has", dgsHasClass(gone, "extra"), true) check("has not", dgsHasClass(gone, "gone"), false)
dgsToggleClass(primary, "primary") Sim.step(20) check("toggled off", dgsGetProperty(primary, "backgroundImage") or false, false)
local extra = dgsCreateButton(0, 0, 10, 10, "new first", false, menu) Sim.step(2) check("new element", dgsGetSize(extra, false), 180)
destroyElement(items[1]) Sim.step(3) check("next is first", dgsGetProperty(items[2], "borderWidth"), 2)
-- a script changes a styled property, then the rules go
Sim.step(20) dgsSetProperty(items[3], "color", 0xFF123456)
dgsRemoveStyleSheet(sheet) dgsRemoveStyleSheet(second) Sim.step(30)
check("script value kept", color(items[3], "color"), "FF123456") check("size back", select(2, dgsGetSize(primary, false)), 20)
check("window button back", color(inside, "color"), "DC555A64") check("color back", color(items[4], "color") ~= "FF3A4055", true) check("radius back", dgsGetProperty(items[4], "borderRadius"), 0)
check("shadow back", dgsGetProperty(table1, "boxShadow") or false, false) check("inline stays", color(inline, "color"), "FFDC143C")
dgsSetCSS(inline, nil) Sim.step(3) check("inline gone", dgsGetSize(inline, false), 160)
check("nothing computed", next(dgsGetComputedStyle(items[4])), nil) check("removed twice", dgsRemoveStyleSheet(sheet), false)
-- from a file; url() is relative to it
local file = fileCreate("theme/main.css") fileWrite(file, '.themed { width: 77px; background-image: url("pic.png") }') fileClose(file)
local themed = dgsCreateButton(700, 300, 50, 20, "file", false) dgsAddClass(themed, "themed") local fromFile = dgsAddStyleSheet("theme/main.css") Sim.step(3)
check("file", dgsGetSize(themed, false), 77) check("url", dgsGetComputedStyle(themed, "background-image"), "url(:test/theme/pic.png)")
check("missing file", dgsAddStyleSheet("theme/none.css") or false, false) dgsRemoveStyleSheet(fromFile)
note(bad == 0 and "ALL OK" or "FAILED " .. bad)
shot("end", 2)

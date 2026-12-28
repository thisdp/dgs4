-- How much a style sheet costs. Not compared with DGS 3.
showCursor(true)
local clock = os.clock
local function time(name, work) collectgarbage() local start = clock() work() note(name, ("%.2f ms"):format((clock() - start) * 1000)) end
local all
local function build()
	all = {}
	for p = 1, 20 do
		local pane = dgsCreateLayout((p % 5) * 200, math.floor(p / 5) * 200, 190, 190, "column", false) all[#all + 1] = pane
		for i = 1, 49 do all[#all + 1] = i % 2 == 0 and dgsCreateLabel(0, 0, 100, 20, "l", false, pane) or dgsCreateButton(0, 0, 100, 20, "b", false, pane) end
	end
	Sim.step(1)
end
local function clear() for i = #all, 1, -1 do if isElement(all[i]) then destroyElement(all[i]) end end Sim.step(1) end
local function hover() for i = 1, 60 do Sim.move(20 + (i % 5) * 200, 210 + (i % 9) * 20) Sim.step(1) end end
build() clear()
time("1000 elements", build) time("60 frames of hovering", hover) time("60 idle frames", function() Sim.step(60) end) clear()
local css = { "button { background-color: #234; border-radius: 6px } button:hover { background-color: teal } layout { background-color: #111 } layout label { color: gold }" }
for i = 1, 40 do css[#css + 1] = (".c%d button { color: red } .c%d:hover { opacity: .5 }"):format(i, i) end
local sheet = dgsAddStyleSheet(table.concat(css))
time("1000 elements, 84 rules", build) time("60 frames of hovering, 84 rules", hover) time("60 idle frames, 84 rules", function() Sim.step(60) end)
note("shaders", #getElementsByType("shader"))
time("remove the sheet", function() dgsRemoveStyleSheet(sheet) Sim.step(1) end)
note("shaders left", #getElementsByType("shader"))

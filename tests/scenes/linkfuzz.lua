-- Random link hit test: 300 labels in windows and scroll panes, clicking drawn text and random points; expected: wrong inside/outside 0
showCursor(true)
local G = Sim.resources.dgs.env
local draws, recording = {}, false
local real = G.dgsDrawPlainText
rawset(G, "dgsDrawPlainText", function(text, l, t, r, b, color, ...)
	if recording then draws[#draws + 1] = {color = color, x = l, y = t, w = r - l, h = b - t, text = text} end
	return real(text, l, t, r, b, color, ...)
end)
local seed = 7 local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
local words = {"alpha", "be", "gamma ray", "d", "شارع", "مرحبا بالعالم", "你好世界", "Привет мир", "x-y", "12 34", "line\nbreak"}
local got addEventHandler("onDgsTextLinkClick", root, function(target) got = target end)
local kinds = {inside = 0, outside = 0} local wrong = {inside = 0, outside = 0, other = 0} local shown = 0 local errors0 = #Sim.messages
for case = 1, 300 do
	local parentX, parentY, parent = 0, 0, nil
	local holder
	if case % 3 == 0 then parentX, parentY = 100 + rnd(80), 60 + rnd(80) holder = dgsCreateWindow(parentX, parentY, 500, 400, "", false) parentY = parentY + 25
	elseif case % 3 == 1 then holder = dgsCreateScrollPane(120, 90, 420, 260, false) end
	local w, h = 60 + rnd(360), 14 + rnd(150)
	local make = case % 5 == 0 and dgsCreateButton or dgsCreateLabel
	local e = make(rnd(120), rnd(90), w, h, "", false, holder)
	local text, colors = {}, {}
	for i = 1, 2 + rnd(6) do
		local piece = {text = words[rnd(#words)] .. (rnd(3) == 1 and "" or " ")}
		if rnd(2) == 1 then local c = 0xFF100000 + case * 16 + i piece.link, piece.color = "L" .. i, c colors[c] = piece.link end
		if rnd(4) == 1 then piece.scale = 0.7 + rnd(10) / 10 end
		text[i] = piece
	end
	dgsSetProperty(e, "wordBreak", rnd(2) == 1) dgsSetProperty(e, "alignment", {({"left", "center", "right"})[rnd(3)], ({"top", "center", "bottom"})[rnd(3)]})
	if rnd(3) == 1 then dgsSetProperty(e, "clip", true) end
	if rnd(4) == 1 then dgsSetProperty(e, "textOffset", {rnd(20), rnd(10), false}) end
	dgsSetText(e, text) Sim.step(2)
	if case % 3 == 1 then dgsScrollPaneSetVerticalScrollPosition(holder, rnd(100)) dgsScrollPaneSetHorizontalScrollPosition(holder, rnd(100)) Sim.step(2) end
	draws, recording = {}, true dgsSetProperty(e, "textColor", tocolor(255, 255, 254)) Sim.step(1) recording = false
	local ex, ey = dgsGetPosition(e, false, true)
	for try = 1, 10 do
		local d = draws[rnd(math.max(1, #draws))]
		local x, y
		if d and try <= 6 then
			x, y = math.floor(d.x + rnd(math.max(1, math.floor(d.w))) - 0.5), math.floor(d.y + d.h / 2)
			x = math.max(ex + 1, math.min(ex + w - 1, x))
			y = math.max(ey + 1, math.min(ey + h - 1, y))
		else x, y = ex + rnd(w - 1), ey + rnd(h - 1) end
		local expect, near, sameRow
		for _, r in ipairs(draws) do local link = colors[r.color]
			if link then
				if x > r.x + 1.5 and x < r.x + r.w - 1.5 and y > r.y + 1 and y < r.y + r.h - 1 then expect = link end
				if x > r.x - 2 and x < r.x + r.w + 2 and y > r.y - 40 and y < r.y + r.h + 40 then near = true end
			end
		end
		got = nil Sim.click(x, y) local hit = got
		if dgsGetMouseEnterGUI and dgsGetMouseEnterGUI() ~= e then expect, near = nil, hit ~= nil and "covered" or true if hit then wrong.other = wrong.other + 1 end end
		if expect then kinds.inside = kinds.inside + 1 if hit ~= expect then wrong.inside = wrong.inside + 1 shown = shown + 1 if shown < 12 then note("inside", case, x, y, "want", expect, "got", tostring(hit), "size", w, h, "pos", ex, ey) end end
		elseif not near then kinds.outside = kinds.outside + 1 if hit then wrong.outside = wrong.outside + 1 shown = shown + 1 if shown < 12 then note("outside", case, x, y, "got", hit, "pos", ex, ey, "size", w, h) end end end
	end
	destroyElement(holder or e) Sim.step(1)
end
note("checked inside", kinds.inside, "outside", kinds.outside) note("wrong inside", wrong.inside, "outside", wrong.outside, "covered", wrong.other)

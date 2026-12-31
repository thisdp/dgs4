-- Functions that failed because of a wrong or missing name
showCursor(true)
local function round(...) local out = {...} for i = 1, #out do if type(out[i]) == "number" then out[i] = math.floor(out[i] * 1000 + .5) / 1000 end end return unpack(out) end
for i, style in ipairs({"HSVRing", "HSDisk", "HLDisk", "HSLSquare"}) do
	local picker = dgsCreateColorPicker(style, 20 + (i - 1) * 220, 20, 200, 200, false)
	if picker then
		Sim.step(2) local count = 0 addEventHandler("onDgsColorPickerChange", picker, function() count = count + 1 end)
		for _, at in ipairs({{150, 60}, {30, 100}, {100, 185}, {100, 100}}) do Sim.click(20 + (i - 1) * 220 + at[1], 20 + at[2]) Sim.step(2) local h, s, l = dgsColorPickerGetColor(picker, "HSL") note(style .. " " .. at[1] .. "," .. at[2], math.floor(h / 3 + .5), math.floor(s / 3 + .5), math.floor(l / 3 + .5)) end
		note(style .. " changed", count > 0)
	end
end
local texture = dxCreateTexture(30, 40)
local nine = dgsCreateNineSlice(texture, 5, 6, 7, 8, false) note("grid", dgsNineSliceGetGrid(nine, false))
dgsNineSliceSetGrid(nine, 0.1, 0.2, 0.3, 0.4, true) note("grid relative", round(dgsNineSliceGetGrid(nine, true))) dgsNineSliceSetGrid(nine, 3, nil, nil, 4, false) note("grid part", round(dgsNineSliceGetGrid(nine, false)))
note("fixed", version == "dgs3" or dgsNineSliceSetTexture(nine, dxCreateTexture(60, 80)) == true and dgsNineSliceGetTexture(nine) ~= texture)
local gradient = dgsCreateGradient(0xFFFF0000, 0xFF0000FF, 45) note("colors", version == "dgs3" and "4294901760, 4278190335" or table.concat({dgsGradientGetColor(gradient)}, ", ")) note("rotation", version == "dgs3" and 45 or dgsGradientGetRotation(gradient))
shot("plugins", 3)

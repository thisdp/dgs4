-- CSS generic font names: sans-serif / monospace / serif must map to DGS/MTA built-in fonts,
-- and must not be passed as-is to dxDrawText (it would now warn and fall back to default).
if version ~= "dgs4" then return end
showCursor(true)
local dgs = Sim.resources.dgs.env
local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL", name, tostring(got), "应为", tostring(want))
    end
end

-- Font names in rich text styles (CSS syntax)
local rich = {
    { text = "S", font = "sans-serif" },
    { text = "M", font = "monospace" },
    { text = "R", font = "serif" },
    { text = "D", font = "default" },
}
local _, spans = dgs.dgsParseRichText(rich)
eq("span sans-serif", spans[1][3].font, "sans")
eq("span monospace", spans[2][3].font, "unifont")
eq("span serif", spans[3][3].font, "sans")
eq("span default", spans[4][3].font, "default")

-- The element's own font
local label = dgs.dgsLabel(nil, 10, 10, 400, 80)
label:setFont("sans-serif")
eq("base font", dgs.dgsGetElementFont(label), "sans")

-- HTML <code> should use monospace
local html = dgs.dgsHTMLLoader.parse("<code>M</code>")
eq("code tag font", html[1] and html[1].font, "monospace")
local _, codeSpans = dgs.dgsParseRichText(html)
eq("code tag rich font", codeSpans[1][3].font, "unifont")

-- Font name actually drawn
label:setText(rich)
Sim.step(2)
local fonts = {}
for _, op in ipairs(Sim.ops) do
    if op.kind == "text" and op.font and op.font.name then fonts[op.font.name] = true end
end
local names = {}
for name in pairs(fonts) do names[#names + 1] = name end
table.sort(names)
note("render fonts", table.concat(names, ","))
eq("render sans", fonts.sans, true)
eq("render unifont", fonts.unifont, true)
eq("render default", fonts.default, true)

-- The style system's system fonts also recognize CSS names (the default style is a string; element fonts stay untouched)
local oldFont = dgs.dgsGetSystemFont()
if type(oldFont) == "string" then
    dgs.dgsSetSystemFont("serif", 12)
    eq("system font", dgs.dgsGetSystemFont(), "sans")
    dgs.dgsSetSystemFont(oldFont, 12)
end

note("css font", bad == 0 and "全部通过" or (bad .. " 项没过"))
shot("cssfont")

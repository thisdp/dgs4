-- CSS 通用字体名：sans-serif / monospace / serif 要映射到 DGS/MTA 的内置字体，
-- 不能原样交给 dxDrawText（现在会警告并退回 default）。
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

-- 富文本样式里的字体名（CSS 写法）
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

-- 元素自己的字体
local label = dgs.dgsLabel(nil, 10, 10, 400, 80)
label:setFont("sans-serif")
eq("base font", dgs.dgsGetElementFont(label), "sans")

-- HTML 的 <code> 应该用 monospace
local html = dgs.dgsHTMLLoader.parse("<code>M</code>")
eq("code tag font", html[1] and html[1].font, "monospace")
local _, codeSpans = dgs.dgsParseRichText(html)
eq("code tag rich font", codeSpans[1][3].font, "unifont")

-- 真正画出来的字体名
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

-- 样式系统的系统字体也认 CSS 名字（默认样式是字符串，字体元素就不动）
local oldFont = dgs.dgsGetSystemFont()
if type(oldFont) == "string" then
    dgs.dgsSetSystemFont("serif", 12)
    eq("system font", dgs.dgsGetSystemFont(), "sans")
    dgs.dgsSetSystemFont(oldFont, 12)
end

note("css font", bad == 0 and "全部通过" or (bad .. " 项没过"))
shot("cssfont")

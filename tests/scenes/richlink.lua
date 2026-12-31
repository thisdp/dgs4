-- Clickable links in rich text: hover cursor/underline, click events, wrapping, scrolling, right-to-left text, CSS link-color
if version ~= "dgs4" then return end
showCursor(true)
local G = Sim.resources.dgs.env
local lh = dxGetFontHeight(1, "default")
local function textWidth(s) return dxGetTextWidth(s, 1, "default") end
local function center(a, b) return math.floor((a + b) / 2) end
local function labelTop(element)
    return G.dgsResolveInstanceStrict(element).dt.cache.position.y
end
local function visibleLinkY(element, top, bottom)
    local y = labelTop(element)
    return center(math.max(y, top), math.min(y + lh, bottom))
end

local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL " .. name, tostring(got), "expected", tostring(want))
    end
end

local fired = {}
addEventHandler("onDgsTextLinkClick", root, function(target, button)
    fired[#fired + 1] = { target = target, button = button, source = source }
end)

local function expectClick(name, x, y, button, target, expectedSource)
    local before = #fired
    Sim.click(x, y, button)
    local event = fired[before + 1]
    eq(name .. " count", #fired - before, 1)
    eq(name .. " target", event and event.target or "none", target)
    eq(name .. " button", event and event.button or "none", button or "left")
    eq(name .. " source", event and event.source or false, expectedSource)
end

local function expectNone(name, x, y, button)
    local before = #fired
    Sim.click(x, y, button)
    eq(name .. " count", #fired - before, 0)
end

-- 1) A link between plain segments: hover shows the pointer and underline state, clicking the link fires once
local l1 = dgsCreateLabel(40, 30, 500, 30, "", false)
dgsSetText(l1, {
    { text = "Before " },
    { text = "link", link = "start" },
    { text = " after" },
})
Sim.step(3)
local l1x, l1y = 40, 30
local l1linkX = center(l1x + textWidth("Before "), l1x + textWidth("Before ") + textWidth("link"))
local l1yCenter = l1y + center(0, lh)
local l1prefixX = l1x + center(0, textWidth("Before "))
local l1instance = G.dgsResolveInstanceStrict(l1)
Sim.move(l1linkX, l1yCenter)
Sim.step(1)
eq("hover cursor", dgsGetCustomCursorType(), "pointer")
eq("hover link state", l1instance.dt.linkHoverRef ~= nil, true)
shot("hover")
Sim.move(l1prefixX, l1yCenter)
Sim.step(1)
eq("leave cursor", dgsGetCustomCursorType(), "arrow")
eq("leave link state", l1instance.dt.linkHoverRef, nil)
expectClick("click link", l1linkX, l1yCenter, "left", "start", l1)
expectClick("right click link", l1linkX, l1yCenter, "right", "start", l1)
expectNone("click prefix", l1prefixX, l1yCenter, "left")
expectNone("click suffix", l1x + textWidth("Before link after") - 2, l1yCenter, "left")
expectNone("click empty", 1800, 1000, "left")
dgsSetProperty(l1, "linkColor", "#73E2C9")
eq("link color property", dgsGetProperty(l1, "linkColor"), 0xFF73E2C9)

-- Press on the link and release on plain text: no link click
do
    local before = #fired
    Sim.move(l1linkX, l1yCenter) Sim.step(1)
    Sim.mouse("left", "down") Sim.step(1)
    Sim.move(l1prefixX, l1yCenter) Sim.step(1)
    Sim.mouse("left", "up") Sim.step(1)
    eq("press link release elsewhere", #fired - before, 0)
end

-- 2) A link wrapped over two lines: both parts are clickable
local l2 = dgsCreateLabel(700, 30, math.floor(textWidth("click") + 15), 50, "", false)
dgsSetProperty(l2, "wordBreak", true)
dgsSetText(l2, { { text = "click here", link = "wrap" } })
Sim.step(3)
local l2instance = G.dgsResolveInstanceStrict(l2)
eq("wrapped into two lines", l2instance.dt.rich.paragraphs[1].lines[2] ~= nil, true)
local l2x, l2y = 700, 30
expectClick("wrapped line 1", center(l2x, l2x + textWidth("click")), l2y + center(0, lh), "left", "wrap", l2)
expectClick("wrapped line 2", center(l2x, l2x + textWidth("here")), l2y + lh + center(0, lh), "left", "wrap", l2)

-- 3) A link inside a scroll pane: the visible part can be clicked and clipped parts cannot
local pane = dgsCreateScrollPane(1000, 40, 300, 80, false)
dgsSetProperty(pane, "moveHardness", { 1, 1 })
local l3 = dgsCreateLabel(20, 20, 200, 30, "", false, pane)
dgsSetText(l3, { { text = "scroll", link = "scroll" } })
dgsCreateLabel(0, 200, 100, 20, "footer", false, pane)
Sim.step(3)
local paneY, paneBottom = 40, 120
local l3x = 1000 + 20
local l3linkX = center(l3x, l3x + textWidth("scroll"))
expectClick("scroll before", l3linkX, visibleLinkY(l3, paneY, paneBottom), "left", "scroll", l3)
dgsScrollPaneSetViewOffset(pane, nil, 25)
Sim.step(3)
local visibleY = visibleLinkY(l3, paneY, paneBottom)
expectClick("scroll visible part", l3linkX, visibleY, "left", "scroll", l3)
expectNone("scroll clipped part", l3linkX, paneY - 2, "left")
dgsScrollPaneSetViewOffset(pane, nil, 60)
Sim.step(3)
expectNone("scroll out of view", l3linkX, math.floor(labelTop(l3) + lh / 2), "left")
expectNone("scroll old position", l3linkX, visibleY, "left")

-- 4) Right-to-left Arabic: the link is the first logical segment, so it is drawn and clicked on the right
local l4 = dgsCreateLabel(40, 200, 300, 30, "", false)
dgsSetText(l4, {
    { text = "رابط", link = "ar" },
    { text = " مرحبا" },
})
Sim.step(3)
local l4width = dgsLabelGetTextExtent(l4)
local l4yCenter = 200 + center(0, lh)
expectNone("arabic left side", 40 + 6, l4yCenter, "left")
expectClick("arabic right side", math.floor(40 + l4width - 6), l4yCenter, "left", "ar", l4)

-- Mixed right-to-left paragraph with a left-to-right link segment: the Latin link is drawn on the left
local l6 = dgsCreateLabel(40, 260, 300, 30, "", false)
dgsSetText(l6, {
    { text = "عربي " },
    { text = "link", link = "mix" },
})
Sim.step(3)
local l6width = dgsLabelGetTextExtent(l6)
local l6yCenter = 260 + center(0, lh)
expectClick("mixed left link", 40 + 6, l6yCenter, "left", "mix", l6)
expectNone("mixed right arabic", math.floor(40 + l6width - 6), l6yCenter, "left")

-- 5) Style sheet: link-color changes the color of link runs without touching the rest of the text
dgsAddStyleSheet([[label.linkstyle { link-color: #FF4040 }]])
local l5 = dgsCreateLabel(700, 200, 300, 30, "", false)
dgsAddClass(l5, "linkstyle")
dgsSetText(l5, {
    { text = "plain " },
    { text = "styled", link = "css" },
})
Sim.step(3)
eq("stylesheet link color", dgsGetProperty(l5, "linkColor"), 0xFFFF4040)
local l5x = 700 + textWidth("plain ")
expectClick("styled link", center(l5x, l5x + textWidth("styled")), 200 + center(0, lh), "left", "css", l5)

-- 6) Replacing the text under the mouse: the cursor and underline follow the new link after the new layout
local l7 = dgsCreateLabel(40, 330, 300, 30, "", false)
dgsSetText(l7, { { text = "next", link = "1" } })
Sim.step(3)
local l7x, l7y = 40, 330
local l7linkX = center(l7x, l7x + textWidth("next"))
local l7yCenter = l7y + center(0, lh)
local l7instance = G.dgsResolveInstanceStrict(l7)
addEventHandler("onDgsTextLinkClick", l7, function(target)
    if target == "1" then dgsSetText(l7, { { text = "page 1", link = "2" } }) end
end, false)
expectClick("repaginate", l7linkX, l7yCenter, "left", "1", l7)
Sim.step(4)
eq("cursor after text change", dgsGetCustomCursorType(), "pointer")
eq("underline after text change", l7instance.dt.linkHoverRef ~= nil, true)
expectClick("new text link", l7linkX, l7yCenter, "left", "2", l7)

-- 7) A linked image: it is clickable and shows the pointer, but no underline is drawn under it
local tex = dxCreateTexture(16, 16)
dxSetTexturePixels(tex, string.rep(string.char(80, 200, 255, 255), 256) .. string.char(16, 0, 16, 0))
local l8 = dgsCreateLabel(40, 390, 300, 30, "", false)
dgsSetText(l8, {
    { text = "before " },
    { image = tex, width = 30, height = 20, link = "pic" },
    { text = " after" },
})
Sim.step(3)
local l8x, l8y = 40, 390
local l8imageX = center(l8x + textWidth("before "), l8x + textWidth("before ") + 30)
local l8instance = G.dgsResolveInstanceStrict(l8)
Sim.move(l8imageX, l8y + 10)
Sim.step(1)
eq("image link cursor", dgsGetCustomCursorType(), "pointer")
eq("image link hover", l8instance.dt.linkHoverRef ~= nil, true)
shot("image-hover")
expectClick("image link", l8imageX, l8y + 10, "left", "pic", l8)

note(bad == 0 and "all passed" or bad .. " failed")
note("errors", tostring(Sim.errors or 0))
Sim.step(2)
shot("final")

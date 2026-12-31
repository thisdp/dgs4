--[[
DGS4 rich text visual example (not a test file)

Loaded with the resource by default; when not needed, delete from dgsComponents.xml the
  <script src="tests/example_richtext.lua" />
line, or change it to manual loading: dgsImmediateLoad({ "tests/example_richtext.lua" })
]]


-- 0. Dark background panel
local panel = dgsLabel(nil, 760, 560, 1060, 470)
panel:setClip(false)
panel:setText(" ")
panel:setBackgroundColor(tocolor(26, 28, 34, 235))

-- 1. Large Arabic text (plain/gold path)
local big = dgsLabel(nil, 800, 620, 980, 70)
big:setClip(false)
big:setTextSize(2.6, 2.6)
big:setText("Hello DGS4 — بسم الله الرحمن الرحيم")

-- 2. Medium Arabic text (single path)
local mid = dgsLabel(nil, 800, 710, 900, 60)
mid:setClip(false)
mid:setTextSize(1.9, 1.9)
mid:setText("بسم الله الرحمن الرحيم")

-- 3. box-shadow color
local boxes = {
    { "red",   "rgba(255,80,80,.9)",    "0 8px 22px 2px rgba(255,80,80,.75)" },
    { "green", "rgba(80,230,120,.9)",   "0 8px 22px 2px rgba(80,230,120,.75)" },
    { "blue",  "rgba(80,150,255,.9)",   "0 8px 22px 2px rgba(80,150,255,.75)" },
    { "soft",  "rgba(180,180,190,.35)", "0 10px 28px 6px rgba(0,0,0,.55)" },
}
for i = 1, #boxes do
    local b = boxes[i]
    local lb = dgsLabel(nil, 790 + (i - 1) * 245, 850, 210, 60)
    lb:setClip(false)
    lb:setText(b[1])
    lb:setBackgroundColor(dgsCSSParseColor(b[2]))
    lb:setProperty("borderRadius", 14)
    lb:setProperty("boxShadow", b[3])
end

-- 4. text-shadow color
local texts = {
    { "text shadow", "rgba(255,120,120,.95)" },
    { "text shadow", "rgba(90,230,140,.95)" },
    { "text shadow", "rgba(110,170,255,.95)" },
    { "text shadow", "rgba(230,230,235,.95)" },
}
for i = 1, #texts do
    local lb = dgsLabel(nil, 790 + (i - 1) * 245, 950, 210, 50)
    lb:setClip(false)
    lb:setTextSize(1.6, 1.6)
    lb:setText(texts[i][1])
    lb:setTextShadow("2px 3px 18px " .. texts[i][2])
end

-- 5. blur radius comparison: 18px vs 180px
local blurPanel = dgsLabel(nil, 20, 300, 760, 190)
blurPanel:setClip(false)
blurPanel:setText(" ")
blurPanel:setBackgroundColor(tocolor(26, 28, 34, 235))

local title = dgsLabel(nil, 40, 312, 600, 28)
title:setClip(false)
title:setTextSize(1.4, 1.4)
title:setText("text-shadow blur: 5px / 180px")

local a = dgsLabel(nil, 40, 360, 320, 90)
a:setClip(false)
a:setTextSize(2.2, 2.2)
a:setText("blur 5")
a:setTextShadow("0px 0px 10px rgba(255,90,90,.95)")

local b = dgsLabel(nil, 400, 360, 340, 90)
b:setClip(false)
b:setTextSize(2.2, 2.2)
b:setText("blur 180")
b:setTextShadow("0px 0px 180px rgba(255,90,90,.95)")

-- Dynamic text shadow verification: update every 100ms
local tickLabel = dgsLabel(nil, 40, 500, 320, 60)
tickLabel:setClip(false)
tickLabel:setTextSize(2.0, 2.0)
tickLabel:setText("tick 0")
tickLabel:setTextShadow("0px 0px 24px rgba(120,180,255,.95)")
setTimer(function()
    tickLabel:setText("tick " .. tostring(getTickCount() % 100000))
end, 100, 0)

-- Rich text + different fonts/sizes + per-run text-shadow
local richShadow = dgsLabel(nil, 40, 560, 720, 120)
richShadow:setClip(false)
richShadow:setText({
    { text = "small ", font = "default", scaleX = 1.0, scaleY = 1.0,
      shadow = "0 0 8px rgba(120,200,255,.95)" },
    { text = "bold ", font = "default-bold", scaleX = 1.4, scaleY = 1.4,
      shadow = "0 0 16px rgba(255,200,80,.95)" },
    { text = "big", font = "default", scaleX = 2.0, scaleY = 2.0,
      shadow = "0 0 32px rgba(255,90,90,.95)" },
})

-- Rich text shadow stress test: font / size / radius / multiple shadows
local fontLine = dgsLabel(nil, 40, 610, 1200, 30)
fontLine:setClip(false)
fontLine:setText({
    { text = "default ", font = "default", shadow = "0 0 6px rgba(120,200,255,.9)" },
    { text = "bold ", font = "default-bold", shadow = "0 0 8px rgba(255,200,80,.9)" },
    { text = "clear ", font = "clear", shadow = "0 0 10px rgba(120,255,160,.9)" },
    { text = "arial ", font = "arial", shadow = "0 0 12px rgba(255,120,200,.9)" },
    { text = "sans ", font = "sans", shadow = "0 0 14px rgba(160,120,255,.9)" },
    { text = "serif ", font = "serif", shadow = "0 0 16px rgba(255,160,120,.9)" },
    { text = "unifont", font = "unifont", shadow = "0 0 18px rgba(255,255,120,.9)" },
})

local sizeLine = dgsLabel(nil, 40, 640, 1200, 70)
sizeLine:setClip(false)
sizeLine:setText({
    { text = "0.8 ", scaleX = 0.8, scaleY = 0.8, shadow = "0 0 6px #FF6464" },
    { text = "1.2 ", scaleX = 1.2, scaleY = 1.2, shadow = "0 0 10px #FFB464" },
    { text = "1.6 ", scaleX = 1.6, scaleY = 1.6, shadow = "0 0 16px #64FF9B" },
    { text = "2.0 ", scaleX = 2.0, scaleY = 2.0, shadow = "0 0 24px #64B4FF" },
    { text = "2.4", scaleX = 2.4, scaleY = 2.4, shadow = "0 0 40px #C864FF" },
})

local comboSplit = dgsLabel(nil, 760, 560, 480, 140)
comboSplit:setClip(false)
comboSplit:setText({
    { text = "offset ", shadow = "4px 4px 2px rgba(0,0,0,.9)" },
    { text = "multi ", shadow = "1px 1px 2px #000, 0 0 14px #FF5050, 0 0 30px #5050FF" },
    { text = "intensity", shadow = "0 0 20px rgba(120,255,120,.9)" },
})
comboSplit:setTextShadowIntensity(2)

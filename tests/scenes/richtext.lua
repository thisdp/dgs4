-- Rich text: images and animated images, shadows, background, rotation, wrapping/alignment, clipping
if version ~= "dgs4" then return end
local function row(x, y, w, h, value, props) local l = dgsCreateLabel(x, y, w, h, "", false) for k, v in pairs(props or {}) do dgsSetProperty(l, k, v) end dgsSetText(l, value) return l end
local icon = dxCreateTexture(16, 16) dxSetTexturePixels(icon, string.rep(string.char(80, 200, 255, 255), 256) .. string.char(16, 0, 16, 0))
local RED, GREEN, BLUE = 0xFFFF6464, 0xFF64FF9B, 0xFF64B4FF
row(40, 20, 600, 30, { { text = "图片 " }, { image = icon, width = 24, height = 24 }, { text = " 在文字中间，" }, { text = "مگه و می ", color = RED }, { image = icon, width = 16, height = 16, color = RED }, { text = " end" } })
row(40, 60, 600, 40, "blur shadow", { textSize = { 2, 2 }, shadow = "2px 3px 10px rgba(255,120,120,.95)" })
row(340, 60, 600, 40, "sharp", { textSize = { 2, 2 }, shadow = "3px 3px #000" })
row(540, 60, 600, 40, "legacy", { textSize = { 2, 2 }, shadow = { 1, 1, 0xFF000000, 1 } })
row(40, 110, 700, 50, { { text = "small ", shadow = "0 0 8px rgba(120,200,255,.95)" }, { text = "bold ", font = "default-bold", scale = 1.4, shadow = "0 0 16px rgba(255,200,80,.95)" }, { text = "big ", scale = 2, shadow = "0 0 32px rgba(255,90,90,.95)" }, { text = "none" } })
row(40, 170, 300, 60, { { text = "background ", background = "#FF000080" }, { text = "of a segment" } })
row(340, 170, 300, 60, "background of a label", { textBackground = 0x80FF0000, alignment = { "center", "center" } })
local long = { { text = "The quick brown fox " }, { text = "jumps over the lazy dog ", color = RED }, { text = "中文也要能折行，标点不放在行首。", color = GREEN }, { text = "مگه و می انگین حجم", color = BLUE } }
for i, x in ipairs({ "left", "center", "right" }) do row(40 + (i - 1) * 220, 250, 200, 110, long, { wordBreak = true, alignment = { x, "center" } }) end
row(40, 380, 60, 14, "#FF6464clipped #64FF9Btext is long", { clip = true })
row(140, 380, 60, 14, { { text = "clipped ", color = RED }, { image = icon, width = 14, height = 14 }, { text = "مگه و می" } }, { clip = true })
row(340, 380, 200, 30, { { text = "rotated ", color = RED }, { image = icon, width = 16, height = 16 }, { text = " text", background = "#0000FF80" } }, { rotation = 20, alignment = { "center", "center" } })
row(40, 460, 200, 60, "#FF6464two\n#64FF9Blines  \n\nafter empty", { clip = true })
row(340, 480, 300, 20, "بسم الله الرحمن الرحيم") row(340, 500, 300, 20, "(بسم الله)، 12!")
Sim.step(3) shot("richtext")
local l = row(700, 20, 200, 30, { { text = "a" } }) dgsSetText(l, { { text = "changed", color = RED } }) destroyElement(l)
collectgarbage() note("textures", #getElementsByType("texture", resourceRoot))
-- A few things found in Codex's review: legacy shadow without Y, shadow uses another font; blurred shadows must also be clipped; color-coded text measures the same width as drawn; only scaleY; release the shadow texture after switching to plain text
if version == "dgs4" then
	local function rich(y, w, h, text) local l = dgsCreateLabel(1000, y, w, h, text, false) dgsSetProperty(l, "textSize", {1.6, 1.6}) return l end
	local a = rich(600, 300, 30, {{text = "旧式阴影 legacy", color = "#FFD050"}}) dgsSetProperty(a, "shadow", {3})
	local b = rich(640, 300, 30, {{text = "阴影另用字体", color = "#FFD050"}}) dgsSetProperty(b, "shadow", {2, 2, 0xFF000000, 0, "default-bold"})
	local c = rich(690, 120, 20, "模糊阴影裁剪 clipped") dgsSetProperty(c, "clip", true) dgsSetProperty(c, "shadow", "2px 2px 6px #FF4040")
	local d = dgsCreateLabel(1000, 730, 10, 10, "#FF0000ABC", false) local plain = dgsCreateLabel(1000, 750, 10, 10, "ABC", false) dgsSetSize(d, "auto", "auto") dgsSetSize(plain, "auto", "auto") Sim.step(1)
	note("coded width", dgsGetSize(d, false), dgsGetSize(plain, false))
	rich(780, 300, 60, {{text = "Tall", scaleY = 2.6, scaleX = 1.6}}) local tall = dgsCreateLabel(1200, 780, 100, 60, {{text = "only scaleY", scaleY = 2}}, false)
	Sim.step(2) shot("review") dgsSetText(c, "plain") dgsSetProperty(c, "shadow", nil) dgsSetProperty(c, "shadow", false) Sim.step(2) note("released", dgsGetProperty(c, "rich"))
end

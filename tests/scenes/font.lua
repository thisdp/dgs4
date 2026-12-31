-- Bold for every font: a real bold face where there is one, the same file with bold = true, or copies next to each other
if version ~= "dgs4" then return end
local dgs, bad = Sim.resources.dgs.env, 0
local function check(name, got, want)
    if type(got) == "number" and type(want) == "number" and math.abs(got - want) < 0.05 then return end
    if got ~= want then bad = bad + 1 note("BAD " .. name, tostring(got), "want", tostring(want)) end
end
-- How the text was drawn: how many times, distance between first and last, font
local function drawn(text)
    Sim.step(1) Sim.ops = {} Sim.step(1)         -- Only one frame
    local n, left, right, font = 0, math.huge, -math.huge, nil
    for _, o in ipairs(Sim.ops) do
        if o.kind == "text" and o.text == text then n = n + 1 left, right, font = math.min(left, o.runs[1].x), math.max(right, o.runs[1].x), o.font end
    end
    return n, right - left, font
end
local function file(font) return font and font.path and font.path:match("[^/]+$") end
for i, name in ipairs({ "LiberationSans-Regular", "LiberationSerif-Italic" }) do local f = fileCreate("f" .. i .. ".ttf") fileWrite(f, Sim.content("tests/sim/fonts/" .. name .. ".ttf")) fileClose(f) end
local function count() return #getElementsByType("dx-font") end
local label = dgsCreateLabel(20, 20, 300, 30, "bold", false)
local function fontName() return dgs.dgsResolveInstanceStrict(label).dt.font end
local function css(text) dgsSetCSS(label, text) return drawn("bold") end

-- built-in fonts
for font, want in pairs({ arial = { "arial-bold", 2 }, clear = { "clear-bold", 2 }, unifont = { "unifont-bold", 2 }, pricedown = { "pricedown-bold", 2 }, default = { "default-bold", 1 }, sans = { "sans", 1 }, ["sans-serif"] = { "sans", 1 }, monospace = { "unifont-bold", 2 }, ["arial-bold"] = { "arial-bold", 2 } }) do
    local n, reach = css("font-family: " .. font .. "; font-weight: bold") check(font .. " name", fontName(), want[1]) check(font .. " for scripts", dgsGetFont(label), (want[1]:gsub("^(%a+)%-bold", { arial = "arial", clear = "clear", unifont = "unifont", pricedown = "pricedown" }))) check(font .. " times", n, want[2]) check(font .. " reach", reach, want[2] - 1)
end
check("normal again", css("font-family: arial-bold; font-weight: normal"), 1) check("name back", fontName(), "arial") check("shorthand", (css("font: bold 15px Helvetica, Arial")), 2)
check("same width", dgs.dxGetTextWidth("bold", 1, "arial-bold"), dxGetTextWidth("bold", 1, "arial")) check("same height", dgs.dxGetFontHeight(2, "arial-bold"), dxGetFontHeight(2, "arial"))
check("size", (dgs.dxGetTextSize("bold", 0, 1, 1, "arial-bold")), (dxGetTextSize("bold", 0, 1, 1, "arial"))) check("size, one scale", (dgs.dxGetTextSize("bold", 0, 1, "arial-bold")), (dxGetTextSize("bold", 0, 1, "arial")))
-- scaled text: MTA rounds positions in units of the scale
for _, align in ipairs({ "left", "center", "right" }) do
    dgsSetProperty(label, "alignment", { align, "top" })
    for x = 20, 26 do for _, scale in ipairs({ 0.7, 1.2, 1.5, 2, 3 }) do dgsSetPosition(label, x, 20, false) local n, reach = css("font-family: arial; font-weight: bold; font-size: " .. scale .. "em") check(align .. " scale " .. scale .. " at " .. x, reach, scale) end end
end
dgsSetPosition(label, 20, 20, false)
-- clipping: no copy is drawn outside of the label
for _, align in ipairs({ "left", "center", "right" }) do
    dgsSetProperty(label, "alignment", { align, "top" }) dgsSetProperty(label, "clip", true) local n, reach = css("font-family: arial; font-weight: bold") check(align .. " times", n, 2) check(align .. " reach", reach, 1)
    for _, o in ipairs(Sim.ops) do if o.kind == "text" and o.text == "bold" then check(align .. " clip", o.clip and o.clip[1] >= 20 and o.clip[3] <= 320, true) end end
end
dgsSetProperty(label, "alignment", { "left", "top" }) dgsSetProperty(label, "clip", false) css(nil)
dgsSetFont(label, "arial-bold") check("dgsSetFont", (drawn("bold")), 2) dgsSetFont(label, "default")

-- fonts from dgsCreateFont: shared inside a resource, bold from the same file
local before = count()
local f = dgsCreateFont("f1.ttf", 20) check("same again", dgsCreateFont("f1.ttf", 20, false, "proof"), f) check("full path", dgsCreateFont(":test/f1.ttf", 20), f) check("one font", count() - before, 1)
check("other size", dgsCreateFont("f1.ttf", 21) ~= f, true) check("other file", dgsCreateFont("f2.ttf", 20) ~= f, true) check("asked for bold", dgsCreateFont("f1.ttf", 20, true) ~= f, true)
check("no file", dgsCreateFont("none.ttf", 20), false)
dgsSetFont(label, f) local n, _, font = drawn("bold") check("its own", file(font), "f1.ttf") check("not bold", font.bold, false)
n, _, font = css("font-weight: bold") check("real bold", font.bold, true) check("same file", file(font), "f1.ttf") check("drawn once", n, 1)
local made = count() css("font-weight: bold; opacity: .9") css("font-weight: bold; opacity: .8") local other = dgsCreateLabel(20, 60, 300, 30, "other", false) dgsSetFont(other, f) dgsSetCSS(other, "font-weight: 700") _, _, font = drawn("other") check("bold is shared", count(), made) check("bold stays", font.bold, true)
css(nil) check("font back", dgsGetFont(label), f) check("bold off", select(3, drawn("bold")).bold, false)

-- rich text: bold of whatever font the element has
dgsSetText(label, { { text = "plain " }, { text = "strong", bold = true } }) n, _, font = drawn("strong") check("rich, file", font.bold, true) check("rich, file name", file(font), "f1.ttf") check("rich, times", n, 1)
dgsSetFont(label, "arial") n, _, font = drawn("strong") check("rich, arial", n, 2) check("rich, arial name", font.name, "arial") check("plain part", (drawn("plain ")), 1)
dgsSetFont(label, "default") n, _, font = drawn("strong") check("rich, default", font.name, "default-bold") dgsSetText(label, "bold")

-- a font this resource has made itself: DGS does not know its file
local own = dxCreateFont("f2.ttf", 20) dgsSetFont(label, own) n, _, font = css("font-weight: bold") check("own font", n, 2) check("own font file", file(font), "f2.ttf") check("a script sees the real font", dgsGetFont(label), own) check("property too", dgsGetProperty(label, "font"), own)
destroyElement(own) n, _, font = drawn("bold") check("font gone", font.name ~= nil, true) css(nil) dgsSetFont(label, "default")

-- destroying: others that still use the shared font keep it
destroyElement(other) other = dgsCreateLabel(20, 60, 300, 30, "other", false) dgsSetFont(label, f) dgsSetFont(other, f) dgsSetCSS(other, "font-weight: bold") Sim.step(2) destroyElement(f) _, _, font = drawn("bold") check("goes on", file(font), "f1.ttf") _, _, font = drawn("other") check("bold goes on", file(font), "f1.ttf") check("still bold", font and font.bold, true)
local again = dgsCreateFont("f1.ttf", 20) check("made again", isElement(again), true) check("a new one", again ~= f, true)
dgsSetFont(label, "default") dgsSetCSS(other, nil) dgsSetFont(other, "default") Sim.step(2)
local single = dgsCreateFont("f2.ttf", 33) dgsSetFont(label, single) css("font-weight: bold") made = count() destroyElement(single) Sim.step(2) check("its bold goes with it", count(), made - 2) _, _, font = drawn("bold") check("falls back", font.name ~= nil, true) css(nil)

-- two resources do not share, and a resource takes its fonts along when it stops
local second = Sim.load("second", "tests/scenes", { scripts = {} }) second.Sim = Sim
f = dgsCreateFont("f1.ttf", 25) made = count()
Sim.run(second, function()
    local file = fileCreate("f3.ttf") fileWrite(file, Sim.content("tests/sim/fonts/LiberationSans-Regular.ttf")) fileClose(file)
    mine = exports.dgs:dgsCreateFont(":test/f1.ttf", 25) theirs = exports.dgs:dgsCreateFont("f3.ttf", 25) twice = exports.dgs:dgsCreateFont("f3.ttf", 25)
end)
check("not shared", second.mine ~= f, true) check("both there", count(), made + 2) check("shared inside", second.twice, second.theirs)
dgsSetFont(label, second.theirs) css("font-weight: bold") check("bold of another's", count(), made + 3)
Sim.stop("second") Sim.step(2) check("fonts of a stopped resource", count(), made) check("mine is still there", isElement(f), true) _, _, font = drawn("bold") check("falls back too", font.name ~= nil, true) css(nil)

dgsSetFont(label, "default") Sim.step(2) note("sim errors", Sim.errors or 0) note(bad == 0 and "ALL OK" or "FAILED " .. bad)

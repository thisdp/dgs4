-- CSS values and selectors: calc() and friends, size limits in percent, attribute selectors, @media, the font shorthand
if version ~= "dgs4" then return end
showCursor(true)
local bad = 0
local function check(name, got, want)
    if type(got) == "number" and type(want) == "number" and math.abs(got - want) < 0.01 then return end
    if got ~= want then bad = bad + 1 note("BAD " .. name, tostring(got), "want", tostring(want)) end
end
local function width(e) return (dgsGetSize(e, false)) end
local win = dgsCreateWindow(20, 20, 400, 300, "window", false)
local b = dgsCreateButton(10, 10, 100, 20, "x", false, win)
local function css(text) dgsSetCSS(b, text) Sim.step(2) return b end

-- lengths
for text, want in pairs({ ["calc(100% - 20px)"] = 380, ["calc(100%/4 + 2*(5px + 5px))"] = 120, ["calc(50px + 10px)"] = 60, ["min(50px, 100%)"] = 50, ["max(10px, 50%, 30px)"] = 200,
    ["clamp(10px, 50%, 60px)"] = 60, ["clamp(10px, 1%, 60px)"] = 10, ["calc(min(50%, 90px) * 2)"] = 180, ["calc(10px - 30px)"] = 0, ["CALC(1rem * 2)"] = 30, ["50vw"] = guiGetScreenSize() / 2,
    ["calc(10px +)"] = 100, ["calc(10px * 2px)"] = 100, ["calc(10px / 0)"] = 100, ["10cm"] = 100, ["-5px"] = 100, ["clamp(1px, 2px)"] = 100 }) do check("width: " .. text, width(css("width: " .. text)), want) css(nil) end
css("--side: 15px; width: calc(100% - 2 * var(--side))") check("variable in calc", width(b), 370)
dgsSetSize(win, 500, 300, false) Sim.step(2) check("follows the parent", width(b), 470) dgsSetSize(win, 400, 300, false)
check("left", dgsGetPosition(css("left: calc(50% - 50px)"), false), 150) check("negative left", dgsGetPosition(css("left: -10px"), false), -10)
check("top in a window", select(2, dgsGetPosition(css("left: 5vw"), false)), 10) check("computed", dgsGetComputedStyle(b, "left"), "5vw")
css(nil) check("place back", dgsGetPosition(b, false), 10) check("size back", width(b), 100)
dgsSetSize(b, "calc(25% + 5px)", 20, false) Sim.step(2) check("dgsSetSize", width(b), 105) dgsSetSize(b, 100, 20, false)

-- limits
check("max-width %", width(css("width: 90%; max-width: 50%")), 200) check("max-width calc", width(css("width: 100%; max-width: calc(50% - 20px)")), 180)
dgsSetSize(win, 200, 300, false) Sim.step(2) check("limit follows the parent", width(b), 80) dgsSetSize(win, 400, 300, false)
check("min-width %", width(css("min-width: 50%")), 200) check("min beats max", width(css("min-width: 150px; max-width: 40px")), 150) check("none", width(css("max-width: none")), 100) check("em", width(css("max-width: 2rem")), 30) css(nil)
local row = dgsCreateLayout(450, 20, 400, 60, "row", false) dgsSetProperty(row, "gap", 0) local r = {} for i = 1, 2 do r[i] = dgsCreateButton(0, 0, 10, 10, "r" .. i, false, row) end
dgsSetCSS(r[1], "flex: 1; max-width: 25%") dgsSetCSS(r[2], "flex: 1 1 calc(10% + 10px)") Sim.step(2) check("limit in a row", width(r[1]), 100) check("the rest", width(r[2]), 300)
local grid = dgsCreateLayout(450, 100, 400, 100, "grid", false) local g = {} for i = 1, 3 do g[i] = dgsCreateButton(0, 0, 10, 10, "g" .. i, false, grid) end
dgsSetCSS(grid, "gap: 4px 10px; grid-template-columns: calc(25% + 10px) repeat(2, 1fr); justify-items: stretch") Sim.step(2) check("grid calc", width(g[1]), 110) check("grid 1fr", width(g[2]), 135)
check("gap rows", dgsGetProperty(grid, "gap")[1], 4) check("gap columns", dgsGetProperty(grid, "gap")[2], 10)
dgsSetCSS(grid, "padding: 1rem calc(2px * 3)") Sim.step(2) check("padding rem", dgsGetProperty(grid, "padding")[2], 15) check("padding calc", dgsGetProperty(grid, "padding")[1], 6)
dgsSetCSS(grid, "padding: 10%") Sim.step(2) check("padding % is left out", dgsGetProperty(grid, "padding")[1], 0)
check("opacity calc", dgsGetProperty(css("opacity: calc(.25 * 2)"), "alpha"), .5) check("opacity %", dgsGetProperty(css("opacity: 40%"), "alpha"), .4) check("radius", dgsGetProperty(css("border-radius: calc(2px + 3px)"), "borderRadius"), "5px")

-- dragging an element placed with calc() moves it from where it is
css(nil) dgsSetPosition(b, "calc(50% - 50px)", 10, false) Sim.step(2)
dgsAddMoveHandler(b) local x, y = dgsGetPosition(b, false, true) Sim.move(x + 5, y + 5) Sim.step(1) Sim.mouse("left", "down") Sim.step(1) Sim.move(x + 25, y + 5) Sim.step(1) Sim.mouse("left", "up") Sim.step(1) check("dragged", (dgsGetPosition(b, false)), 170) dgsRemoveMoveHandler(b) Sim.move(880, 500)

-- fonts
local function font(text) css(text) return tostring(dgsGetProperty(b, "font")) end
check("first known font", font("font-family: Helvetica, 'Segoe UI', sans-serif"), "sans") check("case", font("font-family: Arial, sans"), "arial") check("no known font", font("font-family: Helvetica"), "false")
check("shorthand", font("font: bold 30px/1.2 default"), "default-bold") check("its size", dgsGetProperty(b, "textSize")[1], 2) check("later weight", font("font: bold 30px default; font-weight: normal"), "default")
check("from a variable", font("--f: 700 2em 'Segoe UI', default; font: var(--f)"), "default-bold") check("size from it", dgsGetProperty(b, "textSize")[1], 2) check("a name alone", font("font: default-bold"), "default-bold") check("not a font", font("font: 12 monkeys"), "false")
check("weight alone", font("font-weight: bold"), "default-bold") css("font-weight: bold; opacity: .9") css("font-weight: bold; opacity: .8") check("weight stays", tostring(dgsGetProperty(b, "font")), "default-bold")
css("font-size: medium") check("unknown size", dgsGetProperty(b, "textSize")[1], 1) css("font-size: calc(1em + 15px)") check("size calc", dgsGetProperty(b, "textSize")[1], 2) check("font back", font(nil), "false")

-- attribute selectors
dgsSetProperty(b, "role", "main menu, big") dgsSetProperty(b, "lang", "en-GB")
local function hits(sheet) local id = dgsAddStyleSheet(sheet) Sim.step(2) local hit = dgsGetProperty(b, "alpha") == .5 dgsRemoveStyleSheet(id) Sim.step(2) return hit end
for selector, want in pairs({ ["[role]"] = true, ["[roles]"] = false, ['[role="main menu, big"]'] = true, ['[role=main]'] = false, ["[role^=main]"] = true, ["[role^=menu]"] = false, ["[role$='big']"] = true, ["[role$=main]"] = false,
    ['[role*="u, b"]'] = true, ["[role*='']"] = false, ["[role~=big]"] = true, ["[role~=bi]"] = false, ["[lang|=en]"] = true, ["[lang|=e]"] = false, ['[role^="MAIN" i]'] = true, ['[role^="MAIN"]'] = false,
    ['window > button[role*=">"]'] = false, ['window [role ^= "main m"]:not([lang="de"], [lang=fr])'] = true, ['button:not([role~="menu,"])'] = false, ["[role"] = false, ["[role%=x]"] = false }) do
    check(selector, hits(selector .. " { opacity: .5 }"), want)
end

-- @media: the screen of this scene is known
local w, h = guiGetScreenSize()
for query, want in pairs({ ["(min-width: 1px)"] = true, ["not (min-width: 1px)"] = false, ["not all and (min-width: 1px)"] = false, ["not (min-width: 99999px)"] = true, ["only screen and (min-width: 1px)"] = true, ["print"] = false, ["not print"] = true,
    ["(min-width: 1px) and (max-width: 2px)"] = false, ["(max-width: 2px), (min-width: 1px)"] = true, ["(min-width: calc(1px + 1rem))"] = true, ["(max-width: 10em)"] = false, ["(width: " .. w .. "px)"] = true,
    ["(orientation: " .. (h > w and "landscape" or "portrait") .. ")"] = false, ["(width >= 1px)"] = false, ["not (colour: 3)"] = false, ["(min-width: big)"] = false }) do
    check("@media " .. query, hits("@media " .. query .. " { button { opacity: .5 } }"), want)
end
local id = dgsAddStyleSheet({ ["@media not (min-width: 1px)"] = { button = { opacity = .5 } } }) Sim.step(2) check("@media in a table", dgsGetProperty(b, "alpha"), 1) dgsRemoveStyleSheet(id)
check("rule after @import", hits('@charset "utf-8"; @import url(a.css); button { opacity: .5 }'), true)
note(bad == 0 and "ALL OK" or "FAILED " .. bad)

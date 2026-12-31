-- sim-viewport: 760 300
-- The examples of README.md; the screenshot is docs/example.png (dgs4 only)
showCursor(true)
local window = dgsCreateWindow(40, 40, 320, 210, "Hello DGS", false)
local button = dgsCreateButton(0.25, 0.6, 0.5, 0.2, "Click me", true, window)
addEventHandler("onDgsMouseClickUp", button, function(mouse)
    if mouse == "left" then dgsSetText(button, "Clicked!") end
end, false)

local title = dgsCreateLabel(400, 40, 320, 40, "", false)
dgsSetText(title, {
    { text = "Rich ", color = "#73E2C9" },
    { text = "text", bold = true, background = "rgba(255, 255, 255, .15)" },
    { text = "  مرحبا بالعالم", color = "gold" },
})
dgsSetProperty(title, "shadow", "0 2px 6px rgba(0, 0, 0, .8)")

local card = dgsCreateButton(400, 100, 320, 60, "Shadow", false)
dgsSetProperty(card, "color", { "#2B303D", "#3A4152", "#1E222B" })
dgsSetProperty(card, "boxShadow", "0 8px 22px 2px rgba(0, 0, 0, .6)")
dgsSetPosition(card, 400, "35%", false)

local box = dgsCreateLayout(400, 200, 320, 50, "row", false)
dgsSetProperty(box, "gap", 8)
for i, size in ipairs({ "1fr", 60, "2fr" }) do
    local item = dgsCreateButton(0, 0, 50, 50, tostring(size), false, box)
    dgsSetSize(item, size, 50, false)
end
shot("one", 5)
local x, y = dgsGetPosition(button, false, true) local w, h = dgsGetSize(button, false)
Sim.click(x + w / 2, y + h / 2) Sim.step(10) note("clicked", dgsGetText(button)) note("card", dgsGetPosition(card, false)) shot("two", 5)

-- sim-viewport: 760 300
-- The style sheet example of the README
showCursor(true)
dgsAddStyleSheet([[
    :root             { --accent: #73E2C9; --panel: #1B2030; color: #D8DEE9 }
    .card             { background-color: var(--panel); border: 1px solid #3A4152; border-radius: 14px;
                        padding: 14px; gap: 10px; box-shadow: 0 8px 22px rgba(0, 0, 0, .6) }
    .card label       { font-size: 1.4em; height: 28px }
    .card button      { height: 36px; border-radius: 8px; background-color: #2B303D;
                        transition: background-color 150ms }
    .card button:hover    { background-color: #3A4152 }
    .card button.primary  { background: linear-gradient(90deg, #73E2C9, #3BA7FF); color: #10131A }
    button:disabled   { opacity: .4 }
]])

local card = dgsCreateLayout(40, 40, 260, 200, "column", false)
dgsAddClass(card, "card")
dgsCreateLabel(0, 0, 0, 0, "Join the race?", false, card)
local join = dgsCreateButton(0, 0, 0, 0, "Join", false, card)
dgsAddClass(join, "primary")
dgsCreateButton(0, 0, 0, 0, "Spectate", false, card)
dgsSetEnabled(dgsCreateButton(0, 0, 0, 0, "Leave", false, card), false)
dgsSetCSS(dgsCreateButton(340, 60, 200, 40, "one element", false), "border: 2px solid gold; border-radius: 20px 4px")
Sim.step(3)
local x, y = dgsGetPosition(join, false, true) Sim.move(x + 30, y + 60) Sim.step(20)
shot("css", 2)

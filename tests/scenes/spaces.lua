-- Consecutive spaces: at line start, middle, color boundaries, line end, in left-to-right and right-to-left mixed text — none may be lost
if version ~= "dgs4" then return end
local plain, mixed = "    if a then    b  =  1    end   |", "مگه و می  a                انگین حجم"
local function row(y, value, props) local l = dgsCreateLabel(40, y, 600, 24, "", false) for k, v in pairs(props or {}) do dgsSetProperty(l, k, v) end dgsSetText(l, value) return l end
row(20, plain) row(50, { { text = plain } }) row(80, { { text = "    if a " }, { text = "then    ", color = 0xFFFF8800 }, { text = "b  =  1", color = 0xFF66FF66 }, { text = "    " }, { text = "end   |" } })
row(110, plain, { alignment = { "right", "top" } })
row(140, mixed) row(170, { { text = mixed } }) row(200, { { text = "مگه و می  " }, { text = "a      ", color = 0xFFFF8800 }, { text = "          انگین حجم" } }) row(230, mixed, { wordBreak = true })
row(260, "x    " .. mixed) row(290, "a                b    مگه")
dgsCreateEdit(40, 330, 600, 30, mixed, false) dgsCreateMemo(40, 370, 600, 60, mixed .. "\nx    " .. mixed, false)
Sim.step(3) shot("spaces")

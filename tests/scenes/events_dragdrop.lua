-- Drag-drop, paste, form submit events.
showCursor(true)
local WATCH = { "onDgsDrag", "onDgsDrop", "onDgsPaste", "onDgsFormSubmit" }
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
local names = {}
local function named(e, n) if isElement(e) then names[e] = n end return e end
local function nameOf(v)
    if isElement(v) then return names[v] or tostring(dgsGetType(v) or getElementType(v)) end
    if type(v) == "table" and v.dt and v.dt.element then return names[v.dt.element] or "instance" end
    return type(v)
end
local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. nameOf(v) .. ">"
    elseif t == "table" then
        local ok, json = pcall(function() return Sim.toJSON(v) end)
        if ok and type(json) == "string" then return "<table " .. (#json > 120 and json:sub(1, 120) or json) .. ">" end
        return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...) parts[i] = type(v) .. ":" .. value(v) end
    return "src=" .. nameOf(src) .. " args=" .. table.concat(parts, ",")
end
local counts, sigs, order = {}, {}, {}
local function reset() counts, sigs, order = {}, {}, {} end
for _, ev in ipairs(WATCH) do
    addEventHandler(ev, root, function(...)
        counts[ev] = (counts[ev] or 0) + 1
        local sig = signature(source, ...)
        local map = sigs[ev]
        if not map then map = {}; sigs[ev] = map end
        map[sig] = (map[sig] or 0) + 1
        order[#order + 1] = SHORT[ev]
    end)
end
local function report(name)
    local parts = {}
    for _, ev in ipairs(WATCH) do
        local map = sigs[ev]
        if map then
            local list = {}
            for sig, n in pairs(map) do list[#list + 1] = { sig, n } end
            table.sort(list, function(a, b) return a[1] < b[1] end)
            for _, item in ipairs(list) do parts[#parts + 1] = SHORT[ev] .. "×" .. item[2] .. "{" .. item[1] .. "}" end
        end
    end
    note(name, table.concat(parts, "; "))
    local runs = {}
    for i = 1, #order do
        local r = runs[#runs]
        if r and r[1] == order[i] then r[2] = r[2] + 1 else runs[#runs + 1] = { order[i], 1 } end
    end
    local text = {}
    for i, r in ipairs(runs) do text[i] = r[2] > 1 and (r[1] .. "×" .. r[2]) or r[1] end
    note(name .. " order", table.concat(text, " "))
end

local src = named(dgsCreateButton(100, 100, 120, 60, "from", false), "src")
local dst = named(dgsCreateButton(400, 100, 200, 160, "to", false), "dst")
dgsAddDragHandler(src, { "apple", 1 })
Sim.step(3)
local function drag(x1, y1, x2, y2)
    Sim.move(x1, y1) Sim.step(2)
    Sim.mouse("left", "down") Sim.step(1)
    Sim.move((x1 + x2) / 2, (y1 + y2) / 2) Sim.step(1)
    Sim.move(x2, y2) Sim.step(2)
    Sim.mouse("left", "up") Sim.step(2)
end
reset()

-- 1) With drag data: drag from src to dst
drag(150, 130, 500, 180)
report("drag with data")
note("left board", tostring(dgsIsDragNDropData()))
-- 2) Cancel in onDgsDrag: is the data still sent, does the target still receive onDgsDrop
reset()
local cancelDrag = function() cancelEvent() end
addEventHandler("onDgsDrag", root, cancelDrag)
drag(150, 130, 500, 180)
report("drag cancelled")
note("cancelled board", tostring(dgsIsDragNDropData()))
removeEventHandler("onDgsDrag", root, cancelDrag)
-- 3) No drag-drop handler
dgsRemoveDragHandler(src)
reset()
drag(150, 130, 500, 180)
report("drag without handler")
note("no handler board", tostring(dgsIsDragNDropData()))
dgsAddDragHandler(src, { "apple", 1 })

-- 4) Paste: old DGS3 usage (manually enable and focus); DGSI_Paste is triggered by the hidden browser
reset()
Sim.step(5)
note("paste enable", tostring(dgsPasteHandlerSetEnabled(true)))
Sim.step(5)
note("paste focus", tostring(dgsPasteHandlerSetFocused(true)))
Sim.step(3)
local browser
for _, e in ipairs(getElementsByType("webbrowser")) do browser = e end
note("paste browser", type(browser), tostring(isElement(browser)))
local function page(...)
    if isElement(browser) then triggerEvent("DGSI_Paste", browser, ...) end
end
page("hello", "string", "text/plain")
Sim.step(1)
report("paste string")
reset()
page("data:image/png;base64," .. Sim.base64("abc"), "file", "image/png")
Sim.step(1)
report("paste file")
reset()

-- 5) Form submit: DGS3's dgsButtonMakeForm
note("make form type", type(dgsButtonMakeForm), type(Sim.resources.dgs.env.dgsButtonMakeForm))
local editA = named(dgsCreateEdit(100, 400, 160, 28, "", false), "formA")
local editB = named(dgsCreateEdit(300, 400, 160, 28, "", false), "formB")
local formBtn = named(dgsCreateButton(100, 450, 120, 40, "form", false), "formBtn")
dgsSetText(editA, "A") dgsSetText(editB, "B")
Sim.step(2)
local ok, err = pcall(function() dgsButtonMakeForm(formBtn, { a = editA, b = editB }) end)
note("make form call", tostring(ok), tostring(err))
reset()
Sim.click(150, 470) Sim.step(2)
report("form submit")
note("errors", Sim.errors or 0)

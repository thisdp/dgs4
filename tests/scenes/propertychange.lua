-- dgsAddPropertyListener: notify only when the value really changed; the old value false must also be reported as is
local got = {}
addEventHandler("onDgsPropertyChange", root, function(name, new, old) got[#got + 1] = name .. " " .. tostring(old) .. "→" .. tostring(new) end)
local button = dgsCreateButton(10, 10, 100, 30, "a", false)
dgsAddPropertyListener(button, { "text", "enabled", "visible", "wordBreak", "myData" })
Sim.step(2)
dgsSetProperty(button, "text", "b") dgsSetProperty(button, "text", "b")
dgsSetProperty(button, "wordBreak", false) dgsSetProperty(button, "wordBreak", true) dgsSetProperty(button, "wordBreak", true) dgsSetProperty(button, "wordBreak", false)
dgsSetProperty(button, "enabled", false) dgsSetProperty(button, "enabled", false) dgsSetProperty(button, "enabled", true)
dgsSetProperty(button, "visible", false) dgsSetProperty(button, "visible", true)
dgsSetProperty(button, "myData", false) dgsSetProperty(button, "myData", 5) dgsSetProperty(button, "myData", 5)
Sim.step(2)
for _, line in ipairs(got) do note(line) end

-- Paste: old usage (the script enables and focuses itself), and input fields' acceptFiles
showCursor(true)
local log = {} addEventHandler("onDgsPaste", root, function(data, kind, mime) log[#log + 1] = getElementType(source):gsub("^dgs.*", "dgs") .. ":" .. tostring(kind) .. ":" .. #data end)
local function page(...) local browser for _, e in ipairs(getElementsByType("webbrowser")) do browser = e end triggerEvent("DGSI_Paste", browser, ...) end
note("before", dgsPasteHandlerIsEnabled(), dgsPasteHandlerIsFocused(), dgsPasteHandlerSetFocused(true)) note("enable", dgsPasteHandlerSetEnabled(true), dgsPasteHandlerIsEnabled()) Sim.step(5)
note("focus", dgsPasteHandlerSetFocused(true), dgsPasteHandlerIsFocused()) page("hello", "string") page("data:image/png;base64,abcd", "file") note("old", table.concat(log, " "))
note("blur", dgsPasteHandlerSetFocused(false), dgsPasteHandlerIsFocused()) note("disable", dgsPasteHandlerSetEnabled(false), dgsPasteHandlerIsEnabled())
if version ~= "dgs4" then return end
log = {} local memo, edit = dgsCreateMemo(100, 100, 300, 100, ""), dgsCreateEdit(100, 300, 300, 30, "") dgsSetProperty(memo, "acceptFiles", true) note("property", dgsGetProperty(memo, "acceptFiles"), dgsGetProperty(edit, "acceptFiles"))
Sim.move(200, 120) Sim.click(200, 120) Sim.step(5) note("ready", dgsPasteHandlerIsEnabled(), dgsPasteHandlerIsFocused())
Sim.keys.lctrl = true Sim.trigger("onClientKey", root, "lctrl", true) note("ctrl", dgsPasteHandlerIsFocused()) page("text", "string", "text/plain") page("data:image/gif;base64,GIF8", "file", "image/gif") page("", "tooLarge", "image/png")
Sim.keys.lctrl = nil Sim.trigger("onClientKey", root, "lctrl", false) note("released", dgsPasteHandlerIsFocused(), table.concat(log, " "))
Sim.type("abc") Sim.step(2) note("typing still works", dgsGetText(memo)) Sim.click(200, 315) Sim.step(3) Sim.trigger("onClientKey", root, "lctrl", true) note("other box", dgsPasteHandlerIsFocused())

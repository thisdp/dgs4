-- Web browser: mouse, wheel and focus sent to the page; size; pause
showCursor(true)
local function sent(name) note(name, table.concat(Sim.pageInput or {}, " | ")) Sim.pageInput = {} end
local b = dgsCreateBrowser(100, 80, 400, 300, false, nil, true, true, 800, 600)
note("type", dgsGetType(b), getElementType(b)) local ready = 0 addEventHandler("onClientBrowserDocumentReady", b, function() ready = ready + 1 end) addEventHandler("onClientBrowserCreated", b, function() loadBrowserURL(source, "http://mta/local/a.html") end)
Sim.step(5) note("ready", ready, getBrowserURL(b)) shot("page")
if Sim.pageInput then Sim.pageInput = {} end
Sim.move(200, 155) Sim.step(3) sent("move") Sim.click(200, 155) Sim.step(3) sent("click") note("focus", isBrowserFocused(b)) Sim.wheel(false) Sim.step(1) sent("wheel")
Sim.mouse("right", "down") Sim.step(1) Sim.mouse("right", "up") Sim.step(1) sent("right")
Sim.move(10, 10) Sim.step(2) sent("leave") Sim.click(10, 10) Sim.step(2) note("blur", isBrowserFocused(b))
if version ~= "dgs4" then return end
dgsSetVisible(b, false) Sim.step(2) sent("hidden") dgsSetVisible(b, true) Sim.step(2) sent("shown") destroyElement(b)
local early = dgsCreateBrowser(0.1, 0.1, 0.4, 0.4, true, nil, true) dgsSetProperty(early, "url", "http://mta/local/b.html") note("early", dgsGetProperty(early, "url")) Sim.step(4) note("loaded", getBrowserURL(early)) local size = dgsGetProperty(early, "resolution") note("size", size[1], size[2], dxGetMaterialSize(early))
dgsSizeTo(early, 300, 200, false, "Linear", 200) Sim.step(6) note("resizing", dxGetMaterialSize(early)) Sim.step(40) note("resized", dxGetMaterialSize(early))
Sim.move(250, 200) Sim.step(1) Sim.mouse("left", "down") Sim.step(1) Sim.pageInput = {} Sim.move(900, 700) Sim.step(2) Sim.move(910, 710) Sim.step(2) sent("drag out") Sim.mouse("left", "up") Sim.step(1) sent("up out") dgsSetVisible(early, false) Sim.step(2) note("hidden focus", isBrowserFocused(early))

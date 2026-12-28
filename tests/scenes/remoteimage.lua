-- Remote image: download, failure, redownload, another script deleting the texture
note("api", type(dgsRemoteImageRequest), type(dgsRemoteImageAbort), type(dgsRemoteImageGetTexture), type(dgsGetRemoteImageLoadState))
local states = {}
addEventHandler("onDgsRemoteImageLoad", root, function(response) states[#states + 1] = tostring(response.success) end)
local image = dgsCreateRemoteImage()
note("type", dgsGetPluginType(image), dgsGetRemoteImageLoadState(image), isElement(dgsRemoteImageGetTexture(image)))
local shown = dgsCreateImage(40, 40, 128, 128, image, false)
local function answer(content, ok)
    local request = table.remove(Sim.requests)
    request.args[#request.args](content, { success = ok, statusCode = ok and 200 or 404 })
end
local f = fileOpen(":dgs/styleManager/Default/Images/radiobutton/rbChecked.png") local png = fileRead(f, fileGetSize(f)) fileClose(f)
note("request", dgsRemoteImageRequest(image, "https://example.com/a.png") ~= false, dgsGetProperty(image, "loadState"), #Sim.requests)
note("again while loading", dgsRemoteImageRequest(image, "https://example.com/b.png"))
answer(png, true)
note("loaded", dgsGetRemoteImageLoadState(image), dxGetMaterialSize(dgsRemoteImageGetTexture(image)))
Sim.step(2) shot("loaded")
dgsRemoteImageRequest(image, "https://example.com/c.png") answer("", false)
if version == "dgs4" then note("failed", dgsGetRemoteImageLoadState(image)) dgsSetProperty(image, "keepTexture", true) note("keepTexture", dgsGetProperty(image, "keepTexture")) dgsSetProperty(image, "keepTexture", false) end
dgsRemoteImageRequest(image, "https://example.com/d.png") answer(png, true)
destroyElement(dgsRemoteImageGetTexture(image)) note("texture destroyed", dgsGetRemoteImageLoadState(image))
if version == "dgs4" then
    dgsRemoteImageRequest(image, "https://example.com/e.png") answer("not an image", true) note("not an image", dgsGetRemoteImageLoadState(image))
    dgsRemoteImageRequest(image, "https://example.com/f.png") dgsRemoteImageAbort(image) note("aborted", dgsGetRemoteImageLoadState(image))
end
note("events", table.concat(states, " "))
Sim.step(1) destroyElement(image) Sim.step(1) Sim.step(2) note("left", #getElementsByType("texture", resourceRoot), isElement(shown))

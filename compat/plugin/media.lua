--[[
================================================================================
DGS 3 compatibility: Media plugin
================================================================================

The old media plugin used a CEF browser (createBrowser) as the media element: the media itself is not a
DGS component but is controlled through dgsMedia* functions, then handed to dgsImage to draw as a material. DGS 4's
dgsImage can draw browser elements directly, so that browser-element API is kept here.

Problems in the old code fixed along the way:
  1. dgsMediaGetMediaPath used to be return dgsSetData(media,"sourcePath",path)
     (path was undefined), which cleared the path and returned true; it now returns the saved sourcePath.
  2. dgsMediaGetLooped used to read loop; it now reads looped.
  3. The audio/video branches misspelled ppathOrDataath, so those two file types could never load.
  4. dgsElementType[source] in the event does not exist in DGS 4; changed to dgsGetPluginType.
  5. Type checks changed from dgsGetType to dgsGetPluginType (browser elements rely on the asPlugin marker).
  6. dgsMediaIsStreamMedia, exported in the old meta but never implemented in the old source, is added here (see that function's comment).
  7. The old version's dgsGetPixelsFormat / dgsIsBrowserSupportedImage / dgsToDataUrl
     are incomplete in DGS 4; an old implementation is added inside this file without changing global functions.

Test note: the simulator does not run CEF media playback; tests/scenes/media.lua only compares the JS calls and arguments
passed to the browser.
================================================================================
]]

dgsRegisterPluginType("dgs-dxmedia")
dgsRegisterType("dgs-dxmedia", { plugin = true })

-- The old version registered media elements as drawable materials. DGS 4's isMaterial gets the type via dgsTypeOf,
-- browser elements yield webbrowser, so both names are registered.
DGSI_RegisterMaterialType("dgs-dxmedia", "texture")
DGSI_RegisterMaterialType("webbrowser", "texture")

-- ==================== Old pixel format / data URL helpers (used only in this file) ====================

local function isPixelPNG(pixel)
	local pngHeader = string.char(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
	return #pixel >= 8 and pixel:sub(1, 8) == pngHeader
end

local function isPixelJPEG(pixel)
	local jpegHeader = string.char(0xFF, 0xD8, 0xFF)
	local jpegTail = string.char(0xFF, 0xD9)
	return #pixel >= 2 and pixel:sub(1, 3) == jpegHeader and pixel:sub(-2) == jpegTail
end

local function isPixelGIF(pixel)
	return #pixel >= 6 and (pixel:sub(1, 6) == "GIF87a" or pixel:sub(1, 6) == "GIF89a")
end

local function isPixelWebP(pixel)
	return #pixel >= 12 and pixel:sub(1, 4) == "RIFF" and pixel:sub(9, 12) == "WEBP"
end

local function isPixelDDS(pixel)
	return #pixel >= 4 and pixel:sub(1, 4) == string.char(0x44, 0x44, 0x53, 0x20)
end

local function isPixelBMP(pixel)
	return #pixel >= 2 and pixel:sub(1, 2) == "BM"
end

local function isPixelSVG(pixel)
	if #pixel < 10 then return false end
	local content = pixel:lower()
	return content:find("<svg") ~= nil or content:find("<?xml") ~= nil
end

local function isPixelICO(pixel)
	return #pixel >= 4 and pixel:sub(1, 4) == string.char(0x00, 0x00, 0x01, 0x00)
end

local function isPixelTIFF(pixel)
	local tiffHeader1 = string.char(0x49, 0x49, 0x2A, 0x00)
	local tiffHeader2 = string.char(0x4D, 0x4D, 0x00, 0x2A)
	return #pixel >= 4 and (pixel:sub(1, 4) == tiffHeader1 or pixel:sub(1, 4) == tiffHeader2)
end

local function pixelsFormat(pixels)
	if not pixels or type(pixels) ~= "string" then return false end
	if isPixelPNG(pixels) then return "png" end
	if isPixelJPEG(pixels) then return "jpeg" end
	if isPixelGIF(pixels) then return "gif" end
	if isPixelWebP(pixels) then return "webp" end
	if isPixelSVG(pixels) then return "svg" end
	if isPixelICO(pixels) then return "ico" end
	if isPixelDDS(pixels) then return "dds" end
	if isPixelBMP(pixels) then return "bmp" end
	if isPixelTIFF(pixels) then return "tiff" end
	-- Plain
	if #pixels >= 8 then
		local success, widA, widB = pcall(function() return pixels:sub(-4, -3):byte(1, 2) end)
		if success and widA and widB then
			local width = widA * 256 + widB
			local heiA, heiB = pixels:sub(-2, -1):byte(1, 2)
			local height = heiA * 256 + heiB
			if #pixels == width * height * 4 + 4 then return "plain" end
		end
	end
	return false
end

local function mimeType(format)
	local mimeTypes = {
		png = "image/png",
		jpeg = "image/jpeg",
		jpg = "image/jpeg",
		gif = "image/gif",
		webp = "image/webp",
		svg = "image/svg+xml",
		ico = "image/x-icon",
		bmp = "image/bmp",
		tiff = "image/tiff",
	}
	return mimeTypes[format] or "application/octet-stream"
end

local function isBrowserSupportedImage(format)
	local supportedFormats = {
		png = true,
		jpeg = true,
		gif = true,
		webp = true,
		svg = true,
		ico = true,
		bmp = true,
		tiff = true,
	}
	return supportedFormats[format] or false
end

local function toDataUrl(pixels, format)
	local base64Data = encodeString("base64", pixels)
	return "data:" .. mimeType(format) .. ";base64," .. base64Data
end

local JS = {
	clearelement = "clearMedia()",
	playelement = "playMedia()",
	pauseelement = "pauseMedia()",
	stopelement = "stopMedia()",
	setFullScreen = "setFullScreen(REP1)",
	setFilled = "setFilled(REP1)",
	setSize = "setSize(REP1,REP2)",
	setLooped = "setLooped(REP1)",
	setTime = "setCurrentTime(REP1)",
	setSpeed = "setSpeed(REP1)",
}

DGSMediaType = {
	AUDIO = "audio",
	VIDEO = "video",
	IMAGE = "img",
	IMAGEDATA = "img",
}

local function isMedia(media)
	return dgsGetPluginType(media) == "dgs-dxmedia"
end

local function checkMedia(media, name)
	if not isMedia(media) then
		error(dgsGenAsrt(media, name, 1, "plugin dgs-dxmedia"))
	end
end

-- ==================== Creation ====================

function dgsCreateMediaBrowser(w, h, transparent)
	if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateMediaBrowser", 1, "number")) end
	if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateMediaBrowser", 2, "number")) end
	local media = createBrowser(w, h, true, transparent and true or false)
	if not isElement(media) then return false end
	dgsSetType(media, "dgs-dxmedia")
	dgsSetData(media, "asPlugin", "dgs-dxmedia")
	dgsSetData(media, "size", { w, h })
	dgsSetData(media, "sourcePath", false)
	dgsSetData(media, "fullscreen", false)
	dgsSetData(media, "filled", true)
	dgsSetData(media, "looped", false)
	dgsSetData(media, "speed", 1)
	dgsSetData(media, "functionBuffer", {})
	dgsSetData(media, "started", false)
	dgsSetData(media, "duration", false)
	dgsSetData(media, "current", false)
	dgsSetData(media, "loaded", false)
	dgsTriggerEvent("onDgsPluginCreate", media, sourceResource)
	addEventHandler("onClientBrowserCreated", media, function()
		loadBrowserURL(source, "http://mta/" .. getResourceName(resource) .. "/html/media.html")
	end, false)
	addEventHandler("onClientBrowserDocumentReady", media, function()
		dgsSetData(source, "started", true)
		for _, v in ipairs(dgsGetData(source, "functionBuffer")) do
			v[0](unpack(v))
		end
	end, false)
	return media
end

-- ==================== Load / cleanup ====================

function dgsMediaLoadMedia(media, pathOrData, theType, sourceRes)
	checkMedia(media, "dgsMediaLoadMedia")
	if type(pathOrData) ~= "string" then error(dgsGenAsrt(pathOrData, "dgsMediaLoadMedia", 2, "string")) end
	local sR = sourceResource or sourceRes or resource
	local name = getResourceName(sR)
	if type(theType) ~= "string" then error(dgsGenAsrt(theType, "dgsMediaLoadMedia", 3, "string")) end
	theType = theType:upper()
	if not DGSMediaType[theType] then error(dgsGenAsrt(theType, "dgsMediaLoadMedia", 3, "string", "Audio/Video/Image/ImageData", "unsupported type")) end
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaLoadMedia, media, pathOrData, theType, sR })
	else
		dgsMediaClearMedia(media)
		local size = dgsGetData(media, "size")
		local filled = dgsGetData(media, "filled")
		local str = ""
		if theType == "IMAGE" then
			if not pathOrData:find(":") then
				if pathOrData:sub(1, 1) == "/" then pathOrData = pathOrData:sub(2) end
				pathOrData = ":" .. name .. "/" .. pathOrData
			end
			if not (fileExists(pathOrData)) then error(dgsGenAsrt(pathOrData, "dgsMediaLoadMedia", 2, _, _, "file doesn't exist(" .. pathOrData .. ")")) end
			dgsSetData(media, "sourcePath", pathOrData)
			str = [[
				var element = document.createElement("]] .. DGSMediaType[theType] .. [[");
				element.id = "element";
				element.src = "http://mta/]] .. pathOrData:sub(2) .. [[";
				element.width = ]] .. size[1] .. [[;
				element.height = ]] .. size[2] .. [[;
				document.body.appendChild(element);
				createListener(element);
				mta.triggerEvent("onDgsMediaLoaded")
			]]
		elseif theType == "IMAGEDATA" then
			local format = pixelsFormat(pathOrData)
			if not format or not isBrowserSupportedImage(format) then error(dgsGenAsrt(_, "dgsMediaLoadMedia", 2, _, "unsupported image format (" .. tostring(format) .. ")")) end
			str = [[
				var element = document.createElement("]] .. DGSMediaType[theType] .. [[");
				element.id = "element";
				element.src = "]] .. toDataUrl(pathOrData, format) .. [[";
				element.width = ]] .. size[1] .. [[;
				element.height = ]] .. size[2] .. [[;
				document.body.appendChild(element);
				createListener(element);
				mta.triggerEvent("onDgsMediaLoaded")
			]]
		else
			if not pathOrData:find(":") then
				if pathOrData:sub(1, 1) == "/" then pathOrData = pathOrData:sub(2) end
				pathOrData = ":" .. name .. "/" .. pathOrData
			end
			if not (fileExists(pathOrData)) then error(dgsGenAsrt(pathOrData, "dgsMediaLoadMedia", 2, _, _, "file doesn't exist(" .. pathOrData .. ")")) end
			dgsSetData(media, "sourcePath", pathOrData)
			str = [[
				var element = document.createElement("]] .. DGSMediaType[theType] .. [[");
				element.id = "element";
				element.width = ]] .. size[1] .. [[;
				element.height = ]] .. size[2] .. [[;
				createListener(element);
				document.body.appendChild(element);
				var source = document.createElement("source");
				source.src = "http://mta/]] .. pathOrData:sub(2) .. [[";
				element.appendChild(source);
				mta.triggerEvent("onDgsMediaLoaded")
			]]
		end
		local executed = executeBrowserJavascript(media, str)
		dgsSetData(media, "loaded", true)
		dgsMediaSetFullScreen(media, dgsGetData(media, "fullscreen"))
		dgsMediaSetFilled(media, dgsGetData(media, "filled"))
		dgsMediaSetLooped(media, dgsGetData(media, "looped"))
		return executed
	end
end

addEventHandler("onDgsMediaLoaded", resourceRoot, function(duration)
	if dgsGetPluginType(source) == "dgs-dxmedia" and duration then
		dgsSetData(source, "duration", duration)
	end
end)

addEventHandler("onDgsMediaTimeUpdate", resourceRoot, function(current)
	if dgsGetPluginType(source) == "dgs-dxmedia" and current then
		dgsSetData(source, "current", current)
	end
end)

function dgsMediaGetMediaPath(media)
	checkMedia(media, "dgsMediaGetMediaPath")
	return dgsGetData(media, "sourcePath")
end

function dgsMediaClearMedia(media)
	checkMedia(media, "dgsMediaClearMedia")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaClearMedia, media })
	else
		dgsSetData(media, "sourcePath", false)
		dgsSetData(media, "duration", false)
		dgsSetData(media, "loaded", false)
		return executeBrowserJavascript(media, JS.clearelement)
	end
end

--[[
The old meta.xml exported this function, but the old plugin/media.lua never implemented it; upstream later
(cd42ae3) removed that export. Implemented here according to the old wiki: it returns true once the media source has loaded.
The loaded flag is used rather than sourcePath, because IMAGEDATA with no path also counts as
having loaded a media source.
]]
function dgsMediaIsStreamMedia(media)
	checkMedia(media, "dgsMediaIsStreamMedia")
	return dgsGetData(media, "loaded") == true
end

-- ==================== Playback control ====================

function dgsMediaPlay(media)
	checkMedia(media, "dgsMediaPlay")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaPlay, media })
	else
		--if not(dgsGetData(media,"sourcePath")) then error(dgsGenAsrt(media,"dgsMediaPlay",_,_,_,_,"no media source loaded in dgs-dxmedia")) end
		return executeBrowserJavascript(media, JS.playelement)
	end
end

function dgsMediaPause(media)
	checkMedia(media, "dgsMediaPause")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaPause, media })
	else
		if not dgsGetData(media, "sourcePath") then error(dgsGenAsrt(media, "dgsMediaPause", _, _, _, _, "no media source loaded in dgs-dxmedia")) end
		return executeBrowserJavascript(media, JS.pauseelement)
	end
end

function dgsMediaStop(media)
	checkMedia(media, "dgsMediaStop")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaStop, media })
	else
		if not dgsGetData(media, "sourcePath") then error(dgsGenAsrt(media, "dgsMediaStop", _, _, _, _, "no media source loaded in dgs-dxmedia")) end
		return executeBrowserJavascript(media, JS.stopelement)
	end
end

function dgsMediaSetSpeed(media, speed)
	checkMedia(media, "dgsMediaSetSpeed")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaSetSpeed, media, speed })
	else
		if not dgsGetData(media, "sourcePath") then error(dgsGenAsrt(media, "dgsMediaSetSpeed", _, _, _, _, "no media source loaded in dgs-dxmedia")) end
		local str = JS.setSpeed:gsub("REP1", tostring(speed))
		dgsSetData(media, "speed", speed)
		return executeBrowserJavascript(media, str)
	end
end

function dgsMediaGetSpeed(media)
	checkMedia(media, "dgsMediaGetSpeed")
	return dgsGetData(media, "speed")
end

function dgsMediaSetFullScreen(media, state)
	checkMedia(media, "dgsMediaSetFullScreen")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaSetFullScreen, media, state })
	else
		local str = JS.setFullScreen:gsub("REP1", tostring(state))
		dgsSetData(media, "fullscreen", state)
		return executeBrowserJavascript(media, str)
	end
end

function dgsMediaGetFullScreen(media)
	checkMedia(media, "dgsMediaGetFullScreen")
	return dgsGetData(media, "fullscreen")
end

function dgsMediaSetFilled(media, state)
	checkMedia(media, "dgsMediaSetFilled")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaSetFilled, media, state })
	else
		local str = JS.setFilled:gsub("REP1", tostring(state))
		dgsSetData(media, "filled", state)
		return executeBrowserJavascript(media, str)
	end
end

function dgsMediaGetFilled(media)
	checkMedia(media, "dgsMediaGetFilled")
	return dgsGetData(media, "filled")
end

function dgsMediaGetLooped(media)
	checkMedia(media, "dgsMediaGetLooped")
	return dgsGetData(media, "looped")
end

function dgsMediaSetLooped(media, state)
	checkMedia(media, "dgsMediaSetLooped")
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaSetLooped, media, state })
	else
		local str = JS.setLooped:gsub("REP1", tostring(state))
		dgsSetData(media, "looped", state)
		return executeBrowserJavascript(media, str)
	end
end

function dgsMediaSetSize(media, w, h)
	checkMedia(media, "dgsMediaSetSize")
	if not (type(w) == "number" and w > 0) then error(dgsGenAsrt(w, "dgsMediaSetSize", 2, "number", ">0")) end
	if not (type(h) == "number" and h > 0) then error(dgsGenAsrt(h, "dgsMediaSetSize", 3, "number", ">0")) end
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaSetSize, media, w, h })
	else
		resizeBrowser(media, w, h)
		local str = JS.setSize
		str = str:gsub("REP1", w)
		str = str:gsub("REP2", h)
		dgsSetData(media, "size", { w, h })
		return executeBrowserJavascript(media, str)
	end
end

function dgsMediaGetDuration(media)
	checkMedia(media, "dgsMediaGetDuration")
	return dgsGetData(media, "duration")
end

function dgsMediaGetCurrentPosition(media)
	checkMedia(media, "dgsMediaGetCurrentPosition")
	return dgsGetData(media, "current")
end

function dgsMediaSetCurrentPosition(media, position)
	checkMedia(media, "dgsMediaSetCurrentPosition")
	if not (type(position) == "number" and position > 0) then error(dgsGenAsrt(position, "dgsMediaSetCurrentPosition", 2, "number", ">0")) end
	if not dgsGetData(media, "started") then
		local buffer = dgsGetData(media, "functionBuffer")
		table.insert(buffer, { [0] = dgsMediaSetCurrentPosition, media, position })
	else
		if not dgsGetData(media, "sourcePath") then error(dgsGenAsrt(media, "dgsMediaSetCurrentPosition", _, _, _, _, "no media source loaded in dgs-dxmedia")) end
		local str = JS.setTime
		str = str:gsub("REP1", position)
		return executeBrowserJavascript(media, str)
	end
end

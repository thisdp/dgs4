--[[
================================================================================
兼容 DGS 3：Media 媒体插件
================================================================================

旧版 media 插件把一个 CEF 浏览器（createBrowser）当媒体元素用：媒体本身不是
DGS 组件，而是通过 dgsMedia* 函数控制，再交给 dgsImage 当材质画。DGS 4 的
dgsImage 能直接画浏览器元素，所以这里保留那套浏览器元素 API。

旧代码里的问题顺手修了：
  1. dgsMediaGetMediaPath 原来是 return dgsSetData(media,"sourcePath",path)
     （path 未定义），等于清掉路径还返回 true；现在返回已保存的 sourcePath。
  2. dgsMediaGetLooped 原来读 loop，现在读 looped。
  3. 音频/视频分支的 ppathOrDataath 拼错，导致这两类文件根本加载不了。
  4. 事件里的 dgsElementType[source] 在 DGS 4 不存在，改成 dgsGetPluginType。
  5. 类型判断从 dgsGetType 改成 dgsGetPluginType（浏览器元素靠 asPlugin 标记）。
  6. 旧 meta 导出、旧源码却没实现的 dgsMediaIsStreamMedia 补上（见该函数注释）。
  7. 旧版依赖的 dgsGetPixelsFormat / dgsIsBrowserSupportedImage / dgsToDataUrl
     在 DGS 4 里不全，这里在本文件内补一份旧实现，不改全局函数。

测试注意：模拟器不跑 CEF 的媒体播放，tests/scenes/media.lua 只比传给浏览器的
JS 调用和参数。
================================================================================
]]

dgsRegisterPluginType("dgs-dxmedia")
dgsRegisterType("dgs-dxmedia", { plugin = true })

-- 旧版把媒体元素登记为可画材质。DGS 4 的 isMaterial 按 dgsTypeOf 取类型，
-- 浏览器元素得到 webbrowser，所以两种名字都登记。
DGSI_RegisterMaterialType("dgs-dxmedia", "texture")
DGSI_RegisterMaterialType("webbrowser", "texture")

-- ==================== 旧版像素格式 / data URL 工具（仅本文件使用） ====================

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

-- ==================== 创建 ====================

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

-- ==================== 加载 / 清理 ====================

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
旧版 meta.xml 导出了这个函数，但旧 plugin/media.lua 里没有实现，上游后来
（cd42ae3）把这个导出删了。这里按旧 wiki 的说明实现：已经加载了媒体源就
返回 true。用 loaded 标记而不是 sourcePath，因为 IMAGEDATA 没有路径也算
加载了媒体源。
]]
function dgsMediaIsStreamMedia(media)
	checkMedia(media, "dgsMediaIsStreamMedia")
	return dgsGetData(media, "loaded") == true
end

-- ==================== 播放控制 ====================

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

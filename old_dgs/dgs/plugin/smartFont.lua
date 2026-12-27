dgsRegisterPluginType("dgs-dxsmartfont")

BuiltInSegment = {
	["default"] = function(x) return math.ceil(x*5) end,	--10 Seg
	["square"] = function(x) return math.ceil(math.sqrt(x)) end,
	["log"] = function(x) return math.ceil(math.log(x) * 10 + 1) end
}

function dgsCreateSmartFont(fontPath,isBold,quality,cacheMethod)
	local sRes = sourceResource or resource
	local smartfont = createElement("dgs-dxsmartfont")
	dgsSetData(smartfont,"asPlugin","dgs-dxsmartfont")

	local path = string.getPath(sRes,fontPath)
	dgsSetData(smartfont,"isBold",isBold)
	dgsSetData(smartfont,"quality",quality or "proof")
	dgsSetData(smartfont,"fontPath",path)
	dgsSetData(smartfont,"fontCache",{})
	dgsSetData(smartfont,"cacheCount",0)
	dgsSetData(smartfont,"maxCacheCount",50)
	dgsSetData(smartfont,"cacheMethod",cacheMethod or 5)

	dgsSetData(smartfont, "cleanupTimer", setTimer(dgsSmartFontClearUnusedCache,60000,0,smartfont))
	addEventHandler("onClientElementDestroy",smartfont,function()
		killTimer(dgsElementData[smartfont].cleanupTimer)
		dgsSmartFontDestroy(smartfont)
	end)
	dgsTriggerEvent("onDgsPluginCreate",smartfont,sourceResource)
	return smartfont
end

function dgsSmartFontRequestSize(smartfont,fontSize)
	if not(dgsGetPluginType(smartfont) == "dgs-dxsmartfont") then error(dgsGenAsrt(smartfont,"dgsSmartFontRequestSize",1,"plugin dgs-dxsmartfont")) end
	local fontPath = dgsElementData[smartfont].fontPath
	local isBold = dgsElementData[smartfont].isBold
	local quality = dgsElementData[smartfont].quality
	local fontCache = dgsElementData[smartfont].fontCache
	local cacheCount = dgsElementData[smartfont].cacheCount
	local maxCacheCount = dgsElementData[smartfont].maxCacheCount
	
	local cacheMethod = dgsElementData[smartfont].cacheMethod
	
	local cacheKey
	if type(cacheMethod) == "string" then
		cacheKey = BuiltInSegment[cacheMethod](fontSize)
	elseif type(cacheMethod) == "number" then
		cacheKey = math.ceil(fontSize * cacheMethod)
	end
	
	if fontCache[cacheKey] then
		fontCache[cacheKey][2] = getTickCount()
		return fontCache[cacheKey].font
	end
	
	if cacheCount >= maxCacheCount then dgsSmartFontClearUnusedCache(smartfont) end	--Force Cleanup
	
	local roundedFontSize = math.ceil(fontSize)
	local font = dxCreateFont(fontPath, roundedFontSize*12, isBold, quality)
	fontCache[cacheKey] = {font,getTickCount()}
	dgsElementData[smartfont].cacheCount = cacheCount + 1
	return font
end

function dgsSmartFontSetMaxCache(smartfont, maxCount)
	if not(dgsGetPluginType(smartfont) == "dgs-dxsmartfont") then
		error(dgsGenAsrt(smartfont,"dgsSmartFontSetMaxCache",1,"plugin dgs-dxsmartfont"))
	end
	if type(maxCount) ~= "number" or maxCount < 0 then
		return false
	end
	dgsElementData[smartfont].maxCacheCount = maxCount
	return true
end

function dgsSmartFontClearUnusedCache(smartfont, timeout)
	if not(dgsGetPluginType(smartfont) == "dgs-dxsmartfont") then
		error(dgsGenAsrt(smartfont,"dgsSmartFontClearUnusedCache",1,"plugin dgs-dxsmartfont"))
	end
	timeout = timeout or 60*1000*5
	local currentTime = getTickCount()
	local fontCache = dgsElementData[smartfont].fontCache
	local cacheCount = dgsElementData[smartfont].cacheCount
	local clearedCount = 0
	for cacheKey, fontData in pairs(fontCache) do
		if currentTime - fontData[2] > timeout then
			if isElement(fontData[1]) then
				destroyElement(fontData[1])
			end
			fontCache[cacheKey] = nil
			cacheCount = cacheCount - 1
			clearedCount = clearedCount + 1
		end
	end
	dgsElementData[smartfont].cacheCount = cacheCount
	return clearedCount
end

function dgsSmartFontClearCache(smartfont)
	if not(dgsGetPluginType(smartfont) == "dgs-dxsmartfont") then
		error(dgsGenAsrt(smartfont,"dgsSmartFontClearCache",1,"plugin dgs-dxsmartfont"))
	end
	local fontCache = dgsElementData[smartfont].fontCache
	for cacheKey, fontData in pairs(fontCache) do
		if isElement(fontData[1]) then
			destroyElement(fontData[1])
		end
		fontCache[cacheKey] = nil
	end
	dgsElementData[smartfont].cacheCount = 0
	return true
end

function onDGSSmartFontDestroy(smartfont)
	if not(dgsGetPluginType(smartfont) == "dgs-dxsmartfont") then
		error(dgsGenAsrt(smartfont,"dgsSmartFontDestroy",1,"plugin dgs-dxsmartfont"))
	end
	dgsSmartFontClearCache(smartfont)
	local cleanupTimer = dgsElementData[smartfont].cleanupTimer
	if isTimer(cleanupTimer) then
		killTimer(cleanupTimer)
	end
end

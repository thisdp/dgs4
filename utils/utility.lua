--[[
================================================================================
DGS4 工具库
================================================================================

此文件已重组织为模块化结构：
  - utils/table.lua - 表操作工具
  - utils/string.lua - 字符串和UTF8工具  
  - utils/math.lua - 数学工具和变换
  - utils/color.lua - 颜色和色彩空间转换工具

这个文件保留为向后兼容和文档参考。
]]


easingBuiltIn = {
	Linear = true,
	InQuad = true,
	OutQuad = true,
	InOutQuad = true,
	OutInQuad = true,
	InElastic = true,
	OutElastic = true,
	InOutElastic = true,
	OutInElastic = true,
	InBack = true,
	OutBack = true,
	InOutBack = true,
	OutInBack = true,
	InBounce = true,
	OutBounce = true,
	InOutBounce = true,
	OutInBounce = true,
	SineCurve = true,
	CosineCurve = true,
}
-------Built-in Cursor Types
cursorTypesBuiltIn = {
	arrow = true,
	sizing_ns = true,
	sizing_ew = true,
	sizing_nwse = true,
	sizing_nesw = true,
	text = true,
	move = true,
	pointer = true,
}
-------Can Be Blocked Default Value
g_canBeBlocked = {
	checkBuildings = true,
	checkVehicles = true,
	checkPeds = true,
	checkObjects = true,
	checkDummies = true,
	seeThroughStuff = false,
	ignoreSomeObjectsForCamera = false,
}

-------DGS Built-in Texture
DGSBuiltInTex = {
	transParent_1x1 = dxCreateTexture(1,1,"dxt5"),
	white_1x1 = dxCreateTexture(1,1,"argb"),
}

function initDGSBuiltInTex()
	local pixels = dxGetTexturePixels(DGSBuiltInTex.white_1x1)
	dxSetPixelColor(pixels, 0, 0, 255, 255, 255, 255)
	dxSetTexturePixels(DGSBuiltInTex.white_1x1, pixels)
end
initDGSBuiltInTex()

-------Material Type
-- 可绘制素材类型。MTA 里 texture / render target / screen source 的 getElementType
-- 都返回 "texture"，只有 shader 返回 "shader"；svg 是 MTA 原生 "svg"。
dgsMaterialType = {
	["shader"] = "shader",
	["texture"] = "texture",
	["svg"] = "texture",
}

function DGSI_RegisterMaterialType(typeName, sort)
	dgsMaterialType[typeName] = sort
end

function isMaterial(ele)
	local eleType = dgsGetType(ele)
	return dgsMaterialType[eleType] or false
end

-------DEBUG
addCommandHandler("debugdgs",function(command,arg)
	local enableDebug = getElementData(resourceRoot,"DGS-enableDebug")
	if not enableDebug then return outputChatBox("[DGS]Debug Mode is #FF0000not enabled #FFFFFFon this server",255,255,255,true) end
	if not arg or arg == "1" then
		debugMode = (not getElementData(localPlayer,"DGS-DEBUG") or arg == "1") and 1 or false
		setElementData(localPlayer,"DGS-DEBUG",debugMode,false)
		checkDisabledElement = false
		outputChatBox("[DGS]Debug Mode "..(debugMode and "#00FF00Enabled" or "#FF0000Disabled"),255,255,255,true)
		if not debugMode then
			setElementData(localPlayer,"DGS-DEBUG-C",comp,false)
		end
	elseif arg == "2" then
		debugMode = 2
		setElementData(localPlayer,"DGS-DEBUG",2,false)
		checkDisabledElement = false
		outputChatBox("[DGS]Debug Mode "..(debugMode and "#00FF00Enabled ( Mode 2 )"),255,255,255,true)
	elseif arg == "3" then
		debugMode = 3
		setElementData(localPlayer,"DGS-DEBUG",3,false)
		setElementData(localPlayer,"DGS-DebugTracer",true,false)
		checkDisabledElement = true
		outputChatBox("[DGS]Debug Mode "..(debugMode and "#00FF00Enabled ( Mode 3 )"),255,255,255,true)
	elseif arg == "c" then
		local comp = not getElementData(localPlayer,"DGS-DEBUG-C")
		outputChatBox("[DGS]Debug Mode For Compatibility Check "..(comp and "#00FF00Enabled" or "#FF0000Disabled"),255,255,255,true)
		setElementData(localPlayer,"DGS-DEBUG-C",comp,false)
	end
end)

debugMode = getElementData(localPlayer,"DGS-DEBUG")
checkDisabledElement = debugMode == 3

function dgsSetDebugTracerEnabled(state)
	return setElementData(localPlayer,"DGS-DebugTracer",state,false)
end

-- ==================== 元素工具 ====================
-----------------Assert Utility
--dgsGenerateAssertString
function dgsGenAsrt(x,funcName,argx,reqType,reqValueStr,appends,ends)
	local reqValue = reqValueStr and "("..reqValueStr..")" or ""
	local appendInfo = appends and " ("..appends..")" or ""
	local inspectV = inspect(x)
	if #inspectV >= 24 then
		inspectV = inspectV:sub(1,24).."..."
	end
	local argIndex = argx and (" at argument "..argx) or ""
	local expected = reqType and " expected "..reqType..reqValue or ""
	local got = reqType and " got "..dgsGetType(x).."("..inspectV..")" or ""
	ends = ends and (" "..ends) or ""
	local str = "Bad Argument @'"..funcName.."'"..appendInfo..expected..argIndex..","..got..ends
	return str
end
--[[
function dgsCreateTextBuffer(text,leading,textSizeX,textSizeY,font,isColorCoded,isWordWrap,lineSpacing,tabSpacing)
	local textTable = {}
	local _h = 0
	local tabSpacing = tabSpacing or 4
	local tHei = lineSpacing or dxGetFontHeight(1,"default")
	local lineStart = -1
	local blockStart,_w,colorBlockStart
	local color = 0xFFFFFFFF
	while true do	--\n
		local _n = text:find(_n,lineStart+2)
		_n = _n and _n-1 or nil
		local line = text:sub(lineStart+2,_n)
		lineStart = _n
		blockStart,_w = -1,0
		textTable[#textTable+1] = {[0]=line}
		local textTableLine = textTable[#textTable]
		if line ~= "" then
			while true do	--\t
				local _t = line:find(_t,blockStart+2)
				_t = _t and _t-1 or nil
				local block = line:sub(blockStart+2,_t)
				blockStart = _t
				colorBlockStart = -7
				if block ~= "" then
					while true do	--#RRGGBB
						local _c
						if isColorCoded then
							_c = block:find("#%x%x%x%x%x%x",colorBlockStart+8)
						end
						_c = _c and _c-1 or nil
						local c
						if _c then
							c = "0xFF"..block:sub(_c+2,_c+7)
						end
						local cblock = block:sub(colorBlockStart+8,_c)
						colorBlockStart = _c
						textTableLine[#textTableLine+1] = {cblock,_w,_h,color}
						_w = _w+dxGetTextWidth(cblock,1,"default")
						color = c or color
						if not _c then break end
					end
				end
				_w = _w-_w%tabSpace+tabSpace
				if not _t then break end
			end
		end
		_h = _h+tHei+lineSpace
		if not _n then break end
	end
	return textTable
end]]
--[[
local richTextMeta = {
	insert = function(text,isColorCoded,textSizeX,textSizeY,font)
		while text do

		end
	end,
}
function dgsCreateRichText(defaultTextSizeX,defaultTextSizeY,defaultFont,defaultColor)
	return {
		textSizeX = defaultTextSizeX or 1,
		textSizeY = defaultTextSizeY or 1,
		font = defaultFont or "default",
		color = defaultColor or white,
	}
end

function dgsDrawRichText(buffer,x,y)
	for line=1,#buffer do
		local l = buffer[line]
		for index=1,#l do
			local block = l[index]
			local text,offx,offy,color = block[1],block[2],block[3],block[4]
			dxDrawText(text,x+offx,y+offy,_,_,color)
		end
	end
end
local rt = dgsCreateTextBuffer("123#FF0000123")
addEventHandler("onClientRender",root,function()
	dgsDrawRichText(rt,10,10)
end)]]
--------------------------------Other Utility
function urlEncode(s)
    s = string.gsub(s,"([^%w%.%- ])",function(c)
		return string.format("%%%02X",c:byte())
	end)
    return string.gsub(s," ","+")
end

function urlDecode(s)
    s = string.gsub(s,'%%(%x%x)',function(h)
		return string.char(tonumber(h,16))
	end)
    return s
end

unitList = {
	{"B",8,1024},	--Go down ratio, Go up ratio
	{"KB",1024,1024},
	{"MB",1024,1024},
	{"GB",1024,1024},
}

function getProperUnit(value,unit)
	local cUID = table.find(unitList,unit,1)
	if not cUID then return value,unit end
	local currentUnit = unitList[cUID]
	while(true) do
		if value < 1 then
			if cUID <= 1 then return value,currentUnit[1] end
			value = value * currentUnit[2]
			cUID = cUID-1
			currentUnit = unitList[cUID]
		elseif value > currentUnit[3] then
			if cUID >= #unitList then return value,currentUnit[1] end
			value = value /currentUnit[3]
			cUID = cUID+1
			currentUnit = unitList[cUID]
		else
			return value,currentUnit[1]
		end
	end
end

keyStateMap = {
	lctrl=getKeyState("lctrl"),
	rctrl=getKeyState("rctrl"),
	lshift=getKeyState("lshift"),
	rshift=getKeyState("rshift"),
	lalt=getKeyState("lalt"),
	ralt=getKeyState("ralt"),
}

_getKeyState = getKeyState
function getKeyState(key)
	if keyStateMap[key] ~= nil then
		return keyStateMap[key]
	else
		return _getKeyState(key)
	end
end

addEventHandler("onClientKey",root,function(but,state)
	if keyStateMap[but] ~= nil then
		keyStateMap[but] = state
	end
end)


--Render Target Assigner [Project AI]
--[[
RTState:
	state:
		-1: Use Built-in RT
		0: None
		1: Assigning RT
		2: Assigned RT

Assign Priority:
	If queue items have same priority, smaller first
	If queue items have different priority, high priority first
	Priority is determinated by how many children.
	If RT has already been created but priority is low, delete.
]]
--[[
rtAssignQueue = {}
rtUsing = {}

function dgsPushRTAssignQueue(element,w,h,priority)
	local RTState = dgsElementData[element].RTState or {state=0,RT=nil}
	if RTState.state == 0 then
		RTState.state = 1
		table.insert(rtAssignQueue,{element,w,h,w*h,priority})
	end
	dgsElementData[element].RTState = RTState
end

function dgsGetTotalVideoMemoryForMTA()
	local dxStatus = dxGetStatus()
	return dxStatus.VideoMemoryFreeForMTA+dxStatus.VideoMemoryUsedByFonts+dxStatus.VideoMemoryUsedByTextures+dxStatus.VideoMemoryUsedByRenderTargets
end

function dgsAssignRTQueued(index)
	local element,w,h,size,priority = rtAssignQueue[index][1]
	local RTState = dgsElementData[element].RTState or {state=0,RT=nil,priority=priority}
	local vmRemain = dxGetStatus().VideoMemoryFreeForMTA
	if size < vmRemain then
		if RTState.state == 1 then
			local rt = dxCreateRenderTarget(w,h,true)
			table.remove(rtAssignQueue,index)
			if not rt then
				outputDebugString("[DGS]Failed to create render target for "..dgsGetType(element).." (Expected:"..size.."MB/"..vmRemain.."MB)")
				RTState.state = 0
				return false
			end
			RTState.state = 2
			RTState.RT = rt
			--AssignFor, Render Target, width, height, last used tick
			rtUsing[element] = {element,rt,w,h,0}
			return rtUsing[element]
		end
	end
end

function dgsAssignRT(element,w,h)
	local rt = dxCreateRenderTarget(w,h,true)
	if not rt then
		outputDebugString("[DGS]Failed to create render target for "..dgsGetType(element).." (Expected:"..size.."MB/"..vmRemain.."MB)")
		return false
	end
	--AssignFor, Render Target, width, height, last used tick
	rtUsing[element] = {element,rt,w,h,0}
	return rtUsing[element]
end

function dgsRemoveRT(element)
	local RTState = dgsElementData[element].RTState or {state=0,RT=nil}
	if RTState.state == 1 then
		table.remove(rtAssignQueue,index)
	else
		if isElement(RTState.RT) then
			destroyElement(RTState.RT)
		end
		RTState.RT = nil
	end
	RTState.state = 0
end

function dgsGetRTAssignState(element)
	local RTState = dgsElementData[element].RTState or {state=0,RT=nil}
	return RTState.state
end
]]
--------------------------------DEBUG
local resourceDebugRegistered = {}
local debugContextQueue = {}

function onDGSRemoveImports()
	resourceDebugRegistered[source] = false
end

function onDGSLogImports(resRoot)
	resourceDebugRegistered[resRoot] = true
	removeEventHandler("onClientResourceStop",resRoot,onDGSRemoveImports)
	addEventHandler("onClientResourceStop",resRoot,onDGSRemoveImports,false)
end
addEventHandler("DGSI_onImport",root,onDGSLogImports)
triggerEvent("DGSI_onImport",root,resourceRoot)

function dgsDebugGetContext(resRoot,callBack)
	if resourceDebugRegistered[resRoot] then
		table.insert(debugContextQueue,{resRoot,callBack})
		triggerEvent("DGSI_onDebugRequestContext",resRoot)
		return true
	end
	return false
end

addEventHandler("DGSI_onDebugSendContext",root,function(context)
	if #debugContextQueue > 0 then
		debugContextQueue[1][2](context)
		table.remove(debugContextQueue,1)
	end
end)
dgsLogLuaMemory()
dgsRegisterType("dgs-dxedit","dgsBasic","dgsType2D")
dgsRegisterProperties("dgs-dxedit",{
	alignment = 					{	{ PArg.String, PArg.String }	},
	allowCopy = 					{	PArg.Bool	},
	autoCompleteSkip = 				{	PArg.Bool	},
	bgColor = 						{	PArg.Color	},
	bgColorBlur = 					{	PArg.Color	},
	bgImage = 						{	PArg.Material+PArg.Nil	},
	bgImageBlur = 					{	PArg.Material+PArg.Nil	},
	caretColor = 					{	PArg.Color	},
	caretHeight = 					{	PArg.Number	},
	caretOffset = 					{	PArg.Number	},
	caretStyle = 					{	PArg.Number	},
	caretThick = 					{	PArg.Number	},
	caretWidth = 					{	{ PArg.Number, PArg.Number, PArg.Bool }	},
	clearSelection = 				{	PArg.Bool	},
	enableTabSwitch = 				{	PArg.Bool	},
	font = 							{	PArg.Font+PArg.String	},
	masked = 						{	PArg.Bool	},
	maskText = 						{	PArg.String	},
	maxLength = 					{	PArg.Number	},
	padding = 						{	{ PArg.Number, PArg.Number }	},
	placeHolder = 					{	PArg.String	},
	placeHolderColor = 				{	PArg.Color	},
	placeHolderColorCoded = 		{	PArg.Bool	},
	placeHolderFont = 				{	PArg.Font	},
	placeHolderIgnoreRenderTarget = {	PArg.Bool	},
	placeHolderOffset = 			{	{ PArg.Number, PArg.Number }	},
	placeHolderVisibleWhenFocus = 	{	PArg.Bool	},
	readOnly = 						{	PArg.Bool	},
	readOnlyCaretShow = 			{	PArg.Bool	},
	selectColorBlur = 				{	PArg.Color	},
	selectColor = 					{	PArg.Color	},
	shadow = 						{	{ PArg.Number, PArg.Number, PArg.Color, PArg.Number+PArg.Bool+PArg.Nil, PArg.Font+PArg.Nil }, PArg.Nil	},
	text = 							{	PArg.Text	},
	textColor = 					{	PArg.Color	},
	textSize = 						{	{ PArg.Number, PArg.Number }	},
	typingSound = 					{	PArg.String	},
	typingSoundVolume = 			{	PArg.Number	},
})
--Dx Functions
local dxDrawLine = dxDrawLine
local dxDrawImage = dxDrawImage
local dgsDrawText = dgsDrawText
local dxGetFontHeight = dxGetFontHeight
local dxDrawRectangle = dxDrawRectangle
local dxSetRenderTarget = dxSetRenderTarget
local dxGetTextWidth = dxGetTextWidth
local dxSetBlendMode = dxSetBlendMode
local __dxDrawImage = __dxDrawImage
local dgsCreateRenderTarget = dgsCreateRenderTarget
--DGS Functions
local dgsSetType = dgsSetType
local dgsSetParent = dgsSetParent
local dgsSetData = dgsSetData
local dgsAttachToTranslation = dgsAttachToTranslation
local calculateGuiPositionSize = calculateGuiPositionSize
local dgsAttachToAutoDestroy = dgsAttachToAutoDestroy
local applyColorAlpha = applyColorAlpha
--Utilities
local isConsoleActive = isConsoleActive
local isMainMenuActive = isMainMenuActive
local isChatBoxInputActive = isChatBoxInputActive
local getKeyState = getKeyState
local dgsTriggerEvent = dgsTriggerEvent
local addEventHandler = addEventHandler
local createElement = createElement
local assert = assert
local tonumber = tonumber
local tostring = tostring
local type = type
local mathFloor = math.floor
local utf8Sub = utf8.sub
local utf8Len = utf8.len
local utf8Find = utf8.find
local utf8Gsub = utf8.gsub
local utf8Lower = utf8.lower
local utf8GetCharType = utf8.getCharType
local strRep = string.rep
local tableInsert = table.insert
local tableRemove = table.remove
local strChar = string.char
local mathMin = math.min
local mathMax = math.max
----Initialize
function dgsGlobalEditDestroyDetector(oldGlobalEdit)
	outputDebugString("DGS Global Edit has been destroyed by external resource ("..(sourceResource and getResourceName(sourceResource) or "Unknown").."), recreating",1)
	local dgsEdit = dgsElementData[oldGlobalEdit].linkedDxEdit
	dgsInitializeGlobalEdit()
	dgsElementData[GlobalEdit].linkedDxEdit = dgsEdit
end

function dgsInitializeGlobalEdit()
	if not isElement(GlobalEditParent) then
		GlobalEditParent = guiCreateLabel(-1,-1,0,0,"",true)
	end
	if not isElement(GlobalEdit) then
		GlobalEdit = guiCreateEdit(0,0,1,1,"",true,GlobalEditParent)
		dgsSetData(GlobalEdit,"linkedDxEdit",nil)
		addEventHandler("onClientGUIBlur",GlobalEdit,function()
			local dgsEdit = dgsElementData[source].linkedDxEdit
			if isElement(dgsEdit) and dgsIsFocused(dgsEdit) then
				dgsBlur(dgsEdit)
			end
		end,false)
		addEventHandler("onClientGUIAccepted",GlobalEdit,function()
			local dgsEdit = dgsElementData[source].linkedDxEdit
			if dgsGetType(dgsEdit) == "dgs-dxedit" then
				dgsTriggerEvent("onDgsEditAccepted",dgsEdit,dgsEdit)
			end
		end,true)
		addEventHandler("onClientGUIChanged",GlobalEdit,function()
			if getElementType(GlobalEdit) == "gui-edit" then
				local dgsEdit = dgsElementData[GlobalEdit].linkedDxEdit
				if isElement(dgsEdit) then
					local text = guiGetText(GlobalEdit)
					local eleData = dgsElementData[dgsEdit]
					local cool = eleData.CoolTime
					if #text ~= 0 then
						if not cool then
							if not eleData.readOnly then
								local caretPos = eleData.caretPos
								local selectFrom = eleData.selectFrom
								if selectFrom-caretPos ~= 0 then
									dgsEditReplaceText(dgsEdit,caretPos,selectFrom,text)
								else
									handleDxEditText(dgsEdit,text,true)
								end
							end
							eleData.CoolTime = true
							guiSetText(GlobalEdit,"")
							eleData.CoolTime = false
						end
					end
				end
			end
		end,true)
		addEventHandler("onClientElementDestroy",GlobalEdit,dgsGlobalEditDestroyDetector,false)
	end
end
dgsInitializeGlobalEdit()
local splitChar = "\r\n"
local splitChar2 = "\n"
local editsCount = 1
local autoCompleteParameterFunction = {}
----
function dgsCreateEdit(...)
	local sRes = sourceResource or resource
	local x,y,w,h,text,relative,parent,textColor,scaleX,scaleY,bgImage,bgColor
	if select("#",...) == 1 and type(select(1,...)) == "table" then
		local argTable = ...
		x = argTable.x or argTable[1]
		y = argTable.y or argTable[2]
		w = argTable.width or argTable.w or argTable[3]
		h = argTable.height or argTable.h or argTable[4]
		text = argTable.text or argTable.txt or argTable[5]
		relative = argTable.relative or argTable.rlt or argTable[6]
		parent = argTable.parent or argTable.p or argTable[7]
		textColor = argTable.textColor or argTable[8]
		scaleX = argTable.scaleX or argTable[9]
		scaleY = argTable.scaleY or argTable[10]
		bgImage = argTable.bgImage or argTable[11]
		bgColor = argTable.bgColor or argTable[12]
	else
		x,y,w,h,text,relative,parent,textColor,scaleX,scaleY,bgImage,bgColor = ...
	end
	if not(type(x) == "number") then error(dgsGenAsrt(x,"dgsCreateEdit",1,"number")) end
	if not(type(y) == "number") then error(dgsGenAsrt(y,"dgsCreateEdit",2,"number")) end
	if not(type(w) == "number") then error(dgsGenAsrt(w,"dgsCreateEdit",3,"number")) end
	if not(type(h) == "number") then error(dgsGenAsrt(h,"dgsCreateEdit",4,"number")) end
	if relative then 
		if x > 100 or x < -100 then error(dgsGenAsrt(x,"dgsCreateEdit",1,"float between [0, 1]")) end
		if y > 100 or y < -100 then error(dgsGenAsrt(y,"dgsCreateEdit",2,"float between [0, 1]")) end
		if w > 10 or w < -10 then error(dgsGenAsrt(w,"dgsCreateEdit",3,"float between [0, 1]")) end
		if h > 10 or h < -10 then error(dgsGenAsrt(h,"dgsCreateEdit",4,"float between [0, 1]")) end
	end
	text = tostring(text or "")
	local edit = createElement("dgs-dxedit")
	dgsSetType(edit,"dgs-dxedit")

	local res = sRes ~= resource and sRes or "global"
	local style = styleManager.styles[res]
	local using = style.using
	style = style.loaded[using]

	local sStyle = style.edit
	local textSizeX,textSizeY = tonumber(scaleX) or sStyle.textSize[1], tonumber(scaleY) or sStyle.textSize[2]
	dgsElementData[edit] = {
		text = "",
		bgColor = bgColor or sStyle.bgColor,
		bgImage = bgImage or dgsCreateTextureFromStyle(using,res,sStyle.bgImage),
		bgColorBlur = sStyle.bgColorBlur,
		bgImageBlur = dgsCreateTextureFromStyle(using,res,sStyle.bgImageBlur),
		textSize = {textSizeX,textSizeY},
		textColor = textColor or sStyle.textColor,
		caretPos = 0,
		selectFrom = 0,
		masked = false,
		maskText = sStyle.maskText,
		showPos = 0,
		placeHolder = sStyle.placeHolder,
		placeHolderVisibleWhenFocus = false,
		placeHolderColor = sStyle.placeHolderColor,
		placeHolderColorCoded = sStyle.placeHolderColorCoded,
		placeHolderOffset = sStyle.placeHolderOffset,
		placeHolderTextSize = sStyle.placeHolderTextSize,
		placeHolderIgnoreRenderTarget = sStyle.placeHolderIgnoreRenderTarget,
		padding = sStyle.padding,
		alignment = {"left","center"},
		caretStyle = sStyle.caretStyle,
		caretThick = sStyle.caretThick,
		caretOffset = sStyle.caretOffset,
		caretColor = sStyle.caretColor,
		caretHeight = sStyle.caretHeight, --For caretStyle 0
		caretWidth = {1,8,true}, --For caretStyle 1, {1,true}: textSize * 8   or {10,false}: 10 pixels
		readOnly = false,
		readOnlyCaretShow = false,
		clearSelection = true,
		enableTabSwitch = true,
		clearSwitchPos = false,
		lastSwitchPosition = -1,
		underlineOffset = 0,
		lockView = false,
		allowCopy = true,
		shadow = nil,
		autoCompleteShow = false,
		autoCompleteTextColor = nil,
		autoCompleteSkip = false,
		autoCompleteCount = 0,
		autoComplete = {},
		autoCompleteConfirmKey = "tab",
		selectColor = sStyle.selectColor,
		selectColorBlur = sStyle.selectColorBlur,
		historyMaxRecords = 100,
		enableRedoUndoRecord = true,
		undoHistory = {},
		redoHistory = {},
		typingSound = sStyle.typingSound,
		typingSoundVolume = sStyle.typingSoundVolume,
		maxLength = 0x3FFFFFFF,
		--rtl = nil,	--nil: auto; false:disabled; true: enabled
		insertMode = false,
		editCounts = editsCount, --Tab Switch
		updateRTNextFrame = true,

		renderBuffer = {
			placeHolderState = false,
			parentAlphaLast = false,
			isFocused = false,
		},
	}
	dgsSetParent(edit,parent,true,true)
	editsCount = editsCount+1
	dgsAttachToTranslation(edit,resourceTranslation[sRes])
	calculateGuiPositionSize(edit,x,y,relative or false,w,h,relative or false,true)
	dgsApplyGeneralProperties(edit,sRes)
	handleDxEditText(edit,text,false,true)
	dgsEditSetCaretPosition(edit,utf8Len(text))
	dgsAddEventHandler("onDgsTextChange",edit,"dgsEditCheckAutoComplete",false)
	dgsAddEventHandler("onDgsMouseMultiClick",edit,"dgsEditCheckMultiClick",false)
	dgsAddEventHandler("onDgsEditPreSwitch",edit,"dgsEditCheckPreSwitch",false)
	dgsAddEventHandler("onDgsFocus",edit,"dgsEditFocus",false)
	dgsAddEventHandler("onDgsBlur",edit,"dgsEditBlur",false)
	onDGSElementCreate(edit,sRes)
	dgsEditRecreateRenderTarget(edit,true)
	return edit
end

function dgsEditRecreateRenderTarget(edit,lateAlloc)
	local eleData = dgsElementData[edit]
	if isElement(eleData.bgRT) then destroyElement(eleData.bgRT) end
	if lateAlloc then
		dgsSetData(edit,"retrieveRT",true)
	else
		local padding = eleData.padding
		local width,height = eleData.absSize[1]-padding[1]*2,eleData.absSize[2]-padding[2]*2
		width,height = width-width%1,height-height%1
		local bgRT,err = dgsCreateRenderTarget(width,height,true,edit)
		if bgRT ~= false then
			dgsAttachToAutoDestroy(bgRT,edit,-1)
		else
			outputDebugString(err,2)
		end
		dgsSetData(edit,"bgRT",bgRT)
		dgsSetData(edit,"retrieveRT",nil)
	end
end

function dgsEditFocus()
	resetTimer(MouseData.EditMemoTimer)
	MouseData.EditMemoCursor = true
	guiFocus(GlobalEdit)
	dgsElementData[GlobalEdit].linkedDxEdit = source
end

function dgsEditBlur()
	guiBlur(GlobalEdit)
	if not dgsElementData[GlobalEdit] then dgsElementData[GlobalEdit] = {} end
	dgsElementData[GlobalEdit].linkedDxEdit = nil
end

function dgsEditFocusFnc(source)
	resetTimer(MouseData.EditMemoTimer)
	MouseData.EditMemoCursor = true
	guiFocus(GlobalEdit)
	dgsElementData[GlobalEdit].linkedDxEdit = source
end

function dgsEditBlurFnc(source)
	guiBlur(GlobalEdit)
	if not dgsElementData[GlobalEdit] then dgsElementData[GlobalEdit] = {} end
	dgsElementData[GlobalEdit].linkedDxEdit = nil
end

function dgsEditCheckMultiClick(button,state,x,y,times)
	if state == "down" then
		local mouseButtons = dgsElementData[source].mouseButtons
		local mouseClicked
		if mouseButtons then
			if button == "left" then
				mouseClicked = mouseButtons[1]
			elseif button == "middle" then
				mouseClicked = mouseButtons[2]
			elseif button == "right" then
				mouseClicked = mouseButtons[3]
			end
		else
			mouseClicked = button == "left"
		end
		if not mouseClicked then return end

		if times== 1 then
			local shift = getKeyState("lshift") or getKeyState("rshift")
			local pos,side = searchEditMousePosition(source,x)
			dgsEditSetCaretPosition(source,pos,shift)
		elseif times == 2 then
			local pos,side = searchEditMousePosition(source,x)
			local text = dgsElementData[source].text
			local s,e = dgsSearchFullWordType(text,pos,side)
			dgsEditSetCaretPosition(source,s)
			dgsEditSetCaretPosition(source,e,true)
		elseif times == 3 then
			dgsEditSetCaretPosition(source,_)
			dgsEditSetCaretPosition(source,0,true)
		end
	end
end
--[[
function dgsEditACCompare(a, b)
	if not a or not b then return false end
	if a[1] < b[1] then return true end
    if a[2] and not b[2] then return true end
	return false
end
]]
function dgsEditACCompare(a, b)
    if not a or not b then return false end
    if a[1] < b[1] then return true end
    if a[1] > b[1] then return false end
    return a[2] and not b[2]
end

function dgsEditCheckAutoComplete()
	local eleData = dgsElementData[source]
	local text = eleData.text
	if eleData.masked then rndBuf.maskedText = strRep(eleData.maskText,utf8Len(text)) end	--Process Masked Text on text change
	if not eleData.autoCompleteSkip and eleData.autoCompleteCount ~= 0 then
		local autoCompleteResult = {}
		local autoCompleteShow = eleData.autoCompleteShow or {}
		if text ~= "" then
			local currentStart = 0
			local acTable = eleData.autoComplete
			local foundAC = {}
			local isSensitive
			--Check Raw Text
			local lowerTextRaw = utf8Lower(text)
			local textLenRaw = utf8Len(text)
			for k,v in pairs(acTable) do
				local isAdvanced = type(v) == "table"
				if not isAdvanced then
					isSensitive = v
					local _inputAC = utf8Sub(k,1,textLenRaw)
					local textAutoComplete = isSensitive and _inputAC or utf8Lower(_inputAC)
					local textInputRaw = isSensitive and text or lowerTextRaw
					
					if textInputRaw == textAutoComplete then
						foundAC[#foundAC+1] = {k,true}
					end
				end
			end


			local textTable = string.split(text," ")
			local lowerText = utf8Lower(textTable[1])
			local textLen = utf8Len(textTable[1])
			autoCompleteResult[1] = textTable[1]
			for k,v in pairs(acTable) do
				local isAdvanced = type(v) == "table"
				if isAdvanced then
					isSensitive = v[1]
				else
					isSensitive = v
				end
				local _inputAC = utf8Sub(k,1,textLen)
				local textAutoComplete = isSensitive and _inputAC or utf8Lower(_inputAC)
				local textInput = isSensitive and textTable[1] or lowerText
				if textInput == textAutoComplete then
					foundAC[#foundAC+1] = {k}
				end
			end
			currentStart = currentStart+textLen+1
			table.sort(foundAC,dgsEditACCompare)
			foundACBestMatch = foundAC[1]
			if foundACBestMatch then
				if foundACBestMatch[2] then
					autoCompleteResult[1] = text..utf8Sub(foundACBestMatch[1],textLenRaw+1)
				else
					local spaceStartPos = utf8Find(foundACBestMatch[1]," ",textLen+1)
					autoCompleteResult[1] = textTable[1]..utf8Sub(foundACBestMatch[1],textLen+1,(spaceStartPos or utf8Len(foundACBestMatch[1])))
					if #textTable == 1 then
						for i=2,#acTable[foundACBestMatch[1]] do
							autoCompleteResult[i] = acTable[foundACBestMatch[1]][i]
						end
					else
						for i=2,#textTable do
							local textParam = textTable[i]
							local paramLen = utf8Len(textParam)
							autoCompleteResult[i] = textParam
							if eleData.caretPos >= currentStart and eleData.caretPos <= currentStart+paramLen+1 then
								local acParamFunctionName = type(acTable[foundACBestMatch[1]]) == "table" and acTable[foundACBestMatch[1]][i]
								if acParamFunctionName then
									local acParamFunction = autoCompleteParameterFunction[acParamFunctionName] and autoCompleteParameterFunction[acParamFunctionName][1] or function(input)
										if input:lower() == acParamFunctionName:sub(1,input:len()):lower() then
											return acParamFunctionName
										end
									end
									local fullParam = acParamFunction(textParam)
									if fullParam then
										autoCompleteResult[i] = textParam..utf8Sub(fullParam,paramLen+1)
									end
								end
							end
							currentStart = currentStart+paramLen+1
						end
					end
				end
			else
				autoCompleteShow.result = ""
			end
		end
		autoCompleteShow.result = table.concat(autoCompleteResult," ")
		eleData.updateRTNextFrame = true
		dgsSetData(source,"autoCompleteShow",autoCompleteShow)
	end
end

function dgsEditCheckPreSwitch(isGoPrevious)
	if not wasEventCancelled() then
		if not dgsElementData[source].enableTabSwitch then return end
		local id = dgsElementData[source].editCounts
		if not id then return end
		local parent = dgsElementData[source].parent
		local theTable = isElement(parent) and dgsElementData[parent].children or (dgsElementData[source].alwaysOnBottom and BottomRootTable or CenterRootTable)
		local theResult
		if isGoPrevious then
			local Previous,theLast
			for i=1,#theTable do while(true) do
				local newEdit = theTable[i]
				if dgsGetType(newEdit) ~= "dgs-dxedit" then break end	--First it is an edit
				local eleData = dgsElementData[newEdit]
				if not eleData.enabled then break end  --is enabled
				if not eleData.visible then break end  --is visible
				if eleData.readOnly then break end --is editable
				if not eleData.enableTabSwitch then break end --is tab key switch enabled
				local prevIndex = eleData.editCounts
				if not prevIndex then break end --has index  
				if id == prevIndex then break end	--not me
				if prevIndex > id then
					theLast = theLast and (dgsElementData[theLast].editCounts < prevIndex and newEdit or theLast) or newEdit
				else
					Previous = Previous and (dgsElementData[Previous].editCounts < prevIndex and newEdit or Previous) or newEdit
				end
				break
			end end
			theResult = Previous or theLast
		else
			local Next,theFirst
			for i=1,#theTable do while(true) do
				local newEdit = theTable[i]
				if dgsGetType(newEdit) ~= "dgs-dxedit" then break end	--First it is an edit
				local eleData = dgsElementData[newEdit]
				if not eleData.enabled then break end  --is enabled
				if not eleData.visible then break end  --is visible
				if eleData.readOnly then break end --is editable
				if not eleData.enableTabSwitch then break end --is tab key switch enabled
				local nextIndex = eleData.editCounts
				if not nextIndex then break end --has index  
				if id == nextIndex then break end	--not me
				if nextIndex < id then
					theFirst = theFirst and (dgsElementData[theFirst].editCounts > nextIndex and newEdit or theFirst) or newEdit
				else
					Next = Next and (dgsElementData[Next].editCounts > nextIndex and newEdit or Next) or newEdit
				end
				break
			end end
			theResult = Next or theFirst
		end
		if theResult then
			if dgsElementData[theResult].clearSwitchPos then
				dgsEditSetCaretPosition(theResult,utf8Len(dgsElementData[theResult].text or ""))
			end
			dgsBringToFront(theResult)
			dgsTriggerEvent("onDgsEditSwitched",theResult,source)
		end
	end
end

function dgsEditSetMasked(edit,masked)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetMasked",1,"dgs-dxedit")) end
	return dgsSetData(edit,"masked",masked and true or false)
end

function dgsEditGetMasked(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetMasked",1,"dgs-dxedit")) end
	return dgsElementData[edit].masked
end

function dgsEditMoveCaret(edit,offset,selectText)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditMoveCaret",1,"dgs-dxedit")) end
	if not(type(offset) == "number") then error(dgsGenAsrt(offset,"dgsEditMoveCaret",2,"number")) end
	local eleData = dgsElementData[edit]
	local text = eleData.text
	local textLen = utf8Len(text)
	if eleData.masked then
		text = strRep(eleData.maskText,textLen)
	end
	local pos = eleData.caretPos+mathFloor(offset)
	if pos < 0 then
		pos = 0
	elseif pos > textLen then
		pos = textLen
	end
	dgsSetData(edit,"caretPos",pos)
	local isReadOnlyShow = true
	if eleData.readOnly then
		isReadOnlyShow = eleData.readOnlyCaretShow
	end
	if not selectText or not isReadOnlyShow then
		dgsSetData(edit,"selectFrom",pos)
	end
	dgsEditAlignmentShowPosition(edit,text)
	resetTimer(MouseData.EditMemoTimer)
	MouseData.EditMemoCursor = true
	return true
end

function dgsEditSetCaretPosition(edit,pos,doSelect)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetCaretPosition",1,"dgs-dxedit")) end
	if not(type(pos) == "number" or pos == nil) then error(dgsGenAsrt(pos,"dgsEditSetCaretPosition",2,"nil/number")) end
	local eleData = dgsElementData[edit]
	local text = eleData.text
	local textLen = utf8Len(text)
	if eleData.masked then
		text = strRep(eleData.maskText,textLen)
	end
	if not pos or pos > textLen then
		pos = textLen
	elseif pos < 0 then
		pos = 0
	end
	dgsSetData(edit,"caretPos",mathFloor(pos))
	if not doSelect then
		dgsSetData(edit,"selectFrom",mathFloor(pos))
	end
	dgsEditAlignmentShowPosition(edit,text)
	resetTimer(MouseData.EditMemoTimer)
	MouseData.EditMemoCursor = true
	return true
end

function dgsEditGetCaretPosition(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetCaretPosition",1,"dgs-dxedit")) end
	return dgsElementData[edit].caretPos
end

function dgsEditSetCaretStyle(edit,style)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetCaretStyle",1,"dgs-dxedit")) end
	if not(type(style) == "number") then error(dgsGenAsrt(style,"dgsEditSetCaretStyle",2,"number")) end
	return dgsSetData(edit,"caretStyle",style)
end

function dgsEditGetCaretStyle(edit,style)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetCaretStyle",1,"dgs-dxedit")) end
	return dgsElementData[edit].caretStyle
end

function dgsEditSetMaxLength(edit,maxLength,nonTextCut)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetMaxLength",1,"dgs-dxedit")) end
	if not(type(maxLength) == "number") then error(dgsGenAsrt(maxLength,"dgsEditSetMaxLength",2,"number")) end
	if not nonTextCut then
		local text = dgsElementData[edit].text
		dgsEditDeleteText(edit,maxLength,utf8Len(text),true)
	end
	return dgsSetData(edit,"maxLength",maxLength)
end

function dgsEditGetMaxLength(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetMaxLength",1,"dgs-dxedit")) end
	return dgsElementData[edit].maxLength
end

function dgsEditSetReadOnly(edit,state)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetReadOnly",1,"dgs-dxedit")) end
	return dgsSetData(edit,"readOnly",state and true or false)
end

function dgsEditGetReadOnly(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetReadOnly",1,"dgs-dxedit")) end
	return dgsElementData[edit].readOnly
end

function dgsEditSetTextFilter(edit,str)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetTextFilter",1,"dgs-dxedit")) end
	if type(str) == "string" then
		dgsSetData(edit,"textFilter",str)
	else
		dgsSetData(edit,"textFilter",nil)
	end
	local eleData = dgsElementData[edit]

	local style = styleManager.styles[eleData.resource or "global"]
	style = style.loaded[style.using]
	local font = eleData.font or style.edit.font or style.systemFontElement

	local textSize = eleData.textSize
	local index = dgsEditGetCaretPosition(edit,true)
	local textFilter = str or ""
	local oldText = eleData.text
	local text = utf8Gsub(eleData.text,textFilter,"")
	local textLen = utf8Len(text)
	eleData.text = text
	if eleData.masked then
		text = strRep(eleData.maskText,utf8Len(text))
	end
	eleData.textFontLen = dxGetTextWidth(text,textSize[1],font)
	if index >= textLen then
		dgsEditSetCaretPosition(edit,textLen)
	end
	dgsSetData(edit,"undoHistory",{})
	dgsSetData(edit,"redoHistory",{})
	eleData.updateRTNextFrame = true
	dgsTriggerEvent("onDgsTextChange",edit,oldText)
end

function dgsEditInsertText(edit,index,text)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditInsertText",1,"dgs-dxedit")) end
	if not(type(index) == "number") then error(dgsGenAsrt(index,"dgsEditInsertText",2,"number")) end
	return handleDxEditText(edit,tostring(text),true,index)
end

function dgsEditReplaceText(edit,fromIndex,toIndex,text,noAffectCaret,historyRecState)
	local index = mathMin(fromIndex,toIndex)
	local prevText = dgsElementData[edit].text
	local deletedText = dgsEditDeleteText(edit,fromIndex,toIndex,noAffectCaret,0)
	local textIndex,textLength = handleDxEditText(edit,text,true,noAffectCaret,index,0)
	local caretPos = dgsEditGetCaretPosition(edit)
	if dgsElementData[edit].enableRedoUndoRecord then
		historyRecState = historyRecState or 1
		if historyRecState ~= 0 then
			return dgsEditSaveHistory(edit,historyRecState,3,1,mathMin(fromIndex,toIndex),textLength or utf8Len(text),deletedText)
		end
	end
	return true
end

function dgsEditDeleteText(edit,fromIndex,toIndex,noAffectCaret,historyRecState)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditDeleteText",1,"dgs-dxedit")) end
	if not(type(fromIndex) == "number") then error(dgsGenAsrt(fromIndex,"dgsEditDeleteText",2,"number")) end
	if not(type(toIndex) == "number") then error(dgsGenAsrt(toIndex,"dgsEditDeleteText",3,"number")) end
	local eleData = dgsElementData[edit]
	local text = eleData.text
	local oldText = text
	local textLen = utf8Len(text)
	local isMask = eleData.masked
	fromIndex = (fromIndex < 0 and 0) or (fromIndex > textLen and textLen) or fromIndex
	toIndex = (toIndex < 0 and 0) or (toIndex > textLen and textLen) or toIndex
	if fromIndex > toIndex then
		fromIndex,toIndex = toIndex,fromIndex
	end
	local _deletedText = utf8Sub(text,fromIndex+1,toIndex)
	local deletedText = _deletedText
	if isMask then
		deletedText = strRep(eleData.maskText,utf8Len(_deletedText))
	end

	local style = styleManager.styles[eleData.resource or "global"]
	style = style.loaded[style.using]
	local font = eleData.font or style.edit.font or style.systemFontElement

	local deleted = dxGetTextWidth(deletedText,eleData.textSize[1],font)
	text = utf8Sub(text,1,fromIndex)..utf8Sub(text,toIndex+1)
	eleData.text = text
	if not noAffectCaret then
		if eleData.caretPos >= fromIndex then
			dgsEditSetCaretPosition(edit,fromIndex)
		end
	end
	if eleData.enableRedoUndoRecord then
		historyRecState = historyRecState or 1
		if historyRecState ~= 0 and toIndex-fromIndex ~= 0 then
			dgsEditSaveHistory(edit,historyRecState,1,toIndex-fromIndex == 1 and 1 or 2,fromIndex,_deletedText)
		end
	end
	local showPos = eleData.showPos
	if showPos > 0 then
		showPos = showPos - deleted
		if showPos < 0 then showPos = 0 end
	else
		showPos = showPos + deleted
		if showPos > 0 then showPos = 0 end
	end
	dgsSetData(edit,"showPos",showPos-showPos%1)
	if eleData.masked then
		text = strRep(eleData.maskText,utf8Len(text))
	end

	eleData.textFontLen = dxGetTextWidth(text,eleData.textSize[1],font)
	eleData.updateRTNextFrame = true
	dgsTriggerEvent("onDgsTextChange",edit,oldText)
	return deletedText
end

function dgsEditClearText(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditClearText",1,"dgs-dxedit")) end
	local oldText = dgsElementData[edit].text
	dgsElementData[edit].text = ""
	dgsSetData(edit,"caretPos",0)
	dgsSetData(edit,"selectFrom",0)
	dgsElementData[edit].textFontLen = 0
	dgsElementData[edit].updateRTNextFrame = true
	dgsTriggerEvent("onDgsTextChange",edit,oldText)
	return true
end

function dgsEditGetPartOfText(edit,fromIndex,toIndex,delete)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetPartOfText",1,"dgs-dxedit")) end
	local text = dgsElementData[edit].text
	local textLen = utf8Len(text)
	fromIndex,toIndex = fromIndex or 0,toIndex or textLen
	fromIndex = (fromIndex < 0 and 0) or (fromIndex > textLen and textLen) or fromIndex
	toIndex = (toIndex < 0 and 0) or (toIndex > textLen and textLen) or toIndex
	if fromIndex > toIndex then
		local temp = fromIndex
		fromIndex = toIndex
		toIndex = temp
	end
	if delete then
		dgsEditDeleteText(edit,fromIndex,toIndex)
	end
	return utf8Sub(text,fromIndex+1,toIndex)
end

function dgsEditSetHorizontalAlign(edit,align)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetHorizontalAlign",1,"dgs-dxedit")) end
	if not HorizontalAlign[align] then error(dgsGenAsrt(align,"dgsEditSetHorizontalAlign",2,"string","left/center/right")) end
	local alignment = dgsElementData[edit].alignment
	return dgsSetData(edit,"alignment",{align,alignment[2]})
end

function dgsEditSetVerticalAlign(edit,align)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetVerticalAlign",1,"dgs-dxedit")) end
	if not VerticalAlign[align] then error(dgsGenAsrt(align,"dgsEditSetVerticalAlign",2,"string","top/center/bottom")) end
	local alignment = dgsElementData[edit].alignment
	return dgsSetData(edit,"alignment",{alignment[1],align})
end

function dgsEditGetHorizontalAlign(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetHorizontalAlign",1,"dgs-dxedit")) end
	local alignment = dgsElementData[edit].alignment
	return alignment[1]
end

function dgsEditGetVerticalAlign(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetVerticalAlign",1,"dgs-dxedit")) end
	local alignment = dgsElementData[edit].alignment
	return alignment[2]
end

function dgsEditSetUnderlined(edit,state)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetUnderlined",1,"dgs-dxedit")) end
	return dgsSetData(edit,"underline",state and true or false)
end

function dgsEditGetUnderlined(edit,state)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetUnderlined",1,"dgs-dxedit")) end
	return dgsElementData[edit].underline
end

-----------------Internal Functions
function configEdit(edit)
	local eleData = dgsElementData[edit]
	dgsEditRecreateRenderTarget(edit,true)
	local oldPos = dgsEditGetCaretPosition(edit)
	dgsEditSetCaretPosition(edit,0)
	dgsEditSetCaretPosition(edit,oldPos)
	eleData.updateRTNextFrame = true
end

function resetEdit(x,y)
	local dgsEdit = MouseData.focused
	if dgsGetType(dgsEdit) == "dgs-dxedit" then
		local mouseButtons = dgsElementData[dgsEdit].mouseButtons
		local clickedEle
		if mouseButtons and not mouseButtons[1] then
			clickedEle = (mouseButtons[2] and MouseData.click.right) or (mouseButtons[3] and MouseData.click.middle)
		else
			clickedEle = MouseData.click.left
		end
		if dgsEdit == clickedEle then
			local pos = searchEditMousePosition(dgsEdit,MouseData.cursorPos[1] or x*sW)
			dgsEditSetCaretPosition(dgsEdit,pos,true)
		end
	end
end
addEventHandler("onClientCursorMove",root,resetEdit)

function searchEditMousePosition(edit,posx)
	local eleData = dgsElementData[edit]
	local text
	--[[if eleData.isRTL then
		text = eleData.text:reverse()
	else
		text = eleData.text
	end]]
	text = eleData.text
	local sfrom,sto = 0,utf8Len(text)
	if eleData.masked then
		text = strRep(eleData.maskText,sto)
	end
	local style = styleManager.styles[eleData.resource or "global"]
	style = style.loaded[style.using]
	local font = eleData.font or style.edit.font or style.systemFontElement

	local txtSizX = eleData.textSize[1]
	local size = eleData.absSize
	local offset = eleData.showPos
	local x = dgsGetPosition(edit,false,true)
	local alignment = eleData.alignment
	local padding = eleData.padding
	local pos
	local alllen = eleData.textFontLen
	if alignment[1] == "left" then
		pos = posx-x-offset-padding[1]
	elseif alignment[1] == "center" then
		local sx,sy = eleData.absSize[1],eleData.absSize[2]
		pos = (alllen-size[1]-offset)*0.5-x+posx
	elseif alignment[1] == "right" then
		pos = alllen-(size[1]+x-posx-padding[1]-offset)
	end
	local templen = 0
	for i=1,sto do
		local stoSfrom_Half = (sto+sfrom)*0.5
		stoSfrom_Half = stoSfrom_Half-stoSfrom_Half%1
		local strlen = dxGetTextWidth(utf8Sub(text,sfrom+1,stoSfrom_Half),txtSizX,font)
		local len1 = strlen+templen
		if pos < len1 then
			sto = stoSfrom_Half
		elseif pos > len1 then
			sfrom = stoSfrom_Half
			templen = dxGetTextWidth(utf8Sub(text,0,sfrom),txtSizX,font)
			start = len1
		elseif pos == len1 then
			start = len1
			sfrom = stoSfrom_Half
			sto = sfrom
			templen = dxGetTextWidth(utf8Sub(text,0,sfrom),txtSizX,font)
		end
		if sto-sfrom <= 10 then
			break
		end
	end
	local start = dxGetTextWidth(utf8Sub(text,0,sfrom),txtSizX,font)
	local lastWidth
	for i=sfrom,sto do
		local Next = dxGetTextWidth(utf8Sub(text,i+1,i+1),txtSizX,font)*0.5
		local offsetR = Next+start
		local Last = lastWidth or dxGetTextWidth(utf8Sub(text,i,i),txtSizX,font)*0.5
		lastWidth = Next
		local offsetL = start-Last
		if i <= sfrom and pos <= offsetL then
			return sfrom,1
		elseif i >= sto and pos >= offsetR then
			return sto,-1
		elseif pos >= offsetL and pos <= offsetR then
			return i,pos-start < 0 and -1 or 1
		end
		start = start + Next*2
	end
	return -1,0
end

function dgsEditAlignmentShowPosition(edit,text)
	local eleData = dgsElementData[edit]

	local style = styleManager.styles[eleData.resource or "global"]
	style = style.loaded[style.using]
	local font = eleData.font or style.edit.font or style.systemFontElement

	local alignment = eleData.alignment
	local sx = eleData.absSize[1]
	local showPos = eleData.showPos
	local padding = eleData.padding
	local pos = eleData.caretPos
	local isMask = eleData.masked
	if isMask then
		text = strRep(eleData.maskText,utf8Len(text))
	end
	if alignment[1] == "left" then
		local nowLen = dxGetTextWidth(utf8Sub(text,0,pos),eleData.textSize[1],font)
		if nowLen+showPos > sx-padding[1]*2 then
			dgsSetData(edit,"showPos",sx-padding[1]*2-nowLen)
		elseif nowLen+showPos < 0 then
			dgsSetData(edit,"showPos",-nowLen)
		end
	elseif alignment[1] == "right" then
		local nowLen = dxGetTextWidth(utf8Sub(text,pos+1),eleData.textSize[1],font)
		if nowLen+showPos > sx-padding[1]*2 then
			dgsSetData(edit,"showPos",sx-padding[1]*2-nowLen)
		elseif nowLen+showPos < 0 then
			dgsSetData(edit,"showPos",-nowLen)
		end
	elseif alignment[1] == "center" then
		local __width = eleData.textFontLen
		local nowLen = dxGetTextWidth(utf8Sub(text,0,pos),eleData.textSize[1],font)
		local checkCaret = sx*0.5+nowLen-__width*0.5+showPos*0.5
		if sx*0.5+nowLen-__width*0.5+showPos*0.5-padding[1] > sx-padding[1]*2 then
			dgsSetData(edit,"showPos",(sx*0.5-padding[1]-nowLen+__width*0.5)*2)
		elseif sx*0.5+nowLen-__width*0.5+showPos*0.5-padding[1] < 0 then
			dgsSetData(edit,"showPos",(padding[1]-sx*0.5-nowLen+__width*0.5)*2)
		end
	end
end

function handleDxEditText(edit,text,noclear,noAffectCaret,index,historyRecState)
	local eleData = dgsElementData[edit]
	local textData = eleData.text
	local oldText = textData
	local maxLength = eleData.maxLength
	if not noclear then
		eleData.text = ""
		textData = eleData.text
		dgsSetData(edit,"caretPos",0)
		dgsSetData(edit,"selectFrom",0)
	end

	local style = styleManager.styles[eleData.resource or "global"]
	style = style.loaded[style.using]
	local font = eleData.font or style.edit.font or style.systemFontElement

	local textSize = eleData.textSize
	local _index = dgsEditGetCaretPosition(edit,true)
	index = index or _index
	local textFilter = eleData.textFilter or ""
	local textDataLen = utf8Len(textData)
	text = utf8Sub(text,1,maxLength-textDataLen)
	local _textLen = utf8Len(text)
	local textData_add = utf8Sub(textData,1,index)..text..utf8Sub(textData,index+1)
	local newTextData = utf8Gsub(textData_add,textFilter,"")
	local textLen = utf8Len(newTextData)-textDataLen
	eleData.text = newTextData
	newTextData = eleData.masked and strRep(eleData.maskText,utf8Len(newTextData)) or newTextData
	eleData.textFontLen = dxGetTextWidth(newTextData,eleData.textSize[1],font)
	if not noAffectCaret then
		if index <= _index then
			dgsEditSetCaretPosition(edit,index+textLen)
		end
	end
	eleData.updateRTNextFrame = true
	dgsTriggerEvent("onDgsTextChange",edit,oldText)
	if eleData.enableRedoUndoRecord then
		historyRecState = historyRecState or 1
		if historyRecState ~= 0 and textLen ~= 0 then
			dgsEditSaveHistory(edit,historyRecState,2,textLen == 1 and 1 or 2,index,textLen)
		else
			return index,textLen
		end
	end
end

function dgsEditSetTypingSound(edit,path,volume)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetTypingSound",1,"dgs-dxedit")) end
	if not(type(path) == "string") then error(dgsGenAsrt(path,"dgsEditSetTypingSound",2,"string")) end
	if sourceResource then
		if not path:find(":") then
			path = ":"..getResourceName(sourceResource).."/"..path
		end
	end
	if not fileExists(path) then error(dgsGenAsrt(path,"dgsEditSetTypingSound",2,_,_,_,"Couldn't find such file '"..path.."'")) end
	dgsElementData[edit].typingSound = path
	dgsElementData[edit].typingSoundVolume = tonumber(volume)
	return true
end

function dgsEditGetTypingSound(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetTypingSound",1,"dgs-dxedit")) end
	return dgsElementData[edit].typingSound
end

function dgsEditSetTypingSoundVolume(edit,volume)
	if dgsGetType(edit) ~= "dgs-dxedit" then error(dgsGenAsrt(edit,"dgsEditSetTypingSoundVolume",1,"dgs-dxedit")) end
	if type(volume) ~= "number" then error(dgsGenAsrt(volume,"dgsEditSetTypingSoundVolume",2,"number")) end
	dgsElementData[edit].typingSoundVolume = volume
	return true
end

function dgsEditGetTypingSoundVolume(edit)
	if dgsGetType(edit) ~= "dgs-dxedit" then error(dgsGenAsrt(edit,"dgsEditGetTypingSoundVolume",1,"dgs-dxedit")) end
	return dgsElementData[edit].typingSoundVolume or 1
end

function dgsEditSetAlignment(edit,horizontal,vertical)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetAlignment",1,"dgs-dxedit")) end
	if not (not horizontal or HorizontalAlign[horizontal]) then error(dgsGenAsrt(horizontal,"dgsEditSetAlignment",2,"string","left/center/right")) end
	if not (not vertical or VerticalAlign[vertical]) then error(dgsGenAsrt(vertical,"dgsEditSetAlignment",3,"string","top/center/bottom")) end
	local alignment = dgsElementData[edit].alignment
	return dgsSetData(edit,"alignment",{horizontal or alignment[1],vertical or alignment[2]})
end
function dgsEditGetAlignment(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetAlignment",1,"dgs-dxedit")) end
	local alignment = dgsElementData[edit].alignment
	return alignment[1],alignment[2]
end

function dgsEditSetPlaceHolder(edit,placeHolder)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetPlaceHolder",1,"dgs-dxedit")) end
	return dgsSetData(edit,"placeHolder",placeHolder)
end

function dgsEditGetPlaceHolder(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetPlaceHolder",1,"dgs-dxedit")) end
	return dgsElementData[edit].placeHolder
end

function dgsEditAutoCompleteAddParameterFunction(parameterType,parameterFunction)
	if not dgsIsType(parameterType,"string") then error(dgsGenAsrt(parameterType,"dgsEditAddAutoCompleteParameterFunction",1,"string")) end
	if not dgsIsType(parameterFunction,"string") then error(dgsGenAsrt(parameterFunction,"dgsEditAddAutoCompleteParameterFunction",2,"string")) end
	local fnc,err = loadstring(parameterFunction)
	if err then error(dgsGenAsrt(parameterFunction,"dgsEditAddAutoCompleteParameterFunction",_,_,_,err)) end
	autoCompleteParameterFunction[parameterType] = {fnc,parameterFunction}
	return true
end

function dgsEditAutoCompleteRemoveParameterFunction(parameterType)
	if not dgsIsType(parameterType,"string") then error(dgsGenAsrt(parameterType,"dgsEditRemoteAutoCompleteParameterFunction",1,"string")) end
	autoCompleteParameterFunction[parameterType] = nil
	return true
end

--[[
Auto Complete String Format:
{Identifier [, parameterType1, parameterType2, ... ]}
]]
function dgsEditAddAutoComplete(edit,str,isSensitive,isAdvanced)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditAddAutoComplete",1,"dgs-dxedit")) end
	local strTyp = type(str)
	if strTyp == "table" then
		if isAdvanced then	--Add Advanced autoComplete
			local autoComplete = dgsElementData[edit].autoComplete
			if not autoComplete[identifier] then dgsElementData[edit].autoCompleteCount = dgsElementData[edit].autoCompleteCount+1 end
			local identifier = str[1]
			str[1] = isSensitive
			autoComplete[identifier] = str
			return true
		else	--Add Multiple autoComplete
			local autoComplete = dgsElementData[edit].autoComplete
			for k,v in pairs(str) do
				if not autoComplete[k] then dgsElementData[edit].autoCompleteCount = dgsElementData[edit].autoCompleteCount+1 end
				autoComplete[k] = isSensitive == nil and v or isSensitive
			end
			return true
		end
	elseif strTyp == "string" then
		local autoComplete = dgsElementData[edit].autoComplete
		if not autoComplete[str] then dgsElementData[edit].autoCompleteCount = dgsElementData[edit].autoCompleteCount+1 end
		autoComplete[str] = isSensitive
		return true
	end
	return false
end

function dgsEditSetAutoComplete(edit,acTable)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditSetAutoComplete",1,"dgs-dxedit")) end
	if not (type(acTable) == "table") then error(dgsGenAsrt(acTable,"dgsEditSetAutoComplete",2,"table")) end
	dgsElementData[edit].autoCompleteCount = table.count(acTable)
	return dgsSetData(edit,"autoComplete",acTable)
end

function dgsEditDeleteAutoComplete(edit,str)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditDeleteAutoComplete",1,"dgs-dxedit")) end
	local strTyp = type(str)
	if strTyp == "table" then
		local autoComplete = dgsElementData[edit].autoComplete
		for k,v in pairs(str) do
			if autoComplete[k] then dgsElementData[edit].autoCompleteCount = dgsElementData[edit].autoCompleteCount-1 end
			autoComplete[k] = isSensitive == nil and v or isSensitive
		end
		return true
	elseif strTyp == "string" then
		local autoComplete = dgsElementData[edit].autoComplete
		if autoComplete[str] then dgsElementData[edit].autoCompleteCount = dgsElementData[edit].autoCompleteCount-1 end
		autoComplete[str] = nil
		return true
	end
	return false
end

function dgsEditGetAutoComplete(edit)
	if not dgsIsType(edit,"dgs-dxedit") then error(dgsGenAsrt(edit,"dgsEditGetAutoComplete",1,"dgs-dxedit")) end
	return dgsElementData[edit].autoComplete
end

--[[
	historyRecState:
		0 = disabled
		1 = undo
		2 = redo
		3 = undo produced by redo
	Undo History State(Arg1):
		1 = delete
		2 = add
		3 = replace

	Delete Mode(Arg2):
		1 = Single Char Deletion
		2 = Multi Chars Deletion
	Add Mode(Arg2):
		1 = Single Char Addition
		2 = Multi Chars Addition
	Replace Mode(Arg2):
		1 = Default

	lastHistory Struct:
		Delete:
			{1,DeleteMode,Index,text}
		Add:
			{2,AddMode,Index,Length}
		Replace:
			{3,ReplaceMode,Index,Length,Text}
]]
function dgsEditSaveHistory(edit,historyRecState,...)
	local eleData = dgsElementData[edit]
	if eleData.enableRedoUndoRecord then
		local args = {...}
		local historyTable
		if historyRecState == 2 then
			historyTable = eleData.redoHistory
		else
			if historyRecState == 1 then
				eleData.redoHistory = {} --clear Redo History
			end
			historyTable = eleData.undoHistory
		end
		local lastHistory = historyTable[1] or {}
		local prevOp
		if args[1] == 1 then	--Delete
			if lastHistory[1] == 1 then
				if args[2] == lastHistory[2] then
					if args[2] == 1 then
						if args[3] == lastHistory[3] then
							lastHistory[4] = lastHistory[4]..args[4]
							return true
						elseif args[3] == lastHistory[3]-1 then
							lastHistory[4] = args[4]..lastHistory[4]
							lastHistory[3] = lastHistory[3]-1
							return true
						end
					end
				end
			end
			prevOp = {1,args[2],args[3],args[4]}
			tableInsert(historyTable,1,prevOp)
		elseif args[1] == 2 then	--Add
			if lastHistory[1] == 2 then
				if args[2] == lastHistory[2] then
					if args[2] == 1 then
						if args[3] == lastHistory[3]+lastHistory[4] then
							lastHistory[4] = lastHistory[4]+1
							return true
						end
					end
				end
			end
			prevOp = {2,args[2],args[3],args[4]}
			tableInsert(historyTable,1,prevOp)
		elseif args[1] == 3 then	--Replace
			prevOp = {3,args[2],args[3],args[4],args[5]}
			tableInsert(historyTable,1,prevOp)
		end
		local historyMaxRecords = eleData.historyMaxRecords
		historyTable[historyMaxRecords+1] = nil
		return true
	end
end

function dgsEditDoOpposite(edit,isUndo)
	local eleData = dgsElementData[edit]
	if eleData.enableRedoUndoRecord then
		local prevOp
		if isUndo then
			if eleData.undoHistory[1] then
				prevOp = eleData.undoHistory[1]
				tableRemove(eleData.undoHistory,1)
			end
		else
			if eleData.redoHistory[1] then
				prevOp = eleData.redoHistory[1]
				tableRemove(eleData.redoHistory,1)
			end
		end
		if prevOp then
			local recState = isUndo and 2 or 3
			if prevOp[1] == 1 then
				handleDxEditText(edit,prevOp[4],true,_,prevOp[3],recState)
				dgsEditSetCaretPosition(edit,prevOp[3]+utf8Len(prevOp[4]))
			elseif prevOp[1] == 2 then
				dgsEditDeleteText(edit,prevOp[3],prevOp[3]+prevOp[4],_,recState)
				dgsEditSetCaretPosition(edit,prevOp[3])
			elseif prevOp[1] == 3 then
				dgsEditReplaceText(edit,prevOp[3],prevOp[3]+prevOp[4],prevOp[5],_,recState)
				dgsEditSetCaretPosition(edit,prevOp[3]+utf8Len(prevOp[5]))
			end
			return true
		end
	end
	return false
end

----------------------------------------------------------------
-----------------------PropertyListener-------------------------
----------------------------------------------------------------
function dgsEditUpdateRTNextFrame(dgsEle)
	dgsElementData[dgsEle].updateRTNextFrame = true
end

dgsOnPropertyChange["dgs-dxedit"] = {
	text = function(dgsEle,key,value,oldValue)
		handleDxEditText(dgsEle,value)
	end,
	textSize = function(dgsEle,key,value,oldValue)
		local eleData = dgsElementData[dgsEle]
		local style = styleManager.styles[eleData.resource or "global"]
		style = style.loaded[style.using]
		local font = eleData.font or style.edit.font or style.systemFontElement
		
		eleData.textFontLen = dxGetTextWidth(eleData.text,value[1],font)
		eleData.updateRTNextFrame = true
	end,
	textColor = dgsEditUpdateRTNextFrame,
	caretPos = dgsEditUpdateRTNextFrame,
	selectFrom = dgsEditUpdateRTNextFrame,
	font = function(dgsEle,key,value,oldValue)
		local eleData = dgsElementData[dgsEle]
		--Multilingual
		if type(value) == "table" then
			eleData._translation_font = value
			value = dgsGetTranslationFont(dgsEle,value,sourceResource)
		else
			eleData._translation_font = nil
		end
		eleData.font = value

		local style = styleManager.styles[eleData.resource or "global"]
		style = style.loaded[style.using]
		local font = eleData.font or style.edit.font or style.systemFontElement
		
		eleData.textFontLen = dxGetTextWidth(eleData.text,eleData.textSize[1],font)
		dgsElementData[dgsEle].updateRTNextFrame = true
	end,
	padding = function(dgsEle,key,value,oldValue)
		configEdit(dgsEle)
	end,
	showPos = dgsEditUpdateRTNextFrame,
	masked = dgsEditUpdateRTNextFrame,
	placeHolder = function(dgsEle,key,value,oldValue)
		dgsElementData[dgsEle].updateRTNextFrame = true
		--Multilingual
		if type(value) == "table" then
			dgsElementData[dgsEle]._translation_placeHolderText = value
			value = dgsTranslate(dgsEle,value,sourceResource)
		else
			dgsElementData[dgsEle]._translation_placeHolderText = nil
		end
		dgsElementData[dgsEle].placeHolder = tostring(value)
	end,
	placeHolderFont = function(dgsEle,key,value,oldValue)
		dgsElementData[dgsEle].updateRTNextFrame = true
		--Multilingual
		if type(value) == "table" then
			dgsElementData[dgsEle]._translation_placeHolderFont = value
			value = dgsGetTranslationFont(dgsEle,value,sourceResource)
		else
			dgsElementData[dgsEle]._translation_placeHolderFont = nil
		end
		dgsElementData[dgsEle].placeHolderFont = value
	end,
	placeHolderVisibleWhenFocus = dgsEditUpdateRTNextFrame,
	placeHolderColor = dgsEditUpdateRTNextFrame,
	placeHolderColorcoded = dgsEditUpdateRTNextFrame,
	placeHolderOffset = dgsEditUpdateRTNextFrame,
	placeHolderTextSize = dgsEditUpdateRTNextFrame,
	placeHolderIgnoreRenderTarget = dgsEditUpdateRTNextFrame,
}
----------------------------------------------------------------
---------------------Translation Updater------------------------
----------------------------------------------------------------
dgsOnTranslationUpdate["dgs-dxedit"] = function(dgsEle,key,value)
	local text = dgsElementData[dgsEle]._translation_placeHolderText
	if text then
		if key then text[key] = value end
		dgsSetData(dgsEle,"placeHolder",text)
	end
	local font = dgsElementData[dgsEle]._translation_placeHolderFont
	if font then
		dgsSetData(dgsEle,"placeHolderFont",font)
	end
	dgsElementData[dgsEle].updateTextRTNextFrame = true
end

----------------------------------------------------------------
-----------------------VisibilityManage-------------------------
----------------------------------------------------------------
dgsOnVisibilityChange["dgs-dxedit"] = function(dgsElement,selfVisibility,inheritVisibility)
	if not selfVisibility or not inheritVisibility then
		dgsEditRecreateRenderTarget(dgsElement,true)
	end
end

dgsUpdateVisual["dgs-dxedit"] = function(dgsElement,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
	local rndBuf = eleData.renderBuffer
	--Basic Position
	local padding = eleData.padding
	local paddingX,paddingY = padding[1]-padding[1]%1,padding[2]-padding[2]%1
	rndBuf.innerRtX = paddingX
	rndBuf.innerRtY = paddingY
	rndBuf.innerRtW = w-paddingX*2
	rndBuf.innerRtH = h-paddingY*2
	rndBuf.innerRtXW = rndBuf.innerRtX+w-paddingX*2
	rndBuf.innerRtYH = rndBuf.innerRtY+h-paddingY*2

	rndBuf.innerX = x+paddingX
	rndBuf.innerY = y+paddingY
	rndBuf.innerW = w-paddingX*2
	rndBuf.innerH = h-paddingY*2
	rndBuf.innerXW = rndBuf.innerX+rndBuf.innerW
	rndBuf.innerYH = rndBuf.innerY+rndBuf.innerH

	--Image/Color
	rndBuf.bgImage = rndBuf.isFocused and eleData.bgImage or (eleData.bgImageBlur or eleData.bgImage)
	rndBuf.bgColor = applyColorAlpha(rndBuf.isFocused and eleData.bgColor or (eleData.bgColorBlur or eleData.bgColor),parentAlpha)
	rndBuf.selectColor = applyColorAlpha(MouseData.focused == dgsElement and eleData.selectColor or eleData.selectColorBlur,parentAlpha)
	local finalcolor
	if not enabledInherited and not enabledSelf then
		if type(eleData.disabledColor) == "number" then
			finalcolor = eleData.disabledColor
		elseif eleData.disabledColor == true then
			local r,g,b,a = fromcolor(rndBuf.bgColor)
			local average = (r+g+b)/3*eleData.disabledColorPercent
			finalcolor = tocolor(average,average,average,a)
		else
			finalcolor = rndBuf.bgColor
		end
	else
		finalcolor = rndBuf.bgColor
	end
	rndBuf.bgColor = finalcolor
	--Text
	local style = styleManager.styles[eleData.resource or "global"]
	style = style.loaded[style.using]
	rndBuf.font = eleData.font or style.edit.font or style.systemFontElement
	rndBuf.textSizeX = eleData.textSize[1]
	rndBuf.textSizeY = eleData.textSize[2] or eleData.textSize[1]
	local textSizeX,textSizeY = rndBuf.textSizeX,rndBuf.textSizeY
	local alignment = eleData.alignment
	local text = eleData.masked and rndBuf.maskedText or eleData.text

	--Text Color
	rndBuf.textColor = applyColorAlpha(eleData.textColor,parentAlpha)

	--Text Selection
	local selectFrom = eleData.selectFrom
	local caretPos = eleData.caretPos
	local selx = 0
	if selectFrom-caretPos > 0 then
		selx = dxGetTextWidth(utf8Sub(text,caretPos+1,selectFrom),textSizeX,rndBuf.font)
	elseif selectFrom-caretPos < 0 then
		selx = -dxGetTextWidth(utf8Sub(text,selectFrom+1,caretPos),textSizeX,rndBuf.font)
	end

	local caretHeight = eleData.caretHeight
	rndBuf.textTop,rndBuf.textBottom = 0,rndBuf.innerRtH

	rndBuf.selectY = rndBuf.textBottom/2-rndBuf.textBottom/2*caretHeight
	rndBuf.selectH = (rndBuf.textBottom/2-rndBuf.selectY)*2
	rndBuf.selectW = selx

	local showPos = eleData.showPos
	local width
	local posFix = 0
	if alignment[1] == "left" then
		width = dxGetTextWidth(utf8Sub(text,0,caretPos),textSizeX,rndBuf.font)
		rndBuf.textLeft,rndBuf.textRight = showPos,rndBuf.innerRtW
		rndBuf.selectX = width+showPos
	elseif alignment[1] == "center" then
		posFix = ((text:reverse():find("%S") or 1)-1)*dxGetTextWidth(" ",textSizeX,rndBuf.font)
		width = dxGetTextWidth(utf8Sub(text,0,caretPos),textSizeX,rndBuf.font)
		rndBuf.textLeft,rndBuf.textRight = showPos,rndBuf.innerRtW-posFix
		rndBuf.selectX = width+showPos*0.5+rndBuf.innerRtW*0.5-eleData.textFontLen*0.5+1
	elseif alignment[1] == "right" then
		posFix = ((text:reverse():find("%S") or 1)-1)*dxGetTextWidth(" ",textSizeX,rndBuf.font)
		width = dxGetTextWidth(utf8Sub(text,caretPos+1),textSizeX,rndBuf.font)
		rndBuf.textLeft,rndBuf.textRight = 0,rndBuf.innerRtW-showPos-posFix
		rndBuf.selectX = rndBuf.textRight-width
	end

	--Place Holder
	local placeHolderOffset = eleData.placeHolderOffset
	rndBuf.pColor = applyColorAlpha(eleData.placeHolderColor,parentAlpha)
	if eleData.placeHolderTextSize then
		rndBuf.pHolderTextSizeX,rndBuf.pHolderTextSizeX = eleData.placeHolderTextSize[1],eleData.placeHolderTextSize[2]
	else
		rndBuf.pHolderTextSizeX,rndBuf.pHolderTextSizeY = textSizeX,textSizeY
	end
	rndBuf.textLeftPlaceHolder = rndBuf.textLeft+placeHolderOffset[1]
	rndBuf.textRightPlaceHolder = rndBuf.textRight+placeHolderOffset[1]
	rndBuf.textTopPlaceHolder = rndBuf.textTop+placeHolderOffset[2]
	rndBuf.textBottomPlaceHolder = rndBuf.textBottom+placeHolderOffset[2]

	--Finishing Up
	rndBuf.textLeft = rndBuf.textLeft-rndBuf.textLeft%1
	rndBuf.textRight = rndBuf.textRight-rndBuf.textRight%1
	rndBuf.textTop = rndBuf.textTop-rndBuf.textTop%1
	rndBuf.textBottom = rndBuf.textBottom-rndBuf.textBottom%1
	
	rndBuf.textLeftPlaceHolder = rndBuf.textLeftPlaceHolder-rndBuf.textLeftPlaceHolder%1
	rndBuf.textRightPlaceHolder = rndBuf.textRightPlaceHolder-rndBuf.textRightPlaceHolder%1
	rndBuf.textTopPlaceHolder = rndBuf.textTopPlaceHolder-rndBuf.textTopPlaceHolder%1
	rndBuf.textBottomPlaceHolder = rndBuf.textBottomPlaceHolder-rndBuf.textBottomPlaceHolder%1

	eleData.updateVisualNextFrame = false
end
----------------------------------------------------------------
--------------------------Renderer------------------------------
----------------------------------------------------------------
dgsRenderer["dgs-dxedit"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
	local rndBuf = eleData.renderBuffer
	if eleData.retrieveRT then	--retrive render target if not exists or size changed
		dgsEditRecreateRenderTarget(source)
		eleData.updateRTNextFrame = true
		eleData.updateVisualNextFrame = true
	end
	local isFocused = MouseData.focused
	if isFocused == source then
		if isConsoleActive() or isMainMenuActive() or isChatBoxInputActive() then
			MouseData.focused = false	--Defocus
		end
	end
	if isFocused ~= rndBuf.isFocused then
		rndBuf.isFocused = isFocused
		eleData.updateRTNextFrame = true
		eleData.updateVisualNextFrame = true
	end
	if eleData.updateVisualNextFrame then
		if dgsUpdateVisual["dgs-dxedit"] then dgsUpdateVisual["dgs-dxedit"](source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt) end 
	end
	
	--Text
	local text = eleData.masked and rndBuf.maskedText or eleData.text
	local alignment = eleData.alignment

	--Place Holder
	local isPlaceHolderShown = text == "" and placeHolder ~= "" and (MouseData.focused ~= source or eleData.placeHolderVisibleWhenFocus)
	if rndBuf.placeHolderState ~= isPlaceHolderShown then
		rndBuf.placeHolderState = isPlaceHolderShown
		eleData.updateRTNextFrame = true
	end
	if rndBuf.parentAlphaLast ~= parentAlpha then
		rndBuf.parentAlphaLast = parentAlpha
		eleData.updateRTNextFrame = true
	end

	--Shadow
	local shadow = eleData.shadow
	local shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont
	if shadow then
		shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont = shadow[1],shadow[2],shadow[3],shadow[4],shadow[5]
		shadowColor = applyColorAlpha(shadowColor or white,parentAlpha)
	end

	if eleData.bgRT and (eleData.updateRTNextFrame or dgsRenderInfo.RTRestoreNeed) then
		dxSetRenderTarget(eleData.bgRT,true)
		if rndBuf.selectW ~= 0 then
			dxDrawRectangle(rndBuf.selectX,rndBuf.selectY,rndBuf.selectW,rndBuf.selectH,rndBuf.selectColor)
		end
		dxSetBlendMode("modulate_add")
		if eleData.underline then
			local textBottomHeight = dxGetFontHeight(rndBuf.textSizeX,font)
			local lineOffset = eleData.underlineOffset+h*0.5+textBottomHeight*0.5
			local lineWidth = eleData.underlineWidth
			local textFontLen = eleData.textFontLen
			dxDrawLine(showPos,lineOffset,showPos+textFontLen,lineOffset,rndBuf.textColor,lineWidth)
		end
		eleData.updateRTNextFrame = nil
		if not placeHolderIgnoreRndTgt then
			if isPlaceHolderShown then
				local pFont = eleData.placeHolderFont or font
				local pColorCoded = eleData.placeHolderColorCoded
				local placeHolder = eleData.placeHolder
				dgsDrawText(placeHolder,
					rndBuf.textLeftPlaceHolder,rndBuf.textTopPlaceHolder,rndBuf.textRightPlaceHolder,rndBuf.textBottomPlaceHolder,
					rndBuf.pColor,rndBuf.pHolderTextSizeX,rndBuf.pHolderTextSizeY,pFont,
					alignment[1],alignment[2],
					false,false,false,pColorCoded,subPixelPos,0,0,0,0,
					shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont)
			end
		end
		if eleData.autoCompleteShow then
			dgsDrawText(eleData.autoCompleteShow.result or "",
				rndBuf.textLeft,rndBuf.textTop,rndBuf.textRight,rndBuf.textBottom,
				eleData.autoCompleteTextColor or applyColorAlpha(rndBuf.textColor,0.7*255),rndBuf.textSizeX,rndBuf.textSizeY,font,
				alignment[1],alignment[2],
				false,false,false,false,subPixelPos,0,0,0,0,
				shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont)
		end
		print(rndBuf.textLeft,rndBuf.textTop,rndBuf.textRight,rndBuf.textBottom,
		rndBuf.textColor,rndBuf.textSizeX,rndBuf.textSizeY)
		dgsDrawText(text,
			rndBuf.textLeft,rndBuf.textTop,rndBuf.textRight,rndBuf.textBottom,
			rndBuf.textColor,rndBuf.textSizeX,rndBuf.textSizeY,font,
			alignment[1],alignment[2],
			false,false,false,false,subPixelPos,0,0,0,0,
			shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont)
	end
	dxSetRenderTarget(rndtgt)
	dxSetBlendMode(rndtgt and "modulate_add" or "blend")
	dxDrawImage(x,y,w,h,rndBuf.bgImage,0,0,0,rndBuf.bgColor,isPostGUI,rndtgt)
	dxSetBlendMode(rndtgt and "modulate_add" or "add")
	if eleData.bgRT then
		__dxDrawImage(
			rndBuf.innerX,rndBuf.innerY,rndBuf.innerW,rndBuf.innerH,eleData.bgRT,0,0,0,white,isPostGUI)
	end
	if placeHolderIgnoreRndTgt then
		if isPlaceHolderShown then
			local pFont = eleData.placeHolderFont or font
			local pColorCoded = eleData.placeHolderColorCoded
			local placeHolder = eleData.placeHolder
			dxSetBlendMode(rndtgt and "modulate_add" or "blend")
			dgsDrawText(placeHolder,
				rndBuf.textLeftPlaceHolder,rndBuf.textTopPlaceHolder,rndBuf.textRightPlaceHolder,rndBuf.textBottomPlaceHolder,
				rndBuf.pColor,rndBuf.pHolderTextSizeX,rndBuf.pHolderTextSizeY,pFont,
				alignment[1],alignment[2],
				false,false,isPostGUI,pColorCoded,subPixelPos,0,0,0,0,
				shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont)
		end
	end

	if MouseData.focused == source then
		dgsEditFocusFnc(source)
		if MouseData.EditMemoCursor then
			local caretHeight = eleData.caretHeight
			local padding = eleData.padding
			local paddingX,paddingY = padding[1]-padding[1]%1,padding[2]-padding[2]%1
			local CaretShow = true
			if eleData.readOnly then
				CaretShow = eleData.readOnlyCaretShow
			end
			if CaretShow then
				local caretColor = applyColorAlpha(eleData.caretColor,parentAlpha)
				local caretStyle = eleData.caretStyle
				local selStartX = rndBuf.selectX+rndBuf.innerX-1
				selStartX = selStartX-selStartX%1
				if caretStyle == 0 then
					if selStartX+1 >= rndBuf.innerX and selStartX <= rndBuf.innerX+rndBuf.innerW then
						local offset = eleData.caretOffset
						dxDrawLine(selStartX, rndBuf.innerY+h*(1-caretHeight)*0.5-offset,
							selStartX, rndBuf.innerY+h*(1+caretHeight)*0.5-paddingY*2-offset,
							caretColor,eleData.caretThick,isPostGUI)
					end
				elseif caretStyle == 1 then
					local caretWidth = eleData.caretWidth
					if caretWidth[3] == true then
						local caretPos = eleData.caretPos
						local cWidth = dxGetTextWidth(utf8Sub(text,caretPos+1,caretPos+1),rndBuf.txtSizX,font)
						if cWidth == 0 then
							cWidth = rndBuf.txtSizX*caretWidth[2]
						end
						caretWidth = cWidth*caretWidth[1]
					else
						caretWidth = caretWidth[1]
					end
					if selStartX+1 >= rndBuf.innerX and selStartX+caretWidth <= rndBuf.innerX+rndBuf.innerW then
						local offset = eleData.caretOffset
						local textBottomeight = dxGetFontHeight(txtSizY,font)
						selStartY = rndBuf.innerY+h/2+textBottomeight/2-offset
						dxDrawLine(selStartX,selStartY,selStartX+caretWidth,selStartY,caretColor,eleData.caretThick,isPostGUI)
					end
				end
			end
		end
	end
	return rndtgt,false,mx,my,0,0
end
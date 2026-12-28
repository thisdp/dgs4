--[[
Source returned by the old dgsG2DLoadHooker() (from old_dgs/dgs/dgsExportedFunction.lua).
After execution, gui* globals are replaced with DGS versions; native GUI functions remain in _gui*.

compat/import.lua replaces $DGSRES with the current DGS resource name before returning. The old DGS resource's
mechanism of listening to 4 onDgs events and translating them to *-C is not needed in DGS4; event names here map directly to onDgs*.
]]


		if loadedG2D then return end
		isGUIGridList = {}
		isGUIComboBox = {}
		loadedG2D = true
		loadstring(exports["$DGSRES"]:dgsImportFunction())()
		for fName,fnc in pairs(_G) do
			if fName:sub(1,3) == "gui" then
				_G["_"..fName] = fnc
			end
		end
	--GUI TO DGS
		guiBringToFront = dgsBringToFront
		guiCreateFont = dgsCreateFont
		guiBlur = dgsBlur
		guiFocus = dgsFocus
		guiGetAlpha = dgsGetAlpha
		guiGetEnabled = dgsGetEnabled
		guiGetFont = dgsGetFont
		guiGetInputEnabled = dgsGetInputEnabled
		guiGetInputMode = dgsGetInputMode
		guiGetPosition = dgsGetPosition
		guiGetProperties = dgsGetProperties
		guiGetProperty = dgsGetProperty
		guiGetScreenSize = dgsGetScreenSize
		guiGetSize = dgsGetSize
		guiGetText = dgsGetText
		guiGetVisible = dgsGetVisible
		guiMoveToBack = dgsMoveToBack
		guiSetAlpha = dgsSetAlpha
		guiSetEnabled = dgsSetEnabled
		guiSetInputEnabled = dgsSetInputEnabled
		guiSetInputMode = dgsSetInputMode
		guiSetPosition = dgsSetPosition
		guiSetSize = function (gl,w,h,relative)
			local v = dgsSetSize(gl,w,h,relative)
			if _getElementType(gl) == "dgs-dxcombobox" then
				local width,height = dgsGetSize(gl,false)
				dgsSetSize(gl,width,22,false)
				dgsComboBoxSetBoxHeight(gl,height-22,false)
			end
			return v
		end
		guiSetText = dgsSetText
		guiSetVisible = dgsSetVisible
		guiCreateBrowser = dgsCreateBrowser
		guiCreateButton = dgsCreateButton
		guiCheckBoxGetSelected = dgsCheckBoxGetSelected
		guiCheckBoxSetSelected = dgsCheckBoxSetSelected
		guiCreateCheckBox = dgsCreateCheckBox
		guiCreateComboBox = function(...)
			local x,y,w,h,caption,relative,parent = ...
			local combobox = dgsCreateComboBox(x,y,w,h,caption,relative,parent)
			local width,height = dgsGetSize(combobox,false)
			dgsSetSize(combobox,width,22,false)
			dgsSetProperty(combobox,"relative",{relative,relative})
			dgsComboBoxSetBoxHeight(combobox,height-22,false)
			isGUIComboBox[combobox] = true
			addEventHandler("onDgsDestroy",combobox,function()
				isGUIComboBox[source] = nil
			end,false)
			return combobox
		end
		guiComboBoxAddItem = dgsComboBoxAddItem
		guiComboBoxClear = dgsComboBoxClear
		guiComboBoxGetItemCount = dgsComboBoxGetItemCount
		guiComboBoxGetItemText = function(combobox,item)
			if not item or item == -1 then return false end
			item = isGUIComboBox[combobox] and item+1 or item
			if dgsComboBoxGetItemCount(combobox) < item then return false end
			return dgsComboBoxGetItemText(combobox,item)
		end
		guiComboBoxGetSelected = function(combobox,...)
			if isGUIComboBox[combobox] then
				local selectedItem = dgsComboBoxGetSelectedItem(combobox,...)
				selectedItem = selectedItem == -1 and -1 or selectedItem-1
				return selectedItem
			else
				return dgsComboBoxGetSelectedItem(combobox,...)
			end
		end
		guiComboBoxIsOpen = dgsComboBoxGetState
		guiComboBoxRemoveItem = function(combobox,item,...)
			if item and item ~= -1 then
				item = isGUIComboBox[combobox] and item+1 or item
			end
			if item and dgsComboBoxGetItemCount(combobox) < item then return false end
			return dgsComboBoxRemoveItem(combobox,item,...)
		end
		guiComboBoxSetItemText = function(combobox,item,...)
			if item and item ~= -1 then
				item = isGUIComboBox[combobox] and item+1 or item
			end
			if item and dgsComboBoxGetItemCount(combobox) < item then return false end
			return dgsComboBoxSetItemText(combobox,item,...)
		end
		guiComboBoxSetOpen = dgsComboBoxSetState
		guiComboBoxSetSelected = function(combobox,item,...)
			if item and isGUIComboBox[combobox] and item ~= -1 then
				item = item+1
			end
			if item and dgsComboBoxGetItemCount(combobox) < item then return false end
			return dgsComboBoxSetSelectedItem(combobox,item,...)
		end
		guiCreateEdit = dgsCreateEdit
		guiEditGetCaretIndex = dgsEditGetCaretPosition
		guiEditGetMaxLength = dgsEditGetMaxLength
		guiEditIsMasked = dgsEditGetMasked
		guiEditIsReadOnly = dgsEditGetReadOnly
		guiEditSetCaretIndex = dgsEditSetCaretPosition
		guiEditSetMasked = dgsEditSetMasked
		guiEditSetMaxLength = dgsEditSetMaxLength
		guiEditSetReadOnly = dgsEditSetReadOnly
		guiCreateGridList = function(...)
			local gl = dgsCreateGridList(...)
			dgsSetProperty(gl,"defaultSortFunctions",{"numGreaterLowerStrFirst","numGreaterUpperStrFirst"})
			isGUIGridList[gl] = true
			addEventHandler("onDgsDestroy",gl,function()
				isGUIGridList[source] = nil
			end,false)
			return gl
		end
		guiGridListAddColumn = dgsGridListAddColumn
		guiGridListInsertRowAfter = function(gl,row,...)
			if column and dgsGridListGetColumnCount(gl) == 0 then return false end
			local rowData = dgsGetProperty(gl,"rowData")
			if isGUIGridList[gl] then
				row = tonumber(row) or #rowData
				return dgsGridListInsertRowAfter(gl,row+1,...)-1
			else
				row = tonumber(row) or #rowData+1
				return dgsGridListInsertRowAfter(gl,row,...)
			end
		end
		guiGridListAddRow = function(gl,...)
			local row = dgsGridListAddRow(gl,nil,...)
			return row and row-1 or row
		end
		guiGridListGetItemColor = function(gl,row,column)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListGetItemColor(gl,row,column)
		end
		guiGridListGetItemData = function(gl,row,column)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListGetItemData(gl,row,column)
		end
		guiGridListSetItemData = function(gl,row,column,...)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListSetItemData(gl,row,column,...)
		end
		guiGridListGetItemText = function(gl,row,column,...)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListGetItemText(gl,row,column,...)
		end
		guiGridListSetItemText = function(gl,row,column,...)
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListSetItemText(gl,row,column,...)
		end
		guiGridListGetSelectedCount = dgsGridListGetSelectedCount
		guiGridListGetSelectedItem = function(gl)
			if isGUIGridList[gl] then
				local selectedRow,selectedColumn = dgsGridListGetSelectedItem(gl)
				selectedRow = selectedRow == -1 and -1 or selectedRow-1
				selectedColumn = selectedColumn == -1 and 0 or selectedColumn
				return selectedRow,selectedColumn
			else
				return dgsGridListGetSelectedItem(gl)
			end
		end
		guiGridListGetSelectedItems = function(gl,isOrigin)
			local newItems = dgsGridListGetSelectedItems(gl,isOrigin)
			if not isOrigin then
				for k,v in ipairs(newItems) do
					newItems[k].row = newItems[k].row+1
				end
			else
				--To Do
			end
			return newItems
		end
		guiGridListRemoveRow = function(gl,row,...)
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListRemoveRow(gl,row,...)
		end
		guiGridListSetItemColor = function(gl,row,column,...)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			if row and row ~= -1 then
				row = isGUIGridList[gl] and row+1 or row
			end
			if row and dgsGridListGetRowCount(gl) < row then return false end
			return dgsGridListSetItemColor(gl,row,column,...)
		end
		guiGridListSetSelectedItem = function(gl,row,column,...)
			if column then
				if column <= 0 then
					column = -1
				elseif dgsGridListGetColumnCount(gl) < column then
					return false
				end
			end
			if row then
				if row <= -1 then
					row = -1
				elseif isGUIGridList[gl] then
					row = row+1
					if dgsGridListGetRowCount(gl) < row then
						return false
					end
				end
			end
			return dgsGridListSetSelectedItem(gl,row,column,...)
		end
		guiGridListAutoSizeColumn = function (gl,column)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			return dgsGridListAutoSizeColumn(gl,column)
		end
		guiGridListClear = dgsGridListClear
		guiGridListGetColumnCount = dgsGridListGetColumnCount
		guiGridListGetColumnTitle = function (gl,column)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			return dgsGridListGetColumnTitle(gl,column)
		end
		guiGridListGetColumnWidth = function (gl,column,...)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			return dgsGridListGetColumnWidth(gl,column,...)
		end
		guiGridListGetRowCount = dgsGridListGetRowCount
		guiGridListGetSelectionMode = dgsGridListGetSelectionMode
		guiGridListIsSortingEnabled = dgsGridListGetSortEnabled
		guiGridListRemoveColumn = function (gl,column)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			return dgsGridListRemoveColumn(gl,column)
		end
		guiGridListSetColumnTitle = function (gl,column,...)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			return dgsGridListSetColumnTitle(gl,column,...)
		end
		guiGridListSetColumnWidth = function (gl,column,...)
			if column and dgsGridListGetColumnCount(gl) < column then return false end
			return dgsGridListSetColumnWidth(gl,column,...)
		end
		guiGridListSetColumnTitle = dgsGridListSetColumnTitle
		guiGridListSetColumnWidth = dgsGridListSetColumnWidth
		guiGridListSetScrollBars = dgsGridListSetScrollBarState
		guiGridListSetSelectionMode = function (gl,mode)
			local selectionModes = {
				[0] = {mode=1,multi=false},
				[1] = {mode=1,multi=true},
				[2] = {mode=3,multi=false},
				[3] = {mode=3,multi=true},
				[4] = {mode=2,multi=false},
				[5] = {mode=2,multi=true},
				[6] = {mode=2,multi=false},
				[7] = {mode=2,multi=true},
				[8] = {mode=3,multi=false},
				[9] = {mode=3,multi=true},
			}
			local g2dMode = selectionModes[mode]
			dgsGridListSetSelectedItems(gl,{})
			dgsGridListSetMultiSelectionEnabled(gl,g2dMode.multi)
			return dgsGridListSetSelectionMode(gl,g2dMode.mode)
		end
		guiGridListSetSortingEnabled = dgsGridListSetSortEnabled
		guiCreateMemo = dgsCreateMemo
		guiMemoGetCaretIndex = dgsMemoGetCaretPosition
		guiMemoIsReadOnly = dgsMemoGetReadOnly
		guiMemoSetCaretIndex = dgsMemoSetCaretPosition
		guiMemoSetReadOnly = dgsMemoSetReadOnly
		guiCreateProgressBar = dgsCreateProgressBar
		guiProgressBarGetProgress = dgsProgressBarGetProgress
		guiProgressBarSetProgress = dgsProgressBarSetProgress
		guiCreateRadioButton = dgsCreateRadioButton
		guiRadioButtonGetSelected = dgsRadioButtonGetSelected
		guiRadioButtonSetSelected = dgsRadioButtonSetSelected
		guiCreateScrollBar = dgsCreateScrollBar
		guiScrollBarGetScrollPosition = dgsScrollBarGetScrollPosition
		guiScrollBarSetScrollPosition = dgsScrollBarSetScrollPosition
		guiCreateScrollPane = dgsCreateScrollPane
		guiScrollPaneSetScrollBars = dgsScrollPaneSetScrollBarState
		guiCreateStaticImage = dgsCreateImage
		guiStaticImageGetNativeSize = dgsImageGetNativeSize
		guiStaticImageLoadImage = dgsImageSetImage
		guiCreateTabPanel = dgsCreateTabPanel
		guiGetSelectedTab = dgsGetSelectedTab
		guiSetSelectedTab = dgsSetSelectedTab
		guiCreateTab = dgsCreateTab
		guiDeleteTab = dgsDeleteTab
		guiCreateLabel = dgsCreateLabel
		guiLabelGetColor = dgsLabelGetColor
		guiLabelGetFontHeight = dgsLabelGetFontHeight
		guiLabelGetTextExtent = dgsLabelGetTextExtent
		guiLabelSetColor = dgsLabelSetColor
		guiLabelSetHorizontalAlign = dgsLabelSetHorizontalAlign
		guiLabelSetVerticalAlign = dgsLabelSetVerticalAlign
		guiCreateWindow = function(...)
			local window = dgsCreateWindow(...)
			dgsSetProperty(window,"ignoreTitle",true)
			dgsWindowSetCloseButtonEnabled(window,false)
			return window
		end
		guiWindowIsMovable = dgsWindowGetMovable
		guiWindowIsSizable = dgsWindowGetSizable
		guiWindowSetMovable = dgsWindowSetMovable
		guiWindowSetSizable = dgsWindowSetSizable
		guiGridListGetHorizontalScrollPosition = dgsGridListGetHorizontalScrollPosition
		guiGridListSetHorizontalScrollPosition = dgsGridListSetHorizontalScrollPosition
		guiGridListGetVerticalScrollPosition = dgsGridListGetVerticalScrollPosition
		guiGridListSetVerticalScrollPosition = dgsGridListSetVerticalScrollPosition
		guiMemoGetVerticalScrollPosition = dgsMemoGetVerticalScrollPosition
		guiMemoSetVerticalScrollPosition = dgsMemoSetVerticalScrollPosition
		guiScrollPaneGetHorizontalScrollPosition = dgsScrollPaneGetHorizontalScrollPosition
		guiScrollPaneGetVerticalScrollPosition = dgsScrollPaneGetVerticalScrollPosition
		guiScrollPaneSetHorizontalScrollPosition = dgsScrollPaneSetHorizontalScrollPosition
		guiScrollPaneSetVerticalScrollPosition = dgsScrollPaneSetVerticalScrollPosition
		guiGetBrowser = dgsGetBrowser

		local fontReplace = {
			["default-normal"]="default",
			["default-small"]="arial",
			["default-bold-small"]="default-bold",
			["clear-normal"]="clear",
			["sa-gothic"]="beckett",
			["sa-header"]="diploma",
		}
		guiSetFont = function(gl,font)
			return dgsSetFont(gl,fontReplace[font] or font)
		end

		guiSetProperty = function(gl,prop,v)
			local eleType = getElementType(gl)
			if prop == "NormalTextColour" or prop == "HoverTextColour" or prop == "PushedTextColour" then
				local a,r,g,b = getColorFromString("#"..v)
				local ct = dgsGetProperty(gl,"textColor")
				if prop == "NormalTextColour" and type (ct) ~= "table" then
					return dgsSetProperty(gl,"textColor",tocolor(r,g,b,a))
				else
					if type(ct) ~= "table" then
						ct = {ct}
					end
					ct[prop == "NormalTextColour" and 1 or prop == "HoverTextColour" and 2 or 3] = tocolor(r,g,b,a)
					return dgsSetProperty(gl,"textColor",ct)
				end
			elseif prop == "Disabled" then
				return dgsSetProperty(gl,"enabled",v:lower() ~= "true")
			elseif prop == "Visible" then
				return dgsSetVisible(gl,v:lower() == "true")
			elseif prop == "ReadOnly" then
				return dgsSetProperty(gl,"readOnly",v:lower() == "true")
			elseif prop == "Alpha" or prop == "Font" or prop == "Text" then
				return dgsSetProperty(gl,prop:lower(),v)
			elseif prop == "AlwaysOnTop" then
				v = v:lower() == "true"
				return dgsSetLayer(gl,v and "top" or "center")
			else
				return dgsSetProperty(gl,prop,v)
			end
		end
		local eventReplace = {
			onClientGUIAccepted="onDgsEditAccepted",
			onClientGUIBlur="onDgsBlur",
			onClientGUIChanged="onDgsTextChange",
			onClientGUIClick="onDgsMouseClickUp",
			onClientGUIComboBoxAccepted="onDgsComboBoxSelect",
			onClientGUIDoubleClick="onDgsMouseDoubleClickUp",
			onClientGUIFocus="onDgsFocus",
			onClientGUIMouseDown="onDgsMouseDown",
			onClientGUIMouseUp="onDgsMouseUp",
			onClientGUIMove="onDgsElementMove",
			onClientGUIScroll="onDgsElementScroll",
			onClientGUISize="onDgsElementSize",
			onClientGUITabSwitched="onDgsTabSelect",
			onClientMouseEnter="onDgsMouseEnter",
			onClientMouseLeave="onDgsMouseLeave",
			onClientMouseMove="onDgsMouseMove",
			onClientMouseWheel="onDgsMouseWheel",
		}
		_addEventHandler = addEventHandler

		addEventHandler = function(event,...)
			return _addEventHandler(eventReplace[event] or event,...)
		end

		_removeEventHandler = removeEventHandler

		removeEventHandler = function(event,...)
			return _removeEventHandler(eventReplace[event] or event,...)
		end
		local typeReplace ={
			["dgs-dxbutton"]="gui-button",
			["dgs-dxedit"]="gui-edit",
			["dgs-dxprogressbar"]="gui-progressbar",
			["dgs-dxwindow"]="gui-window",
			["dgs-dxlabel"]="gui-label",
			["dgs-dxscrollpane"]="gui-scrollpane",
			["dgs-dxtab"]="gui-tab",
			["dgs-dxmemo"]="gui-memo",
			["dgs-dxtabpanel"]="gui-tabpanel",
			["dgs-dximage"]="gui-staticimage",
			["dgs-dxscrollbar"]="gui-scrollbar",
			["dgs-dxcombobox"]="gui-combobox",
			["dgs-dxcheckbox"]="gui-checkbox",
			["dgs-dxradiobutton"]="gui-radiobutton",
			["dgs-dxgridlist"]="gui-gridlist",
		}
		_getElementType = getElementType

		getElementType = function(gl)
			local typ = _getElementType(gl)
			return typ and typeReplace[typ] or typ
		end

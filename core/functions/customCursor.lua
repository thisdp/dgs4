--[[
================================================================================
DGS4 CustomCursor - custom cursor
================================================================================

customCursor is a [global service] (not a DGS class); it maintains the global CursorData state table + a set of
set/get APIs, letting users replace the system cursor with custom images.

Cursor types are now tracked by input.lua (arrow / text / pointer / sizing_* etc.), recomputed only when the element under the mouse,
mouse position or drag state changes; main.lua calls dgsDrawCustomCursor() every frame,
swapping the image by CursorData[currentType] and hiding the system cursor.

When dgsSetCustomCursorImage is called without a type, it walks the current style's cursor section and loads
all built-in cursor textures as in DGS3; when a type is given but rotation/center/offset/scale are not, it uses that type's
defaults from the style.
================================================================================
]]

local function cursorStyleOf(style, cursorType)
	local cursor = style and style.cursor
	local entry = type(cursor) == "table" and cursor[cursorType]
	return type(entry) == "table" and entry or nil
end

local function callerStyle()
	local caller = sourceResource or resource
	local owner = caller and caller ~= resource and caller or "global"
	return owner, dgsStyleOf and dgsStyleOf(owner)
end

CursorData = {
	size = 18,
	enabled = false,
	color = tocolor(255, 255, 255, 255),
	-- Current cursor type; before the first computation it is false, like DGS3's MouseData.cursorType
	currentType = false,
}

function dgsSetCustomCursorImage(cursorType, image, rotation, rotationCenter, offset, scale)
	local owner, style = callerStyle()
	if not cursorType then
		-- Like DGS3: make one each type from the cursor images in the current style
		if not style then return false end
		for kind in pairs(cursorTypesBuiltIn) do
			local entry = cursorStyleOf(style, kind)
			if entry then
				local texture = dgsCreateTextureFromStyle and dgsCreateTextureFromStyle(nil, owner, entry.image)
				if texture then
					CursorData[kind] = {
						texture,
						entry.rotation or 0,
						entry.rotationCenter or { 0, 0 },
						entry.offset or { 0, 0 },
						entry.scale or 1,
						{ dxGetMaterialSize(texture) },
					}
				end
			end
		end
		return true
	end
	if not (type(cursorType) == "string" and cursorTypesBuiltIn[cursorType]) then
		error(dgsGenAsrt(cursorType, "dgsSetCustomCursorImage", 1, "string", nil, nil, "unsupported type"))
	end
	local entry = cursorStyleOf(style, cursorType)
	if image then
		if not isMaterial(image) then
			error(dgsGenAsrt(image, "dgsSetCustomCursorImage", 2, "material"))
		end
		CursorData[cursorType] = {
			image,
			rotation or (entry and entry.rotation) or 0,
			rotationCenter or (entry and entry.rotationCenter) or { 0, 0 },
			offset or (entry and entry.offset) or { 0, 0 },
			scale or (entry and entry.scale) or 1,
			{ dxGetMaterialSize(image) },
		}
	else
		CursorData[cursorType] = nil
	end
	return true
end

function dgsGetCustomCursorImage(cursorType)
	if not (type(cursorType) == "string" and cursorTypesBuiltIn[cursorType]) then
		error(dgsGenAsrt(cursorType, "dgsGetCustomCursorImage", 1, "string", nil, nil, "unsupported type"))
	end
	return CursorData[cursorType] or false
end

function dgsSetCustomCursorEnabled(state)
	CursorData.enabled = state and true or false
	if not CursorData.enabled then
		setCursorAlpha(255)
	end
	return true
end

function dgsGetCustomCursorEnabled()
	return CursorData.enabled
end

function dgsSetCustomCursorSize(size)
	if not (type(size) == "number") then
		error(dgsGenAsrt(size, "dgsSetCustomCursorSize", 1, "number"))
	end
	CursorData.size = size
	return true
end

function dgsGetCustomCursorSize()
	return CursorData.size
end

function dgsGetCustomCursorType()
	-- Matches currentType computed by the new mouse layer; before it is computed it is false like DGS3's MouseData.cursorType, and arrow is returned
	return CursorData.currentType or "arrow"
end

function dgsSetCustomCursorColor(color)
	if not (type(color) == "number") then
		error(dgsGenAsrt(color, "dgsSetCustomCursorColor", 1, "number"))
	end
	CursorData.color = color
	return true
end

function dgsGetCustomCursorColor()
	return CursorData.color
end

-- Draw the custom cursor once per frame (type computed by input.lua). Without an image for the current type, let the system cursor show.
function dgsDrawCustomCursor()
	if not CursorData.enabled then return end
	if not isCursorShowing() then return end
	local cursorType = CursorData.currentType
	local cData = cursorType and CursorData[cursorType]
	if not cData then
		setCursorAlpha(255)
		return
	end
	local image = cData[1]
	if not isElement(image) then
		CursorData[cursorType] = nil
		setCursorAlpha(255)
		return
	end
	local rotation = cData[2] or 0
	local rotCenter = cData[3] or { 0, 0 }
	local offset = cData[4] or { 0, 0 }
	local scale = cData[5] or 1
	local materialSize = cData[6] or { dxGetMaterialSize(image) }
	local cursorSize = CursorData.size or 18
	local cursorW = materialSize[1] / materialSize[2] * cursorSize * scale
	local cursorH = cursorSize * scale
	local mouse = gInputState and gInputState.mousePos
	local screenX, screenY = mouse and mouse.screenX, mouse and mouse.screenY
	if not screenX then return end
	local cursorX, cursorY = screenX + offset[1] * cursorW, screenY + offset[2] * cursorH
	setCursorAlpha(0)
	dxDrawImage(cursorX, cursorY, cursorW, cursorH, image, rotation, rotCenter[1], rotCenter[2], CursorData.color, true)
end

-- Restore the system cursor when DGS stops, otherwise the cursor is invisible after restart
addEventHandler("onClientResourceStop", resourceRoot, function()
	if CursorData.enabled then setCursorAlpha(255) end
end)

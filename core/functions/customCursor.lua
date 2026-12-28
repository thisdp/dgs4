--[[
================================================================================
DGS4 CustomCursor - 自定义光标
================================================================================

customCursor 是【全局服务】（不是 DGS class），维护全局 CursorData 状态表 + 一组
set/get API，让用户用自定义图片替代系统光标。

光标类型现在由 input.lua 跟踪（arrow / text / pointer / sizing_* 等），只有鼠标下的
元素、鼠标位置或拖动状态变化时才重算；main.lua 每帧调用 dgsDrawCustomCursor()，
按 CursorData[currentType] 换图，并隐藏系统光标。

dgsSetCustomCursorImage 不传类型时，和 DGS3 一样从当前 style 的 cursor 段遍历加载
所有内置光标纹理；传了类型但没给 rotation/center/offset/scale 时，用该类型在样式里
的默认值。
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
	-- 当前光标类型；第一次计算前和 DGS3 的 MouseData.cursorType 一样是 false
	currentType = false,
}

function dgsSetCustomCursorImage(cursorType, image, rotation, rotationCenter, offset, scale)
	local owner, style = callerStyle()
	if not cursorType then
		-- 和 DGS3 一样：用当前样式里的光标图给每种类型各做一张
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
	-- 和新版鼠标层算出的 currentType 一致；还没算出来时和 DGS3 的 MouseData.cursorType 一样是 false，返回 arrow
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

-- 每帧画一次自定义光标（类型由 input.lua 计算）。没有当前类型的图就让系统光标出来。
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

-- 停掉 DGS 时把系统光标还回来，不然重启后光标看不见
addEventHandler("onClientResourceStop", resourceRoot, function()
	if CursorData.enabled then setCursorAlpha(255) end
end)

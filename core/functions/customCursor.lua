--[[
================================================================================
DGS4 CustomCursor - 自定义光标
================================================================================

customCursor 是【全局服务】（不是 DGS class），维护全局 CursorData 状态表 + 一组
set/get API，让用户用自定义图片替代系统光标。

相对老版 Core/customCursor.lua 的降级（依赖缺失，见 memory dgs4-port-gaps）：
  1. styleManager 缺失：老版 dgsSetCustomCursorImage 无 cursorType 时从当前 style
     遍历加载所有内置光标纹理（styleManager.styles + dgsCreateTextureFromStyle）。
     新版无 styleManager，该路径降级返回 false，只支持显式传 image。
  2. MouseData 缺失：老版 dgsGetCustomCursorType 返回 MouseData.cursorType（hover
     状态追踪）。新版无鼠标 hover 追踪，降级返回 CursorData.currentType（占位）。
  3. 渲染缺失：老版 client.lua 渲染循环每帧根据 CursorData.enabled +
     CursorData[MouseData.cursorType] 画光标（setCursorAlpha(0) 隐藏系统光标 +
     __dxDrawImage 画自定义光标）。新版 main.lua 尚无此绘制点，渲染留 TODO。

状态 CursorData 是全局表（和 cursorTypesBuiltIn 一样），供未来渲染循环消费。
================================================================================
]]

CursorData = {
	size = 18,
	enabled = false,
	color = tocolor(255, 255, 255, 255),
	-- 当前 hover 的光标类型（降级占位，未来 hover 层更新；老版在 MouseData.cursorType）
	currentType = "arrow",
}

function dgsSetCustomCursorImage(cursorType, image, rotation, rotationCenter, offset, scale)
	if not cursorType then
		-- 老版：从当前 style 加载所有内置光标纹理。新版无 styleManager，降级返回 false。
		return false
	end
	if not (type(cursorType) == "string" and cursorTypesBuiltIn[cursorType]) then
		error(dgsGenAsrt(cursorType, "dgsSetCustomCursorImage", 1, "string", nil, nil, "unsupported type"))
	end
	if image then
		if not isMaterial(image) then
			error(dgsGenAsrt(image, "dgsSetCustomCursorImage", 2, "material"))
		end
		CursorData[cursorType] = {
			image,
			rotation or 0,
			rotationCenter or { 0, 0 },
			offset or { 0, 0 },
			scale,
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
	-- 老版返回 MouseData.cursorType（hover 状态）；新版无 hover 追踪，降级返回 currentType。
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

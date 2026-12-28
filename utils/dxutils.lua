--[[
================================================================================
DXUtils - 绘图工具库
================================================================================

包含 DirectX 绘图相关的包装函数和工具
]]

-- ==================== 图片 ====================

-- 贴图、画布、着色器、svg 直接画；插件（圆角矩形、动图、模糊框……）用它自己注册的画法。
-- image 也可以是 { 贴图, u, v, 宽, 高 } 这样的一块，或者 nil / false（画纯色）。
function dgsDrawImage(posX, posY, width, height, image, rotation, rotationX, rotationY, color, postGUI)
	if not image then return dxDrawRectangle(posX, posY, width, height, color, postGUI) end
	if type(image) == "table" and not image.dt then
		return dxDrawImageSection(posX, posY, width, height, image[2], image[3], image[4], image[5], image[1], rotation, rotationX, rotationY, color, postGUI)
	end
	local drawer = dgsFindDrawer(image)
	if drawer then
		return drawer(posX, posY, width, height, nil, nil, nil, nil, image, rotation, rotationX, rotationY, color, postGUI)
	end
	return dxDrawImage(posX, posY, width, height, image, rotation or 0, rotationX or 0, rotationY or 0, color, postGUI)
end

-- 只画图片的一块。着色器没有像素大小，按画出来的宽高算，靠它的 UV 参数切
function dgsDrawImageSection(posX, posY, width, height, u, v, usize, vsize, image, rotation, rotationX, rotationY, color, postGUI)
	local drawer = dgsFindDrawer(image)
	if drawer then
		return drawer(posX, posY, width, height, u, v, usize, vsize, image, rotation, rotationX, rotationY, color, postGUI)
	end
	if getElementType(image) == "shader" then
		dgsDrawCall(dgsSetShaderUV, image, { u / width, v / height, usize / width, vsize / height })
		return dxDrawImage(posX, posY, width, height, image, rotation or 0, rotationX or 0, rotationY or 0, color, postGUI)
	end
	return dxDrawImageSection(posX, posY, width, height, u, v, usize, vsize, image, rotation or 0, rotationX or 0, rotationY or 0, color, postGUI)
end
function dgsSetShaderUV(shader, uv) dxSetShaderValue(shader, "UV", uv) end

-- ==================== 文字 ====================

function dgsDrawText(text,leftX,topY,rightX,bottomY,color,scaleX,scaleY,font,alignX,alignY,clip,wordBreak,postGUI,colorCoded,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing,shadowOffsetX,shadowOffsetY,shadowColor,shadowIsOutline,shadowFont)
	-- 处理不同类型的 text 参数
	if type(text) == "table" then
		-- 检查是否是 textRenderer 对象或其他自定义渲染器
		local pluginType = dgsGetPluginType(text)
		local drawer = dgsGetCustomTextureDrawer(pluginType)
		if drawer and not dgsIsCustomTextureDisabled(text) then
			dgsDrawType = "text"
			return drawer(text,leftX,topY,rightX,bottomY,color,scaleX,scaleY,font,alignX,alignY,clip,wordBreak,postGUI,colorCoded,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
		else
			-- 如果是其他表类型，尝试调用其绘制方法
			-- 比如 textRenderer 有特定的绘制接口
			if text.render and type(text.render) == "function" then
				return text:render(leftX, topY, rightX, bottomY, color, scaleX or 1, scaleY or 1, font or "default", alignX or "left", alignY or "top")
			end
			-- 否则，尝试转换为字符串
			text = tostring(text)
		end
	end
	
	-- 确保 text 是字符串
	if type(text) ~= "string" then
		text = tostring(text) or ""
	end
	
	if shadowOffsetX then
		local shadowText = text
		if colorCoded then
			shadowText = shadowText:gsub("#%x%x%x%x%x%x","") or shadowText
		end
		shadowFont = shadowFont or font or "default"
		if not shadowIsOutline or shadowIsOutline == 0 then
			dgsDrawText(shadowText,leftX+shadowOffsetX,topY+shadowOffsetY,rightX+shadowOffsetX,bottomY+shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
		elseif shadowIsOutline == true or shadowIsOutline == 1 then
			dgsDrawText(shadowText,leftX+shadowOffsetX,topY+shadowOffsetY,rightX+shadowOffsetX,bottomY+shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX-shadowOffsetX,topY+shadowOffsetY,rightX-shadowOffsetX,bottomY+shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX-shadowOffsetX,topY-shadowOffsetY,rightX-shadowOffsetX,bottomY-shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX+shadowOffsetX,topY-shadowOffsetY,rightX+shadowOffsetX,bottomY-shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
		elseif shadowIsOutline == 2 then
			dgsDrawText(shadowText,leftX+shadowOffsetX,topY+shadowOffsetY,rightX+shadowOffsetX,bottomY+shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX-shadowOffsetX,topY+shadowOffsetY,rightX-shadowOffsetX,bottomY+shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX-shadowOffsetX,topY-shadowOffsetY,rightX-shadowOffsetX,bottomY-shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX+shadowOffsetX,topY-shadowOffsetY,rightX+shadowOffsetX,bottomY-shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX,topY+shadowOffsetY,rightX,bottomY+shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX-shadowOffsetX,topY,rightX-shadowOffsetX,bottomY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX,topY-shadowOffsetY,rightX,bottomY-shadowOffsetY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
			dgsDrawText(shadowText,leftX+shadowOffsetX,topY,rightX+shadowOffsetX,bottomY,shadowColor,scaleX or 1,scaleY or 1,shadowFont,alignX or "left",alignY or "top",clip,wordBreak,postGUI,false,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing)
		end
	end
	if not dxDrawText(text,leftX,topY,rightX,bottomY,color,scaleX or 1,scaleY or 1,font or "default",alignX or "left",alignY or "top",clip,wordBreak,postGUI,colorCoded,subPixelPositioning,fRot,fRotCenterX,fRotCenterY,flineSpacing) then
		return false
	end
	return true
end

-- ==================== 像素格式检测 ====================

function dgsIsPixelPNG(pixel)
	local pngHeader = string.char(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
	local pngTail = string.char(0xAE, 0x42, 0x60, 0x82)
	return #pixel >= 12 and pixel:sub(1,8) == pngHeader and pixel:sub(-4) == pngTail
end

function dgsIsPixelJPEG(pixel)
	local JpegHeader = string.char(0xFF, 0xD8, 0xFF)
	local JpegTail = string.char(0xFF, 0xD9)
	if #pixel >= 5 and pixel:sub(1,3) == JpegHeader and pixel:sub(-2) == JpegTail then
		local uiSeg1Size = pixel:sub(5,5):byte()*256+pixel:sub(6,6):byte()
		return uiSeg1Size + 5 < #pixel and pixel:sub(5+uiSeg1Size,5+uiSeg1Size):byte() == 0xFF
	end
    return false
end

function dgsIsPixelDDS(pixel)
	local ddsHeader = string.char(0x44, 0x44, 0x53, 0x20)
	return #pixel >= 4 and pixel:sub(1,4) == ddsHeader
end

function dgsGetPixelsFormat(pixels)
    if dgsIsPixelPNG(pixels) then return "png" end
    if dgsIsPixelJPEG(pixels) then return "jpeg" end
    if dgsIsPixelDDS(pixels) then return "dds" end
    if (#pixels >= 8) then
		local widA,widB = pixels:sub(-4,-3):byte(1,2)
		local width = widA*256+widB
		local heiA,heiB = pixels:sub(-2,-1):byte(1,2)
		local height = heiA*256+heiB
		if #pixels == width * height * 4 + 4 then return "plain" end
    end
	return false
end

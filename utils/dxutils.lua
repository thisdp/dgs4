--[[
================================================================================
DXUtils - 绘图工具库
================================================================================

包含 DirectX 绘图相关的包装函数和工具
]]

-- ==================== DX Utility ====================
dgsDrawType = nil

function dgsDrawImage(posX,posY,width,height,image,rotation,rotationX,rotationY,color,postGUI,isInRndTgt)
	if image then
		local dgsBasicType = dgsGetType(image)
		if dgsBasicType == "table" then
			dxDrawImageSection(posX,posY,width,height,image[2],image[3],image[4],image[5],image[1],rotation,rotationX,rotationY,color,postGUI)
		else
			-- 插件对象优先：元素用 dt.asPlugin 声明自己是可绘制插件，
			-- 绘制函数从 gDGSCustomTexture 取（dgsCustomRenderer 走的就是这条路）。
			-- 老代码这里有个 "dgs-dxcustomrenderer" 特例分支，但新元素的类型名是
			-- "dgs-customrenderer"，永远匹配不上，于是掉进下面的原生分支并对
			-- 未定义的 dgsElementData 取索引。去掉特例、统一走注册表，
			-- 就少了一个"两处名字必须一致"的失配点。
			local pluginType = dgsGetPluginType(image)
			local drawer = dgsGetCustomTextureDrawer(pluginType)
			if drawer and not dgsIsCustomTextureDisabled(image) then
				dgsDrawType = "image"
				drawer(posX,posY,width,height,nil,nil,nil,nil,image,rotation,rotationX,rotationY,color,postGUI,isInRndTgt)
			else
				local blendMode
				if isInRndTgt and dgsBasicType == "shader" then
					blendMode = dxGetBlendMode()
					dxSetBlendMode("blend")
				end
				if not dxDrawImage(posX,posY,width,height,image,rotation,rotationX,rotationY,color,postGUI) then
					if debugMode then
						-- 原代码此处是 dgsElementData[self]，而这两个函数里根本没有 self ——
						-- 追踪目标应当是正在绘制的那个 image。
						local debugTrace = dgsGetDrawableDebugTrace(image)
						local thisTrace = debug.getinfo(2)
						if debugTrace then
							local line,file = debugTrace.line,debugTrace.file
							outputDebugString("dgsDrawImage("..thisTrace.source..":"..thisTrace.currentline..") failed at element created at "..file..":"..line,2)
						else
							outputDebugString("dgsDrawImage("..thisTrace.source..":"..thisTrace.currentline..") failed unable to trace",2)
						end
					end
				end
				if blendMode then dxSetBlendMode(blendMode) end
			end
		end
	else
		dxDrawRectangle(posX,posY,width,height,color,postGUI)
	end
	return true
end

function dgsDrawImageSection(posX,posY,width,height,u,v,usize,vsize,image,rotation,rotationX,rotationY,color,postGUI,isInRndTgt)
	local dgsBasicType = dgsGetType(image)
	local pluginType = dgsGetPluginType(image)
	local drawer = dgsGetCustomTextureDrawer(pluginType)
	if drawer and not dgsIsCustomTextureDisabled(image) then
		drawer(posX,posY,width,height,nil,nil,nil,nil,image,rotation,rotationX,rotationY,color,postGUI,isInRndTgt)
	else
		local blendMode
		if dgsBasicType == "shader" then
			dxSetShaderValue(image,"UV",u/width,v/height,usize/width,vsize/height)
			if isInRndTgt then
				blendMode = dxGetBlendMode()
				dxSetBlendMode("blend")
			end
			if not dgsDrawImage(posX,posY,width,height,image,rotation,rotationX,rotationY,color,postGUI) then
				if debugMode then
					local debugTrace = dgsGetDrawableDebugTrace(image)
					local thisTrace = debug.getinfo(2)
					if debugTrace then
						local line,file = debugTrace.line,debugTrace.file
						outputDebugString("↑Caused by dgsDrawImageSection("..thisTrace.source..":"..thisTrace.currentline..") failed at the element ("..file..":"..line..")",4)
					else
						outputDebugString("↑Caused by dgsDrawImageSection("..thisTrace.source..":"..thisTrace.currentline..") failed unable to trace",4)
					end
				end
			end
			dxSetShaderValue(image,"UV",0,0,1,1)	--Reset UV
		else
			if not dxDrawImageSection(posX,posY,width,height,u,v,usize,vsize,image,rotation,rotationX,rotationY,color,postGUI) then
				if debugMode then
					local debugTrace = dgsGetDrawableDebugTrace(image)
					local thisTrace = debug.getinfo(2)
					if debugTrace then
						local line,file = debugTrace.line,debugTrace.file
						outputDebugString("↑Caused by dgsDrawImageSection("..thisTrace.source..":"..thisTrace.currentline..") failed at the element ("..file..":"..line..")",4)
					else
						outputDebugString("↑Caused by dgsDrawImageSection("..thisTrace.source..":"..thisTrace.currentline..") failed unable to trace",4)
					end
				end
			end
		end
		if blendMode then dxSetBlendMode(blendMode) end
	end
	return true
end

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
		if debugMode then
			local debugTrace = dgsGetDrawableDebugTrace(text)
			local thisTrace = debug.getinfo(2)
			if debugTrace then
				local line,file = debugTrace.line,debugTrace.file
				outputDebugString("↑Caused by dgsDrawText("..thisTrace.source..":"..thisTrace.currentline..") failed at the element("..file..":"..line..")",4,255,200,100)
			else
				outputDebugString("↑Caused by dgsDrawText("..thisTrace.source..":"..thisTrace.currentline..") failed unable to trace",4,255,140,50)
			end
		end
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

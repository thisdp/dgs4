--[[
================================================================================
DGS4 LabelBlurEffect — dgsCreateBlurTextEffect
================================================================================

给 dgsLabel 文本加"模糊垫底"效果：模糊文本画在清晰文本下方，形成发光/阴影感。

相对老版 plugin/labelBlurEffect.lua 的改动：
  1. 【去掉 CustomRenderer 中间层】老版用 dgsCreateCustomRenderer 把文本捕获到
     RenderTarget，再让 BlurBox 以该 RT 为源。新版 CustomRenderer 的"RT 回画"语义
     尚未与老版对齐（useRenderTarget 时 render() 不把 RT 画回屏幕），因此这里直接
     用 dxCreateRenderTarget 捕获文本，行为等价、依赖更少。
  2. 【渲染注入走 customRenderers.preRender】老版用 functionRunBefore/functions 字符串
     注入。新版用 dgsElement:setCustomPreRender 挂函数，由 main.lua 的 dgsRenderElement
     在主渲染前调用（签名 (x, y, w, h, element)）。
  3. 【尺寸同步改为逐帧懒重建】老版监听 onDgsSizeChange。新版尺寸系统尚未触发该事件，
     因此改为在 preRender 里比对当前绝对尺寸，变化时才重建 RT（无变化仅一次比较）。
  4. offsetx/offsety 参数保持声明但暂未启用（与老版一致，硬编码为 0）。

依赖：
  - dgsBlurBox（plugin/dgsBlurBox.lua）—— 高斯模糊，source 用 setSourceTexture 设置
  - blurBox.fx（plugin/BlurBox/blurBox.fx）—— 模糊 shader；缺失时 BlurBox 回退为半透明矩形
  - customRenderers.preRender（通用底层，main.lua 消费）
================================================================================
]]

local isElement = isElement
local destroyElement = destroyElement
local dxCreateRenderTarget = dxCreateRenderTarget
local dxSetRenderTarget = dxSetRenderTarget
local dxDrawText = dxDrawText
local math_floor = math.floor

-- 把 label 文本画到 RT。text 为 table（分段/富文本）时不处理，静默跳过——
-- 分段文本的模糊需要逐段重排，超出本插件范围（老版同样只支持纯 string）。
local function drawLabelTextToRT(label, rt, w, h)
	local text = label.dt.text
	if type(text) ~= "string" or text == "" then return end

	local ts = label.dt.textSize
	local al = label.dt.alignment
	dxSetRenderTarget(rt, true)
	dxDrawText(text, 0, 0, w, h, label.dt.textColor,
		ts[1], label.dt.font,
		al[1], al[2],
		label.dt.clip, label.dt.wordBreak, false, label.dt.colorCoded)
	dxSetRenderTarget()
end

-- @dgsLazy 首次调用 dgsCreateBlurTextEffect 才加载
function dgsCreateBlurTextEffect(label, offsetx, offsety, level, intensity, brightness)
	if not (type(label) == "table" and label.dt and label.dt.type == "dgs-label") then
		error(dgsGenAsrt(label, "dgsCreateBlurTextEffect", 1, "dgs-dxlabel"), 2)
	end

	-- BlurBox：source 稍后在 preRender 里用 setSourceTexture 绑定 RT。
	-- 构造后立即移出渲染树 —— 它只作为模糊工具被 preRender 手动调用，
	-- 若留在根元素列表会被渲染树额外画一次（位置/顺序都不对）。
	local blurbox = dgsBlurBox(nil, 0, 0, 1, 1, level or 5)
	dgsRemoveRootElement(blurbox)
	blurbox:setBlurIntensity(intensity or 1.0)
	blurbox:setBrightness(brightness or 1.0)

	-- RT 懒重建状态（闭包变量）
	local rt = nil
	local rtW, rtH = 0, 0

	-- 每帧：捕获 label 文本 → RT → BlurBox 模糊，画在 label 下方
	local function renderBlur(x, y, w, h, el)
		w = math_floor(w)
		h = math_floor(h)
		if w <= 0 or h <= 0 then return end

		-- 尺寸变化时才重建 RT（平时仅一次整数比较）
		if rtW ~= w or rtH ~= h or not isElement(rt) then
			if isElement(rt) then destroyElement(rt) end
			rt = dxCreateRenderTarget(w, h, true)
			if isElement(rt) then
				blurbox:setSourceTexture(rt)
				rtW, rtH = w, h
			else
				rt = nil
				rtW, rtH = 0, 0
				return
			end
		end

		drawLabelTextToRT(label, rt, w, h)

		-- 直接调 BlurBox 的内部渲染，坐标用 label 当前矩形（不依赖其 cache）
		local a = math.floor(getA(blurbox.dt.color) * blurbox.dt.transparent)
		if not blurbox:_renderBlurPass(x, y, w, h, a, blurbox.dt.postGUI) then
			blurbox:_renderFallback(x, y, w, h, a, blurbox.dt.postGUI)
		end
	end

	label:setCustomPreRender(renderBlur)

	-- 生命周期：label 销毁时，blurbox 走 destructionList，RT 走 MTA 原生销毁事件。
	label:addToDestructionList(blurbox)
	addEventHandler("onClientElementDestroy", label:getMTAElement(), function()
		if isElement(rt) then destroyElement(rt) end
	end, false)

	-- API 兼容记录（老版设 label.blurBox / label.blurEffect）
	label.dt.blurBox = blurbox
	label.dt.blurEffect = blurbox

	return blurbox
end

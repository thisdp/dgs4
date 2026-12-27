--[[
================================================================================
事件系统（通用底层）
================================================================================

本文件提供三类能力：

  1. DGSFastEvent — 快速事件表，绕开 MTA 的 triggerEvent 开销，
     用于每帧都会触发的高频事件（onDgsRender / onDgsMouseStay / onDgsPositionChange）。
     处理器以"全局函数名"注册，因为高频路径上 _G 查表比闭包调用更省。

  2. dgsAddEventHandler / dgsRemoveEventHandler — 旧版 API 兼容层。
     旧版签名是 (事件名, 元素句柄, "全局函数名")，句柄既可能是 DGS 实例，
     也可能是 MTA Element。本文件通过 gElementsByMTAElement 把两者统一解析成实例。

  3. dgsTriggerEvent — 同时触发快速事件与 MTA 原生事件。

注意：本文件在 meta.xml 中以普通 <script> 加载，不走宏预处理器，
      因此这里不能使用 mts*/mtr*/grtc*/getR 等宏。
]]

-- ==================== 事件注册表（关键）====================
--
-- MTA 要求：任何自定义事件必须先 addEvent(name) 注册，之后
-- addEventHandler / triggerEvent 才会生效。未注册的事件调用会静默失败
-- （addEventHandler 返回 false，triggerEvent 返回 false），
-- 表现为"事件系统整体不工作"却没有任何报错。
--
-- 命名约定（本项目统一采用 onDgs* 前缀）：
--   · 输入事件   onDgsMouseXxx / onDgsKeyXxx / onDgsFocus ...  由 main.lua 分发
--   · 组件语义   onDgsTextChange / onDgsSelectorSelect ...     由元素自己触发
--   · 插件事件   onDgsMediaXxx / onDgsBrowserXxx ...
--
-- 第二个参数 allowRemoteTrigger 一律为 false：这些都是纯客户端 GUI 事件，
-- 没有任何需要服务端触发它们的理由，放开只会扩大攻击面。
--
-- 新增事件时请在这里登记，否则它对 addEventHandler 不可见。

DGSEvents = {
	-- ── 输入事件（main.lua 分发）──
	"onDgsMouseEnter", "onDgsMouseLeave", "onDgsMouseMove", "onDgsMouseStay",
	"onDgsMouseDown", "onDgsMouseUp", "onDgsMouseClick",
	"onDgsMouseDoubleClick", "onDgsMouseWheel",
	"onDgsMousePreClick", "onDgsMouseMultiClick", "onDgsMouseDrag",
	"onDgsMouseClickUp", "onDgsMouseClickDown",
	"onDgsMouseDoubleClickUp", "onDgsMouseDoubleClickDown", "onDgsMouseHover",
	"onDgsFocus", "onDgsBlur",
	"onDgsKey", "onDgsKeyDown", "onDgsKeyUp", "onDgsCharacter",

	-- ── 元素生命周期 ──
	"onDgsCreate", "onDgsDestroy", "onDgsPluginCreate",
	"onDgsPreRender", "onDgsRender", "onDgsElementRender",

	-- ── 几何 / 状态变化 ──
	"onDgsPositionChange", "onDgsSizeChange", "onDgsPropertyChange",
	"onDgsElementMove", "onDgsElementSize", "onDgsElementEnter", "onDgsElementLeave",
	"onDgsStopMoving", "onDgsStopSizing", "onDgsStopAlphaing", "onDgsStopAniming",
	"onDgsCursorTypeChange", "onDgsCursorStateChange", "onDgsTranslationTableChange",

	-- ── 滚动 / 容器 ──
	"onDgsScroll", "onDgsElementScroll", "onDgsWindowClose",

	-- ── 表单控件 ──
	"onDgsTextChange", "onDgsStateChange",
	"onDgsCheckBoxChange", "onDgsRadioButtonChange", "onDgsSwitchButtonStateChange",
	"onDgsProgressBarChange", "onDgsComboBoxSelect", "onDgsComboBoxStateChange",
	"onDgsSelectorSelect",
	"onDgsEditPreSwitch", "onDgsEditSwitched", "onDgsEditAccepted",

	-- ── 导航 / 列表 ──
	"onDgsTabSelect", "onDgsTabPanelTabSelect",
	"onDgsMenuSelect", "onDgsMenuHover",
	"onDgsGridListSelect", "onDgsGridListHover", "onDgsGridListItemDoubleClick",
	"onDgsTableSelect", "onDgsTableClick", "onDgsTableDoubleClick", "onDgsTableColumnClick",
	"onDgsGridViewSelect", "onDgsGridViewClick", "onDgsGridViewDoubleClick",

	-- ── 拖放 / 粘贴 / 表单 ──
	"onDgsDrop", "onDgsDrag", "onDgsStart", "onDgsPaste", "onDgsFormSubmit",

	-- ── 插件：浏览器 ──
	"onDgsBrowserCreated", "onDgsBrowserDocumentReady",
	"onDgsBrowserNavigate", "onDgsBrowserLoadingStart",

	-- ── 插件：媒体 ──
	"onDgsMediaPlay", "onDgsMediaPause", "onDgsMediaStop", "onDgsMediaEnd",
	"onDgsMediaLoaded", "onDgsMediaTimeUpdate", "onDgsMediaBrowserReturn",

	-- ── 插件：调色板 / 远程资源 ──
	"onDgsColorPickerSelect", "onDgsColorPickerChange",
	"onDgsColorPickerComponentSelectorChange",
	"onDgsRemoteImageLoad", "onDgsQRCodeLoad",
}

-- 内部事件：需要服务端触发，因此 allowRemoteTrigger = true。
-- 命名带 DGSI_ 前缀以便和公开事件区分。
DGSInternalEvents = {
	"DGSI_Paste", "DGSI_ReceiveIP", "DGSI_ReceiveQRCode", "DGSI_ReceiveRemoteImage",
	"DGSI_onDebug", "DGSI_onDebugRequestContext", "DGSI_onDebugSendContext", "DGSI_onImport",
}

function dgsRegisterAllEvents()
	local addEvent = addEvent
	local count = 0

	for i = 1, #DGSEvents do
		-- addEvent 对已注册的事件返回 false，重复加载资源时不会报错
		if addEvent(DGSEvents[i], false) then count = count + 1 end
	end
	for i = 1, #DGSInternalEvents do
		if addEvent(DGSInternalEvents[i], true) then count = count + 1 end
	end

	return count
end

-- 立即注册。必须早于任何 addEventHandler / triggerEvent。
dgsRegisterAllEvents()

-- ==================== 快速事件表 ====================

DGSFastEvent = {}

function dgsRegisterFastEventHandler(eventName, fncName)
	if type(eventName) ~= "string" or type(fncName) ~= "string" then return false end
	if not DGSFastEvent[eventName] then DGSFastEvent[eventName] = {} end
	DGSFastEvent[eventName][#DGSFastEvent[eventName] + 1] = fncName
	return true
end

function dgsRemoveFastEventHandler(eventName, fncName)
	local handlers = DGSFastEvent[eventName]
	if not handlers then return false end
	return table.removeItemFromArray(handlers, fncName)
end

function dgsTriggerFastEvent(eventName, ...)
	local handlers = DGSFastEvent[eventName]
	if not handlers then return end
	for i = 1, #handlers do
		local fnc = _G[handlers[i]]
		if type(fnc) == "function" then
			fnc(...)
		end
	end
end

-- ==================== 句柄解析（通用底层核心工具）====================

-- 把任意句柄统一解析成 DGS 实例。
-- 接受：DGS 实例（table）、MTA Element（userdata）、nil。
-- 返回：实例，或 nil。
function dgsResolveInstance(handle)
	if type(handle) == "table" then
		-- 已经是 DGS 实例（带 dt 表）
		return handle.dt and handle or nil
	elseif isElement(handle) then
		-- MTA Element：优先查反查表；查不到就在事件源链上逐层向上找
		local instance = gElementsByMTAElement[handle]
		if instance then return instance end
		local parent = getElementParent(handle)
		while parent and parent ~= root do
			instance = gElementsByMTAElement[parent]
			if instance then return instance end
			parent = getElementParent(parent)
		end
	end
	return nil
end

-- 把任意句柄解析成可用于 addEventHandler 的 MTA Element。
-- 实例取其 dt.element；已经是 MTA Element 的原样返回。
function dgsResolveMTAElement(handle)
	if isElement(handle) then return handle end
	if type(handle) == "table" and handle.dt then return handle.dt.element end
	return nil
end

-- ==================== 旧版 API 兼容层 ====================

-- 旧版签名：(事件名, 元素句柄, 处理器函数名 或 函数, ...)
-- 旧版用 dgsElementData[element] 记录处理器，新版记录在 instance.dt.eventHandlers。
function dgsAddEventHandler(eventName, element, fncName, ...)
	local fnc = type(fncName) == "function" and fncName or _G[fncName]
	if type(fnc) ~= "function" then
		outputDebugString("[DGS] dgsAddEventHandler: handler '" .. tostring(fncName) ..
			"' is not a function", 2)
		return false
	end

	local mtaElement = dgsResolveMTAElement(element) or root
	if not addEventHandler(eventName, mtaElement, fnc, ...) then
		return false
	end

	-- 记录以便 dgsRemoveEventHandler 能按名字反查
	local instance = dgsResolveInstance(element)
	if instance then
		local dt = instance.dt
		if not dt.eventHandlers then dt.eventHandlers = {} end
		local handlers = dt.eventHandlers
		handlers[#handlers + 1] = {eventName, fncName, fnc, ...}
	end
	return true
end

function dgsRemoveEventHandler(eventName, element, fncName)
	local instance = dgsResolveInstance(element)
	local handlers = instance and instance.dt.eventHandlers
	if not handlers then return true end

	local mtaElement = instance.dt.element
	for i = 1, #handlers do
		local record = handlers[i]
		if record[1] == eventName and record[2] == fncName then
			table.remove(handlers, i)
			removeEventHandler(eventName, mtaElement, record[3])
			return true
		end
	end
	return false
end

-- 同时触发快速事件表与 MTA 原生事件。
-- 触发事件会改写 sourceResource / sourceResourceRoot，这里做保存还原。
function dgsTriggerEvent(eventName, element, ...)
	local sRes = sourceResource
	local sResRoot = sourceResourceRoot

	dgsTriggerFastEvent(eventName, element, ...)

	local result = true
	local mtaElement = dgsResolveMTAElement(element)
	if mtaElement then
		result = triggerEvent(eventName, mtaElement, ...)
	end

	sourceResource = sRes
	sourceResourceRoot = sResRoot
	return result
end

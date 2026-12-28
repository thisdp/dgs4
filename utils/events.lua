--[[
================================================================================
Event system (shared low-level layer)
================================================================================

This file provides three kinds of capability:

  1. DGSFastEvent — a fast event table that bypasses MTA's triggerEvent overhead,
     for high-frequency events fired every frame (onDgsRender / onDgsMouseStay / onDgsPositionChange).
     Handlers are registered by "global function name" because on the hot path a _G lookup is cheaper than a closure call.

  2. dgsAddEventHandler / dgsRemoveEventHandler — the old API compatibility layer.
     The old signature is (event name, element handle, "global function name"); the handle may be a DGS instance
     or an MTA Element. This file resolves both to an instance through gElementsByMTAElement.

  3. dgsTriggerEvent — fires both fast events and MTA native events.

Note: this file is loaded as a plain <script> in meta.xml, without the macro preprocessor,
      so it cannot use macros such as mts*/mtr*/grtc*/getR.
]]

-- ==================== Event registry (important) ====================
--
-- MTA requires every custom event to be registered with addEvent(name) first; only then
-- do addEventHandler / triggerEvent work. Calls on unregistered events fail silently
-- (addEventHandler returns false, triggerEvent returns false),
-- which looks like "the whole event system does not work" with no error at all.
--
-- Naming convention (this project consistently uses the onDgs* prefix):
--   · Input events   onDgsMouseXxx / onDgsKeyXxx / onDgsFocus ...  dispatched by main.lua
--   · Component semantics   onDgsTextChange / onDgsSelectorSelect ...  fired by the element itself
--   · Plugin events   onDgsMediaXxx / onDgsBrowserXxx ...
--
-- The second argument allowRemoteTrigger is always false: these are purely client-side GUI events,
-- so there is no reason for the server to trigger them, and allowing it would only enlarge the attack surface.
--
-- When adding an event, register it here, otherwise addEventHandler will not see it.

DGSEvents = {
	-- ── Input events (dispatched by main.lua) ──
	"onDgsMouseEnter", "onDgsMouseLeave", "onDgsMouseMove", "onDgsMouseStay",
	"onDgsMouseDown", "onDgsMouseUp", "onDgsMouseClick",
	"onDgsMouseDoubleClick", "onDgsMouseWheel",
	"onDgsMousePreClick", "onDgsMouseMultiClick", "onDgsMouseDrag",
	"onDgsMouseClickUp", "onDgsMouseClickDown",
	"onDgsMouseDoubleClickUp", "onDgsMouseDoubleClickDown", "onDgsMouseHover",
	"onDgsFocus", "onDgsBlur",
	"onDgsKey", "onDgsKeyDown", "onDgsKeyUp", "onDgsCharacter",

	-- ── Element lifecycle ──
	"onDgsCreate", "onDgsDestroy", "onDgsPluginCreate",
	"onDgsPreRender", "onDgsRender", "onDgsElementRender",

	-- ── Geometry / state changes ──
	"onDgsPositionChange", "onDgsSizeChange", "onDgsPropertyChange",
	"onDgsElementMove", "onDgsElementSize", "onDgsElementEnter", "onDgsElementLeave",
	"onDgsStopMoving", "onDgsStopSizing", "onDgsStopAlphaing", "onDgsStopAniming",
	"onDgsCursorTypeChange", "onDgsCursorStateChange", "onDgsTranslationTableChange",

	-- ── Scrolling / containers ──
	"onDgsScroll", "onDgsElementScroll", "onDgsWindowClose",

	-- ── Form controls ──
	"onDgsTextChange", "onDgsTextLinkClick", "onDgsStateChange",
	"onDgsCheckBoxChange", "onDgsRadioButtonChange", "onDgsSwitchButtonStateChange",
	"onDgsProgressBarChange", "onDgsComboBoxSelect", "onDgsComboBoxStateChange",
	"onDgsSelectorSelect",
	"onDgsEditPreSwitch", "onDgsEditSwitched", "onDgsEditAccepted",

	-- ── Navigation / lists ──
	"onDgsTabSelect", "onDgsTabPanelTabSelect",
	"onDgsMenuSelect", "onDgsMenuHover",
	"onDgsGridListSelect", "onDgsGridListHover", "onDgsGridListItemDoubleClick",
	"onDgsTableSelect", "onDgsTableClick", "onDgsTableDoubleClick", "onDgsTableColumnClick",
	"onDgsGridViewSelect", "onDgsGridViewClick", "onDgsGridViewDoubleClick",

	-- ── Drag and drop / paste / forms ──
	"onDgsDrop", "onDgsDrag", "onDgsStart", "onDgsPaste", "onDgsFormSubmit",


	-- ── Plugins: media ──
	"onDgsMediaPlay", "onDgsMediaPause", "onDgsMediaStop", "onDgsMediaEnd",
	"onDgsMediaLoaded", "onDgsMediaTimeUpdate", "onDgsMediaBrowserReturn",

	-- ── Plugins: color picker / remote resources ──
	"onDgsColorPickerSelect", "onDgsColorPickerChange",
	"onDgsColorPickerComponentSelectorChange",
	"onDgsRemoteImageLoad", "onDgsQRCodeLoad", "onDgsGIFPlay", "onDgsGIFStop",
	"DGSI_onTrace", "DGSI_onDebugTracer",		-- Track which line created an element when debugging (compat/import.lua)
}

-- Internal event: needs to be triggered by the server, so allowRemoteTrigger = true.
-- The names use the DGSI_ prefix to distinguish them from public events.
DGSInternalEvents = {
	"DGSI_Paste", "DGSI_ReceiveIP", "DGSI_ReceiveQRCode", "DGSI_ReceiveRemoteImage",
	"DGSI_onDebug", "DGSI_onDebugRequestContext", "DGSI_onDebugSendContext", "DGSI_onImport",
}

function dgsRegisterAllEvents()
	local addEvent = addEvent
	local count = 0

	for i = 1, #DGSEvents do
		-- addEvent returns false for an already registered event, so reloading the resource does not error
		if addEvent(DGSEvents[i], false) then count = count + 1 end
	end
	for i = 1, #DGSInternalEvents do
		if addEvent(DGSInternalEvents[i], true) then count = count + 1 end
	end

	return count
end

-- Register immediately. Must happen before any addEventHandler / triggerEvent.
dgsRegisterAllEvents()

-- ==================== Fast event table ====================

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

-- ==================== Handle resolution (core shared low-level tool) ====================

-- Resolve any handle to a DGS instance.
-- Accepts: DGS instance (table), MTA Element (userdata), nil.
-- Returns: the instance, or nil.
function dgsResolveInstance(handle)
	if type(handle) == "table" then
		-- Already a DGS instance (has a dt table)
		return handle.dt and handle or nil
	elseif isElement(handle) then
		-- MTA Element: check the reverse-lookup table first; if not found, walk up the event source chain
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

-- Resolve any handle to an MTA Element usable with addEventHandler.
-- An instance uses its dt.element; an MTA Element is returned as is.
function dgsResolveMTAElement(handle)
	if isElement(handle) then return handle end
	if type(handle) == "table" and handle.dt then return handle.dt.element end
	return nil
end

-- ==================== Old API compatibility layer ====================

-- Old signature: (event name, element handle, handler function name or function, ...)
-- The old version stored handlers in dgsElementData[element]; the new version stores them in instance.dt.eventHandlers.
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

	-- Record it so dgsRemoveEventHandler can look it up by name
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

-- Fire both the fast event table and MTA native events.
-- Firing an event overwrites sourceResource / sourceResourceRoot; save and restore them here.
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

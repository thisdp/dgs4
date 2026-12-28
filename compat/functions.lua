--[[
================================================================================
兼容 DGS 3：通用函数
================================================================================

改东西的函数，第一个参数都可以是一个元素，也可以是一组元素。
]]

local screenW, screenH = guiGetScreenSize()

local function elementOf(instance) return instance and instance.dt.element or false end

-- 取实例，不是 DGS 元素就报错（和 DGS 3 的报错一样指出函数名和第几个参数）
function dgsNeedElement(handle, functionName, argument, typeName)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance or typeName and dgsLegacyTypeName(instance.dt.type) ~= typeName then
        error(dgsGenAsrt(handle, functionName, argument or 1, typeName or "dgs-dxelement"), 3)
    end
    return instance
end
local need = dgsNeedElement

-- 定义一个"改"的函数。action(实例, 参数…)，不返回值就算成功
local function setter(name, action)
    _G[name] = function(handle, ...)
        if type(handle) == "table" and not handle.dt then
            for _, item in pairs(handle) do _G[name](item, ...) end
            return true
        end
        local result = action(need(handle, name), ...)
        return result == nil or result
    end
end

-- ==================== 位置和大小 ====================

function dgsGetPosition(handle, relative, relativeTo)
    local instance = need(handle, "dgsGetPosition")
    if relativeTo then
        dgsUpdateDirtyElements()
        local cache = instance.dt.cache
        local x, y = dgsToScreen(instance, cache.exactX or 0, cache.exactY or 0)
        local other = relativeTo ~= true and dgsResolveInstanceStrict(relativeTo)
        if other then
            local ox, oy = dgsToScreen(other, other.dt.cache.exactX or 0, other.dt.cache.exactY or 0)
            x, y = x - ox, y - oy
        end
        if relative then return x / screenW, y / screenH end
        return x, y
    end
    if not instance.getLocalPosition then return false end
    local position = dgsGetProperty(instance, relative and "rltPos" or "absPos")
    return position[1], position[2]
end

setter("dgsSetPosition", function(instance, x, y, relative, pivotX, pivotY)
    relative = relative and true or false
    local pivot = instance.dt.posPivot
    local w, h
    if pivotX or pivot then
        local size = dgsGetProperty(instance, relative and "rltSize" or "absSize")
        w, h = size[1], size[2]
    end
    if type(pivotX) == "number" then
        x, y = x and x - w * pivotX, y and y - h * (pivotY or pivotX)
    elseif pivotX then
        x, y = x and x - w / 2, y and y - h / 2
    elseif pivot then
        x, y = x and x - w * pivot[1], y and y - h * pivot[2]
    end
    instance:moveTo(x, y, relative)
end)

function dgsGetSize(handle, relative)
    local instance = need(handle, "dgsGetSize")
    if not instance.getPixelSize then return 0, 0 end
    if not relative then return instance:getPixelSize() end
    local size = dgsGetProperty(instance, "rltSize")
    return size[1], size[2]
end

setter("dgsSetSize", function(instance, w, h, relative, pivotX, pivotY)
    relative = relative and true or false
    local pivot = instance.dt.sizePivot
    if pivot and not pivotX then pivotX, pivotY = pivot[1], pivot[2] end
    local ow, oh = instance:getPixelSize()
    instance:resizeTo(w, h, relative)
    if pivotX then
        local nw, nh = instance:getPixelSize()
        local x, y = instance:getLocalPosition()
        x, y = x - (nw - ow) * pivotX, y - (nh - oh) * (pivotY or pivotX)
        if type(instance.dt.position.x) == "table" then
            local pw, ph = instance:getParentSize()
            instance:moveTo(x / pw, y / ph, true)
        else
            instance:moveTo(x, y, false)
        end
    end
end)

setter("dgsCenterElement", function(instance, keepX, keepY)
    local relative = type(instance.dt.position.x) == "table"
    local size = dgsGetProperty(instance, relative and "rltSize" or "absSize")
    local pw, ph = 1, 1
    if not relative then pw, ph = instance:getParentSize() end
    instance:moveTo(not keepX and pw / 2 - size[1] / 2 or nil, not keepY and ph / 2 - size[2] / 2 or nil, relative)
end)

setter("dgsSetPositionAlignment", function(instance, horizontal, vertical)
    local old = instance.dt.positionAlignment or {}
    dgsSetProperty(instance, "positionAlignment", { horizontal or old[1], vertical or old[2] })
end)
function dgsGetPositionAlignment(handle)
    local align = need(handle, "dgsGetPositionAlignment").dt.positionAlignment or {}
    return align[1] or "left", align[2] or "top"
end

-- ==================== 贴在别的元素上 ====================

function dgsAttachElements(handle, target, x, y, w, h, relativePosition, relativeSize)
    local instance, other = need(handle, "dgsAttachElements"), need(target, "dgsAttachElements", 2)
    dgsDetachElements(instance)
    if relativeSize == nil then relativeSize = relativePosition end
    if not w or not h then
        w, h = instance:getPixelSize()
        relativeSize = false
    end
    instance.dt.attachedTo = { other, x or 0, y or 0, relativePosition, w, h, relativeSize }
    other.dt.attachedBy = other.dt.attachedBy or {}
    other.dt.attachedBy[instance] = true
    dgsFollowAttached(other)
    return true
end

-- 跟着目标走：目标的屏幕位置或大小变了以后调用（布局时）
function dgsFollowAttached(target)
    local cache = target.dt.cache
    if not cache.exactX then
        dgsUpdateDirtyElements()
        if not cache.exactX then return end
    end
    for instance in pairs(target.dt.attachedBy) do
        local a = instance.dt.valid and instance.dt.attachedTo
        if a and a[1] == target then
            local x = cache.exactX + (a[4] and cache.exactW * a[2] or a[2])
            local y = cache.exactY + (a[4] and cache.exactH * a[3] or a[3])
            instance:moveTo(x, y, false)
            instance:resizeTo(a[7] and cache.exactW * a[5] or a[5], a[7] and cache.exactH * a[6] or a[6], false)
        else
            target.dt.attachedBy[instance] = nil
        end
    end
    if next(target.dt.attachedBy) == nil then target.dt.attachedBy = nil end
end

function dgsDetachElements(handle)
    local instance = need(handle, "dgsDetachElements")
    local a = instance.dt.attachedTo
    if a and a[1].dt.attachedBy then a[1].dt.attachedBy[instance] = nil end
    instance.dt.attachedTo = nil
    return true
end
function dgsElementIsAttached(handle) return need(handle, "dgsElementIsAttached").dt.attachedTo and true or false end

function dgsAttachToAutoDestroy(element, handle, index)
    if not isElement(element) then return true end
    local data = dgsElementData[handle]
    local instance = dgsResolveInstanceStrict(handle)
    if instance then data = instance.dt end
    if not data then dgsSetData(handle, "autoDestroyList", {}); data = dgsElementData[handle] end
    if not data.autoDestroyList then data.autoDestroyList = {} end
    if index then data.autoDestroyList[index] = element else table.insert(data.autoDestroyList, element) end
    return true
end
function dgsDetachFromAutoDestroy(element, handle)
    local instance = dgsResolveInstanceStrict(handle)
    local list = (instance and instance.dt or dgsElementData[handle] or {}).autoDestroyList or {}
    for key, item in pairs(list) do
        if item == element then
            if type(key) == "number" and key > 0 then table.remove(list, key) else list[key] = nil end
            break
        end
    end
    return true
end

-- ==================== 显示、启用、透明度 ====================

setter("dgsSetVisible", function(instance, visible) instance:setVisible(visible and true or false) end)
function dgsGetVisible(handle, selfOnly)
    local instance = need(handle, "dgsGetVisible")
    if selfOnly then return instance.dt.visible end
    -- 页签的可见标志也用于页眉，不能随选中项覆盖。这里只算内容的有效可见性，
    -- 直接看已选页而不是下一帧才更新的 slot.hidden。页眉本身仍可见。
    local target = instance
    while instance do
        if not instance.dt.visible then return false end
        local parent = instance.parent
        if instance ~= target and instance.dt.type == "dgs-tab" and parent and parent.dt.type == "dgs-tabpanel"
            and parent:getActiveTab() ~= instance then return false end
        instance = parent
    end
    return true
end

setter("dgsSetEnabled", function(instance, enabled) instance:setEnabled(enabled) end)
function dgsGetEnabled(handle, selfOnly)
    local instance = need(handle, "dgsGetEnabled")
    if selfOnly then return instance.dt.enabled end
    while instance do
        if not instance.dt.enabled then return false end
        instance = instance.parent
    end
    return true
end

setter("dgsSetAlpha", function(instance, alpha, absolute) instance:setTransparent(absolute and alpha / 255 or alpha) end)
function dgsGetAlpha(handle, absolute, includeParent)
    local instance = need(handle, "dgsGetAlpha")
    local alpha = instance.dt.transparent or 1
    if includeParent then
        local parent = instance.parent
        while parent do
            alpha = alpha * (parent.dt.transparent or 1)
            parent = parent.parent
        end
    end
    return absolute and alpha * 255 or alpha
end

setter("dgsSetPostGUI", function(instance, state) instance:setPostGUI(state) end)
function dgsGetPostGUI(handle) return need(handle, "dgsGetPostGUI").dt.postGUI end

-- ==================== 文字和字体 ====================

setter("dgsSetText", function(instance, text)
    if instance.setText then return instance:setText(text) end
    if instance.dt.props.text == text then return end           -- 下拉框这类没有文字的元素：只存着，也照样发事件
    instance.dt.props.text = text
    dgsTriggerEvent("onDgsTextChange", instance)
end)
function dgsGetText(handle)
    local instance = need(handle, "dgsGetText")
    if instance.getText then return (instance:getText()) end
    return instance.dt.props.text or false
end

function dgsCreateFont(path, size, bold, quality)
    return dxCreateFont(dgsGetCallerPath(path), size, bold, quality)
end
setter("dgsSetFont", function(instance, font)
    if instance.setFont then instance:setFont(font) else dgsStoreData(instance, "font", font) end
end)
function dgsGetFont(handle)
    local instance = need(handle, "dgsGetFont")
    return instance.dt.font or instance.dt.props.font
end

-- ==================== 声音 ====================

local function slot(instance, key, button)
    local all = instance.dt[key]
    if not all then all = {}; instance.dt[key] = all end
    if not all[button] then all[button] = {} end
    return all[button]
end
function dgsSetClickingSound(handle, path, volume, button, state)
    local instance = need(handle, "dgsSetClickingSound")
    path = dgsGetCallerPath(path)
    button, state = button or "left", state or "down"
    slot(instance, "clickingSound", button)[state] = path
    slot(instance, "clickingSoundVolume", button)[state] = tonumber(volume)
    return true
end
function dgsGetClickingSound(handle, button, state)
    return slot(need(handle, "dgsGetClickingSound"), "clickingSound", button or "left")[state or "down"] or false
end
function dgsSetClickingSoundVolume(handle, volume, button, state)
    slot(need(handle, "dgsSetClickingSoundVolume"), "clickingSoundVolume", button or "left")[state or "down"] = volume
    return true
end
function dgsGetClickingSoundVolume(handle, button, state)
    return slot(need(handle, "dgsGetClickingSoundVolume"), "clickingSoundVolume", button or "left")[state or "down"] or 1
end

-- ==================== 父子和层 ====================

function dgsGetParent(handle)
    local instance = dgsResolveInstanceStrict(handle)
    return instance and elementOf(instance.parent) or false
end
function dgsSetParent(handle, parent)
    local instance = need(handle, "dgsSetParent")
    if parent == resourceRoot then parent = nil end
    return instance:setParent(parent and need(parent, "dgsSetParent", 2) or nil)
end
function dgsGetChildren(handle)
    local out = {}
    for _, child in ipairs(need(handle, "dgsGetChildren").children or {}) do
        if not child.dt.internalPart then out[#out + 1] = child.dt.element end
    end
    return out
end
function dgsGetChild(handle, index) return dgsGetChildren(handle)[index] or false end
function dgsGetRootElement() return resourceRoot end

function dgsBringToFront(handle, _, dontMoveParent, dontFocus)
    local instance = need(handle, "dgsBringToFront")
    dgsRaiseElement(instance, dontMoveParent)
    if not dontFocus then dgsSetFocusedElement(instance) end
    return true
end
function dgsMoveToBack(handle)
    dgsLowerElement(need(handle, "dgsMoveToBack"))
    return true
end

function dgsSetLayer(handle, layer, forceDetach)
    local instance = need(handle, "dgsSetLayer")
    if instance.parent then
        if not forceDetach then return false end
        instance:setParent(nil)
    end
    if (instance.dt.layer or "center") == layer then return false end
    dgsSetElementLayer(instance, layer)
    return true
end
function dgsGetLayer(handle) return need(handle, "dgsGetLayer").dt.layer or "center" end

local function siblings(instance)
    if instance.parent then return instance.parent.children end
    return dgsGetRootElements()
end
function dgsGetCurrentLayerIndex(handle)
    local instance = need(handle, "dgsGetCurrentLayerIndex")
    local index = 0
    for _, item in ipairs(siblings(instance)) do
        if instance.parent or (item.dt.layer or "center") == (instance.dt.layer or "center") then
            index = index + 1
            if item == instance then return index end
        end
    end
    return false
end
function dgsSetCurrentLayerIndex(handle, wanted)
    local instance = need(handle, "dgsSetCurrentLayerIndex")
    if not instance.parent then return dgsSetRootLayerIndex(instance, wanted) end
    local list, layer = siblings(instance), instance.dt.layer or "center"
    table.remove(list, table.find(list, instance))
    local first, count = 0, 0
    for i, item in ipairs(list) do
        if instance.parent or (item.dt.layer or "center") == layer then
            if first == 0 then first = i end
            count = count + 1
        end
    end
    if first == 0 then first = #list + 1 end
    table.insert(list, first + math.clamp(wanted, 1, count + 1) - 1, instance)
    gTreeChanged = true
    return true
end
function dgsGetElementsInLayer(layer)
    layer = layer == true and "bottom" or tostring(layer or "center"):lower()
    if layer ~= "top" and layer ~= "bottom" then layer = "center" end
    local out = {}
    for _, item in ipairs(dgsGetRootElements()) do
        if (item.dt.layer or "center") == layer then out[#out + 1] = item.dt.element end
    end
    return out
end
function dgsGetLayerElements(layer) return #dgsGetElementsInLayer(layer) end

function dgsGetElementsFromResource(res)
    res = res or sourceResource
    local out = {}
    for _, instance in pairs(gElements) do
        if (res == "all" or instance.dt.ownerResource == res) and not instance.dt.internalPart then out[#out + 1] = instance.dt.element end
    end
    return out
end
dgsGetDxGUIFromResource = dgsGetElementsFromResource
function dgsGetDxGUINoParent(bottom) return dgsGetElementsInLayer(bottom and "bottom" or "center") end

function dgsClear(typeName, res)
    for _, element in ipairs(dgsGetElementsFromResource(res == true and "all" or res)) do
        if isElement(element) and (not typeName or dgsGetType(element) == typeName) then destroyElement(element) end
    end
    return true
end

-- ==================== 鼠标、焦点 ====================

function dgsFocus(handle) return dgsSetFocusedElement(need(handle, "dgsFocus")) end
function dgsBlur(handle)
    local instance = handle and need(handle, "dgsBlur")
    local focused = gElementState.focused
    if not instance then return dgsClearFocus() end
    local current = focused
    while current and current ~= instance do current = current.parent end
    if current then dgsSetFocusedElement(instance.parent) end
    return true
end
function dgsIsFocused(handle)
    local instance, current = need(handle, "dgsIsFocused"), gElementState.focused
    while current and current ~= instance do current = current.parent end
    return current ~= nil
end
function dgsGetFocusedGUI() return elementOf(gElementState.focused) end
function dgsGetMouseEnterGUI() return elementOf(gElementState.hovered) end
function dgsGetMouseLeaveGUI() return elementOf(gElementState.lastHovered) end
function dgsGetMouseClickGUI(button) return elementOf(gElementState.captured[button or "left"]) end

local function within(instance)
    local current = gElementState.hovered
    while current and current ~= instance do current = current.parent end
    return current ~= nil
end
function dgsIsMouseWithinGUI(handle)
    if type(handle) == "table" and not handle.dt then
        local out = {}
        for _, item in pairs(handle) do
            if isCursorShowing() and within(need(item, "dgsIsMouseWithinGUI")) then out[item] = true end
        end
        return out
    end
    return isCursorShowing() and within(need(handle, "dgsIsMouseWithinGUI")) or false
end

function dgsSimulateClick(handle, button)
    local instance = need(handle, "dgsSimulateClick")
    dgsUpdateDirtyElements()
    local cache = instance.dt.cache
    local x, y = cache.position.x + cache.size.w / 2, cache.position.y + cache.size.h / 2
    button = button or "left"
    for _, press in ipairs({ "down", "up" }) do
        if instance.dt.valid then dgsTriggerEvent("onDgsMouseClick", instance, button, press, x, y) end
        if instance.dt.valid then
            dgsTriggerEvent(press == "down" and "onDgsMouseClickDown" or "onDgsMouseClickUp", instance, button, press, x, y)
        end
    end
    return true
end

function dgsGetCursorVisible()
    return (isCursorShowing() or isChatBoxInputActive() or isConsoleActive()) and not isMainMenuActive()
end
function dgsGetCursorPosition(relativeTo, relative)
    if not dgsGetCursorVisible() then return false end
    local instance = relativeTo and dgsResolveInstanceStrict(relativeTo)
    -- 脚本可能在两帧之间或 onClientCursorMove 里读取坐标；输入缓存只每帧更新。
    local rx, ry = getCursorPosition()
    local mouseX, mouseY = gInputState.mousePos.screenX, gInputState.mousePos.screenY
    if rx then mouseX, mouseY = rx * screenW, ry * screenH end
    local x, y = mouseX, mouseY
    if instance then
        local lx, ly = x, y
        local surface = dgsFindSurface and dgsFindSurface(instance)
        if surface then
            lx, ly = surface:toCanvas(mouseX, mouseY)
            if not lx then return false end
        end
        dgsUpdateDirtyElements()
        local cache = instance.dt.cache
        lx, ly = lx - (cache.exactX or 0), ly - (cache.exactY or 0)
        if relative then
            local w, h = instance:getPixelSize()
            return lx / w, ly / h
        end
        return lx, ly
    end
    if relative then return x / screenW, y / screenH end
    return x, y
end

function dgsGetMultiClickInterval() return gMultiClickInterval end
function dgsSetMultiClickInterval(interval) gMultiClickInterval = interval return true end
function dgsGetMouseStayDelay() return gMouseStayDelay end
function dgsSetMouseStayDelay(delay) gMouseStayDelay = delay return true end

function dgsGetScreenSize() return guiGetScreenSize() end
function dgsSetInputEnabled(...) return guiSetInputEnabled(...) end
function dgsGetInputEnabled() return guiGetInputEnabled() end
function dgsSetInputMode(...) return guiSetInputMode(...) end
function dgsGetInputMode() return guiGetInputMode() end

-- ==================== 拖动、改大小、拖放 ====================

local function relativeFlag(value) return value ~= false end

function dgsAddMoveHandler(handle, x, y, w, h, xr, yr, wr, hr, force)
    local instance = need(handle, "dgsAddMoveHandler")
    if instance.dt.moveHandlerData and not force then return false end
    instance.dt.moveHandlerData = { x or 0, y or 0, w or 1, h or 1, relativeFlag(xr), relativeFlag(yr), relativeFlag(wr), relativeFlag(hr) }
    return true
end
function dgsRemoveMoveHandler(handle)
    need(handle, "dgsRemoveMoveHandler").dt.moveHandlerData = nil
    return true
end
function dgsIsMoveHandled(handle) return need(handle, "dgsIsMoveHandled").dt.moveHandlerData and true or false end

function dgsAddSizeHandler(handle, left, right, top, bottom, lr, rr, tr, br, force)
    local instance = need(handle, "dgsAddSizeHandler")
    if instance.dt.sizeHandlerData and not force then return false end
    left = left or 0
    right = right or left
    top = top or right
    bottom = bottom or top
    instance.dt.sizeHandlerData = { left, right, top, bottom, relativeFlag(lr), relativeFlag(rr), relativeFlag(tr), relativeFlag(br) }
    return true
end
function dgsRemoveSizeHandler(handle)
    need(handle, "dgsRemoveSizeHandler").dt.sizeHandlerData = nil
    return true
end
function dgsIsSizeHandled(handle) return need(handle, "dgsIsSizeHandled").dt.sizeHandlerData and true or false end

-- ==================== 属性 ====================

-- 别的资源来读：没有的属性返回 false，值是 DGS 实例时换成元素（实例不能跨资源传）
local readProperty = dgsGetProperty
function dgsGetProperty(handle, key)
    local value = readProperty(handle, key)
    if value == nil and isElement(handle) then value = dgsGetData(handle, key) end          -- 插件（着色器、贴图）的数据
    if not sourceResource or sourceResource == resource then return value end
    if type(value) == "table" and value.dt then return value.dt.element end
    return value == nil and false or value
end

local writeProperty = dgsSetProperty
function dgsSetProperty(handle, key, ...)
    if isElement(handle) and not dgsResolveInstanceStrict(handle) and dgsIsType(handle) then return dgsSetData(handle, key, (...)) end
    return writeProperty(handle, key, ...)
end

-- 一次设几个属性；元素也可以是一组
function dgsSetProperties(handle, properties)
    if type(handle) == "table" and not handle.dt then
        for _, item in pairs(handle) do dgsSetProperties(item, properties) end
        return true
    end
    local instance = need(handle, "dgsSetProperties")
    for key, value in pairs(properties) do dgsSetProperty(instance, key, value) end
    return true
end
function dgsGetProperties(handle, names)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end
    names = names or dgsGetTypePropertyList(instance.dt.type)
    local out = {}
    for _, name in ipairs(names) do out[name] = dgsGetProperty(instance, name) end
    return out
end
function dgsSetPropertyInherit(handle, key, ...)
    if type(handle) == "table" and not handle.dt then
        for _, item in pairs(handle) do dgsSetPropertyInherit(item, key, ...) end
        return true
    end
    dgsSetProperty(handle, key, ...)
    for _, child in ipairs(dgsGetChildren(handle)) do dgsSetPropertyInherit(child, key, ...) end
    return true
end

local function eachName(names, action)
    if type(names) ~= "table" then return action(names) end
    for _, name in ipairs(names) do action(name) end
end
setter("dgsAddPropertyListener", function(instance, names)
    local listened = instance.dt.listenedProperties or {}
    instance.dt.listenedProperties = listened
    eachName(names, function(name) listened[name] = true end)
end)
setter("dgsRemovePropertyListener", function(instance, names)
    local listened = instance.dt.listenedProperties
    if listened then eachName(names, function(name) listened[name] = nil end) end
end)
function dgsGetListenedProperties(handle)
    local out = {}
    for name in pairs(need(handle, "dgsGetListenedProperties").dt.listenedProperties or {}) do out[#out + 1] = name end
    return out
end
function dgsAddDragHandler(handle, ...)
    need(handle, "dgsAddDragHandler").dt.dragHandler = { ... }
    return true
end
function dgsRemoveDragHandler(handle)
    need(handle, "dgsRemoveDragHandler").dt.dragHandler = nil
    return true
end

-- 表单：按钮松开时把表单里几个输入框的文字发出去
local function submitForm()
    local instance = dgsResolveInstanceStrict(source)
    local forms = instance and instance.dt.formAssembly
    if not forms then return end
    local texts = {}
    for key, element in pairs(forms) do
        texts[key] = isElement(element) and dgsGetText(element) or false
    end
    dgsTriggerEvent("onDgsFormSubmit", instance, texts)
end
function dgsButtonMakeForm(handle, forms)
    local instance = need(handle, "dgsButtonMakeForm", 1, "dgs-dxbutton")
    if type(forms) ~= "table" then error(dgsGenAsrt(forms, "dgsButtonMakeForm", 2, "table"), 2) end
    for _, element in pairs(forms) do
        local item = dgsResolveInstanceStrict(element)
        local kind = item and dgsLegacyTypeName(item.dt.type)
        if kind ~= "dgs-dxedit" and kind ~= "dgs-dxmemo" then
            error(dgsGenAsrt(element, "dgsButtonMakeForm", 2, "dgs-dxedit/dgs-dxmemo"), 2)
        end
    end
    instance.dt.formAssembly = forms
    if not instance.dt.formSubmit then
        instance.dt.formSubmit = true
        addEventHandler("onDgsMouseClickUp", instance.dt.element, submitForm, false)
    end
    return true
end
function dgsButtonRemoveForm(handle)
    need(handle, "dgsButtonRemoveForm", 1, "dgs-dxbutton").dt.formAssembly = nil
    return true
end
function dgsGetBrowser(handle) return handle end        -- 浏览器元素本身就是 MTA 的浏览器

function dgsGetRegisteredProperties(typeName) return dgsGetTypePropertyList((typeName:gsub("^dgs%-dx", "dgs-"))) end

-- 命中区域
function dgsApplyDetectArea(handle, area) return dgsSetProperty(need(handle, "dgsApplyDetectArea"), "dgsCollider", area) end
function dgsRemoveDetectArea(handle) return dgsSetProperty(need(handle, "dgsRemoveDetectArea"), "dgsCollider", nil) end
function dgsGetDetectArea(handle) return need(handle, "dgsGetDetectArea").dt.dgsCollider or false end

-- ==================== 颜色换算 ====================

dgsRGBToHSL, dgsHSLToRGB, dgsRGBToHSV = RGB2HSL, HSL2RGB, RGB2HSV
dgsHSVToRGB, dgsHSVToHSL, dgsHSLToHSV = HSV2RGB, HSV2HSL, HSL2HSV

-- ==================== 绘制设置 ====================

local settings = gDGSRenderSettings
function dgsGetRenderSetting(name) return settings[name] end
function dgsSetRenderSetting(name, value)
    if name == "postGUI" then
        value = value and true or false
        if settings.postGUI ~= value then
            settings.postGUI = value
            dgsApplyGlobalPostGUI(value)
        end
        return true
    end
    if name == "renderPriority" then
        if type(value) == "number" then value = value > 0 and "normal+" .. value or value < 0 and "normal" .. value or "normal" end
        assert(type(value) == "string", "Bad argument @dgsSetRenderSetting at argument 2, expected string/number")
        assert(dgsSetRenderPriority(value), "Bad argument @dgsSetRenderSetting at argument 2, failed to set the priority")
    end
    settings[name] = value
    return true
end

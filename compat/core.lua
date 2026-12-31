--[[
================================================================================
DGS 3 compatibility: data tables and types
================================================================================

compat/ holds DGS 3's exported functions, so old scripts keep working unchanged. DGS 4's own code does not depend on this.

DGS 3 shader plugins (rounded rectangle, circle, blur box, ...) return real shader elements with their data in dgsElementData.
This table is kept here: shader data lives in it, and DGS 4 element reads/writes go to its properties.
]]

local pluginData = {}

local function proxyOf(instance)
    local proxy = instance.dt.legacyProxy
    if not proxy then
        proxy = setmetatable({}, {
            __index = function(_, key) return dgsGetProperty(instance, key) end,
            __newindex = function(_, key, value) dgsStoreData(instance, key, value) end,
        })
        instance.dt.legacyProxy = proxy
    end
    return proxy
end

dgsElementData = setmetatable({}, {
    __index = function(_, element)
        if element == nil then return nil end
        if pluginData[element] then return pluginData[element] end
        local instance = dgsResolveInstanceStrict(element)
        return instance and proxyOf(instance) or nil
    end,
    __newindex = function(_, element, value) pluginData[element] = value end,
})

-- Store a value: declared properties take effect as usual; undeclared ones are stored as attached data
function dgsStoreData(instance, key, value)
    if dgsGetTypeProperty(instance.dt.type, key) then return dgsSetProperty(instance, key, value) end
    instance.dt.props[key] = value
    return true
end

function dgsSetData(element, key, value)
    if key == nil then return false end
    local instance = dgsResolveInstanceStrict(element)
    if instance then return dgsStoreData(instance, key, value) end
    if not isElement(element) then return false end
    local data = pluginData[element]
    if not data then data = {}; pluginData[element] = data end
    data[key] = value
    return true
end

function dgsGetData(element, key)
    local data = dgsElementData[element]
    return data and data[key] or false
end

-- The element is gone; its data and anything destroyed with it are cleared
function dgsDestroyAttached(list)
    for _, item in pairs(list or {}) do
        if isElement(item) then destroyElement(item) end
    end
end
addEventHandler("onClientElementDestroy", resourceRoot, function()
    local data = pluginData[source]
    if not data then return end
    if data.asPlugin then triggerEvent("onDgsDestroy", source) end
    pluginData[source] = nil
    dgsDestroyAttached(data.autoDestroyList)
end)

-- ==================== Types ====================

dgsPluginType = {}
function dgsRegisterPluginType(typeName) dgsPluginType[typeName] = typeName end

function dgsGetType(element, dgsOnly)
    local instance = dgsResolveInstanceStrict(element)
    if instance then
        local name = dgsLegacyTypeName(instance.dt.type)
        return name, dgsOnly and name or nil
    end
    if dgsOnly then return false end
    if isElement(element) then return getElementType(element) end
    if type(element) == "userdata" then
        local kind = getUserdataType(element)
        return (kind == "resource-data" or kind == "xml-node" or kind == "lua-timer" or kind:find("^vector") or kind == "matrix") and kind
            or "destroyed element"
    end
    return type(element)
end

function dgsGetPluginType(element)
    if not element then return false end
    local data = pluginData[element]
    if data and data.asPlugin then return data.asPlugin end
    local instance = dgsResolveInstanceStrict(element)
    return instance and instance.dt.props.asPlugin or dgsGetType(element)
end

function dgsIsType(element, wanted)
    if not wanted then
        if dgsResolveInstanceStrict(element) then return dgsGetType(element) end
        local data = pluginData[element]
        return data and data.asPlugin and dgsPluginType[data.asPlugin] or false
    end
    if dgsGetType(element) == wanted or isElement(element) and dgsGetPluginType(element) == wanted then return true end
    return wanted == "dgsBasic" and dgsResolveInstanceStrict(element) ~= nil
end

function dgsSetType(element, typeName) return dgsSetData(element, "customType", typeName) end

-- ==================== How shader plugins draw themselves ====================

-- dgsCustomTexture[plugin type] = function(x, y, w, h, u, v, us, vs, image, rot, rotX, rotY, color, postGUI)
dgsCustomTexture = {}

gDrawerFinders[#gDrawerFinders + 1] = function(element)
    local data = pluginData[element]
    if data and data.asPlugin and not data.disableCustomTexture then return dgsCustomTexture[data.asPlugin] end
end

function dgsCreateRenderTarget(w, h, transparent) return dxCreateRenderTarget(w, h, transparent) end

--[[
================================================================================
DGS4 styles: default colors, fonts and images for components
================================================================================

The style file format is the same as the old version (styleManager/Default/styleSettings.txt); styles made for the old version work directly.
Each resource can have its own style; without one, the global style is used.

  gStyles[resource or "global"] = { mapper = style name -> path, loaded = style name -> contents, using = style name }

When an element is created it records which resource it belongs to (dt.styleOwner). Fonts are looked up on every draw, so changing the system font takes effect immediately;
other defaults are copied to the element at creation, so later style changes do not affect already-created elements.
]]

local loadstring, setfenv = loadstring, setfenv

gStyles = { global = { mapper = {}, loaded = {}, using = "Default" } }

local function record(res) return gStyles[res] or gStyles.global end

local function callerOf(res)
    if res then return res end
    local caller = sourceResource
    return caller and caller ~= resource and caller or "global"
end

-- The style currently used by a resource. If the default style cannot be read, return an empty one so the UI can at least be drawn
local EMPTY = setmetatable({ systemFontElement = "default" }, { __index = function(self, key)
    local section = { textSize = { 1, 1 } }
    rawset(self, key, section)
    return section
end })
function dgsStyleOf(res)
    local styles = record(res)
    return styles.loaded[styles.using] or gStyles.global.loaded.Default or EMPTY
end

-- ==================== Reading ====================

local env = {
    tocolor = tocolor, dxCreateFont = dgsFont.create, dxCreateScreenSource = dxCreateScreenSource,
    dxCreateTexture = function(path) return dxCreateTexture(path) end,
    dxCreateShader = function(path) return dxCreateShader(path) end,
}

local function readTable(path, environment)
    local file = fileExists(path) and fileOpen(path, true)
    if not file then return nil, "读不出 " .. path end
    local text = fileRead(file, fileGetSize(file))
    fileClose(file)
    local chunk, err = loadstring("return {\n" .. text .. "\n}")
    if not chunk then return nil, path .. ": " .. tostring(err) end
    setfenv(chunk, environment)
    local ok, result = pcall(chunk)
    if not ok then return nil, path .. ": " .. tostring(result) end
    return result
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

-- Image paths in styles are relative to the style directory; convert to something directly readable
local function fixPaths(value, folder)
    if type(value) ~= "table" then return end
    if type(value[1]) == "string" and fileExists(folder .. "/" .. value[1]) then value[1] = folder .. "/" .. value[1] end
    for _, item in pairs(value) do fixPaths(item, folder) end
end

function dgsAddStyle(name, path, res)
    if type(name) ~= "string" then error(dgsGenAsrt(name, "dgsAddStyle", 1, "string")) end
    if type(path) ~= "string" then error(dgsGenAsrt(path, "dgsAddStyle", 2, "string")) end
    res = callerOf(res)
    if not gStyles[res] then
        gStyles[res] = {
            mapper = setmetatable({}, { __index = gStyles.global.mapper }),
            loaded = setmetatable({}, { __index = gStyles.global.loaded }),
            using = gStyles.global.using,
        }
    end
    if not path:find(":") and res ~= "global" then path = ":" .. getResourceName(res) .. "/" .. path end
    if not fileExists(path .. "/styleSettings.txt") then
        error("Bad argument @dgsAddStyle at argument 2, styleSettings.txt not found at '" .. path .. "'")
    end
    gStyles[res].mapper[name] = path
    return true
end

function dgsLoadStyle(name, res)
    if type(name) ~= "string" then error(dgsGenAsrt(name, "dgsLoadStyle", 1, "string")) end
    res = callerOf(res)
    local styles = record(res)
    if rawget(styles.loaded, name) then return true end
    local folder = styles.mapper[name]
    if not folder then error("Bad argument @dgsLoadStyle at argument 1, style '" .. name .. "' is not added") end
    local loaded, err = readTable(folder .. "/styleSettings.txt", env)
    if not loaded then
        outputDebugString("[DGS4] 样式载入失败: " .. tostring(err), 1)
        return false
    end
    fixPaths(loaded, folder)
    local style = loaded
    if name ~= "Default" and gStyles.global.loaded.Default then     -- Items not specified use the default style's
        style = copy(gStyles.global.loaded.Default)
        for section, settings in pairs(loaded) do
            if type(settings) == "table" and type(style[section]) == "table" then
                for key, value in pairs(settings) do style[section][key] = value end
            else
                style[section] = settings
            end
        end
    end
    style.shared, style.created = {}, {}
    style.systemFontElement = "default"
    styles.loaded[name] = style
    local font = style.systemFont
    if font then
        local list = type(font) == "table" and font or { font }
        local path = list[1]
        if not fontBuiltIn[path] then path = folder .. "/" .. path end
        dgsSetSystemFont(path, list[2] or 12, list[3] or false, list[4] or "proof", name, res)
    end
    return true
end

function dgsSetStyle(name, res)
    res = callerOf(res)
    if not record(res).loaded[name] and not dgsLoadStyle(name, res) then return false end
    record(res).using = name
    return true
end

function dgsGetStyle(res) return record(callerOf(res)).using end

function dgsUnloadStyle(name, res)
    res = callerOf(res)
    local styles = gStyles[res]
    if not styles then return true end
    for styleName, style in pairs(copy(styles.loaded)) do
        if not name or name == styleName then
            local real = styles.loaded[styleName]
            for element in pairs(real.created) do
                if isElement(element) then destroyElement(element) end
            end
            styles.loaded[styleName] = nil
        end
    end
    return true
end

function dgsGetValueFromStyle(section, key, name, res)
    if type(section) ~= "string" then error(dgsGenAsrt(section, "dgsGetValueFromStyle", 1, "string")) end
    if type(key) ~= "string" then error(dgsGenAsrt(key, "dgsGetValueFromStyle", 2, "string")) end
    local styles = record(callerOf(res))
    local style = styles.loaded[name or styles.using]
    if not style then return false end
    if type(style[section]) == "table" then return style[section][key] end
    return style[section]
end

local function names(which, res)
    local list = {}
    for name in pairs(record(callerOf(res))[which]) do list[#list + 1] = name end
    return list
end
function dgsGetLoadedStyleList(_, res) return names("loaded", res) end
function dgsGetAddedStyleList(_, res) return names("mapper", res) end

-- ==================== Images and fonts in styles ====================

-- item = { path, "image" | "shader" | "svg", shader parameters or svg width/height }; an empty table means no image
function dgsCreateTextureFromStyle(name, res, item)
    if type(item) ~= "table" or not item[1] then return nil end
    local style = record(res).loaded[name or record(res).using] or dgsStyleOf(res)
    local path, kind, settings = item[1], item[2] or "image", item[3]
    if type(path) ~= "string" then return path end
    local shared = style.shared and style.shared[path]
    if isElement(shared) and kind ~= "shader" then return shared end
    local created
    if kind == "shader" then
        created = dxCreateShader(path)
        if created then for key, value in pairs(settings or {}) do dxSetShaderValue(created, key, value) end end
    elseif kind == "svg" then
        created = svgCreate(settings[1], settings[2], path)
    else
        created = dxCreateTexture(path)
    end
    if not created then
        outputDebugString("[DGS4] 样式里的图片读不出来: " .. path, 2)
        return nil
    end
    if style.created then style.created[created] = true end
    if style.shared and style.sharedTexture ~= false and kind ~= "shader" then style.shared[path] = created end
    return created
end

function dgsSetSystemFont(font, size, bold, quality, name, res)
    if type(font) ~= "string" then error(dgsGenAsrt(font, "dgsSetSystemFont", 1, "string")) end
    font = dgsCSSResolveFont(font)
    local caller = sourceResource or resource
    res = callerOf(res)
    local styles = record(res)
    local style = styles.loaded[name or styles.using]
    if not style then return false end
    if isElement(style.systemFontElement) then destroyElement(style.systemFontElement) end
    style.systemFontElement = "default"
    if fontBuiltIn[font] then
        style.systemFontElement = font
    else
        local path = font:find(":") and font or caller ~= resource and ":" .. getResourceName(caller) .. "/" .. font or font
        local created = dgsFont.create(path, size or 9, bold or false, quality or "proof")
        if created then
            style.systemFontElement = created
        else
            outputDebugString("[DGS4] 系统字体读不出来: " .. path, 2)
        end
    end
    for _, element in pairs(gElements or {}) do element:markDirty() end
    return true
end

function dgsGetSystemFont(res) return dgsStyleOf(callerOf(res)).systemFontElement end

-- ==================== Startup ====================

function dgsScanGlobalStyle()
    dgsAddStyle("Default", "styleManager/Default", "global")
    local custom = readTable("styleManager/styleMapper.lua", {}) or {}
    local using = custom.use or "Default"
    for name, path in pairs(custom) do
        if name ~= "Default" and name ~= "use" then dgsAddStyle(name, "styleManager/" .. path, "global") end
    end
    return using
end

-- Files are occasionally locked by antivirus and cannot be read. Use an empty style in that case; do not stop the whole resource here
local ok, using = pcall(dgsScanGlobalStyle)
if ok then
    dgsLoadStyle("Default", "global")
    if using ~= "Default" then dgsSetStyle(using, "global") end
else
    outputDebugString("[DGS4] " .. tostring(using), 1)
end

addEventHandler("onClientResourceStop", root, function(res)
    if res ~= resource and gStyles[res] then
        dgsUnloadStyle(nil, res)
        gStyles[res] = nil
    end
end)

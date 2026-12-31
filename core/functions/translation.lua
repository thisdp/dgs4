--[[
================================================================================
DGS4 multi-language system (translation system)
================================================================================

Ported from the "Multi Language Support" section of the old functions.lua (lines 979-1261),
capabilities unchanged:
  · translation table management (set/delete/query; setting triggers hot update onDgsTranslationTableChange)
  · element binding (dgsAttachToTranslation / dgsDetachFromTranslation)
  · resource-level default translation table (dgsSetAttachTranslation)
  · conditional translation (loadstring compiles the condition expression; on match the corresponding branch is used)
  · %rep% placeholders (textTable[2..] substituted into the result in order)
  · $variable substitution (string keys of textTable substituted into the result)
  · font translation (dgsGetTranslationFont, with the fontBuiltIn whitelist)
  · dynamic property watching (translation references $property; the value follows the property in real time)

Architecture differences from the old version (must change with the new architecture, not copy):
  · the old version stored element state in the global dgsElementData[ele] table; the new architecture forbids reviving it,
    all element state goes through instance.dt uniformly:
        dgsElementData[ele]._translang          → instance.dt._translang
        dgsElementData[ele]._translation_text   → instance.dt._translation_text
        dgsElementData[ele]._translation_font   → instance.dt._translation_font
        dgsElementData[ele].translationListener → instance.dt.translationListener
  · handle resolution uses dgsResolveInstanceStrict (property semantics, no walk up the parent chain).
  · the old translation entry was a central hook in dgsOnPropertyChange.default.text/font/caption;
    the new entry is two helpers, dgsTranslateSetText / dgsTranslateSetFont,
    called by each element's setText / setFont (see the example in dgsButton.lua).
    On hot update, dgsOnTranslationUpdate.default re-triggers via dgsSetProperty;
    so as long as the element declares text/font schema (onSet forward to setter),
    switching language retranslates automatically, with no per-type callback needed.

Distinguishing translated text from segmented text (new-only; the old version has no segment concept):
    Text can be a segmented table:
        setText({{ text = "OK", color = green }})
    its first element is a table. A translated text's first element is a translation key (string):
        setText({ "health", health = 50 })
    So dgsTranslateSetText uses "is data[1] a string" to distinguish the two;
    only translated text goes through translation; segmented text passes through unchanged.
================================================================================
]]

-- ==================== Global data structures ====================

-- Translation dictionary: name → { key → value }.
-- value is a string (direct translation) or a table (conditional translation, see translationCore).
LanguageTranslation = {}

-- Bindings: translation table name → { instance, ... }. Hot updates iterate and refresh these elements.
LanguageTranslationAttach = {}

-- Resource-level default translation table: resource → translation table name.
-- Set by dgsSetAttachTranslation(name); dgsTranslate uses sourceResource to locate the resource.
resourceTranslation = {}

-- Built-in font whitelist (dgsGetTranslationFont validates the translated font name).
fontBuiltIn = {
    ["default"] = true,
    ["default-bold"] = true,
    ["clear"] = true,
    ["arial"] = true,
    ["sans"] = true,
    ["pricedown"] = true,
    ["bankgothic"] = true,
    ["diploma"] = true,
    ["beckett"] = true,
    ["unifont"] = true,
}
for name in pairs(dgsFontAliases) do fontBuiltIn[name] = true end       -- "arial-bold" etc., see font.lua

-- Compilation cache for conditional translation + environment for condition expressions (global lookups after setfenv go here).
local cTranslationBuffer = {}
local cTranslationEnvMeta = {
    __index = {
        table = table,
        string = string,
        -- find(tbl, value) helper available in condition expressions
        find = function(tableToFind, value)
            for i = 1, #tableToFind do
                if tableToFind[i] == value then return i end
            end
            return false
        end,
    }
}

-- Per-type translation refresh callback. default covers most elements; special types (multi-line memo,
-- window caption) can register their own function. Signature (instance, key, value).
dgsOnTranslationUpdate = {
    default = function(instance, key, value)
        local dt = instance.dt

        local text = dt._translation_text
        if text then
            if key then
                text[key] = value
            elseif dt.translationListener then
                for propName in pairs(dt.translationListener) do
                    text[propName] = dgsGetProperty(instance, propName) or ""
                end
            end
            -- Re-trigger the text property → element's setText → dgsTranslateSetText retranslates
            dgsSetProperty(instance, "text", text)
        end

        local font = dt._translation_font
        if font then
            dgsSetProperty(instance, "font", font)
        end
    end,
}

-- ==================== Translation core (internal) ====================

--[[
textTable conventions (kept from the old version):
  textTable[1]           → translation key, looked up in LanguageTranslation[translation]
  textTable[2..]         → %rep% placeholder arguments, substituted into %%rep%% in the result in order
  string keys of textTable → $variable variables, substituted for $name in the result

Conditional translation: when the dictionary value is a table, its odd items are condition expressions (compiled with loadstring),
even items are the corresponding translations, and the last item is the default translation. See the old comment:
    TestText = {
        "health == 'Superman'", "You are a superman",
        "find({0}, health)",    "Your health is 0",
        "Your health is $health",   -- default
    }
]]
local function translationCore(textTable, translation, nestedTranslate)
    local value = translation and LanguageTranslation[translation]
        and LanguageTranslation[translation][textTable[1]] or textTable[1]
    local result = value

    if type(value) == "table" then
        -- Conditional translation: item count must be odd (condition/translation pairs + 1 default)
        if #value % 2 == 0 then
            error("Bad conditional translation item count (should be odd, got even), maybe missing default translation")
        end
        result = value[#value]
        for i = 1, #value - 1, 2 do
            if not cTranslationBuffer[value[i]] then
                local fnc, err = loadstring("return " .. value[i])
                if not fnc then
                    error("failed to load conditional (" .. tostring(err) .. ") at key \"" .. tostring(textTable[1]) .. "\"")
                end
                cTranslationBuffer[value[i]] = fnc
            end
            setmetatable(textTable, cTranslationEnvMeta)
            setfenv(cTranslationBuffer[value[i]], textTable)
            local ok, condResult = pcall(cTranslationBuffer[value[i]])
            if ok and condResult then
                result = value[i + 1]
                break
            end
        end
    end

    -- %rep% placeholder: substitute textTable[2..] into the result in order
    local count = 2
    while true do
        local textArg = textTable[count]
        if textArg == nil then break end
        if type(textArg) == "table" then
            textArg = nestedTranslate(textArg)
        end
        local replaced = result:gsub("%%rep%%", tostring(textArg), 1)
        if replaced == result then break end
        count = count + 1
        result = replaced
    end

    -- $variable substitution: string keys of textTable
    for k, v in pairs(textTable) do
        if type(k) == "string" then
            result = result:gsub("$" .. k, tostring(v))
        end
    end

    return result:gsub("%%rep%%", "")
end

-- ==================== Public API ====================

function dgsTranslationTableExists(name)
    if type(name) ~= "string" then return false end
    return LanguageTranslation[name] and true or false
end

function dgsSetTranslationTable(name, tab)
    if type(name) ~= "string" then return false end
    if not (tab == nil or type(tab) == "table") then return false end

    if tab then
        LanguageTranslation[name] = tab
        if not LanguageTranslationAttach[name] then LanguageTranslationAttach[name] = {} end
        dgsApplyLanguageChange(name, LanguageTranslation[name], LanguageTranslationAttach[name])
        dgsTriggerEvent("onDgsTranslationTableChange", resourceRoot, name)
    elseif dgsTranslationTableExists(name) then
        -- Delete a translation table: first detach all attached elements, then clear
        LanguageTranslation[name] = false
        for _, instance in ipairs(LanguageTranslationAttach[name]) do
            instance.dt._translang = nil
        end
        LanguageTranslation[name] = nil
        LanguageTranslationAttach[name] = nil
    end
    return true
end

function dgsAttachToTranslation(handle, name)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end

    -- First remove from the old table's attachment list (the old version had a bug here: it used the new name to look in the old table,
    -- never found it and leaked; fixed here to look in the old table)
    local lastTrans = instance.dt._translang
    if lastTrans and LanguageTranslationAttach[lastTrans] then
        local id = table.find(LanguageTranslationAttach[lastTrans], instance)
        if id then table.remove(LanguageTranslationAttach[lastTrans], id) end
    end

    instance.dt._translang = name
    if name then
        if LanguageTranslation[name] then
            LanguageTranslationAttach[name] = LanguageTranslationAttach[name] or {}
            table.insert(LanguageTranslationAttach[name], instance)
        end
        -- Elements already bound immediately retranslate once with the new language
        local text = instance.dt._translation_text
        if text then
            dgsSetProperty(instance, "text", text)
        end
        local font = instance.dt._translation_font
        if font then
            dgsSetProperty(instance, "font", font)
        end
    end
    return true
end

-- Used when an element is created: if the creating resource had a resource-level translation table at that time, bind to it (DGS3 behavior).
-- Changing the resource table afterward does not affect already-created elements; a resource with no table is just a lookup and creates no binding table.
function dgsAttachToResourceTranslation(instance)
    local name = resourceTranslation[instance.dt.ownerResource or sourceResource or resource]
    if name then dgsAttachToTranslation(instance, name) end
end

function dgsDetachFromTranslation(handle)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end

    local lastTrans = instance.dt._translang
    if lastTrans and LanguageTranslationAttach[lastTrans] then
        local id = table.find(LanguageTranslationAttach[lastTrans], instance)
        if id then table.remove(LanguageTranslationAttach[lastTrans], id) end
    end
    instance.dt._translang = nil
    return true
end

function dgsSetAttachTranslation(name)
    resourceTranslation[sourceResource or resource] = name
    return true
end

function dgsGetTranslationName(handle)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return nil end
    return instance.dt._translang
end

function dgsGetTranslationValue(name, key)
    if name and LanguageTranslation[name] then
        return LanguageTranslation[name][key]
    end
    return false
end

-- Pure translation: does not depend on an element, using an explicit translation table name or the resource-level default table.
function dgsTranslateText(textTable, translationTableName)
    if type(textTable) ~= "table" or type(textTable[1]) ~= "string" then
        return textTable
    end
    local translation = translationTableName or resourceTranslation[sourceResource or resource]
    return translationCore(textTable, translation, function(nested)
        return dgsTranslateText(nested, translationTableName)
    end)
end

-- Translation with element context: prefers the element's bound translation table and supports dynamic property watching.
function dgsTranslate(handle, textTable, sourceResource, skipPropertyListener)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end
    if type(textTable) ~= "table" or type(textTable[1]) ~= "string" then
        return false
    end

    local dt = instance.dt
    local translation = dt._translang or resourceTranslation[sourceResource or resource]
    local result = translationCore(textTable, translation, function(nested)
        return dgsTranslate(instance, nested, sourceResource, true)
    end)

    -- Dynamic property watching: translation references $property; the value is read from the element property in real time
    if not skipPropertyListener and dt.translationListener then
        for property in pairs(dt.translationListener) do
            local propertyValue = dgsGetProperty(instance, property)
            if type(propertyValue) == "table" then
                propertyValue = dgsTranslate(instance, propertyValue, sourceResource, true)
            end
            result = result:gsub("$" .. property, tostring(propertyValue or ""))
        end
    end

    return result
end

-- Font translation: fontTable[1] is the font key; the result is a dx-font (custom font) or built-in font name.
function dgsGetTranslationFont(handle, fontTable, sourceResource)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end
    if type(fontTable) ~= "table" then return false end

    local translation = instance.dt._translang or resourceTranslation[sourceResource or resource]
    local font = translation and LanguageTranslation[translation]
        and LanguageTranslation[translation][fontTable[1]] or fontTable[1]

    local fontType = dgsTypeOf(font)
    if fontType == "dx-font" then
        return font
    elseif fontType == "string" then
        if not fontBuiltIn[font] then return "default" end
        return font
    end
    return false
end

-- Dynamic property watching: add property to the watch set; during translation $property takes the element's current property value.
function dgsTranslationAddPropertyListener(handle, property)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end
    local listener = instance.dt.translationListener or {}
    listener[property] = true
    instance.dt.translationListener = listener
    return true
end

function dgsTranslationRemovePropertyListener(handle, property)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance then return false end
    local listener = instance.dt.translationListener or {}
    listener[property] = nil
    instance.dt.translationListener = listener
    return true
end

-- Internal: translation table hot update, iterate attached elements and refresh per type.
function dgsApplyLanguageChange(name, translation, attach)
    for i = 1, #attach do
        local instance = attach[i]
        if instance and instance.dt and instance.dt.valid then
            local dgsType = instance.dt.type
            local updater = dgsOnTranslationUpdate[dgsType] or dgsOnTranslationUpdate.default
            updater(instance)
        end
    end
end

-- ==================== Translation entry helpers (called by element setText / setFont) ====================

-- text property translation entry. Returns the translated string (or the value passed through), and maintains dt._translation_text.
-- Only translates "translated text" (data[1] is a string); "segmented text" (data[1] is a table) passes through unchanged.
function dgsTranslateSetText(instance, data)
    if type(data) == "table" and type(data[1]) == "string" then
        instance.dt._translation_text = data
        return dgsTranslate(instance, data)
    end
    instance.dt._translation_text = nil
    return data
end

-- font property translation entry. Returns the translated font (or passes it through), and maintains dt._translation_font.
function dgsTranslateSetFont(instance, data)
    if type(data) == "table" then
        instance.dt._translation_font = data
        return dgsGetTranslationFont(instance, data) or "default"
    end
    instance.dt._translation_font = nil
    return data
end

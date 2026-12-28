--[[
================================================================================
DGS4 多语言系统（翻译系统）
================================================================================

移植自老版 functions.lua 的 "Multi Language Support" 段（979-1261 行），
能力保持不变：
  · 翻译表管理（设置/删除/查询，设置后热更新触发 onDgsTranslationTableChange）
  · 元素绑定（dgsAttachToTranslation / dgsDetachFromTranslation）
  · 资源级默认翻译表（dgsSetAttachTranslation）
  · 条件翻译（loadstring 编译条件表达式，命中则取对应分支）
  · %rep% 占位符（把 textTable[2..] 依次替换进翻译结果）
  · $variable 变量替换（把 textTable 的字符串键替换进结果）
  · 字体翻译（dgsGetTranslationFont，带 fontBuiltIn 白名单）
  · 动态属性监听（翻译里引用 $property，值随属性实时变化）

与老版的架构差异（必须按新架构改，不能照抄）：
  · 老版把元素状态存在全局 dgsElementData[ele] 表里；新架构禁止复活它，
    所有元素状态统一走 instance.dt：
        dgsElementData[ele]._translang          → instance.dt._translang
        dgsElementData[ele]._translation_text   → instance.dt._translation_text
        dgsElementData[ele]._translation_font   → instance.dt._translation_font
        dgsElementData[ele].translationListener → instance.dt.translationListener
  · 句柄解析用 dgsResolveInstanceStrict（属性语义，不上溯父链）。
  · 老版的翻译入口在 dgsOnPropertyChange.default.text/font/caption 中央 hook；
    新版入口改为 dgsTranslateSetText / dgsTranslateSetFont 两个 helper，
    由各元素的 setText / setFont 调用（见 dgsButton.lua 的示范）。
    热更新时 dgsOnTranslationUpdate.default 用 dgsSetProperty 重新触发，
    这样只要元素声明了 text/font 的 schema（onSet 转 setter），
    切语言就会自动重译，无需再写 per-type 回调。

翻译文本与分段文本的区分（新版独有，老版没有分段概念）：
    文字可以是分段的 table：
        setText({{ text = "OK", color = green }})
    它的第一个元素是 table。而翻译文本的第一个元素是翻译键（string）：
        setText({ "health", health = 50 })
    所以 dgsTranslateSetText 用 "data[1] 是不是 string" 来区分两者，
    只有翻译文本才走翻译，分段文本原样放行。
================================================================================
]]

-- ==================== 全局数据结构 ====================

-- 翻译字典：name → { key → value }。
-- value 是 string（直接翻译）或 table（条件翻译，见 translationCore）。
LanguageTranslation = {}

-- 绑定关系：翻译表名 → { instance, ... }。热更新时遍历刷新这些元素。
LanguageTranslationAttach = {}

-- 资源级默认翻译表：resource → 翻译表名。
-- dgsSetAttachTranslation(name) 设置；dgsTranslate 用 sourceResource 定位资源。
resourceTranslation = {}

-- 内置字体白名单（dgsGetTranslationFont 校验翻译出的字体名）。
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
}

-- 条件翻译的编译缓存 + 条件表达式环境（setfenv 后的全局查找走这里）。
local cTranslationBuffer = {}
local cTranslationEnvMeta = {
    __index = {
        table = table,
        string = string,
        -- 条件表达式里可用的 find(tbl, value) 助手
        find = function(tableToFind, value)
            for i = 1, #tableToFind do
                if tableToFind[i] == value then return i end
            end
            return false
        end,
    }
}

-- 每类型翻译刷新回调。default 覆盖绝大多数元素；特殊类型（memo 多行、
-- window 的 caption）可注册专属函数。签名 (instance, key, value)。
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
            -- 重新触发 text 属性 → 元素的 setText → dgsTranslateSetText 重译
            dgsSetProperty(instance, "text", text)
        end

        local font = dt._translation_font
        if font then
            dgsSetProperty(instance, "font", font)
        end
    end,
}

-- ==================== 翻译核心（内部） ====================

--[[
textTable 的约定（老版沿用）：
  textTable[1]           → 翻译键，去 LanguageTranslation[translation] 里查
  textTable[2..]         → %rep% 占位参数，依次替换进结果里的 %%rep%%
  textTable 的字符串键   → $variable 变量，替换结果里的 $name

条件翻译：字典值 value 是 table 时，其奇数项是条件表达式（loadstring 编译），
偶数项是对应的译文，最后一项是默认译文。见老版注释：
    TestText = {
        "health == 'Superman'", "You are a superman",
        "find({0}, health)",    "Your health is 0",
        "Your health is $health",   -- 默认
    }
]]
local function translationCore(textTable, translation, nestedTranslate)
    local value = translation and LanguageTranslation[translation]
        and LanguageTranslation[translation][textTable[1]] or textTable[1]
    local result = value

    if type(value) == "table" then
        -- 条件翻译：项数必须为奇数（条件/译文成对 + 1 个默认）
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

    -- %rep% 占位符：把 textTable[2..] 依次替换进结果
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

    -- $variable 替换：textTable 的字符串键
    for k, v in pairs(textTable) do
        if type(k) == "string" then
            result = result:gsub("$" .. k, tostring(v))
        end
    end

    return result:gsub("%%rep%%", "")
end

-- ==================== 公共 API ====================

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
        -- 删除翻译表：先解绑所有附着的元素，再清空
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

    -- 先从旧翻译表的附着列表里移除（老版这里有个 bug：用新表名去旧表里找，
    -- 永远找不到导致泄漏，这里修正为在旧表里找）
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
        -- 已绑定的元素立即用新语言重译一次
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

-- 元素创建时用：创建它的资源当时设了资源级翻译表，就绑到那张表（DGS3 的做法）。
-- 之后资源再换表不影响已经建好的元素；没设表的资源只是一次查询，不建绑定表。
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

-- 纯翻译：不依赖元素，用显式翻译表名或资源级默认翻译表。
function dgsTranslateText(textTable, translationTableName)
    if type(textTable) ~= "table" or type(textTable[1]) ~= "string" then
        return textTable
    end
    local translation = translationTableName or resourceTranslation[sourceResource or resource]
    return translationCore(textTable, translation, function(nested)
        return dgsTranslateText(nested, translationTableName)
    end)
end

-- 带元素上下文的翻译：优先用元素绑定的翻译表，支持动态属性监听。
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

    -- 动态属性监听：翻译里引用 $property，值从元素属性实时读取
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

-- 字体翻译：fontTable[1] 是字体键，翻译结果是 dx-font（自定义字体）或内置字体名。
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

-- 动态属性监听：把 property 加入监听集合，翻译时 $property 会取元素当前属性值。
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

-- 内部：翻译表热更新，遍历附着元素逐类型刷新。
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

-- ==================== 翻译入口 helper（元素 setText / setFont 调用） ====================

-- text 属性翻译入口。返回翻译后的 string（或原样放行的值），并维护 dt._translation_text。
-- 只翻译"翻译文本"（data[1] 是 string）；"分段文本"（data[1] 是 table）原样放行。
function dgsTranslateSetText(instance, data)
    if type(data) == "table" and type(data[1]) == "string" then
        instance.dt._translation_text = data
        return dgsTranslate(instance, data)
    end
    instance.dt._translation_text = nil
    return data
end

-- font 属性翻译入口。返回翻译后的 font（或原样放行），并维护 dt._translation_font。
function dgsTranslateSetFont(instance, data)
    if type(data) == "table" then
        instance.dt._translation_font = data
        return dgsGetTranslationFont(instance, data) or "default"
    end
    instance.dt._translation_font = nil
    return data
end

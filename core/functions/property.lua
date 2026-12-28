--[[
================================================================================
DGS4 类型与属性系统（通用底层 L1）
================================================================================

本文件是"类型"这件事的唯一真相源。

老版本 DGS 的"类型"是隐式的：一个类型由 10+ 个互不关联的全局分发表
（dgsType / _G[tag] / dgsElementPropertyList / dgsRenderer / …）共同构成，
缺任何一项都不报错；默认值散落在创建函数、styleManager、dgsApplyGeneralProperties
三处；属性校验函数全库零调用。结果是"写错属性名会被静默存进去"。

本文件把那套隐式约定换成显式的**类型描述对象**：

    gDGSTypes["dgs-button"] = {
        name       = "dgs-button",
        extends    = {"dgs-element2d"},          -- 父类型（运行时解析，不是注册期复制）
        properties = {                            -- 属性 schema
            color = {
                default = 0xFFFFFFFF,             -- 默认值（或 function(instance)）
                type    = "color",                -- 校验规格
                onSet   = function(inst, r,g,b,a) ... end,   -- 可选：接管写入
                onGet   = function(inst, raw) ... end,       -- 可选：接管读取
                dirty   = true,                   -- set 后是否 markDirty（默认 true）
                alias   = "bgColor",              -- 可选：别名，指向另一个属性
                readOnly= false,
                internal= false,                  -- true = 内部状态，不出现在公共枚举
            },
            ...
        },
        creator    = dgsCreateButton,   -- 可选：工厂函数
        renderer   = fn,                -- 可选：渲染器
        destroyer  = fn,                -- 可选：销毁器
        tags       = { "input", "form" },
    }

四条与老版本本质不同的设计约束：

  1. **运行时继承链**。dgsGetTypeAncestry 每次都从 extends 现算（结果缓存，
     注册新类型时失效），而不是像老版 dgsRegisterProperties 那样在注册期
     把属性复制给"当时已注册的"类型 —— 那种做法下后注册的类型会静默丢属性。

  2. **get 走一条统一管线**：显式设置值 → 实例字段 → 类型默认值，然后 onGet。
     组件里不再需要内联回退（`self.dt.x or DEFAULT_X or 0`）。

  3. **校验真的会执行**。写入前按 schema 校验，不符则拒绝并报错，
     不再是"写错属性名静默当新 key 存进去"。

  4. **继承图自动采集**。classlib 的 class() 已经知道每个类的父类是谁，
     这里直接读它，不再要求"OOP 层与类型系统两份声明人工同步"。

迁移策略（重要）
  45 个既有元素的属性 schema 尚未逐个声明。因此 dgsEnsureType 会从
  class() 记录的继承图**自动补齐**一个只有名字和继承关系的最小描述符 ——
  于是 dgsIsTypeOf / dgsGetProperty 对所有既有元素立刻可用。
  属性的严格校验只在"该类型已声明 schema"时启用（gDGSPropertyStrict="auto"），
  随着各元素逐步补上 schema，严格性自动增长，不需要一次性大改。
]]

local type, pairs, ipairs, tostring, tonumber = type, pairs, ipairs, tostring, tonumber
local table_insert, table_remove = table.insert, table.remove
local rawget, rawset = rawget, rawset

-- ==================== 注册表 ====================

-- 类型名 → 类型描述对象
gDGSTypes = {}

-- 类型名 → 合并后的属性索引 {propName -> entry}（后代覆盖祖先）
-- 这是缓存：任何一次注册都会整体失效（gDGSPropertyIndexVersion 自增）
gDGSPropertyIndex = {}
gDGSPropertyIndexVersion = 0
gDGSPropertyIndexBuilt = {}

-- 类型名 → 祖先列表 {自己, 父, 祖父, ...}（深度优先，含多继承的所有分支）
gDGSTypeAncestry = {}
gDGSTypeAncestryVersion = 0
gDGSTypeAncestryBuilt = {}

-- 类型名 → 类名（反向索引，懒建）
gDGSClassByType = {}

-- 属性写入的严格模式：
--   "auto"  → 该类型声明过 schema 才严格（默认；让既有元素平滑迁移）
--   true    → 一律严格
--   false   → 一律宽松（写错只警告不拒绝）
gDGSPropertyStrict = "auto"

-- 启动以来被拒绝的非法属性写入，供 dgsValidateTypeRegistry / 调试命令查看
gDGSPropertyViolations = {}

-- ==================== 工具 ====================

-- 类名 → 类型名。约定：去掉开头的 "dgs" 前缀后整体小写。
--   dgsButton → dgs-button      dgsElement2D → dgs-element2d
--   dgs3DImage → dgs-3dimage    dgsSwitchButton → dgs-switchbutton
-- 这个约定与各元素构造函数里手写的 type 串完全一致（45 个已核对）。
function dgsClassToTypeName(className)
	if type(className) ~= "string" then return nil end
	if className:sub(1, 3) == "dgs" then
		return "dgs-" .. className:sub(4):lower()
	end
	return className:lower()
end

-- 类型名 → 类名（惰性反查，只用于 dgsEnsureType 的自动补齐）
function dgsFindClassByType(typeName)
	local cached = gDGSClassByType[typeName]
	if cached then return cached end
	if type(gDGSClassParents) ~= "table" then return nil end
	for className in pairs(gDGSClassParents) do
		if dgsClassToTypeName(className) == typeName then
			gDGSClassByType[typeName] = className
			return className
		end
	end
	return nil
end

-- ==================== 类型注册 ====================

-- 注册一个类型。descriptor 里除 properties 外的字段都是可选的。
-- 重复注册同一类型名会合并（后注册的属性覆盖同名的），而不是报错 ——
-- 这样元素文件可以只声明自己那部分属性（dgsRegisterProperties 的用法）。
function dgsRegisterType(typeName, descriptor)
	if type(typeName) ~= "string" or typeName == "" then
		outputDebugString("[DGS4] dgsRegisterType: 类型名必须是字符串", 1)
		return false
	end
	if descriptor ~= nil and type(descriptor) ~= "table" then
		outputDebugString("[DGS4] dgsRegisterType: '"..typeName.."' 的描述符必须是 table", 1)
		return false
	end
	descriptor = descriptor or {}

	local desc = gDGSTypes[typeName]
	if not desc then
		desc = { name = typeName, extends = {}, properties = {}, tags = {} }
		gDGSTypes[typeName] = desc
	end

	-- extends：可以是类型名字符串、名字数组，或 class 表（自动转成类型名）
	if descriptor.extends ~= nil then
		local ext = descriptor.extends
		local list = {}
		if type(ext) == "string" then
			list[1] = ext
		elseif type(ext) == "table" then
			local isClassTable = (gDGSClassNames and gDGSClassNames[ext] ~= nil)
			if isClassTable then
				list[1] = dgsClassToTypeName(gDGSClassNames[ext])
			else
				for _, e in ipairs(ext) do
					if type(e) == "string" then
						list[#list + 1] = e
					elseif type(e) == "table" and gDGSClassNames and gDGSClassNames[e] then
						list[#list + 1] = dgsClassToTypeName(gDGSClassNames[e])
					end
				end
			end
		end
		-- 合并已有父类型（重复注册时不要把先前的父类冲掉）
		for _, name in ipairs(list) do
			local found = false
			for _, exist in ipairs(desc.extends) do
				if exist == name then found = true break end
			end
			if not found then desc.extends[#desc.extends + 1] = name end
		end
	end

	--[[
	extends 未显式给出时，从 class() 采集的继承图自动补齐。

	这是"消灭两份人工同步声明"的落点：元素文件只需要写
	    dgsRegisterProperties("dgs-button", { ... })
	父类型自动从
	    class "dgsButton" { extends = {dgsElement2D} }
	推导出来，不需要在两处各写一遍。

	（曾经这里是空的 —— dgsRegisterProperties 建的描述符 extends={}，
	  于是 dgs-button 的祖先链里没有 dgs-element2d/dgs-element，
	  继承来的属性全部读不到，且表现为"设置被静默拒绝"。）
	]]
	if #desc.extends == 0 then
		local className = dgsFindClassByType(typeName)
		local parentClassNames = className and gDGSClassParents[className]
		if parentClassNames then
			for _, parentClassName in ipairs(parentClassNames) do
				local parentType = dgsClassToTypeName(parentClassName)
				if parentType then desc.extends[#desc.extends + 1] = parentType end
			end
		end
	end

	-- 属性 schema
	if type(descriptor.properties) == "table" then
		for propName, entry in pairs(descriptor.properties) do
			desc.properties[propName] = entry
		end
	end

	-- 其余字段直接搬运（creator / renderer / destroyer / updater …）
	for key, value in pairs(descriptor) do
		if key ~= "extends" and key ~= "properties" and key ~= "name" then
			desc[key] = value
		end
	end

	-- 注册令缓存失效
	gDGSPropertyIndexVersion = gDGSPropertyIndexVersion + 1
	gDGSTypeAncestryVersion = gDGSTypeAncestryVersion + 1

	return true
end

-- 只声明属性，不碰类型的其它字段（元素文件里最常用的入口）
function dgsRegisterProperties(typeName, propsTable)
	if type(typeName) ~= "string" or type(propsTable) ~= "table" then return false end
	return dgsRegisterType(typeName, { properties = propsTable })
end

function dgsGetTypeDescriptor(typeName)
	return gDGSTypes[typeName]
end

-- 取得类型描述符；若尚未注册，从 class() 采集的继承图自动补齐一个最小描述符。
-- 有了它，45 个既有元素不需要改一行代码就能用上 dgsIsTypeOf / dgsGetProperty。
function dgsEnsureType(typeName)
	if type(typeName) ~= "string" then return nil end

	local desc = gDGSTypes[typeName]
	if desc then return desc end

	-- 只对"能对应到一个 class 的类型"自动补齐。纯字符串的类型名（拼错的、
	-- 或来自未加载文件的）不会被凭空造出来 —— 否则 dgsValidateTypeRegistry
	-- 就永远查不出"父类型不存在"这类错误了。
	if not dgsFindClassByType(typeName) then return nil end

	-- extends 由 dgsRegisterType 内部从继承图补齐，这里不再重复一遍
	dgsRegisterType(typeName, { auto = true })
	return gDGSTypes[typeName]
end

-- ==================== 继承链 ====================

-- 返回类型的全部祖先（含自身），深度优先，自己排第一。
-- 多继承时父类按 extends 声明顺序依次展开。
-- 结果缓存，注册新类型时整体失效 —— 因此不存在"后注册的类型丢属性"。
function dgsGetTypeAncestry(typeName)
	if type(typeName) ~= "string" then return {} end

	if gDGSTypeAncestryBuilt[typeName] == gDGSTypeAncestryVersion then
		return gDGSTypeAncestry[typeName]
	end

	local result = {}
	local visited = {}

	-- 显式栈做深度优先，避免递归（类型图理论上可能有环，visited 兜住）
	local stack = { typeName }
	while #stack > 0 do
		local current = table_remove(stack)
		if type(current) == "string" and not visited[current] then
			visited[current] = true
			result[#result + 1] = current

			local desc = dgsEnsureType(current)
			if desc and type(desc.extends) == "table" then
				-- 逆序入栈，保证出栈顺序与 extends 声明顺序一致
				for i = #desc.extends, 1, -1 do
					stack[#stack + 1] = desc.extends[i]
				end
			end
		end
	end

	gDGSTypeAncestry[typeName] = result
	gDGSTypeAncestryBuilt[typeName] = gDGSTypeAncestryVersion
	return result
end

-- 类型判断：typeName 是不是 baseTypeName 或其派生类型
function dgsIsTypeOf(typeName, baseTypeName)
	if typeName == baseTypeName then return true end
	local ancestry = dgsGetTypeAncestry(typeName)
	for i = 1, #ancestry do
		if ancestry[i] == baseTypeName then return true end
	end
	return false
end

-- 判断一个类型是不是插件（老版 dgsPluginType 的对应物）。
-- 插件在 dgsRegisterType 时声明 plugin = true；核心类型不声明。
-- 物理目录（plugin/ vs core/）与这个标记应该一致，但以标记为准——
-- 目录是给人看的，标记是给代码查的。
function dgsIsPluginType(typeName)
	if type(typeName) ~= "string" then return false end
	local desc = gDGSTypes[typeName] or dgsEnsureType(typeName)
	return desc and desc.plugin == true or false
end

-- ==================== 属性索引（合并后的 schema） ====================

function dgsBuildPropertyIndex(typeName)
	local index = {}
	local ancestry = dgsGetTypeAncestry(typeName)

	-- 逆序遍历：从最远的祖先开始写，后代覆盖祖先
	for i = #ancestry, 1, -1 do
		local desc = gDGSTypes[ancestry[i]]
		if desc and type(desc.properties) == "table" then
			for propName, entry in pairs(desc.properties) do
				index[propName] = entry
				if entry.plain and (propName:find("[cC]olor") or propName == "textBackground") then entry.isColor = true end		-- "#73E2C9", "gold" etc. are accepted
			end
		end
	end

	-- 记录"这个类型是否真的声明过 schema"。
	-- 严格校验只在声明过 schema 时启用，让既有元素平滑迁移。
	local declared = false
	for i = 1, #ancestry do
		local desc = gDGSTypes[ancestry[i]]
		if desc and type(desc.properties) == "table" then
			for _ in pairs(desc.properties) do declared = true break end
		end
		if declared then break end
	end
	index.__declared = declared

	return index
end

function dgsGetPropertyIndex(typeName)
	if gDGSPropertyIndexBuilt[typeName] == gDGSPropertyIndexVersion then
		return gDGSPropertyIndex[typeName]
	end
	local index = dgsBuildPropertyIndex(typeName)
	gDGSPropertyIndex[typeName] = index
	gDGSPropertyIndexBuilt[typeName] = gDGSPropertyIndexVersion
	return index
end

-- 沿别名链找到真正的属性名。带环保护。
function dgsResolvePropertyAlias(index, propName)
	local seen = {}
	local current = propName
	while true do
		if seen[current] then return current end   -- 别名成环，就地停下
		seen[current] = true
		local entry = index[current]
		if type(entry) == "table" and type(entry.alias) == "string" then
			current = entry.alias
		else
			return current
		end
	end
end

-- 取某类型上某属性的合并条目（已解析别名）
function dgsGetTypeProperty(typeName, propName)
	local index = dgsGetPropertyIndex(typeName)
	propName = dgsResolvePropertyAlias(index, propName)
	return index[propName], propName
end

-- 程序化查询"类型 X 的属性 Y 默认值是多少" —— 老版本做不到这件事
function dgsGetPropertyDefault(typeName, propName, instance)
	local entry = dgsGetTypeProperty(typeName, propName)
	if not entry then return nil end
	local def = entry.default
	if type(def) == "function" then return def(instance) end
	return def
end

-- 枚举该类型的公共属性（internal 的不算）
function dgsGetTypePropertyList(typeName, includeInternal)
	local index = dgsGetPropertyIndex(typeName)
	local list = {}
	for propName, entry in pairs(index) do
		if propName ~= "__declared" then
			local isInternal = type(entry) == "table" and entry.internal
			if includeInternal or not isInternal then
				list[#list + 1] = propName
			end
		end
	end
	table.sort(list)
	return list
end

-- ==================== 值校验 ====================

-- 按 schema 的 type 字段校验一个值。
-- 规格可以是：
--   "number"/"string"/…   基础类型名
--   "color"               数字（tocolor 的结果）
--   "any"                 不校验
--   {a, b, c}             枚举白名单
--   function(v)           自定义校验器，返回 true 或 false, 原因
function dgsCheckPropertyValue(value, spec)
	if spec == nil or spec == "any" then return true end

	local specType = type(spec)
	if specType == "function" then
		local ok, result, reason = pcall(spec, value)
		if not ok then return false, "校验器抛错: "..tostring(result) end
		if result then return true end
		return false, reason or "自定义校验未通过"
	end

	if specType == "table" then
		for _, allowed in ipairs(spec) do
			if value == allowed then return true end
		end
		return false, "不在允许的取值集合内"
	end

	if spec == "color" then
		if type(value) == "number" then return true end
		return false, "期望颜色（数字）"
	end

	if type(value) ~= spec then
		return false, "期望 "..tostring(spec).."，得到 "..type(value)
	end

	return true
end

-- ==================== 实例读写管线 ====================

-- 解析"该用严格模式还是宽松模式"
local function isStrict(index)
	if gDGSPropertyStrict == true then return true end
	if gDGSPropertyStrict == false then return false end
	return index.__declared == true   -- "auto"
end

local function recordViolation(instance, propName, reason)
	gDGSPropertyViolations[#gDGSPropertyViolations + 1] = {
		uid = instance and instance.dt and instance.dt.uid,
		type = instance and instance.dt and instance.dt.type,
		property = propName,
		reason = reason,
	}
	-- 只留最近 200 条，避免长时间运行把内存吃满
	if #gDGSPropertyViolations > 200 then table_remove(gDGSPropertyViolations, 1) end
end

--[[
统一 get 管线：

    1. dt.props[prop]   —— 通过 dgsSetProperty 显式写入的值
    2. dt[prop]         —— 实例自己的字段（既有 45 个元素都走这条）
    3. 类型默认值        —— 沿继承链找到的第一个声明

    最后再过 onGet 钩子（如果有）。onGet 的返回值直接作为结果，
    因此它可以把内部结构（如 dt.position 的 {_rawX,…}）投影成对外形态。

严格解析、不沿父链上溯：属性回答的是"它自己是什么"。
沿父链会让一个恰好被挂到 DGS 元素下的原生元素被误判（同 drawable.lua 的理由）。
]]
function dgsGetProperty(handle, propName)
	local instance = dgsResolveInstanceStrict(handle)
	if not instance then return nil end
	if type(propName) ~= "string" then return nil end

	local typeName = instance.dt.type
	local entry, resolvedName = dgsGetTypeProperty(typeName, propName)

	-- 1 / 2：实例侧的值
	local raw
	local props = instance.dt.props
	if props and props[resolvedName] ~= nil then
		raw = props[resolvedName]
	elseif instance.dt[resolvedName] ~= nil then
		raw = instance.dt[resolvedName]
	end

	-- 3：类型默认值
	if raw == nil and entry then
		local def = entry.default
		raw = (type(def) == "function") and def(instance) or def
	end

	-- onGet 钩子
	if entry and type(entry.onGet) == "function" then
		return entry.onGet(instance, raw)
	end

	return raw
end

--[[
统一 set 管线：

    解析别名 → 查 schema → 校验 → onSet 接管或写入 dt.props → markDirty

onSet 是"路由器"：给了 onSet 就由它**全权负责落地**（例如 position 转发到
instance:setPosition(x, y)），返回值一律忽略。

为什么忽略返回值：元素自己的 setter 习惯性 return true（如 setText），
若把非 nil 返回值当作"要存储的值"，就会把 true 存成属性值 —— 一个
"设了文字，读回来是 true"的怪 bug。所以 onSet 只做转发，值存在哪由它决定，
dgsGetProperty 再从 onGet 或实例字段读回来。

宽松模式下（类型还没声明 schema）直接写入 dt.props，保持既有代码可用。
]]
-- 数组里每一项都一样就不算变化：界面脚本常常每帧传一张内容相同的新表进来
local function sameValue(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" or a.dt or b.dt or #a ~= #b or #a == 0 then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return a[#a + 1] == b[#b + 1] and next(a, #a) == nil and next(b, #b) == nil
end

-- 有人监听这个属性（dgsAddPropertyListener）时通知一声
local function notify(instance, propName, value, old)
	local listened = instance.dt.listenedProperties
	if listened and listened[propName] then
		dgsTriggerEvent("onDgsPropertyChange", instance, propName, value, old)
	end
end

-- 改之前读一次、改完再读一次，真的变了才通知（onSet 会自己换算，不能拿传进来的值比）
local function readListened(instance, propName, resolvedName)
	local listened = instance.dt.listenedProperties
	if listened and listened[propName] then return true, dgsGetProperty(instance, resolvedName) end
end
local function notifyChange(instance, propName, resolvedName, old)
	if not instance.dt.valid then return end
	local value = dgsGetProperty(instance, resolvedName)
	if not sameValue(old, value) then notify(instance, propName, value, old) end
end

function dgsSetProperty(handle, propName, ...)
	local instance = dgsResolveInstanceStrict(handle)
	if type(propName) ~= "string" then return false end
	if not instance then
		if type(handle) ~= "table" then return false end
		for _, item in pairs(handle) do dgsSetProperty(item, propName, ...) end     -- 一次设一组元素
		return true
	end

	local dt = instance.dt
	local typeName = dt.type
	local index = dgsGetPropertyIndex(typeName)

	-- 大多数属性走这里：值直接存在 dt 里，没变就什么都不做
	local entry = index[propName]
	if entry and entry.plain then
		local value, old = (...), dt[propName]
		if entry.isColor and type(value) ~= "number" and value ~= nil then
			value = dgsReadColor(value)
			if value == nil then return false end
		end
		if sameValue(value, old) then return true end
		dt[propName] = value
		if entry.changed then entry.changed(instance, value, old) end
		if entry.plain == "paint" then instance:markPaint() elseif entry.plain == "layout" then instance:markDirty() end
		if dt.listenedProperties then notify(instance, propName, value, old) end
		return true
	end

	local resolvedName
	entry, resolvedName = dgsGetTypeProperty(typeName, propName)
	if resolvedName ~= propName and entry and entry.plain then return dgsSetProperty(instance, resolvedName, ...) end
	local strict = isStrict(index)

	-- 未声明的属性：
	--   · 别的资源传进来的，当作它自己存在元素上的数据（旧版一直允许这么用）
	--   · DGS 自己的代码里，多半是写错了名字：拒绝并报错
	if not entry then
		if strict and not sourceResource then
			recordViolation(instance, propName, "未在类型 '"..tostring(typeName).."' 的 schema 中声明")
			outputDebugString("[DGS4] 未知属性 '"..propName.."' @ "..tostring(typeName), 2)
			return false
		end
		if select("#", ...) ~= 1 then return false end
		local old = dt.props[resolvedName]
		dt.props[resolvedName] = ...
		if not sameValue(old, (...)) then notify(instance, propName, (...), old) end
		return true
	end

	if entry.readOnly then
		recordViolation(instance, propName, "只读属性")
		return false
	end

	-- onSet 接管
	if type(entry.onSet) == "function" then
		-- 先校验输入（第一个参数），再交给 onSet —— 校验的是"调用方给的值"，
		-- 而不是 onSet 落地后的形态（后者由元素自己负责）。
		local firstArg = ...
		if entry.type == "color" and type(firstArg) == "string" then
			local color = dgsReadColor(firstArg)
			return color ~= nil and dgsSetProperty(instance, propName, color)
		end
		if firstArg ~= nil then
			local valid, reason = dgsCheckPropertyValue(firstArg, entry.type)
			if not valid then
				recordViolation(instance, resolvedName, reason)
				outputDebugString("[DGS4] 属性 '"..resolvedName.."': "..tostring(reason), 2)
				return false
			end
		end
		local listened, old = readListened(instance, propName, resolvedName)
		local ok, err = pcall(entry.onSet, instance, ...)
		if not ok then
			recordViolation(instance, resolvedName, "onSet 抛错: "..tostring(err))
			outputDebugString("[DGS4] 属性 '"..resolvedName.."' onSet 抛错: "..tostring(err), 1)
			return false
		end
		if entry.dirty ~= false then instance:markDirty() end
		if listened then notifyChange(instance, propName, resolvedName, old) end
		return true
	end

	-- 无 onSet：直接写入，要求单参数
	if select("#", ...) ~= 1 then
		recordViolation(instance, resolvedName,
			"属性需要一个 onSet 才能接受多参数（收到 "..select("#", ...).." 个）")
		outputDebugString("[DGS4] 属性 '"..resolvedName.."' 需要 onSet 才能接受多参数", 2)
		return false
	end

	local value = ...

	-- nil = 清除显式设置，让类型默认值重新生效。
	-- 这必须走一条单独的路：dgsCheckPropertyValue(nil, "function") 会判失败，
	-- 于是"清空 hitFunction"这种合法操作会被校验挡住。
	if value == nil then
		local listened, old = readListened(instance, propName, resolvedName)
		instance.dt.props[resolvedName] = nil
		if entry.dirty ~= false then instance:markDirty() end
		if listened then notifyChange(instance, propName, resolvedName, old) end
		return true
	end

	local valid, reason = dgsCheckPropertyValue(value, entry.type)
	if not valid then
		recordViolation(instance, resolvedName, reason)
		outputDebugString("[DGS4] 属性 '"..resolvedName.."': "..tostring(reason), 2)
		return false
	end

	local listened, old = readListened(instance, propName, resolvedName)
	instance.dt.props[resolvedName] = value
	if entry.dirty ~= false then instance:markDirty() end
	if listened then notifyChange(instance, propName, resolvedName, old) end
	return true
end

function dgsHasProperty(handle, propName)
	local instance = dgsResolveInstanceStrict(handle)
	if not instance or type(propName) ~= "string" then return false end
	local index = dgsGetPropertyIndex(instance.dt.type)
	local _, resolvedName = dgsGetTypeProperty(instance.dt.type, propName)
	if index[resolvedName] then return true end
	-- 未声明 schema 的既有元素：看实例上有没有这个字段
	local props = instance.dt.props
	return (props and props[resolvedName] ~= nil) or (instance.dt[resolvedName] ~= nil)
end

-- ==================== 批量读写 ====================

--[[
一次设一组属性。

失败时的回滚【只覆盖 dt.props 里的普通属性】。带 onSet 的属性（如 position）
由 onSet 自己落地到别处（dt.position 等），这里无法撤销 —— 全库范围内做
真正的原子批量需要每个属性支持 undo，代价远大于收益。

所以契约是：**失败的属性不会被写入，已成功写入的普通属性会被还原；
带 onSet 的属性可能已经生效**。调用方需要原子性时，应先 dgsValidateTypeRegistry
之外单独校验，或避免在批量里混用有副作用的属性。
]]
function dgsSetBatchProperty(handle, propsTable)
	if type(propsTable) ~= "table" then return false end
	local instance = dgsResolveInstanceStrict(handle)
	if not instance then return false end

	local snapshot = {}
	for propName, value in pairs(propsTable) do
		local _, resolvedName = dgsGetTypeProperty(instance.dt.type, propName)
		-- 只对首次出现的属性做快照（同一属性被别名指到两次时不覆盖第一次的快照）
		if snapshot[resolvedName] == nil then
			snapshot[resolvedName] = instance.dt.props[resolvedName]
		end
		if not dgsSetProperty(instance, propName, value) then
			-- 回滚：注意快照里的 nil 也要恢复（否则"原本没有"会变成"有旧值"）
			for name, oldValue in pairs(snapshot) do
				instance.dt.props[name] = oldValue
			end
			outputDebugString("[DGS4] dgsSetBatchProperty: '"..propName.."' 失败，已回滚", 2)
			instance:markDirty()
			return false
		end
	end
	instance:markDirty()
	return true
end

function dgsGetBatchProperty(handle, ...)
	local instance = dgsResolveInstanceStrict(handle)
	if not instance then return nil end
	local result = {}
	for i = 1, select("#", ...) do
		local propName = select(i, ...)
		result[propName] = dgsGetProperty(instance, propName)
	end
	return result
end

-- 把实例上所有"本类型声明过的"属性当前值取出来（调试 / 序列化用）
function dgsDumpProperty(handle, includeInternal)
	local instance = dgsResolveInstanceStrict(handle)
	if not instance then return nil end
	local list = dgsGetTypePropertyList(instance.dt.type, includeInternal)
	local out = {}
	for _, propName in ipairs(list) do
		out[propName] = dgsGetProperty(instance, propName)
	end
	return out, list
end

-- ==================== 完整性校验 ====================

--[[
注册后的完整性检查。老版本的"类型"由散落的全局表构成，完整性无从校验。

检查项：
  · 父类型是否存在（拼错名字、或父类型文件没加载）
  · 继承图是否有环
  · 属性条目形状是否合法（必须是 table，type 规格可识别）
  · 别名是否指向一个真实存在的属性
  · 是否声明了 onSet 却漏了 dirty 语义（多参数属性必须有 onSet，这里只提示）

返回 ok, problems（problems 是字符串数组）
]]
function dgsValidateTypeRegistry()
	local problems = {}

	local function report(msg)
		problems[#problems + 1] = msg
	end

	for typeName, desc in pairs(gDGSTypes) do
		-- 父类型存在性
		if type(desc.extends) ~= "table" then
			report("类型 '"..typeName.."' 的 extends 不是 table")
		else
			for _, parentName in ipairs(desc.extends) do
				if type(parentName) ~= "string" then
					report("类型 '"..typeName.."' 的父类型不是字符串")
				elseif not gDGSTypes[parentName] then
					local className = dgsFindClassByType(parentName)
					if not className then
						report("类型 '"..typeName.."' 的父类型 '"..parentName.."' 未注册且找不到对应类")
					end
				end
			end
		end

		-- 继承图成环
		local ancestry = dgsGetTypeAncestry(typeName)
		local seen = {}
		for _, name in ipairs(ancestry) do
			if seen[name] then
				report("类型 '"..typeName.."' 的继承图有环（重复经过 '"..name.."'）")
				break
			end
			seen[name] = true
		end

		-- 属性条目形状
		if type(desc.properties) == "table" then
			local index = dgsGetPropertyIndex(typeName)
			for propName, entry in pairs(desc.properties) do
				if type(entry) ~= "table" then
					report("类型 '"..typeName.."' 的属性 '"..propName.."' 不是 table")
				else
					local spec = entry.type
					if spec ~= nil and spec ~= "any" and spec ~= "color"
						and type(spec) ~= "string" and type(spec) ~= "table"
						and type(spec) ~= "function" then
						report("类型 '"..typeName.."' 的属性 '"..propName.."' 的 type 规格非法")
					end
					if entry.alias ~= nil then
						if type(entry.alias) ~= "string" then
							report("类型 '"..typeName.."' 的属性 '"..propName.."' 的 alias 不是字符串")
						elseif index[entry.alias] == nil then
							report("类型 '"..typeName.."' 的属性 '"..propName
								.."' 别名指向不存在的属性 '"..entry.alias.."'")
						end
					end
					if entry.onSet ~= nil and type(entry.onSet) ~= "function" then
						report("类型 '"..typeName.."' 的属性 '"..propName.."' 的 onSet 不是函数")
					end
					if entry.onGet ~= nil and type(entry.onGet) ~= "function" then
						report("类型 '"..typeName.."' 的属性 '"..propName.."' 的 onGet 不是函数")
					end
				end
			end
		end
	end

	return #problems == 0, problems
end

-- 打印注册表概览（调试命令 /dgsprop 用）
function dgsPrintTypeRegistry()
	local list = {}
	for name in pairs(gDGSTypes) do list[#list + 1] = name end
	table.sort(list)

	outputChatBox("[DGS4] 已注册类型: "..#list.." 个")
	for _, name in ipairs(list) do
		local desc = gDGSTypes[name]
		local propCount = 0
		local index = dgsGetPropertyIndex(name)
		for propName in pairs(index) do
			if propName ~= "__declared" then propCount = propCount + 1 end
		end
		outputChatBox(string.format("  %-24s props=%-3d extends=[%s]%s%s",
			name, propCount, table.concat(desc.extends or {}, ","),
			desc.plugin and " [plugin]" or "",
			desc.auto and " (auto)" or ""))
	end
end

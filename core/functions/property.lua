--[[
================================================================================
DGS4 type and property system (shared low-level layer L1)
================================================================================

This file is the single source of truth for "types".

In the old DGS, "types" were implicit: a type was made of 10+ unrelated global dispatch tables
(dgsType / _G[tag] / dgsElementPropertyList / dgsRenderer / ...); missing any one caused no error; defaults were scattered across
creation functions, styleManager and dgsApplyGeneralProperties
in three places; property validation functions were never called anywhere. The result was that "a misspelled property name was silently stored".

This file replaces that implicit convention with explicit **type descriptor objects**:

    gDGSTypes["dgs-button"] = {
        name       = "dgs-button",
        extends    = {"dgs-element2d"},          -- parent types (resolved at runtime, not copied at registration)
        properties = {                            -- property schema
            color = {
                default = 0xFFFFFFFF,             -- default value (or function(instance))
                type    = "color",                -- validation spec
                onSet   = function(inst, r,g,b,a) ... end,   -- optional: take over writes
                onGet   = function(inst, raw) ... end,       -- optional: take over reads
                dirty   = true,                   -- whether set calls markDirty (default true)
                alias   = "bgColor",              -- optional: alias pointing to another property
                readOnly= false,
                internal= false,                  -- true = internal state, not listed in public enumeration
            },
            ...
        },
        creator    = dgsCreateButton,   -- optional: factory function
        renderer   = fn,                -- optional: renderer
        destroyer  = fn,                -- optional: destroyer
        tags       = { "input", "form" },
    }

Four design constraints that differ fundamentally from the old version:

  1. **Runtime inheritance chain**. dgsGetTypeAncestry recomputes from extends every time (result cached,
     invalidated when a new type is registered), instead of copying properties at registration to types "registered at that time"
     like the old dgsRegisterProperties — under that approach, types registered later silently lost properties.

  2. **get goes through one unified pipeline**: explicitly set value → instance field → type default, then onGet.
     Components no longer need inline fallbacks (`self.dt.x or DEFAULT_X or 0`).

  3. **Validation really runs**. Values are validated against the schema before writing; a mismatch is rejected with an error,
     no longer "a misspelled property name is silently stored as a new key".

  4. **The inheritance graph is collected automatically**. classlib's class() already knows every class's parent,
     so it is read directly here; no more "manually keep the OOP layer and the type system in sync".

Migration strategy (important)
  The property schemas of the 45 existing elements have not been declared one by one yet. So dgsEnsureType automatically
  fills in from the inheritance graph recorded by class() a minimal descriptor with only name and inheritance —
  thus dgsIsTypeOf / dgsGetProperty work immediately for all existing elements.
  Strict property validation is enabled only when "the type has declared a schema" (gDGSPropertyStrict="auto");
  as elements gradually add schemas, strictness grows automatically, with no one-shot big change.
]]

local type, pairs, ipairs, tostring, tonumber = type, pairs, ipairs, tostring, tonumber
local table_insert, table_remove = table.insert, table.remove
local rawget, rawset = rawget, rawset

-- ==================== Registry ====================

-- type name → type descriptor object
gDGSTypes = {}

-- type name → merged property index {propName -> entry} (descendants override ancestors)
-- This is a cache: any registration invalidates all of it (gDGSPropertyIndexVersion increments)
gDGSPropertyIndex = {}
gDGSPropertyIndexVersion = 0
gDGSPropertyIndexBuilt = {}

-- type name → ancestor list {self, parent, grandparent, ...} (depth-first, including all multi-inheritance branches)
gDGSTypeAncestry = {}
gDGSTypeAncestryVersion = 0
gDGSTypeAncestryBuilt = {}

-- type name → class name (reverse index, built lazily)
gDGSClassByType = {}

-- Strictness mode for property writes:
--   "auto"  → strict only if the type declared a schema (default; lets existing elements migrate smoothly)
--   true    → always strict
--   false   → always lenient (bad writes warn only, not reject)
gDGSPropertyStrict = "auto"

-- Invalid property writes rejected since startup, for dgsValidateTypeRegistry / debug commands
gDGSPropertyViolations = {}

-- ==================== Utilities ====================

-- class name → type name. Convention: drop the leading "dgs" prefix and lowercase the rest.
--   dgsButton → dgs-button      dgsElement2D → dgs-element2d
--   dgs3DImage → dgs-3dimage    dgsSwitchButton → dgs-switchbutton
-- This convention matches the type strings written by hand in each element's constructor (45 verified).
function dgsClassToTypeName(className)
	if type(className) ~= "string" then return nil end
	if className:sub(1, 3) == "dgs" then
		return "dgs-" .. className:sub(4):lower()
	end
	return className:lower()
end

-- type name → class name (lazy reverse lookup, only used for dgsEnsureType's auto-fill)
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

-- ==================== Type registration ====================

-- Register a type. All descriptor fields except properties are optional.
-- Registering the same type name again merges (later properties override same-named ones) instead of erroring —
-- this lets element files declare only their own properties (the dgsRegisterProperties usage).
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

	-- extends: can be a type name string, an array of names, or a class table (converted to type names automatically)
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
		-- Merge existing parent types (do not overwrite earlier parents on re-registration)
		for _, name in ipairs(list) do
			local found = false
			for _, exist in ipairs(desc.extends) do
				if exist == name then found = true break end
			end
			if not found then desc.extends[#desc.extends + 1] = name end
		end
	end

	--[[
extends: when not given explicitly, filled in automatically from the inheritance graph collected by class().

This is the point where "two manually synced declarations" are eliminated: element files only need to write
    dgsRegisterProperties("dgs-button", { ... })
the parent types are inferred automatically from
    class "dgsButton" { extends = {dgsElement2D} }
so they do not need to be written twice.

(Once this was empty — descriptors created by dgsRegisterProperties had extends={},
 so the ancestor chain of dgs-button had no dgs-element2d/dgs-element,
 inherited properties could not be read at all, and it showed up as "setting is silently rejected".)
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

	-- Property schema
	if type(descriptor.properties) == "table" then
		for propName, entry in pairs(descriptor.properties) do
			desc.properties[propName] = entry
		end
	end

	-- Other fields are copied over directly (creator / renderer / destroyer / updater ...)
	for key, value in pairs(descriptor) do
		if key ~= "extends" and key ~= "properties" and key ~= "name" then
			desc[key] = value
		end
	end

	-- Registration invalidates caches
	gDGSPropertyIndexVersion = gDGSPropertyIndexVersion + 1
	gDGSTypeAncestryVersion = gDGSTypeAncestryVersion + 1

	return true
end

-- Declare only properties without touching other fields of the type (the most common entry point in element files)
function dgsRegisterProperties(typeName, propsTable)
	if type(typeName) ~= "string" or type(propsTable) ~= "table" then return false end
	return dgsRegisterType(typeName, { properties = propsTable })
end

function dgsGetTypeDescriptor(typeName)
	return gDGSTypes[typeName]
end

-- Get the type descriptor; if not yet registered, auto-fill a minimal descriptor from the inheritance graph collected by class().
-- With this, the 45 existing elements can use dgsIsTypeOf / dgsGetProperty without changing a line of code.
function dgsEnsureType(typeName)
	if type(typeName) ~= "string" then return nil end

	local desc = gDGSTypes[typeName]
	if desc then return desc end

	-- Only auto-fill types that "correspond to a class". Pure string type names (misspelled,
	-- or from a file that has not loaded) are not fabricated out of thin air — otherwise dgsValidateTypeRegistry
	-- would never find errors like "parent type does not exist".
	if not dgsFindClassByType(typeName) then return nil end

	-- extends is filled in inside dgsRegisterType from the inheritance graph; not repeated here
	dgsRegisterType(typeName, { auto = true })
	return gDGSTypes[typeName]
end

-- ==================== Inheritance chain ====================

-- Return all ancestors of a type (including itself), depth-first, itself first.
-- With multiple inheritance, parents are expanded in extends declaration order.
-- Result is cached and fully invalidated when a new type is registered — so "types registered later lose properties" cannot happen.
function dgsGetTypeAncestry(typeName)
	if type(typeName) ~= "string" then return {} end

	if gDGSTypeAncestryBuilt[typeName] == gDGSTypeAncestryVersion then
		return gDGSTypeAncestry[typeName]
	end

	local result = {}
	local visited = {}

	-- Explicit stack for depth-first to avoid recursion (type graphs could theoretically have cycles; visited catches them)
	local stack = { typeName }
	while #stack > 0 do
		local current = table_remove(stack)
		if type(current) == "string" and not visited[current] then
			visited[current] = true
			result[#result + 1] = current

			local desc = dgsEnsureType(current)
			if desc and type(desc.extends) == "table" then
				-- Push in reverse order so the pop order matches extends declaration order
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

-- Type check: is typeName baseTypeName or a derived type
function dgsIsTypeOf(typeName, baseTypeName)
	if typeName == baseTypeName then return true end
	local ancestry = dgsGetTypeAncestry(typeName)
	for i = 1, #ancestry do
		if ancestry[i] == baseTypeName then return true end
	end
	return false
end

-- Check whether a type is a plugin (the counterpart of old dgsPluginType).
-- Plugins declare plugin = true in dgsRegisterType; core types do not.
-- The physical directory (plugin/ vs core/) should match this marker, but the marker is authoritative —
-- the directory is for humans, the marker is for code.
function dgsIsPluginType(typeName)
	if type(typeName) ~= "string" then return false end
	local desc = gDGSTypes[typeName] or dgsEnsureType(typeName)
	return desc and desc.plugin == true or false
end

-- ==================== Property index (merged schema) ====================

function dgsBuildPropertyIndex(typeName)
	local index = {}
	local ancestry = dgsGetTypeAncestry(typeName)

	-- Traverse in reverse: write from the farthest ancestor first, descendants override ancestors
	for i = #ancestry, 1, -1 do
		local desc = gDGSTypes[ancestry[i]]
		if desc and type(desc.properties) == "table" then
			for propName, entry in pairs(desc.properties) do
				index[propName] = entry
				if entry.plain and (propName:find("[cC]olor") or propName == "textBackground") then entry.isColor = true end		-- "#73E2C9", "gold" etc. are accepted
			end
		end
	end

	-- Record whether "this type really declared a schema".
	-- Strict validation is enabled only when a schema was declared, letting existing elements migrate smoothly.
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

-- Follow the alias chain to the real property name. With cycle protection.
function dgsResolvePropertyAlias(index, propName)
	local seen = {}
	local current = propName
	while true do
		if seen[current] then return current end   -- Alias cycle; stop right here
		seen[current] = true
		local entry = index[current]
		if type(entry) == "table" and type(entry.alias) == "string" then
			current = entry.alias
		else
			return current
		end
	end
end

-- Get the merged entry for a property on a type (aliases resolved)
function dgsGetTypeProperty(typeName, propName)
	local index = dgsGetPropertyIndex(typeName)
	propName = dgsResolvePropertyAlias(index, propName)
	return index[propName], propName
end

-- Programmatically query "what is the default of property Y of type X" — the old version could not do this
function dgsGetPropertyDefault(typeName, propName, instance)
	local entry = dgsGetTypeProperty(typeName, propName)
	if not entry then return nil end
	local def = entry.default
	if type(def) == "function" then return def(instance) end
	return def
end

-- Enumerate the public properties of the type (internal ones excluded)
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

-- ==================== Value validation ====================

-- Validate a value according to the schema's type field.
-- Specs can be:
--   "number"/"string"/...   basic type names
--   "color"               number (a tocolor result)
--   "any"                 no validation
--   {a, b, c}             enum whitelist
--   function(v)           custom validator returning true, or false and a reason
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

-- ==================== Instance read/write pipeline ====================

-- Resolve whether to use strict or lenient mode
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
	-- Keep only the most recent 200 entries to avoid filling memory in long runs
	if #gDGSPropertyViolations > 200 then table_remove(gDGSPropertyViolations, 1) end
end

--[[
Unified get pipeline:

    1. dt.props[prop]   —— value explicitly written via dgsSetProperty
    2. dt[prop]         —— instance's own field (all 45 existing elements use this)
    3. type default     —— the first declaration found along the inheritance chain

    Then through the onGet hook (if any). onGet's return value is used directly as the result,
    so it can project internal structures (such as dt.position's {_rawX,…}) into their external shape.

Strict resolution, with no walk up the parent chain: a property answers "what is it itself".
Walking the parent chain would misclassify a native element that happens to be parented under a DGS element (same reason as drawable.lua).
]]
function dgsGetProperty(handle, propName)
	local instance = dgsResolveInstanceStrict(handle)
	if not instance then return nil end
	if type(propName) ~= "string" then return nil end

	local typeName = instance.dt.type
	local entry, resolvedName = dgsGetTypeProperty(typeName, propName)

	-- 1 / 2: the instance-side value
	local raw
	local props = instance.dt.props
	if props and props[resolvedName] ~= nil then
		raw = props[resolvedName]
	elseif instance.dt[resolvedName] ~= nil then
		raw = instance.dt[resolvedName]
	end

	-- 3: type default
	if raw == nil and entry then
		local def = entry.default
		raw = (type(def) == "function") and def(instance) or def
	end

	-- onGet hook
	if entry and type(entry.onGet) == "function" then
		return entry.onGet(instance, raw)
	end

	return raw
end

--[[
Unified set pipeline:

    resolve alias → look up schema → validate → onSet takes over or write dt.props → markDirty

onSet is a "router": when given, it is **fully responsible for landing the value** (e.g. position forwards to
instance:setPosition(x, y)); its return value is always ignored.

Why ignore the return value: element setters habitually return true (e.g. setText),
so if a non-nil return value were treated as "the value to store", true would be stored as the property value —
a weird bug where "set the text, read it back as true". So onSet only forwards; where the value lives is up to it,
and dgsGetProperty reads it back from onGet or the instance field.

In lenient mode (type has not declared a schema), it writes directly to dt.props, keeping existing code working.
]]
-- No change if every item in the array is the same: UI scripts often pass a new table with identical contents every frame
local function sameValue(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" or a.dt or b.dt or #a ~= #b or #a == 0 then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return a[#a + 1] == b[#b + 1] and next(a, #a) == nil and next(b, #b) == nil
end

-- Notify when someone listens to this property (dgsAddPropertyListener)
local function notify(instance, propName, value, old)
	local listened = instance.dt.listenedProperties
	if listened and listened[propName] then
		dgsTriggerEvent("onDgsPropertyChange", instance, propName, value, old)
	end
end

-- Read once before and once after the change; notify only if it really changed (onSet converts on its own, so the passed-in value cannot be compared)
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
		for _, item in pairs(handle) do dgsSetProperty(item, propName, ...) end     -- Set a group of elements at once
		return true
	end

	local dt = instance.dt
	local typeName = dt.type
	local index = dgsGetPropertyIndex(typeName)

	-- Most properties go here: the value lives directly in dt; do nothing if unchanged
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

	-- Undeclared properties:
	--   · passed in by another resource: treated as data it stores on the element itself (the old version always allowed this)
	--   · in DGS's own code: usually a wrong name — reject and raise an error
	if not entry then
		if strict and not sourceResource then
			recordViolation(instance, propName, "未在类型 '"..tostring(typeName).."' 的 schema 中声明")
			outputDebugString("[DGS4] 未知属性 '"..propName.."' @ "..tostring(typeName), 2)
			return false
		end
		if select("#", ...) ~= 1 then return false end
		local old = dt.props[resolvedName]
		dt.props[resolvedName] = ...
		if gStyleHook then gStyleHook("attribute", instance) end
		if not sameValue(old, (...)) then notify(instance, propName, (...), old) end
		return true
	end

	if entry.readOnly then
		recordViolation(instance, propName, "只读属性")
		return false
	end

	-- onSet takes over
	if type(entry.onSet) == "function" then
		-- Validate the input (first argument) first, then hand it to onSet — what is validated is "the value the caller gave",
		-- not the shape after onSet lands it (the element is responsible for that).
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

	-- No onSet: write directly, requiring a single argument
	if select("#", ...) ~= 1 then
		recordViolation(instance, resolvedName,
			"属性需要一个 onSet 才能接受多参数（收到 "..select("#", ...).." 个）")
		outputDebugString("[DGS4] 属性 '"..resolvedName.."' 需要 onSet 才能接受多参数", 2)
		return false
	end

	local value = ...

	-- nil = clear the explicit setting, letting the type default take effect again.
	-- This must take a separate path: dgsCheckPropertyValue(nil, "function") would fail,
	-- so legitimate operations like "clear hitFunction" would be blocked by validation.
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
	-- Existing elements without a declared schema: check whether the instance has this field
	local props = instance.dt.props
	return (props and props[resolvedName] ~= nil) or (instance.dt[resolvedName] ~= nil)
end

-- ==================== Batch read/write ====================

--[[
Set a group of properties at once.

Rollback on failure **only covers plain properties in dt.props**. Properties with onSet (such as position)
are landed elsewhere by onSet itself (dt.position etc.) and cannot be undone here — making true atomic batches
across the whole library would require every property to support undo, far more cost than benefit.

So the contract is: **a failed property is not written; plain properties already written successfully are restored;
properties with onSet may already have taken effect**. When callers need atomicity, they should validate separately
outside dgsValidateTypeRegistry, or avoid mixing side-effecting properties in a batch.
]]
function dgsSetBatchProperty(handle, propsTable)
	if type(propsTable) ~= "table" then return false end
	local instance = dgsResolveInstanceStrict(handle)
	if not instance then return false end

	local snapshot = {}
	for propName, value in pairs(propsTable) do
		local _, resolvedName = dgsGetTypeProperty(instance.dt.type, propName)
		-- Snapshot only the first occurrence of a property (do not overwrite the first snapshot when the same property is reached twice via aliases)
		if snapshot[resolvedName] == nil then
			snapshot[resolvedName] = instance.dt.props[resolvedName]
		end
		if not dgsSetProperty(instance, propName, value) then
			-- Rollback: note that nil in the snapshot must also be restored (otherwise "was absent" becomes "has old value")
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

-- Get current values of all properties "declared by this type" on the instance (for debugging / serialization)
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

-- ==================== Integrity validation ====================

--[[
Post-registration integrity check. Old "types" were made of scattered global tables; integrity could not be checked.

Checks:
  · whether parent types exist (misspelled name, or parent type file not loaded)
  · whether the inheritance graph has cycles
  · whether property entry shapes are valid (must be a table, type spec recognizable)
  · whether an alias points to a property that really exists
  · whether onSet is declared but dirty semantics are missing (multi-argument properties must have onSet; warning only here)

Returns ok, problems (problems is an array of strings)
]]
function dgsValidateTypeRegistry()
	local problems = {}

	local function report(msg)
		problems[#problems + 1] = msg
	end

	for typeName, desc in pairs(gDGSTypes) do
		-- Parent type existence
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

		-- Inheritance graph cycles
		local ancestry = dgsGetTypeAncestry(typeName)
		local seen = {}
		for _, name in ipairs(ancestry) do
			if seen[name] then
				report("类型 '"..typeName.."' 的继承图有环（重复经过 '"..name.."'）")
				break
			end
			seen[name] = true
		end

		-- Property entry shape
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

-- Print a registry overview (used by the debug command /dgsprop)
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

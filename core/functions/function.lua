--[[
================================================================================
DGS4 type identification and argument assertions (shared low-level layer L1)
================================================================================

This file provides two things:

  1. Type identification: dgsIsInstanceType / dgsTypeOf / dgsIsDGSHandle
     unify "DGS instance / MTA Element / destroyed remnant / plain Lua value" into decidable type strings.

  2. Argument assertion macros: dgsAsrt / dgsArgTypeAsrt / dgsArgRangeAsrt / dgsWarn
     expanded by the macro preprocessor and inlined into error/outputDebugString at the call site, with no function call overhead.

Note: this file is loaded by bootloader's macro preprocessor, so it can use macros defined with define.
      The argument names written in define have prefix relationships (@arg is a prefix of @argIndex),
      and macro replacement runs in declaration order, so @arg must be last — do not reorder arguments.
]]

-- ==================== Type identification ====================

-- Whether it is a DGS instance (plain Lua table + dt data table)
function dgsIsInstanceType(mixedInstance)
	if type(mixedInstance) ~= "table" then return false end
	local dt = mixedInstance.dt
	return type(dt) == "table" and dt.valid ~= nil
end

-- Whether it is a "DGS handle": accepts both DGS instances and MTA Elements
function dgsIsDGSHandle(mixed)
	return dgsIsInstanceType(mixed) or isElement(mixed)
end

-- Unified type string
function dgsTypeOf(mixed)
	if dgsIsInstanceType(mixed) then
		-- DGS instance: the type is in dt.type (old architecture mixed.dgsType, deprecated)
		return mixed.dt.type or "dgs-element"
	elseif isElement(mixed) then
		-- MTA Element: use the engine's own type string
		return getElementType(mixed)
	elseif type(mixed) == "userdata" then
		-- A destroyed element degrades into a plain userdata remnant
		return "garbage"
	end
	return type(mixed)
end

-- Stricter check: is this handle a still-valid DGS element
function dgsIsElement(mixed)
	if dgsIsInstanceType(mixed) then
		return mixed.dt.valid == true
	end
	return isElement(mixed)
end

--[[
Strict handle resolution: only accepts "this handle is itself a DGS instance", **no walk up the parent chain**.

The difference from dgsResolveInstance in utils/events.lua is fundamental here, not style:
  · event semantics are "bubbling" — an event on a child finds handlers along the parent chain, so walking up is right.
  · property/draw semantics are "what is it itself" — walking up would make a native shader / native element
    that happens to be parented under a DGS element via setElementParent be misjudged as a DGS instance,
    so what should take the native branch takes the DGS branch, showing up as "drawn wrong / property read wrong", very hard to locate.

So both resolvers must be kept, and call sites must choose the right semantics.
]]
function dgsResolveInstanceStrict(handle)
	if type(handle) == "table" then
		-- Already a DGS instance (has a dt table)
		return handle.dt and handle or nil
	elseif isElement(handle) then
		-- MTA Element: check the reverse table; not found means nil (no walking up)
		return gElementsByMTAElement[handle]
	end
	return nil
end

-- ==================== Argument assertion macros ====================

-- Unconditional assertion: raises an error if the condition is false
define "dgsAsrt(@fncName,@info)" "error('[DGS]Bad argument @'..tostring(@fncName)..', '@info)"

-- Type assertion: raises an error if the argument type does not match
define "dgsArgTypeAsrt(@fncName,@argIndex,@argExpectedType,@arg)" "error('[DGS]Bad argument @'..tostring(@fncName)..', at argument @argIndex, expected @argExpectedType, got '..tostring(dgsTypeOf(@arg)))"

-- Range assertion: raises an error if the argument is out of range
define "dgsArgRangeAsrt(@fncName,@argIndex,@argExpectedType,@argExpectedRange,@arg)" "error('[DGS]Bad argument @'..tostring(@fncName)..', at argument @argIndex, expected @argExpectedType @argExpectedRange, got '..tostring(dgsTypeOf(@arg))..' ('..tostring(@arg)..')')"

-- Type warning: does not raise, only outputs debug info (for lenient compatibility)
define "dgsWarn(@fncName,@argIndex,@argExpectedType,@arg)" "outputDebugString('[DGS]Bad argument @'..tostring(@fncName)..', at argument @argIndex, expected @argExpectedType, got '..tostring(dgsTypeOf(@arg)),2)"

-- ==================== Common validation helpers (function form, for non-macro contexts) ====================

-- Coerce the argument to a number; return the default on failure
function dgsToNumber(value, default)
	local n = tonumber(value)
	if n == nil then return default end
	return n
end

-- Coerce the argument to a boolean
function dgsToBoolean(value, default)
	if value == nil then return default end
	return value and true or false
end

-- Coerce the argument to a string
function dgsToString(value, default)
	if value == nil then return default end
	return tostring(value)
end

-- Relative paths passed from another resource are relative to that resource
function dgsGetCallerPath(path)
	if path:find(":", 1, true) then return path end
	return ":" .. getResourceName(sourceResource or resource) .. "/" .. path:gsub("^/", "")
end

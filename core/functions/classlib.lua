--[[
================================================================================
DGS4 Class Library - object-oriented programming support
================================================================================

Design ideas:
  - support single and multiple inheritance
  - handle initialization functions automatically
  - support method override and calling parent methods
  - performance: avoid unnecessary table lookups
]]

local getmetatable = getmetatable
local setmetatable = setmetatable
local tostring = tostring
local tonumber = tonumber
local setfenv = setfenv
local rawget = rawget
local rawset = rawset

-- ==================== Class definition system ====================

--[[
Automatic collection of the inheritance graph.

class() already knows each class's parent — record this information, and the property/type system
(core/functions/property.lua) can read it directly; no more "declare the parent once in the OOP layer,
again in the type system" manual sync. The old DGS failed exactly here: classlib's
dgsRoot→dgsBasic→dgs2D→concrete class and the underlying tag system were two independent hierarchies kept aligned by hand.

  gDGSClassNames   class table → class name        (turns the "class table reference" in extends back into a name)
  gDGSClassParents class name → {parent names,…}  (root classes with no parent record an empty table)
]]
gDGSClassNames = gDGSClassNames or {}
gDGSClassParents = gDGSClassParents or {}

-- Create a class
function class(name)
    return function(definition)
        local newClassTable = {}

        -- Record the inheritance graph. This must happen here — the third step below sets definition.extends to nil,
        -- after which the parent information is no longer available.
        gDGSClassNames[newClassTable] = name
        local parentNames = {}
        if type(definition.extends) == "table" then
            for _, parentClass in pairs(definition.extends) do
                local parentName = gDGSClassNames[parentClass]
                if parentName then parentNames[#parentNames + 1] = parentName end
            end
        end
        gDGSClassParents[name] = parentNames

        -- First step: inherit parent class methods
        if definition.extends then
            local extends = definition.extends
            if type(extends) == "table" then
                -- Multiple inheritance supported: {parentClass1, parentClass2, ...}
                if extends[1] then
                    for i, parentClass in ipairs(extends) do
                        if type(parentClass) == "table" then
                            for methodName, method in pairs(parentClass) do
                                newClassTable[methodName] = method
                            end
                        end
                    end
                else
                    -- Single parent {parentClass}
                    for methodName, method in pairs(extends) do
                        newClassTable[methodName] = method
                    end
                end
            end
        end
        
        -- Second step: add this class's definition, overriding inherited methods
        definition.extends = nil
        for methodName, method in pairs(definition) do
            newClassTable[methodName] = method
        end
        
        -- Third step: create the class metatable so it can be called to create instances
        --
        -- The instance metatable is built [only once per class] and reused.
        -- The old way was setmetatable(newInstance, {__index = newClassTable}) —
        -- every instance created a new {__index=…} table. For 1000 elements that is 1000
        -- extra hash tables (each ~40B header + 1 slot), pure memory waste; LuaJIT also
        -- cannot treat the "metatable shape" as a constant and optimize it.
        local instanceMetatable = { __index = newClassTable }

        _G[name] = setmetatable(newClassTable, {
            __call = function(self, ...)
                local newInstance = setmetatable({}, instanceMetatable)
                -- Call the initializer (same name as the class)
                if self[name] then
                    self[name](newInstance, ...)
                end
                -- Plugin runtime hook: register after construction if the type is a plugin.
                -- Look up globals lazily (classlib runs first in the bootstrap layer; dgsRegisterPlugin loads only in L1)
                if newInstance.dt and newInstance.dt.type and dgsIsPluginType and dgsRegisterPlugin and dgsIsPluginType(newInstance.dt.type) then
                    dgsRegisterPlugin(newInstance)
                end
                -- onDgsCreate fires after construction (internal child elements also fire it, like DGS3's onDGSElementCreate)
                if dgsElementConstructed then dgsElementConstructed(newInstance) end
                return newInstance
            end,
            __index = {
                -- Add a static method (class method)
                new = function(self, ...)
                    local newInstance = setmetatable({}, instanceMetatable)
                    if self[name] then
                        self[name](newInstance, ...)
                    end
                    -- Plugin runtime hook: consistent with __call
                    if newInstance.dt and newInstance.dt.type and dgsIsPluginType and dgsRegisterPlugin and dgsIsPluginType(newInstance.dt.type) then
                        dgsRegisterPlugin(newInstance)
                    end
                    if dgsElementConstructed then dgsElementConstructed(newInstance) end
                    return newInstance
                end,
                -- Get the class name
                getClassName = function(self)
                    return name
                end,
                -- Check whether it is an instance of some class
                isInstance = function(self, value)
                    return getmetatable(value) and getmetatable(value).__index == newClassTable
                end
            }
        })
    end
end

-- ==================== Utility functions ====================

-- Get the object's class (class table, class name)
-- An instance's metatable is shared per class, and __index points directly to the class table — one lookup,
-- no need to walk _G to find it (the old implementation compared against the static method table, which never matched).
function getClass(instance)
    if not instance then return nil end
    local mt = getmetatable(instance)
    if not mt then return nil end
    local klass = mt.__index
    if type(klass) ~= "table" then return nil end
    return klass, gDGSClassNames[klass]
end

-- Check whether an object is an instance of some class
function instanceof(instance, className)
    if not instance or not className then return false end
    local klass = _G[className]
    if not klass then return false end
    local mt = getmetatable(instance)
    return mt ~= nil and mt.__index == klass
end

-- Call a parent method (supports method chaining)
function super(instance, parentName, methodName, ...)
    if not instance or not parentName or not methodName then return nil end
    local parent = _G[parentName]
    if parent and parent[methodName] then
        return parent[methodName](instance, ...)
    end
    return nil
end

-- ==================== Practical utilities ====================

-- Copy a table (shallow copy)
function tableCopy(t)
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = v
    end
    return copy
end

-- Merge tables
function tableMerge(target, source)
    for k, v in pairs(source) do
        if target[k] == nil then
            target[k] = v
        end
    end
    return target
end
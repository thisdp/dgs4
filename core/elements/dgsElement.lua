--[[
================================================================================
DGS4 base element class - base class of all elements
================================================================================

Design ideas:
  1. Create MTA Elements uniformly: every element creates one, avoiding on-demand creation complexity
  2. Layered caches: use the dt table for data and the cache table for computed results
  3. Dirty flag system: minimize repeated computation, achieving "no work, no cost"
  4. Key data structures:
      - uid: global unique ID
      - type: element type
      - valid: whether it is valid (not destroyed)
      - element: associated MTA Element
     - dt: data table (visibility, position, size, ...)
     - parent/children: parent-child relations

]]

--[[
Core concepts:
  Instance: a simple table with:
    - Metatable: __index points to the class method table
    - Data: dt.uid, dt.type, dt.valid, dt.element
    - Properties: self.dt (data), self.parent, self.children
    
  Key design decisions:
    - Create MTA Elements uniformly: every instance creates one, avoiding complex on-demand creation logic
    - Efficient parent-child tree: direct references in parent/children, avoiding second lookups
    - Cascading dirty flags: changing a property recursively marks all descendants "dirty"
]]

-- Global data table
gElements = {}

-- Create the base dt table
local function createDtTable(instance)
    local dt = {
        -- Metadata: element identification
        uid = gDGSElementIndexCounter,
        type = "dgs-instance",
        valid = true,
        element = nil,
        
        -- Status flags
        isDirty = true,
        visible = true,
        enabled = true,

        -- Whether [intentionally not attached to the render tree].
        -- Most elements are tree nodes (a root or a child of some element); but text segments, text renderers
        -- and similar "drawers held by other elements" have no parent at all. Default false = should be in the tree,
        -- so dgsGetOrphanElements can use it to separate "elements left out of the tree" from "normal helper objects".
        detached = false,
        
        -- List managing attached elements
        destructionList = nil,

        -- Property system: stores only values "explicitly set by dgsSetProperty".
        -- Defaults are not here — they come from the type schema (core/functions/property.lua).
        -- This is exactly what the old version could not do: defaults were scattered across creation functions, styleManager,
        -- dgsApplyGeneralProperties in three places, and "instance values" and "defaults" were mixed in the same table,
        -- so it could not answer "what is the default of property Y of type X". After separating them:
        --   dt.props[name] has a value → the user set it
        --   absent              → use the schema default, and defaults are programmatically queryable
        props = {},
        
        -- Creator resource: sourceResource is set by the export wrapper; otherwise it is DGS itself
        resource = (function()
            local creator = sourceResource or resource
            local selfRes = resource
            local name = creator and getResourceName and getResourceName(creator) or "?"
            if name == "?" then return "dgs" end
            if selfRes and name == getResourceName(selfRes) then return "dgs" end
            return name
        end)(),

        -- Cache (stores computed results, not modified directly)
        cache = {
            visible = true,
            enabled = true,
            alpha = 1,
            isDirty = true
        }
    }
    return dt
end

class "dgsElement" {
--[[
================================================================================
Basic initialization and property management
================================================================================
]]

    -- element: when there is an existing MTA element use it (browser); otherwise create a new one
    dgsElement = function(self, instanceType, element)
        -- Initialize the data table
        self.dt = createDtTable(self)

        -- Generate a global unique ID
        self.dt.uid = gDGSElementIndexCounter
        -- This counter can be used till end of the universe, but we will reset it to prevent overflow
        gDGSElementIndexCounter = (gDGSElementIndexCounter + 1) % dgsMaxDoubleInteger
        
        -- Set the instance type
        self.dt.type = instanceType or "dgs-element"
        
        -- Mark valid (not destroyed)
        self.dt.valid = true
        
        -- Create the MTA Element uniformly
        -- Advantages: concise code, consistent behavior, uses MTA's native event system
        self.dt.element = element or createElement(dgsLegacyTypeName(self.dt.type))

        -- Establish MTA Element -> instance reverse lookup (old APIs and event callbacks depend on it)
        gElementsByMTAElement[self.dt.element] = self

        -- Who created it: when that resource stops, this element must be destroyed along with it
        dgsBindToResource(self, sourceResource or resource)

        -- Initialize the destruction list (for managing attached objects)
        self.dt.destructionList = nil
        
        -- Initialize parent-child relations
        self.parent = nil
        self.children = nil
        
        -- Initialize a custom render function (optional, to override the default renderer)
        --
        -- By default [no table is created]: 99% of elements have no render injection, and paying 264B/element for an empty table
        -- (measured: 1000 elements ≈ 258KB) is not worth it. Created only at the first setCustom*Render,
        -- and in main.lua `local cr = element.customRenderers` is already safe for nil.
        self.customRenderers = nil
        
        -- Add to the global element table
        gElements[self.dt.uid] = self
        if gStyleHook then gStyleHook("new", self) end
        
        return self
    end,
    
--[[
================================================================================
Lifecycle management: destruction and validity checks
================================================================================
]]

    destroy = function(self)
        local dt = self.dt
        -- 1. Prevent double destruction
        if not dt.valid then return false end
        if isElement(dt.element) and not self.noLifeEvents then
            -- Like DGS3: lose focus and leave the mouse before destruction, so scripts that hide tooltips on those events receive them
            local state = gElementState
            if state.focused then dgsBlurInside(self) end
            if state.hovered == self then
                state.hovered = nil
                dgsTriggerEvent("onDgsMouseLeave", self)
            end
            if not dt.valid then return false end
            dgsTriggerEvent("onDgsDestroy", self)
        end
        if not dt.valid then return false end      -- Destroyed again inside an event
        dt.valid = false
        dgsForgetElement(self)
        
        -- 2. Remove from the global element table
        gElements[dt.uid] = nil
        
        -- 3. Remove from the root element list
        if not self.parent then
            dgsRemoveRootElement(self)
        end

        -- 4. Remove from the parent's child list
        if self.parent and self.parent.children then
            local childIdx = table.find(self.parent.children, self)
            if childIdx then
                table.remove(self.parent.children, childIdx)
                if self.parent.dt.valid and self.parent.onChildRemoved then self.parent:onChildRemoved(self) end
                if gStyleHook then gStyleHook("gone", self.parent) end
            end
        end

        -- 5. Recursively destroy all child elements
        if self.children then
            for i = #self.children, 1, -1 do
                self.children[i]:destroy()
            end
        end

        -- 6. Destroy elements in the to-destroy list
        if dt.destructionList then
            for _, instance in ipairs(dt.destructionList) do
                if instance and instance:isValid() then
                    instance:destroy()
                end
            end
        end

        -- Textures, shaders, sounds, etc. destroyed together with this element (dgsAttachToAutoDestroy)
        local autoDestroyList = dt.autoDestroyList
        if autoDestroyList then
            for _, item in pairs(autoDestroyList) do
                if isElement(item) then destroyElement(item) end
            end
        end

        if dt.box or dt.backgroundTexture or self.partBox then dgsBoxStyle.release(dt.box or {}, self) end

        -- 6.5 Plugin runtime cleanup: remove from dgsPluginTable (if the plugin system is loaded).
        -- Must be before step 7 — dgsGetPluginType uses the reverse table, which at this point is not cleared yet.
        if dgsUnregisterPlugin then
            dgsUnregisterPlugin(self)
        end

        -- 7. Destroy the MTA Element
        local handle = dt.element
        if handle then
            gElementsByMTAElement[handle] = nil
            if not dt.nativeDestroying and isElement(handle) then destroyElement(handle) end
        end

        return true
    end,

    -- Get the DGS instance from any handle: the instance itself / MTA Element / its children all resolve
    getInstance = function(self)
        return self
    end,

    isValid = function(self)
        return self.dt.valid
    end,

    addToDestructionList = function(self, instance)
        if not instance then return false end
        if not self.dt.destructionList then
            self.dt.destructionList = {}
        end
        table.insert(self.dt.destructionList, instance)
        return true
    end,

    removeFromDestructionList = function(self, instance)
        if not instance or not self.dt.destructionList then return false end
        local idx = table.find(self.dt.destructionList, instance)
        if idx then
            table.remove(self.dt.destructionList, idx)
            return true
        end
        return false
    end,

--[[
================================================================================
MTA Element access interface
================================================================================
]]

    getMTAElement = function(self)
        return self.dt.element
    end,

--[[
================================================================================
Parent-child management
================================================================================
]]

    setParent = function(self, parent)
        -- Check validity
        if not self:isValid() then return false end
        if parent and not parent:isValid() then return false end
        
        -- If the parent changes, mark dirty
        if self.parent ~= parent then
            self:markDirty()
        end
        
        -- Remove from the old parent's child list
        gTreeChanged = true
        if not self.parent then dgsRemoveRootElement(self) end
        if self.parent and self.parent.children then
            local oldChildIdx = table.find(self.parent.children, self)
            if oldChildIdx then
                table.remove(self.parent.children, oldChildIdx)
            end
            if self.parent.onChildRemoved then self.parent:onChildRemoved(self) end
        end
        
        -- Set the new parent
        self.parent = parent
        
        -- Add to the new parent's child list
        if parent then
            if not parent.children then
                parent.children = {}
            end
            table.insert(parent.children, self)
            if parent.onChildAdded then parent:onChildAdded(self) end
        else
            -- Add as a root element
            dgsAddRootElement(self)
        end

        -- Keep the MTA element parent-child relation consistent: events bubble up along it,
        -- so attaching onDgsMouseClickUp on a panel receives clicks of all buttons inside (source is the button).
        setElementParent(self.dt.element, parent and parent.dt.element or resourceRoot)
        if gStyleHook then gStyleHook("tree", self) end
        
        return true
    end,

    -- Style sheets, see core/functions/styleSheet.lua
    addClass = function(self, names) dgsAddClass(self, names) return self end,
    removeClass = function(self, names) dgsRemoveClass(self, names) return self end,
    toggleClass = function(self, names, state) dgsToggleClass(self, names, state) return self end,
    hasClass = function(self, name) return dgsHasClass(self, name) end,
    setCSS = function(self, css) dgsSetCSS(self, css) return self end,

    getParent = function(self)
        return self.parent
    end,

    getChildren = function(self)
        return self.children or {}
    end,

    addChild = function(self, child)
        if not child or not child:isValid() then return false end
        return child:setParent(self)
    end,

--[[
================================================================================
Dirty flag system: cascading marks, update management
================================================================================
]]

    -- Mark this element "dirty" (automatically cascades to children)
    -- Note: do not recursively mark children, because updates cascade to them
    markDirty = function(self)
        if not self.dt.valid then return end
        
        -- Call the global dirty-mark function
        dgsMarkElementAsDirty(self)
        local parent = self.parent
        if parent and parent.onChildDirty then parent:onChildDirty(self) end      -- Layout containers need to be laid out again
    end,

    -- Only appearance changed (color, text, image), position and size did not: no need to relayout
    markPaint = function(self)
        if self.dt.valid then dgsMarkElementPaint(self) end
    end,



--[[
================================================================================
Custom render function settings
================================================================================
]]

    setCustomPreRender = function(self, func)
        if not self:isValid() then return false end
        if func and type(func) == "function" then
            local cr = self.customRenderers
            if not cr then cr = {}; self.customRenderers = cr end
            cr.preRender = func
            return true
        elseif func == nil then
            if self.customRenderers then self.customRenderers.preRender = nil end
            return true
        end
        return false
    end,

    setCustomRender = function(self, func)
        if not self:isValid() then return false end
        if func and type(func) == "function" then
            local cr = self.customRenderers
            if not cr then cr = {}; self.customRenderers = cr end
            cr.render = func
            return true
        elseif func == nil then
            if self.customRenderers then self.customRenderers.render = nil end
            return true
        end
        return false
    end,

    setCustomPostRender = function(self, func)
        if not self:isValid() then return false end
        if func and type(func) == "function" then
            local cr = self.customRenderers
            if not cr then cr = {}; self.customRenderers = cr end
            cr.postRender = func
            return true
        elseif func == nil then
            if self.customRenderers then self.customRenderers.postRender = nil end
            return true
        end
        return false
    end,

    getCustomPreRender = function(self)
        local cr = self.customRenderers
        return cr and cr.preRender or nil
    end,

    getCustomRender = function(self)
        local cr = self.customRenderers
        return cr and cr.render or nil
    end,

    getCustomPostRender = function(self)
        local cr = self.customRenderers
        return cr and cr.postRender or nil
    end,

    -- Virtual method: update logic implemented by subclasses
    update = function(self)
        -- Base implementation: update the visibility cache
        self.dt.cache.visible = self:isVisible()
        self.dt.isDirty = false
    end,

--[[
================================================================================
Visibility and hiding management
================================================================================
]]

    setVisible = function(self, visible)
        if self.dt.visible ~= visible then
            self.dt.visible = visible
            gTreeChanged = true
            self:markDirty()
            if not visible then dgsBlurInside(self) end
        end
    end,

    -- Disabled elements (and elements inside them) do not receive the mouse; clicks fall to elements below
    setEnabled = function(self, enabled)
        enabled = enabled and true or false
        if self.dt.enabled ~= enabled then
            self.dt.enabled = enabled
            gHoverStale = true
            self:markDirty()
            if gStyleHook then gStyleHook("enabled", self) end
        end
    end,

    getEnabled = function(self)
        return self.dt.enabled
    end,

    getVisible = function(self)
        return self.dt.visible
    end,

    isVisible = function(self)
        -- Check that this element and all its ancestors are visible
        local current = self
        while current do
            if not current.dt.visible then
                return false
            end
            current = current.parent
        end
        return true
    end,

--[[
================================================================================
Position and size management
================================================================================
]]



--[[
================================================================================
Virtual methods: implemented by subclasses
================================================================================
]]

    render = function(self)
        -- Virtual method; subclasses should override
    end,

--[[
================================================================================
Event system: use MTA native events
================================================================================
]]

    -- MTA signature: addEventHandler(eventName, attachedTo, handlerFunction, propagated, priority)
    -- The 4th argument is propagated (boolean), not priority — passing priority makes the element
    -- receive same-named events propagated from other elements. Fixed to false here.
    addEventListener = function(self, eventName, handler, priority)
        if type(eventName) ~= "string" or type(handler) ~= "function" then
            return false
        end
        return addEventHandler(eventName, self.dt.element, handler, false, priority or "normal")
    end,

    removeEventListener = function(self, eventName, handler)
        if type(eventName) ~= "string" or type(handler) ~= "function" then
            return false
        end
        return removeEventHandler(eventName, self.dt.element, handler)
    end,

    -- Fire an event. The event name must be registered in DGSEvents in utils/events.lua,
    -- otherwise MTA silently returns false (a common cause of "the event system does not work at all").
    triggerEvent = function(self, eventName, ...)
        if type(eventName) ~= "string" then
            return false
        end
        return triggerEvent(eventName, self.dt.element, ...)
    end,

    -- Old API compatibility
    dgsAddEventHandler = function(self, eventName, handler)
        return self:addEventListener(eventName, handler)
    end,

    dgsRemoveEventHandler = function(self, eventName, handler)
        return self:removeEventListener(eventName, handler)
    end,

--[[
================================================================================
Property system (thin wrapper; the real implementation is in core/functions/property.lua)

Why not implement it directly here: property reads/writes must work on "any DGS handle"
(instance / MTA Element), which is the module-function usage (dgsGetProperty(el, "color"));
the method form here is syntactic sugar for "I am sure I hold an instance".
Both share the same pipeline; there are no two behaviors.
================================================================================
]]

    setProperty = function(self, propName, ...)
        return dgsSetProperty(self, propName, ...)
    end,

    getProperty = function(self, propName)
        return dgsGetProperty(self, propName)
    end,

    hasProperty = function(self, propName)
        return dgsHasProperty(self, propName)
    end,

    getProperties = function(self, includeInternal)
        return dgsDumpProperty(self, includeInternal)
    end,

    -- Whether this instance is of some type (walk the inheritance chain, not string equality)
    isTypeOf = function(self, baseTypeName)
        return dgsIsTypeOf(self.dt.type, baseTypeName)
    end,

    -- Whether this instance is a plugin (runtime distinction between core and plugin)
    isPlugin = function(self)
        return dgsIsPluginType(self.dt.type)
    end,

    -- The default values declared in the property schema of the instance's type
    getPropertyDefault = function(self, propName)
        return dgsGetPropertyDefault(self.dt.type, propName, self)
    end,
}

--[[
================================================================================
Type schema: dgs-element (the root type of all elements)

Deliberately placed in [the same file] as the class definition: the old version put property registration in one central file,
so every new type required editing that central file, and "type definition" and "property declaration" were hundreds of lines apart,
drifting with nobody noticing. With schema and class definition in the same file, changing one type touches one file.
================================================================================
]]
dgsRegisterProperties("dgs-element", {
    -- Identity properties: read-only. They reflect the instance's real state and cannot be written from outside.
    uid   = { type = "number",  readOnly = true },
    type  = { type = "string",  readOnly = true },
    valid = { type = "boolean", readOnly = true },

    -- visible is not written to dt.props — it is held by the element's own dt.visible,
    -- onSet only forwards (setVisible contains cache invalidation logic; bypassing it breaks dirty marking).
    visible = {
        type = "boolean",
        default = true,
        onSet = function(instance, value) instance:setVisible(value and true or false) end,
        onGet = function(instance) return instance.dt.visible end,
    },

    enabled = {
        type = "boolean", default = true,
        onSet = function(instance, value) instance:setEnabled(value) end,
        onGet = function(instance) return instance.dt.enabled end,
    },

    -- Helper objects intentionally not attached to the render tree (text segments / text renderers).
    -- internal = true: it is an internal convention and should not appear in public property enumeration.
    detached = { type = "boolean", default = false, internal = true },
})

--[[
================================================================================
DGS4 Plugin Runtime - the old plugin runtime
================================================================================

The old dgs plugin mechanism was split across two files in the new version, but the "global registry of plugin instances +
create/destroy notifications" layer was never connected:

  - dgsIsPluginType(typeName)  → property.lua (type descriptor plugin = true)
  - dgsGetPluginType(mixed)    → drawable.lua (dt.asPlugin, otherwise falls back to the type name)

This file stitches the two back together and restores the interface old third-party plugins rely on:

  dgsPluginTable[pluginType] = { instance, instance, ... }

Registration and cleanup both use [hooks] rather than event listeners:
  - plugin created → classlib's factory calls dgsRegisterPlugin before returning
  - plugin destroyed → dgsElement.destroy calls dgsUnregisterPlugin before destroying the MTA Element

Third parties can hook in two ways:
  1. read dgsPluginTable["dgs-circle"] directly to iterate plugin instances of that type;
  2. addEventHandler("onDgsPluginCreate", root, function(theResource) ... end)
     to listen for new plugins. Note MTA semantics: the handler's first argument is the extra argument (here the
     creator sourceResource), and the event source must be recovered via [global source] — it is the plugin's
     MTA Element, and dgsResolveInstance turns it back into an instance. Same in the old manager.lua.

Why not replicate the old "core listens to the events it fires itself": in the old manager.lua, onDgsPluginCreate
and onDgsDestroy were two separate pieces of logic chained through global events, so registry state easily drifted
when an event was missed. Here registration/cleanup are explicit hooks; events remain only as a [broadcast].
]]

dgsPluginTable = dgsPluginTable or {}

-- Called by the class library after constructing an element. Core elements (including internal child elements) all fire onDgsCreate, like
-- DGS3's onDGSElementCreate; plugin elements, like in DGS3, do not fire Create (they fire
-- onDgsPluginCreate instead). During compat creation they are queued in queue first, and compat/create.lua fires them together before the outer element
-- fires Create, so the order matches DGS3.
function dgsElementConstructed(instance)
    local dt = instance and instance.dt
    if not dt or instance.noLifeEvents or not isElement(dt.element) then return end
    if dt.asPlugin or (dgsIsPluginType and dgsIsPluginType(dt.type)) then return end
    local queue = gDGSCompatCreateQueue
    if queue then
        queue[#queue + 1] = instance
        return
    end
    triggerEvent("onDgsCreate", dt.element, sourceResource or resource)
end

-- Register a plugin instance in dgsPluginTable and broadcast onDgsPluginCreate.
-- Called by classlib's factory after construction; third parties can also call it manually.
function dgsRegisterPlugin(handle)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance or not instance.dt then return false end

    -- Defensive: only register true plugin types, avoiding putting core elements into the registry by mistake
    if dgsIsPluginType and not dgsIsPluginType(instance.dt.type) then
        return false
    end

    local pluginType = dgsGetPluginType(instance)
    if not pluginType then return false end

    local list = dgsPluginTable[pluginType]
    if not list then
        list = {}
        dgsPluginTable[pluginType] = list
    end
    if not table.find(list, instance) then
        table.insert(list, instance)
    end

    -- Every DGS element in the old version was setElementParent'ed to resourceRoot/parent, so events could
    -- propagate to resourceRoot. In the new version the MTA element is orphaned (drawing uses strict resolution and does not rely on
    -- the MTA hierarchy), and an event fired on an orphan does not propagate upward, so third parties listening on root/resourceRoot for
    -- onDgsPluginCreate would not receive it. Here plugin elements are attached flat to resourceRoot, restoring
    -- the old event propagation semantics (strict drawing with dgsResolveInstanceStrict does not walk up, so it is unaffected).
    if isElement(instance.dt.element) and resourceRoot then
        setElementParent(instance.dt.element, resourceRoot)
    end

    -- sourceResource is passed through as the extra argument, so listeners can see "who created it"
    dgsTriggerEvent("onDgsPluginCreate", instance, sourceResource)
    return true
end

-- Remove the plugin instance from dgsPluginTable.
-- Called by dgsElement.destroy before destruction; third parties can also call it manually.
function dgsUnregisterPlugin(handle)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance or not instance.dt then return false end

    local pluginType = dgsGetPluginType(instance)
    if pluginType and dgsPluginTable[pluginType] then
        local id = table.find(dgsPluginTable[pluginType], instance)
        if id then
            table.remove(dgsPluginTable[pluginType], id)
        end
    end
    return true
end

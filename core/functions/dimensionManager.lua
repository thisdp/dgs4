--[[
================================================================================
DGS4 dimension manager - coordinate calculation, dirty flag management
================================================================================

Responsibilities:
  1. Global dirty flag management: track elements that need updating
  2. Batch updates: run update() on all dirty elements
  3. GUI tree traversal: provide an efficient tree traversal interface
  4. Root element management: manage the top-level element list

Core flow:
  1. Element property changes → markDirty() → gDirtyList[element] = true
  2. Before rendering → dgsUpdateDirtyElements() → walk gDirtyList, call update()
  3. update() → compute absolute values in cache → prepare data for render()
]]

-- ==================== Root element management ====================

-- Root elements have three layers: bottom < center < top; within a layer, later ones cover earlier ones.
local layerOrder = { bottom = 1, center = 2, top = 3 }

-- Who is in the root table. Weak keys: they disappear automatically when no longer referenced.
-- The value is a position hint (may be stale); rootIndex verifies before use and falls back to a scan from the tail when wrong.
local inRoot = setmetatable({}, { __mode = "k" })
-- When destroying a batch of roots in order, do not move the whole array for each element. Set the head to false (keeping # stable),
-- and compact once when a dense array needs to be traversed. The order inside the live segment is unchanged.
local rootHead = 1

-- The root table is short, but deletes/lookups are for recently created elements; searching from the tail usually hits on the first try.
local function rootIndex(element)
    local hint = inRoot[element]
    if type(hint) == "number" and gRenderRoots[hint] == element then return hint end
    for i = #gRenderRoots, rootHead, -1 do
        if gRenderRoots[i] == element then return i end
    end
end

-- Where this element should be inserted: at the front (atBack) or back of its layer.
-- When appending to the end of a layer search from the tail backwards; when placing at the layer bottom search from the front, skipping lower layers.
local function layerSlot(layer, atBack)
    local order = layerOrder[layer or "center"] or 2
    if not atBack then
        for i = #gRenderRoots, rootHead, -1 do
            local other = layerOrder[gRenderRoots[i].dt.layer or "center"] or 2
            if other <= order then return i + 1 end
        end
        return rootHead
    end
    for i = rootHead, #gRenderRoots do
        local other = layerOrder[gRenderRoots[i].dt.layer or "center"] or 2
        if other >= order then return i end
    end
    return #gRenderRoots + 1
end

function dgsAddRootElement(element)
    if not element or not element:isValid() then return false end
    if element.parent then return false end
    if inRoot[element] then return true end
    local slot = layerSlot(element.dt.layer)
    table.insert(gRenderRoots, slot, element)
    inRoot[element] = slot
    gTreeChanged = true
    return true
end

function dgsRemoveRootElement(element)
    if not element or not inRoot[element] then return false end
    local i = rootIndex(element)
    if not i then inRoot[element] = nil return false end
    inRoot[element] = nil
    if i == rootHead then
        if i == #gRenderRoots then
            for j = 1, i do gRenderRoots[j] = nil end
            rootHead = 1
        else
            gRenderRoots[i], rootHead = false, i + 1
        end
    else
        table.remove(gRenderRoots, i)
        local shifted = gRenderRoots[i]
        if shifted then inRoot[shifted] = i end
    end
    gTreeChanged = true
    return true
end

-- Change the root element's layer
function dgsSetElementLayer(element, layer)
    if not layerOrder[layer] then return false end
    element.dt.layer = layer
    if not element.parent and dgsRemoveRootElement(element) then dgsAddRootElement(element) end
    return true
end

-- Move to the front / back of sibling elements. toBack puts it at the very bottom.
local function reorder(element, toBack)
    local list
    if element.parent then
        list = element.parent.children
        local i = table.find(list, element)
        if not i or not toBack and i == #list then return end
        table.remove(list, i)
        table.insert(list, toBack and 1 or #list + 1, element)
    elseif inRoot[element] then
        local i = rootIndex(element)
        if i then
            table.remove(gRenderRoots, i)
            local shifted = gRenderRoots[i]
            if shifted then inRoot[shifted] = i end
            local slot = layerSlot(element.dt.layer, toBack)
            table.insert(gRenderRoots, slot, element)
            inRoot[element] = slot
        else
            inRoot[element] = nil
        end
    end
    gTreeChanged = true
end

-- Put the root element at position index within its layer (1 is the bottom of the layer).
-- Used by compat's dgsSetCurrentLayerIndex; do not modify gRenderRoots directly.
function dgsSetRootLayerIndex(element, index)
    if not inRoot[element] then return false end
    local i = rootIndex(element)
    if not i then inRoot[element] = nil return false end
    local layer = element.dt.layer or "center"
    table.remove(gRenderRoots, i)
    local shifted = gRenderRoots[i]
    if shifted then inRoot[shifted] = i end
    local first, count = 0, 0
    for j = rootHead, #gRenderRoots do
        if (gRenderRoots[j].dt.layer or "center") == layer then
            if first == 0 then first = j end
            count = count + 1
        end
    end
    if first == 0 then first = layerSlot(layer, true) end      -- Nobody else in this layer
    local slot = first + math.clamp(index, 1, count + 1) - 1
    table.insert(gRenderRoots, slot, element)
    inRoot[element] = slot
    gTreeChanged = true
    return true
end

-- Raise to the front, by default together with all its ancestors (clicking a button in a window must also raise the window).
-- Elements with dt.changeOrder == false keep their original order.
function dgsRaiseElement(element, dontMoveParent)
    while element do
        if element.dt.changeOrder ~= false then reorder(element) end
        if dontMoveParent then return end
        element = element.parent
    end
end

function dgsLowerElement(element) reorder(element, true) end

function dgsGetRootElements()
    if rootHead > 1 then
        local roots, offset = gRenderRoots, rootHead - 1
        local n = #roots
        for i = rootHead, n do
            local element = roots[i]
            roots[i - offset], inRoot[element] = element, i - offset
        end
        for i = n - offset + 1, n do roots[i] = nil end
        rootHead = 1
    end
    return gRenderRoots
end

-- ==================== Dirty flag batching ====================

-- Mark an element dirty (called by dgsElement:markDirty())
function dgsMarkElementAsDirty(element)
    if element and element:isValid() then
        gDirtyList[element] = true
        element.dt.isDirty = true
    end
end

-- Handle those closer to the root first: updating a parent updates affected children along the way; the reverse would compute twice.
-- Several tables are reused so a static UI produces no garbage per frame.
local spare, levels = {}, {}
local updating = false          -- Currently laying out

-- Events discovered during layout that must be triggered are queued here first (6 slots each), then triggered after layout
local events, eventCount, spareEvents, firing = {}, 0, {}, false

function dgsQueueLayoutEvent(name, element, a, b, c, d)
    local n = eventCount
    events[n + 1], events[n + 2], events[n + 3], events[n + 4], events[n + 5], events[n + 6] = name, element, a, b, c, d
    eventCount = n + 6
end

-- New events caused by handlers are left to the next frame: two elements changing each other's size will not loop forever
local function fireLayoutEvents()
    local list, count = events, eventCount
    events, eventCount, spareEvents = spareEvents, 0, list
    firing = true
    for i = 1, count, 6 do
        local element = list[i + 1]
        if element.dt.valid then
            local ok, problem = pcall(dgsTriggerEvent, list[i], element, list[i + 2], list[i + 3], list[i + 4], list[i + 5])
            if not ok then outputDebugString("[DGS4] " .. tostring(list[i]) .. " 出错: " .. tostring(problem), 2) end
        end
        list[i + 1] = false         -- Do not keep elements that were deleted
    end
    firing = false
end

-- Elements can become dirty again during layout (scroll panes move scrollbars after measuring content), so loop several times until none remain
function dgsUpdateDirtyElements()
    if gStyleHook and not updating then dgsApplyStyleSheets() end
    for _ = 1, 5 do
        if next(gDirtyList) == nil then break end
        dgsUpdateDirtyPass()
    end
    if eventCount > 0 and not firing and not updating then fireLayoutEvents() end
end

function dgsUpdateDirtyPass()
    local outer = updating          -- Reading positions during layout can re-enter here
    updating = true
    -- update may markDirty again; leave those for the next frame
    local list = gDirtyList
    gDirtyList = spare
    spare = list

    local deepest = 0
    for element in pairs(list) do
        list[element] = nil
        if element.dt.valid then
            local depth, parent = 1, element.parent
            while parent do depth, parent = depth + 1, parent.parent end
            local level = levels[depth]
            if not level then level = { n = 0 }; levels[depth] = level end
            level.n = level.n + 1
            level[level.n] = element
            if depth > deepest then deepest = depth end
        end
    end
    for depth = 1, deepest do
        local level = levels[depth]
        if level then
            for i = 1, level.n do
                local element = level[i]
                level[i] = false
                if element.dt.valid and element.dt.isDirty then
                    local ok, problem = pcall(element.update, element)      -- One failure must not stop later elements from being laid out
                    if not ok then
                        element.dt.isDirty = false
                        outputDebugString("[DGS4] " .. tostring(element.dt.type) .. " 排版出错: " .. tostring(problem), 2)
                    end
                    gRenderStats.elementsUpdated = gRenderStats.elementsUpdated + 1
                end
            end
            level.n = 0
        end
    end
    updating = outer
end

function dgsGetDirtyList()
    return gDirtyList
end

-- ==================== Which resource an element belongs to ====================

-- Resource -> elements it created. Destroyed together when the resource stops, otherwise the UI would stay on screen.
local owned = {}

function dgsBindToResource(element, res)
    element.dt.ownerResource = res
    element.dt.createdAt = gTracedLine          -- Only present during debugging
    if not res or res == resource then return end
    local list = owned[res]
    if not list then list = {}; owned[res] = list end
    list[element] = true
end

-- When an element is destroyed, clear references to it held elsewhere
function dgsForgetElement(element)
    local list = owned[element.dt.ownerResource]
    if list then list[element] = nil end
    if element.dt._translang then dgsDetachFromTranslation(element) end
    gLiveElements[element] = nil
    gPaintList[element] = nil
    gDirtyList[element] = nil
    gTreeChanged = true
    local state = gElementState
    if state.hovered == element then state.hovered = nil end
    if state.lastHovered == element then state.lastHovered = nil end
    if state.focused == element then state.focused = nil; if dgsReleaseTextInput then dgsReleaseTextInput(element) end end
    if state.scrollable == element then state.scrollable = nil end
    for button, candidate in pairs(state.clickCandidates) do
        if candidate == element then state.clickCandidates[button] = nil end
    end
end

addEventHandler("onClientResourceStop", root, function(res)
    local list = owned[res]
    if not list or res == resource then return end
    owned[res] = nil
    for element in pairs(list) do
        if element.dt.valid then element:destroy() end
    end
end)

-- When destroyElement(element) is called directly from outside, it must also go through the normal destroy flow
addEventHandler("onClientElementDestroy", root, function()
    local element = gElementsByMTAElement[source]
    if element and element.dt.valid then
        -- MTA is already destroying this handle. Still clean up in the original DGS order and fire onDgsDestroy,
        -- but do not re-enter the same destroyElement inside a native event handler.
        element.dt.nativeDestroying = true
        element:destroy()
    end
end)

-- ==================== Tree traversal utilities ====================

-- Depth-first traversal: from root to leaf
function dgsTraverseTree(callback, filterFn, root)
    root = root or nil
    
    local function traverse(element, depth)
        depth = depth or 0
        
        if filterFn and not filterFn(element, depth) then
            return
        end
        
        if callback(element, depth) == false then
            return  -- Return false to stop traversal
        end
        
        if element.children then
            for _, child in ipairs(element.children) do
                traverse(child, depth + 1)
            end
        end
    end
    
    if root then
        traverse(root)
    else
        -- Start from all root elements
        for _, rootElement in ipairs(dgsGetRootElements()) do
            traverse(rootElement)
        end
    end
end

-- Get all ancestors of an element
function dgsGetAncestors(element)
    local ancestors = {}
    local current = element.parent
    
    while current do
        table.insert(ancestors, 1, current)
        current = current.parent
    end
    
    return ancestors
end

-- Check whether element A is an ancestor of element B
function dgsIsAncestor(ancestor, element)
    local current = element.parent
    
    while current do
        if current == ancestor then
            return true
        end
        current = current.parent
    end
    
    return false
end

-- Get an element's index among siblings
function dgsGetChildIndex(element)
    if not element.parent or not element.parent.children then
        return nil
    end
    
    for i, child in ipairs(element.parent.children) do
        if child == element then
            return i
        end
    end
    
    return nil
end

-- ==================== Orphan element detection ====================

-- Orphan elements: neither in gRenderRoots nor a child of any element.
--
-- These are the hardest kind of failure to find: not rendered, not hit-tested, no error at all,
-- looking from outside like "this control was not created".
--
-- The source is specific: when a constructor is written as
--     if parent then self:setParent(parent) end
-- the parent = nil was supposed to mean "root element", but actually disconnected the element completely.
-- (17 element files had this pattern fixed this round.)
--
-- Make it a "number you can check anytime" instead of an "invisible hole" —
-- it is written in the debug layer (/debugdgs); anything other than 0 means some element was not attached to the tree after creation.
function dgsGetOrphanElements()
    local orphans = {}
    for _, element in pairs(gElements) do
        -- dt.detached = true marks helper objects "intentionally not in the tree" (text segments, text renderers);
        -- they do not count as orphans, otherwise the real orphans would be drowned in noise.
        if element and element.dt and element.dt.valid
           and not element.parent and not element.dt.detached then
            local isRoot = false
            for i = rootHead, #gRenderRoots do
                if gRenderRoots[i] == element then
                    isRoot = true
                    break
                end
            end
            if not isRoot then
                orphans[#orphans + 1] = element
            end
        end
    end
    return orphans
end

-- ==================== Debug utilities ====================

function dgsPrintElementTree(root, maxDepth)
    maxDepth = maxDepth or 10

    local function printTree(element, depth)
        if depth > maxDepth then return end

        -- The type and id live in dt (dt.type / dt.uid).
        -- The gType / gUID macros used by old code were never defined and would immediately cause "table index is nil".
        local dt = element.dt
        if not dt then return end

        local indent = string.rep("  ", depth)
        local visible = dt.visible and "V" or "I"
        local dirty = dt.isDirty and "D" or "-"
        local text = ""

        if dt.text then
            if type(dt.text) == "string" then
                text = dt.text:sub(1, 20)
            else
                text = "[富文本]"
            end
        end

        local cache = dt.cache
        local cacheInfo = "(no cache)"
        if cache and cache.position and cache.size then
            cacheInfo = string.format("%.0f,%.0f (%.0f,%.0f)",
                cache.position.x or 0, cache.position.y or 0,
                cache.size.w or 0, cache.size.h or 0)
        end

        outputChatBox(string.format("%s[%s] \"%s\" #%s %s %s",
            indent, tostring(dt.type), text, tostring(dt.uid),
            visible .. dirty, cacheInfo))

        if element.children then
            for _, child in ipairs(element.children) do
                printTree(child, depth + 1)
            end
        end
    end

    if root then
        printTree(root, 0)
    else
        outputChatBox("=== DGS4 Element Tree ===")
        for _, rootElement in ipairs(dgsGetRootElements()) do
            printTree(rootElement, 0)
        end
        outputChatBox("=== End ===")
    end
end

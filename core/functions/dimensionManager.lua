--[[
================================================================================
DGS4 维度管理器 - 坐标计算、脏标记管理
================================================================================

职责：
  1. 全局脏标记管理：追踪需要更新的元素
  2. 批量更新：执行所有脏元素的 update() 方法
  3. GUI树遍历：提供高效的树遍历接口
  4. 根元素管理：管理顶级元素列表

核心流程：
  1. 元素属性改变 → markDirty() → gDirtyList[element] = true
  2. 渲染前 → dgsUpdateDirtyElements() → 遍历 gDirtyList，调用 update()
  3. update() → 计算 cache 中的绝对值 → 为 render() 准备数据
]]

-- ==================== 根元素管理 ====================

-- 根元素分三层：bottom < center < top，同一层里后面的盖住前面的。
local layerOrder = { bottom = 1, center = 2, top = 3 }

-- 谁在根表里。弱键：元素不再被引用时自动消失。
-- 值是一个位置提示（可能过期），rootIndex 用前会核对，不准则回到从尾扫描。
local inRoot = setmetatable({}, { __mode = "k" })
-- 按顺序销毁一批根时，不为每个元素搬一遍整个数组。头部置 false（保持 # 稳定），
-- 到需要遍历稠密数组时再搬一次。live 段内部仍是原顺序。
local rootHead = 1

-- 根表不长，但删/查的都是最近创建的元素，从表尾找通常第一次就中。
local function rootIndex(element)
    local hint = inRoot[element]
    if type(hint) == "number" and gRenderRoots[hint] == element then return hint end
    for i = #gRenderRoots, rootHead, -1 do
        if gRenderRoots[i] == element then return i end
    end
end

-- 这个元素该插在哪儿：它所在层的最前面（atBack）或最后面。
-- 追加到本层末尾时从表尾往前找；放到层底时从前往后找，跳过更低的层。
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

-- 改变根元素所在的层
function dgsSetElementLayer(element, layer)
    if not layerOrder[layer] then return false end
    element.dt.layer = layer
    if not element.parent and dgsRemoveRootElement(element) then dgsAddRootElement(element) end
    return true
end

-- 移到同级元素的最前面 / 最后面。toBack 时放到最底下。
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

-- 把根元素放到它所在层里的第 index 个位置（1 是本层最底下）。
-- compat 的 dgsSetCurrentLayerIndex 用这个，别直接改 gRenderRoots。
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
    if first == 0 then first = layerSlot(layer, true) end      -- 这一层没有别人
    local slot = first + math.clamp(index, 1, count + 1) - 1
    table.insert(gRenderRoots, slot, element)
    inRoot[element] = slot
    gTreeChanged = true
    return true
end

-- 提到最前面，默认连同它的所有上级一起（点击一个窗口里的按钮，窗口也要到最前面）。
-- dt.changeOrder == false 的元素保持原来的顺序。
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

-- ==================== 脏标记批处理 ====================

-- 标记元素为脏（供 dgsElement:markDirty() 调用）
function dgsMarkElementAsDirty(element)
    if element and element:isValid() then
        gDirtyList[element] = true
        element.dt.isDirty = true
    end
end

-- 先处理靠近根的：父元素更新时会顺带更新受影响的子元素，反过来就要算两遍。
-- 几张表反复使用，静止的界面每帧不产生垃圾。
local spare, levels = {}, {}
local updating = false          -- 正在排版

-- 排版时发现要触发的事件先放这里（每个占 6 格），排完再触发
local events, eventCount, spareEvents, firing = {}, 0, {}, false

function dgsQueueLayoutEvent(name, element, a, b, c, d)
    local n = eventCount
    events[n + 1], events[n + 2], events[n + 3], events[n + 4], events[n + 5], events[n + 6] = name, element, a, b, c, d
    eventCount = n + 6
end

-- 处理函数里引起的新事件留到下一帧：两个元素互相改大小时不会没完没了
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
        list[i + 1] = false         -- 不留着已经删掉的元素
    end
    firing = false
end

-- 布局过程中又会有元素变脏（滚动面板量完内容后要挪滚动条），所以多跑几遍，直到没有为止
function dgsUpdateDirtyElements()
    for _ = 1, 5 do
        if next(gDirtyList) == nil then break end
        dgsUpdateDirtyPass()
    end
    if eventCount > 0 and not firing and not updating then fireLayoutEvents() end
end

function dgsUpdateDirtyPass()
    local outer = updating          -- 排版时读位置会再进来一次
    updating = true
    -- update 过程中可能再次 markDirty，那些留到下一帧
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
                    local ok, problem = pcall(element.update, element)      -- 一个出错不能连累后面的都不排版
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

-- ==================== 元素归哪个资源 ====================

-- 资源 -> 它创建的元素。资源停止时一起销毁，不然界面会一直留在屏幕上。
local owned = {}

function dgsBindToResource(element, res)
    element.dt.ownerResource = res
    element.dt.createdAt = gTracedLine          -- 只有调试时才有
    if not res or res == resource then return end
    local list = owned[res]
    if not list then list = {}; owned[res] = list end
    list[element] = true
end

-- 元素销毁时，把各处还记着它的引用清掉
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

-- 外面直接 destroyElement(元素) 时，也要走正常的销毁流程
addEventHandler("onClientElementDestroy", root, function()
    local element = gElementsByMTAElement[source]
    if element and element.dt.valid then
        -- MTA 已经在销毁这个句柄。仍按 DGS 原有顺序清理并发 onDgsDestroy，
        -- 但不要在原生事件的处理函数里重进同一个 destroyElement。
        element.dt.nativeDestroying = true
        element:destroy()
    end
end)

-- ==================== 树遍历工具 ====================

-- 深度优先遍历：从根到叶
function dgsTraverseTree(callback, filterFn, root)
    root = root or nil
    
    local function traverse(element, depth)
        depth = depth or 0
        
        if filterFn and not filterFn(element, depth) then
            return
        end
        
        if callback(element, depth) == false then
            return  -- 返回 false 可中断遍历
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
        -- 从所有根元素开始
        for _, rootElement in ipairs(dgsGetRootElements()) do
            traverse(rootElement)
        end
    end
end

-- 获取元素的所有祖先
function dgsGetAncestors(element)
    local ancestors = {}
    local current = element.parent
    
    while current do
        table.insert(ancestors, 1, current)
        current = current.parent
    end
    
    return ancestors
end

-- 检查元素A是否是元素B的祖先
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

-- 获取元素在兄弟中的索引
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

-- ==================== 孤儿元素检测 ====================

-- 孤儿元素：既不在 gRenderRoots 里，也不是任何元素的子元素。
--
-- 这类元素是最难发现的一种故障：不渲染、不参与命中测试、不报任何错，
-- 从外部看就像"这个控件没被创建"。
--
-- 它的来源很具体：构造函数写成
--     if parent then self:setParent(parent) end
-- 时，parent = nil 本该表示"根元素"，实际却让元素彻底脱网。
-- （本轮在 17 个元素文件里修掉了这个写法。）
--
-- 把它变成"随时可查的数字"，而不是"看不见的洞" ——
-- 调试层（/debugdgs）里会写出来，不是 0 就说明有元素创建后没接进树。
function dgsGetOrphanElements()
    local orphans = {}
    for _, element in pairs(gElements) do
        -- dt.detached = true 的是"故意不入树"的辅助对象（文本分段、文本渲染器），
        -- 不计入孤儿，否则真正的孤儿会被淹没在噪声里。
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

-- ==================== 调试工具 ====================

function dgsPrintElementTree(root, maxDepth)
    maxDepth = maxDepth or 10

    local function printTree(element, depth)
        if depth > maxDepth then return end

        -- 类型和编号存在 dt 里（dt.type / dt.uid）。
        -- 旧代码用的 gType / gUID 宏从未定义，会直接 "table index is nil"。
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

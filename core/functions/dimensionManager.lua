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

function dgsAddRootElement(element)
    if not element or not element:isValid() then return false end
    if element.parent then return false end
    
    -- 检查是否已存在
    for _, root in ipairs(gRenderRoots) do
        if root == element then return true end
    end
    
    table.insert(gRenderRoots, element)
    return true
end

function dgsRemoveRootElement(element)
    if not element then return false end
    
    for i = #gRenderRoots, 1, -1 do
        if gRenderRoots[i] == element then
            table.remove(gRenderRoots, i)
            return true
        end
    end
    
    return false
end

function dgsGetRootElements()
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

function dgsUpdateDirtyElements()
    -- 先收集当前脏元素，再清空列表
    -- （update 过程中可能产生新的 markDirty 调用，需要新的 gDirtyList）
    local toUpdate = {}
    for element in pairs(gDirtyList) do
        toUpdate[#toUpdate + 1] = element
    end
    gDirtyList = {}

    -- 批量 update（跳过已被父级 update 递归处理过的子元素）
    for _, element in ipairs(toUpdate) do
        if element and element:isValid() and element.dt.isDirty then
            element:update()
            gRenderStats.elementsUpdated = gRenderStats.elementsUpdated + 1
        end
    end
end

function dgsGetDirtyList()
    return gDirtyList
end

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
        for _, rootElement in ipairs(gRenderRoots) do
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

-- ==================== 性能统计 ====================
-- 注意：dgsResetRenderStats / dgsPrintRenderStats 定义在 main.lua（渲染循环所在处），
-- 此处不再重复定义，否则后加载的会覆盖先加载的。

function dgsGetRenderStats()
    return gRenderStats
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
-- 只要 /dgsdebugstats 的 Orphans 一栏非 0，就说明有元素创建后没接进树。
function dgsGetOrphanElements()
    local orphans = {}
    for _, element in pairs(gElements) do
        -- dt.detached = true 的是"故意不入树"的辅助对象（文本分段、文本渲染器），
        -- 不计入孤儿，否则真正的孤儿会被淹没在噪声里。
        if element and element.dt and element.dt.valid
           and not element.parent and not element.dt.detached then
            local isRoot = false
            for i = 1, #gRenderRoots do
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
                text = "[TextRenderer]"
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
        for _, rootElement in ipairs(gRenderRoots) do
            printTree(rootElement, 0)
        end
        outputChatBox("=== End ===")
    end
end

--[[
================================================================================
DGS4 主程序 - 核心事件循环
================================================================================

这是 DGS4 的主程序入口，负责每帧的流程。

绘制见 core/functions/renderer.lua，输入见 core/functions/input.lua。
]]

-- 调试层打开时是一个函数（core/functions/debug.lua），每帧画完以后调用：更新、绘制各用了多少毫秒
gAfterRender = nil

-- ==================== 每帧 ====================

-- 顺序有讲究：
--   输入 → 动画 → 布局 → 扁平绘制表 → 绘制（记录指令）→ 回放
function dgsRender()
    local startedAt = getTickCount()
    for i = 1, #gBeforeRender do gBeforeRender[i]() end
    gRenderStats.frameCount = gRenderStats.frameCount + 1
    gRenderStats.elementsUpdated, gRenderStats.elementsPainted = 0, 0
    dgsUpdateInput()
    if dgsUpdateFullEnterLeave then dgsUpdateFullEnterLeave() end
    local now = getTickCount()
    dgsStepAnimations(now)

    -- 还没变完的元素（光标闪烁、颜色过渡）这一帧再画一次
    if next(gLiveElements) ~= nil then
        local live = gLiveElements
        gLiveElements = {}
        for element in pairs(live) do
            if element.dt.valid then
                if not element.onFrame then element:markPaint()
                elseif element.dt.cache.exactW or not element.markPaint then element:onFrame(now)
                else gLiveElements[element] = true end          -- 刚创建，还没排过版，下一帧再说
            end
        end
    end

    dgsUpdateDirtyElements()
    if gTreeChanged or gLayoutChanged then
        gHoverStale = true              -- 下一帧重新找鼠标下的元素
        for i = 1, #gCanvases do gCanvases[i].stale = true end
    end
    if gTreeChanged or gLayoutChanged and gClipInUse then dgsBuildFlatList() end
    dgsPrepareCanvases()
    gLayoutChanged = false
    dgsPaint()
    dgsRefreshCanvases()
    if dgsDraw3D then dgsDraw3D() end   -- 有过 3D 元素才会加载那部分代码
    local replayAt = getTickCount()
    dgsReplay()
    dgsDrawDragPreview()
    if dgsDrawCustomCursor then dgsDrawCustomCursor() end
    dgsTriggerEvent("onDgsRender", resourceRoot)
    if gAfterRender then gAfterRender(replayAt - startedAt, getTickCount() - replayAt) end
end

local function setDebugMode(_, mode)
    mode = dgsSetDebugMode(mode)
    outputChatBox("[DGS 4]Debug Mode " .. (not mode and "#FF0000Disabled" or mode == "1" and "#00FF00Enabled" or "#00FF00Enabled ( Mode " .. mode .. " )"), 255, 255, 255, true)
end
addCommandHandler("debugdgs", setDebugMode)
addCommandHandler("debugdgs4", setDebugMode)

-- 绑定渲染事件（每帧调用）。优先级可以用 dgsSetRenderSetting("renderPriority", …) 改。
function dgsSetRenderPriority(priority)
    removeEventHandler("onClientRender", root, dgsRender)
    if addEventHandler("onClientRender", root, dgsRender, false, priority) then return true end
    addEventHandler("onClientRender", root, dgsRender, false, "normal")
    return false
end

addEventHandler("onClientRender", root, dgsRender, false, "normal")

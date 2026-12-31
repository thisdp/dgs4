--[[
================================================================================
DGS4 main - core event loop
================================================================================

This is the DGS4 main entry point; it drives the per-frame work.

Drawing: see core/functions/renderer.lua. Input: see core/functions/input.lua.
]]

-- When the debug layer is on this is a function (core/functions/debug.lua) called after each frame's drawing: how many milliseconds update and draw each took
gAfterRender = nil

-- ==================== Each frame ====================

-- Order matters:
--   input → animation → layout → flat draw list → paint (record commands) → replay
function dgsRender()
    local startedAt = getTickCount()
    for i = 1, #gBeforeRender do gBeforeRender[i]() end
    gRenderStats.frameCount = gRenderStats.frameCount + 1
    gRenderStats.elementsUpdated, gRenderStats.elementsPainted = 0, 0
    dgsUpdateInput()
    if dgsUpdateFullEnterLeave then dgsUpdateFullEnterLeave() end
    local now = getTickCount()
    dgsStepAnimations(now)

    -- Elements that have not settled yet (cursor blink, color transition) are painted once more this frame
    if next(gLiveElements) ~= nil then
        local live = gLiveElements
        gLiveElements = {}
        for element in pairs(live) do
            if element.dt.valid then
                if not element.onFrame then element:markPaint()
                elseif element.dt.cache.exactW or not element.markPaint then element:onFrame(now)
                else gLiveElements[element] = true end          -- Just created, not laid out yet; handle it next frame
            end
        end
    end

    dgsUpdateDirtyElements()
    if gTreeChanged or gLayoutChanged then
        gHoverStale = true              -- Re-find the element under the mouse next frame
        for i = 1, #gCanvases do gCanvases[i].stale = true end
    end
    if gTreeChanged or gLayoutChanged and gClipInUse then dgsBuildFlatList() end
    dgsPrepareCanvases()
    gLayoutChanged = false
    dgsPaint()
    dgsRefreshCanvases()
    if dgsDraw3D then dgsDraw3D() end   -- That part of the code is only loaded once a 3D element has existed
    local replayAt = getTickCount()
    dgsReplay()
    dgsDrawDragPreview()
    if dgsDrawCustomCursor then dgsDrawCustomCursor() end
    dgsTriggerEvent("onDgsRender", resourceRoot)
    if gAfterRender then gAfterRender(replayAt - startedAt, getTickCount() - replayAt) end
end

local function setDebugMode(mode)
    mode = dgsSetDebugMode(mode)
    outputChatBox("[DGS 4]Debug Mode " .. (not mode and "#FF0000Disabled" or mode == "1" and "#00FF00Enabled" or "#00FF00Enabled ( Mode " .. mode .. " )"), 255, 255, 255, true)
end
-- Not directly in the command: MTA ends the game when loadstring is called there (multitheftauto/mtasa-blue#5642)
local function debugCommand(_, mode) setTimer(setDebugMode, 10, 1, mode) end
addCommandHandler("debugdgs", debugCommand)
addCommandHandler("debugdgs4", debugCommand)

-- Bind the render event (called every frame). Priority can be changed with dgsSetRenderSetting("renderPriority", …).
function dgsSetRenderPriority(priority)
    removeEventHandler("onClientRender", root, dgsRender)
    if addEventHandler("onClientRender", root, dgsRender, false, priority) then return true end
    addEventHandler("onClientRender", root, dgsRender, false, "normal")
    return false
end

addEventHandler("onClientRender", root, dgsRender, false, "normal")

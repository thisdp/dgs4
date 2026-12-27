--[[
================================================================================
DGS4 主程序 - 核心事件循环
================================================================================

这是 DGS4 的主程序入口，负责：
  1. 初始化核心系统
  2. 绑定渲染事件（onClientRender）
  3. 绑定事件处理（onClientCursorMove, onClientClick等）
  4. 维持三位一体的系统：渲染、更新、事件处理

核心流程：
  1. onClientRender → dgsUpdateDirtyElements() → dgsRender()
  2. Mouse/Keyboard 事件 → dgsProcessEvents() → 调用元素事件处理器
]]

-- ==================== 初始化 ====================

function initDGS4()
    -- 已由 utils.lua 初始化: gRenderRoots, gDirtyList, gHoveredElement等
    --outputDebugString("[DGS4] System initialized", 3)
end

-- ==================== 渲染统计函数 ====================
-- gRenderStats 的表本身定义在 utils/utils.lua（唯一定义处），这里只操作它。

function dgsResetRenderStats()
    local stats = gRenderStats
    stats.frameCount = stats.frameCount + 1
    stats.elementsRendered = 0
    stats.elementsUpdated = 0
    stats.lastFrameTime = getTickCount()
end

-- 调试命令的输出必须【看得见】。以前这里用 outputDebugString(...,3)，
-- 而 level 3 在任何日志里都不出现 —— 一个专供排查问题的命令却什么都不显示。
function dgsPrintRenderStats()
    local stats = gRenderStats
    -- Orphans 非 0 就是 bug：说明有元素创建后没接进渲染树（见 dgsGetOrphanElements）。
    local orphans = dgsGetOrphanElements()
    outputChatBox(string.format("[DGS4] Frame %d - Rendered: %d, Updated: %d, Roots: %d, Orphans: %d",
        stats.frameCount,
        stats.elementsRendered,
        stats.elementsUpdated,
        #gRenderRoots,
        #orphans))
    for i = 1, #orphans do
        local o = orphans[i]
        outputChatBox(string.format("  [orphan] %s #%s", tostring(o.dt.type), tostring(o.dt.uid)))
    end
end

-- ==================== 核心渲染循环 ====================

-- 主渲染函数：在 onClientRender 中调用
function dgsRender()
    dgsResetRenderStats()
    
    -- Step 1: 更新所有脏元素的缓存数据
    dgsUpdateDirtyElements()
    
    -- Step 2: 从根元素开始，深度优先渲染
    for _, rootElement in ipairs(gRenderRoots) do
        dgsRenderElement(rootElement)
    end
    
    if gDGSDebug then
        dgsPrintRenderStats()
    end
end

-- 递归渲染元素及其子元素
function dgsRenderElement(element)
    if not element or not element:isValid() then
        return
    end

    -- 不渲染不可见的元素
    if not element.dt.cache.visible then
        return
    end

    -- box-shadow 先画：CSS 里阴影在元素背景之下、父级之上。
    -- 阴影自己带 RT 缓存（模糊只在重建时算一次），这里只负责调用。
    if element.dt.boxShadow and dgsElementShadow then
        local c = element.dt.cache
        if c.position and c.size and c.size.w > 0 and c.size.h > 0 then
            dgsElementShadow.draw(element, c.position.x, c.position.y, c.size.w, c.size.h)
        end
    end

    -- 消费 customRenderers（dgsElement 声明的渲染注入点，见 core/elements/dgsElement.lua）。
    --   preRender  → 主渲染前（如 labelBlurEffect 先画模糊底）
    --   render     → 替代默认主渲染
    --   postRender → 主渲染后
    -- 回调签名 (x, y, w, h, element)，与 dgsCustomRenderer 的 renderFunc 一致。
    -- 只有设置了任一回调才走 pcall 分支，普通元素仍直接 element:render()。
    local cr = element.customRenderers
    local hasCustom = cr and (cr.preRender or cr.render or cr.postRender)

    if hasCustom then
        local c = element.dt.cache
        local x = c.position and c.position.x
        local y = c.position and c.position.y
        local w = c.size and c.size.w
        local h = c.size and c.size.h

        local ok, err
        if cr.preRender then
            ok, err = pcall(cr.preRender, x, y, w, h, element)
            if not ok then outputDebugString("DGS4 preRender error: " .. tostring(err), 2) end
        end
        if cr.render then
            ok, err = pcall(cr.render, x, y, w, h, element)
            if not ok then outputDebugString("DGS4 render error: " .. tostring(err), 2) end
        elseif element.render then
            element:render()
        end
        if cr.postRender then
            ok, err = pcall(cr.postRender, x, y, w, h, element)
            if not ok then outputDebugString("DGS4 postRender error: " .. tostring(err), 2) end
        end
    elseif element.render then
        element:render()
    end

    -- 递归渲染子元素
    if element.children then
        for _, child in ipairs(element.children) do
            dgsRenderElement(child)
        end
    end
end

-- ==================== 事件处理系统 ====================

-- 鼠标移动事件（MTA 签名: relX, relY, absX, absY）
function onClientCursorMoveHandler(relX, relY, absX, absY)
    gInputState.lastMousePos.x = gInputState.mousePos.x
    gInputState.lastMousePos.y = gInputState.mousePos.y
    
    gInputState.mousePos.x = absX
    gInputState.mousePos.y = absY
    
    -- 查找当前鼠标下的元素
    dgsUpdateHoveredElement(absX, absY)
end


-- 更新鼠标悬停元素
function dgsUpdateHoveredElement(x, y)
    local newHovered = nil

    -- 逆序遍历根元素：gRenderRoots 按渲染顺序排列，越靠后越在上层。
    -- 正序遍历会命中底部窗口，导致重叠时点错窗口。
    for i = #gRenderRoots, 1, -1 do
        local hit = dgsHitTest(gRenderRoots[i], x, y)
        if hit then
            newHovered = hit
            break  -- 最上层根元素的最深命中元素
        end
    end

    -- 处理鼠标进入/离开事件
    if newHovered ~= gElementState.hovered then
        if gElementState.hovered then
            gElementState.hovered:triggerEvent("onDgsMouseLeave")
        end

        gElementState.hovered = newHovered

        if gElementState.hovered then
            gElementState.hovered:triggerEvent("onDgsMouseEnter")
        end
    end

    -- 鼠标移动事件：悬停元素持续收到 onDgsMouseMove（本地坐标）
    if gElementState.hovered then
        local hx, hy = gElementState.hovered:screenToLocal(x, y)
        gElementState.hovered:triggerEvent("onDgsMouseMove", hx, hy, x, y)
    end
end

-- Hit测试：找到此分支中最顶层（最深、最靠后）的命中元素
function dgsHitTest(element, x, y)
    if not element or not element:isValid() or not element:isVisible() then
        return nil
    end
    
    -- 先检查子元素（逆序，后添加的元素在前）
    if element.children then
        for i = #element.children, 1, -1 do
            local childHit = dgsHitTest(element.children[i], x, y)
            if childHit then
                return childHit
            end
        end
    end
    
    -- 然后检查元素自身
    if element:isHit(x, y) then
        return element
    end
    
    return nil
end

-- 取元素的实际绘制区域：文本优先用 renderer 的 renderX/Y/W/H（render 时缓存），否则用布局缓存
function dgsDebugGetBounds(el)
    local dt = el.dt
    local tr = dt and (dt.textRenderer or dt._tr)
    if tr and tr.renderX then
        return tr.renderX, tr.renderY, tr.renderW, tr.renderH
    end
    local ax, ay = el:getAbsPosition()
    local aw, ah = el:getAbsSize()
    return ax, ay, aw, ah
end

-- 返回屏幕坐标下最上层的元素（调试选择用）
function dgsFindElementAt(x, y)
    for i = #gRenderRoots, 1, -1 do
        local hit = dgsHitTest(gRenderRoots[i], x, y)
        if hit then return hit end
    end
    return nil
end

-- 鼠标点击事件（MTA 签名: button, state, absX, absY）
-- button: "left" / "right" / "middle"
-- state:  MTA 1.4+ 传的是字符串 "down" / "up"，不是布尔值。
--         写成 state == true 会让所有点击都落进释放分支，导致点击系统整体失效。
function onClientClickHandler(button, state, absX, absY)
    -- 点击时同步一次鼠标位置，避免只依赖 onClientCursorMove 的缓存
    if absX and absY then
        gInputState.lastMousePos.x = gInputState.mousePos.x
        gInputState.lastMousePos.y = gInputState.mousePos.y
        gInputState.mousePos.x = absX
        gInputState.mousePos.y = absY
        dgsUpdateHoveredElement(absX, absY)
    end

    if state == "down" then
        -- 鼠标按下
        if gElementState.hovered then
            gElementState.clickCandidates[button] = gElementState.hovered
            gElementState.hovered:triggerEvent("onDgsMouseDown", button)
            
            -- 设置焦点（如果元素是focusable的）
            if gElementState.hovered.dt.focusable then
                if gElementState.focused ~= gElementState.hovered then
                    if gElementState.focused then
                        gElementState.focused:triggerEvent("onDgsBlur")
                    end
                    gElementState.focused = gElementState.hovered
                    gElementState.hovered:triggerEvent("onDgsFocus")
                end
            end
        end
    else
        -- 鼠标释放
        local candidate = gElementState.clickCandidates[button]
        if candidate and candidate:isValid() then
            candidate:triggerEvent("onDgsMouseUp", button)
            
            -- 如果释放位置仍在该元素上，触发点击事件
            if gElementState.hovered == candidate then
                candidate:triggerEvent("onDgsMouseClick", button)
                
                -- 双击检测
                local now = getTickCount()
                if not gElementState.multiClickState[button] then
                    gElementState.multiClickState[button] = {}
                end
                
                if now - (gElementState.multiClickState[button].lastTime or 0) < 300 then
                    candidate:triggerEvent("onDgsMouseDoubleClick", button)
                end
                
                gElementState.multiClickState[button].lastTime = now
            end
        end
        
        gElementState.clickCandidates[button] = nil
    end
end

-- 滚轮事件（MTA 签名: direction）
-- direction: "up", "down"
function onClientMouseWheelHandler(direction)
    if gElementState.hovered then
        gElementState.hovered:triggerEvent("onDgsMouseWheel", direction)
    end
end

-- 键盘事件（MTA 签名: button, press）
-- button: key code (string like "a", "space", etc.); press: true/false
function onClientKeyHandler(button, press)
    if gElementState.focused then
        if press then
            gElementState.focused:triggerEvent("onDgsKeyDown", button)
        else
            gElementState.focused:triggerEvent("onDgsKeyUp", button)
        end
    end
end

-- 文本输入事件（MTA 签名: character）
function onClientCharHandler(character)
    -- 注意：这里必须用 gElementState.focused，gFocusedElement 并不存在（旧代码遗留）
    if gElementState.focused then
        gElementState.focused:triggerEvent("onDgsCharacter", character)
    end
end


-- ==================== 事件绑定 ====================

-- 立即初始化系统
initDGS4()

-- ==================== /debugdgs ====================
local dgsDebugEnabled = false
local gDebugSelected = nil
local dgsDebugFps, dgsDebugFpsTick, dgsDebugFrames = 0, getTickCount(), 0

addEventHandler("onClientClick", root, function(button, state)
    if not dgsDebugEnabled or button ~= "left" or state ~= "down" then return end
    local mx, my = getCursorPosition()
    if not mx then mx, my = gInputState.mousePos.x, gInputState.mousePos.y end
    if mx then
        local hit = dgsFindElementAt(mx, my)
        if hit then
            local bx, by, bw, bh = dgsDebugGetBounds(hit)
            gDebugSelected = {
                el = hit,
                x = bx, y = by, w = bw, h = bh,
            }
        else
            gDebugSelected = nil
        end
    end
end)

addCommandHandler("debugdgs", function(_, arg)
    if arg == "1" then
        dgsDebugEnabled = true
    elseif arg == "0" then
        dgsDebugEnabled = false
    else
        dgsDebugEnabled = not dgsDebugEnabled
    end
    outputChatBox("[DGS4] Debug Mode " .. (dgsDebugEnabled and "#00FF00Enabled" or "#FF0000Disabled"),
        255, 255, 255, true)
end)

local function dgsDrawDebugOverlay()
    dxSetRenderTarget()
    dxSetBlendMode("blend")
    dxDrawRectangle(8, 6, 420, 128, 0xAA000000)

    dgsDebugFrames = dgsDebugFrames + 1
    local now = getTickCount()
    if now - dgsDebugFpsTick >= 1000 then
        dgsDebugFps = dgsDebugFrames * 1000 / (now - dgsDebugFpsTick)
        dgsDebugFrames = 0
        dgsDebugFpsTick = now
    end

    local bytes, rts, shadows = 0, 0, 0
    if type(dgsGetTextDebugStats) == "function" then
        bytes, rts, shadows = dgsGetTextDebugStats()
    end

    local sw, sh = guiGetScreenSize()
    local lines = {
        ("DGS4 DEBUG  FPS %.0f"):format(dgsDebugFps),
        ("render %.1f ms"):format(dgsDebugFrameMs or 0),
        ("screen %dx%d"):format(sw, sh),
        ("text shadow RT: %d  (%.2f MB)"):format(rts, bytes / 1048576),
        ("text shadow labels: %d"):format(shadows),
    }

    for i = 1, #lines do
        dxDrawText(lines[i], 14, 10 + (i - 1) * 22, sw, sh,
            0xFFFFFFFF, 1.2, "default-bold", "left", "top", false, false, false)
    end

    -- 悬停 / 选中元素的框选与数据
    local hoverHit = nil
    local mx, my = getCursorPosition()
    if mx then
        hoverHit = dgsFindElementAt(mx, my)
    end
    local target, ax, ay, aw, ah
    if gDebugSelected and gDebugSelected.el and gDebugSelected.el:isValid() then
        target = gDebugSelected.el
        ax, ay, aw, ah = gDebugSelected.x, gDebugSelected.y, gDebugSelected.w, gDebugSelected.h
    else
        target = hoverHit or gElementState.hovered
        if target and target:isValid() then
            ax, ay, aw, ah = dgsDebugGetBounds(target)
        end
    end
    if target and target:isValid() and target:getVisible() then
        if ax and ay then
            -- 框选：四边 + 半透明填充
            dxDrawRectangle(ax, ay, aw, ah, 0x22FFAA00)
            dxDrawRectangle(ax, ay, aw, 1, 0xFFFFAA00)
            dxDrawRectangle(ax, ay + ah - 1, aw, 1, 0xFFFFAA00)
            dxDrawRectangle(ax, ay, 1, ah, 0xFFFFAA00)
            dxDrawRectangle(ax + aw - 1, ay, 1, ah, 0xFFFFAA00)

            -- 父级链：虚线感的外框（青色）
            local parent = target:getParent()
            local depth = 0
            while parent and parent:isValid() and depth < 4 do
                local px, py = parent:getAbsPosition()
                local pw, ph = parent:getAbsSize()
                if px then
                    dxDrawRectangle(px, py, pw, 1, 0x6600FFFF)
                    dxDrawRectangle(px, py + ph - 1, pw, 1, 0x6600FFFF)
                    dxDrawRectangle(px, py, 1, ph, 0x6600FFFF)
                    dxDrawRectangle(px + pw - 1, py, 1, ph, 0x6600FFFF)
                end
                parent = parent:getParent()
                depth = depth + 1
            end

            local rx, ry = target:getPosition()
            local rw, rh = target:getSize()
            local alpha = target:getProperty("alpha") or 1
            local visStr = target:getVisible() and "visible" or "invisible"
            local enStr = target:getProperty("enabled") and "enabled" or "disabled"
            local info = {
                tostring(target.dt and target.dt.type or "?"),
                ("pos  rel %.1f, %.1f   abs %.1f, %.1f"):format(rx or 0, ry or 0, ax or 0, ay or 0),
                ("size rel %.1f x %.1f   abs %.1f x %.1f"):format(rw or 0, rh or 0, aw or 0, ah or 0),
                ("alpha %.2f   %s   %s   res %s"):format(alpha, visStr, enStr,
                    tostring(target.dt and target.dt.resource or "?")),
            }

            -- parent 链
            local par = target:getParent()
            local depth2 = 1
            while par and par:isValid() and depth2 <= 6 do
                local px, py, pw2, ph2 = dgsDebugGetBounds(par)
                info[#info + 1] = ("PARENT%d %s  %.1f, %.1f  %.1f x %.1f"):format(
                    depth2, tostring(par.dt and par.dt.type or "?"),
                    px or 0, py or 0, pw2 or 0, ph2 or 0)
                par = par:getParent()
                depth2 = depth2 + 1
            end

            local bx, by = math.min(ax + aw + 8, sw - 540), math.max(ay, 8)
            dxDrawRectangle(bx - 6, by - 6, 540, #info * 22 + 12, 0xBB000000)
            for i = 1, #info do
                dxDrawText(info[i], bx, by + (i - 1) * 22, sw, sh,
                    0xFFFFAA00, 1.05, "default-bold", "left", "top", false, false, false)
            end
        end
    end
end

-- 绑定渲染事件（每帧调用）
addEventHandler("onClientRender", root, function()
    local t0 = getTickCount()
    dgsRender()
    dgsDebugFrameMs = getTickCount() - t0
    if dgsDebugEnabled then dgsDrawDebugOverlay() end
end)

-- 绑定鼠标和键盘事件
-- 第4个参数 false 表示不让事件向下传播（不会冒泡到底层元素）
addEventHandler("onClientCursorMove", root, onClientCursorMoveHandler, false)
addEventHandler("onClientClick", root, onClientClickHandler, false)
addEventHandler("onClientMouseWheel", root, onClientMouseWheelHandler, false)
addEventHandler("onClientKey", root, onClientKeyHandler, false)
addEventHandler("onClientChar", root, onClientCharHandler, false)




--[[
================================================================================
DGS4 输入：鼠标、键盘、焦点、拖动
================================================================================

元素收到输入有两条路，先后顺序固定：

  1. 方法   元素类里定义了就直接调用，不经过 MTA 事件，开销小。组件自己的行为写在这里：
       onMouseDown(button, x, y)   onMouseUp(button, x, y)   按下和松开。松开一定发给当初按下的元素
       onMouseMove(x, y)           鼠标在元素上移动
       onDrag(x, y, button)        按住移动（鼠标离开元素也继续收到）
       onHold(button)              按住不放：500 毫秒后每 25 毫秒一次；onMouseDown 之后也立刻调用一次
       onScroll(down)              滚轮。返回 true 表示处理了，否则交给父元素
       onKey(button, press)        键盘。返回 true 表示用掉了这个键
       onFocusChange(focused)
  2. 事件   onDgs*，给使用者用。参数和旧版一致：
       onDgsMouseClick / ClickDown / ClickUp / PreClick   button, state, x, y
       onDgsMouseDown / Up                                button, x, y
       onDgsMouseEnter / Leave                            x, y, 另一个元素
       onDgsMouseWheel                                    向上 1，向下 -1

谁在鼠标下面，每帧最多算一次，而且只在鼠标动了或界面布局变了的时候才算。
================================================================================
]]

local state = gElementState
local mouse = gInputState.mousePos
local getTickCount, isCursorShowing = getTickCount, isCursorShowing
local floor, max, min = math.floor, math.max, math.min
local guiGetScreenSize, getCursorPosition = guiGetScreenSize, getCursorPosition

state.captured = {}         -- 按钮 -> 按下时的元素，松开前一直是它
state.chain = {}            -- 焦点元素和它的所有上级（从里到外）
-- 打开了 enableFullEnterLeaveCheck 的元素。弱键：元素不再被引用时自动消失。
local fullEnterLeave = setmetatable({}, { __mode = "k" })
function dgsTrackFullEnterLeave(element, enabled)
    fullEnterLeave[element] = enabled and true or nil
end
-- 鼠标在元素或它的下级上都算在里面（DGS 3 画上级时，鼠标还没算到下级头上）。
-- 只查跟踪表里的元素；没有一个打开的就不花时间。main.lua 每帧调用。
function dgsUpdateFullEnterLeave()
    if not next(fullEnterLeave) then return end
    local over, changed = {}, nil
    local at = gCursorShowing and state.hovered
    while at do over[at] = true; at = at.parent end
    for element in pairs(fullEnterLeave) do
        local dt = element.dt
        if not dt.valid then
            fullEnterLeave[element] = nil
        elseif (over[element] or false) ~= (dt.mouseInside or false) then
            dt.mouseInside = over[element] or false
            changed = changed or {}
            changed[#changed + 1] = element
        end
    end
    if not changed then return end
    for i = 1, #changed do                  -- 遍历完再触发：处理函数里可能又给别的元素打开这个开关
        local element = changed[i]
        if element.dt.valid then
            dgsTriggerEvent(element.dt.mouseInside and "onDgsElementEnter" or "onDgsElementLeave", element, mouse.screenX, mouse.screenY)
        end
    end
end
gCursorShowing = false
gHoverStale = true          -- 界面布局变了，鼠标没动也要重新找

local moved = false         -- 鼠标位置变了，这一帧要重新找元素
local cursorTypeDirty = true   -- 光标类型只在鼠标下元素/位置/拖动状态变化时重算
local hoverTick, stayTick, stayed = 0, 0, false
gMouseStayDelay = 1000      -- 停在一个元素上多久触发 onDgsMouseStay
gMultiClickInterval = 250   -- 两次点击间隔多久以内算连击
local HOLD_FIRST, HOLD_NEXT = 500, 25
local hold = nil            -- { element, button, 下一次触发的时间 }

local function valid(element) return element and element.dt.valid end

-- ==================== 命中 ====================

-- 找鼠标下面最上层的元素。停用的元素连同里面的内容都跳过；
-- 鼠标不在父元素里时，子元素默认也不算（dt.childOutsideHit 可以放开）。
local plane, planeX, planeY         -- 找到的元素画在谁的画布上（最里面的那个），和画布上的坐标
gHitDisabled = false                -- 调试时停用的元素也能选中
function dgsHitTest(element, x, y)
    local dt = element.dt
    if not dt.valid or not dt.visible or not (dt.enabled or gHitDisabled) or dt.cache.visible == false then return nil end
    local shape = dt.dgsCollider and dgsResolveInstanceStrict(dt.dgsCollider)      -- 用点击区域当形状
    local inside
    if shape and shape.contains then
        inside = shape:contains(x, y, dt.cache.position.x, dt.cache.position.y, dt.cache.size.w, dt.cache.size.h)
    else
        inside = element:isHit(x, y)
    end
    if not inside and not dt.childOutsideHit then return nil end
    local children = element.children
    if children and not dt.ownsChildren then
        local clip = dt.cache.clip
        local clipped = clip and not (x >= clip[1] and y >= clip[2] and x < clip[3] and y < clip[4])
        -- 裁剪区域外的部件（滚动条）画在内容上面，先查它们
        if clip then
            for i = #children, 1, -1 do
                if children[i].dt.outsideClip then
                    local hit = dgsHitTest(children[i], x, y)
                    if hit then return hit end
                end
            end
        end
        if not clipped then
            for i = #children, 1, -1 do
                if not (clip and children[i].dt.outsideClip) then
                    local hit = dgsHitTest(children[i], x, y)
                    if hit then return hit end
                end
            end
        end
    end
    if children and element.canvasPoint then        -- 缩放面板：先查滚动条，再换算成画布坐标查里面的
        for i = #children, 1, -1 do
            local hit = children[i].dt.outsideClip and dgsHitTest(children[i], x, y)
            if hit then return hit end
        end
        local cx, cy = element:canvasPoint(x, y)
        for i = cx and #children or 0, 1, -1 do
            local hit = not children[i].dt.outsideClip and dgsHitTest(children[i], cx, cy)
            if hit then
                if not plane then plane, planeX, planeY = element, cx, cy end
                return hit
            end
        end
    end
    if not inside then return nil end
    local target = dt.eventTarget           -- 内部的部件替别的元素接收鼠标（标签头替标签页）
    if not target then return element end
    return (target.dt.enabled or gHitDisabled) and target or nil
end

local function findOnScreen(x, y)
    local roots = dgsGetRootElements()
    for i = #roots, 1, -1 do
        local root = roots[i]
        if root.dt.cache.position then
            local hit = dgsHitTest(root, x, y)
            if hit then return hit end
        end
    end
end

-- 屏幕上这一点最上面的元素。2D 界面后面还有 3D 面板时接着找。
-- 元素画在 3D 面板或缩放面板的画布上时，多返回画布上的 x, y 和那个面板
function dgsFindElementAt(x, y)
    plane = nil
    local hit = findOnScreen(x, y)
    if hit then
        if plane then return hit, planeX, planeY, plane end
        return hit
    end
    if not gSurfaces[1] then return nil end
    local cx, cy, surface
    hit, cx, cy, surface = dgsFindOnSurfaces(x, y)
    if hit and plane then return hit, planeX, planeY, plane end
    return hit, cx, cy, surface
end

--[[
鼠标现在指着哪个元素。mouse.x、mouse.y 是那个元素所在平面上的坐标：2D 界面就是屏幕坐标，
3D 面板和缩放面板里是画布坐标（state.surface 是那个面板）；mouse.screenX、screenY 一直是屏幕坐标。
按住不放时一直留在按下时的平面上。
]]
local function locate(sx, sy)
    mouse.screenX, mouse.screenY = sx, sy
    local surface = state.surface
    if surface and not surface.dt.valid then surface = nil; state.surface = nil end
    if not next(state.captured) then
        local hit, x, y
        hit, x, y, state.surface = dgsFindElementAt(sx, sy)
        return hit, x or sx, y or sy
    elseif surface then
        local x, y = surface:toCanvas(sx, sy)
        if not x then x, y = mouse.x, mouse.y end
        return surface.hitChildren and surface:hitChildren(x, y) or dgsFindElementAt(sx, sy), x, y
    end
    return findOnScreen(sx, sy), sx, sy
end

-- 事件里给外面的坐标：缩放面板、特效面板里的也给屏幕坐标，和 dgs3 一样；3D 面板里的是它画布上的坐标
local function outside(x, y)
    local surface = state.surface
    while surface and surface.fromCanvas and surface.dt.valid do
        x, y = surface:fromCanvas(x, y)
        surface = dgsFindSurface(surface)
    end
    return x, y
end

-- 外观可能随鼠标变的元素重新画一次（按钮的悬停颜色、滚动条的分段高亮……）
local function repaint(element)
    if valid(element) then element:markPaint() end
end

function dgsSetHoveredElement(target)
    local old = state.hovered
    if old == target then return end
    cursorTypeDirty = true
    local x, y = mouse.x, mouse.y
    state.hovered, state.lastHovered = target, old
    stayTick, stayed, hoverTick = getTickCount(), false, getTickCount()
    if valid(old) then
        repaint(old)
        if old.onMouseLeave then old:onMouseLeave() end
        local parent = old.parent
        while parent do
            if parent.onInnerMouseLeave then parent:onInnerMouseLeave() end
            parent = parent.parent
        end
        local px, py = outside(x, y)
        dgsTriggerEvent("onDgsMouseLeave", old, px, py, target and target.dt.element)
    end
    if valid(target) and state.hovered == target then
        repaint(target)
        if target.onMouseEnter then target:onMouseEnter() end
        local px, py = outside(x, y)
        dgsTriggerEvent("onDgsMouseEnter", target, px, py, valid(old) and old.dt.element or nil)
    end
end

-- ==================== 焦点 ====================

local function blurFrom(keep)
    local chain = state.chain
    for i = #chain, 1, -1 do            -- 和 DGS3 一样从外到里
        local element = chain[i]
        if not (keep and keep[element]) and valid(element) then
            if element.onFocusChange then element:onFocusChange(false) end
            repaint(element)
            dgsTriggerEvent("onDgsBlur", element)
        end
    end
end

-- 让一个元素得到键盘输入。它的上级也算在焦点里，都会收到 onDgsFocus。
function dgsSetFocusedElement(element)
    if state.focused == element then return true end
    local old = {}
    for i = 1, #state.chain do old[state.chain[i]] = true end
    local chain, keep = {}, {}
    local current = element
    while current do
        chain[#chain + 1] = current
        keep[current] = true
        current = current.parent
    end
    blurFrom(keep)
    if element and not element.dt.valid then return false end
    state.focused, state.chain = element, chain
    for i = #chain, 1, -1 do
        local item = chain[i]
        if not old[item] and valid(item) then
            if item.onFocusChange then item:onFocusChange(true) end
            repaint(item)
            dgsTriggerEvent("onDgsFocus", item)
        end
    end
    return true
end

function dgsClearFocus() return dgsSetFocusedElement(nil) end

-- 藏起来的元素不能再占着键盘：焦点在它或它里面时，交给它的上级
function dgsBlurInside(element)
    local current = state.focused       -- 得到焦点以后可能换过上级，所以现找，不看 state.chain
    while current do
        if current == element then return dgsSetFocusedElement(element.parent) end
        current = current.parent
    end
end

-- ==================== 拖动和改变大小 ====================

local dragging = nil        -- { element, 抓住的点, sides = 正在拉的边 }

local function part(value, relative, whole) return relative and value * whole or value end

-- 光标类型：和 DGS3 一样的分类。只有鼠标下的元素、鼠标位置或拖动状态变化时才调用。
local function updateCursorType()
    local cursor = CursorData
    if not cursor then return end
    local element = state.hovered
    local base
    if valid(element) then
        local dt = element.dt
        local cache = dt.cache
        local left, right, top, bottom
        if dt.sizeHandlerData then
            local area = dt.sizeHandlerData
            left, right = part(area[1], area[5], cache.size.w), part(area[2], area[6], cache.size.w)
            top, bottom = part(area[3], area[7], cache.size.h), part(area[4], area[8], cache.size.h)
        elseif element.getSizeBorder then
            local border = element:getSizeBorder()
            if border then left, right, top, bottom = border, border, border, border end
        end
        if left then
            local mx, my = mouse.screenX, mouse.screenY
            local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
            local offL, offT, offR, offB = mx - x, my - y, mx - x - w, my - y - h
            local horz, vert
            if math.abs(offL) < left then horz = 1 elseif math.abs(offR) < right then horz = 3 end
            if math.abs(offT) < top then vert = 2 elseif math.abs(offB) < bottom then vert = 4 end
            if horz and vert then
                base = horz == vert - 1 and "sizing_nwse" or "sizing_nesw"
            elseif horz then
                base = "sizing_ew"
            elseif vert then
                base = "sizing_ns"
            end
        end
        if not base then
            local kind = dt.type
            if kind == "dgs-edit" or kind == "dgs-memo" then
                base = "text"
            elseif kind == "dgs-button" or kind == "dgs-tab" or kind == "dgs-switchbutton"
                or kind == "dgs-checkbox" or kind == "dgs-combobox" or kind == "dgs-radiobutton" then
                base = "pointer"
            elseif kind == "dgs-scrollbar" then
                local at = dt.hoverSection
                if at == 1 or at == 3 or at == 5 then base = "pointer" end
            elseif kind == "dgs-selector" then
                local at = dt.hoverPart
                if at == 1 or at == 3 then base = "pointer" end
            end
        end
    end
    if not base then base = guiGetCursorType() or "arrow" end
    if base ~= cursor.currentType then
        local old = cursor.currentType
        dgsTriggerEvent("onDgsCursorTypeChange", root, base, old)
        cursor.currentType = base
    end
end

-- 按在"可以拖动的区域"里（dgsAddMoveHandler、窗口标题栏）
local function startMove(element, x, y)
    local cache = element.dt.cache
    local lx, ly, w, h = x - cache.position.x, y - cache.position.y, cache.size.w, cache.size.h
    local area = element.dt.moveHandlerData
    if area then
        local ax, ay = part(area[1], area[5], w), part(area[2], area[6], h)
        if lx < ax or ly < ay or lx > ax + part(area[3], area[7], w) or ly > ay + part(area[4], area[8], h) then return false end
    elseif not (element.canMoveAt and element:canMoveAt(lx, ly)) then
        return false
    end
    dragging = { element, x, y, cache.exactX, cache.exactY }
    dgsTriggerEvent("onDgsElementMove", element, lx, ly)
    return true
end

-- 按在边上：sizeHandlerData = { 左, 右, 上, 下 的宽度, 再加各自是不是比例 }
local function startSize(element, x, y)
    local cache = element.dt.cache
    local lx, ly, w, h = x - cache.position.x, y - cache.position.y, cache.size.w, cache.size.h
    local area = element.dt.sizeHandlerData
    local left, right, top, bottom
    if area then
        left, right = part(area[1], area[5], w), part(area[2], area[6], w)
        top, bottom = part(area[3], area[7], h), part(area[4], area[8], h)
    elseif element.getSizeBorder then
        left = element:getSizeBorder()
        if not left then return false end
        right, top, bottom = left, left, left
    else
        return false
    end
    local horizontal = math.abs(lx) < left and -1 or math.abs(lx - w) < right and 1 or 0
    local vertical = math.abs(ly) < top and -1 or math.abs(ly - h) < bottom and 1 or 0
    if horizontal == 0 and vertical == 0 then return false end
    dragging = { element, x, y, cache.exactX, cache.exactY, w = w, h = h, sx = horizontal, sy = vertical }
    dgsTriggerEvent("onDgsElementSize", element, lx, ly)
    return true
end

local function drag(x, y)
    local element = dragging[1]
    if not valid(element) then dragging = nil return end
    local dx, dy = x - dragging[2], y - dragging[3]
    if not dragging.sx then
        element:setScreenPosition(dragging[4] + dx, dragging[5] + dy)
        return
    end
    local minSize, maxSize = element.dt.minSize, element.dt.maxSize
    local function limit(value, axis)
        value = math.max(value, minSize and minSize[axis] or 10)
        return maxSize and maxSize[axis] and math.min(value, maxSize[axis]) or value
    end
    local w = limit(dragging.w + dx * dragging.sx, 1)
    local h = limit(dragging.h + dy * dragging.sy, 2)
    -- DGS3 的 calculateGuiPositionSize 位置和大小一起设：先发 PositionChange（即使位置没变），
    -- 再发 SizeChange。拉左边/上边时 setScreenPosition 会带出 PositionChange，保持这个顺序。
    if dragging.sx < 0 or dragging.sy < 0 then      -- 拉左边或上边时，对面那条边不动
        element:setScreenPosition(dragging[4] + (dragging.sx < 0 and dragging.w - w or 0),
            dragging[5] + (dragging.sy < 0 and dragging.h - h or 0))
        element:setSizeKeepUnit(w, h)
    else
        local ox, oy = element:getLocalPosition()
        element:notifyGeometry("onDgsPositionChange", ox, oy)
        element:setSizeKeepUnit(w, h)
    end
end

-- ==================== 鼠标按键 ====================

local clicks = {}       -- 连击计数，键是 按钮..状态

local function buttonAllowed(element, button)
    local allowed = element.dt.mouseButtons
    if not allowed then return button == "left" end
    return button == "left" and allowed[1] or button == "right" and allowed[2] or button == "middle" and allowed[3] or false
end
dgsIsButtonAllowed = buttonAllowed

local function coolingDown(element, button, press)
    local period = element.dt.clickCoolDown
    if not period then return false end
    local last = element.dt.lastClickTick
    if not last then last = {}; element.dt.lastClickTick = last end
    local key, now = button .. press, getTickCount()
    if now - (last[key] or -period - 1) <= period then return true end
    last[key] = now
    return false
end

local function clickSound(element, button, press)
    local sounds = element.dt.clickingSound
    local path = sounds and sounds[button] and sounds[button][press]
    if not path then return end
    local sound = playSound(path)
    local volumes = element.dt.clickingSoundVolume
    if sound then setSoundVolume(sound, volumes and volumes[button] and volumes[button][press] or 1) end
end

local function countClicks(element, button, press, x, y)
    local px, py = outside(x, y)
    local key, now = button .. press, getTickCount()
    local record = clicks[key]
    if not record or record[1] ~= element or now - record[3] > gMultiClickInterval then
        record = { element, 0, now }
        clicks[key] = record
    end
    record[2], record[3] = record[2] + 1, now
    if record[2] == 2 then
        if press == "down" and element.onDoubleClick then element:onDoubleClick(button, x, y) end
        dgsTriggerEvent("onDgsMouseDoubleClick", element, button, press, px, py)
        if not valid(element) then return end
        dgsTriggerEvent(press == "down" and "onDgsMouseDoubleClickDown" or "onDgsMouseDoubleClickUp", element, button, press, px, py)
    end
    if valid(element) then dgsTriggerEvent("onDgsMouseMultiClick", element, button, press, px, py, record[2]) end
end

function dgsHandleClick(element, button, press, x, y)
    local px, py = outside(x, y)
    local cooling = coolingDown(element, button, press)
    local captured = state.captured[button]
    if press == "down" or captured == element then
        dgsTriggerEvent("onDgsMousePreClick", element, button, press, px, py, cooling)
        if not valid(element) or cooling or wasEventCancelled() then return end
    end
    local allowed = buttonAllowed(element, button)
    if press == "down" then
        if allowed then
            -- 和 DGS3 一样：先开始拖动/拉伸（也就是先发 ElementMove / SizeChange），
            -- 再切焦点、提到最前
            if button == "left" then
                local grip = element
                while grip and not (startSize(grip, x, y) or startMove(grip, x, y)) do
                    -- 标签这类不处理点击的子元素上按下时，也能拖动外面的面板
                    grip = grip.dt.passDrag and grip.parent
                end
            end
            dgsSetFocusedElement(element)
            dgsRaiseElement(element)
        end
        state.captured[button] = element
        state.clickCandidates[button] = element
        repaint(element)
        if element.onMouseDown then element:onMouseDown(button, x, y) end
        local parent = element
        while parent do             -- 缩放面板：在里面任何地方按住中键都能拖着看
            if parent.onInnerMouseDown then parent:onInnerMouseDown(button) end
            parent = parent.parent
        end
        if valid(element) and element.onHold and allowed then
            hold = { element, button, getTickCount() + HOLD_FIRST }
            element:onHold(button)
        end
        if not valid(element) then return end
        clickSound(element, button, press)
        dgsTriggerEvent("onDgsMouseClick", element, button, press, px, py, cooling)
        if valid(element) then dgsTriggerEvent("onDgsMouseClickDown", element, button, press, px, py, cooling) end
        if valid(element) then dgsTriggerEvent("onDgsMouseDown", element, button, px, py, cooling) end
    else
        if captured == element then
            clickSound(element, button, press)
            if element.onClick and allowed then element:onClick(button, x, y) end
            if valid(element) then dgsTriggerEvent("onDgsMouseClick", element, button, press, px, py, cooling) end
            if valid(element) then dgsTriggerEvent("onDgsMouseClickUp", element, button, press, px, py, cooling) end
        end
        if valid(element) then dgsTriggerEvent("onDgsMouseUp", element, button, px, py, cooling) end
    end
    if valid(element) then countClicks(element, button, press, x, y) end
end

local function release(button, x, y)
    cursorTypeDirty = true
    local captured = state.captured[button]
    state.captured[button] = nil
    state.clickCandidates[button] = nil
    if hold and hold[2] == button then hold = nil end
    if button == "left" then dragging = nil end
    if valid(captured) then
        repaint(captured)
        if captured.onMouseUp then captured:onMouseUp(button, x, y) end
    end
end

local function onClick(button, press, x, y)
    if not gCursorShowing and not isCursorShowing() then return end
    cursorTypeDirty = true
    local target
    target, x, y = locate(x or mouse.screenX, y or mouse.screenY)
    mouse.x, mouse.y = x, y
    dgsSetHoveredElement(target)
    local element = state.hovered
    if press == "down" and element then dgsDragPressed(button, mouse.screenX, mouse.screenY) end
    if element then
        dgsHandleClick(element, button, press, x, y)
    elseif press == "down" then
        dgsClearFocus()
    end
    if press == "up" then
        dgsDragReleased(button, element, outside(x, y))
        release(button, x, y)
    end
end

-- ==================== 键盘和滚轮 ====================

--[[
按住键不放时，系统会一直重发这个键，但 MTA 只在第一下触发 onClientKey（重发的只给 GUI 输入框），所以自己数时间。
哪些键长按要重复由元素的 repeatsKey(按键) 决定。后按下的键会取代前一个，和键盘本身一样。
]]
local REPEAT_DELAY, REPEAT_INTERVAL = 500, 33       -- Windows 的默认值
local repeating                                     -- { 元素, 按键, 下一次的时间 }

gBeforeRender[#gBeforeRender + 1] = function()
    local held = repeating
    if not held then return end
    local element, button, now = held[1], held[2], getTickCount()
    if state.focused ~= element or not valid(element) or not getKeyState(button) then repeating = nil return end
    if now < held[3] then return end
    local count = min(floor((now - held[3]) / REPEAT_INTERVAL) + 1, 5)      -- 卡住很久时不要一下子补很多次
    held[3] = max(held[3] + count * REPEAT_INTERVAL, now)
    for _ = 1, count do
        if repeating ~= held or not valid(element) then return end
        element:onKey(button, true)
    end
end

local function onKey(button, press)
    if button == "mouse_wheel_up" or button == "mouse_wheel_down" then
        -- 界面刚变过（比如鼠标下的元素被藏起来了），先重新看指着谁
        if gHoverStale then dgsSetHoveredElement((locate(mouse.screenX, mouse.screenY))) end
        local element = state.hovered
        local down = button == "mouse_wheel_down"
        if valid(element) then dgsTriggerEvent("onDgsMouseWheel", element, down and -1 or 1) end
        while valid(element) do         -- 自己不能滚就交给外面的容器
            if element.onScroll and element:onScroll(down) then break end
            element = element.parent
        end
        -- 滚轮也是按键：先处理鼠标下的元素，再给焦点发兼容事件。
        local focused = state.focused
        if valid(focused) then dgsTriggerEvent("onDgsKey", focused, button, press) end
        return
    end
    local element = state.focused
    if not valid(element) then return end
    if press then repeating = nil end
    -- DGS3 里输入框的回车是 MTA 的 GUI accepted，在 onDgsKey 之后才到；这里 inside onKey
    -- 会同步触发 Accepted，所以先补发 onDgsKey，让顺序和 DGS3 一样
    local keyFirst = press and element.dt.type == "dgs-edit" and (button == "enter" or button == "num_enter")
    if keyFirst then
        dgsTriggerEvent("onDgsKey", element, button, press)
        if not valid(element) then return end
    end
    if element.onKey and element:onKey(button, press) then cancelEvent() end
    if not valid(element) then return end
    if press and element.repeatsKey and element:repeatsKey(button) then repeating = { element, button, getTickCount() + REPEAT_DELAY } end
    if not keyFirst then dgsTriggerEvent("onDgsKey", element, button, press) end
    if valid(element) then dgsTriggerEvent(press and "onDgsKeyDown" or "onDgsKeyUp", element, button) end
end

-- ==================== 每帧一次 ====================

function dgsUpdateInput()
    local showing = isCursorShowing()
    if showing ~= gCursorShowing then
        gCursorShowing = showing
        cursorTypeDirty = true
        dgsTriggerEvent("onDgsCursorStateChange", root, showing)
        moved = true
        if not showing then
            for button in pairs(state.captured) do release(button, mouse.x, mouse.y) end
            dgsDragCancelled()
            dgsSetHoveredElement(nil)
        end
    end
    if not showing then return end

    local rx, ry = getCursorPosition()
    local x, y = mouse.screenX, mouse.screenY
    if rx then
        local w, h = guiGetScreenSize()
        x, y = rx * w, ry * h
        x, y = x + 0.5 - (x + 0.5) % 1, y + 0.5 - (y + 0.5) % 1
    end
    -- 只有 2D 界面时，鼠标没动、布局没变就不用找；3D 面板会随镜头移动，每帧都要找
    local rawMoved = x ~= mouse.screenX or y ~= mouse.screenY
    if moved or gHoverStale or rawMoved then cursorTypeDirty = true end
    local target, found = nil, false
    if moved or gHoverStale or gSurfaces[1] or rawMoved then
        target, x, y = locate(x, y)
        found = true
    else
        x, y = mouse.x, mouse.y
    end
    local movedNow = x ~= mouse.x or y ~= mouse.y
    if movedNow then
        gInputState.lastMousePos.x, gInputState.lastMousePos.y = mouse.x, mouse.y
        mouse.x, mouse.y = x, y
    end

    if dragging and movedNow then drag(x, y) end

    local previousHover = state.hovered
    if found then
        moved, gHoverStale = false, false
        if not valid(target) then target = locate(mouse.screenX, mouse.screenY) end     -- 拖动时被销毁了
        dgsSetHoveredElement(target)
    end
    local element = state.hovered
    local now = getTickCount()
    local hoverChanged = previousHover ~= element
    if valid(element) then
        -- DGS3 的顺序：先 Hover，再 Move/Stay；刚进入元素的那一帧不发 Hover
        if not hoverChanged then
            dgsTriggerEvent("onDgsMouseHover", element, now - hoverTick, outside(x, y))
        end
        if movedNow then
            stayTick, stayed = now, false
            if element.onMouseMove then element:onMouseMove(x, y) end
            local parent = element.parent       -- 表格要知道鼠标在哪一行，哪怕停在格子里的按钮上
            while parent do
                if parent.onInnerMouseMove then parent:onInnerMouseMove(x, y) end
                parent = parent.parent
            end
            if valid(element) then dgsTriggerEvent("onDgsMouseMove", element, outside(x, y)) end
        elseif not stayed and now - stayTick > gMouseStayDelay then
            stayed = true
            dgsTriggerEvent("onDgsMouseStay", element, outside(x, y))
        end
    end

    -- DGS3 的顺序：Move 之后才触发 MouseDrag 和拖放
    for button, captured in pairs(state.captured) do
        if valid(captured) and movedNow then
            if captured.onDrag then captured:onDrag(x, y, button) end
            if valid(captured) then dgsTriggerEvent("onDgsMouseDrag", captured, outside(x, y)) end
            if valid(captured) then dgsDragMoved(captured, button, mouse.screenX, mouse.screenY) end
        end
    end

    if valid(element) and hold then
        local held = hold[1]
        if not valid(held) or state.captured[hold[2]] ~= held then
            hold = nil
        elseif now >= hold[3] then
            hold[3] = now + HOLD_NEXT
            if held == state.hovered then held:onHold(hold[2], true) end
        end
    end

    -- 按住鼠标时和 DGS3 一样不换光标；松开后的下一帧再算
    if cursorTypeDirty and showing and not next(state.captured) then
        cursorTypeDirty = false
        updateCursorType()
    end
end

function dgsGetDraggedElement() return dragging and dragging[1] end

addEventHandler("onClientClick", root, onClick, false)
addEventHandler("onClientKey", root, onKey, false)

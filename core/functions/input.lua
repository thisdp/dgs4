--[[
================================================================================
DGS4 input: mouse, keyboard, focus, dragging
================================================================================

Elements receive input through two paths, always in this order:

  1. Methods   if defined in the element class they are called directly, without going through MTA events, so they are cheap. Component behavior goes here:
       onMouseDown(button, x, y)   onMouseUp(button, x, y)   press and release. Release always goes to the element that was pressed
       onMouseMove(x, y)           mouse moves over the element
       onDrag(x, y, button)        move while held (still received when the mouse leaves the element)
       onHold(button)              hold: every 25 ms after 500 ms; also called once immediately after onMouseDown
       onScroll(down)              wheel. Returning true means handled, otherwise pass to the parent
       onKey(button, press)        keyboard. Returning true means the key was consumed
       onFocusChange(focused)
  2. Events   onDgs*, for users. Arguments match the old version:
       onDgsMouseClick / ClickDown / ClickUp / PreClick   button, state, x, y
       onDgsMouseDown / Up                                button, x, y
       onDgsMouseEnter / Leave                            x, y, the other element
       onDgsMouseWheel                                    up 1, down -1

Which element is under the mouse is computed at most once per frame, and only when the mouse moved or the UI layout changed.
================================================================================
]]

local state = gElementState
local mouse = gInputState.mousePos
local getTickCount, isCursorShowing = getTickCount, isCursorShowing
local floor, max, min = math.floor, math.max, math.min
local guiGetScreenSize, getCursorPosition = guiGetScreenSize, getCursorPosition

state.captured = {}         -- button -> element pressed on; it stays that element until release
state.chain = {}            -- focused element and all its ancestors (inside to outside)
-- Elements with enableFullEnterLeaveCheck on. Weak keys: they disappear automatically when no longer referenced.
local fullEnterLeave = setmetatable({}, { __mode = "k" })
function dgsTrackFullEnterLeave(element, enabled)
    fullEnterLeave[element] = enabled and true or nil
end
-- The mouse counts as inside an element or any of its descendants (when DGS 3 draws a parent, the mouse has not been counted on the child yet).
-- Only checks elements in the tracking table; if none has it on, no time is spent. Called every frame by main.lua.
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
    for i = 1, #changed do                  -- Trigger after the walk is finished: handlers may turn the switch on for other elements
        local element = changed[i]
        if element.dt.valid then
            dgsTriggerEvent(element.dt.mouseInside and "onDgsElementEnter" or "onDgsElementLeave", element, mouse.screenX, mouse.screenY)
        end
    end
end
gCursorShowing = false
gHoverStale = true          -- The UI layout changed, so re-find even if the mouse did not move

local moved = false         -- The mouse position changed, so re-find the element this frame
local cursorTypeDirty = true   -- Cursor type is recomputed only when the element under the mouse, mouse position, or drag state changes
local hoverTick, stayTick, stayed = 0, 0, false
gMouseStayDelay = 1000      -- How long staying on an element before firing onDgsMouseStay
gMultiClickInterval = 250   -- Within how much time between two clicks it counts as a multi-click
local HOLD_FIRST, HOLD_NEXT = 500, 25
local hold = nil            -- { element, button, next trigger time }

local function valid(element) return element and element.dt.valid end

-- ==================== Hit testing ====================

-- Find the topmost element under the mouse. Disabled elements and everything inside them are skipped;
-- when the mouse is not inside the parent, child elements are by default not counted either (dt.childOutsideHit can relax this).
local plane, planeX, planeY         -- The canvas the found element is drawn on (the innermost one), and its coordinates on that canvas
gHitDisabled = false                -- When debugging, disabled elements can be selected too
function dgsHitTest(element, x, y)
    local dt = element.dt
    if not dt.valid or not dt.visible or not (dt.enabled or gHitDisabled) or dt.cache.visible == false then return nil end
    local shape = dt.dgsCollider and dgsResolveInstanceStrict(dt.dgsCollider)      -- Use the click area as the shape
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
        -- Parts outside the clipped area (scrollbars) are drawn above the content; check them first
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
    if children and element.canvasPoint then        -- Scale pane: check the scrollbar first, then convert to canvas coordinates and check inside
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
    local target = dt.eventTarget           -- Internal parts receive the mouse on behalf of other elements (tab headers for the tab panel)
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

-- The topmost element at this screen point. If there is a 3D panel behind the 2D UI, keep looking.
-- When an element is drawn on a 3D panel or scale pane canvas, also return the canvas x, y and that panel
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
Which element the mouse currently points at. mouse.x, mouse.y are coordinates on the plane of that element: for the 2D UI they are screen coordinates,
in a 3D panel or scale pane they are canvas coordinates (state.surface is that panel); mouse.screenX, screenY are always screen coordinates.
While a button is held, it stays on the plane where the press happened.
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

-- Coordinates given outside events: for scale panes and effect panels they are also screen coordinates, as in dgs3; for 3D panels they are coordinates on its canvas
local function outside(x, y)
    local surface = state.surface
    while surface and surface.fromCanvas and surface.dt.valid do
        x, y = surface:fromCanvas(x, y)
        surface = dgsFindSurface(surface)
    end
    return x, y
end

-- Repaint elements whose appearance may change with the mouse (button hover color, scrollbar segment highlight, ...)
local function repaint(element)
    if valid(element) then element:markPaint() end
end

function dgsSetHoveredElement(target)
    local old = state.hovered
    if old == target then return end
    cursorTypeDirty = true
    local x, y = mouse.x, mouse.y
    state.hovered, state.lastHovered = target, old
    if gStyleHook then gStyleHook("hover", target, old) end
    stayTick, stayed, hoverTick = getTickCount(), false, getTickCount()
    if valid(old) then
        old.dt.linkHoverRef = nil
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

-- ==================== Focus ====================

local function blurFrom(keep)
    local chain = state.chain
    for i = #chain, 1, -1 do            -- Like DGS3: from outside to inside
        local element = chain[i]
        if not (keep and keep[element]) and valid(element) then
            if element.onFocusChange then element:onFocusChange(false) end
            repaint(element)
            dgsTriggerEvent("onDgsBlur", element)
        end
    end
end

-- Give an element keyboard input. Its ancestors are also part of the focus and receive onDgsFocus.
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
    local before = state.focused
    state.focused, state.chain = element, chain
    if gStyleHook then gStyleHook("focus", element, valid(before) and before or nil) end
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

-- Hidden elements cannot keep the keyboard: if focus is on them or inside them, hand it to their parent
function dgsBlurInside(element)
    local current = state.focused       -- After gaining focus, the parent may have changed, so find it now instead of looking at state.chain
    while current do
        if current == element then return dgsSetFocusedElement(element.parent) end
        current = current.parent
    end
end

-- ==================== Dragging and resizing ====================

local dragging = nil        -- { element, grabbed point, sides = the edges being dragged }

local function part(value, relative, whole) return relative and value * whole or value end

-- Cursor type: same categories as DGS3. Only called when the element under the mouse, mouse position, or drag state changes.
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
        if dt.rich and dt.rich.hasLink then
            if dgsUpdateTextLinkHover(element, mouse.x, mouse.y) then base = "pointer" end
        elseif dt.linkHoverRef then
            dt.linkHoverRef = nil
            element:markPaint()
        end
    end
    if not base then base = guiGetCursorType() or "arrow" end
    if base ~= cursor.currentType then
        local old = cursor.currentType
        dgsTriggerEvent("onDgsCursorTypeChange", root, base, old)
        cursor.currentType = base
    end
end

-- Pressed inside the "draggable area" (dgsAddMoveHandler, window title bar)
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

-- Pressed on an edge: sizeHandlerData = { width of left, right, top, bottom, plus whether each is relative }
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
    local parentW, parentH = element:getParentSize()
    local function limit(value, axis)
        local whole = axis == 1 and parentW or parentH
        value = math.max(value, element:getLimit(minSize, axis, whole) or 10)
        return math.min(value, element:getLimit(maxSize, axis, whole) or value)
    end
    local w = limit(dragging.w + dx * dragging.sx, 1)
    local h = limit(dragging.h + dy * dragging.sy, 2)
    -- DGS3's calculateGuiPositionSize sets position and size together: first fires PositionChange (even if the position did not change),
    -- then SizeChange. When dragging the left/top edge, setScreenPosition produces PositionChange, keeping that order.
    if dragging.sx < 0 or dragging.sy < 0 then      -- When dragging the left or top edge, the opposite edge does not move
        element:setScreenPosition(dragging[4] + (dragging.sx < 0 and dragging.w - w or 0),
            dragging[5] + (dragging.sy < 0 and dragging.h - h or 0))
        element:setSizeKeepUnit(w, h)
    else
        local ox, oy = element:getLocalPosition()
        element:notifyGeometry("onDgsPositionChange", ox, oy)
        element:setSizeKeepUnit(w, h)
    end
end

-- ==================== Mouse buttons ====================

local clicks = {}       -- Multi-click count, keyed by button..state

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
            -- Like DGS3: start dragging/resizing first (i.e. fire ElementMove / SizeChange first),
            -- then switch focus and raise to the front
            if button == "left" then
                local grip = element
                while grip and not (startSize(grip, x, y) or startMove(grip, x, y)) do
                    -- Pressing on a child that does not handle clicks (like a label) can still drag the outer panel
                    grip = grip.dt.passDrag and grip.parent
                end
            end
            dgsSetFocusedElement(element)
            dgsRaiseElement(element)
        end
        state.captured[button] = element
        state.clickCandidates[button] = element
        state.linkPressed = nil
        if element.dt.rich and element.dt.rich.hasLink then
            local target, ref = dgsTextLinkAt(element, x, y)
            if ref then state.linkPressed = { element = element, ref = ref, target = target, button = button } end
        end
        if gStyleHook then gStyleHook("active", element) end
        repaint(element)
        if element.onMouseDown then element:onMouseDown(button, x, y) end
        local parent = element
        while parent do             -- Scale pane: holding the middle button anywhere inside drags the view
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
            if valid(element) then
                local pressed = state.linkPressed
                if pressed and pressed.element == element and pressed.button == button then
                    local target, ref = dgsTextLinkAt(element, x, y)
                    if ref and ref == pressed.ref then
                        dgsTriggerEvent("onDgsTextLinkClick", element, target or pressed.target, button)
                    end
                end
            end
        end
        if valid(element) then dgsTriggerEvent("onDgsMouseUp", element, button, px, py, cooling) end
    end
    if valid(element) then countClicks(element, button, press, x, y) end
end

local function release(button, x, y)
    cursorTypeDirty = true
    if state.linkPressed and state.linkPressed.button == button then state.linkPressed = nil end
    local captured = state.captured[button]
    state.captured[button] = nil
    state.clickCandidates[button] = nil
    if hold and hold[2] == button then hold = nil end
    if button == "left" then dragging = nil end
    if valid(captured) then
        if gStyleHook then gStyleHook("active", captured) end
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

-- ==================== Keyboard and wheel ====================

--[[
While a key is held, the system keeps resending it, but MTA only fires onClientKey on the first press (repeats only go to GUI input fields), so time is counted here.
Which keys repeat on hold is decided by the element's repeatsKey(key). A newly pressed key replaces the previous one, as with a real keyboard.
]]
local REPEAT_DELAY, REPEAT_INTERVAL = 500, 33       -- Windows' default values
local repeating                                     -- { element, key, next time }

gBeforeRender[#gBeforeRender + 1] = function()
    local held = repeating
    if not held then return end
    local element, button, now = held[1], held[2], getTickCount()
    if state.focused ~= element or not valid(element) or not getKeyState(button) then repeating = nil return end
    if now < held[3] then return end
    local count = min(floor((now - held[3]) / REPEAT_INTERVAL) + 1, 5)      -- When stuck for a long time, do not catch up with many repeats at once
    held[3] = max(held[3] + count * REPEAT_INTERVAL, now)
    for _ = 1, count do
        if repeating ~= held or not valid(element) then return end
        element:onKey(button, true)
    end
end

local function onKey(button, press)
    if button == "mouse_wheel_up" or button == "mouse_wheel_down" then
        -- The UI just changed (e.g. the element under the mouse was hidden); first re-check what is pointed at
        if gHoverStale then dgsSetHoveredElement((locate(mouse.screenX, mouse.screenY))) end
        local element = state.hovered
        local down = button == "mouse_wheel_down"
        if valid(element) then dgsTriggerEvent("onDgsMouseWheel", element, down and -1 or 1) end
        while valid(element) do         -- If it cannot scroll itself, pass to the outer container
            if element.onScroll and element:onScroll(down) then break end
            element = element.parent
        end
        -- The wheel is also a key: first handle the element under the mouse, then send a compatibility event to the focus.
        local focused = state.focused
        if valid(focused) then dgsTriggerEvent("onDgsKey", focused, button, press) end
        return
    end
    local element = state.focused
    if not valid(element) then return end
    if press then repeating = nil end
    -- In DGS3, enter in an input field is MTA's GUI accepted, which arrives after onDgsKey; here inside onKey
    -- synchronously triggers Accepted, so fire onDgsKey first to keep the same order as DGS3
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

-- ==================== Once per frame ====================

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
    -- With only 2D UI, if the mouse did not move and layout did not change there is no need to search; 3D panels move with the camera and must be searched every frame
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
        if not valid(target) then target = locate(mouse.screenX, mouse.screenY) end     -- Destroyed while dragging
        dgsSetHoveredElement(target)
    end
    local element = state.hovered
    local now = getTickCount()
    local hoverChanged = previousHover ~= element
    if valid(element) then
        -- DGS3 order: Hover first, then Move/Stay; the frame a new element is entered does not fire Hover
        if not hoverChanged then
            dgsTriggerEvent("onDgsMouseHover", element, now - hoverTick, outside(x, y))
        end
        if movedNow then
            stayTick, stayed = now, false
            if element.onMouseMove then element:onMouseMove(x, y) end
            local parent = element.parent       -- Tables need to know which row the mouse is on, even when hovering a button inside a cell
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

    -- DGS3 order: MouseDrag and drag-drop are triggered only after Move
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

    -- Like DGS3, do not change the cursor while the mouse button is held; compute it on the next frame after release
    if cursorTypeDirty and showing and not next(state.captured) then
        cursorTypeDirty = false
        updateCursorType()
    end
end

function dgsGetDraggedElement() return dragging and dragging[1] end

addEventHandler("onClientClick", root, onClick, false)
addEventHandler("onClientKey", root, onKey, false)

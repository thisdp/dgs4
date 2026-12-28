--[[
================================================================================
DGS4 drag and drop: drag some data from one element and drop it on another
================================================================================

  dgsAddDragHandler(cell, { item = 5 }, icon)              hold the cell and drag; an image follows the mouse
  addEventHandler("onDgsDrop", backpack, function(data, x, y, from) … end, false)

The data may not be known until dragging starts; call dgsSendDragNDropData in the onDgsDrag event; cancelling onDgsDrag prevents dragging.
Dragging starts after moving more than 10 pixels from the press; on release the element under the mouse receives onDgsDrop.
]]

local START = 10            -- How far to move before it counts as a drag
local pressed = {}          -- button -> mouse position on screen at press time
local started = nil         -- The drag in progress { button, which element from }
local board = nil           -- The data being dragged and the image under the mouse

function dgsSendDragNDropData(data, preview, color, offsetX, offsetY, w, h, alignX, alignY)
    board = { data = data, preview = preview or nil, color = color or 0xAAFFFFFF, x = offsetX or 0, y = offsetY or 0,
        w = w or 20, h = h or 20, alignX = alignX or "center", alignY = alignY or "center" }
    return true
end

function dgsRetrieveDragNDropData(keep)
    if not board then return nil end
    local data = board.data
    if not keep then board = nil end
    return data
end

function dgsIsDragNDropData() return board ~= nil end

-- ==================== Called by input.lua; coordinates are all screen coordinates ====================

function dgsDragPressed(button, x, y) pressed[button] = { x, y } end

function dgsDragMoved(element, button, x, y)
    local from = pressed[button]
    if started or not from or (from[1] - x) ^ 2 + (from[2] - y) ^ 2 <= START * START then return end
    started = { button, element }
    if not dgsTriggerEvent("onDgsDrag", element) or not element.dt.valid then return end
    local handler = element.dt.dragHandler
    if handler then dgsSendDragNDropData(unpack(handler, 1, 9)) end
end

function dgsDragReleased(button, target, x, y)
    pressed[button] = nil
    if not started or started[1] ~= button then return end
    local source = started[2]
    started = nil
    if not board then return end
    local data = dgsRetrieveDragNDropData()
    if target and target.dt.valid then
        dgsTriggerEvent("onDgsDrop", target, data, x, y, source.dt.valid and source.dt.element or nil)
    end
end

function dgsDragCancelled() pressed, started, board = {}, nil, nil end

-- Draw above all UI
function dgsDrawDragPreview()
    if not board or not gCursorShowing then return end
    local mouse, w, h = gInputState.mousePos, board.w, board.h
    local x, y = mouse.screenX + board.x, mouse.screenY + board.y
    if board.alignX == "right" then x = x - w elseif board.alignX == "center" then x = x - w / 2 end
    if board.alignY == "bottom" then y = y - h elseif board.alignY == "center" then y = y - h / 2 end
    dgsDrawFill(board.preview, x, y, w, h, board.color, true)
end

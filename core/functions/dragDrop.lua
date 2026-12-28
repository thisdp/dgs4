--[[
================================================================================
DGS4 拖放：从一个元素上拖一份数据，放到另一个元素上
================================================================================

  dgsAddDragHandler(格子, { 物品 = 5 }, 图标)              按住格子拖动，鼠标下面跟着一张图
  addEventHandler("onDgsDrop", 背包, function(data, x, y, from) … end, false)

数据要到开始拖的时候才知道，就在 onDgsDrag 事件里调用 dgsSendDragNDropData；取消 onDgsDrag 就不能拖。
拖动从按下以后移动超过 10 像素算起；松开时鼠标下面的元素收到 onDgsDrop。
]]

local START = 10            -- 移动多远才算拖
local pressed = {}          -- 按钮 → 按下时鼠标在屏幕上的位置
local started = nil         -- 正在拖的 { 按钮, 从哪个元素 }
local board = nil           -- 拖着的数据和鼠标下面的图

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

-- ==================== 由 input.lua 调用，坐标都是屏幕坐标 ====================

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

-- 画在所有界面上面
function dgsDrawDragPreview()
    if not board or not gCursorShowing then return end
    local mouse, w, h = gInputState.mousePos, board.w, board.h
    local x, y = mouse.screenX + board.x, mouse.screenY + board.y
    if board.alignX == "right" then x = x - w elseif board.alignX == "center" then x = x - w / 2 end
    if board.alignY == "bottom" then y = y - h elseif board.alignY == "center" then y = y - h / 2 end
    dgsDrawFill(board.preview, x, y, w, h, board.color, true)
end

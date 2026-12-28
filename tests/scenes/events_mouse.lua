-- 鼠标、光标事件：DGS3 和 DGS4 跑同一份场景，记录每个事件的次数、参数、顺序。
-- 只监听 DGS3 utility.lua 里公开的 19 个鼠标/光标事件；生命周期事件在别的场景。
showCursor(true)
local WATCH = {
    "onDgsCursorTypeChange", "onDgsCursorStateChange",
    "onDgsMouseEnter", "onDgsMouseLeave", "onDgsMouseMove", "onDgsMouseHover",
    "onDgsMouseStay", "onDgsMouseWheel", "onDgsMousePreClick",
    "onDgsMouseClick", "onDgsMouseClickDown", "onDgsMouseClickUp",
    "onDgsMouseDown", "onDgsMouseUp",
    "onDgsMouseDoubleClick", "onDgsMouseDoubleClickDown", "onDgsMouseDoubleClickUp",
    "onDgsMouseMultiClick", "onDgsMouseDrag",
}
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
local names = {}
local function named(e, n) if isElement(e) then names[e] = n end return e end

local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. (names[v] or tostring(dgsGetType(v) or getElementType(v))) .. ">"
    elseif t == "table" then return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[i] = type(v) .. ":" .. value(v)
    end
    local name = isElement(src) and (names[src] or tostring(dgsGetType(src) or getElementType(src))) or type(src)
    return "src=" .. name .. " args=" .. table.concat(parts, ",")
end

local counts, sigs, order = {}, {}, {}
local function reset() counts, sigs, order = {}, {}, {} end
for _, ev in ipairs(WATCH) do
    addEventHandler(ev, root, function(...)
        counts[ev] = (counts[ev] or 0) + 1
        local sig = signature(source, ...)
        local map = sigs[ev]
        if not map then map = {}; sigs[ev] = map end
        map[sig] = (map[sig] or 0) + 1
        order[#order + 1] = SHORT[ev]
    end)
end
local function report(name)
    local parts = {}
    for _, ev in ipairs(WATCH) do
        local map = sigs[ev]
        if map then
            local list = {}
            for sig, n in pairs(map) do list[#list + 1] = { sig, n } end
            table.sort(list, function(a, b) return a[1] < b[1] end)
            for _, item in ipairs(list) do
                parts[#parts + 1] = SHORT[ev] .. "×" .. item[2] .. "{" .. item[1] .. "}"
            end
        end
    end
    note(name, table.concat(parts, "; "))
    -- 连续相同的事件合并成 名字×次数
    local runs = {}
    for i = 1, #order do
        local r = runs[#runs]
        if r and r[1] == order[i] then r[2] = r[2] + 1 else runs[#runs + 1] = { order[i], 1 } end
    end
    local text = {}
    for i, r in ipairs(runs) do text[i] = r[2] > 1 and (r[1] .. "×" .. r[2]) or r[1] end
    note(name .. " order", table.concat(text, " "))
end

local btn = named(dgsCreateButton(100, 100, 200, 100, "Mouse", false), "btn")
local btn2 = named(dgsCreateButton(400, 100, 100, 60, "Mouse2", false), "btn2")
Sim.step(3)
reset()

-- 1) 进入元素
Sim.move(150, 150) Sim.step(1) report("enter")
-- 2) 在元素内移动
reset() Sim.move(160, 150) Sim.step(1) report("move")
-- 3) 停在元素上（悬停）
reset() Sim.step(2) report("hover")
-- 4) 停够时间（MouseStay 默认 1000ms）
reset() Sim.step(70) report("stay")
-- 5) 滚轮
reset() Sim.wheel(false, 1) report("wheel down")
reset() Sim.wheel(true, 1) report("wheel up")
-- 6) 单击（按下、松开）
local function wait(turn) Sim.step(20) reset() end
wait()
Sim.click(150, 150) report("click")
-- 7) 连击：间隔 250ms 内再点一次
wait()
Sim.click(150, 150) report("one")
Sim.click(150, 150) report("two")
-- 8) 三次连击，MultiClick 计数继续
Sim.click(150, 150) report("three")
-- 9) 按住拖动
wait()
Sim.move(150, 150) Sim.step(1) Sim.mouse("left", "down") Sim.step(1)
Sim.move(175, 160) Sim.step(1) report("drag start")
Sim.move(180, 165) Sim.step(1) Sim.mouse("left", "up") Sim.step(1) report("drag end")
-- 10) 从一个元素移到另一个元素，再移回：Enter/Leave 的第三个参数
Sim.move(150, 150) Sim.step(1)
reset() Sim.move(450, 130) Sim.step(1) report("leave to another element")
reset() Sim.move(150, 150) Sim.step(1) report("enter from another element")
reset() Sim.move(500, 500) Sim.step(1) report("leave")
-- 11) 光标显示状态变化（先藏再显示）
showCursor(false) Sim.step(2) report("cursor hidden")
showCursor(true) Sim.step(2) report("cursor shown")
-- 12) 光标类型：进入按钮是 pointer，移开是 arrow
reset() Sim.move(150, 150) Sim.step(2) report("cursor over button")
reset() Sim.move(500, 500) Sim.step(2) report("cursor off button")

-- 13) cancelEvent 能不能拦住 onDgsMousePreClick 后面的点击
reset()
local cancelPre = function() cancelEvent() end
addEventHandler("onDgsMousePreClick", root, cancelPre)
Sim.click(150, 150) report("preclick cancelled")
removeEventHandler("onDgsMousePreClick", root, cancelPre)

-- 14) cancelEvent 能不能拦住 onDgsDrag 后的拖放数据
wait()
Sim.move(150, 150) Sim.step(1)
local dragCancelled = function() cancelEvent() end
addEventHandler("onDgsDrag", root, dragCancelled)
Sim.mouse("left", "down") Sim.step(1) Sim.move(175, 160) Sim.step(1)
note("drag data without handler", tostring(dgsIsDragNDropData()))
Sim.mouse("left", "up") Sim.step(1)
removeEventHandler("onDgsDrag", root, dragCancelled)
dgsAddDragHandler(btn, { "payload" })
wait()
Sim.move(150, 150) Sim.step(1)
addEventHandler("onDgsDrag", root, dragCancelled)
Sim.mouse("left", "down") Sim.step(1) Sim.move(175, 160) Sim.step(1)
local cancelled, data = dgsIsDragNDropData(), dgsRetrieveDragNDropData(true)
Sim.mouse("left", "up") Sim.step(1) report("drag cancelled")
removeEventHandler("onDgsDrag", root, dragCancelled)
note("drag data when onDgsDrag cancelled", tostring(cancelled), type(data))
dgsRemoveDragHandler(btn)
note("errors", Sim.errors or 0)

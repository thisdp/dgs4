-- 生命周期、几何、滚动、焦点、动画、窗口、翻译表事件：两版同一份场景。
showCursor(true)
local WATCH = {
    "onDgsCreate", "onDgsDestroy", "onDgsStart", "onDgsPluginCreate",
    "onDgsPositionChange", "onDgsSizeChange", "onDgsTextChange", "onDgsPropertyChange",
    "onDgsElementMove", "onDgsElementSize", "onDgsElementEnter", "onDgsElementLeave",
    "onDgsElementScroll", "onDgsFocus", "onDgsBlur",
    "onDgsPreRender", "onDgsRender", "onDgsElementRender",
    "onDgsStopMoving", "onDgsStopSizing", "onDgsStopAlphaing", "onDgsStopAniming",
    "onDgsWindowClose", "onDgsTranslationTableChange",
}
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. tostring(dgsGetType(v) or getElementType(v)) .. ">"
    elseif t == "table" then return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...) parts[i] = type(v) .. ":" .. value(v) end
    local name = isElement(src) and tostring(dgsGetType(src) or getElementType(src)) or type(src)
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

-- 准备一些元素（这些创建事件不计入）
local lab = dgsCreateLabel(400, 300, 150, 30, "label", false)
local pane = dgsCreateScrollPane(600, 20, 200, 120, false)
for i = 1, 8 do dgsCreateButton(0, (i - 1) * 50, 180, 44, "row " .. i, false, pane) end
local grid = dgsCreateGridList(650, 200, 220, 140, false)
dgsGridListAddColumn(grid, "Name", 0.8)
for i = 1, 30 do dgsGridListAddRow(grid, "row " .. i) end
local enterEl = dgsCreateButton(100, 450, 150, 60, "enter", false)
local anim = dgsCreateButton(300, 420, 100, 40, "anim", false)
local win = dgsCreateWindow(100, 100, 300, 200, "W", false)
Sim.step(5)
reset()

-- 1) 创建：普通标签和带内部滚动条的滚动面板
local lab2 = dgsCreateLabel(400, 340, 150, 30, "label2", false)
report("create label")
reset()
local pane2 = dgsCreateScrollPane(600, 150, 150, 80, false)
report("create scrollpane")
reset()
local rim = dgsCreateRemoteImage()
report("create plugin")
reset()

-- 2) DGS 资源启动（再触发一次资源开始事件，DGS 自己会发 onDgsStart）
local dgsRes = getResourceFromName("dgs")
local dgsRoot = getResourceRootElement(dgsRes)
triggerEvent("onClientResourceStart", dgsRoot, dgsRes)
report("dgs resource start")
reset()

-- 3) 位置、大小、文字、属性
dgsSetPosition(lab, 200, 150, false) Sim.step(2) report("position")
reset()
dgsSetSize(lab, 120, 40, false) Sim.step(2) report("size")
reset()
dgsSetText(lab, "hello") Sim.step(1) report("text")
reset()
dgsAddPropertyListener(lab, "text") dgsSetProperty(lab, "text", "prop") Sim.step(1)
report("property")
dgsRemovePropertyListener(lab, "text")
reset()

-- 4) 元素渲染事件：打开 renderEventCall 后每帧触发
reset()
dgsSetProperty(lab, "renderEventCall", true) Sim.step(2) report("element render")
dgsSetProperty(lab, "renderEventCall", false) Sim.step(1)
reset()

-- 5) 每帧的 Render / PreRender
Sim.step(3) report("three frames")
reset()

-- 6) 元素进入、离开：DGS3 要打开 enableFullEnterLeaveCheck
dgsSetProperty(enterEl, "enableFullEnterLeaveCheck", true)
Sim.step(2) reset()
Sim.move(150, 470) Sim.step(2) report("element enter")
reset() Sim.move(50, 50) Sim.step(2) report("element leave")
-- 关掉，避免 DGS3 的全局命中标记让后面的其它元素多报 ElementEnter（DGS3 自己的问题）
dgsSetProperty(enterEl, "enableFullEnterLeaveCheck", false)
Sim.step(2) reset()

-- 7) 焦点：点击获得、点击别处失去，以及函数调用
local a = dgsCreateButton(50, 50, 100, 40, "A", false)
local b = dgsCreateButton(170, 50, 100, 40, "B", false)
Sim.step(2) reset()
Sim.click(80, 70) Sim.step(2) report("click A")
reset() Sim.click(200, 70) Sim.step(2) report("click B")
reset() Sim.click(500, 500) Sim.step(2) report("click empty")
reset() dgsFocus(a) Sim.step(1) report("call focus")
reset() dgsBlur(a) Sim.step(1) report("call blur")
reset()
-- 子元素在窗口里：焦点链上的父窗口也会收到 Focus/Blur
local fwin = dgsCreateWindow(300, 220, 200, 120, "focusWin", false)
local fbtn = dgsCreateButton(10, 40, 100, 30, "focusBtn", false, fwin)
Sim.step(2) reset()
Sim.click(360, 275) Sim.step(2) report("focus child in window")
reset() Sim.click(520, 400) Sim.step(2) report("blur child in window")
reset() dgsFocus(fbtn) Sim.step(1) report("call focus child")
reset() dgsBlur(fbtn) Sim.step(1) report("call blur child")
reset()

-- 8) 拖动窗口标题、拉窗口边
Sim.move(150, 110) Sim.step(1) Sim.mouse("left", "down") Sim.step(1)
Sim.move(160, 120) Sim.step(1) Sim.mouse("left", "up") Sim.step(1)
report("window drag")
local wx, wy = dgsGetPosition(win, false)
local ww, wh = dgsGetSize(win, false)
reset()
Sim.move(wx + ww - 1, wy + wh - 1) Sim.step(1) Sim.mouse("left", "down") Sim.step(1)
Sim.move(wx + ww + 29, wy + wh + 19) Sim.step(1) Sim.mouse("left", "up") Sim.step(1)
report("window resize")
reset()

-- 9) 滚动：滚动面板（滚轮和直接移动滚动条）、表格
Sim.move(700, 80) Sim.step(2) Sim.wheel(false, 2) Sim.step(3) report("scrollpane wheel")
local bars = dgsScrollPaneGetScrollBar(pane)
reset() dgsScrollBarSetScrollPosition(bars[2], 5, true) Sim.step(2) report("scrollbar set")
reset() Sim.move(750, 270) Sim.step(2) Sim.wheel(false, 2) Sim.step(3) report("gridlist wheel")
reset()

-- 10) 翻译表
dgsSetTranslationTable("event-test", { hello = "world" }) Sim.step(1) report("translation")
reset()

-- 11) 动画：移动、改大小、透明度
local animID = dgsMoveTo(anim, 320, 440, false, "Linear", 50)
Sim.step(6) report("move animation")
reset()
local sizeID = dgsSizeTo(anim, 120, 50, false, "Linear", 50)
Sim.step(6) report("size animation")
reset()
local alphaID = dgsAlphaTo(anim, 0.5, "Linear", 50)
Sim.step(6) report("alpha animation")
reset()

-- 12) 窗口关闭：取消能不能拦住
local win2 = dgsCreateWindow(450, 300, 200, 150, "close", false)
Sim.step(2) reset()
local keep = function() cancelEvent() end
addEventHandler("onDgsWindowClose", win2, keep)
dgsCloseWindow(win2) Sim.step(1)
note("window kept when close cancelled", tostring(isElement(win2)))
removeEventHandler("onDgsWindowClose", win2, keep)
report("window close cancelled")
reset()
dgsCloseWindow(win2) Sim.step(1)
note("window closed", tostring(isElement(win2)))
report("window close")
reset()

-- 13) 销毁
destroyElement(lab2) Sim.step(1) report("destroy")
reset()
note("errors", Sim.errors or 0, "animation ids", animID, sizeID, alphaID)

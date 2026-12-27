--[[
================================================================================
DGS4 测试入口（唯一测试文件）
================================================================================

用法（资源根目录）：

  lua5.1.exe tests/test.lua            -- 断言：文本 + 布局
  lua5.1.exe tests/test.lua compile    -- 宏展开 + 语法检查（全部组件）
  lua5.1.exe tests/test.lua bench      -- OOP vs POP 基准

tests/MTAShell.lua 是 MTA 兼容壳（dx/元素打桩），没有 MTA 函数时自动加载。
================================================================================
]]

-- 没有 MTA 函数（fileOpen/dxDrawText）时，先用 io 载入 MTA 兼容壳；
-- 壳里提供 fileExists/fileOpen/fileGetContents/fileClose 等最小实现。
if not fileOpen or not dxDrawText then
    local f = assert(io.open("tests/MTAShell.lua", "rb"))
    local src = f:read("*a")
    f:close()
    assert(loadstring(src, "@tests/MTAShell.lua"))()
end

-- 与 MTA/bootloader 一致：fileOpen + fileGetContents + loadstring，不用 dofile
local function runFile(path)
    local fh = assert(fileOpen(path), "missing " .. path)
    local src = fileGetContents(fh)
    fileClose(fh)
    local chunk, err = loadstring(src, "@" .. path)
    if not chunk then error(path .. ": " .. tostring(err)) end
    return chunk()
end

local mode = (arg and arg[1]) or "assert"

if mode == "compile" then
--[[
对 dgsComponents.xml 里登记的每个脚本做"宏展开 + 语法检查"。
不执行组件（执行顺序有依赖），只保证：文件存在、宏能展开、能 loadstring。

用法（资源根目录）：
  lua5.1.exe tests/test.lua compile
]]

runFile("preprocessor/preprocessor.lua")

local function run(path)
    local fh = assert(fileOpen(path), "missing " .. path)
    local src = fileGetContents(fh)
    fileClose(fh)
    local ok, replaced = pcall(macroReplace, src)
    if not ok then error("macroReplace " .. path .. ": " .. tostring(replaced)) end
    local chunk, err = loadstring(replaced, "@" .. path)
    if not chunk then error("syntax " .. path .. ": " .. tostring(err)) end
    chunk()
end

-- 宏定义来源（这两个文件只展开一次：重复展开会把 define 里的宏声明也展开）
local seen = { ["utils/utils.lua"] = true, ["core/functions/macroDefs.lua"] = true }
run("utils/utils.lua")
run("core/functions/macroDefs.lua")

local files = {}
local xml = assert(fileOpen("dgsComponents.xml"))
local content = fileGetContents(xml)
fileClose(xml)
for src in content:gmatch('<script%s+src="([^"]+)"') do
    if not seen[src] then
        seen[src] = true
        files[#files + 1] = src
    end
end

local okCount, failCount = 0, 0
for _, path in ipairs(files) do
    local f = fileExists(path) and fileOpen(path)
    if not f then
        io.write("MISSING  " .. path .. "\n")
        failCount = failCount + 1
    else
        local src = fileGetContents(f)
        fileClose(f)
        local ok, replaced = pcall(macroReplace, src)
        if ok then
            local before = select(2, src:gsub("\n", ""))
            local after = select(2, replaced:gsub("\n", ""))
            if before ~= after then
                io.write("LINE     " .. path .. ": " .. before .. " -> " .. after .. "\n")
                failCount = failCount + 1
                ok = false
            end
        end
        if not ok then
            io.write("MACRO    " .. path .. ": " .. tostring(replaced) .. "\n")
            failCount = failCount + 1
        else
            local chunk, err = loadstring(replaced, "@" .. path)
            if not chunk then
                io.write("SYNTAX   " .. path .. ": " .. tostring(err) .. "\n")
                failCount = failCount + 1
            else
                okCount = okCount + 1
            end
        end
    end
end

io.write(string.format("\n%d files ok, %d failed (of %d)\n", okCount, failCount, #files))
if failCount > 0 then os.exit(1) end

elseif mode == "bench" then
--[[
================================================================================
OOP vs POP 性能/内存基准（Lua 5.1，与 MTA 的脚本 VM 同族）
================================================================================

只测"每次调用/每个对象"的固定开销 —— 也就是 OOP 和函数式写法真正有差别
的部分。渲染本身的 dxDrawText/dxDrawImage 开销远大于任何派发方式，不在
这里比较。

运行（资源根目录）：
  lua5.1.exe tests/test.lua bench
================================================================================
]]

runFile("core/functions/classlib.lua")

local clock = os.clock
local gc = collectgarbage

local function bench(name, iterations, fn)
    -- 预热（让解释器/缓存进入稳定状态）
    for _ = 1, math.floor(iterations / 10) do fn() end
    gc("collect")
    local t0 = clock()
    for _ = 1, iterations do fn() end
    local dt = clock() - t0
    local ns = dt * 1e9 / iterations
    io.write(string.format("%-46s %8.1f ns/op   (%.2fs / %d)\n", name, ns, dt, iterations))
    return ns
end

--------------------------------------------------------------------------------
-- 类定义
--------------------------------------------------------------------------------

class "BenchElement" {
    BenchElement = function(self)
        self.dt = { type = "bench", x = 0, y = 0, w = 10, h = 10 }
    end,
    update = function(self)
        self.dt.x = self.dt.x + 1
        return self.dt.x
    end,
    render = function(self) return self.dt.w end,
    hitTest = function(self, mx, my)
        local dt = self.dt
        return mx >= dt.x and mx <= dt.x + dt.w and my >= dt.y and my <= dt.y + dt.h
    end,
}

-- 纯 table + 自由函数（POP 风格）
local function popUpdate(e)
    e.dt.x = e.dt.x + 1
    return e.dt.x
end

local function popRender(e) return e.dt.w end

local function popHitTest(e, mx, my)
    local dt = e.dt
    return mx >= dt.x and mx <= dt.x + dt.w and my >= dt.y and my <= dt.y + dt.h
end

local N = 3000000

local obj = BenchElement()
local popObj = { dt = { type = "bench", x = 0, y = 0, w = 10, h = 10 } }
local ownFn = { dt = { x = 0 }, update = popUpdate }
local extracted = obj.update

--------------------------------------------------------------------------------
-- 1. 调用派发
--------------------------------------------------------------------------------

io.write("\n[调用派发]  N = " .. N .. "\n")

bench("A 方法调用 obj:update()（元表 __index）", N, function() obj:update() end)
bench("B 显式 obj.update(obj)（仍需 __index 查找）", N, function() obj.update(obj) end)
bench("C 先取出方法 local m=obj.update; m(obj)", N, function() extracted(obj) end)
bench("D 实例自身字段 obj.update(obj)（无元表）", N, function() ownFn.update(ownFn) end)
bench("E 自由函数 popUpdate(obj)（POP）", N, function() popUpdate(obj) end)
bench("F 自由函数 + 局部化 upvalue", N, function() popUpdate(popObj) end)

--------------------------------------------------------------------------------
-- 2. 字段访问
--------------------------------------------------------------------------------

io.write("\n[字段访问]  N = " .. N .. "\n")

local classFieldObj = BenchElement()
classFieldObj.dt.w = 42

bench("G obj.dt（普通字段）", N, function() return obj.dt end)
bench("H obj.update（沿 __index 取方法）", N, function() return obj.update end)
bench("I obj.dt.w（两级字段）", N, function() return obj.dt.w end)
bench("J obj.dt.w + 算术", N, function() return obj.dt.w + 1 end)

--------------------------------------------------------------------------------
-- 3. 内存：每个对象的固定开销
--------------------------------------------------------------------------------

io.write("\n[内存] 100000 个对象\n")

local COUNT = 100000

local function measure(name, factory)
    gc("collect"); gc("collect")
    local before = gc("count")
    local t = {}
    for i = 1, COUNT do t[i] = factory(i) end
    gc("collect"); gc("collect")
    local after = gc("count")
    io.write(string.format("%-46s %8.1f B/obj\n", name, (after - before) * 1024 / COUNT))
    t = nil
    gc("collect"); gc("collect")
end

measure("K 纯 table {dt=...}", function(i)
    return { dt = { type = "b", x = i, y = 0, w = 10, h = 10 } }
end)

measure("L classlib 实例（共享元表，现状）", function(i)
    local e = BenchElement()
    e.dt.x = i
    return e
end)

measure("M classlib 实例（每实例新建元表，旧写法）", function(i)
    local e = setmetatable({}, { __index = BenchElement })
    e.dt = { type = "b", x = i, y = 0, w = 10, h = 10 }
    return e
end)

measure("N classlib 实例 + customRenderers 表", function(i)
    local e = BenchElement()
    e.dt.x = i
    e.customRenderers = { preRender = nil, render = nil, postRender = nil }
    return e
end)

--------------------------------------------------------------------------------
-- 4. 每帧循环：1000 个元素 × 500 帧
--------------------------------------------------------------------------------

io.write("\n[每帧循环] 1000 元素 × 500 帧，每帧 update+render+hitTest\n")

local ELEMENTS = 1000
local FRAMES = 500

local oopList = {}
for i = 1, ELEMENTS do
    local e = BenchElement()
    e.dt.x = i
    oopList[i] = e
end

local popList = {}
for i = 1, ELEMENTS do
    popList[i] = { dt = { type = "b", x = i, y = 0, w = 10, h = 10 } }
end

local function frameOOP()
    for i = 1, ELEMENTS do
        local e = oopList[i]
        e:update()
        e:render()
        e:hitTest(5, 5)
    end
end

local function framePOP()
    for i = 1, ELEMENTS do
        local e = popList[i]
        popUpdate(e)
        popRender(e)
        popHitTest(e, 5, 5)
    end
end

local function benchFrames(name, fn)
    for _ = 1, 20 do fn() end
    gc("collect")
    local t0 = clock()
    for _ = 1, FRAMES do fn() end
    local dt = clock() - t0
    io.write(string.format("%-46s %8.2f ms/frame  (%.0f ns/element)\n",
        name, dt * 1000 / FRAMES, dt * 1e9 / (FRAMES * ELEMENTS)))
end

benchFrames("O OOP: e:update() e:render() e:hitTest()", frameOOP)
benchFrames("P POP: f(e) f(e) f(e,x,y)", framePOP)

-- 每帧临时表分配的影响（渲染循环里最容易犯的错）
local function frameAlloc()
    local tmp = {}
    for i = 1, ELEMENTS do
        local e = popList[i]
        tmp[i] = { x = e.dt.x, y = e.dt.y }
    end
end

gc("collect")
local t0 = clock()
for _ = 1, FRAMES do frameAlloc() end
io.write(string.format("%-46s %8.2f ms/frame  (每帧 %d 张临时表)\n",
    "Q 每帧分配临时表（反例）", (clock() - t0) * 1000 / FRAMES, ELEMENTS))

io.write("\n")

else
    local H = MTAShell
    H.boot()

local eq, near, truthy, test = H.eq, H.near, H.truthy, H.test
local ZWJ = dgsZWJ

--------------------------------------------------------------------------------
-- 颜色宏（0xAARRGGBB）
--------------------------------------------------------------------------------

test("color macros extract ARGB channels", function()
    local fn = assert(loadstring(macroReplace(
        "return getR(0xFF112233), getG(0xFF112233), getB(0xFF112233), getA(0xFF112233)")))
    local r, g, b, a = fn()
    eq(r, 0x11, "R")
    eq(g, 0x22, "G")
    eq(b, 0x33, "B")
    eq(a, 0xFF, "A")

    local fn2 = assert(loadstring(macroReplace("return getR(0xFFFFFFFF), getA(0xFFFFFFFF)")))
    local r2, a2 = fn2()
    eq(r2, 255, "white R")
    eq(a2, 255, "white A")
end)

--------------------------------------------------------------------------------
-- dgsText 模型
--------------------------------------------------------------------------------

test("plain string stays a string (no runs allocated)", function()
    dgsTextResetStats()
    local t = dgsText.new("Hello")
    eq(t.kind, "plain")
    eq(t:getPlain(), "Hello")
    eq(t:getRunCount(), 0, "plain 不应该有 run")
    eq(dgsTextGetStats().runs, 0, "plain 不应该分配 run")
    eq(dgsTextGetStats().parses, 0, "plain 不应该解析颜色码")
end)

test("colour codes are parsed eagerly into runs", function()
    local src = "#FF0000red#00FF00green"
    local t = dgsText.new(src)
    eq(t.kind, "rich", "颜色码不再是单独形态")
    eq(t:getRunCount(), 2, "set() 时就解析成 run")
    eq(t:getPlain(), "redgreen", "getPlain 去掉颜色码")
    eq(t:getRaw(), src, "原始串保留给 getText/序列化")
    eq(t:toColorCodedString(0xFFFFFFFF), src, "导出串仍可重建")

    local runs = t:expandRuns()
    eq(runs[1].text, "red")
    eq(runs[1].color, 0xFFFF0000)
    eq(runs[2].color, 0xFF00FF00)
end)

test("code-only prefix still collapses to one styled run", function()
    local t = dgsText.new("#FF0000Hello")
    eq(t.kind, "rich")
    eq(t:getRunCount(), 1)
    eq(t:getRun(1).color, 0xFFFF0000)
    eq(t:getPlain(), "Hello")
end)

test("single unstyled run collapses to plain", function()
    local t = dgsText.new({ { text = "Hello" } })
    eq(t.kind, "plain")
    eq(t:getPlain(), "Hello")
end)

test("rich runs merge adjacent same-style segments", function()
    local red = tocolor(255, 0, 0)
    local t = dgsText.new({
        { text = "a", color = red },
        { text = "b" },
        { text = "c", color = red },
        { text = "d", color = red },
    })
    eq(t.kind, "rich")
    eq(t:getRunCount(), 3, "a | b | cd")
    eq(t:getPlain(), "abcd")
    eq(t:toColorCodedString(0xFFFFFFFF), "#FF0000a" .. "b" .. "#FF0000cd")
end)

test("colorCoded run is expanded at model level", function()
    local t = dgsText.new({ { text = "#FF0000A#00FF00B" } })
    eq(t:getRunCount(), 2)
    eq(t:getPlain(), "AB")
end)

test("rich with per-run alpha cannot use colorCoded fast path", function()
    local t = dgsText.new({ { text = "a", color = tocolor(255, 0, 0, 128) }, { text = "b" } })
    eq(t:toColorCodedString(0xFFFFFFFF), nil)
end)

--------------------------------------------------------------------------------
-- 阿拉伯工具
--------------------------------------------------------------------------------

test("arabic detection / direction", function()
    truthy(dgsHasArabic("بسم الله الرحمن الرحيم"))
    eq(dgsHasArabic("Hello World"), false)
    eq(dgsDetectDirection("بسم"), "RTL")
    eq(dgsDetectDirection("Hello بسم"), "LTR")
    eq(dgsDetectDirection("123 بسم"), "RTL", "数字是中性，第一个强字符是阿拉伯")
end)

test("utf8 decode / length", function()
    eq(dgsUtf8Len("بسم"), 3)
    eq(dgsUtf8Len("Hello"), 5)
    local chars = dgsUtf8Decode("بسم")
    eq(#chars, 3)
    eq(chars[1].cp, 0x0628)
    eq(chars[1].s, 1)
    eq(chars[1].e, 2)
end)

test("joining types drive ZWJ decisions", function()
    truthy(dgsArabicCanJoin("ال", "رحمن"), "词内拆段要连写")
    eq(dgsArabicCanJoin("بسم ", "الله"), false, "空格边界不连写")
    eq(dgsArabicCanJoin("Hello", "عالم"), false, "拉丁/阿拉伯交界不连写")
    eq(dgsArabicCanJoin("بسم", " الله"), false, "后段以空格开头不连写")
end)

test("bidi segments: mixed latin/arabic", function()
    local segs = dgsArabicBidiSegments("price بسم 123 USD")
    eq(#segs, 3, "LTR | RTL | LTR")
    eq(segs[1].dir, "ltr")
    eq(segs[2].dir, "rtl")
    eq(segs[3].dir, "ltr")
    eq(string.sub("price بسم 123 USD", segs[3].s, segs[3].e), "USD")
end)

--------------------------------------------------------------------------------
-- 渲染器：三条路径
--------------------------------------------------------------------------------

local function newRenderer(opts)
    local tr = dgsTextRenderer(nil, opts)
    return tr
end

test("plain text renders with a single dxDrawText", function()
    local tr = newRenderer({ width = 300, height = 40 })
    tr:setRenderArea(10, 20, 300, 40)
    tr:setText("Hello World")
    tr:render(false)

    eq(tr.mode, "plain")
    eq(#H.drawCalls, 1, "plain 必须只有一次绘制")
    eq(H.drawCalls[1].text, "Hello World")
    eq(H.drawCalls[1].colorCoded, false)
    eq(H.drawCalls[1].x, 10)
    eq(H.drawCalls[1].y, 20)
end)

test("plain arabic is passed through untouched (GDI gold behaviour)", function()
    local text = "بسم الله الرحمن الرحيم"
    local tr = newRenderer({ width = 400, height = 40 })
    tr:setRenderArea(0, 0, 400, 40)
    tr:setText(text)
    tr:render(false)

    eq(#H.drawCalls, 1, "阿拉伯纯文本仍然是一次调用")
    eq(H.drawCalls[1].text, text, "不得反转/插入 ZWJ")
    eq(string.find(H.drawCalls[1].text, ZWJ, 1, true), nil, "不应有 ZWJ")
end)

test("single-colour coded string collapses to one styled draw", function()
    local tr = newRenderer({ width = 300, height = 40, clip = true })
    tr:setRenderArea(0, 0, 300, 40)
    tr:setText("#FF0000Hi there")
    tr:render(false)

    eq(tr.mode, "single", "解析后只剩一段 → 不需要排版")
    eq(#H.drawCalls, 1)
    eq(H.drawCalls[1].text, "Hi there", "颜色码已剥离")
    eq(H.drawCalls[1].colorCoded, false, "不再使用 dxDrawText 的 colorCoded")
    eq(getR(H.drawCalls[1].color), 255)
    eq(getG(H.drawCalls[1].color), 0)
end)

test("multi-colour text draws one call per run, never colorCoded", function()
    local tr = newRenderer({ width = 300, height = 40, clip = true })
    tr:setRenderArea(0, 0, 300, 40)
    tr:setText("#FF0000Hi #00FF00there")
    tr:render(false)

    eq(tr.mode, "flow", "多颜色 → 自己解析后逐段绘制")
    eq(#H.drawCalls, 2)
    for _, call in ipairs(H.drawCalls) do
        eq(call.colorCoded, false, "绝不把颜色码交给 dxDrawText")
    end
    eq(H.drawCalls[1].text, "Hi")
    eq(H.drawCalls[2].text, "there")
    eq(getR(H.drawCalls[1].color), 255)
    eq(getG(H.drawCalls[2].color), 255)
end)

test("colour-coded arabic is shaped to presentation forms", function()
    local tr = newRenderer({ width = 400, height = 40 })
    tr:setRenderArea(0, 0, 400, 40)
    -- 词内拆色：解析后是两个 run，各自整形并按视觉顺序排列
    tr:setText("#FF0000ال#00FF00رحمن")
    tr:render(false)

    eq(tr.mode, "flow")
    eq(#H.drawCalls, 2)
    for _, call in ipairs(H.drawCalls) do
        eq(call.colorCoded, false)
        eq(string.find(call.text, ZWJ, 1, true), nil, "PF 整形后不应再插入 ZWJ")
        local cps = dgsUtf8Decode(call.text)
        truthy(#cps > 0)
        for _, c in ipairs(cps) do
            truthy((c.cp >= 0xFE70 and c.cp <= 0xFEFF) or c.cp == 0x200E,
                "应为 PF 字形: " .. string.format("%04X", c.cp))
        end
    end
end)

test("color text wraps through flow layout regardless of box size", function()
    local tr = newRenderer({ width = 40, height = 80, wordBreak = true })
    tr:setRenderArea(0, 0, 40, 80)
    tr:setText("#FF0000Hello #00FF00world")
    tr:render(false)

    eq(tr.mode, "flow", "颜色码由 DGS 解析，换行也由 DGS 负责")
    truthy(#H.drawCalls >= 2, "应逐段绘制")
    for _, call in ipairs(H.drawCalls) do
        eq(call.colorCoded, false)
    end
end)

test("rich RTL runs are laid out right-to-left", function()
    local tr = newRenderer({ width = 400, height = 60 })
    tr:setRenderArea(0, 0, 400, 60)
    tr:setText({
        { text = "بسم ", color = tocolor(255, 0, 0) },
        { text = "الله ", color = tocolor(0, 255, 0), font = "default-bold" },
        { text = "الرحمن ", color = tocolor(0, 0, 255) },
        { text = "الرحيم", color = tocolor(255, 255, 0) },
    })
    tr:render(false)

    eq(tr.mode, "flow")
    eq(#H.drawCalls, 4, "4 段 = 4 次绘制")
    eq(H.drawCalls[1].text, dgsArabicShapeToPF("الرحيم"), "最左边是逻辑上最后一段")
    eq(H.drawCalls[4].text, dgsArabicShapeToPF("بسم"), "最右边是逻辑上第一段")
    truthy(H.drawCalls[1].x < H.drawCalls[2].x, "x 递增")
end)

test("mid-word style split is shaped with joining forms", function()
    local tr = newRenderer({ width = 400, height = 60 })
    tr:setRenderArea(0, 0, 400, 60)
    tr:setText({
        { text = "ال", color = tocolor(255, 200, 100) },
        { text = "رح", color = tocolor(100, 255, 100), font = "default-bold" },
        { text = "من ", color = tocolor(255, 200, 100) },
    })
    tr:render(false)

    eq(#H.drawCalls, 3)
    -- RTL 视觉顺序: "من " ← "رح" ← "ال"
    eq(H.drawCalls[1].text, dgsArabicShapeToPF("من", true, false), "最左段承接前一段的连写")
    eq(H.drawCalls[2].text, dgsArabicShapeToPF("رح", true, true), "中间段两侧都连写")
    eq(H.drawCalls[3].text, dgsArabicShapeToPF("ال", false, true), "最右段向左侧连写")
end)

test("mixed bidi line: number stays with its arabic run", function()
    local tr = newRenderer({ width = 400, height = 40 })
    tr:setRenderArea(0, 0, 400, 40)
    tr:setText({
        { text = "price ", color = tocolor(100, 200, 255) },
        { text = "بسم ", color = tocolor(255, 100, 100), font = "default-bold" },
        { text = "123 ", color = tocolor(255, 255, 100) },
        { text = "USD", color = tocolor(200, 200, 200) },
    })
    tr:render(false)

    eq(tr.mode, "flow")
    eq(H.drawCalls[1].text, "price", "LTR 段保持最左")
    eq(H.drawCalls[4].text, "USD", "最后的 LTR 段在最右")
    eq(H.drawCalls[2].text, "123", "RTL 组内逆序: 数字在阿拉伯词左边")
    eq(H.drawCalls[3].text, dgsArabicShapeToPF("بسم"))
end)

test("right alignment offsets the line", function()
    local tr = newRenderer({ width = 100, height = 20, alignX = "right" })
    tr:setRenderArea(0, 0, 100, 20)
    tr:setText({ { text = "AB" }, { text = "CD", color = tocolor(255, 0, 0), font = "default-bold" } })
    tr:render(false)

    eq(tr.mode, "flow")
    local lineW = H.textWidth("AB") + H.textWidth("CD")
    near(H.drawCalls[1].x, 100 - lineW, 0.01, "右对齐起点")
    near(H.drawCalls[2].x, 100 - lineW + H.textWidth("AB"), 0.01)
end)

test("plain layout is not rebuilt every frame", function()
    local tr = newRenderer({ width = 300, height = 40 })
    tr:setRenderArea(0, 0, 300, 40)
    tr:setText("Hello")
    tr:render(false)
    eq(tr.dirty, false, "首帧后布局应干净")
    tr:render(false)
    eq(#H.drawCalls, 2, "每帧仍只画一次")
    tr:setRenderArea(0, 0, 200, 40)
    eq(tr.dirty, true, "改区域后需要重新布局")
end)

test("wordBreak plain text reports wrapped content height", function()
    local tr = newRenderer({ width = 30, height = 100, wordBreak = true })
    tr:setRenderArea(0, 0, 30, 100)
    tr:setText("aaa bbb ccc")
    tr:render(false)
    local w, h = tr:getContentSize()
    truthy(h > 15, "换行后高度应大于一行")
end)

--------------------------------------------------------------------------------
-- 内存：文本不再创建 MTA Element
--------------------------------------------------------------------------------

test("labels do not create MTA elements for text", function()
    dgsTextResetStats()
    local before = H.elementCount
    local labels = {}
    for i = 1, 20 do
        labels[i] = dgsLabel(nil, 0, 0, 120, 24, "Hello")
    end
    eq(H.elementCount - before, 20, "每个 label 只应有自己的 1 个元素")
    eq(dgsTextGetStats().runs, 0, "纯文本标签不应分配 run")
    for i = 1, #labels do labels[i]:destroy() end
    eq(H.elementCount, before, "销毁后元素计数回到原点")
end)

test("rich label allocates runs but no elements", function()
    local before = H.elementCount
    local label = dgsLabel(nil, 0, 0, 200, 40, {
        { text = "A", color = tocolor(255, 0, 0) },
        { text = "B", font = "default-bold" },
    })
    eq(H.elementCount - before, 1, "富文本也不额外创建元素")
    eq(label:getTextData():getRunCount(), 2)
    label:destroy()
end)

test("label colour change after setText applies", function()
    local label = dgsLabel(nil, 0, 0, 200, 40, "Hello")
    label:setTextColor(tocolor(255, 0, 0))
    label:update()
    label:render()
    eq(#H.drawCalls, 1)
    eq(getR(H.drawCalls[1].color), 255, "R")
    eq(getG(H.drawCalls[1].color), 0, "G")
    eq(getB(H.drawCalls[1].color), 0, "B")
    label:destroy()
end)

test("label transparency multiplies alpha", function()
    local label = dgsLabel(nil, 0, 0, 200, 40, "Hello")
    label:setTransparent(0.5)
    label:update()
    label:render()
    eq(getA(H.drawCalls[1].color), 127, "alpha 255*0.5 向下取整")
    label:destroy()
end)

test("button rich text renders and follows font changes", function()
    local btn = dgsButton(nil, 0, 0, 200, 40, "بسم الله")
    btn:update()
    btn:render()
    eq(#H.drawCalls, 1, "纯文本按钮一次绘制")

    btn:setText({
        { text = "بسم ", color = tocolor(255, 100, 100) },
        { text = "الله", color = tocolor(100, 255, 100), font = "default-bold" },
    })
    btn:render()
    eq(btn:getTextRenderer().mode, "flow", "多字体走 flow")
    eq(#H.drawCalls, 3, "1（第一次）+ 2 段")
    btn:destroy()
end)

test("coded string keeps base colour before first code", function()
    local t = dgsText.new({ { text = "a" }, { text = "b", color = tocolor(255, 0, 0) } })
    eq(t:toColorCodedString(0xFFFFFFFF), "a#FF0000b")
end)

--------------------------------------------------------------------------------
-- 离屏缓存 / 阴影
--------------------------------------------------------------------------------

test("text with shadow forces RT cache", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setRenderArea(10, 10, 200, 40)
    tr:setTextShadow({ 2, 2, 0, tocolor(0, 0, 0, 180) })
    tr:setText("Hello")
    tr:render(false)

    eq(tr.mode, "plain")
    -- 新架构：剪影进 RT + 正文直接绘制
    eq(#H.drawCalls, 2, "剪影 + 正文")
    local targeted = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then targeted = targeted + 1 end
    end
    eq(targeted, 1, "剪影一次进 RT")
    eq(#H.drawImages, 0, "headless 无 shader 时不生成阴影层")

    local beforeTargets = targeted
    tr:render(false)
    local afterTargets = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then afterTargets = afterTargets + 1 end
    end
    eq(afterTargets, beforeTargets, "阴影不重复构建")
end)

test("blurred text shadow bakes offset copies into the cache", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setRenderArea(0, 0, 200, 40)
    tr:setTextShadow({ 3, 3, 4, tocolor(0, 0, 0, 180) })
    tr:setText("Hello")
    tr:render(false)

    -- 1 次剪影 + 1 次正文
    eq(#H.drawCalls, 2, "剪影 + 正文")
    local targeted = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then targeted = targeted + 1 end
    end
    eq(targeted, 1, "剪影一次")

    tr:render(false)
    local afterTargets = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then afterTargets = afterTargets + 1 end
    end
    eq(afterTargets, targeted, "阴影不重复构建")
end)

test("plain text without shadow is not cached even when enabled", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setCacheEnabled(true)
    tr:setRenderArea(0, 0, 200, 40)
    tr:setText("Hello")
    tr:render(false)

    eq(#H.drawCalls, 1, "单次绘制没有缓存价值")
    eq(#H.drawImages, 0)
end)

test("multi-run text uses cache when enabled and invalidates on setText", function()
    local tr = newRenderer({ width = 300, height = 40 })
    tr:setCacheEnabled(true)
    tr:setRenderArea(0, 0, 300, 40)
    tr:setText({
        { text = "a", color = tocolor(255, 0, 0) },
        { text = "b", font = "default-bold" },
    })
    tr:render(false)

    eq(#H.drawCalls, 2, "两段都画进缓存")
    for _, call in ipairs(H.drawCalls) do truthy(call.target ~= nil) end

    tr:render(false)
    eq(#H.drawCalls, 2, "命中缓存后不再画文本")

    tr:setText("changed")
    tr:render(false)
    eq(#H.drawCalls, 3, "setText 后重建缓存")
end)

test("text cache releases its render target on destroy", function()
    local before = dgsTextCache.getCount()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setCacheEnabled(true)
    tr:setRenderArea(0, 0, 200, 40)
    tr:setText({ { text = "a", color = tocolor(255, 0, 0) }, { text = "b" } })
    tr:render(false)
    truthy(dgsTextCache.getCount() >= before + 1, "应创建缓存")
    tr:destroy()
    eq(dgsTextCache.getCount(), before, "销毁后释放")
end)

--------------------------------------------------------------------------------
-- 元素 box-shadow
--------------------------------------------------------------------------------

test("box-shadow without blur draws an offset rounded rect", function()
    local el = dgsLabel(nil, 0, 0, 100, 50)
    el.dt.boxShadow = { 2, 3, 0, 0, tocolor(0, 0, 0, 160) }
    el.dt.borderRadius = 8

    local drew = dgsElementShadow.draw(el, 10, 20, 100, 50)
    eq(drew, true)
    truthy(#H.rects >= 1, "应有矩形")
    eq(H.rects[1].target, nil, "无模糊时直接画到屏幕")
    eq(#H.circles, 4, "圆角由 4 个 1/4 圆组成")
    el:destroy()
end)

test("blurred box-shadow caches its blurred texture", function()
    dgsBlur.mode = "mip"
    local el = dgsLabel(nil, 0, 0, 120, 60)
    el.dt.boxShadow = { 0, 4, 6, 0, tocolor(0, 0, 0, 180) }
    el.dt.borderRadius = 10

    dgsElementShadow.draw(el, 0, 0, 120, 60)
    eq(#H.drawImages >= 1, true, "模糊结果应贴图")
    local rtDraws = 0
    for _, rect in ipairs(H.rects) do
        if rect.target ~= nil then rtDraws = rtDraws + 1 end
    end
    truthy(rtDraws > 0, "剪影应画进 RT")

    -- 第二次命中缓存：只贴图，不再重建
    local imagesBefore = #H.drawImages
    local rectsBefore = #H.rects
    dgsElementShadow.draw(el, 0, 0, 120, 60)
    eq(#H.rects, rectsBefore, "不应重画剪影")
    eq(#H.drawImages, imagesBefore + 1, "每帧只贴一次")
    el:destroy()
end)

test("inset box-shadow is built and cached", function()
    local el = dgsLabel(nil, 0, 0, 80, 40)
    el.dt.boxShadow = "inset 0 0 4px 2px #000"

    eq(dgsElementShadow.draw(el, 0, 0, 80, 40), true)
    truthy(#H.drawImages >= 1, "内阴影应贴图")

    local images = #H.drawImages
    dgsElementShadow.draw(el, 0, 0, 80, 40)
    eq(#H.drawImages, images + 1, "第二次命中缓存只贴图")
    el:destroy()
end)

test("CSS box-shadow string parses multiple shadows", function()
    local el = dgsLabel(nil, 0, 0, 100, 50)
    el.dt.boxShadow = "0 4px 12px 2px rgba(0,0,0,0.4), inset 0 0 0 1px #fff"
    eq(dgsElementShadow.draw(el, 0, 0, 100, 50), true)
    truthy(#H.drawImages + #H.rects > 0)
    el:destroy()
end)

test("shadow value parser follows CSS syntax", function()
    local text = dgsTextShadow.parseText("2px 2px 4px #000, 0 0 8px rgba(255,0,0,.5)")
    eq(#text, 2)
    eq(text[1].x, 2); eq(text[1].y, 2); eq(text[1].blur, 4)
    eq(text[1].color, 0xFF000000)
    eq(text[2].blur, 8)
    eq(text[2].color, 0x80FF0000, "rgba alpha 0.5")

    -- 颜色必须按 0xAARRGGBB 解析（曾把 R/B 写反，红阴影显示成蓝色）
    eq(dgsTextShadow.parseColor("#FF6464"), 0xFFFF6464)
    eq(dgsTextShadow.parseColor("#FF646480"), 0x80FF6464, "#RRGGBBAA 的 alpha 在最后")
    eq(dgsTextShadow.parseColor("rgba(255,80,80,.95)"), 0xF2FF5050)
    eq(dgsTextShadow.parseColor("rgba(255,80,80,242)"), 0xFFFF5050, "CSS alpha > 1 被 clamp 到 1")
    eq(dgsTextShadow.parseColor("tocolor(255,80,80,242)"), 0xF2FF5050, "tocolor alpha 0~255")
    eq(dgsTextShadow.parseColor("rgba(100%,31%,31%,.95)"), 0xF2FF4F4F, "通道也支持百分比")
    eq(dgsTextShadow.parseColor("rgba(255,80,80,95%)"), 0xF2FF5050, "alpha 允许百分比")
    eq(dgsTextShadow.parseBox("0 10px 24px 4px rgba(255,80,80,.95)")[1].color, 0xF2FF5050)

    local box = dgsTextShadow.parseBox("inset 0 4px 12px 2px rgba(0,0,0,0.4)")
    eq(#box, 1)
    eq(box[1].inset, true)
    eq(box[1].blur, 12)
    eq(box[1].spread, 2)
end)

test("multiple text-shadows follow CSS syntax", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setRenderArea(0, 0, 200, 40)
    tr:setTextShadow("1px 1px 2px #000, 0 0 6px #f00")
    tr:setText("Hi")
    tr:render(false)

    local shadowList = tr:getTextShadow()
    eq(#shadowList, 2, "两条阴影")
    -- 新架构：每条阴影 1 次剪影 + 1 次正文 = 3
    eq(#H.drawCalls, 3, "两条剪影 + 一次正文")
    local targetCalls = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then targetCalls = targetCalls + 1 end
    end
    eq(targetCalls, 2, "两条阴影各一次剪影")

    local beforeTarget = targetCalls
    tr:render(false)
    local targetCalls2 = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then targetCalls2 = targetCalls2 + 1 end
    end
    eq(targetCalls2, beforeTarget, "阴影不重复构建")
end)

test("per-run text-shadow blurs only that run's glyphs", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setRenderArea(0, 0, 200, 40)
    tr:setText({
        { text = "A", color = tocolor(255, 0, 0), shadow = "1px 1px 2px #000" },
        { text = "B", color = tocolor(0, 255, 0) },
    })
    tr:render(false)

    eq(tr.mode, "flow")
    eq(tr:hasTextShadow(), true, "run 的 shadow 也算")
    -- 新架构：A 剪影 + A 正文 + B 正文
    eq(#H.drawCalls, 3)
    local counts, targets = {}, {}
    for _, call in ipairs(H.drawCalls) do
        counts[call.text] = (counts[call.text] or 0) + 1
        if call.target ~= nil then
            targets[call.text] = (targets[call.text] or 0) + 1
        end
    end
    eq(counts["A"], 2, "A：剪影 + 正文")
    eq(counts["B"], 1, "B 只画正文")
    eq(targets["A"], 1, "A 剪影一次")
    eq(targets["B"], nil, "B 没有剪影")

    local beforeTargets = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then beforeTargets = beforeTargets + 1 end
    end
    tr:render(false)
    local afterTargets = 0
    for _, call in ipairs(H.drawCalls) do
        if call.target ~= nil then afterTargets = afterTargets + 1 end
    end
    eq(afterTargets, beforeTargets, "阴影不重复构建")
end)

test("run shadow overrides renderer shadow (CSS inheritance)", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setRenderArea(0, 0, 200, 40)
    tr:setTextShadow("0 0 4px #000")
    tr:setText({
        { text = "A" },
        { text = "B", shadow = "1px 1px 2px #fff" },
    })
    tr:render(false)

    -- 两组阴影：1+1 次剪影 + 2 次正文 = 4
    eq(#H.drawCalls, 4)
end)

test("presentation-form shaping produces visual-order glyphs", function()
    local shaped = dgsArabicShapeToPF("بسم")
    truthy(shaped, "应能整形")
    local cps = dgsUtf8Decode((shaped:gsub("\226\128\142", "")))
    eq(#cps, 3)
    eq(cps[1].cp, 0xFEE2, "م final 在最左")
    eq(cps[2].cp, 0xFEB4, "س medial 居中")
    eq(cps[3].cp, 0xFE91, "ب initial 在最右")

    eq(dgsArabicShapeToPF("123"), nil, "纯数字不整形")
    eq(dgsArabicShapeToPF("Hello"), nil, "拉丁不整形")
end)

test("flow arabic atoms are shaped; plain path stays raw", function()
    local tr = newRenderer({ width = 200, height = 40 })
    tr:setRenderArea(0, 0, 200, 40)
    tr:setText({
        { text = "بسم ", color = tocolor(255, 0, 0), font = "default-bold" },
        { text = "الله", color = tocolor(0, 255, 0) },
    })
    tr:render(false)
    eq(tr.mode, "flow")
    for _, call in ipairs(H.drawCalls) do
        local cps = dgsUtf8Decode(call.text)
        truthy(#cps > 0)
        for _, c in ipairs(cps) do
            truthy((c.cp >= 0xFE70 and c.cp <= 0xFEFF) or c.cp == 0x200E,
                "flow 应使用 PF 字形: " .. string.format("%04X", c.cp))
        end
    end

    -- plain：单次调用，保持原始文本（GDI 自己 shaping）
    H.reset()
    local plain = newRenderer({ width = 200, height = 40 })
    plain:setRenderArea(0, 0, 200, 40)
    plain:setText("بسم الله")
    plain:render(false)
    eq(plain.mode, "plain")
    eq(#H.drawCalls, 1)
    eq(H.drawCalls[1].text, "بسم الله")
end)

test("label accepts CSS text-shadow string and keeps colour", function()
    local lb = dgsLabel(nil, 0, 0, 100, 30, "Hi")
    lb:setTextShadow("2px 3px 10px #FF6464")
    local list = lb:getTextRenderer():getTextShadow()
    eq(#list, 1)
    eq(list[1].x, 2); eq(list[1].y, 3); eq(list[1].blur, 10)
    eq(list[1].color, 0xFFFF6464)
    lb:destroy()
end)

test("element shadow alpha keeps RGB", function()
    eq(dgsElementShadow._alphaColor(0xF2FF5050, 1), 0xF2FF5050)
    eq(dgsElementShadow._alphaColor(0xF2FF5050, 0.5), 0x79FF5050)
end)

local eq, near, truthy, test = H.eq, H.near, H.truthy, H.test

local function newLayout(w, h)
    local layout = dgsLayout(nil, 0, 0, w or 200, h or 100, "flex")
    layout:setGap(10)
    return layout
end

local function addChild(layout, w, h)
    local child = dgsLabel(layout, 0, 0, w or 50, h or 20)
    return child
end

local function pos(child)
    return child.dt.cache.position.x, child.dt.cache.position.y
end

test("row + flex-start + stretch", function()
    local layout = newLayout(200, 100)
    local a, b, c = addChild(layout), addChild(layout), addChild(layout)

    layout:setFlexDirection("row")
    layout:setJustifyContent("flex-start")
    layout:setAlignItems("stretch")
    layout:update()

    local ax = pos(a); local bx = pos(b); local cx = pos(c)
    eq(ax, 0); eq(bx, 60); eq(cx, 120)
    eq(a.dt.cache.size.w, 50)
    eq(a.dt.cache.size.h, 100, "stretch 拉满交叉轴")
    layout:destroy()
end)

test("row + center", function()
    local layout = newLayout(200, 100)
    local a, b, c = addChild(layout), addChild(layout), addChild(layout)

    layout:setFlexDirection("row")
    layout:setJustifyContent("center")
    layout:setAlignItems("center")
    layout:update()

    -- total = 150 + 20 gaps = 170, free = 30 → start 15
    eq(pos(a), 15)
    eq(pos(b), 75)
    eq(pos(c), 135)
    eq(select(2, pos(a)), 40, "交叉轴居中 (100-20)/2")
    layout:destroy()
end)

test("space-between distributes free space into gaps", function()
    local layout = newLayout(200, 100)
    local a, b, c = addChild(layout), addChild(layout), addChild(layout)

    layout:setFlexDirection("row")
    layout:setJustifyContent("space-between")
    layout:update()

    eq(pos(a), 0)
    eq(pos(b), 75)
    eq(pos(c), 150)
    layout:destroy()
end)

test("space-around / space-evenly", function()
    local layout = newLayout(200, 100)
    local a, b, c = addChild(layout), addChild(layout), addChild(layout)

    layout:setFlexDirection("row")
    layout:setJustifyContent("space-around")
    layout:update()
    eq(pos(a), 5)       -- free 30 / 3 = 10，首尾各 5
    eq(pos(c), 145)

    layout:setJustifyContent("space-evenly")
    layout:update()
    eq(pos(a), 7.5)     -- free 30 / 4 = 7.5
    eq(pos(b), 75)
    eq(pos(c), 142.5)
    layout:destroy()
end)

test("row-reverse keeps start edge, reverses order", function()
    local layout = newLayout(200, 100)
    local a, b, c = addChild(layout), addChild(layout), addChild(layout)

    layout:setFlexDirection("row-reverse")
    layout:setJustifyContent("flex-start")
    layout:update()

    eq(pos(a), 120, "最后一个子元素在左")
    eq(pos(b), 60)
    eq(pos(c), 0)
    layout:destroy()
end)

test("column + stretch", function()
    local layout = newLayout(200, 120)
    local a, b = addChild(layout), addChild(layout)

    layout:setFlexDirection("column")
    layout:setAlignItems("stretch")
    layout:update()

    eq(pos(a), 0)
    eq(select(2, pos(a)), 0)
    eq(select(2, pos(b)), 30)
    eq(a.dt.cache.size.w, 200, "stretch 拉满宽度")
    layout:destroy()
end)

test("flex-grow shares remaining main space", function()
    local layout = newLayout(200, 100)
    local a, b, c = addChild(layout), addChild(layout), addChild(layout)

    layout:setFlexDirection("row")
    layout:setJustifyContent("flex-start")
    layout:setChildWeight(a, 1)
    layout:setChildWeight(b, 1)
    layout:update()

    -- 固定 c=50 + 两个 gap=20 → remaining 130，a/b 各 65
    eq(a.dt.cache.size.w, 65)
    eq(b.dt.cache.size.w, 65)
    eq(pos(a), 0)
    eq(pos(b), 75)
    eq(pos(c), 150)
    layout:destroy()
end)

test("legacy layoutType names still work", function()
    local layout = newLayout(200, 100)
    local a = addChild(layout)
    eq(layout:setLayoutType("horizontal"), true)
    eq(layout:getLayoutType(), "horizontal")
    layout:update()
    eq(pos(a), 0)
    layout:destroy()
end)

    test("cssUtils exposes generic CSS helpers", function()
        local parts = dgsCSSSplitTopLevel("1px 2px rgba(0,0,0,.5), 3px", ",")
        eq(#parts, 2)
        eq(dgsCSSParseLength("12px"), 12)
        eq(dgsCSSParseLength("-2.5"), -2.5)
        eq(dgsCSSParseColor("#FF6464"), 0xFFFF6464)
        eq(dgsCSSParseColor("#f008"), 0x88FF0000)              -- #RGBA
        eq(dgsCSSParseColor("RGB(255, 80, 80)"), 0xFFFF5050)   -- 大小写不敏感
        eq(dgsCSSParseColor("rgb(255 80 80 / 50%)"), 0x80FF5050) -- CSS4 空格 + /alpha
        eq(dgsCSSParseColor("0xFFFF5050"), 0xFFFF5050)
        eq(dgsCSSParseColor("rebeccapurple"), 0xFF663399)
        eq(dgsCSSParseColor("transparent"), 0x00000000)
        eq(dgsCSSParseColor(0xFFFFFFFF), 0xFFFFFFFF)          -- 数字原样
        eq(dgsCSSParseColor(-1), 0xFFFFFFFF)                  -- MTA tocolor 的 -1
        eq(dgsCSSParseColor(0x1FFFFFFFF), 0xFFFFFFFF)         -- 超范围截断
        eq(dgsCSSParseColor("4294967295"), 0xFFFFFFFF)        -- 数字字符串
    end)
    H.report()
end

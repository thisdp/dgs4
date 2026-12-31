--[[
================================================================================
DGS4 test entry (the only test file)
================================================================================

Usage (from the resource root):

  lua5.1.exe tests/test.lua            -- assertions: text + layout
  lua5.1.exe tests/test.lua compile    -- macro expansion + syntax check (all components)
  lua5.1.exe tests/test.lua bench      -- OOP vs POP benchmark

tests/MTAShell.lua is the MTA compatibility shell (dx/element stubs); it loads automatically when MTA functions are absent.
================================================================================
]]

-- When MTA functions (fileOpen/dxDrawText) are absent, load the MTA compatibility shell via io first;
-- the shell provides minimal fileExists/fileOpen/fileGetContents/fileClose etc.
if not fileOpen or not dxDrawText then
    local f = assert(io.open("tests/MTAShell.lua", "rb"))
    local src = f:read("*a")
    f:close()
    assert(loadstring(src, "@tests/MTAShell.lua"))()
end

-- Same as MTA/bootloader: fileOpen + fileGetContents + loadstring, no dofile
local function runFile(path)
    local fh = assert(fileOpen(path), "missing " .. path)
    local src = fileGetContents(fh)
    fileClose(fh)
    local chunk, err = loadstring(src, "@" .. path)
    if not chunk then error(path .. ": " .. tostring(err)) end
    return chunk()
end

-- Static check for globals that are read but never defined (tests/globals.lua).
local function undefinedGlobals()
    local globals = runFile("tests/globals.lua")
    local files = { "main.lua", "bootloader.lua", "update.lua" }
    for _, dir in ipairs({ "core", "utils", "compat", "plugin", "preprocessor" }) do
        for _, path in ipairs(globals.findLua(dir)) do files[#files + 1] = path end
    end
    table.sort(files)
    return globals.scan({
        files = files,
        metaFiles = { "meta.xml" },
        componentFiles = { "dgsComponents.xml" },
        builtinFile = "tests/sim/builtin.lua",
        allowlistFile = "tests/globals_allowlist.lua",
    })
end

local function reportUndefinedGlobals(findings)
    for _, finding in ipairs(findings) do
        for _, where in ipairs(finding.locations) do
            io.write("       undefined global '" .. finding.name .. "' at " .. where .. "\n")
        end
    end
end

local mode = (arg and arg[1]) or "assert"

if mode == "compile" then
--[[
Run "macro expansion + syntax check" on every script registered in dgsComponents.xml.
Components are not executed (execution order has dependencies); this only guarantees: the file exists, macros expand, loadstring works.

Usage (from the resource root):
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

-- Macro definition sources (these two files expand only once: expanding twice would expand macro declarations inside define too)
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

local globalFindings = undefinedGlobals()
if #globalFindings > 0 then
    io.write("\nundefined global variables:\n")
    reportUndefinedGlobals(globalFindings)
end

io.write(string.format("\n%d files ok, %d failed (of %d)\n", okCount, failCount, #files))
if #globalFindings > 0 then
    io.write(string.format("%d undefined global variable(s)\n", #globalFindings))
end
if failCount > 0 or #globalFindings > 0 then os.exit(1) end

elseif mode == "bench" then
--[[
================================================================================
OOP vs POP performance/memory benchmark (Lua 5.1, same family as MTA's script VM)
================================================================================

Only measures fixed per-call/per-object overhead — the part where OOP and functional styles really differ
Rendering's own dxDrawText/dxDrawImage cost is much larger than any dispatch method, so it is not
compared here.

Run (from the resource root):
  lua5.1.exe tests/test.lua bench
================================================================================
]]

runFile("core/functions/classlib.lua")

local clock = os.clock
local gc = collectgarbage

local function bench(name, iterations, fn)
    -- Warm up (so the interpreter/caches reach a steady state)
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
-- Class definition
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

-- Plain table + free functions (POP style)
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
-- 1. Call dispatch
--------------------------------------------------------------------------------

io.write("\n[调用派发]  N = " .. N .. "\n")

bench("A 方法调用 obj:update()（元表 __index）", N, function() obj:update() end)
bench("B 显式 obj.update(obj)（仍需 __index 查找）", N, function() obj.update(obj) end)
bench("C 先取出方法 local m=obj.update; m(obj)", N, function() extracted(obj) end)
bench("D 实例自身字段 obj.update(obj)（无元表）", N, function() ownFn.update(ownFn) end)
bench("E 自由函数 popUpdate(obj)（POP）", N, function() popUpdate(obj) end)
bench("F 自由函数 + 局部化 upvalue", N, function() popUpdate(popObj) end)

--------------------------------------------------------------------------------
-- 2. Field access
--------------------------------------------------------------------------------

io.write("\n[字段访问]  N = " .. N .. "\n")

local classFieldObj = BenchElement()
classFieldObj.dt.w = 42

bench("G obj.dt（普通字段）", N, function() return obj.dt end)
bench("H obj.update（沿 __index 取方法）", N, function() return obj.update end)
bench("I obj.dt.w（两级字段）", N, function() return obj.dt.w end)
bench("J obj.dt.w + 算术", N, function() return obj.dt.w + 1 end)

--------------------------------------------------------------------------------
-- 3. Memory: fixed overhead per object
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
-- 4. Per-frame loop: 1000 elements × 500 frames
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

-- Effect of temporary table allocation per frame (the easiest mistake in a render loop)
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

test("no undefined global variables", function()
    local findings = undefinedGlobals()
    if #findings > 0 then
        reportUndefinedGlobals(findings)
        error(#findings .. " undefined global variable(s)", 0)
    end
end)

test("undefined global check catches a missing name", function()
    local globals = runFile("tests/globals.lua")
    local path = os.tmpname()
    local file = assert(io.open(path, "wb"))
    file:write("local definedLocal = 1\nlocal value = definedLocal\nreturn undefinedGlobalProbe + value\n")
    file:close()
    local ok, findings = pcall(globals.scan, {
        files = { path },
        metaFiles = {},
        componentFiles = {},
        builtinFile = "tests/sim/builtin.lua",
        allowlistFile = "tests/globals_allowlist.lua",
    })
    os.remove(path)
    truthy(ok, tostring(findings))
    eq(#findings, 1)
    eq(findings[1].name, "undefinedGlobalProbe")
    truthy(findings[1].locations[1]:find(path .. ":3", 1, true))
end)

--------------------------------------------------------------------------------
-- Color macros (0xAARRGGBB)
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
-- Text: what can be drawn in one go goes straight to dxDrawText; the rest is laid out by richText.lua
--------------------------------------------------------------------------------

local RED, GREEN, BLUE = tocolor(255, 0, 0), tocolor(0, 255, 0), tocolor(0, 0, 255)

-- Create a label, draw once, return the label
local function drawLabel(text, props)
    local label = dgsLabel(nil, 10, 20, 400, 40)
    for key, value in pairs(props or {}) do label.dt[key] = value end
    label:setText(text)
    label:update()
    label:render()
    return label
end

local function isShaped(text)       -- All Arabic glyphs, or direction marks that take no width
    for _, cp in ipairs(dgsParagraphCodepoints((function() local p = dgsParagraph(text); dgsParagraphLength(p) return p end)())) do
        if not (cp >= 0xFB50 and cp <= 0xFEFF or cp == 0x200E or cp == 32) then return false end
    end
    return true
end

local function silhouettes(text)
    local n = 0
    for _, call in ipairs(H.drawCalls) do if call.target ~= nil and (not text or call.text == text) then n = n + 1 end end
    return n
end

test("plain text is one dxDrawText and keeps nothing", function()
    local label = drawLabel("Hello World")
    eq(#H.drawCalls, 1)
    eq(H.drawCalls[1].text, "Hello World")
    eq(H.drawCalls[1].colorCoded, false)
    eq(H.drawCalls[1].x, 10); eq(H.drawCalls[1].y, 20)
    eq(label.dt.rich, nil, "用不着排版的标签不建表")
    label:destroy()
end)

test("pure arabic is passed through untouched", function()
    local text = "بسم الله الرحمن الرحيم"
    local label = drawLabel(text)
    eq(#H.drawCalls, 1)
    eq(H.drawCalls[1].text, text, "整行交给系统连写")
    label:destroy()
end)

test("colour codes with clipping are split, never colorCoded", function()
    local label = drawLabel("#FF0000Hi #00FF00there", { clip = true })
    eq(#H.drawCalls, 2)
    for _, call in ipairs(H.drawCalls) do eq(call.colorCoded, false) end
    eq(H.drawCalls[1].text .. H.drawCalls[2].text, "Hi there")
    eq(getR(H.drawCalls[1].color), 255); eq(getG(H.drawCalls[1].color), 0)
    eq(getG(H.drawCalls[2].color), 255)
    label:destroy()
end)

test("colour codes inside a segment keep its other styles", function()
    local text, spans = dgsParseRichText({ { text = "x" }, { text = "a#FF0000b#00FF00c", font = "default-bold", color = BLUE } }, true)
    eq(text, "xabc")
    eq(#spans, 3)
    eq(spans[1][1], 2); eq(spans[1][3].color, BLUE)
    eq(spans[2][3].color, RED); eq(spans[2][3].font, "default-bold")
    eq(spans[3][1], 4); eq(spans[3][3].color, GREEN)
    eq((dgsParseRichText({ { text = "#FF0000b" } })), "#FF0000b", "不要颜色码时原样")
end)

test("no space is lost between segments", function()
    local parts = { "  if a ", "then    ", "b  =  1", "    ", "end   |" }
    local segments = {}
    for i, part in ipairs(parts) do segments[i] = { text = part, color = i % 2 == 0 and RED or GREEN } end
    local label = drawLabel(segments)
    local x = 10
    for i, call in ipairs(H.drawCalls) do
        eq(call.text, parts[i])
        near(call.x, x, 0.01, "一段接着一段")
        x = x + H.textWidth(call.text)
    end
    label:destroy()
end)

test("coloured arabic is shaped and laid out right to left", function()
    local label = drawLabel({
        { text = "بسم ", color = RED }, { text = "الله ", color = GREEN, font = "default-bold" }, { text = "الرحمن", color = BLUE },
    })
    eq(#H.drawCalls, 3)
    eq(getB(H.drawCalls[1].color), 255, "最左边是最后一段")
    eq(getR(H.drawCalls[3].color), 255, "最右边是第一段")
    for i, call in ipairs(H.drawCalls) do
        truthy(isShaped(call.text), "已经换成连写后的字形")
        if i > 1 then truthy(call.x > H.drawCalls[i - 1].x) end
    end
    label:destroy()
end)

test("a word split between colours still joins", function()
    local whole = dgsParagraph("رحمن"); dgsLayoutParagraph(whole, nil, { font = "default", sx = 1, sy = 1 }, "word")
    local label = drawLabel({ { text = "رح", color = RED }, { text = "من", color = GREEN } })
    eq(#H.drawCalls, 2)
    local glyphs = (H.drawCalls[1].text .. H.drawCalls[2].text):gsub("\226\128\142", "")
    eq(glyphs, (dgsLineRuns(whole, whole.lines[1], { font = "default", sx = 1, sy = 1 })[1].text:gsub("\226\128\142", "")), "拆开以后每个字母的字形不变")
    label:destroy()
end)

test("numbers stay with the arabic before them", function()
    local label = drawLabel({ { text = "price ", color = BLUE }, { text = "بسم ", color = RED }, { text = "123 ", color = GREEN }, { text = "USD" } })
    local order = {}
    for _, call in ipairs(H.drawCalls) do local t = call.text:gsub("[%s\226\128\142]", ""); if t ~= "" then order[#order + 1] = isShaped(call.text) and "بسم" or t end end
    eq(table.concat(order, "|"), "price|123|بسم|USD")
    label:destroy()
end)

test("right alignment offsets the line", function()
    local label = drawLabel({ { text = "AB" }, { text = "CD", color = RED, font = "default-bold" } }, { alignment = { "right", "top" } })
    near(H.drawCalls[1].x, 410 - H.textWidth("AB") - H.textWidth("CD"), 0.01)
    near(H.drawCalls[2].x, 410 - H.textWidth("CD"), 0.01)
    label:destroy()
end)

test("rich text wraps and reports its height", function()
    local label = drawLabel({ { text = "aaa bbb ccc", color = RED } }, { wordBreak = true })
    local _, one = dgsMeasureElementText(label)
    local _, wrapped = dgsMeasureElementText(label, 30)
    truthy(wrapped >= one * 3, "窄了要折成好几行")
    label:destroy()
end)

local function wrapLines(text, width)
    local p = dgsParagraph(text)
    dgsLayoutParagraph(p, width, { font = "default", sx = 1, sy = 1 }, "word")
    local out = {}
    for i, line in ipairs(p.lines) do out[i] = dgsParagraphSlice(p, line.from, line.to) end
    return out
end

test("closing punctuation does not start a wrapped line", function()
    eq(table.concat(wrapLines("一二三，四", 26), "|"), "一二|三，四", "中文逗号")
    eq(table.concat(wrapLines("一二,三", 16), "|"), "一|二,|三", "英文逗号")
    eq(table.concat(wrapLines("ab,中", 12), "|"), "a|b,|中", "长词中的英文逗号")
    for _, mark in ipairs({
        "；", "：", "，", "。", "、", "！", "？", "）", "」", "』", "”", "’", "》", "】", "〉",
        ",", ".", ";", ":", "!", "?", ")", "]", "}", ">",
    }) do
        local lines = wrapLines("一二" .. mark .. "三", 16)
        for i = 1, #lines do
            truthy(lines[i]:sub(1, #mark) ~= mark, "行首出现 " .. mark .. ": " .. table.concat(lines, "|"))
        end
    end
end)

test("opening punctuation does not end a wrapped line", function()
    eq(table.concat(wrapLines("一二（三", 24), "|"), "一二|（三", "中文开括号")
    eq(table.concat(wrapLines("ab(中", 20), "|"), "ab|(中", "长词中的英文括号")
    eq(table.concat(wrapLines("ab (中", 22), "|"), "ab |(中", "空格后的英文括号")
    for _, mark in ipairs({
        "（", "「", "『", "“", "‘", "《", "【", "〈", "〔", "〖",
        "(", "[", "{", "<",
    }) do
        local markWidth = #mark == 1 and mark:byte() < 0x80 and 6 or 8
        local lines = wrapLines("一二" .. mark .. "三", 16 + markWidth)
        for i = 1, #lines do
            truthy(lines[i]:sub(-#mark) ~= mark, "行尾出现 " .. mark .. ": " .. table.concat(lines, "|"))
        end
    end
end)

test("a long run of punctuation still fills its lines", function()
    for _, text in ipairs({ ("！"):rep(40), ("!"):rep(40), "哈哈" .. ("！"):rep(40), "wow" .. ("."):rep(40), ("（"):rep(40) }) do
        local lines = wrapLines(text, 100)
        truthy(#lines <= 6, text .. " 折成了 " .. #lines .. " 行")
    end
end)

test("layout is kept until the text changes", function()
    local source = { { text = "A", color = RED }, { text = "B" } }
    local label = drawLabel(source)
    local paragraphs = label.dt.rich.paragraphs
    label:render()
    eq(label.dt.rich.paragraphs, paragraphs, "没变就不重新解析")
    source[2].text = "C"
    label:setText(source)
    label:render()
    eq(H.drawCalls[#H.drawCalls].text, "C", "同一张表改过以后再 setText 要生效")
    label:destroy()
end)

test("links keep their target and one shared linkRef through color codes", function()
    local text, spans = dgsParseRichText({
        { text = "go " },
        { text = "a#FF0000b#00FF00c", link = "manual:start" },
        { text = " now", color = RED },
    }, true)
    eq(text, "go abc now")
    local seen, ref = 0, nil
    for _, span in ipairs(spans) do
        local style = span[3]
        if style.link then
            seen = seen + 1
            eq(style.link, "manual:start")
            ref = ref or style.linkRef
            eq(style.linkRef, ref, "all parts of one link share linkRef")
        end
    end
    eq(seen, 3)
    truthy(ref, "a link has a linkRef")
end)

test("link hit testing uses the laid-out runs, wrapping and bidi order", function()
    local y = 20 + 7
    local label = drawLabel({ { text = "go " }, { text = "here", link = "go" }, { text = " now" } })
    eq((dgsTextLinkAt(label, 10 + H.textWidth("go ") + H.textWidth("here") / 2, y)), "go")
    eq(dgsTextLinkAt(label, 10 + H.textWidth("go ") - 2, y), nil)
    label:destroy()

    local wrap = dgsLabel(nil, 10, 20, 30, 50)
    wrap.dt.wordBreak = true
    wrap:setText({ { text = "click here", link = "wrap" } })
    wrap:update()
    wrap:render()
    truthy(wrap.dt.rich.paragraphs[1].lines[2], "the link wraps")
    eq((dgsTextLinkAt(wrap, 25, y)), "wrap", "first line")
    eq((dgsTextLinkAt(wrap, 25, 20 + 15 + 7)), "wrap", "second line")
    wrap:destroy()

    local rtl = drawLabel({ { text = "رابط", link = "ar" }, { text = " مرحبا" } })
    local width = dgsMeasureElementText(rtl)
    eq((dgsTextLinkAt(rtl, 10 + width - 2, y)), "ar", "right side in right-to-left text")
    eq(dgsTextLinkAt(rtl, 12, y), nil, "left side is the other segment")
    rtl:destroy()
end)

test("image links are clickable and are not underlined", function()
    local label = dgsLabel(nil, 10, 20, 200, 40)
    label:setText({ { image = { "dummy" }, width = 30, height = 20, link = "pic" } })
    label:update()
    label:render()
    local target, ref = dgsTextLinkAt(label, 10 + 15, 20 + 10)
    eq(target, "pic")
    truthy(ref, "an image link has a linkRef")
    dgsUpdateTextLinkHover(label, 10 + 15, 20 + 10)
    label:render()
    eq(#H.rects, 0, "no underline under an image link")
    label:destroy()
end)

test("link hit testing allows visible overflow but respects clipping", function()
    local label = dgsLabel(nil, 10, 20, 24, 40)
    label:setText({ { text = "abcdef", link = "over" } })
    label:update()
    label:render()
    truthy(H.textWidth("abcdef") > 24, "the text overflows the label")
    eq((dgsTextLinkAt(label, 10 + 30, 20 + 7)), "over", "overflow inside the element")
    label.dt.clip = true
    label:render()
    eq(dgsTextLinkAt(label, 10 + 30, 20 + 7), nil, "clipped overflow")
    label:destroy()
end)

test("labels do not create MTA elements for text", function()
    local before = H.elementCount
    local labels = {}
    for i = 1, 20 do labels[i] = dgsLabel(nil, 0, 0, 120, 24, i % 2 == 0 and "Hello" or { { text = "A", color = RED }, { text = "B" } }) end
    eq(H.elementCount - before, 20, "每个标签只有自己的 1 个元素")
    for i = 1, #labels do labels[i]:destroy() end
    eq(H.elementCount, before, "销毁后元素计数回到原点")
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
    eq(#H.drawCalls, 3, "1（第一次）+ 2 段")
    btn:destroy()
end)

--------------------------------------------------------------------------------
-- CSS shadow for text
--------------------------------------------------------------------------------

test("sharp text shadow is drawn directly", function()
    local label = drawLabel("Hello", { shadow = "2px 3px #FF0000" })
    eq(#H.drawCalls, 2, "阴影 + 正文")
    eq(H.drawCalls[1].x, 12); eq(H.drawCalls[1].y, 23); eq(getR(H.drawCalls[1].color), 255)
    eq(silhouettes(), 0, "没有模糊就不用画布")
    label:destroy()
end)

test("blurred text shadows are built once", function()
    local label = drawLabel("Hi", { shadow = "1px 1px 2px #000, 0 0 6px #f00" })
    eq(silhouettes(), 2, "两条阴影各画一次剪影")
    label:render()
    eq(silhouettes(), 2, "没变就不重做")
    label:setText("Hey")
    label:render()
    eq(silhouettes(), 4, "换了字要重做")
    label:destroy()
end)

test("a segment's own shadow replaces the label's", function()
    local label = drawLabel({ { text = "A", color = RED, shadow = "1px 1px 2px #000" }, { text = "B", color = GREEN } })
    eq(silhouettes("A"), 1); eq(silhouettes("B"), 0)
    label:destroy()
    H.reset()
    label = drawLabel({ { text = "A", shadow = "1px 1px 2px #fff" }, { text = "B" } }, { shadow = "0 0 4px #000" })
    eq(silhouettes("A"), 1); eq(silhouettes("B"), 1)
    label:destroy()
end)

--------------------------------------------------------------------------------
-- Element box-shadow
--------------------------------------------------------------------------------

test("box-shadow without blur draws an offset rounded rect", function()
    local el = dgsLabel(nil, 0, 0, 100, 50)
    el.dt.boxShadow = { 2, 3, 0, 0, tocolor(0, 0, 0, 160) }
    truthy(dgsSetProperty(el, "borderRadius", 8))

    local drew = dgsElementShadow.draw(el, 10, 20, 100, 50)
    eq(drew, true)
    truthy(#H.rects >= 1, "应有矩形")
    eq(H.rects[1].target, nil, "无模糊时直接画到屏幕")
    eq(#H.circles, 4, "圆角由 4 个 1/4 圆组成")
    el:destroy()
end)

test("blurred box-shadow caches its blurred texture", function()
    dgsBlurFilter.mode = "mip"
    local el = dgsLabel(nil, 0, 0, 120, 60)
    el.dt.boxShadow = { 0, 4, 6, 0, tocolor(0, 0, 0, 180) }
    truthy(dgsSetProperty(el, "borderRadius", 10))

    dgsElementShadow.draw(el, 0, 0, 120, 60)
    eq(#H.drawImages >= 1, true, "模糊结果应贴图")
    local rtDraws = 0
    for _, rect in ipairs(H.rects) do
        if rect.target ~= nil then rtDraws = rtDraws + 1 end
    end
    truthy(rtDraws > 0, "剪影应画进 RT")

    -- Second hit uses the cache: just texture, no rebuilding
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

    -- Colors must be parsed as 0xAARRGGBB (R/B were once swapped, so red shadow showed up blue)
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
    return child.dt.cache.exactX, child.dt.cache.exactY      -- position is rounded for drawing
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
    eq(pos(a), 5)       -- free 30 / 3 = 10, 5 at each end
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

    -- fixed c=50 + two gaps=20 → remaining 130, a/b 65 each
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
        eq(dgsCSSParseColor("RGB(255, 80, 80)"), 0xFFFF5050)   -- case-insensitive
        eq(dgsCSSParseColor("rgb(255 80 80 / 50%)"), 0x80FF5050) -- CSS4 space + /alpha
        eq(dgsCSSParseColor("0xFFFF5050"), 0xFFFF5050)
        eq(dgsCSSParseColor("rebeccapurple"), 0xFF663399)
        eq(dgsCSSParseColor("transparent"), 0x00000000)
        eq(dgsCSSParseColor(0xFFFFFFFF), 0xFFFFFFFF)          -- numbers as is
        eq(dgsCSSParseColor(-1), 0xFFFFFFFF)                  -- MTA tocolor's -1
        eq(dgsCSSParseColor(0x1FFFFFFFF), 0xFFFFFFFF)         -- out-of-range clamping
        eq(dgsCSSParseColor("4294967295"), 0xFFFFFFFF)        -- numeric strings
    end)
    H.report()
end

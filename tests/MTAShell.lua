--[[
================================================================================
DGS4 headless test harness
================================================================================

用仓库自带的 Lua 5.1（tools/lua51/lua5.1.exe）在无 MTA 客户端的情况下跑
文本子系统的纯逻辑测试：
  · 宏预处理器照常展开（和 bootloader 的加载路径一致）
  · dxDrawText / dxGetTextWidth / dxGetTextSize / createElement 全部打桩
  · 每次 dxDrawText 调用都被记录，用来断言"纯文本只画一次"

用法（在资源根目录）：
  E:\MTA-Server-DGS\tools\lua51\lua5.1.exe tests/test.lua
================================================================================
]]

local H = {}

--------------------------------------------------------------------------------
-- 1. 记录器
--------------------------------------------------------------------------------

H.drawCalls = {}          -- dxDrawText 调用记录
H.drawImages = {}
H.rects = {}
H.circles = {}
H.elementCount = 0        -- createElement 次数
H.debugOutput = {}

local function reset()
    H.drawCalls = {}
    H.drawImages = {}
    H.rects = {}
    H.circles = {}
    H.debugOutput = {}
    H.currentTarget = nil
end
H.reset = reset

--------------------------------------------------------------------------------
-- 2. UTF-8 / 字宽度量（确定性，便于断言）
--------------------------------------------------------------------------------

local function decode(text)
    local out, i, n = {}, 1, 0
    while i <= #text do
        local b = text:byte(i)
        local len, cp
        if b < 0x80 then len, cp = 1, b
        elseif b < 0xE0 then
            len = 2
            cp = (b - 0xC0) * 0x40 + (text:byte(i + 1) or 0x80) - 0x80
        elseif b < 0xF0 then
            len = 3
            cp = (b - 0xE0) * 0x1000 + ((text:byte(i + 1) or 0x80) - 0x80) * 0x40 + ((text:byte(i + 2) or 0x80) - 0x80)
            cp = (b - 0xE0) * 0x1000 + (((text:byte(i + 1) or 0x80) - 0x80) * 0x40) + ((text:byte(i + 2) or 0x80) - 0x80)
        else
            len = 4
            cp = 0x1F600
        end
        n = n + 1
        out[n] = { cp = cp, s = i, e = i + len - 1 }
        i = i + len
    end
    return out
end
H.decode = decode

-- 模拟 GDI 的字宽：阿拉伯 8px、拉丁 6px、数字 5px、空格 4px、ZWJ 0
local function charWidth(cp)
    if cp == 0x200D or cp == 0x200C then return 0 end
    if cp == 0x20 then return 4 end
    if cp >= 0x30 and cp <= 0x39 then return 5 end
    if cp >= 0x0600 and cp <= 0x06FF then return 8 end
    if cp >= 0xFB50 and cp <= 0xFEFF then return 8 end
    if cp < 0x80 then return 6 end
    return 8
end
H.charWidth = charWidth

local function textWidth(text, scaleX)
    local w = 0
    local chars = decode(text)
    for i = 1, #chars do w = w + charWidth(chars[i].cp) end
    return w * (scaleX or 1)
end
H.textWidth = textWidth

--------------------------------------------------------------------------------
-- 3. MTA / dx 桩
--------------------------------------------------------------------------------

function tocolor(r, g, b, a)
    return math.floor(b or 0) + math.floor(g or 0) * 0x100
         + math.floor(r or 0) * 0x10000 + math.floor(a or 255) * 0x1000000
end

function getR(c) return math.floor(c / 0x10000) % 0x100 end
function getG(c) return math.floor(c / 0x100) % 0x100 end
function getB(c) return c % 0x100 end
function getA(c) return math.floor(c / 0x1000000) % 0x100 end

function createElement(elementType)
    H.elementCount = H.elementCount + 1
    return { __isElement = true, type = elementType, id = H.elementCount }
end

function setElementParent() return true end

function destroyElement()
    H.elementCount = H.elementCount - 1
    return true
end

function isElement(e)
    return type(e) == "table" and e.__isElement == true
end

function outputDebugString(msg, level)
    H.debugOutput[#H.debugOutput + 1] = tostring(msg)
end

function outputChatBox(msg) H.debugOutput[#H.debugOutput + 1] = tostring(msg) end

function addEvent() end
function addEventHandler() return true end
function removeEventHandler() return true end
function triggerEvent() return true end

function guiGetScreenSize() return 1920, 1080 end
function getTickCount() return 0 end
function isTimer() return false end
function setTimer() return false end
function killTimer() end

function dxCreateShader() return nil end
function dxCreateTexture() return nil end
function dxCreateFont() return nil end
function dxSetShaderValue() return true end
function dxSetBlendMode(mode) H.blendMode = mode; return true end

H.currentTarget = nil

function dxCreateRenderTarget(w, h, withAlpha)
    H.elementCount = H.elementCount + 1
    return { __isElement = true, type = "render-target", w = w, h = h }
end

function dxSetRenderTarget(rt, clear)
    H.currentTarget = rt
    return true
end

function dxGetFontHeight(scaleY, font)
    return 15 * (scaleY or 1)
end

function dxGetTextWidth(text, scaleX, font, colorCoded, subPixel)
    if type(text) ~= "string" then return 0 end
    if colorCoded then
        text = text:gsub("#%x%x%x%x%x%x", "")
    end
    return textWidth(text, scaleX)
end

-- dxGetTextSize(text, maxWidth, scaleX, scaleY, font, wordBreak, colorCoded)
function dxGetTextSize(text, maxWidth, scaleX, scaleY, font, wordBreak, colorCoded)
    scaleX = scaleX or 1
    scaleY = scaleY or 1
    if type(text) ~= "string" then return 0, 0 end
    if colorCoded then text = text:gsub("#%x%x%x%x%x%x", "") end

    local lines = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        lines[#lines + 1] = line
    end

    local totalW, totalLines = 0, 0
    local wrapped = {}
    for _, line in ipairs(lines) do
        if wordBreak and maxWidth and maxWidth > 0 and textWidth(line, scaleX) > maxWidth then
            local cur = ""
            for word in (line .. " "):gmatch("(.-) ") do
                -- 简化：按空格断行
                local test = (#cur > 0) and (cur .. " " .. word) or word
                if textWidth(test, scaleX) <= maxWidth then
                    cur = test
                else
                    if #cur > 0 then
                        wrapped[#wrapped + 1] = cur
                    end
                    cur = word
                end
            end
            if #cur > 0 then wrapped[#wrapped + 1] = cur end
        else
            wrapped[#wrapped + 1] = line
        end
    end

    for _, line in ipairs(wrapped) do
        totalLines = totalLines + 1
        local w = textWidth(line, scaleX)
        if w > totalW then totalW = w end
    end
    if totalLines == 0 then totalLines = 1 end

    return totalW, totalLines * dxGetFontHeight(scaleY, font)
end

function dxDrawText(text, left, top, right, bottom, color, scaleX, scaleY, font,
                    alignX, alignY, clip, wordBreak, postGUI, colorCoded, subPixel,
                    rot, rotCX, rotCY)
    H.drawCalls[#H.drawCalls + 1] = {
        text = text, x = left, y = top, w = (right or left) - left, h = (bottom or top) - top,
        color = color, scaleX = scaleX, scaleY = scaleY, font = font,
        alignX = alignX, alignY = alignY, clip = clip, wordBreak = wordBreak,
        postGUI = postGUI, colorCoded = colorCoded, target = H.currentTarget,
    }
    return true
end

function dxDrawRectangle(x, y, w, h, color, postGUI)
    H.rects[#H.rects + 1] = { x = x, y = y, w = w, h = h, color = color, target = H.currentTarget }
    return true
end

function dxDrawCircle(x, y, radius, startAngle, stopAngle, color, centerColor, segments, ratio, postGUI)
    H.circles[#H.circles + 1] = {
        x = x, y = y, r = radius, color = color, target = H.currentTarget,
    }
    return true
end

function dxDrawImage(x, y, w, h, texture, rot, rotCX, rotCY, color, postGUI)
    H.drawImages[#H.drawImages + 1] = {
        x = x, y = y, w = w, h = h, texture = texture, color = color,
        postGUI = postGUI, target = H.currentTarget,
    }
    return true
end

function isTimer() return false end
-- MTA 文件 API 的最小实现（headless 用 io 读真实文件）
function fileExists(path)
    local f = io.open(path, "rb")
    if f then f:close() return true end
    return false
end

function fileOpen(path, mode)
    return io.open(path, mode or "rb")
end

function fileGetContents(handle)
    if not handle then return false end
    local pos = handle:seek()
    handle:seek("set", 0)
    local data = handle:read("*a")
    handle:seek("set", pos)
    return data
end

function fileClose(handle)
    if handle then handle:close() end
    return true
end

--------------------------------------------------------------------------------
-- 3b. utf8 桩（MTA 自带 utf8 库；Lua 5.1 没有，测试里用字符下标语义实现）
--------------------------------------------------------------------------------

utf8 = {}

local function utf8Starts(text)
    local starts, n, i = {}, 0, 1
    while i <= #text do
        local b = text:byte(i)
        n = n + 1
        starts[n] = i
        if b < 0x80 then i = i + 1
        elseif b < 0xE0 then i = i + 2
        elseif b < 0xF0 then i = i + 3
        else i = i + 4 end
    end
    starts[n + 1] = #text + 1
    return starts
end

function utf8.len(text)
    if type(text) ~= "string" then return 0 end
    return #utf8Starts(text) - 1
end

function utf8.sub(text, i, j)
    local starts = utf8Starts(text)
    local n = #starts - 1
    i = i or 1
    j = j or n
    if i < 0 then i = n + i + 1 end
    if j < 0 then j = n + j + 1 end
    if i < 1 then i = 1 end
    if j > n then j = n end
    if i > j then return "" end
    return text:sub(starts[i], starts[j + 1] - 1)
end

function utf8.byte(text, i)
    local ch = utf8.sub(text, i or 1, i or 1)
    if ch == "" then return nil end
    local b = ch:byte(1)
    if b < 0x80 then return b end
    if b < 0xE0 then
        return (b - 0xC0) * 0x40 + (ch:byte(2) or 0x80) - 0x80
    elseif b < 0xF0 then
        return (b - 0xE0) * 0x1000 + ((ch:byte(2) or 0x80) - 0x80) * 0x40 + ((ch:byte(3) or 0x80) - 0x80)
    end
    return 0x1F600
end

function utf8.char(cp)
    if cp < 0x80 then return string.char(cp) end
    if cp < 0x800 then
        return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    end
    if cp < 0x10000 then
        return string.char(0xE0 + math.floor(cp / 0x1000),
                           0x80 + math.floor(cp / 0x40) % 0x40,
                           0x80 + cp % 0x40)
    end
    return "\240\159\152\128"
end

function utf8.find(text, pattern, init)
    return string.find(text, pattern, init)
end

--------------------------------------------------------------------------------
-- 4. 组件加载器（与 bootloader 同样的 macroReplace 路径）
--------------------------------------------------------------------------------

local ROOT = "."

local function loadComponent(path)
    local fh = assert(fileOpen(ROOT .. "/" .. path), "missing component: " .. path)
    local src = fileGetContents(fh)
    fileClose(fh)

    local ok, replaced = pcall(macroReplace, src)
    if not ok then
        error("macroReplace failed for " .. path .. ": " .. tostring(replaced))
    end

    local chunk, err = loadstring(replaced, "@" .. path)
    if not chunk then
        error("compile failed for " .. path .. ": " .. tostring(err))
    end

    local okRun, errRun = pcall(chunk)
    if not okRun then
        error("runtime failed for " .. path .. ": " .. tostring(errRun))
    end
end
H.loadComponent = loadComponent

-- 与 dgsComponents.xml 同序的最小集合
H.COMPONENTS = {
    "preprocessor/preprocessor.lua",
    "utils/utils.lua",
    "utils/table.lua",
    "utils/string.lua",
    "utils/math.lua",
    "utils/color.lua",
    "utils/cssUtils.lua",
    "core/functions/classlib.lua",
    "core/functions/macroDefs.lua",
    "core/functions/function.lua",
    "core/functions/drawable.lua",
    "core/functions/property.lua",
    "core/functions/renderer.lua",
    "core/functions/dimensionManager.lua",
    "utils/events.lua",
    "core/functions/input.lua",
    "core/functions/animation.lua",
    "core/functions/translation.lua",
    "core/functions/style.lua",
    "core/functions/common.lua",
    "core/functions/plugin.lua",
    "core/functions/shadowSpec.lua",
    "core/functions/blur.lua",
    "core/functions/elementShadow.lua",
    "utils/dxutils.lua",
    "utils/dgsArabicUtils.lua",
    "utils/dgsBidi.lua",
    "core/functions/textLayout.lua",
    "core/functions/richText.lua",
    "core/elements/dgsElement.lua",
    "core/elements/dgsElement2D.lua",
    "core/elements/dgsLabel.lua",
    "core/elements/dgsButton.lua",
    "core/elements/dgsLayout.lua",
}

-- 测试里全部直接加载，没有"用到才加载"
function dgsNeed(name) return _G[name] end

function H.boot()
    -- 与 meta.xml 的引导层一致：preprocessor 本身不经过宏展开
    local pf = assert(fileOpen(ROOT .. "/preprocessor/preprocessor.lua"))
    local psrc = fileGetContents(pf)
    fileClose(pf)
    assert(loadstring(psrc, "@preprocessor/preprocessor.lua"))()
    for _, path in ipairs(H.COMPONENTS) do
        if path ~= "preprocessor/preprocessor.lua" then
            loadComponent(path)
        end
    end
end

--------------------------------------------------------------------------------
-- 5. 断言 / 用例框架
--------------------------------------------------------------------------------

H.passed, H.failed = 0, {}
H.current = nil

function H.test(name, fn)
    H.current = name
    reset()
    local ok, err = pcall(fn)
    if ok then
        H.passed = H.passed + 1
        io.write("  ok   " .. name .. "\n")
    else
        H.failed[#H.failed + 1] = { name = name, err = tostring(err) }
        io.write("  FAIL " .. name .. "\n       " .. tostring(err) .. "\n")
    end
end

function H.eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "eq") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

function H.near(actual, expected, eps, msg)
    eps = eps or 0.01
    if type(actual) ~= "number" or math.abs(actual - expected) > eps then
        error((msg or "near") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

function H.truthy(value, msg)
    if not value then error(msg or "expected truthy", 2) end
end

function H.report()
    io.write(string.format("\n%d passed, %d failed\n", H.passed, #H.failed))
    if #H.failed > 0 then
        for _, f in ipairs(H.failed) do
            io.write("FAILED: " .. f.name .. "\n  " .. f.err .. "\n")
        end
        os.exit(1)
    end
end

MTAShell = H
return H

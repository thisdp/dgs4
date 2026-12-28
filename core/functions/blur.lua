--[[
================================================================================
dgsBlurFilter — 可分离高斯模糊（shader + 共享临时 RT）
================================================================================

用途：元素 box-shadow / 文本 shadow 的"可调模糊"。多次 dxDraw 偏移做不到模糊，
必须先把内容画进 RT，再用 shader 做模糊。

流程（调用方视角）：

    local sil = dgsBlurFilter.getSilhouette(w, h)   -- 共享临时 RT
    dxSetRenderTarget(sil, true)
    ... 把要模糊的形状/文字用实色画进去 ...
    dxSetRenderTarget()

    local blurred = dgsBlurFilter.blur(sil, w, h, radius)   -- 内部横+纵两 pass
    -- blurred 是另一张共享 RT；直接 dxDrawImage(blurred) 或合成到自己的缓存 RT

资源策略：
  · shader 只创建一次；文件缺失/编译失败 → isAvailable() 返回 false，调用方降级
  · 临时 RT 全局共享（最多 3 张：silhouette + 两个 ping-pong），按需 resize
  · 不在每帧重建 RT —— 只有尺寸变化时重建

注意：blur() 结束时会把渲染目标复位为屏幕（dxSetRenderTarget()），
调用方如果正准备往自己的 RT 里合成，应在 blur() 之后再 beginRender。
================================================================================
]]

dgsBlurFilter = {
    enabled = true,
    -- "mip"      降采样链 + 逐级放大（默认，无 shader，最便宜）
    -- "gaussian" 两 pass 9-tap shader（质量更好，GPU 更贵）
    -- "none"     不模糊（调用方自己降级）
    mode = "mip",
}

local shader, shaderTried = nil, false

local scratch = {
    silhouette = { rt = nil, w = 0, h = 0 },
    ping = { rt = nil, w = 0, h = 0 },
    pong = { rt = nil, w = 0, h = 0 },
}

-- 降采样链的每一级：0=原尺寸输出，1..3=逐级减半
local mipSlots = {}

local MAX_DIM = 4096

--------------------------------------------------------------------------------
-- shader
--------------------------------------------------------------------------------

local function ensureShader()
    if not dgsBlurFilter.enabled then return nil end
    if isElement(shader) then return shader end
    if shaderTried then return nil end
    shaderTried = true

    if not fileExists("shader/blur.fx") then
        outputDebugString("[DGS4 Blur] shader/blur.fx 缺失，阴影降级为无模糊", 2)
        return nil
    end

    shader = dxCreateShader("shader/blur.fx", 0, 0, false, "all")
    if not isElement(shader) then
        outputDebugString("[DGS4 Blur] shader 编译失败，阴影降级为无模糊", 1)
        return nil
    end
    return shader
end

function dgsBlurFilter.isAvailable()
    return ensureShader() ~= nil
end

function dgsBlurFilter.getShader()
    return ensureShader()
end

--------------------------------------------------------------------------------
-- 共享临时 RT
--------------------------------------------------------------------------------

local function ensureScratch(slot, w, h)
    w, h = math.ceil(w), math.ceil(h)
    if w <= 0 or h <= 0 or w > MAX_DIM or h > MAX_DIM then return nil end

    if isElement(slot.rt) and slot.w == w and slot.h == h then
        return slot.rt
    end

    if isElement(slot.rt) then destroyElement(slot.rt) end
    slot.rt = dxCreateRenderTarget(w, h, true)
    slot.w, slot.h = w, h

    if not isElement(slot.rt) then
        outputDebugString("[DGS4 Blur] 临时 RT 创建失败 " .. w .. "x" .. h, 2)
        return nil
    end
    return slot.rt
end

-- 给调用方画"待模糊的剪影"用
function dgsBlurFilter.getSilhouette(w, h)
    return ensureScratch(scratch.silhouette, w, h)
end

--[[
两 pass 可分离模糊：source → (横向) ping → (纵向) pong。
返回 pong（含模糊结果）；失败返回 nil。

注意：调用前请确保当前渲染目标是屏幕（或调用方自己的 RT 之后会重新设置），
函数结束时会复位到屏幕。
]]
--------------------------------------------------------------------------------
-- mip 链（显式降采样 + 逐级放大）
--
-- 为什么不是真正的 mipmap：MTA 的 dxCreateRenderTarget 只有一级，没有 mip 链，
-- 也不能对 RT 调 GenerateMipMaps。但"降采样再放大"的效果等价于按 mip 采样 ——
-- 每一级都是把上一级按 1/2 缩放画进更小的 RT（线性过滤本身就是一次 box 平均），
-- 再逐级放大回原尺寸。总填充像素 ≈ 原尺寸的 1/2，远低于两次全尺寸 9-tap。
--------------------------------------------------------------------------------

local function ensureMipSlot(index, w, h)
    w, h = math.ceil(w), math.ceil(h)
    if w <= 0 or h <= 0 or w > MAX_DIM or h > MAX_DIM then return nil end

    local slot = mipSlots[index]
    if not slot then
        slot = { rt = nil, w = 0, h = 0 }
        mipSlots[index] = slot
    end

    if isElement(slot.rt) and slot.w == w and slot.h == h then
        return slot.rt
    end

    if isElement(slot.rt) then destroyElement(slot.rt) end
    slot.rt = dxCreateRenderTarget(w, h, true)
    slot.w, slot.h = w, h
    if not isElement(slot.rt) then return nil end
    return slot.rt
end

-- 半径 → 降采样级数：1 级≈1px，2 级≈3px，3 级≈7px
dgsBlurFilter.mipRatio = 0.75   -- mip 缩放倍率：0.5 快，0.75/0.85 过渡更连续

function dgsBlurFilter.setMipRatio(ratio)
    ratio = tonumber(ratio) or 0.5
    if ratio < 0.5 then ratio = 0.5 elseif ratio > 0.9 then ratio = 0.9 end
    dgsBlurFilter.mipRatio = ratio
end

local function mipLevelsFor(radius, w, h)
    -- 按半径取层数：每层缩小一倍，半径越大需要越小的 mip 才能形成足够宽的过渡。
    -- 半径 2→1 层，4→2，8~15→3，16+→4（上限 4，再多对视觉提升很小）。
    local ratio = dgsBlurFilter.mipRatio or 0.5
    local base = math.floor(math.log(radius) / math.log(2))
    if base < 1 then base = 1 end
    if base > 4 then base = 4 end
    local levels = math.ceil(base * math.log(0.5) / math.log(ratio))
    if levels < 1 then levels = 1 end
    if levels > 8 then levels = 8 end

    -- 目标太小就退一层：1/8 以下会把细笔画 alpha 打散。
    if w and h then
        local minDim = math.min(w, h)
        while levels > 1 and (minDim / (2 ^ levels)) < 6 do
            levels = levels - 1
        end
    end
    return levels
end

--[[
降采样链模糊：
    source(w×h) → 1/2 → 1/4 → 1/8 → 原路放大回 w×h
返回一张含模糊结果的 RT（或 source 本身当 radius<=0）。
不依赖 shader —— shader 编译失败也能用。
]]
function dgsBlurFilter.blurMip(source, w, h, radius)
    if not isElement(source) then return nil end
    radius = tonumber(radius) or 0
    if radius <= 0 then return source end

    local levels = mipLevelsFor(radius, w, h)
    local sizes = {}
    local cur, curW, curH = source, w, h

    --[[
    降/升采样必须用 "none" 混合：默认的 alpha 混合会让每次采样都乘一次 alpha，
    3 级下来细笔画（文字）的 alpha 会被平方衰减，阴影变得又暗又淡；
    颜色也会被预乘，出现黑边。"none" 直接覆盖，采样时由线性过滤做平均，
    RGBA 都保持正确。
    ]]
    dxSetBlendMode("overwrite")

    local function fail()
        dxSetRenderTarget()
        dxSetBlendMode("blend")
        return nil
    end

    -- 降采样
    for i = 1, levels do
        local ratio = dgsBlurFilter.mipRatio or 0.5
        local nw = math.max(1, math.floor(curW * ratio))
        local nh = math.max(1, math.floor(curH * ratio))
        local rt = ensureMipSlot(i, nw, nh)
        if not rt then return fail() end
        if not dxSetRenderTarget(rt, true) then return fail() end
        dxDrawImage(0, 0, nw, nh, cur, 0, 0, 0, 0xFFFFFFFF)
        sizes[i] = { w = nw, h = nh }
        cur, curW, curH = rt, nw, nh
    end

    -- 逐级放大（1/8 → 1/4 → 1/2 → 原尺寸），比一次性放大的过渡更平滑
    for i = levels - 1, 1, -1 do
        local dstW, dstH = sizes[i].w, sizes[i].h
        local rt = ensureMipSlot(i, dstW, dstH)
        if not rt then return fail() end
        if not dxSetRenderTarget(rt, true) then return fail() end
        dxDrawImage(0, 0, dstW, dstH, cur, 0, 0, 0, 0xFFFFFFFF)
        cur, curW, curH = rt, dstW, dstH
    end

    local full = ensureMipSlot(0, w, h)
    if not full then return fail() end
    if not dxSetRenderTarget(full, true) then return fail() end
    dxDrawImage(0, 0, w, h, cur, 0, 0, 0, 0xFFFFFFFF)
    dxSetRenderTarget()
    dxSetBlendMode("blend")
    return full
end

--------------------------------------------------------------------------------
-- gaussian（可选的高质量后端）
--------------------------------------------------------------------------------

function dgsBlurFilter.blurGaussian(source, w, h, radius)
    local sh = ensureShader()
    if not sh then return nil end
    if not isElement(source) then return nil end

    radius = tonumber(radius) or 0
    if radius <= 0 then return source end

    local ping = ensureScratch(scratch.ping, w, h)
    local pong = ensureScratch(scratch.pong, w, h)
    if not ping or not pong then return nil end

    -- pass 1: horizontal
    if not dxSetRenderTarget(ping, true) then
        dxSetRenderTarget()
        return nil
    end
    dxSetShaderValue(sh, "tex0", source)
    dxSetShaderValue(sh, "texelSize", 1 / w, 1 / h)
    dxSetShaderValue(sh, "direction", 1, 0)
    dxSetShaderValue(sh, "radius", radius)
    dxDrawImage(0, 0, w, h, sh)

    -- pass 2: vertical
    if not dxSetRenderTarget(pong, true) then
        dxSetRenderTarget()
        return nil
    end
    dxSetShaderValue(sh, "tex0", ping)
    dxSetShaderValue(sh, "direction", 0, 1)
    dxDrawImage(0, 0, w, h, sh)

    dxSetRenderTarget()
    return pong
end

--[[
统一入口：按 dgsBlurFilter.mode 选后端。
  "mip"      → 降采样链（默认；无 shader 依赖，填充量约为全尺寸的 1/2）
  "gaussian" → 两 pass 9-tap（质量更好；失败自动回退 mip）
  "none"     → 直接返回 source
返回一张含模糊结果的 RT；完全失败返回 nil（调用方降级为无模糊）。
]]
function dgsBlurFilter.blur(source, w, h, radius)
    if dgsBlurFilter.mode == "none" then return source end

    if dgsBlurFilter.mode == "gaussian" then
        local result = dgsBlurFilter.blurGaussian(source, w, h, radius)
        if result then return result end
        -- shader/RT 失败 → 回退到 mip 链
    end

    return dgsBlurFilter.blurMip(source, w, h, radius)
end

--[[
模糊的文字阴影。draw() 在一张 w×h 的透明画布上画白字，返回模糊好的新贴图，由调用的一方销毁；做不了返回 nil。
字的笔画细，用 shader/blurBox.fx 横竖各模糊一次，半径大时先缩小；intensity 越大阴影越浓。
]]
local textShaders = {}
local function textBlurShaders(level)
    local pair = textShaders[level]
    if not pair then
        pair = { dxCreateShader("shader/blurBox.fx", { MACRO_IsHorizontal = 1, MACRO_Level = level }), dxCreateShader("shader/blurBox.fx", { MACRO_Level = level }) }
        textShaders[level] = pair
    end
    if isElement(pair[1]) and isElement(pair[2]) then return pair[1], pair[2] end
end

local function copyInto(target, w, h, source)
    if not isElement(target) or not dxSetRenderTarget(target, true) then return false end
    dxSetBlendMode("overwrite")
    dxDrawImage(0, 0, w, h, source)
    dxSetBlendMode("blend")
    dxSetRenderTarget()
    return true
end

local steps = {}        -- 逐级放大用的画布
function dgsBlurText(w, h, radius, intensity, draw)
    if intensity <= 0 then return nil end
    local sheet = dgsBlurFilter.getSilhouette(w, h)
    if not sheet or not dxSetRenderTarget(sheet, true) then return nil end
    draw()
    dxSetRenderTarget()

    radius = math.min(math.max(1, radius), 112)
    local shrink = 1            -- 缩小多少倍再模糊，每级 3/4
    while shrink < 6 and radius / shrink > 14 do shrink = shrink * 4 / 3 end
    local level = math.min(14, math.max(4, math.ceil(radius / shrink / 2) * 2))
    local across, down = textBlurShaders(level)
    if not across then return nil end
    local gain = (radius > 8 and math.min(64, math.max(1, (radius / 12) ^ 2)) or 1) * intensity
    gain = math.sqrt(math.min(256, gain))
    local sw, sh = math.max(2, math.ceil(w / shrink)), math.max(2, math.ceil(h / shrink))
    local ping, pong = ensureScratch(scratch.ping, sw, sh), ensureScratch(scratch.pong, sw, sh)
    if not copyInto(ping, sw, sh, sheet) then return nil end
    for _, shaderNow in ipairs({ across, down }) do
        dgsSetShaderValueNow(shaderNow, "tapStep", math.min(1, radius / (level * shrink)))
        dgsSetShaderValueNow(shaderNow, "alphaGain", gain)
    end
    dgsSetShaderValueNow(across, "screenSource", ping)
    if not copyInto(pong, sw, sh, across) then return nil end
    dgsSetShaderValueNow(down, "screenSource", pong)
    if not copyInto(ping, sw, sh, down) then return nil end

    -- 一级一级放大回去，比一次放大平滑
    local source, i = ping, 0
    while shrink * 0.75 > 1.01 do
        shrink, i = shrink * 0.75, i + 1
        steps[i] = steps[i] or { w = 0, h = 0 }
        local uw, uh = math.ceil(w / shrink), math.ceil(h / shrink)
        local step = ensureScratch(steps[i], uw, uh)
        if not copyInto(step, uw, uh, source) then return nil end
        source = step
    end
    local out = dxCreateRenderTarget(w, h, true)
    if not isElement(out) then return nil end
    if not copyInto(out, w, h, source) then destroyElement(out) return nil end
    return out
end

function dgsBlurFilter.release()
    for _, slot in pairs(scratch) do
        if isElement(slot.rt) then destroyElement(slot.rt) end
        slot.rt, slot.w, slot.h = nil, 0, 0
    end
    for _, slot in pairs(mipSlots) do
        if isElement(slot.rt) then destroyElement(slot.rt) end
        slot.rt, slot.w, slot.h = nil, 0, 0
    end
    if isElement(shader) then destroyElement(shader) end
    shader, shaderTried = nil, false
end

function dgsBlurFilter.getStats()
    local live, bytes = 0, 0
    local function count(slot)
        if isElement(slot.rt) then
            live = live + 1
            bytes = bytes + slot.w * slot.h * 4
        end
    end
    for _, slot in pairs(scratch) do count(slot) end
    for _, slot in pairs(mipSlots) do count(slot) end
    return { textures = live, bytes = bytes, shader = isElement(shader), mode = dgsBlurFilter.mode }
end

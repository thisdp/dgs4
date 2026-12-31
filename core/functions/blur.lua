--[[
================================================================================
dgsBlurFilter — separable Gaussian blur (shader + shared temporary RTs)
================================================================================

Use: adjustable blur for element box-shadow / text shadow. Multiple offset dxDraw calls cannot blur;
content must first be drawn into an RT, then blurred with a shader.

Flow (caller's view):

    local sil = dgsBlurFilter.getSilhouette(w, h)   -- shared temporary RT
    dxSetRenderTarget(sil, true)
    ... draw the shapes/text to blur in a solid color ...
    dxSetRenderTarget()

    local blurred = dgsBlurFilter.blur(sil, w, h, radius)   -- internally two passes, horizontal + vertical
    -- blurred is another shared RT; dxDrawImage(blurred) directly or composite into your own cache RT

Resource strategy:
  · shader is created only once; missing file / compile failure → isAvailable() returns false, caller falls back
  · temporary RTs are globally shared (at most 3: silhouette + two ping-pong), resized on demand
  · RTs are not rebuilt every frame — only when the size changes

Note: blur() resets the render target to the screen when done (dxSetRenderTarget()),
so a caller about to composite into its own RT should call beginRender after blur().
================================================================================
]]

dgsBlurFilter = {
    enabled = true,
    -- "mip"      downsampling chain + upscaling level by level (default, no shader, cheapest)
    -- "gaussian" two-pass 9-tap shader (better quality, more GPU cost)
    -- "none"     no blur (caller falls back itself)
    mode = "mip",
}

local shader, shaderTried = nil, false

local scratch = {
    silhouette = { rt = nil, w = 0, h = 0 },
    ping = { rt = nil, w = 0, h = 0 },
    pong = { rt = nil, w = 0, h = 0 },
}

-- Each level of the downsampling chain: 0=original-size output, 1..3=halved each level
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
-- Shared temporary RT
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

-- For callers to draw the "silhouette to blur"
function dgsBlurFilter.getSilhouette(w, h)
    return ensureScratch(scratch.silhouette, w, h)
end

--[[
Two-pass separable blur: source → (horizontal) ping → (vertical) pong.
Returns pong (with the blurred result); nil on failure.

Note: make sure the current render target is the screen before calling (or the caller's own RT will be reset afterward);
the function resets it to the screen when done.
]]
--------------------------------------------------------------------------------
-- mip chain (explicit downsample + upscale level by level)
--
-- Why not real mipmaps: MTA's dxCreateRenderTarget has only one level, no mip chain,
-- and GenerateMipMaps cannot be called on an RT. But "downsample and upscale" is equivalent to sampling by mip —
-- each level draws the previous level scaled by 1/2 into a smaller RT (linear filtering itself is one box average),
-- then scales back up level by level. Total fill pixels ≈ 1/2 of the original size, far below two full-size 9-taps.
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

-- Radius → downsampling levels: 1 level ≈ 1px, 2 levels ≈ 3px, 3 levels ≈ 7px
dgsBlurFilter.mipRatio = 0.75   -- mip scale factor: 0.5 is fast, 0.75/0.85 transitions are smoother

function dgsBlurFilter.setMipRatio(ratio)
    ratio = tonumber(ratio) or 0.5
    if ratio < 0.5 then ratio = 0.5 elseif ratio > 0.9 then ratio = 0.9 end
    dgsBlurFilter.mipRatio = ratio
end

local function mipLevelsFor(radius, w, h)
    -- Choose levels by radius: each level halves; larger radius needs smaller mips to form a wide enough transition.
    -- Radius 2→1 level, 4→2, 8~15→3, 16+→4 (cap 4; more barely improves visuals).
    local ratio = dgsBlurFilter.mipRatio or 0.5
    local base = math.floor(math.log(radius) / math.log(2))
    if base < 1 then base = 1 end
    if base > 4 then base = 4 end
    local levels = math.ceil(base * math.log(0.5) / math.log(ratio))
    if levels < 1 then levels = 1 end
    if levels > 8 then levels = 8 end

    -- If the target is too small, drop a level: below 1/8 would scatter thin-stroke alpha.
    if w and h then
        local minDim = math.min(w, h)
        while levels > 1 and (minDim / (2 ^ levels)) < 6 do
            levels = levels - 1
        end
    end
    return levels
end

--[[
Downsampling-chain blur:
    source(w×h) → 1/2 → 1/4 → 1/8 → upscale back to w×h along the same path
Returns an RT with the blurred result (or source itself when radius<=0).
Does not depend on shaders — works even if shader compilation fails.
]]
function dgsBlurFilter.blurMip(source, w, h, radius)
    if not isElement(source) then return nil end
    radius = tonumber(radius) or 0
    if radius <= 0 then return source end

    local levels = mipLevelsFor(radius, w, h)
    local sizes = {}
    local cur, curW, curH = source, w, h

    --[[
    Down/upsampling must use "none" blending: default alpha blending multiplies alpha at every sample;
    after 3 levels the alpha of thin strokes (text) is squared away, making shadows darker and fainter;
    colors also get premultiplied and dark fringes appear. "none" overwrites directly; linear filtering averages on sampling,
    and RGBA all stay correct.
    ]]
    dxSetBlendMode("overwrite")

    local function fail()
        dxSetRenderTarget()
        dxSetBlendMode("blend")
        return nil
    end

    -- downsampling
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

    -- Upscale level by level (1/8 → 1/4 → 1/2 → original), smoother than a single upscale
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
-- gaussian (optional high-quality back end)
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
Unified entry: choose backend by dgsBlurFilter.mode.
  "mip"      → downsampling chain (default; no shader dependency, fill about 1/2 of full size)
  "gaussian" → two-pass 9-tap (better quality; falls back to mip on failure)
  "none"     → return source directly
Returns an RT with the blurred result; nil on total failure (caller falls back to no blur).
]]
function dgsBlurFilter.blur(source, w, h, radius)
    if dgsBlurFilter.mode == "none" then return source end

    if dgsBlurFilter.mode == "gaussian" then
        local result = dgsBlurFilter.blurGaussian(source, w, h, radius)
        if result then return result end
        -- shader/RT failure → fall back to the mip chain
    end

    return dgsBlurFilter.blurMip(source, w, h, radius)
end

--[[
Blurred text shadow. draw() draws white text on a w×h transparent canvas, returns a new blurred texture to be destroyed by the caller; returns nil if it cannot.
Text strokes are thin; use shader/blurBox.fx to blur horizontally and vertically, downscale first for large radii; larger intensity makes a denser shadow.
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

local steps = {}        -- Canvas used for upscaling
function dgsBlurText(w, h, radius, intensity, draw)
    if intensity <= 0 then return nil end
    local sheet = dgsBlurFilter.getSilhouette(w, h)
    if not sheet or not dxSetRenderTarget(sheet, true) then return nil end
    draw()
    dxSetRenderTarget()

    radius = math.min(math.max(1, radius), 112)
    local shrink = 1            -- How much to shrink before blurring; 3/4 per level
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

    -- Upscale back level by level; smoother than one upscale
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

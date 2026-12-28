--[[
================================================================================
dgsElementShadow — 元素 box-shadow（CSS 语义）
================================================================================

CSS 对应：`box-shadow: [inset] offset-x offset-y blur [spread] color`，
逗号分隔可写多条。

与 text-shadow 的分工：
  · text-shadow → richText.lua（对"文字剪影"做模糊）
  · box-shadow  → 本文件（对元素的圆角矩形盒子做阴影）

实现：
  · blur == 0  → 直接画偏移/内缩的圆角矩形（S0，无缓存，1 次绘制）
  · blur > 0   → 形状 → 临时 RT → dgsBlurFilter（mip 链默认） → 缓存 RT；之后每帧贴图
  · inset      → 用"整块白 + 抠洞"得到内阴影环，模糊后裁在盒子内

缓存键：形状尺寸/圆角/模糊/spread/inset（外阴影不含颜色与位置；
内阴影含偏移，因为偏移会改变洞的位置）。颜色与透明度在贴图时乘。

降级：
  · 模糊不可用 / RT 创建失败 → 退回实心偏移（外）或实心内缩（内）
================================================================================
]]

dgsElementShadow = {
    enabled = true,
    maxCaches = 48,
}

local mathfloor, mathceil, mathmax, mathmin = math.floor, math.ceil, math.max, math.min

local stats = { builds = 0, hits = 0, misses = 0, released = 0, bytes = 0 }

function dgsElementShadow.getStats()
    return stats
end

--------------------------------------------------------------------------------
-- 颜色乘透明度（0xAARRGGBB）
--------------------------------------------------------------------------------

function dgsElementShadow._alphaColor(color, alpha)
    local a = (mathfloor(color / 0x1000000) % 0x100) * (alpha or 1)
    a = mathfloor(a)
    if a < 0 then a = 0 elseif a > 255 then a = 255 end
    -- 保留 RGB，只替换 alpha（曾经把 RGB 一起清零，导致所有阴影都是黑色）
    return (color % 0x1000000) + a * 0x1000000
end

--------------------------------------------------------------------------------
-- 圆角矩形（参考 MTA wiki 的 dxDrawRoundedRectangle 配方）
--------------------------------------------------------------------------------

local CIRCLE_SEGMENTS = 16

local function drawRoundedRect(x, y, w, h, radius, color, postGUI)
    if w <= 0 or h <= 0 then return end

    if radius <= 0 then
        dxDrawRectangle(x, y, w, h, color, postGUI)
        return
    end

    radius = mathmin(radius, w / 2, h / 2)
    local ix, iy = x + radius, y + radius
    local iw, ih = w - radius * 2, h - radius * 2

    dxDrawRectangle(ix, y, iw, h, color, postGUI)
    dxDrawRectangle(x, iy, radius, ih, color, postGUI)
    dxDrawRectangle(ix + iw, iy, radius, ih, color, postGUI)

    dxDrawCircle(ix, iy, radius, 180, 270, color, color, CIRCLE_SEGMENTS, 1, postGUI)
    dxDrawCircle(ix + iw, iy, radius, 270, 360, color, color, CIRCLE_SEGMENTS, 1, postGUI)
    dxDrawCircle(ix + iw, iy + ih, radius, 0, 90, color, color, CIRCLE_SEGMENTS, 1, postGUI)
    dxDrawCircle(ix, iy + ih, radius, 90, 180, color, color, CIRCLE_SEGMENTS, 1, postGUI)
end

--------------------------------------------------------------------------------
-- 模糊缓存
--------------------------------------------------------------------------------

local caches = {}   -- key -> { rt, w, h, pad, lastUsed }
local live = 0

local function releaseKey(key)
    local cache = caches[key]
    if not cache then return end
    if isElement(cache.rt) then
        destroyElement(cache.rt)
        stats.bytes = stats.bytes - (cache.w * cache.h * 4)
    end
    caches[key] = nil
    live = live - 1
    stats.released = stats.released + 1
end

local function evictOne()
    local oldestKey, oldest = nil, math.huge
    for key, cache in pairs(caches) do
        local used = cache.lastUsed or 0
        if used < oldest then
            oldest = used
            oldestKey = key
        end
    end
    if oldestKey then releaseKey(oldestKey) end
end

local function getCache(key, builder)
    local cache = caches[key]
    if cache and isElement(cache.rt) then
        stats.hits = stats.hits + 1
        cache.lastUsed = getTickCount and getTickCount() or 0
        return cache
    end

    stats.misses = stats.misses + 1
    cache = builder()
    if not cache then return nil end

    caches[key] = cache
    live = live + 1
    cache.lastUsed = getTickCount and getTickCount() or 0

    if live > dgsElementShadow.maxCaches then evictOne() end
    return cache
end

-- 外阴影：形状 → 模糊 → 拷进缓存 RT
local function buildOuter(sw, sh, radius, blur)
    local pad = mathceil(blur * 1.5) + 2
    local tw, th = mathceil(sw) + pad * 2, mathceil(sh) + pad * 2
    if tw <= 0 or th <= 0 or tw > 4096 or th > 4096 then return nil end

    local sil = dgsBlurFilter.getSilhouette(tw, th)
    if not sil then return nil end

    if not dxSetRenderTarget(sil, true) then
        dxSetRenderTarget()
        return nil
    end
    dxSetBlendMode("overwrite")
    drawRoundedRect(pad, pad, sw, sh, radius, 0xFFFFFFFF, false)
    dxSetBlendMode("blend")
    dxSetRenderTarget()

    local blurred = dgsBlurFilter.blur(sil, tw, th, blur)
    if not blurred then return nil end

    local rt = dxCreateRenderTarget(tw, th, true)
    if not isElement(rt) then return nil end
    if not dxSetRenderTarget(rt, true) then
        destroyElement(rt)
        dxSetRenderTarget()
        return nil
    end
    dxDrawImage(0, 0, tw, th, blurred, 0, 0, 0, 0xFFFFFFFF)
    dxSetRenderTarget()

    stats.builds = stats.builds + 1
    stats.bytes = stats.bytes + tw * th * 4
    return { rt = rt, w = tw, h = th, pad = pad }
end

-- 内阴影：整块白 → 抠洞 → 模糊 → 裁在盒子内
local function buildInset(w, h, radius, blur, spread, ox, oy)
    w, h = mathceil(w), mathceil(h)
    if w <= 0 or h <= 0 or w > 4096 or h > 4096 then return nil end

    local sil = dgsBlurFilter.getSilhouette(w, h)
    if not sil then return nil end

    if not dxSetRenderTarget(sil, true) then
        dxSetRenderTarget()
        return nil
    end

    -- 白色 = 阴影区域；再用 "none" 混合把中间挖掉（写入透明）
    dxSetBlendMode("overwrite")
    dxDrawRectangle(0, 0, w, h, 0xFFFFFFFF)
    drawRoundedRect(ox + spread, oy + spread,
        w - spread * 2, h - spread * 2,
        mathmax(0, radius - spread), 0x00000000, false)
    dxSetBlendMode("blend")
    dxSetRenderTarget()

    local blurred = dgsBlurFilter.blur(sil, w, h, blur)
    if not blurred then return nil end

    local rt = dxCreateRenderTarget(w, h, true)
    if not isElement(rt) then return nil end
    if not dxSetRenderTarget(rt, true) then
        destroyElement(rt)
        dxSetRenderTarget()
        return nil
    end
    dxDrawImage(0, 0, w, h, blurred, 0, 0, 0, 0xFFFFFFFF)
    dxSetRenderTarget()

    stats.builds = stats.builds + 1
    stats.bytes = stats.bytes + w * h * 4
    return { rt = rt, w = w, h = h, pad = 0 }
end

--------------------------------------------------------------------------------
-- 单条阴影绘制
--------------------------------------------------------------------------------

local function drawOne(spec, x, y, w, h, radius, alpha, postGUI)
    local color = dgsElementShadow._alphaColor(spec.color, alpha)

    if spec.inset then
        local key = string.format("i|%d|%d|%d|%.2f|%.2f|%.2f|%.2f",
            mathfloor(w + 0.5), mathfloor(h + 0.5), mathfloor(radius + 0.5),
            spec.blur, spec.spread, spec.x, spec.y)

        local cache
        if spec.blur > 0 then
            cache = getCache(key, function()
                return buildInset(w, h, radius, spec.blur, spec.spread, spec.x, spec.y)
            end)
        end

        if cache then
            dxDrawImage(x, y, w, h, cache.rt, 0, 0, 0, color, postGUI)
        else
            -- 降级：实心内缩矩形（边线近似）
            drawRoundedRect(x + spec.spread + spec.x, y + spec.spread + spec.y,
                w - spec.spread * 2, h - spec.spread * 2,
                mathmax(0, radius - spec.spread), color, postGUI)
        end
        return
    end

    local sw = w + spec.spread * 2
    local sh = h + spec.spread * 2
    local r = mathmax(0, radius + spec.spread)
    local px = x + spec.x - spec.spread
    local py = y + spec.y - spec.spread

    if spec.blur <= 0 then
        drawRoundedRect(px, py, sw, sh, r, color, postGUI)
        return
    end

    local key = "o|" .. dgsTextShadow.cacheKey(spec, sw, sh, r)
    local cache = getCache(key, function()
        return buildOuter(sw, sh, r, spec.blur)
    end)

    if cache then
        dxDrawImage(px - cache.pad, py - cache.pad, cache.w, cache.h, cache.rt,
            0, 0, 0, color, postGUI)
    else
        -- 降级：无模糊实心偏移
        dxDrawRectangle(px, py, sw, sh, color, postGUI)
    end
end

--------------------------------------------------------------------------------
-- 对外绘制
--------------------------------------------------------------------------------

--[[
在元素自身渲染之前调用。
x, y, w, h 是元素在屏幕上的绝对矩形（cache.position / cache.size）。
返回是否绘制了阴影。
]]
function dgsElementShadow.draw(element, x, y, w, h)
    if not dgsElementShadow.enabled then return false end
    if not element or not element.dt then return false end
    if w <= 0 or h <= 0 then return false end

    local dt = element.dt
    local raw = dt.boxShadow
    if raw == nil then return false end

    -- 解析结果缓存在元素上（raw 换了才重新解析）
    if dt._boxShadowRaw ~= raw then
        dt._boxShadowRaw = raw
        dt._boxShadowList = dgsTextShadow.parseBox(raw)
    end

    local list = dt._boxShadowList
    if not list or #list == 0 then return false end

    local radius = tonumber(dt.borderRadius) or 0
    local alpha = dt.cache.alpha or 1
    local postGUI = dt.postGUI

    -- CSS：先声明的阴影画在上层 → 倒序绘制
    for i = #list, 1, -1 do
        drawOne(list[i], x, y, w, h, radius, alpha, postGUI)
    end

    return true
end

-- 兼容旧接口：返回第一条解析后的规范
function dgsElementShadow.normalize(shadow)
    local list = dgsTextShadow.parseBox(shadow)
    return list and list[1] or nil
end

function dgsElementShadow.flush()
    for key in pairs(caches) do releaseKey(key) end
    live = 0
    stats.bytes = 0
end

function dgsElementShadow.getCount()
    return live
end

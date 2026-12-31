--[[
================================================================================
dgsElementShadow — element box-shadow (CSS semantics)
================================================================================

CSS equivalent: `box-shadow: [inset] offset-x offset-y blur [spread] color`,
comma-separated for multiple shadows.

Division of labor with text-shadow:
  · text-shadow → richText.lua (blurs the "text silhouette")
  · box-shadow  → this file (shadows the element's rounded-rectangle box)

Implementation:
  · blur == 0  → draw the offset/inset rounded rectangle directly (S0, no cache, 1 draw)
  · blur > 0   → shape → temporary RT → dgsBlurFilter (mip chain by default) → cache RT; then blit each frame
  · inset      → "whole white block + hole" gives the inner shadow ring; after blurring, clipped inside the box

Cache key: shape size/corner radius/blur/spread/inset (outer shadows exclude color and position;
inner shadows include offset because it moves the hole). Color and alpha are multiplied when blitting.

Fallback:
  · blur unavailable / RT creation fails → solid offset (outer) or solid inset (inner)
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
-- Color multiplied by alpha (0xAARRGGBB)
--------------------------------------------------------------------------------

function dgsElementShadow._alphaColor(color, alpha)
    local a = (mathfloor(color / 0x1000000) % 0x100) * (alpha or 1)
    a = mathfloor(a)
    if a < 0 then a = 0 elseif a > 255 then a = 255 end
    -- Keep RGB and replace only alpha (once the RGB was zeroed too, making all shadows black)
    return (color % 0x1000000) + a * 0x1000000
end

--------------------------------------------------------------------------------
-- Rounded rectangle (following the dxDrawRoundedRectangle recipe on the MTA wiki)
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
-- Blur cache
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

-- Outer shadow: shape → blur → copy into the cache RT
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

-- Inner shadow: whole white block → cut hole → blur → clip inside the box
local function buildInset(w, h, radius, blur, spread, ox, oy)
    w, h = mathceil(w), mathceil(h)
    if w <= 0 or h <= 0 or w > 4096 or h > 4096 then return nil end

    local sil = dgsBlurFilter.getSilhouette(w, h)
    if not sil then return nil end

    if not dxSetRenderTarget(sil, true) then
        dxSetRenderTarget()
        return nil
    end

    -- White = shadow area; then use "none" blending to cut out the middle (write transparent)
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
-- Draw a single shadow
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
            -- Fallback: solid inset rectangle (approximate edges)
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
        -- Fallback: solid offset with no blur
        dxDrawRectangle(px, py, sw, sh, color, postGUI)
    end
end

--------------------------------------------------------------------------------
-- Public drawing
--------------------------------------------------------------------------------

--[[
Called before the element renders itself.
x, y, w, h are the element's absolute rectangle on screen (cache.position / cache.size).
Returns whether a shadow was drawn.
]]
function dgsElementShadow.draw(element, x, y, w, h)
    if not dgsElementShadow.enabled then return false end
    if not element or not element.dt then return false end
    if w <= 0 or h <= 0 then return false end

    local dt = element.dt
    local raw = dt.boxShadow
    if raw == nil then return false end

    -- The parsed result is cached on the element (reparsed only when raw changes)
    if dt._boxShadowRaw ~= raw then
        dt._boxShadowRaw = raw
        dt._boxShadowList = dgsTextShadow.parseBox(raw)
    end

    local list = dt._boxShadowList
    if not list or #list == 0 then return false end

    local radius = dt.box and mathmax(dgsBoxStyle.resolveRadii(dt.box, w, h)) or 0
    local alpha = dt.cache.alpha or 1
    local postGUI = dt.postGUI

    -- CSS: shadows declared first are drawn on top → draw in reverse
    for i = #list, 1, -1 do
        drawOne(list[i], x, y, w, h, radius, alpha, postGUI)
    end

    return true
end

-- Compatibility with the old interface: return the first parsed spec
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

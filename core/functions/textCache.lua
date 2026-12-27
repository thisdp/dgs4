--[[
================================================================================
dgsTextCache — 可替换后端的离屏缓存
================================================================================

为什么需要它：

  · 文本一旦带 shadow，每次绘制都要多画一遍（2 倍 draw call）；富文本 N 段
    就是 2N。**带 shadow 的文本强制走缓存**：内容只在变化时画一次，之后每帧
    只 blit 一张图。
  · 多颜色/多字体富文本同理（N 段 → N 次 dxDrawText），静态文本缓存收益最大。

后端（backend）：

  "rt"      每个缓存一张 dxCreateRenderTarget（当前实现）
  "atlas"   共享图集，多张小图合并（后续；接口已按 getTexture/blit 设计）
  "texture" 烘焙成静态 dxCreateTexture（后续；RT → 像素 → texture，或用 RT
            作为中间层再拷贝）

对外只暴露 `get / release / setBackend / getStats / flush`，渲染器拿到的
cache 对象只认 `beginRender / endRender / getTexture / isDirty / markDirty /
getSize` 这五个方法 —— 换后端时渲染器不用改。

MTA 约束：
  · dxSetRenderTarget 后所有绘制坐标仍是屏幕坐标，所以调用方必须把内容
    平移到 (0,0)（渲染器用 _ox/_oy 做这件事）。
  · 必须成对调用 endRender()（无参数 = 切回屏幕），否则后续整个 UI 都画进 RT。
================================================================================
]]

dgsTextCache = {
    backend = "rt",
    maxCaches = 64,
}

local mathceil, mathmax = math.ceil, math.max

local stats = { caches = 0, builds = 0, hits = 0, misses = 0, released = 0, bytes = 0 }

function dgsTextCache.getStats()
    return stats
end

function dgsTextCache.resetStats()
    stats.builds, stats.hits, stats.misses, stats.released = 0, 0, 0, 0
end

--------------------------------------------------------------------------------
-- cache 对象
--------------------------------------------------------------------------------

local Cache = {}
Cache.__index = Cache

function Cache:getTexture()
    return self.texture
end

function Cache:getSize()
    return self.w, self.h
end

function Cache:isDirty()
    return self.dirty
end

function Cache:markDirty()
    self.dirty = true
end

function Cache:clearDirty()
    self.dirty = false
end

function Cache:beginRender()
    if not isElement(self.texture) then return false end
    if not dxSetRenderTarget(self.texture, true) then return false end
    self.lastUsed = getTickCount and getTickCount() or 0
    return true
end

function Cache:endRender()
    dxSetRenderTarget()
end

function Cache:release()
    if isElement(self.texture) then
        destroyElement(self.texture)
        stats.bytes = stats.bytes - (self.w * self.h * 4)
    end
    self.texture = nil
    self.dirty = true
    stats.released = stats.released + 1
end

--------------------------------------------------------------------------------
-- 管理器
--------------------------------------------------------------------------------

local byOwner = setmetatable({}, { __mode = "k" })
local liveCount = 0

local function _evictOne()
    -- 找到最久未使用的缓存释放（简单 LRU；数量上限很小，线性扫描足够）
    local oldestOwner, oldest = nil, math.huge
    for owner, cache in pairs(byOwner) do
        local used = cache.lastUsed or 0
        if used < oldest then
            oldest = used
            oldestOwner = owner
        end
    end
    if oldestOwner then
        dgsTextCache.release(oldestOwner)
    end
end

function dgsTextCache.release(owner)
    local cache = byOwner[owner]
    if not cache then return false end
    cache:release()
    byOwner[owner] = nil
    liveCount = liveCount - 1
    return true
end

--[[
取（或创建）owner 的缓存。
尺寸变化会重建；后端不支持时返回 nil（调用方退回直接绘制）。
]]
function dgsTextCache.get(owner, w, h)
    w, h = mathmax(1, mathceil(w)), mathmax(1, mathceil(h))

    local cache = byOwner[owner]
    if cache and cache.w == w and cache.h == h and isElement(cache.texture) then
        stats.hits = stats.hits + 1
        cache.lastUsed = getTickCount and getTickCount() or 0
        return cache
    end

    if cache then
        cache:release()
    else
        cache = setmetatable({ owner = owner, dirty = true }, Cache)
        stats.caches = stats.caches + 1
        liveCount = liveCount + 1
    end

    cache.w, cache.h = w, h
    cache.dirty = true
    cache.lastUsed = getTickCount and getTickCount() or 0

    if dgsTextCache.backend == "rt" then
        cache.texture = dxCreateRenderTarget(w, h, true)
    else
        -- 未实现的后端：调用方会退回直接绘制
        cache.texture = nil
    end

    if not isElement(cache.texture) then
        byOwner[owner] = nil
        liveCount = liveCount - 1
        return nil
    end

    stats.misses = stats.misses + 1
    stats.builds = stats.builds + 1
    stats.bytes = stats.bytes + (w * h * 4)

    if not cache.counted then
        cache.counted = true
    end

    byOwner[owner] = cache

    if liveCount > dgsTextCache.maxCaches then
        _evictOne()
    end

    return cache
end

function dgsTextCache.flush()
    for owner in pairs(byOwner) do
        local cache = byOwner[owner]
        if cache then cache:release() end
        byOwner[owner] = nil
    end
    liveCount = 0
    stats.bytes = 0
end

function dgsTextCache.setMaxCaches(n)
    dgsTextCache.maxCaches = mathmax(1, tonumber(n) or 64)
end

function dgsTextCache.setBackend(name)
    if name == "rt" or name == "atlas" or name == "texture" then
        if name ~= dgsTextCache.backend then
            dgsTextCache.backend = name
            dgsTextCache.flush()
        end
        return true
    end
    return false
end

function dgsTextCache.getCount()
    return liveCount
end

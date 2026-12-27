--[[
================================================================================
DGS4 - RenderTarget Cache Manager (分层缓存系统)
================================================================================

这是一个分层 RenderTarget 缓存管理系统，提供三层缓存策略：

【缓存层级】
第一层：无缓存（直接渲染）
  - 适用场景：频繁变化、尺寸大、寿命短的元素
  - 特点：无显存占用，每次渲染都是实时绘制

第二层：独立 RenderTarget 缓存
  - 适用场景：中等尺寸、内容稳定、需要独立控制的元素
  - 特点：每个元素拥有独立的 RenderTarget，灵活但显存开销大

第三层：共享图集缓存（Atlas Cache）
  - 适用场景：小尺寸、数量多、内容稳定的元素
  - 特点：多个元素共享一个大图集，显存利用率高

【API 使用】

第二层缓存（独立 RenderTarget）：
    self.rtCache = dgsRtCacheManager.getCache(self, width, height)
    if self.rtCache:beginRender() then
        -- 渲染操作
        self.rtCache:endRender()
    end
    dxDrawImage(x, y, w, h, self.rtCache.texture)

第三层缓存（共享图集）：
    local slot = dgsRtCacheManager.getAtlasSlot(self, width, height)
    if slot then
        if slot:beginRender() then
            -- 渲染操作（只渲染到分配的区域）
            slot:endRender()
        end
        -- 绘制时使用 UV 坐标
        dxDrawImageSection(x, y, w, h, 
            slot.u, slot.v, slot.width, slot.height, 
            slot.atlas.texture)
    end

================================================================================
]]

----------------------------------------------------------------
-- 全局缓存管理状态
----------------------------------------------------------------

-- 所有活动的缓存 { [element] = cacheData }
gRtCacheRegistry = {}

-- 统计信息
gRtCacheStats = {
    totalMemory = 0,      -- 总显存使用（字节）
    cacheCount = 0,       -- 缓存数量（独立缓存）
    atlasCount = 0,       -- 图集数量
    atlasSlotCount = 0,   -- 图集槽位数量
    hitCount = 0,         -- 缓存命中次数
    missCount = 0,        -- 缓存未命中次数
}

-- 配置
gRtCacheConfig = {
    autoReleaseTime = 30,    -- 自动释放时间（秒），0 = 禁用
    maxMemory = 128 * 1024 * 1024,  -- 最大显存限制（128MB）
    enableStats = true,      -- 启用统计
    
    -- 图集配置
    atlasSize = 1024,        -- 单个图集尺寸 (1024x1024)
    atlasMaxCount = 4,       -- 最大图集数量
    atlasSlotPadding = 2,    -- 槽位间距（防止纹理渗透）
    atlasPromoteTime = 10,   -- 独立缓存晋升到图集的时间（秒）
}

----------------------------------------------------------------
-- 第三层：图集缓存管理
----------------------------------------------------------------

-- 图集列表
gRtAtlasList = {}

-- 图集槽位注册表 { [element] = slotData }
gRtAtlasSlotRegistry = {}

-- 图集槽位宏定义
local slotIdGen = dgsIDGenerator()
define "gatlasTexture"     (slotIdGen())  -- 图集纹理
define "gatlasWidth"       (slotIdGen())  -- 图集宽度
define "gatlasHeight"      (slotIdGen())  -- 图集高度
define "gatlasSlots"       (slotIdGen())  -- 已分配槽位列表
define "gatlasFreeSpaces"  (slotIdGen())  -- 空闲空间列表
define "gatlasMemory"      (slotIdGen())  -- 显存占用

define "gslotOwner"        (slotIdGen())  -- 所属元素
define "gslotAtlas"        (slotIdGen())  -- 所属图集
define "gslotX"            (slotIdGen())  -- 槽位X坐标
define "gslotY"            (slotIdGen())  -- 槽位Y坐标
define "gslotWidth"        (slotIdGen())  -- 槽位宽度
define "gslotHeight"       (slotIdGen())  -- 槽位高度
define "gslotDirty"        (slotIdGen())  -- 脏标记
define "gslotLastUsed"     (slotIdGen())  -- 最后使用时间
define "gslotU"            (slotIdGen())  -- UV坐标U
define "gslotV"            (slotIdGen())  -- UV坐标V

----------------------------------------------------------------
-- dgsRtCacheManager 模块
----------------------------------------------------------------

dgsRtCacheManager = {}

----------------------------------------------------------------
-- 第二层：独立 RenderTarget 缓存
----------------------------------------------------------------

--[[
创建或获取缓存（第二层：独立 RenderTarget）

@param element DGS 元素
@param width 缓存宽度
@param height 缓存高度
@param options 可选参数
    - format: 纹理格式 (默认 "rgba")
    - autoResize: 是否自动调整大小 (默认 true)
    - padding: 边距像素 (默认 0)
@return cacheData 缓存数据对象
]]
function dgsRtCacheManager.getCache(element, width, height, options)
    if not element or not element:isValid() then
        return nil
    end
    
    options = options or {}
    
    -- 检查是否已有缓存
    local existingCache = gRtCacheRegistry[element]
    if existingCache then
        -- 如果是图集缓存，先释放
        if existingCache[grtcCacheLayer] == 3 then
            dgsRtCacheManager.releaseAtlasSlot(element)
            existingCache = nil
        else
            -- 检查尺寸是否需要调整
            local needResize = false
            if options.autoResize ~= false then
                local padding = options.padding or 0
                local targetW = math.ceil(width) + padding * 2
                local targetH = math.ceil(height) + padding * 2
                
                if existingCache[grtcWidth] ~= targetW or existingCache[grtcHeight] ~= targetH then
                    needResize = true
                end
            end
            
            if needResize then
                -- 重建缓存
                dgsRtCacheManager._recreateCache(existingCache, width, height, options)
            end
            
            -- 更新最后使用时间
            existingCache[grtcLastUsed] = getTickCount()
            return existingCache
        end
    end
    
    -- 创建新缓存
    local cache = dgsRtCacheManager._createCache(element, width, height, options)
    if cache then
        gRtCacheRegistry[element] = cache
        gRtCacheStats.cacheCount = gRtCacheStats.cacheCount + 1
    end
    
    return cache
end

--[[
创建新缓存（内部函数）
]]
function dgsRtCacheManager._createCache(element, width, height, options)
    options = options or {}
    local padding = options.padding or 0
    local format = options.format or "rgba"
    
    local actualW = math.ceil(width) + padding * 2
    local actualH = math.ceil(height) + padding * 2
    
    -- 确保最小尺寸
    actualW = math.max(1, actualW)
    actualH = math.max(1, actualH)
    
    -- 检查显存限制
    local requiredMemory = actualW * actualH * 4  -- RGBA = 4 bytes
    if gRtCacheStats.totalMemory + requiredMemory > gRtCacheConfig.maxMemory then
        -- 尝试释放未使用的缓存
        dgsRtCacheManager._cleanup(requiredMemory)
        
        -- 再次检查
        if gRtCacheStats.totalMemory + requiredMemory > gRtCacheConfig.maxMemory then
            outputDebugString("[DGS RT Cache] Memory limit reached, cannot create cache")
            return nil
        end
    end
    
    -- 创建 RenderTarget
    local texture = dxCreateRenderTarget(actualW, actualH, true)
    if not texture then
        outputDebugString("[DGS RT Cache] Failed to create RenderTarget")
        return nil
    end
    
    local cache = {}
    cache[grtcTexture] = texture
    cache[grtcWidth] = actualW
    cache[grtcHeight] = actualH
    cache[grtcDirty] = true
    cache[grtcOwner] = element
    cache[grtcLastUsed] = getTickCount()
    cache[grtcCacheLayer] = 2  -- 第二层：独立缓存
    cache[grtcProperties] = {
        padding = padding,
        format = format,
        options = options
    }
    
    -- 更新统计
    gRtCacheStats.totalMemory = gRtCacheStats.totalMemory + requiredMemory
    
    return cache
end

--[[
重建缓存（内部函数）
]]
function dgsRtCacheManager._recreateCache(cache, width, height, options)
    options = options or {}
    local padding = cache[grtcProperties].padding
    local format = cache[grtcProperties].format
    
    local actualW = math.ceil(width) + padding * 2
    local actualH = math.ceil(height) + padding * 2
    
    actualW = math.max(1, actualW)
    actualH = math.max(1, actualH)
    
    -- 如果尺寸相同，不需要重建
    if cache[grtcWidth] == actualW and cache[grtcHeight] == actualH then
        return
    end
    
    -- 销毁旧纹理
    if isElement(cache[grtcTexture]) then
        destroyElement(cache[grtcTexture])
    end
    
    -- 创建新纹理
    local texture = dxCreateRenderTarget(actualW, actualH, true)
    if not texture then
        outputDebugString("[DGS RT Cache] Failed to recreate RenderTarget")
        return
    end
    
    -- 更新统计
    local oldMemory = cache[grtcWidth] * cache[grtcHeight] * 4
    local newMemory = actualW * actualH * 4
    gRtCacheStats.totalMemory = gRtCacheStats.totalMemory - oldMemory + newMemory
    
    -- 更新缓存数据
    cache[grtcTexture] = texture
    cache[grtcWidth] = actualW
    cache[grtcHeight] = actualH
    cache[grtcDirty] = true
end

--[[
释放缓存

@param element DGS 元素
@return boolean 是否成功释放
]]
function dgsRtCacheManager.releaseCache(element)
    local cache = gRtCacheRegistry[element]
    if not cache then
        return false
    end
    
    -- 根据缓存层级处理
    if cache[grtcCacheLayer] == 3 then
        -- 图集缓存
        return dgsRtCacheManager.releaseAtlasSlot(element)
    end
    
    -- 独立缓存：销毁纹理
    if isElement(cache[grtcTexture]) then
        destroyElement(cache[grtcTexture])
    end
    
    -- 更新统计
    local memory = cache[grtcWidth] * cache[grtcHeight] * 4
    gRtCacheStats.totalMemory = gRtCacheStats.totalMemory - memory
    gRtCacheStats.cacheCount = gRtCacheStats.cacheCount - 1
    
    -- 从注册表移除
    gRtCacheRegistry[element] = nil
    
    return true
end

----------------------------------------------------------------
-- 第三层：共享图集缓存
----------------------------------------------------------------

--[[
创建新图集（内部函数）

@return atlas 图集对象
]]
function dgsRtCacheManager._createAtlas()
    -- 检查图集数量限制
    if #gRtAtlasList >= gRtCacheConfig.atlasMaxCount then
        return nil
    end
    
    local size = gRtCacheConfig.atlasSize
    local texture = dxCreateRenderTarget(size, size, true)
    if not texture then
        outputDebugString("[DGS RT Cache] Failed to create atlas RenderTarget")
        return nil
    end
    
    local atlas = {}
    atlas[gatlasTexture] = texture
    atlas[gatlasWidth] = size
    atlas[gatlasHeight] = size
    atlas[gatlasSlots] = {}  -- 已分配槽位
    atlas[gatlasFreeSpaces] = {
        { x = 0, y = 0, w = size, h = size }
    }
    atlas[gatlasMemory] = size * size * 4
    
    table.insert(gRtAtlasList, atlas)
    gRtCacheStats.atlasCount = gRtCacheStats.atlasCount + 1
    gRtCacheStats.totalMemory = gRtCacheStats.totalMemory + atlas[gatlasMemory]
    
    return atlas
end

--[[
在图集中分配槽位（使用最佳适应算法）

@param atlas 图集对象
@param width 需要的宽度
@param height 需要的高度
@return slot 槽位信息，或 nil 如果无法分配
]]
function dgsRtCacheManager._allocateSlot(atlas, width, height)
    local padding = gRtCacheConfig.atlasSlotPadding
    local paddedW = width + padding * 2
    local paddedH = height + padding * 2
    
    local freeSpaces = atlas[gatlasFreeSpaces]
    local bestIndex = nil
    local bestFit = nil
    local bestWaste = math.huge
    
    -- 寻找最佳适应空间
    for i, space in ipairs(freeSpaces) do
        if space.w >= paddedW and space.h >= paddedH then
            local waste = (space.w * space.h) - (paddedW * paddedH)
            if waste < bestWaste then
                bestIndex = i
                bestFit = space
                bestWaste = waste
            end
        end
    end
    
    if not bestFit then
        return nil
    end
    
    -- 分配槽位
    local slot = {}
    slot[gslotOwner] = nil  -- 稍后设置
    slot[gslotAtlas] = atlas
    slot[gslotX] = bestFit.x + padding
    slot[gslotY] = bestFit.y + padding
    slot[gslotWidth] = width
    slot[gslotHeight] = height
    slot[gslotDirty] = true
    slot[gslotLastUsed] = getTickCount()
    
    -- 计算 UV 坐标
    local atlasW = atlas[gatlasWidth]
    local atlasH = atlas[gatlasHeight]
    slot[gslotU] = slot[gslotX]
    slot[gslotV] = slot[gslotY]
    
    -- 更新空闲空间列表（分割剩余空间）
    table.remove(freeSpaces, bestIndex)
    
    -- 右侧剩余空间
    if bestFit.w > paddedW then
        table.insert(freeSpaces, {
            x = bestFit.x + paddedW,
            y = bestFit.y,
            w = bestFit.w - paddedW,
            h = paddedH
        })
    end
    
    -- 下方剩余空间
    if bestFit.h > paddedH then
        table.insert(freeSpaces, {
            x = bestFit.x,
            y = bestFit.y + paddedH,
            w = bestFit.w,
            h = bestFit.h - paddedH
        })
    end
    
    -- 记录槽位
    table.insert(atlas[gatlasSlots], slot)
    
    return slot
end

--[[
释放图集中的槽位

@param slot 槽位对象
]]
function dgsRtCacheManager._freeSlot(slot)
    local atlas = slot[gslotAtlas]
    if not atlas then return end
    
    -- 从槽位列表移除
    for i, s in ipairs(atlas[gatlasSlots]) do
        if s == slot then
            table.remove(atlas[gatlasSlots], i)
            break
        end
    end
    
    -- 将空间归还到空闲列表（简化处理，不合并相邻空间）
    local padding = gRtCacheConfig.atlasSlotPadding
    table.insert(atlas[gatlasFreeSpaces], {
        x = slot[gslotX] - padding,
        y = slot[gslotY] - padding,
        w = slot[gslotWidth] + padding * 2,
        h = slot[gslotHeight] + padding * 2
    })
end

--[[
获取或创建图集槽位（第三层：共享图集缓存）

@param element DGS 元素
@param width 需要的宽度
@param height 需要的高度
@return slot 槽位对象
]]
function dgsRtCacheManager.getAtlasSlot(element, width, height)
    if not element or not element:isValid() then
        return nil
    end
    
    width = math.ceil(width)
    height = math.ceil(height)
    
    -- 检查尺寸限制（不能超过图集大小）
    local maxSize = gRtCacheConfig.atlasSize - gRtCacheConfig.atlasSlotPadding * 2
    if width > maxSize or height > maxSize then
        -- 尺寸太大，回退到独立缓存
        return nil
    end
    
    -- 检查是否已有槽位
    local existingSlot = gRtAtlasSlotRegistry[element]
    if existingSlot then
        -- 检查尺寸是否匹配
        if existingSlot[gslotWidth] == width and existingSlot[gslotHeight] == height then
            existingSlot[gslotLastUsed] = getTickCount()
            return existingSlot
        else
            -- 尺寸不匹配，重新分配
            dgsRtCacheManager.releaseAtlasSlot(element)
        end
    end
    
    -- 寻找或创建合适的图集
    local slot = nil
    for _, atlas in ipairs(gRtAtlasList) do
        slot = dgsRtCacheManager._allocateSlot(atlas, width, height)
        if slot then
            break
        end
    end
    
    -- 如果没有找到合适空间，创建新图集
    if not slot then
        local atlas = dgsRtCacheManager._createAtlas()
        if atlas then
            slot = dgsRtCacheManager._allocateSlot(atlas, width, height)
        end
    end
    
    if not slot then
        return nil
    end
    
    -- 设置所有者
    slot[gslotOwner] = element
    
    -- 注册槽位
    gRtAtlasSlotRegistry[element] = slot
    gRtCacheStats.atlasSlotCount = gRtCacheStats.atlasSlotCount + 1
    
    -- 创建缓存条目（用于统一管理）
    local cache = {}
    cache[grtcCacheLayer] = 3  -- 第三层：图集缓存
    cache[grtcAtlasSlot] = slot
    cache[grtcOwner] = element
    cache[grtcLastUsed] = getTickCount()
    cache[grtcDirty] = true
    gRtCacheRegistry[element] = cache
    
    return slot
end

--[[
释放图集槽位

@param element DGS 元素
@return boolean 是否成功释放
]]
function dgsRtCacheManager.releaseAtlasSlot(element)
    local slot = gRtAtlasSlotRegistry[element]
    if not slot then
        return false
    end
    
    -- 释放槽位空间
    dgsRtCacheManager._freeSlot(slot)
    
    -- 从注册表移除
    gRtAtlasSlotRegistry[element] = nil
    gRtCacheRegistry[element] = nil
    gRtCacheStats.atlasSlotCount = gRtCacheStats.atlasSlotCount - 1
    
    return true
end

--[[
开始渲染到图集槽位

@param slot 槽位对象
@return boolean 是否成功
]]
function dgsRtCacheManager.beginAtlasRender(slot)
    if not slot then
        return false
    end
    
    local atlas = slot[gslotAtlas]
    if not atlas or not isElement(atlas[gatlasTexture]) then
        return false
    end
    
    -- 设置渲染目标
    dxSetRenderTarget(atlas[gatlasTexture], false)
    
    -- 设置剪裁区域（只渲染到槽位区域）
    -- 注意：MTA 的 dxSetRenderTarget 不支持直接设置偏移
    -- 需要在渲染时手动偏移坐标
    
    return true
end

--[[
结束渲染到图集槽位

@param slot 槽位对象
]]
function dgsRtCacheManager.endAtlasRender(slot)
    if not slot then
        return
    end
    
    dxSetRenderTarget(nil)
    slot[gslotDirty] = false
    slot[gslotLastUsed] = getTickCount()
end

--[[
获取图集槽位的绘制信息

@param element DGS 元素
@return texture, u, v, w, h 或 nil
]]
function dgsRtCacheManager.getAtlasDrawInfo(element)
    local slot = gRtAtlasSlotRegistry[element]
    if not slot then
        return nil
    end
    
    local atlas = slot[gslotAtlas]
    if not atlas then
        return nil
    end
    
    slot[gslotLastUsed] = getTickCount()
    
    return atlas[gatlasTexture], slot[gslotU], slot[gslotV], slot[gslotWidth], slot[gslotHeight]
end

----------------------------------------------------------------
-- 缓存晋升机制：从独立缓存晋升到图集
----------------------------------------------------------------

--[[
检查并晋升符合条件的独立缓存到图集

此函数会定期调用，将长时间未变化的独立缓存合并到图集中
]]
function dgsRtCacheManager._promoteToAtlas()
    local currentTime = getTickCount()
    local promoteTime = gRtCacheConfig.atlasPromoteTime * 1000
    
    for element, cache in pairs(gRtCacheRegistry) do
        -- 只处理独立缓存
        if cache[grtcCacheLayer] == 2 then
            local idleTime = currentTime - cache[grtcLastUsed]
            
            -- 检查是否满足晋升条件
            if idleTime > promoteTime and not cache[grtcDirty] then
                local width = cache[grtcWidth]
                local height = cache[grtcHeight]
                
                -- 检查尺寸是否适合图集
                local maxSize = gRtCacheConfig.atlasSize - gRtCacheConfig.atlasSlotPadding * 2
                if width <= maxSize and height <= maxSize then
                    -- 尝试分配图集槽位
                    local slot = dgsRtCacheManager.getAtlasSlot(element, width, height)
                    
                    if slot then
                        -- 将内容复制到图集
                        local texture = cache[grtcTexture]
                        if isElement(texture) then
                            if dgsRtCacheManager.beginAtlasRender(slot) then
                                -- 绘制原纹理到槽位
                                dxDrawImage(slot[gslotX], slot[gslotY], width, height, texture)
                                dgsRtCacheManager.endAtlasRender(slot)
                            end
                            
                            -- 销毁原纹理
                            destroyElement(texture)
                            
                            -- 更新统计
                            local memory = width * height * 4
                            gRtCacheStats.totalMemory = gRtCacheStats.totalMemory - memory
                            gRtCacheStats.cacheCount = gRtCacheStats.cacheCount - 1
                        end
                    end
                end
            end
        end
    end
end

----------------------------------------------------------------
-- 通用缓存操作
----------------------------------------------------------------

--[[
标记缓存为脏

@param element DGS 元素
]]
function dgsRtCacheManager.markDirty(element)
    local cache = gRtCacheRegistry[element]
    if not cache then return end
    
    if cache[grtcCacheLayer] == 3 then
        -- 图集缓存
        local slot = cache[grtcAtlasSlot]
        if slot then
            slot[gslotDirty] = true
        end
    else
        -- 独立缓存
        cache[grtcDirty] = true
    end
end

--[[
检查缓存是否为脏

@param element DGS 元素
@return boolean
]]
function dgsRtCacheManager.isDirty(element)
    local cache = gRtCacheRegistry[element]
    if not cache then return true end
    
    if cache[grtcCacheLayer] == 3 then
        local slot = cache[grtcAtlasSlot]
        return slot and slot[gslotDirty] or true
    else
        return cache[grtcDirty]
    end
end

--[[
开始渲染到缓存

@param cache 缓存对象
@return boolean 是否成功开始渲染
]]
function dgsRtCacheManager.beginRender(cache)
    if not cache then
        return false
    end
    
    -- 检查缓存层级
    if cache[grtcCacheLayer] == 3 then
        -- 图集缓存
        local slot = cache[grtcAtlasSlot]
        return dgsRtCacheManager.beginAtlasRender(slot)
    end
    
    -- 独立缓存
    if not isElement(cache[grtcTexture]) then
        return false
    end
    
    dxSetRenderTarget(cache[grtcTexture], true)
    return true
end

--[[
结束渲染到缓存

@param cache 缓存对象
]]
function dgsRtCacheManager.endRender(cache)
    if not cache then
        return
    end
    
    -- 检查缓存层级
    if cache[grtcCacheLayer] == 3 then
        local slot = cache[grtcAtlasSlot]
        dgsRtCacheManager.endAtlasRender(slot)
        return
    end
    
    -- 独立缓存
    dxSetRenderTarget(nil)
    cache[grtcDirty] = false
end

--[[
获取缓存的纹理

@param element DGS 元素
@return texture RenderTarget 纹理
]]
function dgsRtCacheManager.getTexture(element)
    local cache = gRtCacheRegistry[element]
    if not cache then return nil end
    
    if cache[grtcCacheLayer] == 3 then
        -- 图集缓存：返回图集纹理
        local slot = cache[grtcAtlasSlot]
        if slot then
            local atlas = slot[gslotAtlas]
            if atlas and isElement(atlas[gatlasTexture]) then
                cache[grtcLastUsed] = getTickCount()
                return atlas[gatlasTexture]
            end
        end
    else
        -- 独立缓存
        if isElement(cache[grtcTexture]) then
            cache[grtcLastUsed] = getTickCount()
            return cache[grtcTexture]
        end
    end
    
    return nil
end

--[[
获取缓存尺寸

@param element DGS 元素
@return width, height 缓存尺寸
]]
function dgsRtCacheManager.getSize(element)
    local cache = gRtCacheRegistry[element]
    if not cache then return 0, 0 end
    
    if cache[grtcCacheLayer] == 3 then
        local slot = cache[grtcAtlasSlot]
        if slot then
            return slot[gslotWidth], slot[gslotHeight]
        end
    else
        return cache[grtcWidth], cache[grtcHeight]
    end
    
    return 0, 0
end

--[[
获取缓存属性

@param element DGS 元素
@return table 属性表
]]
function dgsRtCacheManager.getProperties(element)
    local cache = gRtCacheRegistry[element]
    if cache then
        return cache[grtcProperties]
    end
    return nil
end

--[[
获取缓存层级

@param element DGS 元素
@return number 缓存层级 (2=独立, 3=图集, nil=无缓存)
]]
function dgsRtCacheManager.getCacheLayer(element)
    local cache = gRtCacheRegistry[element]
    if cache then
        return cache[grtcCacheLayer]
    end
    return nil
end

----------------------------------------------------------------
-- 缓存对象方法（面向对象风格）
----------------------------------------------------------------

-- 为缓存对象添加方法
local cacheMethods = {}

function cacheMethods:beginRender()
    return dgsRtCacheManager.beginRender(self)
end

function cacheMethods:endRender()
    dgsRtCacheManager.endRender(self)
end

function cacheMethods:markDirty()
    dgsRtCacheManager.markDirty(self[grtcOwner])
end

function cacheMethods:isDirty()
    return dgsRtCacheManager.isDirty(self[grtcOwner])
end

function cacheMethods:getTexture()
    self[grtcLastUsed] = getTickCount()
    
    if self[grtcCacheLayer] == 3 then
        local slot = self[grtcAtlasSlot]
        if slot then
            local atlas = slot[gslotAtlas]
            if atlas then
                return atlas[gatlasTexture], slot[gslotU], slot[gslotV], slot[gslotWidth], slot[gslotHeight]
            end
        end
    else
        return self[grtcTexture]
    end
    
    return nil
end

function cacheMethods:getSize()
    return dgsRtCacheManager.getSize(self[grtcOwner])
end

function cacheMethods:getLayer()
    return self[grtcCacheLayer]
end

-- 图集槽位方法
local slotMethods = {}

function slotMethods:beginRender()
    return dgsRtCacheManager.beginAtlasRender(self)
end

function slotMethods:endRender()
    dgsRtCacheManager.endAtlasRender(self)
end

function slotMethods:markDirty()
    self[gslotDirty] = true
end

function slotMethods:isDirty()
    return self[gslotDirty]
end

function slotMethods:getDrawInfo()
    local atlas = self[gslotAtlas]
    if atlas then
        return atlas[gatlasTexture], self[gslotU], self[gslotV], self[gslotWidth], self[gslotHeight]
    end
    return nil
end

-- 设置 metatable
local cacheMt = { __index = cacheMethods }
local slotMt = { __index = slotMethods }

-- 重写 getCache 以返回带方法的缓存对象
local originalGetCache = dgsRtCacheManager.getCache
function dgsRtCacheManager.getCache(element, width, height, options)
    local cache = originalGetCache(element, width, height, options)
    if cache then
        return setmetatable(cache, cacheMt)
    end
    return nil
end

-- 重写 getAtlasSlot 以返回带方法的槽位对象
local originalGetAtlasSlot = dgsRtCacheManager.getAtlasSlot
function dgsRtCacheManager.getAtlasSlot(element, width, height)
    local slot = originalGetAtlasSlot(element, width, height)
    if slot then
        return setmetatable(slot, slotMt)
    end
    return nil
end

----------------------------------------------------------------
-- 内存管理和清理
----------------------------------------------------------------

--[[
清理未使用的缓存（内部函数）

@param requiredMemory 需要释放的内存量
]]
function dgsRtCacheManager._cleanup(requiredMemory)
    local currentTime = getTickCount()
    local releasedMemory = 0
    local toRelease = {}
    
    -- 收集可以释放的独立缓存
    for element, cache in pairs(gRtCacheRegistry) do
        if cache[grtcCacheLayer] == 2 then
            local idleTime = (currentTime - cache[grtcLastUsed]) / 1000
            if idleTime > gRtCacheConfig.autoReleaseTime then
                table.insert(toRelease, {
                    element = element,
                    lastUsed = cache[grtcLastUsed],
                    memory = cache[grtcWidth] * cache[grtcHeight] * 4,
                    layer = 2
                })
            end
        end
    end
    
    -- 收集可以释放的图集槽位
    for element, slot in pairs(gRtAtlasSlotRegistry) do
        local idleTime = (currentTime - slot[gslotLastUsed]) / 1000
        if idleTime > gRtCacheConfig.autoReleaseTime then
            table.insert(toRelease, {
                element = element,
                lastUsed = slot[gslotLastUsed],
                memory = 0,  -- 槽位不单独计算显存
                layer = 3
            })
        end
    end
    
    -- 按最后使用时间排序
    table.sort(toRelease, function(a, b)
        return a.lastUsed < b.lastUsed
    end)
    
    -- 释放缓存
    for _, item in ipairs(toRelease) do
        if releasedMemory >= requiredMemory then
            break
        end
        
        if item.layer == 2 then
            dgsRtCacheManager.releaseCache(item.element)
            releasedMemory = releasedMemory + item.memory
        else
            dgsRtCacheManager.releaseAtlasSlot(item.element)
        end
    end
end

--[[
强制清理所有未使用的缓存
]]
function dgsRtCacheManager.cleanupAll()
    local currentTime = getTickCount()
    local count = 0
    
    -- 清理独立缓存
    for element, cache in pairs(gRtCacheRegistry) do
        if cache[grtcCacheLayer] == 2 then
            local idleTime = (currentTime - cache[grtcLastUsed]) / 1000
            if idleTime > gRtCacheConfig.autoReleaseTime then
                dgsRtCacheManager.releaseCache(element)
                count = count + 1
            end
        end
    end
    
    -- 清理图集槽位
    for element, slot in pairs(gRtAtlasSlotRegistry) do
        local idleTime = (currentTime - slot[gslotLastUsed]) / 1000
        if idleTime > gRtCacheConfig.autoReleaseTime then
            dgsRtCacheManager.releaseAtlasSlot(element)
            count = count + 1
        end
    end
    
    return count
end

--[[
清理空图集
]]
function dgsRtCacheManager._cleanupEmptyAtlas()
    for i = #gRtAtlasList, 1, -1 do
        local atlas = gRtAtlasList[i]
        if #atlas[gatlasSlots] == 0 then
            -- 销毁空图集
            if isElement(atlas[gatlasTexture]) then
                destroyElement(atlas[gatlasTexture])
            end
            
            gRtCacheStats.totalMemory = gRtCacheStats.totalMemory - atlas[gatlasMemory]
            gRtCacheStats.atlasCount = gRtCacheStats.atlasCount - 1
            table.remove(gRtAtlasList, i)
        end
    end
end

--[[
设置配置

@param config 配置表
]]
function dgsRtCacheManager.setConfig(config)
    for key, value in pairs(config) do
        if gRtCacheConfig[key] ~= nil then
            gRtCacheConfig[key] = value
        end
    end
end

--[[
获取统计信息

@return table 统计信息
]]
function dgsRtCacheManager.getStats()
    return {
        totalMemory = gRtCacheStats.totalMemory,
        cacheCount = gRtCacheStats.cacheCount,
        atlasCount = gRtCacheStats.atlasCount,
        atlasSlotCount = gRtCacheStats.atlasSlotCount,
        hitCount = gRtCacheStats.hitCount,
        missCount = gRtCacheStats.missCount,
        hitRate = gRtCacheStats.hitCount / math.max(1, gRtCacheStats.hitCount + gRtCacheStats.missCount)
    }
end

--[[
格式化统计信息（用于调试）

@return string 格式化的统计信息
]]
function dgsRtCacheManager.getStatsFormatted()
    local stats = dgsRtCacheManager.getStats()
    local memory, unit = getProperUnit(stats.totalMemory, "B")
    
    return string.format(
        "[DGS RT Cache] 独立缓存: %d | 图集: %d (槽位: %d) | 显存: %.2f %s | 命中率: %.1f%%",
        stats.cacheCount,
        stats.atlasCount,
        stats.atlasSlotCount,
        memory,
        unit,
        stats.hitRate * 100
    )
end

----------------------------------------------------------------
-- 定时任务
----------------------------------------------------------------

-- 定时清理
if gRtCacheConfig.autoReleaseTime > 0 then
    setTimer(function()
        dgsRtCacheManager._cleanup(0)
        dgsRtCacheManager._cleanupEmptyAtlas()
    end, 10000, 0)  -- 每10秒检查一次
end

-- 定时晋升（独立缓存 -> 图集）
if gRtCacheConfig.atlasPromoteTime > 0 then
    setTimer(function()
        dgsRtCacheManager._promoteToAtlas()
    end, 5000, 0)  -- 每5秒检查一次
end

----------------------------------------------------------------
-- 导出
----------------------------------------------------------------

return dgsRtCacheManager
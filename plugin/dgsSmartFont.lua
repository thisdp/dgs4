--[[
================================================================================
DGS4 Smart Font Element - dgsSmartFont
================================================================================

Smart font manager that dynamically loads and caches font instances.
Uses a caching strategy to avoid creating duplicate fonts and periodically
cleans up unused cache entries.

Inheritance chain: dgsElement -> dgsElement2D -> dgsSmartFont
]]

-- Built-in cache segmentation methods
local BuiltInSegment = {
    ["default"] = function(x) return math.ceil(x * 5) end,
    ["square"] = function(x) return math.ceil(math.sqrt(x)) end,
    ["log"] = function(x) return math.ceil(math.log(x) * 10 + 1) end,
}

-- @dgsLazy loads only on the first call of dgsSmartFont
class "dgsSmartFont" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsSmartFont = function(self, fontPath, isBold, quality, cacheMethod)
        dgsElement2D.dgsElement2D(self, "dgs-smartfont")

        -- SmartFont-specific properties
        self.dt.fontPath = fontPath or ":default"
        self.dt.isBold = isBold or false
        self.dt.quality = quality or "proof"
        self.dt.fontCache = {}           -- cacheKey -> {font, lastAccessTick}
        self.dt.cacheCount = 0
        self.dt.maxCacheCount = 50
        self.dt.cacheMethod = cacheMethod or 5      -- number = multiplier, string = built-in segment name
        self.dt.cleanupTimer = nil
        self.dt.cleanupTimeout = 5 * 60 * 1000      -- 5 minutes default

        -- Start periodic cleanup timer
        self.dt.cleanupTimer = setTimer(function()
            if self:isValid() then
                self:clearUnusedCache()
            end
        end, 60000, 0)  -- every 60 seconds

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        -- Stop cleanup timer
        if self.dt.cleanupTimer and isTimer(self.dt.cleanupTimer) then
            killTimer(self.dt.cleanupTimer)
        end
        self.dt.cleanupTimer = nil

        -- Destroy all cached fonts
        self:clearCache()
        self.dt.fontCache = nil

        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Font Creation and Retrieval
================================================================================
]]
    -- Create a new font (or return cached). size is the font size in MTA units.
    createFont = function(self, name, size, bold, italic, quality)
        -- If 'name' is a path, use it; otherwise use the stored fontPath
        name = name or self.dt.fontPath
        size = size or 12
        bold = (bold ~= nil) and bold or self.dt.isBold
        italic = italic or false
        quality = quality or self.dt.quality

        local cacheKey = self:computeCacheKey(name, size, bold, italic, quality)

        -- Check cache first
        local cached = self.dt.fontCache[cacheKey]
        if cached then
            cached[2] = getTickCount()  -- update last access time
            return cached[1]
        end

        -- Enforce cache limit
        if self.dt.cacheCount >= self.dt.maxCacheCount then
            self:clearUnusedCache(0)  -- force clear all unused
        end

        -- Create new font
        local font = dgsFont.create(name, size, bold, quality)
        if not isElement(font) then return false end

        self.dt.fontCache[cacheKey] = {
            [1] = font,                 -- font element
            [2] = getTickCount(),       -- last access time
            [3] = {name = name, size = size, bold = bold, italic = italic, quality = quality},  -- params
        }
        self.dt.cacheCount = self.dt.cacheCount + 1

        return font
    end,

    -- Get a font by name and size from cache (does not create)
    getFont = function(self, name, size)
        name = name or self.dt.fontPath
        size = size or 12

        -- Try to find matching font in cache
        for cacheKey, cached in pairs(self.dt.fontCache) do
            local params = cached[3]
            if params and params.name == name and params.size == size then
                cached[2] = getTickCount()  -- update last access time
                return cached[1]
            end
        end

        return false
    end,

    -- Compute a cache key based on font parameters
    computeCacheKey = function(self, name, size, bold, italic, quality)
        local method = self.dt.cacheMethod
        local segment

        if type(method) == "string" and BuiltInSegment[method] then
            segment = BuiltInSegment[method](size)
        elseif type(method) == "number" then
            segment = math.ceil(size * method)
        else
            segment = math.ceil(size * 5)  -- default: 5 segments
        end

        -- Create a hash-like key
        local key = string.format("%s_%d_%s_%s_%s",
            tostring(name):gsub("[/\\:]", "_"),
            segment,
            bold and "B" or "b",
            italic and "I" or "i",
            tostring(quality):sub(1, 1))
        return key
    end,

--[[
================================================================================
Font Registration (load font file for later use)
================================================================================
]]
    registerFont = function(self, fontPath)
        if type(fontPath) ~= "string" then return false end
        self.dt.fontPath = fontPath
        return true
    end,

    getRegisteredFont = function(self)
        return self.dt.fontPath
    end,

--[[
================================================================================
Cache Management
================================================================================
]]
    setMaxCacheCount = function(self, maxCount)
        if type(maxCount) ~= "number" or maxCount < 0 then return false end
        self.dt.maxCacheCount = maxCount
        return true
    end,

    getMaxCacheCount = function(self)
        return self.dt.maxCacheCount
    end,

    getCacheCount = function(self)
        return self.dt.cacheCount
    end,

    setCleanupTimeout = function(self, timeoutMs)
        self.dt.cleanupTimeout = timeoutMs or (5 * 60 * 1000)
        return true
    end,

    getCleanupTimeout = function(self)
        return self.dt.cleanupTimeout
    end,

    -- Clear unused cache entries (older than timeout)
    clearUnusedCache = function(self, timeout)
        timeout = timeout or self.dt.cleanupTimeout
        local currentTime = getTickCount()
        local fontCache = self.dt.fontCache
        local clearedCount = 0

        for cacheKey, cached in pairs(fontCache) do
            if currentTime - cached[2] > timeout then
                if isElement(cached[1]) then
                    destroyElement(cached[1])
                end
                fontCache[cacheKey] = nil
                self.dt.cacheCount = self.dt.cacheCount - 1
                clearedCount = clearedCount + 1
            end
        end

        return clearedCount
    end,

    -- Clear all cached fonts
    clearCache = function(self)
        local fontCache = self.dt.fontCache
        for cacheKey, cached in pairs(fontCache) do
            if isElement(cached[1]) then
                destroyElement(cached[1])
            end
            fontCache[cacheKey] = nil
        end
        self.dt.cacheCount = 0
        return true
    end,

--[[
================================================================================
Quality Settings
================================================================================
]]
    setQuality = function(self, quality)
        if quality ~= "default" and quality ~= "draft" and quality ~= "proof" and quality ~= "cleartype" and quality ~= "cleartype_natural" then
            return false
        end
        self.dt.quality = quality
        return true
    end,

    getQuality = function(self)
        return self.dt.quality
    end,

--[[
================================================================================
Update (no-op for manager type)
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
        -- SmartFont is a manager, no visual update needed
    end,

--[[
================================================================================
Render (no-op for manager type)
================================================================================
]]
    render = function(self)
        -- SmartFont is a manager type, no rendering
    end,
}


-- Type marker: declares this component as a plugin (in the plugin/ directory), as opposed to core elements in core/.
-- Query at runtime with dgsIsPluginType(name) or instance:isPlugin().
dgsRegisterType("dgs-smartfont", { plugin = true })

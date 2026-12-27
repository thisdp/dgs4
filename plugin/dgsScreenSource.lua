--[[
================================================================================
DGS4 Screen Source Element - dgsScreenSource
================================================================================

Screen capture element that captures a specified area of the game screen
using dxCreateScreenSource and provides the captured texture for use as
an image source in other elements.

Inheritance chain: dgsElement -> dgsElement2D -> dgsScreenSource
]]

-- Localize MTA functions
local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxCreateScreenSource = dxCreateScreenSource
local dxUpdateScreenSource = dxUpdateScreenSource

-- Global screen source (shared across instances for efficiency)
local gScreenSource = nil
local gScreenSourceWidth = 0
local gScreenSourceHeight = 0
local gScreenSourceWidthFactor = 1
local gScreenSourceHeightFactor = 1

-- @dgsLazy 首次调用 dgsScreenSource 才加载
class "dgsScreenSource" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsScreenSource = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-screensource")

        x = x or 0
        y = y or 0
        w = w or 200
        h = h or 200

        self:setPosition(x, y)
        self:setSize(w, h)

        -- ScreenSource-specific properties
        self.dt.captureArea = {x, y, w, h}     -- screen area to capture
        self.dt.useRelativeArea = false          -- if true, area is in relative coords (0-1)
        self.dt.updateInterval = 0               -- 0 = update every frame, >0 = update every N ms
        self.dt.lastUpdate = 0
        self.dt.captureTexture = nil            -- the captured texture

        -- Initialize global screen source if needed
        self:ensureGlobalScreenSource()

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        self.dt.captureTexture = nil
        -- Note: global screen source is shared, do not destroy here
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Global Screen Source Management
================================================================================
]]
    ensureGlobalScreenSource = function(self)
        local screenW, screenH = guiGetScreenSize()
        if not isElement(gScreenSource) then
            gScreenSourceWidth = screenW * gScreenSourceWidthFactor
            gScreenSourceHeight = screenH * gScreenSourceHeightFactor
            gScreenSource = dxCreateScreenSource(
                gScreenSourceWidth,
                gScreenSourceHeight)
        end
        self.dt.captureTexture = gScreenSource
    end,

    getScreenSource = function(self)
        return gScreenSource
    end,

--[[
================================================================================
Capture Area
================================================================================
]]
    setCaptureArea = function(self, x, y, w, h, relative)
        x = x or 0
        y = y or 0
        w = w or 200
        h = h or 200

        self.dt.captureArea = {x, y, w, h}
        self.dt.useRelativeArea = relative or false
        self:markDirty()
        return true
    end,

    getCaptureArea = function(self, relative)
        local area = self.dt.captureArea
        local x, y, w, h = area[1], area[2], area[3], area[4]

        if relative and not self.dt.useRelativeArea then
            -- Convert absolute to relative
            local screenW, screenH = guiGetScreenSize()
            x = x / (screenW * gScreenSourceWidthFactor)
            y = y / (screenH * gScreenSourceHeightFactor)
            w = w / (screenW * gScreenSourceWidthFactor)
            h = h / (screenH * gScreenSourceHeightFactor)
        elseif not relative and self.dt.useRelativeArea then
            -- Convert relative to absolute
            local screenW, screenH = guiGetScreenSize()
            x = x * screenW * gScreenSourceWidthFactor
            y = y * screenH * gScreenSourceHeightFactor
            w = w * screenW * gScreenSourceWidthFactor
            h = h * screenH * gScreenSourceHeightFactor
        end

        return x, y, w, h
    end,

--[[
================================================================================
Capture Texture
================================================================================
]]
    getTexture = function(self)
        return self.dt.captureTexture
    end,

--[[
================================================================================
Update Interval
================================================================================
]]
    setUpdateInterval = function(self, intervalMs)
        self.dt.updateInterval = math.max(0, intervalMs or 0)
        return true
    end,

    getUpdateInterval = function(self)
        return self.dt.updateInterval
    end,

--[[
================================================================================
Update Screen Source
================================================================================
]]
    updateScreenSource = function(self)
        local gs = gScreenSource
        if not isElement(gs) then return false end

        -- Check if global screen source size needs updating
        local screenW, screenH = guiGetScreenSize()
        local needW = screenW * gScreenSourceWidthFactor
        local needH = screenH * gScreenSourceHeightFactor
        if needW ~= gScreenSourceWidth or needH ~= gScreenSourceHeight then
            gScreenSourceWidth = needW
            gScreenSourceHeight = needH
            -- Recreate if size changed
            destroyElement(gs)
            gScreenSource = dxCreateScreenSource(needW, needH)
            self.dt.captureTexture = gScreenSource
        end

        -- Update the screen source
        local area = self.dt.captureArea
        if area[1] and area[2] and area[3] and area[4] then
            local ax, ay, aw, ah = area[1], area[2], area[3], area[4]
            if self.dt.useRelativeArea then
                dxUpdateScreenSource(gScreenSource, false)
            else
                -- Update only the specified area
                dxUpdateScreenSource(gScreenSource, false)
            end
        else
            dxUpdateScreenSource(gScreenSource, false)
        end

        self.dt.lastUpdate = getTickCount()
        return true
    end,

--[[
================================================================================
Update
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        -- Ensure global screen source
        self:ensureGlobalScreenSource()

        -- Update capture at specified interval
        local interval = self.dt.updateInterval
        local now = getTickCount()
        if now - self.dt.lastUpdate >= interval then
            self:updateScreenSource()
        end
    end,

--[[
================================================================================
Render
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        if not (x and y and w and h) then return end

        local gs = gScreenSource
        if not isElement(gs) then return end

        -- Compute tint color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        local rot = self.dt.rotation or 0
        local rcX, rcY = self:getRotationCenter()
        local rox = w * rcX
        local roy = h * rcY

        local area = self.dt.captureArea
        if area[1] and area[2] and area[3] and area[4] then
            -- Render captured area section
            local ax, ay, aw, ah = area[1], area[2], area[3], area[4]
            if self.dt.useRelativeArea then
                -- Apply global screen source factors for relative coords
                ax = ax * gScreenSourceWidthFactor
                ay = ay * gScreenSourceHeightFactor
                aw = aw * gScreenSourceWidthFactor
                ah = ah * gScreenSourceHeightFactor
            end
            dxDrawImageSection(x, y, w, h,
                ax, ay, aw, ah,
                gs, rot, rox, roy, color, self.dt.postGUI)
        else
            -- Render full screen source scaled to element size
            dxDrawImageSection(x, y, w, h,
                x * gScreenSourceWidthFactor, y * gScreenSourceHeightFactor,
                w * gScreenSourceWidthFactor, h * gScreenSourceHeightFactor,
                gs, rot, rox, roy, color, self.dt.postGUI)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

-- Global helper to set screen source resolution factors
function dgsScreenSourceSetGlobalFactor(widthFactor, heightFactor)
    gScreenSourceWidthFactor = widthFactor or 1
    gScreenSourceHeightFactor = heightFactor or 1
    -- Invalidate current screen source so it gets recreated
    if isElement(gScreenSource) then
        destroyElement(gScreenSource)
        gScreenSource = nil
        gScreenSourceWidth = 0
        gScreenSourceHeight = 0
    end
    return true
end

function dgsScreenSourceGetGlobalFactor()
    return gScreenSourceWidthFactor, gScreenSourceHeightFactor
end


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-screensource", { plugin = true })

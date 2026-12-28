--[[
================================================================================
DGS4 Circle Element - dgsCircle
================================================================================

Renders a circle/ring/sector using dxDrawCircle with configurable radius,
color, border, segments, and angle. Supports rotation and center-point rendering.

Inheritance chain: dgsElement -> dgsElement2D -> dgsCircle
]]

local math_rad = math.rad
local math_cos = math.cos
local math_sin = math.sin
local dxDrawCircle = dxDrawCircle
local dxDrawRectangle = dxDrawRectangle

-- @dgsLazy loads only on the first call of dgsCircle
class "dgsCircle" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsCircle = function(self, parent, x, y, w, h, color, radius)
        dgsElement2D.dgsElement2D(self, "dgs-circle")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Circle-specific properties
        self.dt.radius = radius or 0.5              -- 0-1 relative or absolute
        self.dt.radiusRelative = true                -- true = relative (0-1), false = absolute pixels
        self.dt.segments = 64                        -- Number of segments for smoothness
        self.dt.startAngle = 0                       -- Start angle in degrees
        self.dt.endAngle = 360                       -- End angle in degrees
        self.dt.borderColor = tocolor(0, 0, 0, 255) -- Border color
        self.dt.borderWidth = 0                      -- Border width (0 = no border)
        self.dt.filled = true                        -- Whether to fill the interior

        if color then
            self:setColor(color)
        end

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Radius Management
================================================================================
]]
    setRadius = function(self, radius, relative)
        if not radius then return false end
        self.dt.radius = radius
        if relative ~= nil then
            self.dt.radiusRelative = relative and true or false
        end
        self:markDirty()
        return true
    end,

    getRadius = function(self, relative)
        if relative and not self.dt.radiusRelative then
            local size = math.min(self.dt.size.w, self.dt.size.h)
            return size > 0 and self.dt.radius / (size / 2) or 0
        elseif not relative and self.dt.radiusRelative then
            local size = math.min(self.dt.cache.size.w, self.dt.cache.size.h)
            return self.dt.radius * (size / 2)
        end
        return self.dt.radius
    end,

--[[
================================================================================
Border Management
================================================================================
]]
    setBorderColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.borderColor = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" then
            self.dt.borderColor = r
        end
        self:markDirty()
    end,

    getBorderColor = function(self)
        return self.dt.borderColor
    end,

    setBorderWidth = function(self, width)
        self.dt.borderWidth = tonumber(width) or 0
        self:markDirty()
    end,

    getBorderWidth = function(self)
        return self.dt.borderWidth
    end,

--[[
================================================================================
Segments Management
================================================================================
]]
    setSegments = function(self, segments)
        self.dt.segments = math.max(3, tonumber(segments) or 64)
        self:markDirty()
    end,

    getSegments = function(self)
        return self.dt.segments
    end,

--[[
================================================================================
Angle Management (sector mode)
================================================================================
]]
    setAngle = function(self, startAngle, endAngle)
        startAngle = tonumber(startAngle) or 0
        endAngle = tonumber(endAngle) or 360
        self.dt.startAngle = startAngle
        self.dt.endAngle = math.min(endAngle, 360)
        self:markDirty()
    end,

    getAngle = function(self)
        return self.dt.startAngle, self.dt.endAngle
    end,

--[[
================================================================================
Filled Mode
================================================================================
]]
    setFilled = function(self, filled)
        self.dt.filled = filled and true or false
        self:markDirty()
    end,

    isFilled = function(self)
        return self.dt.filled
    end,

--[[
================================================================================
Update
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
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

        if w <= 0 or h <= 0 then return end

        local postGUI = self.dt.postGUI

        -- Compute color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.cache.alpha)
        local color = tocolor(r, g, b, a)

        -- Compute absolute radius
        local radius
        if self.dt.radiusRelative then
            radius = self.dt.radius * math.min(w, h) / 2
        else
            radius = self.dt.radius
        end

        -- Compute center position
        local cx = x + w / 2
        local cy = y + h / 2

        -- Apply rotation offset
        local rot = self.dt.rotation or 0

        -- Draw border first (underneath fill for clean look, or use dxDrawCircle twice)
        local borderW = self.dt.borderWidth
        if borderW > 0 then
            local br = getR(self.dt.borderColor)
            local bg = getG(self.dt.borderColor)
            local bb = getB(self.dt.borderColor)
            local ba = math.floor(getA(self.dt.borderColor) * self.dt.cache.alpha)
            local bColor = tocolor(br, bg, bb, ba)

            local outerRadius = radius + borderW / 2
            if self.dt.endAngle - self.dt.startAngle >= 360 then
                -- Full circle border
                dxDrawCircle(cx, cy, outerRadius, 0, 360, bColor, bColor, self.dt.segments, 1, postGUI)
            else
                -- Sector border
                dxDrawCircle(cx, cy, outerRadius,
                    self.dt.startAngle + rot, self.dt.endAngle + rot,
                    bColor, bColor, self.dt.segments, 1, postGUI)
            end
        end

        -- Draw filled circle
        if self.dt.filled then
            local innerColor = borderW > 0 and color or color
            if self.dt.endAngle - self.dt.startAngle >= 360 then
                dxDrawCircle(cx, cy, radius, 0, 360, color, color, self.dt.segments, 1, postGUI)
            else
                dxDrawCircle(cx, cy, radius,
                    self.dt.startAngle + rot, self.dt.endAngle + rot,
                    color, color, self.dt.segments, 1, postGUI)
            end
        elseif borderW > 0 then
            -- Ring mode: draw inner cutout
            local innerRadius = math.max(0, radius - borderW / 2)
            local bgColor = tocolor(0, 0, 0, 0)
            if self.dt.endAngle - self.dt.startAngle >= 360 then
                dxDrawCircle(cx, cy, innerRadius, 0, 360, bgColor, bgColor, self.dt.segments, 1, postGUI)
            end
        end

    end,
}


-- Type marker: declares this component as a plugin (in the plugin/ directory), as opposed to core elements in core/.
-- Query at runtime with dgsIsPluginType(name) or instance:isPlugin().
dgsRegisterType("dgs-circle", { plugin = true })

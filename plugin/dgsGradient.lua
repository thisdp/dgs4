--[[
================================================================================
DGS4 Gradient Element - dgsGradient
================================================================================

Renders a linear or radial color gradient. Supports multi-stop color
gradients with directional control (linear) and center-point control
(radial). Uses a shader for high-quality rendering with a segmented
dxDrawRectangle fallback.

Inheritance chain: dgsElement -> dgsElement2D -> dgsGradient
]]

local math_rad = math.rad
local math_cos = math.cos
local math_sin = math.sin
local math_sqrt = math.sqrt
local math_floor = math.floor
local math_atan2 = math.atan2
local dxDrawRectangle = dxDrawRectangle
local dxDrawImage = dxDrawImage
local dxCreateShader = dxCreateShader
local dxSetShaderValue = dxSetShaderValue
local dxCreateRenderTarget = dxCreateRenderTarget
local dxSetRenderTarget = dxSetRenderTarget
local isElement = isElement

-- @dgsLazy 首次调用 dgsGradient 才加载
class "dgsGradient" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsGradient = function(self, parent, x, y, w, h, colorFrom, colorTo, direction)
        dgsElement2D.dgsElement2D(self, "dgs-gradient")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Gradient-specific properties
        self.dt.gradientType = "linear"                       -- "linear" or "radial"
        self.dt.colorStops = {                                -- Array of {offset, color}
            {0, colorFrom or tocolor(255, 0, 0, 255)},
            {1, colorTo or tocolor(0, 0, 255, 255)},
        }
        self.dt.direction = direction or 0                    -- Linear gradient angle (degrees)
        self.dt.center = {x = 0.5, y = 0.5}                  -- Radial gradient center (0-1 relative)
        self.dt.shader = nil                                  -- Cached shader
        self.dt.renderTarget = nil                            -- Cached render target
        self.dt.shaderPath = "plugin/Gradient/gradient.fx"

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        if isElement(self.dt.shader) then destroyElement(self.dt.shader) end
        if isElement(self.dt.renderTarget) then destroyElement(self.dt.renderTarget) end
        self.dt.shader = nil
        self.dt.renderTarget = nil
        self.dt.colorStops = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Gradient Type Management
================================================================================
]]
    setGradientType = function(self, gType)
        if gType == "linear" or gType == "radial" then
            self.dt.gradientType = gType
            self:markDirty()
        end
    end,

    getGradientType = function(self)
        return self.dt.gradientType
    end,

--[[
================================================================================
Color Stops Management
================================================================================
    colorStops: array of {offset=0-1, color=tocolor}
================================================================================
]]
    setColorStops = function(self, colorStops)
        if type(colorStops) ~= "table" or #colorStops < 2 then return false end

        -- Sort by offset
        local sorted = {}
        for _, stop in ipairs(colorStops) do
            if type(stop.offset) == "number" and type(stop.color) == "number" then
                sorted[#sorted + 1] = {math.clamp(stop.offset, 0, 1), stop.color}
            end
        end

        if #sorted < 2 then return false end
        table.sort(sorted, function(a, b) return a[1] < b[1] end)

        self.dt.colorStops = sorted
        self:markDirty()
        return true
    end,

    getColorStops = function(self)
        local stops = {}
        for _, stop in ipairs(self.dt.colorStops) do
            stops[#stops + 1] = {offset = stop[1], color = stop[2]}
        end
        return stops
    end,

    -- Convenience: set simple two-color gradient
    setColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            -- Set first color stop to this color
            dgsElement2D.setColor(self, r, g, b, a)
        elseif type(r) == "number" then
            dgsElement2D.setColor(self, r)
        end
    end,

--[[
================================================================================
Direction Management (linear only)
================================================================================
]]
    setDirection = function(self, angle)
        self.dt.direction = tonumber(angle) or 0
        self:markDirty()
    end,

    getDirection = function(self)
        return self.dt.direction
    end,

--[[
================================================================================
Center Management (radial only)
================================================================================
]]
    setCenter = function(self, x, y)
        self.dt.center.x = math.clamp(tonumber(x) or 0.5, 0, 1)
        self.dt.center.y = math.clamp(tonumber(y) or 0.5, 0, 1)
        self:markDirty()
    end,

    getCenter = function(self)
        return self.dt.center.x, self.dt.center.y
    end,

--[[
================================================================================
Internal: Interpolate color between two color stops
================================================================================
]]
    _lerpColor = function(self, c1, c2, t)
        local r1, g1, b1, a1 = getR(c1), getG(c1), getB(c1), getA(c1)
        local r2, g2, b2, a2 = getR(c2), getG(c2), getB(c2), getA(c2)
        return tocolor(
            math_floor(r1 + (r2 - r1) * t),
            math_floor(g1 + (g2 - g1) * t),
            math_floor(b1 + (b2 - b1) * t),
            math_floor(a1 + (a2 - a1) * t)
        )
    end,

    _sampleColorAt = function(self, t)
        local stops = self.dt.colorStops
        if t <= stops[1][1] then return stops[1][2] end
        if t >= stops[#stops][1] then return stops[#stops][2] end

        for i = 1, #stops - 1 do
            if t >= stops[i][1] and t <= stops[i + 1][1] then
                local localT = (t - stops[i][1]) / (stops[i + 1][1] - stops[i][1])
                return self:_lerpColor(stops[i][2], stops[i + 1][2], localT)
            end
        end
        return stops[1][2]
    end,

--[[
================================================================================
Internal: Linear gradient fallback using segmented rectangles
================================================================================
]]
    _drawLinearFallback = function(self, x, y, w, h, postGUI)
        local segments = 64
        local angle = self.dt.direction
        local rad = math_rad(angle)

        -- Direction vector
        local dx = math_cos(rad)
        local dy = -math_sin(rad)  -- Screen Y is inverted

        -- Projection length along direction vector
        local corners = {
            {0, 0}, {w, 0}, {w, h}, {0, h}
        }

        local minProj, maxProj = math.huge, -math.huge
        for _, corner in ipairs(corners) do
            local proj = corner[1] * dx + corner[2] * dy
            if proj < minProj then minProj = proj end
            if proj > maxProj then maxProj = proj end
        end

        local projRange = maxProj - minProj
        if projRange <= 0 then projRange = 1 end

        -- For simplicity, sample color horizontally when angle is near 0/180,
        -- vertically when near 90/270, otherwise use a diagonal approximation
        local a = math_floor(getA(self.dt.color) * self.dt.transparent)

        -- Step direction perpendicular to gradient direction for band rendering
        local perpDx = -dy
        local perpDy = dx

        -- Simple: draw horizontal bands for horizontal-ish, vertical for vertical-ish
        local absDx = math.abs(dx)
        local absDy = math.abs(dy)

        if absDx >= absDy then
            -- Dominantly horizontal gradient: draw vertical slices
            local sliceW = w / segments
            for i = 0, segments - 1 do
                local t = (i + 0.5) / segments
                -- Rotate sample position back through direction
                local sampleT = (i / segments * w * dx) / projRange
                sampleT = sampleT - minProj / projRange
                local col = self:_sampleColorAt(math.clamp(sampleT, 0, 1))
                local rr, gg, bb = getR(col), getG(col), getB(col)
                dxDrawRectangle(
                    x + i * sliceW, y,
                    sliceW + 1, h,
                    tocolor(rr, gg, bb, a),
                    postGUI
                )
            end
        else
            -- Dominantly vertical gradient: draw horizontal slices
            local sliceH = h / segments
            for i = 0, segments - 1 do
                local t = (i + 0.5) / segments
                local sampleT = (i / segments * h * dy) / projRange
                sampleT = sampleT - minProj / projRange
                local col = self:_sampleColorAt(math.clamp(sampleT, 0, 1))
                local rr, gg, bb = getR(col), getG(col), getB(col)
                dxDrawRectangle(
                    x, y + i * sliceH,
                    w, sliceH + 1,
                    tocolor(rr, gg, bb, a),
                    postGUI
                )
            end
        end
    end,

--[[
================================================================================
Internal: Radial gradient fallback
================================================================================
]]
    _drawRadialFallback = function(self, x, y, w, h, postGUI)
        local segments = 32
        local cx = x + w * self.dt.center.x
        local cy = y + h * self.dt.center.y
        local maxDist = math_sqrt(
            math.max(
                (cx - x)^2 + (cy - y)^2,
                (cx - x - w)^2 + (cy - y)^2,
                (cx - x)^2 + (cy - y - h)^2,
                (cx - x - w)^2 + (cy - y - h)^2
            )
        )

        if maxDist <= 0 then maxDist = 1 end

        local a = math_floor(getA(self.dt.color) * self.dt.transparent)

        -- Draw concentric rings
        for i = 0, segments - 1 do
            local t1 = i / segments
            local t2 = (i + 1) / segments
            local r1 = t1 * maxDist
            local r2 = t2 * maxDist

            local col = self:_sampleColorAt((t1 + t2) / 2)
            local rr, gg, bb = getR(col), getG(col), getB(col)
            local color = tocolor(rr, gg, bb, a)

            -- Draw filled rectangle encompassing this ring for simplicity
            -- Better: draw a filled circle ring
            local ringX = cx - r2
            local ringY = cy - r2
            local ringW = r2 * 2
            local ringH = r2 * 2

            -- Clip to element bounds
            ringX = math.max(ringX, x)
            ringY = math.max(ringY, y)
            ringW = math.min(ringW, x + w - ringX)
            ringH = math.min(ringH, y + h - ringY)

            if ringW > 0 and ringH > 0 then
                dxDrawRectangle(ringX, ringY, ringW, ringH, color, postGUI)
            end
        end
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

        -- Try shader rendering (simplified: use two-color gradient shader)
        local shaderFile = self.dt.shaderPath
        if fileExists(shaderFile) and #self.dt.colorStops == 2 then
            if not isElement(self.dt.shader) then
                self.dt.shader = dxCreateShader(shaderFile)
            end
            if isElement(self.dt.shader) then
                local shader = self.dt.shader
                local stops = self.dt.colorStops
                dxSetShaderValue(shader, "colorFrom",
                    {getR(stops[1][2])/255, getG(stops[1][2])/255,
                     getB(stops[1][2])/255, getA(stops[1][2])/255})
                dxSetShaderValue(shader, "colorTo",
                    {getR(stops[2][2])/255, getG(stops[2][2])/255,
                     getB(stops[2][2])/255, getA(stops[2][2])/255})
                dxSetShaderValue(shader, "rotation", self.dt.direction)

                local a = math_floor(getA(self.dt.color) * self.dt.transparent)
                local color = tocolor(255, 255, 255, a)
                dxDrawImage(x, y, w, h, shader, 0, 0, 0, color, postGUI)

                gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
                return
            end
        end

        -- Fallback: segmented rendering
        if self.dt.gradientType == "radial" then
            self:_drawRadialFallback(x, y, w, h, postGUI)
        else
            self:_drawLinearFallback(x, y, w, h, postGUI)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-gradient", { plugin = true })

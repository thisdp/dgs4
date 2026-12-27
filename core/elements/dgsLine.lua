--[[
================================================================================
DGS4 Line Element - dgsLine
================================================================================

A 2D line drawing element that supports multiple line segments. Each segment
can have its own start/end position, width, color, and relative coordinate mode.
Uses dxDrawLine for rendering.

Inheritance chain: dgsElement -> dgsElement2D -> dgsLine
]]

-- Localize MTA dx functions
local dxDrawLine = dxDrawLine

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsLine" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsLine = function(self, parent, x, y, w, h, color, lineWidth)
        -- Initialize dgsElement2D base
        dgsElement2D.dgsElement2D(self, "dgs-line")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Line-specific properties
        self.dt.lineWidth = lineWidth or 1       -- Default line width
        self.dt.lineData = {}                     -- Array of line segments

        if color then
            self:setColor(color)
        end

        -- If width and height are non-zero, add a default diagonal line
        -- from (0,0) to (w,h) using relative coordinates
        if w ~= 0 and h ~= 0 then
            self:addItem(0, 0, 1, 1, nil, nil, true)
        end

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Line Width Management (default for all items)
================================================================================
]]
    setLineWidth = function(self, width)
        self.dt.lineWidth = tonumber(width) or 1
        self:markDirty()
        return true
    end,

    getLineWidth = function(self)
        return self.dt.lineWidth
    end,

--[[
================================================================================
Line Item Management

Each item is stored as a table in lineData:
    { startX, startY, endX, endY, width, color, isRelative }

- If startX/startY are nil and this is not the first item, they inherit the
  previous item's endX/endY (enabling continuous polyline drawing).
- isRelative: when true, coordinates are multiplied by the element's w and h.
- width: nil uses the default lineWidth.
- color: nil uses the element's main color.
================================================================================
]]
    -- Add a line segment. Returns the index of the new item.
    addItem = function(self, sx, sy, ex, ey, width, color, isRelative)
        local lData = self.dt.lineData
        local lIndex = #lData + 1
        lData[lIndex] = {
            sx, sy, ex, ey,
            width,
            color,
            isRelative or false
        }
        self:markDirty()
        return lIndex
    end,

    -- Remove a line segment by index.
    removeItem = function(self, index)
        local lData = self.dt.lineData
        if index >= 1 and index <= #lData then
            table.remove(lData, index)
            self:markDirty()
            return true
        end
        return false
    end,

    -- Set the position of a specific line segment.
    setItemPosition = function(self, index, sx, sy, ex, ey, isRelative)
        local lData = self.dt.lineData
        if index < 1 or index > #lData then return false end
        local item = lData[index]
        item[1], item[2], item[3], item[4], item[7] =
            sx, sy, ex, ey, isRelative and true or false
        self:markDirty()
        return true
    end,

    -- Get the position of a specific line segment.
    -- Returns: startX, startY, endX, endY, isRelative
    getItemPosition = function(self, index)
        local lData = self.dt.lineData
        if index < 1 or index > #lData then return false end
        local item = lData[index]
        return item[1], item[2], item[3], item[4], item[7]
    end,

    -- Set the width of a specific line segment. Pass nil to use default.
    setItemWidth = function(self, index, width)
        local lData = self.dt.lineData
        if index < 1 or index > #lData then return false end
        lData[index][5] = width
        self:markDirty()
        return true
    end,

    -- Get the width of a specific line segment.
    getItemWidth = function(self, index)
        local lData = self.dt.lineData
        if index < 1 or index > #lData then return false end
        return lData[index][5]
    end,

    -- Set the color of a specific line segment. Pass nil to use default.
    setItemColor = function(self, index, color)
        local lData = self.dt.lineData
        if index < 1 or index > #lData then return false end
        lData[index][6] = color
        self:markDirty()
        return true
    end,

    -- Get the color of a specific line segment.
    getItemColor = function(self, index)
        local lData = self.dt.lineData
        if index < 1 or index > #lData then return false end
        return lData[index][6]
    end,

    -- Get the number of line items.
    getItemCount = function(self)
        return #self.dt.lineData
    end,

--[[
================================================================================
Hit Test — point-to-segment distance for each line segment

Overrides dgsElement2D:isHit (which tests the full AABB). For lines, a hit
is registered only when the mouse is within (lineWidth/2 + 2px tolerance) of
any segment. Handles element rotation by inverse-transforming the mouse
position before testing.
================================================================================
]]
    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end
        local cache = self.dt.cache
        local pos, size = cache.position, cache.size
        if not pos or not size then return false end
        local ax, ay = pos.x, pos.y
        local w, h = size.w, size.h
        if not (ax and ay and w and h) then return false end

        -- Inverse-rotate mouse to element local space (same math as dgsElement2D)
        local lx, ly
        local rot = self.dt.rotation or 0
        if rot == 0 then
            lx = mouseX - ax
            ly = mouseY - ay
        else
            local rad = math.rad(rot)
            local s, c = math.sin(rad), math.cos(rad)
            local rc = self.dt.rotationCenter or {x = 0.5, y = 0.5}
            local rcx = (rc.x or rc[1] or 0.5) * w
            local rcy = (rc.y or rc[2] or 0.5) * h
            local cx = ax + rcx
            local cy = ay + rcy
            local tx = mouseX - cx
            local ty = mouseY - cy
            -- Inverse: rotate by -rot
            lx = tx * c + ty * s + rcx
            ly = -tx * s + ty * c + rcy
            -- Reject outside bounding box
            if lx < 0 or lx > w or ly < 0 or ly > h then return false end
        end

        -- Check distance from (lx, ly) to each line segment
        local lData = self.dt.lineData
        local defaultWidth = self.dt.lineWidth or 1
        local prevEx, prevEy, prevRel = 0, 0, true

        for i = 1, #lData do
            local item = lData[i]
            local sx, sy = item[1], item[2]
            local ex, ey = item[3], item[4]
            local isRel = item[7]
            local lw = item[5] or defaultWidth

            -- Determine start point (same logic as render)
            local startRel = true
            if sx ~= nil and sy ~= nil then
                startRel = isRel
            else
                sx, sy = prevEx, prevEy
                startRel = prevRel
            end

            -- Relative → absolute pixel (same transform as render)
            if startRel then sx, sy = sx * w, sy * h end
            if isRel then ex, ey = ex * w, ey * h end

            prevEx, prevEy, prevRel = ex, ey, isRel

            -- Point-to-segment distance
            local dx = ex - sx
            local dy = ey - sy
            local lenSq = dx * dx + dy * dy

            local dist
            if lenSq < 0.001 then
                -- Degenerate segment (point)
                dist = math.sqrt((lx - sx) * (lx - sx) + (ly - sy) * (ly - sy))
            else
                -- Project point onto line, clamp to segment
                local t = ((lx - sx) * dx + (ly - sy) * dy) / lenSq
                if t < 0 then t = 0 elseif t > 1 then t = 1 end
                local nx = sx + t * dx
                local ny = sy + t * dy
                dist = math.sqrt((lx - nx) * (lx - nx) + (ly - ny) * (ly - ny))
            end

            -- Hit if within half line width + 2px tolerance
            if dist <= (lw / 2) + 2 then
                return true
            end
        end

        return false
    end,

--[[
================================================================================
Render

Line segments are drawn with dxDrawLine. Element-level rotation is applied
by transforming each endpoint via a 2D rotation matrix around the element's
rotation center — the same math used in dgsElement2D:isHit().
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        local postGUI = self.dt.postGUI
        local defaultWidth = self.dt.lineWidth
        local defaultColor = self.dt.color
        local lData = self.dt.lineData

        -- Element rotation
        local rot = self.dt.rotation or 0
        local sinA, cosA
        if rot ~= 0 then
            local rad = math.rad(rot)
            sinA = math.sin(rad)
            cosA = math.cos(rad)
        end
        local rc = self.dt.rotationCenter or {x = 0.5, y = 0.5}
        local rcx = (rc.x or rc[1] or 0.5) * w
        local rcy = (rc.y or rc[2] or 0.5) * h

        -- Rotate a point (px, py) within the element's local coordinate space
        -- around the rotation center. Returns rotated (px', py').
        local function rotatePoint(px, py)
            if rot == 0 then return px, py end
            local dx = px - rcx
            local dy = py - rcy
            return rcx + dx * cosA - dy * sinA,
                   rcy + dx * sinA + dy * cosA
        end

        -- Track the last endpoint for continuous polyline drawing
        -- Stored in LOCAL space (before rotation) so rotation applies uniformly
        local lastex, lastey
        local lastRlt = false

        for i = 1, #lData do
            local item = lData[i]
            local startX, startY, endX, endY = 0, 0, item[3], item[4]
            local lw = item[5] or defaultWidth
            local c = item[6] or defaultColor
            local isRelative = item[7]

            -- Determine start point
            local startIsRelative = true
            if item[1] ~= nil and item[2] ~= nil then
                startX, startY = item[1], item[2]
                startIsRelative = isRelative
            elseif i > 1 then
                startX, startY = lastex, lastey
                startIsRelative = lastRlt
            end

            -- Apply relative → absolute coordinate transformation
            if startIsRelative then
                startX, startY = startX * w, startY * h
            end
            if isRelative then
                endX, endY = endX * w, endY * h
            end

            -- Save LOCAL endpoint for next segment (pre-rotation)
            lastex, lastey, lastRlt = endX, endY, isRelative

            -- Apply element-level rotation (around rotationCenter)
            startX, startY = rotatePoint(startX, startY)
            endX, endY = rotatePoint(endX, endY)

            -- Apply transparency to color
            local r = getR(c)
            local g = getG(c)
            local b = getB(c)
            local a = math.floor(getA(c) * self.dt.transparent)
            local lineColor = tocolor(r, g, b, a)

            -- Draw the line segment (screen-space)
            dxDrawLine(
                startX + x, startY + y,
                endX + x, endY + y,
                lineColor, lw, postGUI
            )
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

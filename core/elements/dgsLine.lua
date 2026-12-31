--[[
================================================================================
DGS4 lines
================================================================================

  local line = dgsLine(parent, x, y, width, height, color, thickness)      -- starts with one from top-left to bottom-right
  line:addItem(0, 0, 0.5, 1, nil, nil, true)               -- start point, end point, thickness, color, whether coordinates are ratios
  line:addItem(nil, nil, 1, 0, 3, red, true)               -- omitting the start continues from the previous end, forming a polyline

Omitted thickness/color follow the element's lineWidth, color. The mouse must point on the line (within about 2 pixels) to hit.
]]

local max, min = math.max, math.min
local GRACE = 2                 -- How close to the line still counts as a hit

class "dgsLine" { extends = { dgsElement2D },
    dgsLine = function(self, parent, x, y, w, h, color, lineWidth)
        dgsElement2D.dgsElement2D(self, "dgs-line")
        local dt = self.dt
        dt.lineWidth, dt.lineData = lineWidth or 1, {}
        if color then dt.color = color end
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 100, h or 100)
        if w ~= 0 and h ~= 0 then self:addItem(0, 0, 1, 1, nil, nil, true) end
        self:setParent(parent)
        return self
    end,

    -- ---------- Individual lines ----------

    checkItem = function(self, i)
        local items = self.dt.lineData
        if type(i) ~= "number" or i < 1 or i > #items then error("[DGS] Line " .. tostring(i) .. " is out of range (1~" .. #items .. ")", 3) end
        return items[i - i % 1]
    end,
    addItem = function(self, sx, sy, ex, ey, width, color, relative)
        local items = self.dt.lineData
        items[#items + 1] = {}
        self:setItemPosition(#items, sx, sy, ex, ey, relative)
        items[#items][5], items[#items][6] = width, color
        return #items
    end,
    removeItem = function(self, i)
        self:checkItem(i)
        table.remove(self.dt.lineData, i)
        self:markPaint()
        return true
    end,
    clear = function(self)
        self.dt.lineData = {}
        self:markPaint()
        return true
    end,
    getItemCount = function(self) return #self.dt.lineData end,

    setItemPosition = function(self, i, sx, sy, ex, ey, relative)
        local item = self:checkItem(i)
        if type(ex) ~= "number" or type(ey) ~= "number" or (sx or sy) and (type(sx) ~= "number" or type(sy) ~= "number") then
            if item[3] == nil then table.remove(self.dt.lineData, i) end
            error("[DGS] Line: positions must be numbers", 3)
        end
        item[1], item[2], item[3], item[4], item[7] = sx or nil, sy or nil, ex, ey, relative and true or false
        self:markPaint()
        return true
    end,
    getItemPosition = function(self, i)
        local item = self:checkItem(i)
        return item[1], item[2], item[3], item[4], item[7]
    end,
    -- Pass nil to follow the whole element
    setItemWidth = function(self, i, width)
        self:checkItem(i)[5] = width
        self:markPaint()
        return true
    end,
    getItemWidth = function(self, i) return self:checkItem(i)[5] end,
    setItemColor = function(self, i, color)
        self:checkItem(i)[6] = color
        self:markPaint()
        return true
    end,
    getItemColor = function(self, i) return self:checkItem(i)[6] end,

    -- ---------- Hit testing and drawing ----------

    -- Call fn(start x, y, end x, y, that item) for each line, coordinates from the element's top-left; stop when fn returns true
    each = function(self, fn, ...)
        local w, h = self.dt.cache.size.w, self.dt.cache.size.h
        local x, y = 0, 0
        for _, item in ipairs(self.dt.lineData) do
            local kx, ky = item[7] and w or 1, item[7] and h or 1
            if item[1] then x, y = item[1] * kx, item[2] * ky end
            local ex, ey = item[3] * kx, item[4] * ky
            if fn(self, x, y, ex, ey, item, ...) then return true end
            x, y = ex, ey
        end
        return false
    end,

    near = function(self, x1, y1, x2, y2, item, x, y)
        local dx, dy = x2 - x1, y2 - y1
        local length = dx * dx + dy * dy
        local t = length > 0 and max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / length)) or 0
        local ox, oy = x - x1 - t * dx, y - y1 - t * dy
        local reach = (item[5] or self.dt.lineWidth) / 2 + GRACE
        return ox * ox + oy * oy <= reach * reach
    end,
    isHit = function(self, x, y)
        local lx, ly = self:screenToLocal(x, y)
        return lx and self:each(self.near, lx, ly) or false
    end,

    render = function(self)
        local dt = self.dt
        local cache = dt.cache
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local alpha, postGUI, rot = cache.alpha, dt.postGUI, dt.rotation or 0
        local s, c, cx, cy = 0, 1, 0, 0
        if rot ~= 0 then
            s, c = math.sin(math.rad(rot)), math.cos(math.rad(rot))
            local ox, oy = self:getRotationOffset(w, h)
            cx, cy = w / 2 + ox, h / 2 + oy
        end
        self:each(function(_, x1, y1, x2, y2, item)
            if rot ~= 0 then
                x1, y1, x2, y2 = x1 - cx, y1 - cy, x2 - cx, y2 - cy
                x1, y1, x2, y2 = cx + x1 * c - y1 * s, cy + x1 * s + y1 * c, cx + x2 * c - y2 * s, cy + x2 * s + y2 * c
            end
            dxDrawLine(x + x1, y + y1, x + x2, y + y2, applyColorAlpha(item[6] or dt.color, alpha), item[5] or dt.lineWidth, postGUI)
        end)
    end,
}
dgsPlainMethods(dgsLine, nil, "lineWidth")

dgsRegisterProperties("dgs-line", dgsMergeProperties(dgsPlainProperties("paint", "lineWidth"), {
    lineData = { readOnly = true, onGet = function(self) return self.dt.lineData end },
}))

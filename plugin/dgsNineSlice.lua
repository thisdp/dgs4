--[[
================================================================================
DGS4 NineSlice Element - dgsNineSlice
================================================================================

Renders a texture using 9-slice scaling, where corners remain original size,
edges stretch in one direction, and the center stretches in both directions.
This prevents border distortion when resizing UI elements with decorative
borders.

Inheritance chain: dgsElement -> dgsElement2D -> dgsNineSlice
]]

local dxDrawImageSection = dxDrawImageSection
local dxDrawImage = dxDrawImage
local dxGetMaterialSize = dxGetMaterialSize
local isElement = isElement
local getElementType = getElementType
local math_floor = math.floor
local math_min = math.min

-- @dgsLazy 首次调用 dgsNineSlice 才加载
class "dgsNineSlice" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsNineSlice = function(self, parent, x, y, w, h, texture, sliceL, sliceT, sliceR, sliceB)
        dgsElement2D.dgsElement2D(self, "dgs-nineslice")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- NineSlice-specific properties
        self.dt.sourceTexture = nil
        self.dt.textureResolution = {w = 0, h = 0}   -- Native texture size
        -- slice positions in absolute pixels (stored as pixels)
        self.dt.sliceL = 0      -- Left slice position
        self.dt.sliceT = 0      -- Top slice position
        self.dt.sliceR = 0      -- Right slice position (from right edge)
        self.dt.sliceB = 0      -- Bottom slice position (from bottom edge)

        if texture then
            self:setTexture(texture)
        end

        if sliceL and sliceT and sliceR and sliceB then
            self:setSlice(sliceL, sliceT, sliceR, sliceB)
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
        self.dt.sourceTexture = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Texture Management
================================================================================
]]
    setTexture = function(self, texture)
        if not isElement(texture) then return false end
        self.dt.sourceTexture = texture
        local matX, matY = dxGetMaterialSize(texture)
        self.dt.textureResolution.w = matX or 1
        self.dt.textureResolution.h = matY or 1
        self:markDirty()
        return true
    end,

    getTexture = function(self)
        return self.dt.sourceTexture
    end,

--[[
================================================================================
Slice Management
================================================================================
    Sets the cut lines for the 9-slice grid. Values are in absolute pixels
    from the respective edges.

    left, top:   distance from left/top edge for the first cut line
    right, bottom: distance from right/bottom edge for the second cut line
================================================================================
]]
    setSlice = function(self, left, top, right, bottom)
        if left then self.dt.sliceL = math.max(0, left) end
        if top then self.dt.sliceT = math.max(0, top) end
        if right then self.dt.sliceR = math.max(0, right) end
        if bottom then self.dt.sliceB = math.max(0, bottom) end
        self:markDirty()
        return true
    end,

    getSlice = function(self)
        return self.dt.sliceL, self.dt.sliceT, self.dt.sliceR, self.dt.sliceB
    end,

--[[
================================================================================
Target Size Management (convenience for setting element size)
================================================================================
]]
    setTargetSize = function(self, w, h)
        return self:setSize(w, h)
    end,

    getTargetSize = function(self)
        return self:getSize()
    end,

--[[
================================================================================
Internal: Render the 9-slice grid
================================================================================
    Layout (9 regions):
        [0] TL | [1] Top | [2] TR
        [3] L  | [4] Ctr | [5] R
        [6] BL | [7] Bot | [8] BR
================================================================================
]]
    _renderNineSlice = function(self, x, y, w, h, texture, tw, th,
                                 sl, st, sr, sb, color, postGUI)
        -- Clamp slice values to texture dimensions
        sl = math_min(sl, tw - sr - 1)
        st = math_min(st, th - sb - 1)
        sr = math_min(sr, tw - sl - 1)
        sb = math_min(sb, th - st - 1)

        if sl < 0 then sl = 0 end
        if st < 0 then st = 0 end
        if sr < 0 then sr = 0 end
        if sb < 0 then sb = 0 end

        -- Calculate destination widths/heights
        local cornersW = sl + sr      -- total corner width
        local cornersH = st + sb      -- total corner height
        local centerW = w - cornersW
        local centerH = h - cornersH

        if centerW < 0 then centerW = 0 end
        if centerH < 0 then centerH = 0 end

        -- Middle section texture widths/heights
        local midTexW = tw - sl - sr
        local midTexH = th - st - sb

        if midTexW < 1 then midTexW = 1 end
        if midTexH < 1 then midTexH = 1 end

        -- Define regions: {destX, destY, destW, destH, texX, texY, texW, texH}
        local regions = {
            -- Top-left corner
            {x, y, sl, st, 0, 0, sl, st},
            -- Top edge
            {x + sl, y, centerW, st, sl, 0, midTexW, st},
            -- Top-right corner
            {x + w - sr, y, sr, st, tw - sr, 0, sr, st},
            -- Left edge
            {x, y + st, sl, centerH, 0, st, sl, midTexH},
            -- Center
            {x + sl, y + st, centerW, centerH, sl, st, midTexW, midTexH},
            -- Right edge
            {x + w - sr, y + st, sr, centerH, tw - sr, st, sr, midTexH},
            -- Bottom-left corner
            {x, y + h - sb, sl, sb, 0, th - sb, sl, sb},
            -- Bottom edge
            {x + sl, y + h - sb, centerW, sb, sl, th - sb, midTexW, sb},
            -- Bottom-right corner
            {x + w - sr, y + h - sb, sr, sb, tw - sr, th - sb, sr, sb},
        }

        -- Render each region
        for _, r in ipairs(regions) do
            local dx, dy, dw, dh = r[1], r[2], r[3], r[4]
            local tx, ty, tsw, tsh = r[5], r[6], r[7], r[8]

            if dw > 0 and dh > 0 and tsw > 0 and tsh > 0 then
                dxDrawImageSection(dx, dy, dw, dh,
                    tx, ty, tsw, tsh,
                    texture, 0, 0, 0, color, postGUI)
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

        local texture = self.dt.sourceTexture
        if not isElement(texture) then
            -- No texture set, draw nothing
            gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
            return
        end

        local tw = self.dt.textureResolution.w
        local th = self.dt.textureResolution.h

        if tw <= 0 or th <= 0 then
            gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
            return
        end

        -- Compute color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math_floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- Render the 9-slice grid
        self:_renderNineSlice(x, y, w, h, texture, tw, th,
            self.dt.sliceL, self.dt.sliceT,
            self.dt.sliceR, self.dt.sliceB,
            color, self.dt.postGUI)

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-nineslice", { plugin = true })

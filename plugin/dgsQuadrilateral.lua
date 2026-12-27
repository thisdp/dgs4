--[[
================================================================================
DGS4 Quadrilateral Element - dgsQuadrilateral
================================================================================

Renders an arbitrary quadrilateral with 4 freely positioned vertices.
Uses dxDrawPrimitive / dxDrawMaterialPrimitive for rendering. Each vertex
is defined in relative coordinates (0-1) mapped to the element's bounding box.

Vertex order: top-left -> top-right -> bottom-right -> bottom-left

Inheritance chain: dgsElement -> dgsElement2D -> dgsQuadrilateral
]]

local dxDrawPrimitive = dxDrawPrimitive

-- @dgsLazy 首次调用 dgsQuadrilateral 才加载
class "dgsQuadrilateral" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsQuadrilateral = function(self, parent, x, y, w, h, color)
        dgsElement2D.dgsElement2D(self, "dgs-quadrilateral")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Quad-specific properties
        -- vertices: { {x, y, relative}, {x, y, relative}, {x, y, relative}, {x, y, relative} }
        -- Index: 1=TL, 2=TR, 3=BR, 4=BL
        self.dt.vertices = {
            {0, 0, true},    -- Top-left
            {1, 0, true},    -- Top-right
            {1, 1, true},    -- Bottom-right
            {0, 1, true},    -- Bottom-left
        }
        self.dt.borderColor = tocolor(0, 0, 0, 255)
        self.dt.borderWidth = 0     -- 0 = no border
        self.dt.texture = nil       -- Optional texture to map onto the quad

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
        self.dt.vertices = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Vertex Management
================================================================================
    index: 1=TL, 2=TR, 3=BR, 4=BL
    x, y: position coordinates
    relative: true = 0-1 relative to element size, false = absolute pixels
================================================================================
]]
    setVertex = function(self, index, x, y, relative)
        if index < 1 or index > 4 then return false end
        x = tonumber(x) or self.dt.vertices[index][1]
        y = tonumber(y) or self.dt.vertices[index][2]
        if relative ~= nil then
            self.dt.vertices[index][3] = relative and true or false
        end
        self.dt.vertices[index][1] = x
        self.dt.vertices[index][2] = y
        self:markDirty()
        return true
    end,

    getVertex = function(self, index, relative)
        if index < 1 or index > 4 then return false end
        local v = self.dt.vertices[index]
        local x, y = v[1], v[2]
        local isRel = v[3]

        if relative and not isRel then
            local absW = self.dt.cache.size.w
            local absH = self.dt.cache.size.h
            x = absW > 0 and x / absW or 0
            y = absH > 0 and y / absH or 0
        elseif not relative and isRel then
            x = x * self.dt.cache.size.w
            y = y * self.dt.cache.size.h
        end
        return x, y, isRel
    end,

    -- Set all 4 vertices at once
    setVertices = function(self, vertices)
        if type(vertices) ~= "table" then return false end
        for i = 1, 4 do
            local v = vertices[i]
            if type(v) == "table" then
                self.dt.vertices[i][1] = tonumber(v[1]) or self.dt.vertices[i][1]
                self.dt.vertices[i][2] = tonumber(v[2]) or self.dt.vertices[i][2]
                if v[3] ~= nil then
                    self.dt.vertices[i][3] = v[3] and true or false
                end
            end
        end
        self:markDirty()
        return true
    end,

    getVertices = function(self, relative)
        local result = {}
        for i = 1, 4 do
            local x, y, isRel = self:getVertex(i, relative)
            result[i] = {x, y, isRel}
        end
        return result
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
        self.dt.borderWidth = math.max(0, tonumber(width) or 0)
        self:markDirty()
    end,

    getBorderWidth = function(self)
        return self.dt.borderWidth
    end,

--[[
================================================================================
Texture Management
================================================================================
]]
    setTexture = function(self, texture)
        self.dt.texture = texture
        self:markDirty()
    end,

    getTexture = function(self)
        return self.dt.texture
    end,

--[[
================================================================================
Internal: Compute absolute vertex positions
================================================================================
]]
    _getAbsoluteVertices = function(self)
        local w, h = self.dt.cache.size.w, self.dt.cache.size.h
        local x, y = self.dt.cache.position.x, self.dt.cache.position.y
        local absVerts = {}
        for i = 1, 4 do
            local v = self.dt.vertices[i]
            local vx, vy
            if v[3] then
                vx = x + v[1] * w
                vy = y + v[2] * h
            else
                vx = x + v[1]
                vy = y + v[2]
            end
            absVerts[i] = {vx, vy}
        end
        return absVerts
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
        if cache.size.w <= 0 or cache.size.h <= 0 then return end

        local postGUI = self.dt.postGUI

        -- Compute color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        local absV = self:_getAbsoluteVertices()

        -- Draw using dxDrawPrimitive (3-vertex triangle fan covering a quad)
        -- dxDrawPrimitive expects: primitiveType, postGUI, v1x, v1y, v1color, v2x, v2y, ...
        -- Using "trianglefan" with 4 vertices: center -> TL -> TR -> BR -> BL
        -- Format: dxDrawPrimitive(primitiveType, postGUI, v1x, v1y, v1color, v2x, v2y, v2color, ...)

        local v1x, v1y = absV[1][1], absV[1][2]
        local v2x, v2y = absV[2][1], absV[2][2]
        local v3x, v3y = absV[3][1], absV[3][2]
        local v4x, v4y = absV[4][1], absV[4][2]

        -- Draw two triangles: TL-TR-BR and TL-BR-BL
        if self.dt.texture and isElement(self.dt.texture) then
            -- With texture using dxDrawMaterialPrimitive
            -- Triangle 1: TL->TR->BR with UV (0,0)->(1,0)->(1,1)
            dxDrawMaterialPrimitive("trianglelist", postGUI,
                v1x, v1y, 0, 0, color,  -- TL
                v2x, v2y, 1, 0, color,  -- TR
                v3x, v3y, 1, 1, color,  -- BR
                self.dt.texture, w, h
            )
            -- Triangle 2: TL->BR->BL with UV (0,0)->(1,1)->(0,1)
            dxDrawMaterialPrimitive("trianglelist", postGUI,
                v1x, v1y, 0, 0, color,  -- TL
                v3x, v3y, 1, 1, color,  -- BR
                v4x, v4y, 0, 1, color,  -- BL
                self.dt.texture, w, h
            )
        else
            -- No texture: use dxDrawPrimitive with triangle fan
            dxDrawPrimitive("trianglefan", postGUI,
                v1x, v1y, color,
                v2x, v2y, color,
                v3x, v3y, color,
                v4x, v4y, color
            )
        end

        -- Draw border using lines if border width > 0
        local bw = self.dt.borderWidth
        if bw > 0 then
            local br = getR(self.dt.borderColor)
            local bg = getG(self.dt.borderColor)
            local bb = getB(self.dt.borderColor)
            local ba = math.floor(getA(self.dt.borderColor) * self.dt.transparent)
            local bColor = tocolor(br, bg, bb, ba)

            local dxDrawLine = dxDrawLine
            dxDrawLine(v1x, v1y, v2x, v2y, bColor, bw, postGUI)
            dxDrawLine(v2x, v2y, v3x, v3y, bColor, bw, postGUI)
            dxDrawLine(v3x, v3y, v4x, v4y, bColor, bw, postGUI)
            dxDrawLine(v4x, v4y, v1x, v1y, bColor, bw, postGUI)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-quadrilateral", { plugin = true })

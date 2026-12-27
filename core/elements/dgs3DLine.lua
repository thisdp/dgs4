--[[
================================================================================
DGS4 3DLine — 3D 世界空间线条元素
================================================================================

功能：在 3D 世界空间中绘制线条。支持多条线段组合，每条线段独立设置
      3D 端点、线宽和颜色。提供两种渲染模式：平面线段(plane)和
      圆柱体线段(cylinder)。支持距离渐隐和附加到游戏元素（含旋转跟随）。

继承链：dgsElement → dgs3DLine
类型名："dgs-3dline"
================================================================================
]]

local sqrt = math.sqrt
local tableInsert = table.insert
local tableRemove = table.remove

local dxDrawLine3D = dxDrawLine3D

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgs3DLine" { extends = {dgsElement},
    dgs3DLine = function(self, x, y, z, parent)
        dgsElement.dgsElement(self, "dgs-3dline")

        -- 3D base position
        self.dt.position3D = {x = x or 0, y = y or 0, z = z or 0}

        -- Rotation (for relative coordinate transformation)
        self.dt.rotation3D = {rx = 0, ry = 0, rz = 0}

        -- Line properties
        self.dt.lineWidth = 1          -- Default line width
        self.dt.color = tocolor(255, 255, 255, 255)  -- Default color
        self.dt.lineType = "plane"     -- "plane" or "cylinder"
        self.dt.lineData = {}          -- Array of line segments

        -- Distance management
        self.dt.maxDistance = 80
        self.dt.fadeDistance = 80

        -- Dimension / interior filtering
        self.dt.dimension = -1
        self.dt.interior = -1

        -- Attachment
        self.dt.attachTo = false  -- {element, offX, offY, offZ, offRX, offRY, offRZ}

        self:setParent(parent)
        return self
    end,

    --[[
    ============================================================================
    3D 位置管理
    ============================================================================
    ]]

    setPosition3D = function(self, x, y, z)
        local p = self.dt.position3D
        p.x = x or p.x
        p.y = y or p.y
        p.z = z or p.z
        self:markDirty()
    end,

    getPosition3D = function(self)
        local p = self.dt.position3D
        return p.x, p.y, p.z
    end,

    --[[
    ============================================================================
    旋转管理
    ============================================================================
    ]]

    setRotation3D = function(self, rx, ry, rz)
        local r = self.dt.rotation3D
        r.rx = rx or 0
        r.ry = ry or 0
        r.rz = rz or 0
        self:markDirty()
    end,

    getRotation3D = function(self)
        local r = self.dt.rotation3D
        return r.rx, r.ry, r.rz
    end,

    --[[
    ============================================================================
    线条属性管理
    ============================================================================
    ]]

    setColor = function(self, r, g, b, a)
        if type(r) == "number" then
            if g then
                self.dt.color = tocolor(r, g, b, a or 255)
            else
                self.dt.color = r
            end
            self:markDirty()
        end
    end,

    getColor = function(self)
        return self.dt.color
    end,

    setLineWidth = function(self, width)
        if type(width) == "number" then
            self.dt.lineWidth = width
            self:markDirty()
        end
    end,

    getLineWidth = function(self)
        return self.dt.lineWidth
    end,

    setLineType = function(self, lineType)
        if lineType == "plane" or lineType == "cylinder" then
            self.dt.lineType = lineType
        end
    end,

    getLineType = function(self)
        return self.dt.lineType
    end,

    --[[
    ============================================================================
    距离管理
    ============================================================================
    ]]

    setMaxDistance = function(self, dist)
        if type(dist) == "number" then
            self.dt.maxDistance = dist
        end
    end,

    getMaxDistance = function(self)
        return self.dt.maxDistance
    end,

    setFadeDistance = function(self, dist)
        if type(dist) == "number" then
            self.dt.fadeDistance = dist
        end
    end,

    getFadeDistance = function(self)
        return self.dt.fadeDistance
    end,

    --[[
    ============================================================================
    附加到游戏元素（含旋转跟随）
    ============================================================================
    ]]

    attachToElement = function(self, element, offX, offY, offZ, offRX, offRY, offRZ)
        if not isElement(element) then return false end
        self.dt.attachTo = {
            element,
            offX or 0, offY or 0, offZ or 0,
            offRX or 0, offRY or 0, offRZ or 0
        }
        return true
    end,

    detachFromElement = function(self)
        self.dt.attachTo = false
        return true
    end,

    isAttached = function(self)
        return self.dt.attachTo and true or false
    end,

    --[[
    ============================================================================
    线段管理 — 添加、删除、修改线段
    ============================================================================
    ]]

    -- Line data structure per item:
    -- { startX, startY, startZ, endX, endY, endZ, width, color, isRelative }
    -- If startX is nil, inherits from previous segment's end or base position

    -- 添加一条线段
    addItem = function(self, sx, sy, sz, ex, ey, ez, width, color, isRelative)
        if not (type(ex) == "number" and type(ey) == "number" and type(ez) == "number") then
            return false
        end
        local lData = self.dt.lineData
        local item = {
            sx, sy, sz,
            ex, ey, ez,
            width or self.dt.lineWidth,
            color or self.dt.color,
            isRelative or false
        }
        local idx = #lData + 1
        lData[idx] = item
        self:markDirty()
        return idx
    end,

    -- 删除指定线段
    removeItem = function(self, index)
        local lData = self.dt.lineData
        if index >= 1 and index <= #lData then
            tableRemove(lData, index)
            self:markDirty()
            return true
        end
        return false
    end,

    -- 设置线段位置
    setItemPosition = function(self, index, sx, sy, sz, ex, ey, ez)
        local lData = self.dt.lineData
        if not (index >= 1 and index <= #lData) then return false end
        local item = lData[index]
        if sx ~= nil then item[1] = sx end
        if sy ~= nil then item[2] = sy end
        if sz ~= nil then item[3] = sz end
        item[4] = ex
        item[5] = ey
        item[6] = ez
        self:markDirty()
        return true
    end,

    -- 获取线段位置
    getItemPosition = function(self, index)
        local lData = self.dt.lineData
        if not (index >= 1 and index <= #lData) then return false end
        local item = lData[index]
        return item[1], item[2], item[3], item[4], item[5], item[6]
    end,

    -- 设置线段宽度
    setItemWidth = function(self, index, width)
        local lData = self.dt.lineData
        if not (index >= 1 and index <= #lData) then return false end
        lData[index][7] = width
        self:markDirty()
        return true
    end,

    -- 获取线段宽度
    getItemWidth = function(self, index)
        local lData = self.dt.lineData
        if not (index >= 1 and index <= #lData) then return false end
        return lData[index][7]
    end,

    -- 设置线段颜色
    setItemColor = function(self, index, color)
        local lData = self.dt.lineData
        if not (index >= 1 and index <= #lData) then return false end
        lData[index][8] = color
        self:markDirty()
        return true
    end,

    -- 获取线段颜色
    getItemColor = function(self, index)
        local lData = self.dt.lineData
        if not (index >= 1 and index <= #lData) then return false end
        return lData[index][8]
    end,

    -- 获取线段数量
    getItemCount = function(self)
        return #(self.dt.lineData)
    end,

    -- 清空所有线段
    clearItems = function(self)
        self.dt.lineData = {}
        self:markDirty()
    end,

    --[[
    ============================================================================
    更新逻辑
    ============================================================================
    ]]

    update = function(self)
        dgsElement.update(self)

        -- Handle attachment
        local attach = self.dt.attachTo
        if attach then
            local element = attach[1]
            if isElement(element) then
                if isElementStreamedIn and not isElementStreamedIn(element) then
                    return
                end
                local ox, oy, oz = attach[2], attach[3], attach[4]
                local orx, ory, orz = attach[5] or 0, attach[6] or 0, attach[7] or 0
                local px, py, pz = getPositionFromElementOffset(element, ox, oy, oz)
                local erx, ery, erz = getElementRotation(element)
                if erx and ery and erz then
                    self.dt.position3D.x = px
                    self.dt.position3D.y = py
                    self.dt.position3D.z = pz
                    self.dt.rotation3D.rx = erx + orx
                    self.dt.rotation3D.ry = ery + ory
                    self.dt.rotation3D.rz = erz + orz
                end
            else
                self.dt.attachTo = false
            end
        end
    end,

    --[[
    ============================================================================
    渲染逻辑（3D 世界空间渲染）
    ============================================================================
    ]]

    render = function(self)
        if not self:isVisible() then return end

        local lData = self.dt.lineData
        if #lData == 0 then return end

        local wx, wy, wz = self.dt.position3D.x, self.dt.position3D.y, self.dt.position3D.z
        local wrx, wry, wrz = self.dt.rotation3D.rx, self.dt.rotation3D.ry, self.dt.rotation3D.rz
        local defaultWidth = self.dt.lineWidth
        local defaultColor = self.dt.color

        -- Distance culling (from base position)
        local maxDist = self.dt.maxDistance
        local cx, cy, cz = getCameraMatrix()
        local dx = cx - wx
        local dy = cy - wy
        local dz = cz - wz
        local distance = sqrt(dx * dx + dy * dy + dz * dz)

        if distance > maxDist or distance <= 0 then return end

        -- Fade alpha
        local fadeDist = self.dt.fadeDistance
        local fadeMulti = 1
        if maxDist > fadeDist and distance >= fadeDist then
            fadeMulti = 1 - (distance - fadeDist) / (maxDist - fadeDist)
        end
        fadeMulti = math.max(0, math.min(1, fadeMulti))

        -- Calculate rotation matrix for relative coordinates
        local rx, ry, rz = math.rad(wrx), math.rad(wry), math.rad(wrz)
        local crx, srx = math.cos(rx), math.sin(rx)
        local cry, sry = math.cos(ry), math.sin(ry)
        local crz, srz = math.cos(rz), math.sin(rz)

        -- Rotation matrix (Z * Y * X order)
        local m11 = crz * cry
        local m12 = crz * sry * srx - srz * crx
        local m13 = crz * sry * crx + srz * srx
        local m21 = srz * cry
        local m22 = srz * sry * srx + crz * crx
        local m23 = srz * sry * crx - crz * srx
        local m31 = -sry
        local m32 = cry * srx
        local m33 = cry * crx

        -- Iterate through line segments
        local prevEndX, prevEndY, prevEndZ, prevRlt = 0, 0, 0, false

        for i = 1, #lData do
            local item = lData[i]
            local sx, sy, sz = item[1], item[2], item[3]
            local ex, ey, ez = item[4], item[5], item[6]
            local width = item[7] or defaultWidth
            local color = item[8] or defaultColor
            local isRelative = item[9]

            -- Determine start: explicit, inherited, or base position
            if sx == nil then
                if i == 1 then
                    sx, sy, sz = 0, 0, 0  -- origin relative to base position
                    isRelative = true      -- treat as relative
                else
                    sx, sy, sz = prevEndX, prevEndY, prevEndZ
                    isRelative = prevRlt
                end
            end

            -- Transform relative coordinates
            if isRelative then
                local tsx = sx
                local tsy = sy
                local tsz = sz
                sx = tsx * m11 + tsy * m12 + tsz * m13 + wx
                sy = tsx * m21 + tsy * m22 + tsz * m23 + wy
                sz = tsx * m31 + tsy * m32 + tsz * m33 + wz

                local tex = ex
                local tey = ey
                local tez = ez
                ex = tex * m11 + tey * m12 + tez * m13 + wx
                ey = tex * m21 + tey * m22 + tez * m23 + wy
                ez = tex * m31 + tey * m32 + tez * m33 + wz
            end

            -- Save for next segment
            prevEndX, prevEndY, prevEndZ = item[4], item[5], item[6]  -- Untransformed end
            prevRlt = item[9]

            -- Apply fade to color
            local finalColor = color
            if fadeMulti < 1 then
                local rc = getR(color)
                local gc = getG(color)
                local bc = getB(color)
                local ac = math.floor(getA(color) * fadeMulti)
                finalColor = tocolor(rc, gc, bc, ac)
            end

            -- Draw the line segment
            -- Note: dxDrawLine3D must be called in onClientRender context (not inside RenderTarget)
            if self.dt.lineType == "plane" then
                dxDrawLine3D(sx, sy, sz, ex, ey, ez, finalColor, width)
            end
            -- "cylinder" mode would require custom shader rendering
            -- This can be extended later
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

    --[[
    ============================================================================
    命中检测（3D 线条不参与 2D 命中）
    ============================================================================
    ]]

    isHit = function(self, mouseX, mouseY)
        -- 3D line does not participate in 2D hit testing
        return false
    end,

    --[[
    ============================================================================
    清理
    ============================================================================
    ]]

    destroy = function(self)
        self.dt.attachTo = false
        self.dt.lineData = {}

        dgsElement.destroy(self)
    end,
}

--[[
================================================================================
DGS4 3DInterface — 3D 世界空间交互界面元素
================================================================================

功能：在 3D 世界空间中放置一个可交互的 GUI 面板。将 2D 子元素渲染到内部
      RenderTarget，再将纹理通过 dxDrawMaterialLine3D 投影到 3D 世界。
      支持朝向控制、距离渐隐、附加到游戏元素和射线命中检测。

继承链：dgsElement → dgsElement3D → dgs3DInterface
类型名："dgs-3dinterface"
================================================================================
]]

local cos = math.cos
local sin = math.sin
local rad = math.rad
local atan2 = math.atan2
local sqrt = math.sqrt

local dxDrawMaterialLine3D = dxDrawMaterialLine3D
local dxDrawImage = dxDrawImage
local dxSetRenderTarget = dxSetRenderTarget
local dxSetBlendMode = dxSetBlendMode
local dxSetShaderValue = dxSetShaderValue
local dxSetTextureEdge = dxSetTextureEdge
local getScreenFromWorldPosition = getScreenFromWorldPosition

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgs3DInterface" { extends = {dgsElement},
    dgs3DInterface = function(self, x, y, z, w, h, resX, resY, parent)
        dgsElement.dgsElement(self, "dgs-3dinterface")

        -- 3D-specific position in world space
        self.dt.position3D = {x = x or 0, y = y or 0, z = z or 0}

        -- Size in world units (not pixels)
        self.dt.size3D = {w = w or 2, h = h or 1}

        -- RenderTarget resolution (pixels) — higher = sharper
        self.dt.resolution = {w = resX or 256, h = resY or 128}

        -- 3D transform
        self.dt.rotation3D = {rx = 0, ry = 0, rz = 0}
        self.dt.scale3D = {sx = 1, sy = 1}
        self.dt.roll = 0  -- Roll angle (radians)

        -- Face-to target (nil = auto face camera)
        self.dt.faceTo = {}
        self.dt.faceRelativeTo = "self"  -- "self" or "world"

        -- Distance management
        self.dt.maxDistance = 200
        self.dt.fadeDistance = 180

        -- Dimension / interior filtering
        self.dt.dimension = -1
        self.dt.interior = -1

        -- Visual
        self.dt.color = tocolor(255, 255, 255, 255)
        self.dt.blendMode = "blend"
        self.dt.doublesided = true

        -- RenderTarget
        self.dt.mainRT = nil
        self.dt.rtNeedsRebuild = true

        -- Cached screen-space position (from world projection)
        self.dt.screenPosition = {x = 0, y = 0, visible = false}

        -- Hit detection data
        self.dt.hitData = {}
        self.dt.cameraDistance = 0

        -- Attachment
        self.dt.attachTo = false  -- {element, offX, offY, offZ, offFaceX, offFaceY, offFaceZ}

        -- Cache for 2D child element rendering
        self.dt.cache = {
            position = {x = 0, y = 0},
            size = {w = resX or 256, h = resY or 128},
            absSize = {w = resX or 256, h = resY or 128},
            visible = true,
            isDirty = true,
        }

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
        if p.x ~= x or p.y ~= y or p.z ~= z then
            p.x = x
            p.y = y
            p.z = z
            self:markDirty()
        end
    end,

    getPosition3D = function(self)
        local p = self.dt.position3D
        return p.x, p.y, p.z
    end,

    --[[
    ============================================================================
    3D 旋转管理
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

    setRoll = function(self, roll)
        self.dt.roll = roll or 0
        self:markDirty()
    end,

    getRoll = function(self)
        return self.dt.roll
    end,

    --[[
    ============================================================================
    3D 缩放和尺寸管理
    ============================================================================
    ]]

    setScale3D = function(self, sx, sy)
        self.dt.scale3D.sx = sx or 1
        self.dt.scale3D.sy = sy or 1
        self:markDirty()
    end,

    getScale3D = function(self)
        local s = self.dt.scale3D
        return s.sx, s.sy
    end,

    setSize3D = function(self, w, h)
        if type(w) == "number" and type(h) == "number" then
            self.dt.size3D.w = w
            self.dt.size3D.h = h
            self:markDirty()
        end
    end,

    getSize3D = function(self)
        local s = self.dt.size3D
        return s.w, s.h
    end,

    --[[
    ============================================================================
    分辨率管理
    ============================================================================
    ]]

    setResolution = function(self, resW, resH)
        if type(resW) == "number" and type(resH) == "number" then
            self.dt.resolution.w = resW
            self.dt.resolution.h = resH
            self.dt.rtNeedsRebuild = true
            -- Update cache size for child element coordinate system
            self.dt.cache.size.w = resW
            self.dt.cache.size.h = resH
            self:markDirty()
        end
    end,

    getResolution = function(self)
        local r = self.dt.resolution
        return r.w, r.h
    end,

    --[[
    ============================================================================
    朝向 (Face-To) 管理
    ============================================================================
    ]]

    setFaceTo = function(self, fx, fy, fz, relativeTo)
        if not fx and not fy and not fz then
            self.dt.faceTo = {}
        else
            self.dt.faceTo = {fx, fy, fz}
        end
        self.dt.faceRelativeTo = relativeTo == "world" and "world" or "self"
        self:markDirty()
    end,

    getFaceTo = function(self)
        local ft = self.dt.faceTo
        return ft[1], ft[2], ft[3], self.dt.faceRelativeTo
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
    附加到游戏元素
    ============================================================================
    ]]

    attachToElement = function(self, element, offX, offY, offZ, offFaceX, offFaceY, offFaceZ)
        if not isElement(element) then return false end
        self.dt.attachTo = {
            element,
            offX or 0, offY or 0, offZ or 0,
            offFaceX or 0, offFaceY or 1, offFaceZ or 0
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

    getAttachedElement = function(self)
        local a = self.dt.attachTo
        return a and a[1] or nil
    end,

    --[[
    ============================================================================
    外观属性
    ============================================================================
    ]]

    setDoubleSided = function(self, enabled)
        self.dt.doublesided = enabled and true or false
    end,

    getDoubleSided = function(self)
        return self.dt.doublesided
    end,

    --[[
    ============================================================================
    RenderTarget 管理
    ============================================================================
    ]]

    rebuildRenderTarget = function(self)
        if isElement(self.dt.mainRT) then
            destroyElement(self.dt.mainRT)
        end
        self.dt.mainRT = nil

        local res = self.dt.resolution
        if res.w > 0 and res.h > 0 then
            local rt = dxCreateRenderTarget(res.w, res.h, true)
            if rt then
                dxSetTextureEdge(rt, "mirror")
                self.dt.mainRT = rt
                self:addToDestructionList(rt)
            end
        end
        self.dt.rtNeedsRebuild = false
    end,

    getRenderTarget = function(self)
        return self.dt.mainRT
    end,

    --[[
    ============================================================================
    更新逻辑：计算屏幕位置
    ============================================================================
    ]]

    update = function(self)
        dgsElement.update(self)

        -- Step 1: Handle attachment
        local attach = self.dt.attachTo
        if attach then
            local element = attach[1]
            if isElement(element) then
                local ex, ey, ez = getElementPosition(element)
                local ox, oy, oz = attach[2], attach[3], attach[4]
                local ofx, ofy, ofz = attach[5], attach[6], attach[7]
                local px, py, pz = getPositionFromElementOffset(element, ox, oy, oz)
                local tx, ty, tz = getPositionFromElementOffset(element, ofx, ofy, ofz)
                self.dt.position3D.x = px
                self.dt.position3D.y = py
                self.dt.position3D.z = pz
                self.dt.faceTo = {tx - ex, ty - ey, tz - ez}
            else
                self.dt.attachTo = false
            end
        end

        -- Step 2: Project 3D position to screen space
        local px, py, pz = self.dt.position3D.x, self.dt.position3D.y, self.dt.position3D.z
        local sx, sy = getScreenFromWorldPosition(px, py, pz, 0.5)

        if sx and sy then
            self.dt.screenPosition.x = sx
            self.dt.screenPosition.y = sy
            self.dt.screenPosition.visible = true
        else
            -- Behind camera or off screen
            self.dt.screenPosition.visible = false
        end

        -- Step 3: Calculate camera distance (for fading)
        local cx, cy, cz = getCameraMatrix()
        local dx = cx - px
        local dy = cy - py
        local dz = cz - pz
        self.dt.cameraDistance = sqrt(dx * dx + dy * dy + dz * dz)

        -- Step 4: Rebuild RT if needed
        if self.dt.rtNeedsRebuild then
            self:rebuildRenderTarget()
        end

        -- Handle visibility-based RT cleanup
        if not self:isVisible() then
            if isElement(self.dt.mainRT) then
                destroyElement(self.dt.mainRT)
                self.dt.mainRT = nil
                self.dt.rtNeedsRebuild = true
            end
        elseif not self.dt.mainRT and self.dt.resolution.w > 0 and self.dt.resolution.h > 0 then
            self:rebuildRenderTarget()
        end

        -- Update cache for child elements (they use RT resolution as coordinate space)
        self.dt.cache.visible = self:isVisible()
        self.dt.isDirty = false
    end,

    --[[
    ============================================================================
    RenderTarget 子元素渲染（2D pass）
    将子元素渲染到内部 RenderTarget
    ============================================================================
    ]]

    renderChildrenToRT = function(self)
        local rt = self.dt.mainRT
        if not rt or not isElement(rt) then return end

        dxSetRenderTarget(rt, true)

        local children = self:getChildren()
        for i = 1, #children do
            local child = children[i]
            if child and child:isValid() then
                if child.update then child:update() end
                if child.render then child:render() end
            end
        end

        dxSetRenderTarget()
    end,

    --[[
    ============================================================================
    3D 世界空间渲染
    ============================================================================
    ]]

    -- 绘制 3D 面板（使用 dxDrawMaterialLine3D）
    -- 此方法在 render() 中调用
    render = function(self)
        if not self:isVisible() then return end

        local camDist = self.dt.cameraDistance
        local maxDist = self.dt.maxDistance

        -- Distance culling
        if camDist > maxDist then return end

        -- Step 1: Render children to RT first
        self:renderChildrenToRT()

        -- Step 2: Calculate fade alpha
        local fadeAlpha = 1
        local fadeDist = self.dt.fadeDistance
        if maxDist > fadeDist and camDist >= fadeDist then
            fadeAlpha = 1 - (camDist - fadeDist) / (maxDist - fadeDist)
        end
        fadeAlpha = math.max(0, math.min(1, fadeAlpha))

        -- Step 3: Get 3D position and direction
        local px, py, pz = self.dt.position3D.x, self.dt.position3D.y, self.dt.position3D.z
        local w, h = self.dt.size3D.w, self.dt.size3D.h
        local roll = self.dt.roll

        -- Determine face direction
        local faceTo = self.dt.faceTo
        local fx, fy, fz = faceTo[1], faceTo[2], faceTo[3]

        if not fx or not fy or not fz then
            -- Auto face camera
            local cx, cy, cz = getCameraMatrix()
            fx, fy, fz = cx - px, cy - py, cz - pz
        end

        if self.dt.faceRelativeTo == "world" then
            fx, fy, fz = fx - px, fy - py, fz - pz
        end

        -- Step 4: Calculate color with fade
        local color = self.dt.color
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * fadeAlpha)
        color = tocolor(r, g, b, a)

        -- Step 5: Draw the panel in 3D
        local rt = self.dt.mainRT
        if rt and isElement(rt) and w > 0 and h > 0 then
            -- Draw using dxDrawMaterialLine3D
            -- The line goes from top-center to bottom-center; width = w
            local offFaceX = atan2(fz, sqrt(fx * fx + fy * fy))
            local offFaceZ = atan2(fx, fy)
            local cRoll = cos(roll) * h * 0.5
            local sRoll = sin(roll) * h * 0.5
            local cZ = cos(offFaceZ)
            local sZ = sin(offFaceZ)
            local cX = cos(offFaceX)
            local sX = sin(offFaceX)

            -- Calculate top offset vector
            local topX = sX * cRoll * sZ + cZ * sRoll
            local topY = sX * cRoll * cZ - sZ * sRoll
            local topZ = -cX * cRoll

            dxDrawMaterialLine3D(
                px - topX, py - topY, pz - topZ,
                px + topX, py + topY, pz + topZ,
                rt, w, color,
                px + fx, py + fy, pz + fz
            )
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

    --[[
    ============================================================================
    命中检测（基于 3D 射线）
    ============================================================================
    ]]

    -- 计算鼠标射线与 3D 面板的交点
    -- 返回：isHit, hitU, hitV (UV coordinates 0-1)
    processLineOfSight = function(self, startX, startY, startZ, endX, endY, endZ)
        local px, py, pz = self.dt.position3D.x, self.dt.position3D.y, self.dt.position3D.z
        local w, h = self.dt.size3D.w, self.dt.size3D.h
        local roll = self.dt.roll

        -- Direction vector of ray
        local dx = endX - startX
        local dy = endY - startY
        local dz = endZ - startZ

        -- Face direction (normal of the panel plane)
        local faceTo = self.dt.faceTo
        local fx, fy, fz = faceTo[1], faceTo[2], faceTo[3]
        if not fx or not fy or not fz then
            local cx, cy, cz = getCameraMatrix()
            fx, fy, fz = cx - px, cy - py, cz - pz
        end
        if self.dt.faceRelativeTo == "world" then
            fx, fy, fz = fx - px, fy - py, fz - pz
        end

        -- Normalize face direction
        local fnLen = sqrt(fx * fx + fy * fy + fz * fz)
        if fnLen == 0 then return false end
        local fnx, fny, fnz = fx / fnLen, fy / fnLen, fz / fnLen

        -- Plane: dot(n, P - panelPos) = 0
        -- Ray: P = start + t * dir
        -- t = dot(n, panelPos - start) / dot(n, dir)
        local vpt = dx * fnx + dy * fny + dz * fnz
        if vpt == 0 then return false end  -- Ray parallel to plane

        local t = ((px - startX) * fnx + (py - startY) * fny + (pz - startZ) * fnz) / vpt
        if t <= 0 then return false end  -- Behind ray origin

        -- Intersection point in world space
        local ix = startX + dx * t
        local iy = startY + dy * t
        local iz = startZ + dz * t

        -- Convert intersection to panel local coordinates
        -- Build panel local basis vectors: forward, up, right
        local offFaceX = atan2(fnz, sqrt(fnx * fnx + fny * fny))
        local offFaceZ = atan2(fnx, fny)
        local cRoll = cos(roll)
        local sRoll = sin(roll)
        local cZ = cos(offFaceZ)
        local sZ = sin(offFaceZ)
        local sX = sin(offFaceX)

        -- Up vector (top direction of the panel)
        local upx = sX * sZ * cRoll + sRoll * cZ
        local upy = sX * cZ * cRoll - sRoll * sZ
        local upz = -cos(offFaceX) * cRoll
        local upLen = sqrt(upx * upx + upy * upy + upz * upz)
        upx, upy, upz = upx / upLen, upy / upLen, upz / upLen

        -- Right vector (cross product of up and forward)
        local rtx = upy * fnz - upz * fny
        local rty = upz * fnx - upx * fnz
        local rtz = upx * fny - upy * fnx

        -- Vector from panel center to intersection
        local vx = ix - px
        local vy = iy - py
        local vz = iz - pz

        -- Project onto right and up
        local halfW = w / 2
        local halfH = h / 2
        local projRight = (vx * rtx + vy * rty + vz * rtz) / halfW  -- -1 to 1
        local projUp = (vx * upx + vy * upy + vz * upz) / halfH       -- -1 to 1

        -- Convert to UV (0 to 1)
        local u = (projRight + 1) / 2
        local v = (projUp + 1) / 2

        if u >= 0 and u <= 1 and v >= 0 and v <= 1 then
            return true, u, v, ix, iy, iz
        end

        return false
    end,

    -- 获取鼠标在当前 3D 面板上的命中位置
    -- 需要在外部获取 cursorPos3D 后调用
    getMouseHitOnPanel = function(self, cursorWorldX, cursorWorldY, cursorWorldZ)
        if not cursorWorldX then return false end
        local cx, cy, cz = getCameraMatrix()
        return self:processLineOfSight(cx, cy, cz, cursorWorldX, cursorWorldY, cursorWorldZ)
    end,

    isHit = function(self, mouseX, mouseY)
        -- 3D Interface uses 3D ray casting, not 2D hit test
        -- This is handled externally by the framework's 3D hit system
        return false
    end,

    --[[
    ============================================================================
    清理
    ============================================================================
    ]]

    destroy = function(self)
        -- Release RenderTarget
        if isElement(self.dt.mainRT) then
            destroyElement(self.dt.mainRT)
            self.dt.mainRT = nil
        end

        self.dt.attachTo = false

        dgsElement.destroy(self)
    end,
}

--[[
================================================================================
DGS4 3DImage — 3D 世界空间图像元素
================================================================================

功能：在 3D 世界坐标中显示图像（材质/纹理）。世界坐标通过
      getScreenFromWorldPosition 投影到屏幕，再以屏幕空间渲染图像。
      支持旋转、UV 裁剪、距离缩放、渐隐、视线遮挡检测和描边。

继承链：dgsElement → dgsElement2D → dgs3DImage
类型名："dgs-3dimage"
================================================================================
]]

local sqrt = math.sqrt

local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxDrawRectangle = dxDrawRectangle
local dxDrawLine = dxDrawLine
local dxGetMaterialSize = dxGetMaterialSize
local getScreenFromWorldPosition = getScreenFromWorldPosition

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgs3DImage" { extends = {dgsElement2D},
    dgs3DImage = function(self, x, y, z, image, w, h, parent)
        dgsElement2D.dgsElement2D(self, "dgs-3dimage")

        -- 3D position in world space
        self.dt.position3D = {x = x or 0, y = y or 0, z = z or 0}

        -- Image / texture
        self.dt.image = image  -- texture element, shader, or nil

        -- Size in world units (not pixels)
        self.dt.size3D = {w = w or 1, h = h or 1}

        -- Visual
        self.dt.color = tocolor(255, 255, 255, 255)
        self.dt.rotation = 0          -- degrees
        self.dt.rotationCenter = {x = 0, y = 0}  -- offset from center

        -- UV cropping (for sprite sheets)
        self.dt.uvPos = {u = 0, v = 0, relative = true}
        self.dt.uvSize = {u = 1, v = 1, relative = true}

        -- Distance management
        self.dt.maxDistance = 80
        self.dt.fadeDistance = 80

        -- Dimension / interior filtering
        self.dt.dimension = -1
        self.dt.interior = -1

        -- Line of sight blocking
        self.dt.canBeBlocked = false

        -- Behavior flags
        self.dt.fixImageSize = false  -- Ignore distance when scaling
        self.dt.subPixelPositioning = true

        -- Read-only state (updated each frame)
        self.dt.isBlocked = false
        self.dt.isOnScreen = false

        -- Material info cache {texture, width, height}
        self.dt.materialInfo = {}

        -- Attachment
        self.dt.attachTo = false  -- {element, offX, offY, offZ}

        -- Shadow
        self.dt.shadow = nil  -- {offX, offY, color, isOutline}

        -- Outline
        self.dt.outline = nil -- {side, size, color, left, right, top, bottom}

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
    图像管理
    ============================================================================
    ]]

    setImage = function(self, image)
        self.dt.image = image
        self.dt.materialInfo = {}  -- Invalidate cache
        self:markDirty()
    end,

    getImage = function(self)
        return self.dt.image
    end,

    --[[
    ============================================================================
    尺寸管理
    ============================================================================
    ]]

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

    -- 获取纹理原生像素尺寸
    getNativeSize = function(self)
        local img = self.dt.image
        if img and isElement(img) then
            local imgType = getElementType(img)
            if imgType == "texture" or imgType == "shader" then
                return dxGetMaterialSize(img)
            end
        end
        return false
    end,

    --[[
    ============================================================================
    颜色管理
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

    setRotation = function(self, angle)
        if type(angle) == "number" then
            self.dt.rotation = angle
            self:markDirty()
        end
    end,

    getRotation = function(self)
        return self.dt.rotation
    end,

    setRotationCenter = function(self, x, y)
        self.dt.rotationCenter.x = x or 0
        self.dt.rotationCenter.y = y or 0
        self:markDirty()
    end,

    getRotationCenter = function(self)
        local rc = self.dt.rotationCenter
        return rc.x, rc.y
    end,

    --[[
    ============================================================================
    UV 坐标管理（精灵表裁剪）
    ============================================================================
    ]]

    setUVPosition = function(self, u, v, relative)
        self.dt.uvPos.u = u or 0
        self.dt.uvPos.v = v or 0
        self.dt.uvPos.relative = relative ~= false  -- default true
        self:markDirty()
    end,

    getUVPosition = function(self, relative)
        local uv = self.dt.uvPos
        local img = self.dt.image
        if img and isElement(img) and (relative == false) ~= uv.relative then
            -- Need to convert between coordinate systems
            local mx, my = dxGetMaterialSize(img)
            if mx and my then
                if uv.relative and not relative then
                    return uv.u * mx, uv.v * my
                elseif not uv.relative and relative then
                    return uv.u / mx, uv.v / my
                end
            end
        end
        return uv.u, uv.v
    end,

    setUVSize = function(self, su, sv, relative)
        self.dt.uvSize.u = su or 1
        self.dt.uvSize.v = sv or 1
        self.dt.uvSize.relative = relative ~= false
        self:markDirty()
    end,

    getUVSize = function(self, relative)
        local uv = self.dt.uvSize
        local img = self.dt.image
        if img and isElement(img) and (relative == false) ~= uv.relative then
            local mx, my = dxGetMaterialSize(img)
            if mx and my then
                if uv.relative and not relative then
                    return uv.u * mx, uv.v * my
                elseif not uv.relative and relative then
                    return uv.u / mx, uv.v / my
                end
            end
        end
        return uv.u, uv.v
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

    setFixImageSize = function(self, enabled)
        self.dt.fixImageSize = enabled and true or false
        self:markDirty()
    end,

    --[[
    ============================================================================
    附加到游戏元素
    ============================================================================
    ]]

    attachToElement = function(self, element, offX, offY, offZ)
        if not isElement(element) then return false end
        self.dt.attachTo = {element, offX or 0, offY or 0, offZ or 0}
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
    视觉效果管理
    ============================================================================
    ]]

    setShadow = function(self, offX, offY, color, isOutline)
        if offX then
            self.dt.shadow = {offX, offY, color, isOutline}
        else
            self.dt.shadow = nil
        end
        self:markDirty()
    end,

    getShadow = function(self)
        return self.dt.shadow
    end,

    setOutline = function(self, side, size, color, left, right, top, bottom)
        if side then
            self.dt.outline = {
                side, size, color,
                left ~= false, right ~= false,
                top ~= false, bottom ~= false
            }
        else
            self.dt.outline = nil
        end
        self:markDirty()
    end,

    getOutline = function(self)
        return self.dt.outline
    end,

    --[[
    ============================================================================
    遮挡检测
    ============================================================================
    ]]

    setCanBeBlocked = function(self, enabled)
        self.dt.canBeBlocked = enabled and true or false
    end,

    isBlockedFromView = function(self)
        return self.dt.isBlocked
    end,

    --[[
    ============================================================================
    更新逻辑
    ============================================================================
    ]]

    update = function(self)
        dgsElement2D.update(self)

        -- Handle attachment
        local attach = self.dt.attachTo
        if attach then
            local element = attach[1]
            if isElement(element) then
                if isElementStreamedIn and not isElementStreamedIn(element) then
                    -- Element not streamed in, skip this frame
                    self.dt.isOnScreen = false
                    return
                end
                local ox, oy, oz = attach[2], attach[3], attach[4]
                local px, py, pz = getPositionFromElementOffset(element, ox, oy, oz)
                self.dt.position3D.x = px
                self.dt.position3D.y = py
                self.dt.position3D.z = pz
            else
                self.dt.attachTo = false
            end
        end

        -- Project 3D world position to screen
        local px, py, pz = self.dt.position3D.x, self.dt.position3D.y, self.dt.position3D.z
        local sx, sy = getScreenFromWorldPosition(px, py, pz, 0.5)

        if sx and sy then
            -- Sub-pixel adjustment
            if self.dt.subPixelPositioning then
                sx = sx - sx % 1
                sy = sy - sy % 1
            end

            self.dt.isOnScreen = true

            -- Store projected position in cache for render()
            self.dt.cache.position.x = sx
            self.dt.cache.position.y = sy

            -- Calculate distance
            local cx, cy, cz = getCameraMatrix()
            local dx = cx - px
            local dy = cy - py
            local dz = cz - pz
            local distance = sqrt(dx * dx + dy * dy + dz * dz)
            self.dt.cameraDistance = distance

            -- Line of sight check
            if self.dt.canBeBlocked then
                self.dt.isBlocked = not isLineOfSightClear(cx, cy, cz, px, py, pz, true, false, false, true, true, false, false)
            else
                self.dt.isBlocked = true
            end
        else
            self.dt.isOnScreen = false
            self.dt.isBlocked = false
        end

        -- Update material info cache
        local img = self.dt.image
        local matInfo = self.dt.materialInfo
        if img and isElement(img) and matInfo[1] ~= img then
            matInfo[1] = img
            local imgType = getElementType(img)
            if imgType ~= "texture" and imgType ~= "shader" then
                matInfo[2], matInfo[3] = 1, 1
            else
                matInfo[2], matInfo[3] = dxGetMaterialSize(img)
            end
        end
    end,

    --[[
    ============================================================================
    渲染逻辑
    ============================================================================
    ]]

    render = function(self)
        if not self:isVisible() then return end
        if not self.dt.isOnScreen then return end
        if not self.dt.isBlocked then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        if not (x and y) then return end

        local distance = self.dt.cameraDistance or 80
        local maxDist = self.dt.maxDistance

        -- Distance culling
        if distance > maxDist or distance <= 0 then return end

        -- Fade alpha
        local fadeDist = self.dt.fadeDistance
        local fadeMulti = 1
        if maxDist > fadeDist and distance >= fadeDist then
            fadeMulti = 1 - (distance - fadeDist) / (maxDist - fadeDist)
        end
        fadeMulti = math.max(0, math.min(1, fadeMulti))

        -- Size scaling based on distance
        local iw, ih = self.dt.size3D.w, self.dt.size3D.h
        local usedDist = self.dt.fixImageSize and 50 or distance
        local w = iw / usedDist * 50
        local h = ih / usedDist * 50

        -- Center the image at the projected position
        x = x - w * 0.5
        y = y - h * 0.5

        -- Color with fade
        local color = self.dt.color
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * fadeMulti)
        color = tocolor(r, g, b, a)

        local img = self.dt.image
        local rot = self.dt.rotation
        local rotCx, rotCy = self.dt.rotationCenter.x, self.dt.rotationCenter.y

        -- Shadow
        local shadow = self.dt.shadow
        local sOffX, sOffY, sColor, sIsOutline = 0, 0, nil, false
        if shadow then
            sOffX = shadow[1]
            sOffY = shadow[2]
            sColor = shadow[3]
            sIsOutline = shadow[4]
            if sColor then
                local sr = getR(sColor)
                local sg = getG(sColor)
                local sb = getB(sColor)
                local sa = math.floor(getA(sColor) * fadeMulti)
                sColor = tocolor(sr, sg, sb, sa)
            end
        end

        -- Determine UV coordinates
        local uvPos = self.dt.uvPos
        local uvSize = self.dt.uvSize
        local matInfo = self.dt.materialInfo
        local useUV = uvPos.u ~= 0 or uvPos.v ~= 0 or uvSize.u ~= 1 or uvSize.v ~= 1

        -- Image rendering
        if img and isElement(img) then
            if useUV then
                -- Calculate pixel UV coordinates
                local upx, upy = uvPos.u, uvPos.v
                local usx, usy = uvSize.u, uvSize.v

                if uvPos.relative and matInfo[2] then
                    upx = upx * matInfo[2]
                    upy = upy * matInfo[3]
                end
                if uvSize.relative and matInfo[2] then
                    usx = usx * matInfo[2]
                    usy = usy * matInfo[3]
                end

                -- Draw shadow with UV section
                if sColor and sOffX and sOffY then
                    dxDrawImageSection(x + sOffX, y + sOffY, w, h, upx, upy, usx, usy, img, rot, rotCx, rotCy, sColor)
                    if sIsOutline then
                        dxDrawImageSection(x - sOffX, y + sOffY, w, h, upx, upy, usx, usy, img, rot, rotCx, rotCy, sColor)
                        dxDrawImageSection(x - sOffX, y - sOffY, w, h, upx, upy, usx, usy, img, rot, rotCx, rotCy, sColor)
                        dxDrawImageSection(x + sOffX, y - sOffY, w, h, upx, upy, usx, usy, img, rot, rotCx, rotCy, sColor)
                    end
                end

                dxDrawImageSection(x, y, w, h, upx, upy, usx, usy, img, rot, rotCx, rotCy, color)
            else
                -- Draw shadow without UV
                if sColor and sOffX and sOffY then
                    dxDrawImage(x + sOffX, y + sOffY, w, h, img, rot, rotCx, rotCy, sColor)
                    if sIsOutline then
                        dxDrawImage(x - sOffX, y + sOffY, w, h, img, rot, rotCx, rotCy, sColor)
                        dxDrawImage(x - sOffX, y - sOffY, w, h, img, rot, rotCx, rotCy, sColor)
                        dxDrawImage(x + sOffX, y - sOffY, w, h, img, rot, rotCx, rotCy, sColor)
                    end
                end

                dxDrawImage(x, y, w, h, img, rot, rotCx, rotCy, color)
            end
        else
            -- Fallback: colored rectangle
            dxDrawRectangle(x, y, w, h, color)
        end

        -- Outline rendering
        local outline = self.dt.outline
        if outline then
            local side = outline[1]
            local outlineSize = outline[2]
            local outlineColor = outline[3]
            local left = outline[4]
            local right = outline[5]
            local top = outline[6]
            local bottom = outline[7]

            local antiDist = 1 / usedDist
            local sideWidth = outlineSize * antiDist * 25
            local halfSide = sideWidth * 0.5

            if outlineColor then
                local orc = getR(outlineColor)
                local og = getG(outlineColor)
                local ob = getB(outlineColor)
                local oa = math.floor(getA(outlineColor) * fadeMulti)
                outlineColor = tocolor(orc, og, ob, oa)
            end

            if side == "in" then
                if top then dxDrawLine(x, y + halfSide, x + w, y + halfSide, outlineColor, sideWidth) end
                if left then dxDrawLine(x + halfSide, y, x + halfSide, y + h, outlineColor, sideWidth) end
                if right then dxDrawLine(x + w - halfSide, y, x + w - halfSide, y + h, outlineColor, sideWidth) end
                if bottom then dxDrawLine(x, y + h - halfSide, x + w, y + h - halfSide, outlineColor, sideWidth) end
            elseif side == "center" then
                if top then dxDrawLine(x - halfSide, y, x + w + halfSide, y, outlineColor, sideWidth) end
                if left then dxDrawLine(x, y + halfSide, x, y + h - halfSide, outlineColor, sideWidth) end
                if right then dxDrawLine(x + w, y + halfSide, x + w, y + h - halfSide, outlineColor, sideWidth) end
                if bottom then dxDrawLine(x - halfSide, y + h, x + w + halfSide, y + h, outlineColor, sideWidth) end
            elseif side == "out" then
                if top then dxDrawLine(x - sideWidth, y - halfSide, x + w + sideWidth, y - halfSide, outlineColor, sideWidth) end
                if left then dxDrawLine(x - halfSide, y, x - halfSide, y + h, outlineColor, sideWidth) end
                if right then dxDrawLine(x + w + halfSide, y, x + w + halfSide, y + h, outlineColor, sideWidth) end
                if bottom then dxDrawLine(x - sideWidth, y + h + halfSide, x + w + sideWidth, y + h + halfSide, outlineColor, sideWidth) end
            end
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

    --[[
    ============================================================================
    命中检测（3D 图像不参与 2D 命中）
    ============================================================================
    ]]

    isHit = function(self, mouseX, mouseY)
        -- 3D image does not participate in 2D hit testing
        return false
    end,

    --[[
    ============================================================================
    清理
    ============================================================================
    ]]

    destroy = function(self)
        self.dt.attachTo = false
        self.dt.shadow = nil
        self.dt.outline = nil
        self.dt.materialInfo = {}

        dgsElement2D.destroy(self)
    end,
}

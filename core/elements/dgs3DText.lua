--[[
================================================================================
DGS4 3DText — 3D 世界空间文字元素
================================================================================

功能：在 3D 世界坐标中显示文字。世界坐标通过 getScreenFromWorldPosition
      投影到屏幕，再以屏幕空间渲染文字。支持距离缩放、渐隐、
      视线遮挡检测、描边、阴影和附加到游戏元素。

继承链：dgsElement → dgsElement2D → dgs3DText
类型名："dgs-3dtext"
================================================================================
]]

local sqrt = math.sqrt

local dxDrawText = dxDrawText
local dxDrawLine = dxDrawLine
local dxGetFontHeight = dxGetFontHeight
local dxGetTextWidth = dxGetTextWidth
local getScreenFromWorldPosition = getScreenFromWorldPosition

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgs3DText" { extends = {dgsElement2D},
    dgs3DText = function(self, x, y, z, text, parent)
        dgsElement2D.dgsElement2D(self, "dgs-3dtext")

        -- 3D position in world space
        self.dt.position3D = {x = x or 0, y = y or 0, z = z or 0}

        -- Text properties
        self.dt.text = tostring(text or "")
        self.dt.font = "default"
        self.dt.scale = {x = 1, y = 1}  -- Text scale (multiplier)
        self.dt.color = tocolor(255, 255, 255, 255)
        self.dt.colorCoded = false

        -- Alignment
        self.dt.alignment = {h = "center", v = "center"}

        -- Distance management
        self.dt.maxDistance = 80
        self.dt.fadeDistance = 80

        -- Dimension / interior filtering
        self.dt.dimension = -1
        self.dt.interior = -1

        -- Line of sight blocking
        self.dt.canBeBlocked = false

        -- Behavior flags
        self.dt.fixTextSize = false   -- Ignore distance when scaling
        self.dt.subPixelPositioning = true

        -- Read-only state (updated each frame)
        self.dt.isBlocked = false
        self.dt.isOnScreen = false

        -- Offset from projected screen position (pixels)
        self.dt.textOffset = {x = 0, y = 0}

        -- Shadow
        self.dt.shadow = nil  -- {offX, offY, color, isOutline, font}

        -- Outline
        self.dt.outline = nil -- {side, size, color, left, right, top, bottom}

        -- Attachment
        self.dt.attachTo = false  -- {element, offX, offY, offZ}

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
    文字内容管理
    ============================================================================
    ]]

    setText = function(self, text)
        self.dt.text = tostring(text or "")
        self:markDirty()
    end,

    getText = function(self)
        return self.dt.text
    end,

    --[[
    ============================================================================
    文字样式管理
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

    setScale = function(self, sx, sy)
        self.dt.scale.x = sx or 1
        self.dt.scale.y = sy or 1
        self:markDirty()
    end,

    getScale = function(self)
        return self.dt.scale.x, self.dt.scale.y
    end,

    setFont = function(self, font)
        self.dt.font = font or "default"
        self:markDirty()
    end,

    getFont = function(self)
        return self.dt.font
    end,

    setAlignment = function(self, hAlign, vAlign)
        self.dt.alignment.h = hAlign or "center"
        self.dt.alignment.v = vAlign or "center"
        self:markDirty()
    end,

    getAlignment = function(self)
        local a = self.dt.alignment
        return a.h, a.v
    end,

    setColorCoded = function(self, enabled)
        self.dt.colorCoded = enabled and true or false
        self:markDirty()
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
    文字效果管理
    ============================================================================
    ]]

    setShadow = function(self, offX, offY, color, isOutline, font)
        if offX then
            self.dt.shadow = {offX, offY, color, isOutline, font}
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

    setTextOffset = function(self, offX, offY)
        self.dt.textOffset.x = offX or 0
        self.dt.textOffset.y = offY or 0
        self:markDirty()
    end,

    getTextOffset = function(self)
        return self.dt.textOffset.x, self.dt.textOffset.y
    end,

    setFixTextSize = function(self, enabled)
        self.dt.fixTextSize = enabled and true or false
        self:markDirty()
    end,

    --[[
    ============================================================================
    遮挡检测
    ============================================================================
    ]]

    setCanBeBlocked = function(self, enabled)
        self.dt.canBeBlocked = enabled and true or false
    end,

    getCanBeBlocked = function(self)
        return self.dt.canBeBlocked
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
            -- Apply pixel offset
            sx = sx + self.dt.textOffset.x
            sy = sy + self.dt.textOffset.y

            self.dt.isOnScreen = true

            -- Store projected position in cache for render()
            self.dt.cache.position.x = sx
            self.dt.cache.position.y = sy

            -- Calculate distance for scaling and fading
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
        local fadeDist = self.dt.fadeDistance

        -- Distance culling
        if distance > maxDist or distance <= 0 then return end

        -- Fade alpha
        local fadeMulti = 1
        if maxDist > fadeDist and distance >= fadeDist then
            fadeMulti = 1 - (distance - fadeDist) / (maxDist - fadeDist)
        end
        fadeMulti = math.max(0, math.min(1, fadeMulti))

        -- Text size scaling based on distance
        local tsx, tsy = self.dt.scale.x, self.dt.scale.y
        local usedDist = self.dt.fixTextSize and 50 or distance
        local sizeX = tsx * tsx / usedDist * 50
        local sizeY = tsy * tsy / usedDist * 50

        -- Color with fade
        local color = self.dt.color
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * fadeMulti)
        color = tocolor(r, g, b, a)

        -- Sub-pixel positioning
        if self.dt.subPixelPositioning then
            x = x - x % 1
            y = y - y % 1
        end

        local text = self.dt.text
        local font = self.dt.font
        local alignH, alignV = self.dt.alignment.h, self.dt.alignment.v

        -- Shadow rendering
        local shadow = self.dt.shadow
        local sOffX, sOffY, sColor, sIsOutline, sFont = 0, 0, nil, false, nil
        if shadow then
            local antiDist = 1 / usedDist
            sOffX = shadow[1] * antiDist * 50
            sOffY = shadow[2] * antiDist * 50
            sColor = shadow[3]
            sIsOutline = shadow[4]
            sFont = shadow[5]
            if sColor then
                local sr = getR(sColor)
                local sg = getG(sColor)
                local sb = getB(sColor)
                local sa = math.floor(getA(sColor) * fadeMulti)
                sColor = tocolor(sr, sg, sb, sa)
            end
        end

        -- Main text rendering (with shadow support via offset params)
        dxDrawText(
            text,
            x, y, x, y,
            color,
            sizeX, sizeY,
            font,
            alignH, alignV,
            false, false, false,
            self.dt.colorCoded,
            self.dt.subPixelPositioning,
            0, 0, 0, 0,
            sOffX, sOffY, sColor, sIsOutline, sFont
        )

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

            -- Get text dimensions for outline positioning
            local tw = dxGetTextWidth(text, sizeX, font)
            local th = dxGetFontHeight(sizeY, font)

            -- Adjust position based on alignment
            local ox, oy = x, y
            if alignH == "center" then ox = x - tw * 0.5
            elseif alignH == "right" then ox = x - tw end
            if alignV == "center" then oy = y - th * 0.5
            elseif alignV == "bottom" then oy = y - th end

            if side == "in" then
                if top then dxDrawLine(ox, oy + halfSide, ox + tw, oy + halfSide, outlineColor, sideWidth) end
                if left then dxDrawLine(ox + halfSide, oy, ox + halfSide, oy + th, outlineColor, sideWidth) end
                if right then dxDrawLine(ox + tw - halfSide, oy, ox + tw - halfSide, oy + th, outlineColor, sideWidth) end
                if bottom then dxDrawLine(ox, oy + th - halfSide, ox + tw, oy + th - halfSide, outlineColor, sideWidth) end
            elseif side == "center" then
                if top then dxDrawLine(ox - halfSide, oy, ox + tw + halfSide, oy, outlineColor, sideWidth) end
                if left then dxDrawLine(ox, oy + halfSide, ox, oy + th - halfSide, outlineColor, sideWidth) end
                if right then dxDrawLine(ox + tw, oy + halfSide, ox + tw, oy + th - halfSide, outlineColor, sideWidth) end
                if bottom then dxDrawLine(ox - halfSide, oy + th, ox + tw + halfSide, oy + th, outlineColor, sideWidth) end
            elseif side == "out" then
                if top then dxDrawLine(ox - sideWidth, oy - halfSide, ox + tw + sideWidth, oy - halfSide, outlineColor, sideWidth) end
                if left then dxDrawLine(ox - halfSide, oy, ox - halfSide, oy + th, outlineColor, sideWidth) end
                if right then dxDrawLine(ox + tw + halfSide, oy, ox + tw + halfSide, oy + th, outlineColor, sideWidth) end
                if bottom then dxDrawLine(ox - sideWidth, oy + th + halfSide, ox + tw + sideWidth, oy + th + halfSide, outlineColor, sideWidth) end
            end
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

    --[[
    ============================================================================
    命中检测（3D 文字不参与 2D 命中）
    ============================================================================
    ]]

    isHit = function(self, mouseX, mouseY)
        -- 3D text does not participate in 2D hit testing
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

        dgsElement2D.destroy(self)
    end,
}

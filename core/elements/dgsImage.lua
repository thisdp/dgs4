--[[
================================================================================
DGS4 Image Element - dgsImage
================================================================================

Renders image materials (texture/shader/svg) with support for UV cropping,
rotation, color tinting, and directional shadow effects.

Inheritance chain: dgsElement -> dgsElement2D -> dgsImage
]]

-- Localize MTA dx functions
local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxDrawRectangle = dxDrawRectangle
local dxGetMaterialSize = dxGetMaterialSize
local dxCreateTexture = dxCreateTexture

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsImage" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsImage = function(self, parent, x, y, w, h, image, color)
        -- Initialize dgsElement2D base
        dgsElement2D.dgsElement2D(self, "dgs-image")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Image-specific properties
        self.dt.image = nil
        self.dt.textureOwned = false     -- true when texture was auto-created from string path
        self.dt.UVPos = {}               -- {x, y, relative}, empty = no UV section rendering
        self.dt.UVSize = {}              -- {sx, sy, relative}, defaults to {1, 1, true}
        self.dt.shadow = nil             -- {offX, offY, color, isOutline}
        self.dt.materialInfo = {}        -- cache: [0]=materialRef, [1]=nativeW, [2]=nativeH

        -- Apply optional constructor params
        if color then
            self:setColor(color)
        end

        if image then
            self:setImage(image)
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
        -- Clean up auto-owned texture
        if isElement(self.dt.image) and self.dt.textureOwned then
            destroyElement(self.dt.image)
        end
        self.dt.image = nil
        self.dt.materialInfo = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Image Material Management
================================================================================
]]
    -- Set the image material. Accepts a MTA texture/shader/svg element or a
    -- string file path (which will be auto-loaded via dxCreateTexture).
    setImage = function(self, image)
        -- Destroy previously owned texture
        if isElement(self.dt.image) and self.dt.textureOwned then
            destroyElement(self.dt.image)
        end

        self.dt.textureOwned = false

        if type(image) == "string" then
            local texture = dxCreateTexture(image)
            if not isElement(texture) then
                self.dt.image = nil
                return false
            end
            self.dt.image = texture
            self.dt.textureOwned = true
        else
            self.dt.image = image
        end

        -- Reset material info cache so it will be recalculated on next render
        self.dt.materialInfo = {}
        self:markDirty()
        return true
    end,

    getImage = function(self)
        return self.dt.image
    end,

    -- Get the native pixel dimensions of the image material.
    -- Returns (width, height) for texture/svg types, (0, 0) for shaders,
    -- or false if no valid image is set.
    getNativeSize = function(self)
        local image = self.dt.image
        if isElement(image) then
            local imageType = getElementType(image) or ""
            if imageType == "shader" then
                return 0, 0
            else
                return dxGetMaterialSize(image)
            end
        end
        return false
    end,

--[[
================================================================================
UV Coordinate Management
================================================================================
]]
    -- Set the UV starting position for image cropping.
    -- When relative = true (default), x/y are fractions of the material size (0-1).
    -- When relative = false, x/y are absolute pixel offsets.
    setUVPosition = function(self, x, y, relative)
        x = x or 0
        y = y or 0
        self.dt.UVPos = {x, y, relative ~= false}
        self:markDirty()
        return true
    end,

    -- Get the UV starting position, with optional conversion between relative/absolute.
    getUVPosition = function(self, relative)
        local uvPos = self.dt.UVPos
        local image = self.dt.image
        local x, y = uvPos[1], uvPos[2]
        if x == nil then return false end
        if isElement(image) then
            local imageType = getElementType(image) or ""
            if imageType ~= "shader" then
                local mw, mh = dxGetMaterialSize(image)
                if uvPos[3] and not relative then
                    x, y = x * mw, y * mh
                elseif not uvPos[3] and relative then
                    x, y = x / mw, y / mh
                end
            end
        end
        return x, y
    end,

    -- Set the UV size (cropping extent).
    -- When relative = true (default), sx/sy are fractions of the material size.
    setUVSize = function(self, sx, sy, relative)
        sx = sx or 1
        sy = sy or 1
        self.dt.UVSize = {sx, sy, relative ~= false}
        self:markDirty()
        return true
    end,

    getUVSize = function(self, relative)
        local uvSize = self.dt.UVSize
        local image = self.dt.image
        local sx, sy = uvSize[1], uvSize[2]
        if sx == nil then return false end
        if isElement(image) then
            local imageType = getElementType(image) or ""
            if imageType ~= "shader" then
                local mw, mh = dxGetMaterialSize(image)
                if uvSize[3] and not relative then
                    sx, sy = sx * mw, sy * mh
                elseif not uvSize[3] and relative then
                    sx, sy = sx / mw, sy / mh
                end
            end
        end
        return sx, sy
    end,

--[[
================================================================================
Shadow Management
================================================================================
]]
    -- Set image shadow. Pass nil for offX/offY/color to remove shadow.
    -- isOutline: if true, draws shadow in all 4 diagonal directions (outline effect).
    setShadow = function(self, offX, offY, color, isOutline)
        if offX and offY and color then
            self.dt.shadow = {offX, offY, color, isOutline or false}
        else
            self.dt.shadow = nil
        end
        self:markDirty()
        return true
    end,

    getShadow = function(self)
        return self.dt.shadow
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

        local image = self.dt.image
        local postGUI = self.dt.postGUI

        -- Compute tint color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- If no image material is set, fall back to a colored rectangle
        if not isElement(image) then
            dxDrawRectangle(x, y, w, h, color, postGUI)
            gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
            return
        end

        -- Update material info cache (native dimensions)
        local matInfo = self.dt.materialInfo
        local imageType = getElementType(image) or ""

        if imageType == "shader" then
            -- Shaders don't have a native pixel size; use render size
            matInfo[1], matInfo[2] = w, h
        else
            -- Refresh cache if the material reference changed
            if matInfo[0] ~= image then
                matInfo[0] = image
                if imageType == "texture" or imageType == "svg" then
                    matInfo[1], matInfo[2] = dxGetMaterialSize(image)
                else
                    matInfo[1], matInfo[2] = 1, 1
                end
            end
        end

        -- Compute rotation parameters
        local rot = self.dt.rotation or 0
        local rcX, rcY = self:getRotationCenter()
        local rotOffX = w * rcX
        local rotOffY = h * rcY

        -- Determine if UV section rendering should be used
        -- UV section is used only when UVPos has been explicitly set
        local uvPos = self.dt.UVPos
        local useSection = uvPos[1] ~= nil and uvPos[2] ~= nil

        local uvPx, uvPy, uvSx, uvSy
        if useSection then
            local px, py, pRlt = uvPos[1], uvPos[2], uvPos[3]
            local uvSize = self.dt.UVSize
            local sx, sy, sRlt = uvSize[1] or 1, uvSize[2] or 1, uvSize[3] ~= false

            uvPx = pRlt and px * (matInfo[1] or 1) or px
            uvPy = pRlt and py * (matInfo[2] or 1) or py
            uvSx = (sRlt ~= false) and sx * (matInfo[1] or 1) or sx
            uvSy = (sRlt ~= false) and sy * (matInfo[2] or 1) or sy
        end

        -- Draw shadow (if configured)
        local shadow = self.dt.shadow
        if shadow then
            local sox, soy, sc, isOutline = shadow[1], shadow[2], shadow[3], shadow[4]
            local sR = getR(sc)
            local sG = getG(sc)
            local sB = getB(sc)
            local sA = math.floor(getA(sc) * self.dt.transparent)
            local shadowColor = tocolor(sR, sG, sB, sA)

            if useSection then
                -- Shadow with UV section
                dxDrawImageSection(x + sox, y + soy, w, h,
                    uvPx, uvPy, uvSx, uvSy,
                    image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                if isOutline then
                    dxDrawImageSection(x - sox, y + soy, w, h,
                        uvPx, uvPy, uvSx, uvSy,
                        image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                    dxDrawImageSection(x - sox, y - soy, w, h,
                        uvPx, uvPy, uvSx, uvSy,
                        image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                    dxDrawImageSection(x + sox, y - soy, w, h,
                        uvPx, uvPy, uvSx, uvSy,
                        image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                end
            else
                -- Shadow without UV section
                dxDrawImage(x + sox, y + soy, w, h,
                    image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                if isOutline then
                    dxDrawImage(x - sox, y + soy, w, h,
                        image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                    dxDrawImage(x - sox, y - soy, w, h,
                        image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                    dxDrawImage(x + sox, y - soy, w, h,
                        image, rot, rotOffX, rotOffY, shadowColor, postGUI)
                end
            end
        end

        -- Draw main image
        if useSection then
            dxDrawImageSection(x, y, w, h,
                uvPx, uvPy, uvSx, uvSy,
                image, rot, rotOffX, rotOffY, color, postGUI)
        else
            dxDrawImage(x, y, w, h,
                image, rot, rotOffX, rotOffY, color, postGUI)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

--[[
================================================================================
DGS4 BlurBox Element - dgsBlurBox
================================================================================

Applies a Gaussian blur effect to the background area behind the element.
Uses a multi-pass horizontal+vertical blur shader with render targets.
When shaders are unavailable, renders a semi-transparent frosted overlay.

Inheritance chain: dgsElement -> dgsElement2D -> dgsBlurBox
]]

local isElement = isElement
local destroyElement = destroyElement
local dxCreateShader = dxCreateShader
local dxSetShaderValue = dxSetShaderValue
local dxCreateRenderTarget = dxCreateRenderTarget
local dxSetRenderTarget = dxSetRenderTarget
local dxCreateScreenSource = dxCreateScreenSource
local dxUpdateScreenSource = dxUpdateScreenSource
local dxSetBlendMode = dxSetBlendMode
local dxGetBlendMode = dxGetBlendMode
local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxDrawRectangle = dxDrawRectangle
local dxSetTextureEdge = dxSetTextureEdge
local dxGetMaterialSize = dxGetMaterialSize

-- Global shared screen source for all BlurBox instances
local BlurBoxGlobalScreenSource = nil
local blurBoxFactor = 1 / 2

-- @dgsLazy loads only on the first call of dgsBlurBox
class "dgsBlurBox" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsBlurBox = function(self, parent, x, y, w, h, blurLevel)
        dgsElement2D.dgsElement2D(self, "dgs-blurbox")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- BlurBox-specific properties
        self.dt.blurLevel = math.clamp(tonumber(blurLevel) or 5, 0, 15)
        self.dt.blurIntensity = 1.0
        self.dt.quality = 1.0                        -- Sampling quality multiplier (0.5-2.0)
        self.dt.brightness = 1.0
        self.dt.sourceTexture = nil                  -- Custom source texture (nil = screen capture)
        self.dt.shaderH = nil                        -- Horizontal blur shader
        self.dt.shaderV = nil                        -- Vertical blur shader
        self.dt.bufferRTH = nil                      -- Horizontal pass render target
        self.dt.bufferRTV = nil                      -- Vertical pass render target
        self.dt.shaderAvailable = false              -- Whether shader rendering is available
        self.dt.shaderPath = "compat/plugin/shaders/blurBox.fx"

        -- Initialize local screen source reference
        self.dt.localScreenSource = nil

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        if isElement(self.dt.shaderH) then destroyElement(self.dt.shaderH) end
        if isElement(self.dt.shaderV) then destroyElement(self.dt.shaderV) end
        if isElement(self.dt.bufferRTH) then destroyElement(self.dt.bufferRTH) end
        if isElement(self.dt.bufferRTV) then destroyElement(self.dt.bufferRTV) end
        self.dt.shaderH = nil
        self.dt.shaderV = nil
        self.dt.bufferRTH = nil
        self.dt.bufferRTV = nil

        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Blur Level Management
================================================================================
]]
    setBlurLevel = function(self, level)
        level = math.clamp(level - level % 1, 0, 15)
        if self.dt.blurLevel ~= level then
            self.dt.blurLevel = level
            -- Invalidate shaders since level is a compile-time macro
            if isElement(self.dt.shaderH) then destroyElement(self.dt.shaderH) end
            if isElement(self.dt.shaderV) then destroyElement(self.dt.shaderV) end
            self.dt.shaderH = nil
            self.dt.shaderV = nil
            self.dt.shaderAvailable = false
            self:markDirty()
        end
    end,

    getBlurLevel = function(self)
        return self.dt.blurLevel
    end,

--[[
================================================================================
Blur Intensity Management
================================================================================
]]
    setBlurIntensity = function(self, intensity)
        self.dt.blurIntensity = math.max(0, tonumber(intensity) or 1.0)
        if isElement(self.dt.shaderH) then
            dxSetShaderValue(self.dt.shaderH, "intensity", self.dt.blurIntensity)
        end
        if isElement(self.dt.shaderV) then
            dxSetShaderValue(self.dt.shaderV, "intensity", self.dt.blurIntensity)
        end
        self:markDirty()
    end,

    getBlurIntensity = function(self)
        return self.dt.blurIntensity
    end,

--[[
================================================================================
Brightness Management
================================================================================
]]
    setBrightness = function(self, brightness)
        self.dt.brightness = math.max(0, tonumber(brightness) or 1.0)
        if isElement(self.dt.shaderH) then
            dxSetShaderValue(self.dt.shaderH, "brightness", self.dt.brightness)
        end
        if isElement(self.dt.shaderV) then
            dxSetShaderValue(self.dt.shaderV, "brightness", self.dt.brightness)
        end
        self:markDirty()
    end,

    getBrightness = function(self)
        return self.dt.brightness
    end,

--[[
================================================================================
Quality Management
================================================================================
]]
    setQuality = function(self, quality)
        self.dt.quality = math.clamp(tonumber(quality) or 1.0, 0.25, 2.0)
        -- Rebuild render targets at new quality resolution
        if isElement(self.dt.bufferRTH) then destroyElement(self.dt.bufferRTH) end
        if isElement(self.dt.bufferRTV) then destroyElement(self.dt.bufferRTV) end
        self.dt.bufferRTH = nil
        self.dt.bufferRTV = nil
        self:markDirty()
    end,

    getQuality = function(self)
        return self.dt.quality
    end,

--[[
================================================================================
Source Texture Management
================================================================================
]]
    setSourceTexture = function(self, texture)
        self.dt.sourceTexture = texture
        self:markDirty()
    end,

    getSourceTexture = function(self)
        return self.dt.sourceTexture
    end,

--[[
================================================================================
Internal: Ensure shaders and render targets are set up
================================================================================
]]
    _ensureBlurResources = function(self, w, h)
        if self.dt.shaderAvailable and isElement(self.dt.shaderH) then
            return true
        end

        local shaderFile = self.dt.shaderPath
        if not fileExists(shaderFile) then
            return false
        end

        -- Clean up old resources
        if isElement(self.dt.shaderH) then destroyElement(self.dt.shaderH) end
        if isElement(self.dt.shaderV) then destroyElement(self.dt.shaderV) end

        -- Create shaders with MACRO_Level for compile-time loop unrolling
        local shaderH = dxCreateShader(shaderFile,
            {MACRO_IsHorizontal = 1, MACRO_Level = self.dt.blurLevel})
        local shaderV = dxCreateShader(shaderFile,
            {MACRO_Level = self.dt.blurLevel})

        if not isElement(shaderH) or not isElement(shaderV) then
            if isElement(shaderH) then destroyElement(shaderH) end
            if isElement(shaderV) then destroyElement(shaderV) end
            return false
        end

        -- Set initial shader values
        dxSetShaderValue(shaderH, "intensity", self.dt.blurIntensity)
        dxSetShaderValue(shaderV, "intensity", self.dt.blurIntensity)
        dxSetShaderValue(shaderH, "brightness", self.dt.brightness)
        dxSetShaderValue(shaderV, "brightness", self.dt.brightness)

        self.dt.shaderH = shaderH
        self.dt.shaderV = shaderV

        -- Create render targets
        local resW = math.floor(w * self.dt.quality)
        local resH = math.floor(h * self.dt.quality)

        if isElement(self.dt.bufferRTH) then destroyElement(self.dt.bufferRTH) end
        if isElement(self.dt.bufferRTV) then destroyElement(self.dt.bufferRTV) end

        local bufferRTH = dxCreateRenderTarget(resW, resH, true)
        local bufferRTV = dxCreateRenderTarget(resW, resH, true)

        if isElement(bufferRTH) then
            dxSetTextureEdge(bufferRTH, "mirror")
            self.dt.bufferRTH = bufferRTH
        end
        if isElement(bufferRTV) then
            dxSetTextureEdge(bufferRTV, "mirror")
            self.dt.bufferRTV = bufferRTV
        end

        self.dt.shaderAvailable = true
        return true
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
    -- Full shader blur pipeline. Returns true on a successful draw, false when it needs the fallback.
    -- Note: Lua 5.1 has no goto, so a return value is used instead of a jump.
    _renderBlurPass = function(self, x, y, w, h, a, postGUI)
        if not self:_ensureBlurResources(w, h) then
            return false
        end

        local shaderH = self.dt.shaderH
        local shaderV = self.dt.shaderV
        local bufferRTH = self.dt.bufferRTH
        local bufferRTV = self.dt.bufferRTV

        if not (isElement(bufferRTH) and isElement(bufferRTV)) then
            return false
        end

        -- Get source (screen or texture)
        local renderSource = self.dt.sourceTexture
        local useScreenSource = not isElement(renderSource)
        if useScreenSource then
            local sW, sH = guiGetScreenSize()
            if not isElement(BlurBoxGlobalScreenSource) then
                BlurBoxGlobalScreenSource = dxCreateScreenSource(
                    math.floor(sW * blurBoxFactor),
                    math.floor(sH * blurBoxFactor)
                )
            end
            if not isElement(BlurBoxGlobalScreenSource) then
                return false
            end
            dxUpdateScreenSource(BlurBoxGlobalScreenSource, true)
            renderSource = BlurBoxGlobalScreenSource
        end

        local resW = math.floor(w * self.dt.quality)
        local resH = math.floor(h * self.dt.quality)
        local savedBlend = dxGetBlendMode()

        -- Pass 1: Horizontal blur
        dxSetShaderValue(shaderH, "screenSource", renderSource)
        dxSetBlendMode("add")
        dxSetRenderTarget(bufferRTH, true)

        if useScreenSource then
            -- Screen source: use section for correct mapping
            dxDrawImageSection(0, 0, resW, resH,
                x * blurBoxFactor, y * blurBoxFactor,
                w * blurBoxFactor, h * blurBoxFactor,
                shaderH, 0, 0, 0, tocolor(255, 255, 255, 255))
        else
            dxDrawImage(0, 0, resW, resH, shaderH, 0, 0, 0, tocolor(255, 255, 255, 255))
        end

        -- Pass 2: Vertical blur
        dxSetShaderValue(shaderV, "screenSource", bufferRTH)
        dxSetRenderTarget(bufferRTV, true)
        dxDrawImage(0, 0, resW, resH, shaderV, 0, 0, 0, tocolor(255, 255, 255, 255))

        dxSetRenderTarget()

        -- Final draw with compositing
        dxSetBlendMode("blend")
        dxDrawImage(x, y, w, h, bufferRTV, 0, 0, 0,
            tocolor(getR(self.dt.color), getG(self.dt.color), getB(self.dt.color), a), postGUI)
        dxSetBlendMode(savedBlend)

        return true
    end,

    -- Fallback: translucent frosted-glass overlay
    _renderFallback = function(self, x, y, w, h, a, postGUI)
        dxDrawRectangle(x, y, w, h,
            tocolor(getR(self.dt.color), getG(self.dt.color), getB(self.dt.color), math.min(a, 200)),
            postGUI)
    end,

    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        if w <= 0 or h <= 0 then return end

        local postGUI = self.dt.postGUI
        local a = math.floor(getA(self.dt.color) * self.dt.cache.alpha)

        -- Try the full shader pipeline and fall back on failure
        if not self:_renderBlurPass(x, y, w, h, a, postGUI) then
            self:_renderFallback(x, y, w, h, a, postGUI)
        end

    end,
}


-- Type marker: declares this component as a plugin (in the plugin/ directory), as opposed to core elements in core/.
-- Query at runtime with dgsIsPluginType(name) or instance:isPlugin().
dgsRegisterType("dgs-blurbox", { plugin = true })

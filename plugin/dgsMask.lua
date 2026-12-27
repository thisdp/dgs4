--[[
================================================================================
DGS4 Mask Element - dgsMask
================================================================================

Mask/clipping element that uses shaders and RenderTarget pipeline to clip
child element rendering based on a mask texture. Supports alpha, luminance,
and invert mask modes.

Inheritance chain: dgsElement -> dgsElement2D -> dgsMask
]]

-- Localize MTA functions
local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxSetRenderTarget = dxSetRenderTarget
local dxSetBlendMode = dxSetBlendMode
local dxGetBlendMode = dxGetBlendMode
local dxGetRenderTarget = dxGetRenderTarget
local dxCreateShader = dxCreateShader
local dxSetShaderValue = dxSetShaderValue
local dxCreateRenderTarget = dxCreateRenderTarget

-- @dgsLazy 首次调用 dgsMask 才加载
class "dgsMask" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsMask = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-mask")

        x = x or 0
        y = y or 0
        w = w or 200
        h = h or 200

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Mask-specific properties
        self.dt.maskTexture = nil           -- texture used as mask source
        self.dt.maskMode = "alpha"          -- "alpha", "luminance", "invert"
        self.dt.maskShader = nil            -- the shader used for masking

        -- Render pipeline
        self.dt.contentRT = nil             -- RenderTarget for child content
        self.dt.maskRT = nil               -- RenderTarget for mask
        self.dt.resultRT = nil             -- RenderTarget for final result
        self.dt.rtWidth = w
        self.dt.rtHeight = h

        -- Create shader and render targets
        self:initMaskPipeline()

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        -- Destroy shader
        if isElement(self.dt.maskShader) then
            destroyElement(self.dt.maskShader)
        end
        self.dt.maskShader = nil

        -- Destroy render targets
        if isElement(self.dt.contentRT) then
            destroyElement(self.dt.contentRT)
        end
        if isElement(self.dt.maskRT) then
            destroyElement(self.dt.maskRT)
        end
        if isElement(self.dt.resultRT) then
            destroyElement(self.dt.resultRT)
        end
        self.dt.contentRT = nil
        self.dt.maskRT = nil
        self.dt.resultRT = nil

        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Mask Pipeline Initialization
================================================================================
]]
    initMaskPipeline = function(self)
        local w = self.dt.rtWidth
        local h = self.dt.rtHeight

        -- Create RenderTargets
        self.dt.contentRT = dxCreateRenderTarget(w, h, true)
        self.dt.maskRT = dxCreateRenderTarget(w, h, true)
        self.dt.resultRT = dxCreateRenderTarget(w, h, true)

        -- Create mask shader
        self:createMaskShader()
    end,

    createMaskShader = function(self)
        -- Destroy existing shader
        if isElement(self.dt.maskShader) then
            destroyElement(self.dt.maskShader)
        end

        local mode = self.dt.maskMode
        local shaderCode

        if mode == "luminance" then
            -- Multiply by luminance of mask
            shaderCode = [[
                texture sourceTex;
                texture maskTex;

                float4 main(float2 texCoord : TEXCOORD0) : COLOR0 {
                    float4 src = tex2D(sourceTex, texCoord);
                    float4 mask = tex2D(maskTex, texCoord);
                    float lum = dot(mask.rgb, float3(0.299, 0.587, 0.114));
                    src.a *= lum;
                    return src;
                }
                technique main_tech {
                    pass P0 {
                        PixelShader = compile ps_2_0 main();
                    }
                }
            ]]
        elseif mode == "invert" then
            -- Invert mask alpha
            shaderCode = [[
                texture sourceTex;
                texture maskTex;

                float4 main(float2 texCoord : TEXCOORD0) : COLOR0 {
                    float4 src = tex2D(sourceTex, texCoord);
                    float4 mask = tex2D(maskTex, texCoord);
                    src.a *= (1.0 - mask.a);
                    return src;
                }
                technique main_tech {
                    pass P0 {
                        PixelShader = compile ps_2_0 main();
                    }
                }
            ]]
        else
            -- Default: alpha mask
            shaderCode = [[
                texture sourceTex;
                texture maskTex;

                float4 main(float2 texCoord : TEXCOORD0) : COLOR0 {
                    float4 src = tex2D(sourceTex, texCoord);
                    float4 mask = tex2D(maskTex, texCoord);
                    src.a *= mask.a;
                    return src;
                }
                technique main_tech {
                    pass P0 {
                        PixelShader = compile ps_2_0 main();
                    }
                }
            ]]
        end

        self.dt.maskShader = dxCreateShader(shaderCode)
        if not isElement(self.dt.maskShader) then return false end

        -- Set up shader values (will be updated before each render)
        dxSetShaderValue(self.dt.maskShader, "sourceTex", self.dt.contentRT or self.dt.maskRT)
        dxSetShaderValue(self.dt.maskShader, "maskTex", self.dt.maskTexture or self.dt.maskRT)

        return true
    end,

--[[
================================================================================
Mask Texture
================================================================================
]]
    setMaskTexture = function(self, texture)
        self.dt.maskTexture = texture
        if isElement(self.dt.maskShader) and isElement(texture) then
            dxSetShaderValue(self.dt.maskShader, "maskTex", texture)
        end
        self:markDirty()
        return true
    end,

    getMaskTexture = function(self)
        return self.dt.maskTexture
    end,

--[[
================================================================================
Mask Mode
================================================================================
]]
    setMaskMode = function(self, mode)
        local valid = {alpha = true, luminance = true, invert = true}
        if not valid[mode] then return false end
        self.dt.maskMode = mode
        self:createMaskShader()
        self:markDirty()
        return true
    end,

    getMaskMode = function(self)
        return self.dt.maskMode
    end,

--[[
================================================================================
Render Pipeline Execution
================================================================================
]]
    -- Render child content to contentRT
    renderChildrenToRT = function(self)
        local rt = self.dt.contentRT
        if not isElement(rt) then return end

        local oldTarget = dxGetRenderTarget()
        local oldBlend = dxGetBlendMode()

        dxSetBlendMode("overwrite")
        dxSetRenderTarget(rt, true)

        -- Clear with transparent
        dxDrawRectangle(0, 0, self.dt.rtWidth, self.dt.rtHeight, tocolor(0, 0, 0, 0), false)

        -- Render each child
        local children = self.children
        if children then
            for _, child in ipairs(children) do
                if child:isValid() and child.render then
                    child:render()
                end
            end
        end

        dxSetRenderTarget(oldTarget)
        if oldBlend then dxSetBlendMode(oldBlend) end
    end,

    -- Render mask to maskRT
    renderMaskToRT = function(self)
        local rt = self.dt.maskRT
        if not isElement(rt) then return end

        local maskTex = self.dt.maskTexture

        local oldTarget = dxGetRenderTarget()
        local oldBlend = dxGetBlendMode()

        dxSetBlendMode("overwrite")
        dxSetRenderTarget(rt, true)

        -- Clear
        dxDrawRectangle(0, 0, self.dt.rtWidth, self.dt.rtHeight, tocolor(0, 0, 0, 0), false)

        -- Draw mask texture
        if isElement(maskTex) then
            dxDrawImage(0, 0, self.dt.rtWidth, self.dt.rtHeight, maskTex, 0, 0, 0, tocolor(255, 255, 255, 255), false)
        else
            -- Default: white fill (full mask)
            dxDrawRectangle(0, 0, self.dt.rtWidth, self.dt.rtHeight, tocolor(255, 255, 255, 255), false)
        end

        dxSetRenderTarget(oldTarget)
        if oldBlend then dxSetBlendMode(oldBlend) end
    end,

    -- Apply mask shader to produce final result
    applyMaskShader = function(self)
        local shader = self.dt.maskShader
        local contentRT = self.dt.contentRT
        local maskRT = self.dt.maskRT
        local resultRT = self.dt.resultRT

        if not isElement(shader) or not isElement(contentRT) or not isElement(maskRT) or not isElement(resultRT) then
            return
        end

        local oldTarget = dxGetRenderTarget()
        local oldBlend = dxGetBlendMode()

        dxSetBlendMode("overwrite")
        dxSetRenderTarget(resultRT, true)

        -- Update shader textures
        dxSetShaderValue(shader, "sourceTex", contentRT)
        dxSetShaderValue(shader, "maskTex", self.dt.maskTexture or maskRT)

        -- Apply shader
        dxDrawImage(0, 0, self.dt.rtWidth, self.dt.rtHeight,
            shader, 0, 0, 0, tocolor(255, 255, 255, 255), false)

        dxSetRenderTarget(oldTarget)
        if oldBlend then dxSetBlendMode(oldBlend) end
    end,

--[[
================================================================================
Update
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        local cache = self.dt.cache
        local w = math.floor(cache.size.w)
        local h = math.floor(cache.size.h)

        if w <= 0 or h <= 0 then return end

        -- Recreate RTs if size changed
        if w ~= self.dt.rtWidth or h ~= self.dt.rtHeight then
            self.dt.rtWidth = w
            self.dt.rtHeight = h

            if isElement(self.dt.contentRT) then destroyElement(self.dt.contentRT) end
            if isElement(self.dt.maskRT) then destroyElement(self.dt.maskRT) end
            if isElement(self.dt.resultRT) then destroyElement(self.dt.resultRT) end

            self.dt.contentRT = dxCreateRenderTarget(w, h, true)
            self.dt.maskRT = dxCreateRenderTarget(w, h, true)
            self.dt.resultRT = dxCreateRenderTarget(w, h, true)
        end

        -- Execute render pipeline
        self:renderChildrenToRT()
        self:renderMaskToRT()
        self:applyMaskShader()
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

        if not (x and y and w and h) then return end

        local resultRT = self.dt.resultRT
        if not isElement(resultRT) then return end

        -- Compute tint color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- Draw the masked result
        dxDrawImage(x, y, w, h,
            resultRT, 0, 0, 0, color, self.dt.postGUI)

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-mask", { plugin = true })

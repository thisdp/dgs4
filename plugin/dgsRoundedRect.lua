--[[
================================================================================
DGS4 Rounded Rectangle Element - dgsRoundedRect
================================================================================

Uses shader to render once to a cached RenderTarget, then draws the RT as a
plain texture on subsequent frames — zero per-frame shader computation.

Only re-renders the RT when properties actually change (size, radius, color,
border). The shader uses region-decomposed rendering to minimize sqrt() calls.

Inheritance chain: dgsElement -> dgsElement2D -> dgsRoundedRect
]]

local math_clamp = math.clamp
local math_floor = math.floor
local math_max = math.max
local dxDrawRectangle = dxDrawRectangle
local dxDrawImage = dxDrawImage
local dxCreateShader = dxCreateShader
local dxSetShaderValue = dxSetShaderValue
local dxCreateRenderTarget = dxCreateRenderTarget
local dxSetRenderTarget = dxSetRenderTarget
local dxGetMaterialSize = dxGetMaterialSize
local isElement = isElement
local destroyElement = destroyElement

--[[
Optimized rounded-rectangle pixel shader.

Algorithm: Region-decomposed rendering. The rounded rectangle is split into
3 logical zones per pixel quadrant, avoiding sqrt() for ~95% of pixels:

  Zone A — Deep interior:  toInner >= soft on both axes → opaque, EARLY RETURN
  Zone B — Edge strip:     one axis inside inner rect → linear AA, NO sqrt
  Zone C — Corner curve:   both axes outside inner rect → sqrt() needed

Additionally uses branchless corner-radius selection (lerp + step) so each
of the 4 corners can have an independent radius — exactly like CSS border-radius.

Shader inputs (set once via dxSetShaderValue):
  fillColor   (c0) : float4 {r, g, b, a} normalized 0..1
  cornerRadii (c2) : float4 {tl, tr, br, bl} in pixels
  rectHalf    (c3) : float2 {w/2, h/2} in pixels
]]
local SHADER_SOURCE = [[
float4 fillColor : register(c0);
float4 cornerRadii : register(c2);
float2 rectHalf : register(c3);

float4 main(float2 tex : TEXCOORD0) : COLOR0 {
    float2 p = (tex - 0.5) * rectHalf * 2.0;

    // --- Branchless corner-radius selection per quadrant ---
    float qx = step(0.0, p.x);  // 1=right, 0=left
    float qy = step(0.0, p.y);  // 1=top, 0=bottom

    // cornerRadii layout: {TL, TR, BR, BL}
    float rLeft  = lerp(cornerRadii.w, cornerRadii.x, qy);  // BL : TL
    float rRight = lerp(cornerRadii.z, cornerRadii.y, qy);  // BR : TR
    float r      = lerp(rLeft, rRight, qx);
    r = clamp(r, 0.0, min(rectHalf.x, rectHalf.y));

    float2 innerHalf = rectHalf - r;
    float2 ap = abs(p);
    float2 toInner = innerHalf - ap;   // >0 = inside inner rect

    float soft = 1.5;  // AA width in pixels

    // ---- Zone A: deep interior (~85% pixels) ----
    if (toInner.x >= soft && toInner.y >= soft) {
        return fillColor;
    }

    // ---- Zone B: edge strips (~10% pixels, NO sqrt) ----
    // Horizontal edge (near top/bottom, x safely inside)
    if (toInner.x >= 0.0) {
        float alpha = saturate((toInner.y + soft) / soft);
        float4 result = fillColor * alpha;
        result.rgb *= result.a;
        return result;
    }
    // Vertical edge (near left/right, y safely inside)
    if (toInner.y >= 0.0) {
        float alpha = saturate((toInner.x + soft) / soft);
        float4 result = fillColor * alpha;
        result.rgb *= result.a;
        return result;
    }

    // ---- Zone C: corner curve (~5% pixels, ONE sqrt) ----
    float2 cornerVec = max(-toInner, 0.0);
    float cornerDist = length(cornerVec);
    float alpha = 1.0 - saturate((cornerDist - r) / soft + 0.5);

    float4 result = fillColor * alpha;
    result.rgb *= result.a;
    return result;
}

technique RoundedRect {
    pass P0 {
        SeparateAlphaBlendEnable = true;
        SrcBlendAlpha = One;
        DestBlendAlpha = InvSrcAlpha;
        PixelShader = compile ps_2_a main();
    }
}
]]

-- @dgsLazy loads only on the first call of dgsRoundedRect
class "dgsRoundedRect" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsRoundedRect = function(self, parent, x, y, w, h, color, cornerRadius)
        dgsElement2D.dgsElement2D(self, "dgs-roundedrect")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Each corner: {radius, relative}
        -- relative=true means radius is a fraction of min(w,h)/2 (like CSS %)
        self.dt.cornerRadius = {{0, false}, {0, false}, {0, false}, {0, false}}
        self.dt.borderColor = tocolor(0, 0, 0, 255)
        self.dt.borderWidth = 0

        -- RT cache: shader → RT once, then dxDrawImage(RT) every frame
        self.dt._shader = nil
        self.dt._rt = nil
        self.dt._borderRT = nil
        self.dt._rtCacheKey = nil

        if color then
            self:setColor(color)
        end

        if cornerRadius then
            self:setCornerRadius(cornerRadius)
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
        if isElement(self.dt._shader) then destroyElement(self.dt._shader) end
        if isElement(self.dt._rt) then destroyElement(self.dt._rt) end
        if isElement(self.dt._borderRT) then destroyElement(self.dt._borderRT) end
        self.dt._shader = nil
        self.dt._rt = nil
        self.dt._borderRT = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Corner Radius Management

Like CSS border-radius, each of the 4 corners can have an independent radius.

radius can be:
  - number:             applied to all 4 corners uniformly
  - {tl, tr, br, bl}:   table of 4 values, each either {radius, relative} or number

Examples:
  rr:setCornerRadius(10)                     -- all 4 corners = 10px
  rr:setCornerRadius({10, 0, 10, 0})         -- TL=10, TR=0, BR=10, BL=0 (top-only rounding)
  rr:setCornerRadius(0.3, true)              -- all 4 corners = 30% relative
  rr:setCornerRadius({{10,false}, {5,true}, {0,false}, {8,false}})  -- mixed
================================================================================
]]
    setCornerRadius = function(self, radius, relative)
        if type(radius) == "number" then
            relative = relative ~= false
            for i = 1, 4 do
                self.dt.cornerRadius[i] = {radius, relative}
            end
        elseif type(radius) == "table" then
            for i = 1, 4 do
                local r = radius[i]
                if type(r) == "table" then
                    self.dt.cornerRadius[i] = {
                        tonumber(r[1]) or 0,
                        r[2] ~= false
                    }
                elseif type(r) == "number" then
                    self.dt.cornerRadius[i] = {r, relative ~= false}
                end
            end
        end
        self.dt._rtCacheKey = nil
        self:markDirty()
        return true
    end,

    getCornerRadius = function(self)
        local cr = {}
        for i = 1, 4 do
            cr[i] = {self.dt.cornerRadius[i][1], self.dt.cornerRadius[i][2]}
        end
        return cr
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
        self.dt._rtCacheKey = nil
        self:markDirty()
    end,

    getBorderColor = function(self)
        return self.dt.borderColor
    end,

    setBorderWidth = function(self, width)
        self.dt.borderWidth = math.max(0, tonumber(width) or 0)
        self.dt._rtCacheKey = nil
        self:markDirty()
    end,

    getBorderWidth = function(self)
        return self.dt.borderWidth
    end,

--[[
================================================================================
Override setColor / setSize — invalidate RT cache on change
================================================================================
]]
    setColor = function(self, r, g, b, a)
        dgsElement2D.setColor(self, r, g, b, a)
        self.dt._rtCacheKey = nil
    end,

    setSize = function(self, w, h, relative)
        dgsElement2D.setSize(self, w, h, relative)
        self.dt._rtCacheKey = nil
    end,

--[[
================================================================================
Cache key: hashes all visual properties into a string.
If key unchanged → RT still valid → skip shader entirely.
================================================================================
]]
    _buildCacheKey = function(self)
        local cr = self.dt.cornerRadius
        local c = self.dt.color
        local bc = self.dt.borderColor
        -- %s: corner radius can be a fraction like 0.2 and colors can exceed a 32-bit signed integer; %d would lose both
        return ("%s_%d_%s_%d_%s_%d_%s_%d_%s_%s_%s"):format(
            cr[1][1], cr[1][2] and 1 or 0,
            cr[2][1], cr[2][2] and 1 or 0,
            cr[3][1], cr[3][2] and 1 or 0,
            cr[4][1], cr[4][2] and 1 or 0,
            c, bc, self.dt.borderWidth
        )
    end,

--[[
================================================================================
Ensure RT is up-to-date.

This is the core performance optimization:
  - Cache hit  → return cached RT (zero GPU work)
  - Cache miss → run shader ONCE → store RT → return

Shader runs exclusively on property change, never per-frame.
================================================================================
]]
    _ensureRT = function(self, w, h)
        if w <= 0 or h <= 0 then return nil end

        local key = self:_buildCacheKey()
        if key == self.dt._rtCacheKey and isElement(self.dt._rt) then
            local rw, rh = dxGetMaterialSize(self.dt._rt)
            if rw and math_floor(rw) == math_floor(w) and math_floor(rh) == math_floor(h) then
                return self.dt._rt  -- Cache hit — zero work
            end
        end

        -- ================================================================
        -- Cache miss — run shader (one time only, until next property change)
        -- ================================================================

        -- Create shader lazily (once per element lifetime)
        if not isElement(self.dt._shader) then
            local shader = dxCreateShader(SHADER_SOURCE, 0, 0, false, "all")
            if not isElement(shader) then return nil end
            self.dt._shader = shader
        end

        -- Create or resize fill RT
        local rt = self.dt._rt
        if isElement(rt) then
            local rw, rh = dxGetMaterialSize(rt)
            if not rw or math_floor(rw) ~= math_floor(w) or math_floor(rh) ~= math_floor(h) then
                destroyElement(rt)
                rt = dxCreateRenderTarget(w, h, true)
                self.dt._rt = rt
            end
        else
            rt = dxCreateRenderTarget(w, h, true)
            self.dt._rt = rt
        end
        if not isElement(rt) then return nil end

        -- Compute absolute corner radii in pixels
        local cr = self.dt.cornerRadius
        local absRadii = {}
        local refSize = math.min(w, h)
        for i = 1, 4 do
            local rad = cr[i]
            if rad[2] then
                absRadii[i] = rad[1] * refSize / 2
            else
                absRadii[i] = rad[1]
            end
            absRadii[i] = math.min(absRadii[i], w / 2, h / 2)
        end

        -- Set shader constants and render fill → RT
        local shader = self.dt._shader
        local r, g, b, a = getR(self.dt.color), getG(self.dt.color), getB(self.dt.color), getA(self.dt.color)
        dxSetShaderValue(shader, "fillColor", {r/255, g/255, b/255, a/255})
        dxSetShaderValue(shader, "cornerRadii", absRadii)
        dxSetShaderValue(shader, "rectHalf", {w/2, h/2})

        dxSetRenderTarget(rt, true)
        dxDrawImage(0, 0, w, h, shader, 0, 0, 0, tocolor(255, 255, 255, 255), true)
        dxSetRenderTarget()

        -- Border: separate RT, same shader with expanded dimensions (cached too)
        if self.dt.borderWidth > 0 then
            local bw = self.dt.borderWidth
            local brtW, brtH = w + bw * 2, h + bw * 2
            if not isElement(self.dt._borderRT) then
                self.dt._borderRT = dxCreateRenderTarget(brtW, brtH, true)
            else
                local rw, rh = dxGetMaterialSize(self.dt._borderRT)
                if not rw or math_floor(rw) ~= math_floor(brtW) or math_floor(rh) ~= math_floor(brtH) then
                    destroyElement(self.dt._borderRT)
                    self.dt._borderRT = dxCreateRenderTarget(brtW, brtH, true)
                end
            end
            local borderRadii = {}
            for i = 1, 4 do
                borderRadii[i] = math.min(absRadii[i] + bw, brtW / 2, brtH / 2)
            end
            local br, bg, bb, ba = getR(self.dt.borderColor), getG(self.dt.borderColor),
                                     getB(self.dt.borderColor), getA(self.dt.borderColor)
            dxSetShaderValue(shader, "fillColor", {br/255, bg/255, bb/255, ba/255})
            dxSetShaderValue(shader, "cornerRadii", borderRadii)
            dxSetShaderValue(shader, "rectHalf", {brtW/2, brtH/2})
            dxSetRenderTarget(self.dt._borderRT, true)
            dxDrawImage(0, 0, brtW, brtH, shader, 0, 0, 0, tocolor(255, 255, 255, 255), true)
            dxSetRenderTarget()
            -- Restore fill values
            dxSetShaderValue(shader, "fillColor", {r/255, g/255, b/255, a/255})
            dxSetShaderValue(shader, "cornerRadii", absRadii)
            dxSetShaderValue(shader, "rectHalf", {w/2, h/2})
        end

        self.dt._rtCacheKey = key
        return rt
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
Render — zero per-frame shader cost (just blits cached RT textures)
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h
        if w <= 0 or h <= 0 then return end

        local rt = self:_ensureRT(w, h)
        if rt then
            local a = math_floor(getA(self.dt.color) * self.dt.cache.alpha)

            -- Border layer (behind fill)
            if self.dt.borderWidth > 0 and isElement(self.dt._borderRT) then
                local bw = self.dt.borderWidth
                local ba = math_floor(getA(self.dt.borderColor) * self.dt.cache.alpha)
                dxDrawImage(x - bw, y - bw, w + bw * 2, h + bw * 2,
                    self.dt._borderRT, 0, 0, 0, tocolor(255, 255, 255, ba), self.dt.postGUI)
            end

            -- Fill layer (cached RT, plain texture blit — no shader)
            dxDrawImage(x, y, w, h, rt, 0, 0, 0, tocolor(255, 255, 255, a), self.dt.postGUI)
        else
            -- Fallback: plain rectangle (shader not available)
            local r, g, b = getR(self.dt.color), getG(self.dt.color), getB(self.dt.color)
            local a = math_floor(getA(self.dt.color) * self.dt.cache.alpha)
            dxDrawRectangle(x, y, w, h, tocolor(r, g, b, a), self.dt.postGUI)
        end

    end,
}


-- Type marker: declares this component as a plugin (in the plugin/ directory), as opposed to core elements in core/.
-- Query at runtime with dgsIsPluginType(name) or instance:isPlugin().
dgsRegisterType("dgs-roundedrect", { plugin = true })

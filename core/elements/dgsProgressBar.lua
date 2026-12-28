--[[
================================================================================
DGS4 progress bar
================================================================================

progress is always 0~100; map decides the external number.
  style            "normal-horizontal" left to right, "normal-vertical" bottom to top,
                   "ring-round" rounded-cap ring, "ring-plain" flat-cap ring
  indicatorImage / indicatorColor   when two values are given, the second draws the unfilled part
  indicatorMode    when true the image is cut by progress and not squashed
Ring parameters: radius, thickness, rotation start angle, isClockwise; bg… belongs to the background ring.
]]

local RING_COMMON = [[
#define PI2 6.283185307179586
float borderSoft = 0.02;
float radius = 0.2;
float thickness = 0.02;
float4 indicatorColor = float4(1,1,1,1);
float4 blend(float4 c1, float4 c2) {
    float alp = c1.a + c2.a - c1.a * c2.a;
    return float4((c1.rgb * c1.a * (1.0 - c2.a) + c2.rgb * c2.a) / max(alp, 0.0001), alp);
}
]]
local RING_TECHNIQUE = [[
technique ring { pass p0 {
    SeparateAlphaBlendEnable = true; SrcBlendAlpha = One; DestBlendAlpha = InvSrcAlpha;
    PixelShader = compile ps_2_a main();
} }
]]

-- A segment from progress.x to progress.y on the ring. Rounded caps add half a circle at each end; flat caps anti-alias by distance from the tangent.
local RING = RING_COMMON .. [[
float2 progress = float2(0,0.1);
bool roundCap = true;
float4 main(float2 tex : TEXCOORD0) : COLOR0 {
    float2 p = tex - 0.5;
    float2 dxy = float2(length(ddx(tex)), length(ddy(tex)));
    float soft = borderSoft * sqrt(dxy.x * dxy.y) * 100;
    float ring = saturate(1 - (abs(length(p) - radius) - thickness + soft) / soft);
    float angle = atan2(p.y, -p.x) + 0.5 * PI2;
    float2 ends = progress * PI2;
    float inside = angle > ends.x && angle < ends.y ? 1 : 0;
    float2 e1 = float2(cos(ends.x), -sin(ends.x));
    float2 e2 = float2(cos(ends.y), -sin(ends.y));
    float edge;
    if (roundCap) {
        edge = max(saturate(1 - (distance(e1 * radius, p) - thickness + soft) / soft),
                   saturate(1 - (distance(e2 * radius, p) - thickness + soft) / soft));
    } else {
        float d1 = dot(p, e1) > 0 ? abs(dot(p, float2(e1.y, -e1.x))) : 1;
        float d2 = dot(p, e2) > 0 ? abs(dot(p, float2(e2.y, -e2.x))) : 1;
        edge = saturate(1 - min(d1, d2) / soft) * ring;
    }
    float4 color = indicatorColor;
    color.a *= max(inside * ring, edge) * (progress.y > progress.x ? 1 : 0);
    return color;
}
]] .. RING_TECHNIQUE

class "dgsProgressBar" { extends = { dgsElement2D },
    dgsProgressBar = function(self, parent, x, y, w, h, progress)
        dgsElement2D.dgsElement2D(self, "dgs-progressbar")
        local style, owner = self:useStyle("progressbar")
        local dt = self.dt
        dt.bgColor, dt.indicatorColor = style.bgColor, style.indicatorColor
        dt.bgImage = dgsCreateTextureFromStyle(nil, owner, style.bgImage)
        dt.indicatorImage = dgsCreateTextureFromStyle(nil, owner, style.indicatorImage)
        dt.padding = style.padding or { 2, 2 }
        dt.style, dt.indicatorMode = "normal-horizontal", false
        dt.map = { 0, 100 }
        dt.progress = math.clamp(progress or 0, 0, 100)
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 200, h or 20)
        self:setParent(parent)
        return self
    end,

    destroy = function(self)
        self:freeShaders()
        return dgsElement2D.destroy(self)
    end,

    freeShaders = function(self)
        local dt = self.dt
        if isElement(dt.ring) then destroyElement(dt.ring) end
        if isElement(dt.ringBg) then destroyElement(dt.ringBg) end
        dt.ring, dt.ringBg = nil, nil
    end,

    -- Set the position 0~100 directly
    _setRaw = function(self, progress)
        progress = math.clamp(progress, 0, 100)
        local old = self.dt.progress
        if old == progress then return true end
        self.dt.progress = progress
        self:markPaint()
        dgsTriggerEvent("onDgsProgressBarChange", self, progress, old)
        return true
    end,
    setProgress = function(self, progress, isAbsolute)
        if not isAbsolute then
            local map = self.dt.map
            progress = (progress - map[1]) / (map[2] - map[1]) * 100
        end
        return self:_setRaw(progress)
    end,
    getProgress = function(self, isAbsolute)
        local map, progress = self.dt.map, self.dt.progress
        return isAbsolute and progress or progress / 100 * (map[2] - map[1]) + map[1]
    end,

    setStyle = function(self, style, settings)
        if style ~= "normal-horizontal" and style ~= "normal-vertical" and style ~= "ring-round" and style ~= "ring-plain" then return false end
        local dt = self.dt
        dt.style = style
        if style:sub(1, 4) == "ring" then
            dt.isClockwise, dt.antiAliased, dt.ringRotation = false, 0.005, 0
            dt.radius, dt.thickness = 0.2, 0.02
            dt.bgRotation, dt.bgRadius, dt.bgThickness, dt.bgProgress = nil, nil, nil, nil
        else
            self:freeShaders()
        end
        for key, value in pairs(settings or {}) do dt[key == "rotation" and "ringRotation" or key] = value end
        self:markPaint()
        return true
    end,
    getStyle = function(self) return self.dt.style end,

    renderRing = function(self, x, y, w, h, progress, alpha)
        local dt = self.dt
        if not isElement(dt.ring) then
            dt.ring, dt.ringBg = dxCreateShader(RING), dxCreateShader(RING)
            if not dt.ring then return end
        end
        local function ring(shader, amount, color, radius, thickness, rotation)
            if amount <= 0 then return end
            local from, to = 0, amount
            if dt.isClockwise then from, to = 1 - amount, 1 end
            dxSetShaderValue(shader, "progress", from, to)
            dxSetShaderValue(shader, "roundCap", dt.style == "ring-round" and amount < 1)
            dxSetShaderValue(shader, "radius", radius)
            dxSetShaderValue(shader, "thickness", thickness)
            color = applyColorAlpha(color, alpha)
            dxSetShaderValue(shader, "indicatorColor", getR(color) / 255, getG(color) / 255, getB(color) / 255, getA(color) / 255)
            dxDrawImage(x, y, w, h, shader, rotation, 0, 0, 0xFFFFFFFF, dt.postGUI)
        end
        local front = type(dt.indicatorColor) == "table" and dt.indicatorColor[1] or dt.indicatorColor
        ring(dt.ringBg, dt.bgProgress or 1, dt.bgColor, dt.bgRadius or dt.radius, dt.bgThickness or dt.thickness, dt.bgRotation or dt.ringRotation)
        ring(dt.ring, progress, front, dt.radius, dt.thickness, dt.ringRotation)
    end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h, alpha, postGUI = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha, dt.postGUI
        local progress = dt.progress / 100
        if dt.progressReverse then progress = 1 - progress end      -- Like DGS3, reverses the fill ratio
        if dt.style:sub(1, 4) == "ring" then return self:renderRing(x, y, w, h, progress, alpha) end

        if dt.bgColor then dgsDrawFill(dt.bgImage, x, y, w, h, applyColorAlpha(dt.bgColor, alpha), postGUI) end
        local padding = dt.padding
        x, y, w, h = x + padding[1], y + padding[2], w - padding[1] * 2, h - padding[2] * 2
        local images, colors = dt.indicatorImage, dt.indicatorColor
        local image1, image2, color1, color2 = images, images, colors, nil
        if type(images) == "table" and not images.dt then image1, image2 = images[1], images[2] end
        if type(colors) == "table" then color1, color2 = colors[1], colors[2] end

        -- from ~ to is the fraction of the whole bar for this segment (vertical counts from bottom to top)
        local function part(image, color, from, to)
            if not color or to <= from then return end
            color = applyColorAlpha(color, alpha)
            local px, py, pw, ph = x + w * from, y, w * (to - from), h
            local u, v, us, vs = from, 0, to - from, 1
            if dt.style == "normal-vertical" then
                px, py, pw, ph = x, y + h * (1 - to), w, h * (to - from)
                u, v, us, vs = 0, 1 - to, 1, to - from
            end
            if dt.indicatorMode and isElement(image) then
                local mw, mh = w, h
                if getElementType(image) ~= "shader" then mw, mh = dxGetMaterialSize(image) end
                dgsDrawImageSection(px, py, pw, ph, u * mw, v * mh, us * mw, vs * mh, image, 0, 0, 0, color, postGUI)
            else
                dgsDrawFill(image, px, py, pw, ph, color, postGUI)
            end
        end
        part(image1, color1, 0, progress)
        part(image2, color2, progress, 1)
    end,
}
dgsPlainMethods(dgsProgressBar, "paint", "indicatorMode", "indicatorColor", "indicatorImage")
dgsProgressBar.setMode, dgsProgressBar.getMode = dgsProgressBar.setIndicatorMode, dgsProgressBar.getIndicatorMode
dgsProgressBar.setBackgroundColor = function(self, color) return dgsSetProperty(self, "bgColor", color) end
dgsProgressBar.getBackgroundColor = function(self) return self.dt.bgColor end
dgsProgressBar.setBackgroundImage = function(self, image) return dgsSetProperty(self, "bgImage", image) end
dgsProgressBar.getBackgroundImage = function(self) return self.dt.bgImage end
dgsProgressBar.setPadding = function(self, x, y) return dgsSetProperty(self, "padding", { x, y or x }) end
dgsProgressBar.getPadding = function(self) return self.dt.padding[1], self.dt.padding[2] end

dgsRegisterProperties("dgs-progressbar", dgsMergeProperties(
    dgsPlainProperties("paint", "bgColor", "bgImage", "indicatorColor", "indicatorImage", "indicatorMode", "padding", "map",
        "progressReverse", "isClockwise", "radius", "thickness", "antiAliased", "bgRotation", "bgRadius", "bgThickness", "bgProgress"), {
        progress = { type = "number", onSet = function(instance, value) instance:_setRaw(value) end,
            onGet = function(instance) return instance.dt.progress end, dirty = false },
        style = { onSet = function(instance, value) instance:setStyle(value) end,
            onGet = function(instance) return instance.dt.style end, dirty = false },
        -- Start angle of the ring (for a normal progress bar it is the whole element's rotation)
        rotation = { type = "number", onSet = function(instance, value)
            instance.dt.ringRotation = value
            instance:markPaint()
        end, onGet = function(instance) return instance.dt.ringRotation or 0 end, dirty = false },
    }))

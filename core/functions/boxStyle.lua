--[[
================================================================================
Boxes the CSS way: rounded corners, borders and gradients
================================================================================

Properties, for every 2D element:
  borderRadius     8, "8px 16px", { topLeft, topRight, bottomRight, bottomLeft } or "50%" (of the shorter side)
  borderWidth      pixels
  borderColor      any color
  border           "1px solid #73E2C9" sets width and color, "none" removes both
  backgroundColor  the color property the control already has (bgColor, color ...);
                   controls without one, such as labels, get a box behind them
  backgroundImage  "linear-gradient(90deg, #73E2C9, gold 80%)", an image or a path

While such an element is painted, dgsDrawFill offers every rectangle to fill() first. A rectangle that
reaches into a corner of the element is cut to the outline by a shader, so window titles, list headers
and buttons need no code for it. The border is drawn over the content and takes no space.

The settings are in dt.box, which only exists for elements that use them.
]]

dgsBoxStyle = {}
local boxStyle = dgsBoxStyle
local min, max, abs, floor, sin, cos, rad = math.min, math.max, math.abs, math.floor, math.sin, math.cos, math.rad
local MAX_STOPS = 8

-- ==================== Shader ====================

--[[
One pixel shader in four variants. d is the distance to the outline: negative inside, positive outside.
  FILL       one color          IMAGE   a texture
  GRADIENT   up to 8 stops      RING    the border
]]
local SOURCE = [[
float2 size;            // of the rectangle being filled
float2 offset;          // from the center of the element to the center of the rectangle
float2 outline;         // size of the element
float4 radii;
float width;
texture image;
sampler2D pixels = sampler_state { Texture = <image>; MinFilter = Linear; MagFilter = Linear; AddressU = Clamp; AddressV = Clamp; };
float2 direction;
float4 at1, at2;
float4 c1, c2, c3, c4, c5, c6, c7, c8;

float4 mix(float4 color, float4 next, float t, float from, float to) {
    return lerp(color, next, saturate((t - from) / max(to - from, 0.0001)));
}

float4 main(float2 uv : TEXCOORD0, float4 color : COLOR0) : COLOR0 {
    float2 p = (uv - 0.5) * size;
    float2 o = p + offset;
    float2 side = step(0, o);
    float r = lerp(lerp(radii.x, radii.y, side.x), lerp(radii.w, radii.z, side.x), side.y);
    float2 q = abs(o) - outline * 0.5 + r;
    float d = min(max(q.x, q.y), 0) + length(max(q, 0)) - r;
#ifdef IMAGE
    color *= tex2D(pixels, uv);
#endif
#ifdef GRADIENT
    float t = dot(p, direction) + 0.5;
    float4 g = mix(c1, c2, t, at1.x, at1.y);
    g = mix(g, c3, t, at1.y, at1.z);
    g = mix(g, c4, t, at1.z, at1.w);
    g = mix(g, c5, t, at1.w, at2.x);
    g = mix(g, c6, t, at2.x, at2.y);
    g = mix(g, c7, t, at2.y, at2.z);
    g = mix(g, c8, t, at2.z, at2.w);
    color *= g;
#endif
#ifdef RING
    color.a *= saturate(d + width + 0.5);
#endif
    color.a *= saturate(0.5 - d);
    return color;
}

technique Box { pass P0 { PixelShader = compile ps_2_a main(); } }
]]

--[[
Elements whose rectangles are alike share a shader: a list of 100 equal buttons needs one, not 100.
An entry nobody else uses is given its new values instead of being replaced, so an element that is
being resized keeps its shader.
]]
local shared = {}               -- key -> { key, kind, shader, users }

local function drop(entry)
    entry.users = entry.users - 1
    if entry.users > 0 then return end
    if entry.key then shared[entry.key] = nil end
    if isElement(entry.shader) then destroyElement(entry.shader) end
end

-- The shader for the next rectangle of this element, and whether its values have to be set.
-- key: everything the values depend on; nil when the shader cannot be shared.
local function nextShader(box, kind, key)
    local entries = box.shaders
    if not entries then entries = {}; box.shaders = entries end
    local slot = box.used + 1
    box.used = slot
    local entry = entries[slot]
    if entry and key and entry.key == key then return entry.shader, false end
    local other = key and shared[key]
    if other then
        other.users = other.users + 1
        if entry then drop(entry) end
        entries[slot] = other
        return other.shader, false
    end
    if entry and (entry.users > 1 or entry.kind ~= kind) then drop(entry); entry = nil end
    if not entry then
        local shader = dxCreateShader("#define " .. kind .. "\n" .. SOURCE)
        entries[slot] = false
        if not shader then return end
        entry = { kind = kind, shader = shader, users = 1 }
        entries[slot] = entry
    elseif entry.key then
        shared[entry.key] = nil
    end
    entry.key = key
    if key then shared[key] = entry end
    return entry.shader, true
end

function boxStyle.release(box, element)
    if element then
        if isElement(element.dt.backgroundTexture) then destroyElement(element.dt.backgroundTexture) end
        if element.partBox then boxStyle.release(element.partBox) end
    end
    for _, entry in pairs(box.shaders or {}) do
        if entry then drop(entry) end
    end
    box.shaders = nil
end

-- ==================== Reading values ====================

local function readLength(token)
    if type(token) == "number" then return { token } end
    local number, unit = tostring(token):match("^%s*(%-?[%d%.]+)(%%?)")
    number = tonumber(number)
    if not number then return end
    return { number, unit == "%" }
end

-- border-radius: 1 to 4 values, in the order CSS uses
local function readRadii(value)
    local list = {}
    if type(value) == "table" then
        for i = 1, 4 do list[i] = value[i] end
    elseif type(value) == "string" then
        for token in value:gmatch("%S+") do list[#list + 1] = token end
    else
        list[1] = value
    end
    if #list == 0 then return end
    list[2] = list[2] or list[1]
    list[3] = list[3] or list[1]
    list[4] = list[4] or list[2]
    local out, any = {}, false
    for i = 1, 4 do
        out[i] = readLength(list[i])
        if not out[i] then return end
        if out[i][1] > 0 then any = true end
    end
    return any and out or false
end

local SIDES = { top = { 0, -1 }, bottom = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- linear-gradient(angle or "to side", color [position], ...)
function boxStyle.readGradient(text)
    local body = text:match("^%s*linear%-gradient%s*%((.*)%)%s*$")
    if not body then return end
    local parts = dgsCSSSplitTopLevel(body, ",")
    local gradient = { x = 0, y = 1, stops = {}, text = text }
    local first = parts[1]:lower()
    local angle, unit = first:match("^%s*(%-?[%d%.]+)(%a+)%s*$")
    if angle then
        angle = tonumber(angle)
        angle = unit == "rad" and angle or unit == "turn" and angle * math.pi * 2 or rad(angle)
        gradient.x, gradient.y = sin(angle), -cos(angle)
        table.remove(parts, 1)
    elseif first:find("^%s*to%s") then
        gradient.x, gradient.y = 0, 0
        for side in first:gsub("^%s*to%s", ""):gmatch("%a+") do
            if not SIDES[side] then return end
            gradient.x, gradient.y = gradient.x + SIDES[side][1], gradient.y + SIDES[side][2]
        end
        gradient.corner = gradient.x ~= 0 and gradient.y ~= 0
        table.remove(parts, 1)
    end
    local stops = gradient.stops
    for _, part in ipairs(parts) do
        local color, position = part:match("^%s*(.-)%s+(%-?[%d%.]+%%?p?x?)%s*$")
        color = dgsReadColor(color or part:match("^%s*(.-)%s*$"))
        if not color then return end
        stops[#stops + 1] = { color = color, at = position and readLength(position) }
    end
    if #stops < 2 then return end
    if #stops > MAX_STOPS then
        outputDebugString("[DGS] linear-gradient: only the first " .. MAX_STOPS .. " colors are used", 2)
    end
    return gradient
end

local function floats(color) return getR(color) / 255, getG(color) / 255, getB(color) / 255, getA(color) / 255 end

-- Direction and stop positions depend on the size of the filled rectangle
local function setGradient(shader, gradient, w, h)
    local dx, dy = gradient.x, gradient.y
    if gradient.corner then             -- the middle color runs through the other two corners
        dx, dy = dx * h, dy * w
        local length = (dx * dx + dy * dy) ^ 0.5
        dx, dy = dx / length, dy / length
    end
    local length = abs(dx) * w + abs(dy) * h
    dxSetShaderValue(shader, "direction", dx / length, dy / length)

    local stops, count = gradient.stops, min(#gradient.stops, MAX_STOPS)
    local at = {}
    for i = 1, count do
        local position = stops[i].at
        at[i] = position and (position[2] and position[1] / 100 or not position[2] and position[1] / length) or nil
    end
    at[1], at[count] = at[1] or 0, at[count] or 1
    local known = 1
    for i = 2, count do                 -- colors without a position are spread evenly
        if at[i] then
            at[i] = max(at[i], at[known])
            for k = known + 1, i - 1 do at[k] = at[known] + (at[i] - at[known]) * (k - known) / (i - known) end
            known = i
        end
    end
    for i = 1, MAX_STOPS do
        at[i] = at[i] or at[i - 1] + 1
        dxSetShaderValue(shader, "c" .. i, floats(stops[min(i, count)].color))
    end
    dxSetShaderValue(shader, "at1", at[1], at[2], at[3], at[4])
    dxSetShaderValue(shader, "at2", at[5], at[6], at[7], at[8])
end

-- ==================== Properties ====================

-- Which property holds the background of a control. Controls that are not listed and have no bgColor get dt.box.color.
local OWN_COLOR = { ["dgs-button"] = { "color" }, ["dgs-window"] = { "color" }, ["dgs-combobox"] = { "color", "bgColor" } }
local OWN_IMAGE = { ["dgs-button"] = { "image" }, ["dgs-window"] = { "image" }, ["dgs-combobox"] = { "image", "bgImage" } }

local function ownProperties(element, list, name)
    local own = list[element.dt.type]
    if own then return own end
    local entry = dgsGetPropertyIndex(element.dt.type)[name]
    return entry and not entry.alias and { name } or nil
end

local function change(element, key, value)
    local dt = element.dt
    local box = dt.box
    if not box then
        if not value then return end
        box = {}
        dt.box = box
    end
    box[key] = value or nil
    if not (box.radii or box.borderWidth or box.color or box.image or box.gradient) then
        boxStyle.release(box)
        dt.box = nil
    end
    element:markPaint()
    if key == "radii" then
        for _, child in ipairs(element.children or {}) do
            if child.insideBox then child:markPaint() end
        end
    end
end

-- For parts of a control that must not stick out of its rounded corners
function boxStyle.inside(element)
    local owner = element.parent
    local outer = owner and owner.dt.box
    if outer and outer.radii then
        local box = element.partBox or { owner = owner }
        element.partBox = box
        return box
    elseif element.partBox then
        boxStyle.release(element.partBox)
        element.partBox = nil
    end
end

function boxStyle.setRadius(element, value)
    local radii = value ~= nil and readRadii(value)
    if radii == nil then error("borderRadius: expected one to four lengths, got " .. tostring(value), 0) end
    element.dt.borderRadius = value or 0
    change(element, "radii", radii)
end

function boxStyle.setBorderWidth(element, value)
    local width = readLength(value or 0)
    element.dt.borderWidth = width and width[1] or 0
    change(element, "borderWidth", element.dt.borderWidth > 0 and element.dt.borderWidth)
end

function boxStyle.setBorderColor(element, value)
    element.dt.borderColor = value and dgsReadColor(value) or nil
    element:markPaint()
end

-- "1px solid gold", in any order
function boxStyle.setBorder(element, value)
    local width, color, style = 0, nil, nil
    if value and value ~= "none" then
        for _, token in ipairs(dgsCSSSplitTopLevel(tostring(value), " ")) do
            if token == "none" or token == "hidden" then style = "none"
            elseif token:find("^[%d%.]") then width = readLength(token)[1]
            elseif token ~= "" and token ~= "solid" then color = dgsReadColor(token) end
        end
    end
    boxStyle.setBorderWidth(element, style ~= "none" and width or 0)
    boxStyle.setBorderColor(element, color)
end

function boxStyle.setBackgroundColor(element, value)
    if value ~= nil and value ~= false then value = dgsReadColor(value) end
    local own = ownProperties(element, OWN_COLOR, "bgColor")
    if not own then return change(element, "color", value) end
    for _, name in ipairs(own) do dgsSetProperty(element, name, value) end
end

function boxStyle.getBackgroundColor(element)
    local own = ownProperties(element, OWN_COLOR, "bgColor")
    if own then return dgsGetProperty(element, own[1]) end
    return element.dt.box and element.dt.box.color or nil
end

function boxStyle.setBackgroundImage(element, value)
    if value == "none" then value = nil end
    local gradient
    if type(value) == "string" and value:find("gradient%s*%(") then
        gradient = boxStyle.readGradient(value)
        if not gradient then error("backgroundImage: cannot read " .. value, 0) end
    end
    element.dt.backgroundImage = value
    change(element, "gradient", gradient)
    if gradient then value = nil end
    if isElement(element.dt.backgroundTexture) then destroyElement(element.dt.backgroundTexture) end
    element.dt.backgroundTexture = nil
    if type(value) == "string" then
        value = dxCreateTexture(dgsGetCallerPath(value)) or nil
        element.dt.backgroundTexture = value
    end
    local own = ownProperties(element, OWN_IMAGE, "bgImage")
    if not own then return change(element, "image", value) end
    for _, name in ipairs(own) do dgsSetProperty(element, name, value) end
end

-- ==================== Painting ====================

local active, postGUIOfActive, alphaOfActive

-- Radii in pixels. Like CSS, all of them shrink when two neighbours do not fit on a side.
function boxStyle.resolveRadii(box, w, h)
    local radii = box.radii
    if not radii then return 0, 0, 0, 0 end
    local short = min(w, h)
    local function pixels(length) return max(length[2] and length[1] / 100 * short or length[1], 0) end
    local a, b, c, d = pixels(radii[1]), pixels(radii[2]), pixels(radii[3]), pixels(radii[4])
    local fit = min(1, w / max(a + b, 1), w / max(c + d, 1), h / max(a + d, 1), h / max(b + c, 1))
    return a * fit, b * fit, c * fit, d * fit
end

function boxStyle.begin(element, box)
    local dt = element.dt
    local cache = dt.cache
    local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
    active, box.used = box, 0
    postGUIOfActive, alphaOfActive = dt.postGUI, cache.alpha
    if box.owner then                   -- a scroll bar inside a rounded element: follow the outline of that element
        local outer = box.owner.dt.cache
        x, y, w, h = outer.position.x, outer.position.y, outer.size.w, outer.size.h
        box.radii = box.owner.dt.box.radii
    end
    box.x, box.y, box.w, box.h = x, y, w, h
    box.tl, box.tr, box.br, box.bl = boxStyle.resolveRadii(box, w, h)
    box.wantsGradient = box.gradient
    if box.color then dgsDrawFill(nil, x, y, w, h, applyColorAlpha(box.color, cache.alpha), dt.postGUI) end
    if box.image then dgsDrawFill(box.image, x, y, w, h, applyColorAlpha(0xFFFFFFFF, cache.alpha), dt.postGUI) end
    if box.gradient and not ownProperties(element, OWN_COLOR, "bgColor") then
        dgsDrawFill(nil, x, y, w, h, 0xFFFFFFFF, dt.postGUI)
    end
end

local function setOutline(shader, box, x, y, w, h)
    dxSetShaderValue(shader, "size", w, h)
    dxSetShaderValue(shader, "offset", x + w / 2 - box.x - box.w / 2, y + h / 2 - box.y - box.h / 2)
    dxSetShaderValue(shader, "outline", box.w, box.h)
    dxSetShaderValue(shader, "radii", box.tl, box.tr, box.br, box.bl)
end

local concat = table.concat
local parts = {}
local function keyOf(kind, box, x, y, w, h, extra)
    parts[1], parts[2], parts[3], parts[4], parts[5], parts[6], parts[7], parts[8], parts[9], parts[10], parts[11], parts[12] =
        kind, w, h, x - box.x, y - box.y, box.w, box.h, box.tl, box.tr, box.br, box.bl, extra or 0
    return concat(parts, " ")
end

-- Draws a filled rectangle of the element being painted. False: nothing to round, draw it as usual.
function boxStyle.fill(image, x, y, w, h, color, postGUI, rot, rcx, rcy)
    local box = active
    if image and not (type(image) == "userdata" and getElementType(image) ~= "shader") then return false end
    local left, top, right, bottom = x - box.x, y - box.y, box.x + box.w - x - w, box.y + box.h - y - h      -- distance to the sides
    local tl, tr, br, bl = box.tl, box.tr, box.br, box.bl
    local round = left < tl and top < tl or right < tr and top < tr or right < br and bottom < br or left < bl and bottom < bl
    -- The gradient takes the place of the background: the first plain rectangle that covers most of the element
    local gradient = not image and box.wantsGradient and w * h > box.w * box.h * 0.5 and box.wantsGradient
    if not gradient and not round then return false end
    local kind = gradient and "GRADIENT" or image and "IMAGE" or "FILL"
    local shader, fresh = nextShader(box, kind, not image and keyOf(kind, box, x, y, w, h, gradient and gradient.text) or nil)
    if not shader then return false end
    if fresh then setOutline(shader, box, x, y, w, h) end
    if image then dxSetShaderValue(shader, "image", image) end
    if gradient then
        box.wantsGradient = nil
        if fresh then setGradient(shader, gradient, w, h) end
        color = applyColorAlpha(0xFFFFFFFF, alphaOfActive)
    end
    dgsDrawImage(x, y, w, h, shader, rot, rcx, rcy, color, postGUI)
    return true
end

local function drawBorder(element, box)
    local width = min(box.borderWidth, box.w / 2, box.h / 2)
    local color = element.dt.borderColor or dgsPickState(element.dt.textColor, 1)
    color = applyColorAlpha(type(color) == "number" and color or 0xFFFFFFFF, alphaOfActive)
    if getA(color) == 0 or width <= 0 then return end
    local x, y, w, h, postGUI = box.x, box.y, box.w, box.h, postGUIOfActive
    local shader, fresh
    if box.radii then shader, fresh = nextShader(box, "RING", keyOf("RING", box, x, y, w, h, width)) end
    if not shader then
        dxDrawRectangle(x, y, w, width, color, postGUI)
        dxDrawRectangle(x, y + h - width, w, width, color, postGUI)
        dxDrawRectangle(x, y + width, width, h - width * 2, color, postGUI)
        dxDrawRectangle(x + w - width, y + width, width, h - width * 2, color, postGUI)
        return
    end
    if fresh then
        setOutline(shader, box, x, y, w, h)
        dxSetShaderValue(shader, "width", width)
    end
    dgsDrawImage(x, y, w, h, shader, 0, 0, 0, color, postGUI)
end

function boxStyle.finish(element, box)
    if box.borderWidth and box.w > 0 and box.h > 0 then drawBorder(element, box) end
    local shaders = box.shaders
    if shaders then
        for i = #shaders, box.used + 1, -1 do
            if shaders[i] then drop(shaders[i]) end
            shaders[i] = nil
        end
    end
    active = nil
end

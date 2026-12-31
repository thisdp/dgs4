-- Native plugin constructors (without Create): dgsBlurBox / dgsCircle / dgsColorPicker /
-- dgsGradient / dgsNineSlice / dgsQuadrilateral / dgsRoundedRect, one each,
-- draw a frame then destroy; require no errors or warnings throughout (drawing errors are caught by the render loop and recorded as warnings).
if version ~= "dgs4" then return end
local dgs = Sim.resources.dgs.env
local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL", name, tostring(got), "应为", tostring(want))
    end
end

local errorsBefore = Sim.errors or 0
local messagesBefore = #Sim.messages
local texture = dxCreateTexture(8, 8)
dxSetTexturePixels(texture, string.rep(string.char(255, 255, 255, 255), 64) .. string.char(8, 0, 8, 0))

local specs = {
    { "blurBox", "dgs-blurbox", function() return dgs.dgsBlurBox(nil, 20, 20, 160, 100, 5) end },
    { "circle", "dgs-circle", function() return dgs.dgsCircle(nil, 200, 20, 160, 100, tocolor(200, 60, 60, 255), 0.5) end },
    { "colorPicker", "dgs-colorpicker", function() return dgs.dgsColorPicker(nil, 380, 20, 200, 160) end },
    { "gradient", "dgs-gradient", function() return dgs.dgsGradient(nil, 600, 20, 160, 100, tocolor(255, 0, 0, 255), tocolor(0, 0, 255, 255), 0) end },
    { "nineSlice", "dgs-nineslice", function() return dgs.dgsNineSlice(nil, 780, 20, 160, 100, texture, 8, 8, 8, 8) end },
    { "quadrilateral", "dgs-quadrilateral", function() return dgs.dgsQuadrilateral(nil, 960, 20, 160, 100, tocolor(255, 255, 0, 255)) end },
    { "roundedRect", "dgs-roundedrect", function() return dgs.dgsRoundedRect(nil, 1140, 20, 160, 100, tocolor(0, 200, 100, 255), 0.2) end },
}

local created, rawElements = {}, {}
for _, spec in ipairs(specs) do
    local element = spec[3]()
    created[#created + 1] = element
    eq(spec[1] .. " created", type(element), "table")
    if type(element) == "table" and element.dt then
        eq(spec[1] .. " type", element.dt.type, spec[2])
        rawElements[#rawElements + 1] = { name = spec[1], element = element.dt.element }
    end
end

-- Draw a few frames: the first builds the cache, from the second the cache-hit path is used
Sim.step(3)

-- Call every setter once, drawing two frames after each change
local function shape(name) for i, spec in ipairs(specs) do if spec[1] == name then return created[i] end end end
local calls = {
    { "blurBox", "setBlurLevel", 3 }, { "blurBox", "setBlurIntensity", 0.5 }, { "blurBox", "setBrightness", 0.8 },
    { "blurBox", "setQuality", 1 }, { "blurBox", "setSourceTexture", texture },
    { "circle", "setRadius", 30, false }, { "circle", "setBorderColor", 255, 0, 0, 255 }, { "circle", "setBorderWidth", 2 },
    { "circle", "setSegments", 24 }, { "circle", "setAngle", 0, 180 }, { "circle", "setFilled", false },
    { "colorPicker", "setColor", 10, 200, 30, 255 }, { "colorPicker", "setColorHSV", 0.5, 1, 1 }, { "colorPicker", "setAlpha", 128 },
    { "colorPicker", "setShowAlpha", false }, { "colorPicker", "setShowPreview", false }, { "colorPicker", "setShowHexLabel", false },
    { "gradient", "setDirection", 45 }, { "gradient", "setCenter", 0.2, 0.8 }, { "gradient", "setColor", 255, 255, 0, 255 },
    { "nineSlice", "setTexture", texture }, { "nineSlice", "setSlice", 2, 2, 2, 2 }, { "nineSlice", "setTargetSize", 100, 50 },
    { "quadrilateral", "setVertex", 1, 0.1, 0.1, true }, { "quadrilateral", "setBorderColor", 255, 0, 0, 255 },
    { "quadrilateral", "setBorderWidth", 2 }, { "quadrilateral", "setTexture", texture },
    { "roundedRect", "setBorderColor", 255, 255, 255, 255 }, { "roundedRect", "setBorderWidth", 2 },
    { "roundedRect", "setColor", 255, 0, 0, 255 }, { "roundedRect", "setSize", 120, 80, false },
}
for _, call in ipairs(calls) do
    local object = shape(call[1])
    local ok, err = pcall(object[call[2]], object, unpack(call, 3))
    eq(call[1] .. ":" .. call[2] .. (ok and "" or " " .. tostring(err)), ok, true)
    Sim.step(2)
end

-- Corner radii given as ratios are fractions; changing them requires a redraw
local rounded = shape("roundedRect")
rounded:setCornerRadius(0.2, true)
Sim.step(1)
local key = rounded:_buildCacheKey()
rounded:setCornerRadius(0.4, true)
eq("corner radius changes cache key", rounded:_buildCacheKey() ~= key, true)
Sim.step(2)

for i, element in ipairs(created) do
    if type(element) == "table" and element.destroy then element:destroy() end
end
-- Draw one more frame after destroying to ensure no stale render references remain
Sim.step(1)

for _, item in ipairs(rawElements) do
    eq(item.name .. " destroyed", isElement(item.element), false)
end

local problems = {}
for i = messagesBefore + 1, #Sim.messages do
    local message = Sim.messages[i]
    if message.level <= 2 then problems[#problems + 1] = tostring(message.text) end
end
eq("errors", (Sim.errors or 0) - errorsBefore, 0)
eq("errors/warnings", #problems, 0)
for i = 1, math.min(#problems, 5) do note("problem", problems[i]) end
if isElement(texture) then destroyElement(texture) end

note("native plugins", bad == 0 and "全部通过" or (bad .. " 项没过"))

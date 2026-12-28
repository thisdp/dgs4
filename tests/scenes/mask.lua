-- 遮罩：四种内置遮罩、纹理遮罩、复用已有 Shader；参数读写、换源纹理；图片移动时位置跟着变
-- 模拟器没实现 MTA 的 isMaterial，旧版 mask.lua 用它检查 texture1，这里只给 DGS 3 补等价实现
if version == "dgs3" and type(Sim.resources.dgs.env.isMaterial) ~= "function" then
    Sim.resources.dgs.env.isMaterial = function(e)
        if type(e) ~= "userdata" then return false end
        local ok, kind = pcall(getElementType, e)
        return ok and kind or false
    end
end

local function makeTexture(w, h, fn)
    local tex = dxCreateTexture(w, h)
    local pixels = {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local r, g, b, a = fn(x, y, w, h)
            pixels[#pixels + 1] = string.char(r, g, b, a)
        end
    end
    pixels[#pixels + 1] = string.char(w % 256, math.floor(w / 256), h % 256, math.floor(h / 256))
    dxSetTexturePixels(tex, table.concat(pixels))
    return tex
end

local source = makeTexture(32, 32, function(x, y, w, h)
    return 40 + x * 6, 60 + y * 5, 180, 255
end)
local other = makeTexture(32, 32, function() return 220, 180, 60, 255 end)
local maskTex = makeTexture(32, 32, function(x, y, w)
    local v = math.floor(x / (w - 1) * 255)
    return v, v, v, 255
end)

local circle = dgsCreateMask(source, "circle", { radius = 0.4, borderSoft = 0.05 })
local textureMask = dgsCreateMask(source, maskTex)
local inverter = dgsCreateMask(source, "colorInverter")
local backgroundFilter = dgsCreateMask(source, "backgroundFilter", { filterRange = 0.4 })
local reused = dgsCreateMask(other, circle)

note("types", dgsGetPluginType(circle), getElementType(circle))
note("circle", dgsMaskGetTexture(circle) == source, dgsMaskGetSetting(circle, "radius"), dgsMaskGetSetting(circle, "borderSoft"))
note("texture mask", dgsMaskGetSetting(textureMask, "maskTexture") == maskTex, dgsMaskGetSetting(textureMask, "sourceTexture") == source)
note("inverter", dgsMaskGetSetting(inverter, "invertAlpha"))
note("background filter", dgsMaskGetSetting(backgroundFilter, "filterRange"))
note("reuse shader", reused == circle)

note("set setting", dgsMaskSetSetting(circle, "radius", 0.7), dgsMaskGetSetting(circle, "radius"))
note("set texture", dgsMaskSetTexture(circle, other), dgsMaskGetTexture(circle) == other)
dgsMaskCenterTexturePosition(circle, 200, 100)
note("center", dgsMaskGetSetting(circle, "offset"))
dgsMaskAdaptTextureSize(circle, 200, 100)
note("adapt", dgsMaskGetSetting(circle, "scale"))

dgsCreateImage(100, 100, 80, 80, circle, false)
dgsCreateImage(220, 100, 80, 80, textureMask, false)
dgsCreateImage(340, 100, 80, 80, inverter, false)
dgsCreateImage(460, 100, 80, 80, backgroundFilter, false)
Sim.step(3) shot("mask")
dgsMaskSetSetting(circle, "radius", 0.25)
dgsMaskSetTexture(circle, source)
Sim.step(3) shot("mask-changed")

-- 放进窗口，移动窗口后画的位置要跟着变
local function maskOps(mask, width, height)
    local id = Sim.info[mask].serial
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.kind == "image" and o.w == width and o.h == height
            and o.material and o.material.shader == id then
            list[#list + 1] = ("%d,%d"):format(math.floor(o.x + 0.5), math.floor(o.y + 0.5))
        end
    end
    return table.concat(list, " | ")
end

local window = dgsCreateWindow(900, 60, 340, 260, "", false)
local winMask = dgsCreateMask(source, "circle")
dgsCreateImage(10, 10, 311, 199, winMask, false, window)
Sim.step(4) Sim.step(1)
note("window", maskOps(winMask, 311, 199))
dgsSetPosition(window, 200, 200, false)
Sim.step(4) Sim.step(1)
note("window moved", maskOps(winMask, 311, 199))

local pane = dgsCreateScrollPane(0, 0, 300, 200, false)
local paneMask = dgsCreateMask(source, "circle")
dgsCreateImage(0, 0, 281, 603, paneMask, false, pane)
Sim.step(4) Sim.step(1)
note("pane", maskOps(paneMask, 281, 603))
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(4) Sim.step(1)
note("pane scrolled", maskOps(paneMask, 281, 603))

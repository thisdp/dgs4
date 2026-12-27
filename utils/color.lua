--[[
================================================================================
DGS4 颜色工具库 - 颜色操作和色彩空间转换
================================================================================
]]

-- ==================== 颜色常数 ====================
white = 0xFFFFFFFF
black = 0xFF000000
green = 0xFF00FF00
red = 0xFFFF0000
blue = 0xFF0000FF
yellow = 0xFFFFFF00

-- ==================== 颜色解析 ====================

--[[
将 ARGB 颜色转换为 RGBA 分量
color: 32位整数颜色值
relative: 若为true，返回[0,1]范围的相对值；若为false，返回[0,255]范围的绝对值
返回：r, g, b, a
]]
function fromcolor(color, relative)
    local b = color % 256
    color = (color - b) / 256
    local g = color % 256
    color = (color - g) / 256
    local r = color % 256
    color = (color - r) / 256
    local a = color % 256
    if relative then
        return r / 255, g / 255, b / 255, a / 255
    end
    return r, g, b, a
end

-- ==================== Alpha 通道管理 ====================

--[[
获取颜色的 Alpha 值
]]
function getColorAlpha(color)
    color = color % 0x100000000
    local a = (color - color % 0x1000000) / 0x1000000
    return a - a % 1
end

--[[
设置颜色的 Alpha 值
]]
function setColorAlpha(color, alpha)
    color = color % 0x100000000
    alpha = alpha - alpha % 1
    return color % 0x1000000 + alpha * 0x1000000
end

--[[
应用 Alpha 透明度到颜色
color: 原颜色值
alpha: 透明度积数 [0, 1]
]]
function applyColorAlpha(color, alpha)
    color = color % 0x100000000
    local rgb = color % 0x1000000
    local a = (color - rgb) / 0x1000000 * alpha
    a = a - a % 1
    return rgb + a * 0x1000000
end

-- ==================== 颜色插值 ====================

--[[
在两个颜色之间进行线性插值
colorA: 起始颜色
colorB: 目标颜色
s: 插值参数 [0, 1]，0表示colorA，1表示colorB
返回：插值后的颜色
]]
function interpolateColor(colorA, colorB, s)
    local cAr, cAg, cAb, cAa
    local cBr, cBg, cBb, cBa
    local r, g, b, a
    
    cAb = colorA % 256
    colorA = (colorA - cAb) / 256
    cAg = colorA % 256
    colorA = (colorA - cAg) / 256
    cAr = colorA % 256
    colorA = (colorA - cAr) / 256
    cAa = colorA % 256
    
    cBb = colorB % 256
    colorB = (colorB - cBb) / 256
    cBg = colorB % 256
    colorB = (colorB - cBg) / 256
    cBr = colorB % 256
    colorB = (colorB - cBr) / 256
    cBa = colorB % 256
    
    a = cAa + (cBa - cAa) * s
    r = cAr + (cBr - cAr) * s
    g = cAg + (cBg - cAg) * s
    b = cAb + (cBb - cAb) * s
    
    a = a - a % 1
    r = r - r % 1
    g = g - g % 1
    b = b - b % 1
    
    return a * 0x1000000 + r * 0x10000 + g * 0x100 + b
end

-- ==================== 色彩空间转换：HSL <-> RGB ====================

--[[
将 HSL 转换为 RGB
H: 色调 [0, 360]
S: 饱和度 [0, 100]
L: 亮度 [0, 100]
返回：r, g, b [0, 255]
]]
function HSL2RGB(H, S, L)
    H, S, L = H / 360, S / 100, L / 100
    local R, G, B
    if S == 0 then
        R, G, B = L, L, L
    else
        local var2 = (L < 0.5) and L * (1 + S) or L + S - S * L
        local var1 = 2 * L - var2
        R = HUE2RGB(var1, var2, H + (1 / 3))
        G = HUE2RGB(var1, var2, H)
        B = HUE2RGB(var1, var2, H - (1 / 3))
    end
    return R * 255, G * 255, B * 255
end

--[[
辅助函数：色调转RGB
]]
function HUE2RGB(v1, v2, vH)
    if vH < 0 then
        vH = vH + 1
    elseif vH > 1 then
        vH = vH - 1
    end
    if 6 * vH < 1 then
        return v1 + (v2 - v1) * 6 * vH
    elseif 2 * vH < 1 then
        return v2
    elseif 3 * vH < 2 then
        return v1 + (v2 - v1) * ((2 / 3) - vH) * 6
    end
    return v1
end

--[[
将 RGB 转换为 HSL
R, G, B: [0, 255]
返回：H [0, 360], S [0, 100], L [0, 100]
]]
function RGB2HSL(R, G, B)
    R, G, B = R / 255, G / 255, B / 255
    local min, max = math.min(R, G, B), math.max(R, G, B)
    local delta = max - min
    local L, H, S = (max + min) / 2, 0, 0
    if delta ~= 0 then
        S = L < 0.5 and delta / (max + min) or delta / (2 - max - min)
        local dR, dG, dB = ((max - R) / 6 + delta / 2) / delta, ((max - G) / 6 + delta / 2) / delta, ((max - B) / 6 + delta / 2) / delta
        if R == max then
            H = dB - dG
        elseif G == max then
            H = (1 / 3) + dR - dB
        else
            H = (2 / 3) + dG - dR
        end
        if H < 0 then
            H = H + 1
        elseif H > 1 then
            H = H - 1
        end
    end
    return H * 360, S * 100, L * 100
end

-- ==================== 色彩空间转换：HSV <-> RGB ====================

--[[
将 RGB 转换为 HSV
R, G, B: [0, 255]
返回：H [0, 360], S [0, 100], V [0, 100]
]]
function RGB2HSV(R, G, B)
    R, G, B = R / 255, G / 255, B / 255
    local min, max = math.min(R, G, B), math.max(R, G, B)
    local V, delta = max, max - min
    local H
    local S = max == 0 and 0 or delta / max
    local dR = R / 6
    local dG = G / 6
    local dB = B / 6
    if R == max then
        H = dB - dG
    elseif G == max then
        H = (1 / 3) + dR - dB
    else
        H = (2 / 3) + dG - dR
    end
    if H < 0 then
        H = H + 1
    elseif H > 1 then
        H = H - 1
    end
    return H * 360, S * 100, V * 100
end

--[[
将 HSV 转换为 RGB
H: 色调 [0, 360]
S: 饱和度 [0, 100]
V: 值/亮度 [0, 100]
返回：r, g, b [0, 255]
]]
function HSV2RGB(H, S, V)
    H, S, V = H / 360, S / 100, V / 100
    H = H * 6
    local chroma = S * V
    local interm = chroma * (1 - math.abs(H % 2 - 1))
    local shift = V - chroma
    local r, g, b
    if H < 1 then
        r, g, b = shift + chroma, shift + interm, shift
    elseif H < 2 then
        r, g, b = shift + interm, shift + chroma, shift
    elseif H < 3 then
        r, g, b = shift, shift + chroma, shift + interm
    elseif H < 4 then
        r, g, b = shift, shift + interm, shift + chroma
    elseif H < 5 then
        r, g, b = shift + interm, shift, shift + chroma
    else
        r, g, b = shift + chroma, shift, shift + interm
    end
    return r * 255, g * 255, b * 255
end

-- ==================== 色彩空间转换：HSV <-> HSL ====================

--[[
将 HSV 转换为 HSL
]]
function HSV2HSL(H, S, V)
    H, S, V = H / 360, S / 100, V / 100
    local HSL_L = (2 - S) * V / 2
    local HSL_S = HSL_L == 0 and 0 or (HSL_L < 1 and S * V / (HSL_L < 0.5 and HSL_L * 2 or 2 - HSL_L * 2) or S)
    return H * 360, HSL_S * 100, HSL_L * 100
end

--[[
将 HSL 转换为 HSV
]]
function HSL2HSV(H, S, L)
    H, S, L = H / 360, S / 100, L / 100
    local tmp = S * (L < 0.5 and L or 1 - L)
    local HSV_V = L + tmp
    local HSV_S = L > 0 and 2 * tmp / HSV_V or S
    return H * 360, HSV_S * 100, HSV_V * 100
end


-- ==================== 标准颜色解析（CSS + MTA） ====================



local function clamp255(v)
    v = math.floor(v + 0.5)
    if v < 0 then return 0 elseif v > 255 then return 255 end
    return v
end

-- 0xAARRGGBB（与 MTA 的 tocolor 一致）
function dgsColorFromARGB(r, g, b, a)
    a = a or 255
    return clamp255(b) + clamp255(g) * 0x100 + clamp255(r) * 0x10000 + clamp255(a) * 0x1000000
end

--[[
标准颜色解析。支持：
  #RGB / #RRGGBB / #RRGGBBAA（alpha 0~255）
  rgb()/rgba()：CSS 规则，通道 0~255 或百分比，alpha 0~1 或百分比
  tocolor(r,g,b[,a])：MTA 规则，全部 0~255
  命名色（black/white/red/green/blue/yellow/gray/grey/orange/transparent）
  数字：原样返回
解析失败返回 nil。
]]



-- ==================== 输出 / 转换 ====================

local HEX2 = {}
do
    local fmt = string.format
    for i = 0, 255 do HEX2[i] = fmt("%02X", i) end
end

-- 0xAARRGGBB → "#RRGGBB"
function dgsColorToHex(color)
    local b = color % 0x100
    local g = (color - color % 0x100) / 0x100 % 0x100
    local r = (color - color % 0x10000) / 0x10000 % 0x100
    return "#" .. HEX2[r] .. HEX2[g] .. HEX2[b]
end

-- h 0~360, s/v 0~1 → r,g,b 0~255
function dgsColorHSVToRGB(h, s, v)
    h = h % 360
    local i = math.floor(h / 60)
    local f = h / 60 - i
    local p = v * (1 - s)
    local q = v * (1 - f * s)
    local t = v * (1 - (1 - f) * s)
    i = i % 6
    local r, g, b
    if i == 0 then r, g, b = v, t, p
    elseif i == 1 then r, g, b = q, v, p
    elseif i == 2 then r, g, b = p, v, t
    elseif i == 3 then r, g, b = p, q, v
    elseif i == 4 then r, g, b = t, p, v
    else r, g, b = v, p, q end
    return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)
end

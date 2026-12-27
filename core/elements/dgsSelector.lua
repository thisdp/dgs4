--[[
================================================================================
DGS4 颜色选择器元素 - dgsSelector
================================================================================

颜色选择器控件，支持:
  - HSV 色板: X轴为色相(Hue), Y轴为饱和度(Saturation)
  - 亮度控制条: 调整明度(Value)
  - 颜色预览: 显示当前选中颜色
  - 鼠标点击/拖拽选择颜色
  - 支持多种选择模式 (area/bar)

继承链: dgsElement -> dgsElement2D -> dgsSelector

事件:
  - onDgsSelectorSelect (r, g, b, h, s, v): 颜色变更时触发
]]

local dxDrawText = dxDrawText
local dxDrawRectangle = dxDrawRectangle
local getKeyState = getKeyState
local tocolor = tocolor
local math_min = math.min
local math_max = math.max
local math_floor = math.floor

--[[
================================================================================
颜色转换工具函数
================================================================================
]]

-- HSV -> RGB
-- h: 0-360, s: 0-1, v: 0-1
-- 返回: r, g, b (0-255)
local function hsvToRgb(h, s, v)
    local r, g, b
    local i = math_floor(h / 60)
    local f = h / 60 - i
    local p = v * (1 - s)
    local q = v * (1 - f * s)
    local t = v * (1 - (1 - f) * s)
    i = i % 6
    if i == 0 then
        r, g, b = v, t, p
    elseif i == 1 then
        r, g, b = q, v, p
    elseif i == 2 then
        r, g, b = p, v, t
    elseif i == 3 then
        r, g, b = p, q, v
    elseif i == 4 then
        r, g, b = t, p, v
    elseif i == 5 then
        r, g, b = v, p, q
    end
    return math_floor(r * 255), math_floor(g * 255), math_floor(b * 255)
end

-- RGB -> HSV
-- r, g, b: 0-255
-- 返回: h (0-360), s (0-1), v (0-1)
local function rgbToHsv(r, g, b)
    local rf, gf, bf = r / 255, g / 255, b / 255
    local max = math_max(rf, gf, bf)
    local min = math_min(rf, gf, bf)
    local h, s, v = 0, 0, max

    local d = max - min
    if d > 0 then
        s = max == 0 and 0 or d / max
        if max == rf then
            h = 60 * ((gf - bf) / d + (gf < bf and 6 or 0))
        elseif max == gf then
            h = 60 * ((bf - rf) / d + 2)
        elseif max == bf then
            h = 60 * ((rf - gf) / d + 4)
        end
    end

    return h, s, v
end

--[[
================================================================================
类定义
================================================================================
]]
-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsSelector" { extends = {dgsElement2D},

--[[
================================================================================
构造函数
================================================================================
]]
    dgsSelector = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-selector")

        x = x or 0
        y = y or 0
        w = w or 200
        h = h or 220

        -- ---- 当前选中颜色 (HSV + RGB) ----
        self.dt.selectedColor = {
            h = 0, s = 1, v = 1,         -- HSV
            r = 255, g = 0, b = 0         -- RGB
        }

        -- ---- 选择模式 ----
        self.dt.mode = "area"              -- "area", "bar" (其他模式降级为 area)

        -- ---- 色板分段数 ----
        self.dt.paletteCols = 24           -- 色相列数
        self.dt.paletteRows = 14           -- 饱和度行数
        self.dt.valueBarSegs = 30          -- 亮度条分段数

        -- ---- 布局 (固定像素) ----
        self.dt.valueBarThick = 20         -- 亮度条高度
        self.dt.previewThick = 25          -- 预览区高度
        self.dt.gap = 4                    -- 区域间距

        -- ---- 外观 ----
        self.dt.borderColor = tocolor(100, 100, 100, 255)
        self.dt.indicatorColor = tocolor(255, 255, 255, 255)
        self.dt.indicatorBorderColor = tocolor(0, 0, 0, 255)
        self.dt.indicatorSize = 5          -- 指示器半边长

        -- ---- 拖拽状态 ----
        self.dt._draggingPalette = false
        self.dt._draggingValueBar = false
        self.dt._prevMouseDown = false

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

--[[
================================================================================
颜色管理
================================================================================
]]

    -- 通过 RGB 设置选中颜色
    setSelectedColor = function(self, r, g, b)
        if not r then return false end
        -- 支持 tocolor 格式的单参数调用
        if type(r) == "number" and not g and not b then
            r, g, b = getR(r), getG(r), getB(r)
        end
        r = math_min(255, math_max(0, r or 0))
        g = math_min(255, math_max(0, g or 0))
        b = math_min(255, math_max(0, b or 0))

        local oldR = self.dt.selectedColor.r
        local oldG = self.dt.selectedColor.g
        local oldB = self.dt.selectedColor.b
        if r == oldR and g == oldG and b == oldB then return true end

        local h, s, v = rgbToHsv(r, g, b)
        self.dt.selectedColor = {h = h, s = s, v = v, r = r, g = g, b = b}
        self:markDirty()
        self:triggerEvent("onDgsSelectorSelect", r, g, b, h, s, v)
        return true
    end,

    -- 获取选中颜色 (返回 r, g, b)
    getSelectedColor = function(self)
        local c = self.dt.selectedColor
        return c.r, c.g, c.b
    end,

    -- 通过 HSV 设置选中颜色
    setSelectedColorHSV = function(self, h, s, v)
        h = h or 0
        s = math_min(1, math_max(0, s or 0))
        v = math_min(1, math_max(0, v or 0))
        -- 规范化色相到 0-360
        h = h % 360
        if h < 0 then h = h + 360 end

        local r, g, b = hsvToRgb(h, s, v)
        self.dt.selectedColor = {h = h, s = s, v = v, r = r, g = g, b = b}
        self:markDirty()
        self:triggerEvent("onDgsSelectorSelect", r, g, b, h, s, v)
        return true
    end,

    -- 获取选中颜色 HSV (返回 h, s, v)
    getSelectedColorHSV = function(self)
        local c = self.dt.selectedColor
        return c.h, c.s, c.v
    end,

    -- 获取选中颜色为 tocolor 格式
    getSelectedColorInt = function(self)
        local c = self.dt.selectedColor
        return tocolor(c.r, c.g, c.b, 255)
    end,

--[[
================================================================================
模式管理
================================================================================
]]

    setMode = function(self, mode)
        -- 支持的模式: "area", "bar"
        if mode == "area" or mode == "bar" then
            self.dt.mode = mode
            self:markDirty()
        end
    end,

    getMode = function(self)
        return self.dt.mode
    end,

--[[
================================================================================
外观配置
================================================================================
]]

    setPaletteSegments = function(self, cols, rows)
        self.dt.paletteCols = math_max(4, math_min(60, cols or 24))
        self.dt.paletteRows = math_max(4, math_min(30, rows or 14))
        self:markDirty()
    end,

    getPaletteSegments = function(self)
        return self.dt.paletteCols, self.dt.paletteRows
    end,

    setValueBarSegments = function(self, segs)
        self.dt.valueBarSegs = math_max(4, math_min(60, segs or 30))
        self:markDirty()
    end,

    getValueBarSegments = function(self)
        return self.dt.valueBarSegs
    end,

    setBorderColor = function(self, color)
        self.dt.borderColor = color
        self:markDirty()
    end,

    getBorderColor = function(self)
        return self.dt.borderColor
    end,

    setIndicatorColor = function(self, color)
        self.dt.indicatorColor = color
        self:markDirty()
    end,

    getIndicatorColor = function(self)
        return self.dt.indicatorColor
    end,

    setIndicatorSize = function(self, size)
        self.dt.indicatorSize = math_max(2, math_min(20, size or 5))
        self:markDirty()
    end,

    getIndicatorSize = function(self)
        return self.dt.indicatorSize
    end,

--[[
================================================================================
更新逻辑
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
    end,

--[[
================================================================================
渲染逻辑
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        if not (x and y and w and h and w > 0 and h > 0) then return end

        local gap = self.dt.gap
        local barThick = self.dt.valueBarThick
        local prevThick = self.dt.previewThick

        -- ---- 1. 布局计算 ----
        local paletteH = h - barThick - prevThick - gap * 3
        if paletteH < 40 then paletteH = 40 end

        local paletteX = x + 1
        local paletteY = y + 1
        local paletteW = w - 2

        local barX = x + 1
        local barY = y + paletteH + gap
        local barW = w - 2

        local previewX = x + 1
        local previewY = y + paletteH + barThick + gap * 2
        local previewW = w - 2

        local borderCol = self.dt.borderColor

        -- ---- 2. 绘制色板 (Hue x Saturation) ----
        local cols = self.dt.paletteCols
        local rows = self.dt.paletteRows
        local segW = paletteW / cols
        local segH = paletteH / rows

        for col = 0, cols - 1 do
            local hue = (col / cols) * 360
            local segX = paletteX + col * segW

            for row = 0, rows - 1 do
                -- 饱和度: 1 在顶部 (鲜艳), 0 在底部 (灰白)
                local sat = 1 - (row / rows)
                local rr, gg, bb = hsvToRgb(hue, sat, 1)
                local segY = paletteY + row * segH
                -- +1 像素避免间隙
                dxDrawRectangle(segX, segY, segW + 1.5, segH + 1.5,
                    tocolor(rr, gg, bb, 255), self.dt.postGUI)
            end
        end

        -- 色板边框
        dxDrawRectangle(paletteX - 1, paletteY - 1, paletteW + 2, 1, borderCol, self.dt.postGUI)
        dxDrawRectangle(paletteX - 1, paletteY + paletteH, paletteW + 2, 1, borderCol, self.dt.postGUI)
        dxDrawRectangle(paletteX - 1, paletteY - 1, 1, paletteH + 2, borderCol, self.dt.postGUI)
        dxDrawRectangle(paletteX + paletteW, paletteY - 1, 1, paletteH + 2, borderCol, self.dt.postGUI)

        -- ---- 3. 绘制亮度条 (Value) ----
        local colH = self.dt.selectedColor.h
        local colS = self.dt.selectedColor.s
        local vbSegs = self.dt.valueBarSegs
        local vbSegW = barW / vbSegs

        for i = 0, vbSegs - 1 do
            local val = i / vbSegs
            local rr, gg, bb = hsvToRgb(colH, colS, val)
            local segX = barX + i * vbSegW
            dxDrawRectangle(segX, barY, vbSegW + 1.5, barThick,
                tocolor(rr, gg, bb, 255), self.dt.postGUI)
        end

        -- 亮度条边框
        dxDrawRectangle(barX - 1, barY - 1, barW + 2, 1, borderCol, self.dt.postGUI)
        dxDrawRectangle(barX - 1, barY + barThick, barW + 2, 1, borderCol, self.dt.postGUI)
        dxDrawRectangle(barX - 1, barY - 1, 1, barThick + 2, borderCol, self.dt.postGUI)
        dxDrawRectangle(barX + barW, barY - 1, 1, barThick + 2, borderCol, self.dt.postGUI)

        -- ---- 4. 绘制颜色预览 ----
        local selColor = self.dt.selectedColor
        local prevColor = tocolor(selColor.r, selColor.g, selColor.b, 255)

        -- 预览区域分为两个部分：左边是当前颜色，右边是纯色
        local prevHalfW = previewW / 2
        dxDrawRectangle(previewX, previewY, prevHalfW, prevThick, prevColor, self.dt.postGUI)
        dxDrawRectangle(previewX + prevHalfW, previewY, prevHalfW, prevThick,
            tocolor(selColor.r, selColor.g, selColor.b, 255), self.dt.postGUI)

        -- 预览区边框
        dxDrawRectangle(previewX - 1, previewY - 1, previewW + 2, 1, borderCol, self.dt.postGUI)
        dxDrawRectangle(previewX - 1, previewY + prevThick, previewW + 2, 1, borderCol, self.dt.postGUI)
        dxDrawRectangle(previewX - 1, previewY - 1, 1, prevThick + 2, borderCol, self.dt.postGUI)
        dxDrawRectangle(previewX + previewW, previewY - 1, 1, prevThick + 2, borderCol, self.dt.postGUI)

        -- 预览区显示 RGB 文本
        local rgbText = "R:" .. selColor.r .. " G:" .. selColor.g .. " B:" .. selColor.b
        dxDrawText(rgbText, previewX + 4, previewY, previewX + previewW - 4,
            previewY + prevThick, tocolor(255, 255, 255, 255), 0.7, 0.7,
            "default", "left", "center", true, false, self.dt.postGUI)

        -- ---- 5. 色板指示器 ----
        local indSize = self.dt.indicatorSize
        local indX = paletteX + (selColor.h / 360) * paletteW
        local indY = paletteY + (1 - selColor.s) * paletteH

        -- 指示器十字线（白边黑底）
        dxDrawRectangle(indX - indSize,     indY - 1,        indSize * 2 + 1, 3, self.dt.indicatorBorderColor, self.dt.postGUI)
        dxDrawRectangle(indX - 1,           indY - indSize,  3,              indSize * 2 + 1, self.dt.indicatorBorderColor, self.dt.postGUI)
        dxDrawRectangle(indX - indSize + 1, indY,            indSize * 2 - 1, 1, self.dt.indicatorColor, self.dt.postGUI)
        dxDrawRectangle(indX,               indY - indSize + 1, 1,           indSize * 2 - 1, self.dt.indicatorColor, self.dt.postGUI)

        -- ---- 6. 亮度条指示器 ----
        local vbIndX = barX + selColor.v * barW
        -- 小三角形指示器
        dxDrawRectangle(vbIndX - 3, barY - 2,        7, 2, self.dt.indicatorColor, self.dt.postGUI)
        dxDrawRectangle(vbIndX - 3, barY + barThick, 7, 2, self.dt.indicatorColor, self.dt.postGUI)
        dxDrawRectangle(vbIndX - 1, barY,            3, barThick, self.dt.indicatorBorderColor, self.dt.postGUI)
        dxDrawRectangle(vbIndX,     barY + 1,        1, barThick - 2, self.dt.indicatorColor, self.dt.postGUI)

        -- ---- 7. 鼠标交互 ----
        local mouseX = gInputState.mousePos.x
        local mouseY = gInputState.mousePos.y
        local leftDown = getKeyState("mouse1")

        local inPalette = mouseX >= paletteX and mouseX <= paletteX + paletteW and
                          mouseY >= paletteY and mouseY <= paletteY + paletteH
        local inValueBar = mouseX >= barX and mouseX <= barX + barW and
                           mouseY >= barY and mouseY <= barY + barThick

        -- 检测新点击
        local isNewDown = leftDown and not self.dt._prevMouseDown

        if isNewDown then
            if inPalette then
                self.dt._draggingPalette = true
            elseif inValueBar then
                self.dt._draggingValueBar = true
            end
        elseif not leftDown then
            self.dt._draggingPalette = false
            self.dt._draggingValueBar = false
        end
        self.dt._prevMouseDown = leftDown

        -- 拖动更新颜色
        if self.dt._draggingPalette and leftDown then
            local relX = (mouseX - paletteX) / paletteW
            local relY = (mouseY - paletteY) / paletteH
            local newH = math_min(360, math_max(0, relX * 360))
            local newS = math_min(1, math_max(0, 1 - relY))
            self:setSelectedColorHSV(newH, newS, selColor.v)
        end

        if self.dt._draggingValueBar and leftDown then
            local relX = (mouseX - barX) / barW
            local newV = math_min(1, math_max(0, relX))
            self:setSelectedColorHSV(selColor.h, selColor.s, newV)
        end

        -- ---- 8. 更新渲染统计 ----
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

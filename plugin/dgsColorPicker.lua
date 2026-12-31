--[[
================================================================================
DGS4 ColorPicker Element - dgsColorPicker
================================================================================

Interactive color picker with hue bar and SV (saturation/value) panel.
Supports both RGB and HSV color models. Renders color spectrums using
segmented dxDrawRectangle calls and provides mouse-based color selection.

Inheritance chain: dgsElement -> dgsElement2D -> dgsColorPicker
]]

local math_clamp = math.clamp
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local math_abs = math.abs
local dxDrawRectangle = dxDrawRectangle
local dxDrawText = dxDrawText
local dxDrawLine = dxDrawLine

--[[
================================================================================
Color Model Conversion Utilities
================================================================================
]]

local function RGBToHSV(r, g, b)
    r, g, b = r / 255, g / 255, b / 255
    local maxV = math_max(r, g, b)
    local minV = math_min(r, g, b)
    local delta = maxV - minV

    local h, s, v = 0, 0, maxV

    if delta > 0 then
        s = delta / maxV
        if maxV == r then
            h = 60 * (((g - b) / delta) % 6)
        elseif maxV == g then
            h = 60 * (((b - r) / delta) + 2)
        else
            h = 60 * (((r - g) / delta) + 4)
        end
        if h < 0 then h = h + 360 end
    end

    return h, s * 100, v * 100
end

local function HSVToRGB(h, s, v)
    h, s, v = h % 360, s / 100, v / 100

    local c = v * s
    local x = c * (1 - math_abs((h / 60) % 2 - 1))
    local m = v - c

    local r1, g1, b1
    if h < 60 then
        r1, g1, b1 = c, x, 0
    elseif h < 120 then
        r1, g1, b1 = x, c, 0
    elseif h < 180 then
        r1, g1, b1 = 0, c, x
    elseif h < 240 then
        r1, g1, b1 = 0, x, c
    elseif h < 300 then
        r1, g1, b1 = x, 0, c
    else
        r1, g1, b1 = c, 0, x
    end

    return math_floor((r1 + m) * 255),
           math_floor((g1 + m) * 255),
           math_floor((b1 + m) * 255)
end

local RGBToHex = function(r, g, b) return dgsColorToHex(dgsColorFromARGB(r, g, b, 255)) end

-- @dgsLazy loads only on the first call of dgsColorPicker
class "dgsColorPicker" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsColorPicker = function(self, parent, x, y, w, h, initialColor)
        dgsElement2D.dgsElement2D(self, "dgs-colorpicker")

        x = x or 0
        y = y or 0
        w = w or 240
        h = h or 200

        self:setPosition(x, y)
        self:setSize(w, h)

        -- ColorPicker-specific data
        self.dt.rgbColor = {r = 255, g = 0, b = 0, a = 255}
        self.dt.hsvColor = {h = 0, s = 100, v = 100}
        self.dt.showAlpha = false
        self.dt.showPreview = true
        self.dt.showHexLabel = true

        -- Panel layout (relative to element size)
        self.dt.svPanelRect = {x = 0.02, y = 0.02, w = 0.70, h = 0.80}    -- SV square area
        self.dt.hueBarRect  = {x = 0.02, y = 0.85, w = 0.70, h = 0.10}    -- Hue bar
        self.dt.previewRect = {x = 0.76, y = 0.02, w = 0.22, h = 0.30}    -- Color preview

        -- Cursor positions in normalized coords (0-1 within their panels)
        self.dt.svCursor = {x = 1, y = 0}    -- Cursor on SV panel
        self.dt.hueCursor = 0                 -- Cursor on hue bar

        -- Interaction state
        self.dt.isInteracting = false
        self.dt.interactTarget = nil          -- "sv" or "hue"

        if initialColor then
            self:setColor(initialColor)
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
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
RGB Color Management
================================================================================
]]
    setColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            r = math_clamp(math_floor(r), 0, 255)
            g = math_clamp(math_floor(g), 0, 255)
            b = math_clamp(math_floor(b), 0, 255)
            self.dt.rgbColor.r = r
            self.dt.rgbColor.g = g
            self.dt.rgbColor.b = b
            if a then
                self.dt.rgbColor.a = math_clamp(math_floor(a), 0, 255)
            end
            -- Sync HSV
            local h, s, v = RGBToHSV(r, g, b)
            self.dt.hsvColor.h = h
            self.dt.hsvColor.s = s
            self.dt.hsvColor.v = v
            -- Update cursor positions
            self:_syncCursorsFromHSV()
            self:markDirty()
            self:triggerEvent("onDgsColorPickerSelect", self,
                self.dt.rgbColor.r, self.dt.rgbColor.g,
                self.dt.rgbColor.b, self.dt.rgbColor.a)
        elseif type(r) == "number" then
            -- Single tocolor value
            self:setColor(getR(r), getG(r), getB(r), getA(r))
        end
    end,

    getColor = function(self)
        return self.dt.rgbColor.r, self.dt.rgbColor.g,
               self.dt.rgbColor.b, self.dt.rgbColor.a
    end,

    getColorHex = function(self)
        return RGBToHex(self.dt.rgbColor.r, self.dt.rgbColor.g, self.dt.rgbColor.b)
    end,

--[[
================================================================================
HSV Color Management
================================================================================
]]
    setColorHSV = function(self, h, s, v)
        h = (h or 0) % 360
        s = math_clamp(s or 100, 0, 100)
        v = math_clamp(v or 100, 0, 100)

        self.dt.hsvColor.h = h
        self.dt.hsvColor.s = s
        self.dt.hsvColor.v = v

        -- Sync RGB
        local r, g, b = HSVToRGB(h, s, v)
        self.dt.rgbColor.r = r
        self.dt.rgbColor.g = g
        self.dt.rgbColor.b = b

        self:_syncCursorsFromHSV()
        self:markDirty()
        self:triggerEvent("onDgsColorPickerSelect", self,
            r, g, b, self.dt.rgbColor.a)
    end,

    getColorHSV = function(self)
        return self.dt.hsvColor.h, self.dt.hsvColor.s, self.dt.hsvColor.v
    end,

--[[
================================================================================
Alpha Management
================================================================================
]]
    setAlpha = function(self, a)
        self.dt.rgbColor.a = math_clamp(math_floor(a or 255), 0, 255)
        self:markDirty()
        self:triggerEvent("onDgsColorPickerSelect", self,
            self.dt.rgbColor.r, self.dt.rgbColor.g,
            self.dt.rgbColor.b, self.dt.rgbColor.a)
    end,

    getAlpha = function(self)
        return self.dt.rgbColor.a
    end,

    setShowAlpha = function(self, show)
        self.dt.showAlpha = show and true or false
        self:markDirty()
    end,

    isShowAlpha = function(self)
        return self.dt.showAlpha
    end,

    setShowPreview = function(self, show)
        self.dt.showPreview = show and true or false
        self:markDirty()
    end,

    isShowPreview = function(self)
        return self.dt.showPreview
    end,

    setShowHexLabel = function(self, show)
        self.dt.showHexLabel = show and true or false
        self:markDirty()
    end,

    isShowHexLabel = function(self)
        return self.dt.showHexLabel
    end,

--[[
================================================================================
Internal: Sync cursor positions from current HSV
================================================================================
]]
    _syncCursorsFromHSV = function(self)
        local hsv = self.dt.hsvColor
        -- SV cursor: x = saturation, y = 1 - value (inverted Y for display)
        self.dt.svCursor.x = hsv.s / 100
        self.dt.svCursor.y = 1 - hsv.v / 100
        -- Hue cursor: horizontal position
        self.dt.hueCursor = hsv.h / 360
    end,

--[[
================================================================================
Internal: Update HSV from SV cursor position
================================================================================
]]
    _updateFromSVCursor = function(self, nx, ny)
        nx = math_clamp(nx, 0, 1)
        ny = math_clamp(ny, 0, 1)
        self.dt.svCursor.x = nx
        self.dt.svCursor.y = ny

        self.dt.hsvColor.s = nx * 100
        self.dt.hsvColor.v = (1 - ny) * 100  -- Invert Y

        -- Sync RGB
        local hsv = self.dt.hsvColor
        local r, g, b = HSVToRGB(hsv.h, hsv.s, hsv.v)
        self.dt.rgbColor.r = r
        self.dt.rgbColor.g = g
        self.dt.rgbColor.b = b

        self:markDirty()
        self:triggerEvent("onDgsColorPickerSelect", self, r, g, b, self.dt.rgbColor.a)
    end,

--[[
================================================================================
Internal: Update HSV from hue cursor position
================================================================================
]]
    _updateFromHueCursor = function(self, nx)
        nx = math_clamp(nx, 0, 1)
        self.dt.hueCursor = nx

        self.dt.hsvColor.h = nx * 360

        -- Sync RGB
        local hsv = self.dt.hsvColor
        local r, g, b = HSVToRGB(hsv.h, hsv.s, hsv.v)
        self.dt.rgbColor.r = r
        self.dt.rgbColor.g = g
        self.dt.rgbColor.b = b

        self:markDirty()
        self:triggerEvent("onDgsColorPickerSelect", self, r, g, b, self.dt.rgbColor.a)
    end,

--[[
================================================================================
Mouse Hit Test (for interactive color picking)
================================================================================
]]
    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end

        local cache = self.dt.cache
        local pos = cache.position
        local size = cache.size

        if not pos or not size then return false end

        local absX, absY = pos.x, pos.y
        local sizeW, sizeH = size.w, size.h

        if mouseX >= absX and mouseX <= absX + sizeW and
           mouseY >= absY and mouseY <= absY + sizeH then
            return true
        end
        return false
    end,

--[[
================================================================================
Internal: Process mouse input for color picking
    Returns true if the click was handled by this picker.
================================================================================
]]
    processMouseInput = function(self, mouseX, mouseY, isDown)
        -- Convert to local coordinates
        local cache = self.dt.cache
        local lx = mouseX - cache.position.x
        local ly = mouseY - cache.position.y
        local w, h = cache.size.w, cache.size.h

        -- Check SV panel
        local sv = self.dt.svPanelRect
        local svX = sv.x * w
        local svY = sv.y * h
        local svW = sv.w * w
        local svH = sv.h * h

        if lx >= svX and lx <= svX + svW and
           ly >= svY and ly <= svY + svH then
            if isDown then
                self.dt.isInteracting = true
                self.dt.interactTarget = "sv"
                local nx = (lx - svX) / svW
                local ny = (ly - svY) / svH
                self:_updateFromSVCursor(nx, ny)
                return true
            elseif self.dt.isInteracting and self.dt.interactTarget == "sv" then
                self.dt.isInteracting = false
                self.dt.interactTarget = nil
                return true
            end
        end

        -- Check hue bar
        local hb = self.dt.hueBarRect
        local hbX = hb.x * w
        local hbY = hb.y * h
        local hbW = hb.w * w
        local hbH = hb.h * h

        if lx >= hbX and lx <= hbX + hbW and
           ly >= hbY and ly <= hbY + hbH then
            if isDown then
                self.dt.isInteracting = true
                self.dt.interactTarget = "hue"
                local nx = (lx - hbX) / hbW
                self:_updateFromHueCursor(nx)
                return true
            elseif self.dt.isInteracting and self.dt.interactTarget == "hue" then
                self.dt.isInteracting = false
                self.dt.interactTarget = nil
                return true
            end
        end

        return false
    end,

--[[
================================================================================
Internal: Draw hue bar (horizontal rainbow)
================================================================================
]]
    _drawHueBar = function(self, x, y, w, h)
        local segments = 120
        local segmentW = w / segments
        local postGUI = self.dt.postGUI

        for i = 0, segments - 1 do
            local hue = i / segments * 360
            local r, g, b = HSVToRGB(hue, 100, 100)
            dxDrawRectangle(
                x + i * segmentW, y,
                segmentW + 1, h,
                tocolor(r, g, b, 255),
                postGUI
            )
        end
    end,

--[[
================================================================================
Internal: Draw SV panel (saturation/value square for current hue)
================================================================================
]]
    _drawSVPanel = function(self, x, y, w, h)
        local hue = self.dt.hsvColor.h
        local segments = 40
        local postGUI = self.dt.postGUI

        local cellW = w / segments
        local cellH = h / segments

        for row = 0, segments - 1 do
            for col = 0, segments - 1 do
                local s = (col + 0.5) / segments * 100  -- Saturation: left(0) to right(100)
                local v = (segments - row - 0.5) / segments * 100  -- Value: top(100) to bottom(0)
                local r, g, b = HSVToRGB(hue, s, v)
                dxDrawRectangle(
                    x + col * cellW, y + row * cellH,
                    cellW + 1, cellH + 1,
                    tocolor(r, g, b, 255),
                    postGUI
                )
            end
        end
    end,

--[[
================================================================================
Update
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        -- Handle continuous mouse interaction (drag)
        if self.dt.isInteracting then
            local cx, cy = getCursorPosition()
            if cx and cy then
                -- Check if mouse is still down
                if not getKeyState("mouse1") then
                    self.dt.isInteracting = false
                    self.dt.interactTarget = nil
                else
                    self:processMouseInput(cx, cy, true)
                end
            end
        end
    end,

--[[
================================================================================
Render
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local ex, ey = cache.position.x, cache.position.y
        local ew, eh = cache.size.w, cache.size.h

        if ew <= 0 or eh <= 0 then return end

        local postGUI = self.dt.postGUI
        local rgb = self.dt.rgbColor

        -- Background
        dxDrawRectangle(ex, ey, ew, eh, tocolor(40, 40, 40, 200), postGUI)

        -- Draw SV panel
        local sv = self.dt.svPanelRect
        local svX = ex + sv.x * ew
        local svY = ey + sv.y * eh
        local svW = sv.w * ew
        local svH = sv.h * eh

        self:_drawSVPanel(svX, svY, svW, svH)

        -- Draw SV cursor
        local svCur = self.dt.svCursor
        local csX = svX + svCur.x * svW
        local csY = svY + svCur.y * svH
        local csR = math_max(3, svW * 0.02)
        -- Cursor ring (white inner, black outer)
        dxDrawRectangle(csX - csR, csY - 1, csR * 2, 3, tocolor(0, 0, 0, 255), postGUI)
        dxDrawRectangle(csX - 1, csY - csR, 3, csR * 2, tocolor(0, 0, 0, 255), postGUI)
        dxDrawRectangle(csX - csR + 1, csY, csR * 2 - 2, 1, tocolor(255, 255, 255, 255), postGUI)
        dxDrawRectangle(csX, csY - csR + 1, 1, csR * 2 - 2, tocolor(255, 255, 255, 255), postGUI)

        -- Draw hue bar
        local hb = self.dt.hueBarRect
        local hbX = ex + hb.x * ew
        local hbY = ey + hb.y * eh
        local hbW = hb.w * ew
        local hbH = hb.h * eh

        self:_drawHueBar(hbX, hbY, hbW, hbH)

        -- Draw hue cursor
        local hCurX = hbX + self.dt.hueCursor * hbW
        dxDrawRectangle(hCurX - 2, hbY, 5, hbH, tocolor(0, 0, 0, 255), postGUI)
        dxDrawRectangle(hCurX - 1, hbY, 3, hbH - 1, tocolor(255, 255, 255, 100), postGUI)

        -- Draw color preview
        if self.dt.showPreview then
            local pr = self.dt.previewRect
            local prX = ex + pr.x * ew
            local prY = ey + pr.y * eh
            local prW = pr.w * ew
            local prH = pr.h * eh

            -- Preview with checkerboard for alpha visualization
            if self.dt.showAlpha and rgb.a < 255 then
                local cs = 4  -- checker size
                for row = 0, math_floor(prH / cs) do
                    for col = 0, math_floor(prW / cs) do
                        local c = ((row + col) % 2 == 0) and
                            tocolor(200, 200, 200, 255) or tocolor(255, 255, 255, 255)
                        dxDrawRectangle(prX + col * cs, prY + row * cs, cs, cs, c, postGUI)
                    end
                end
            end

            dxDrawRectangle(prX, prY, prW, prH,
                tocolor(rgb.r, rgb.g, rgb.b, rgb.a), postGUI)

            -- Preview border
            dxDrawLine(prX, prY, prX + prW, prY, tocolor(255, 255, 255, 100), 1, postGUI)
            dxDrawLine(prX, prY, prX, prY + prH, tocolor(255, 255, 255, 100), 1, postGUI)
            dxDrawLine(prX + prW, prY, prX + prW, prY + prH, tocolor(0, 0, 0, 100), 1, postGUI)
            dxDrawLine(prX, prY + prH, prX + prW, prY + prH, tocolor(0, 0, 0, 100), 1, postGUI)
        end

        -- Draw hex label
        if self.dt.showHexLabel then
            local pr = self.dt.previewRect
            local labelX = ex + pr.x * ew
            local labelY = ey + (pr.y + pr.h + 0.03) * eh
            local hexStr = RGBToHex(rgb.r, rgb.g, rgb.b)
            dxDrawText(hexStr, labelX, labelY, labelX + pr.w * ew, labelY + 20,
                tocolor(220, 220, 220, 255), 0.8, "default", "left", "top",
                false, false, postGUI)

            -- RGB info
            local rgbStr = string.format("R:%d G:%d B:%d", rgb.r, rgb.g, rgb.b)
            dxDrawText(rgbStr, labelX, labelY + 20, labelX + pr.w * ew, labelY + 40,
                tocolor(180, 180, 180, 255), 0.7, "default", "left", "top",
                false, false, postGUI)
        end

    end,
}


-- Type marker: declares this component as a plugin (in the plugin/ directory), as opposed to core elements in core/.
-- Query at runtime with dgsIsPluginType(name) or instance:isPlugin().
dgsRegisterType("dgs-colorpicker", { plugin = true })

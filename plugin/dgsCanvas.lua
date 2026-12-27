--[[
================================================================================
DGS4 Canvas Element - dgsCanvas
================================================================================

Pixel-level drawing canvas using RenderTarget. Provides drawing primitives
(line, rect, circle, text, pixel) through Bresenham and rasterization algorithms.

Inheritance chain: dgsElement -> dgsElement2D -> dgsCanvas
]]

-- Localize MTA functions
local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection
local dxDrawRectangle = dxDrawRectangle
local dxSetRenderTarget = dxSetRenderTarget
local dxSetBlendMode = dxSetBlendMode
local dxGetBlendMode = dxGetBlendMode

-- @dgsLazy 首次调用 dgsCanvas 才加载
class "dgsCanvas" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsCanvas = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-canvas")

        x = x or 0
        y = y or 0
        w = w or 256
        h = h or 256

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Canvas-specific properties
        self.dt.canvasWidth = w
        self.dt.canvasHeight = h
        self.dt.renderTarget = nil
        self.dt.pixelBuffer = nil     -- flat table of colors: {r,g,b,a, r,g,b,a, ...}
        self.dt.autoUpdate = true     -- auto-update RT after each draw call
        self.dt.backgroundColor = tocolor(0, 0, 0, 0)
        self.dt.batchMode = false     -- if true, batch draw calls and update RT once

        -- Create RenderTarget and pixel buffer
        self:createRenderTarget(w, h)

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        if isElement(self.dt.renderTarget) then
            destroyElement(self.dt.renderTarget)
        end
        self.dt.renderTarget = nil
        self.dt.pixelBuffer = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
RenderTarget Management
================================================================================
]]
    createRenderTarget = function(self, w, h)
        if isElement(self.dt.renderTarget) then
            destroyElement(self.dt.renderTarget)
        end
        self.dt.renderTarget = dxCreateRenderTarget(w, h, true)
        self.dt.canvasWidth = w
        self.dt.canvasHeight = h

        -- Initialize pixel buffer (RGBA per pixel)
        local len = w * h * 4
        self.dt.pixelBuffer = {}
        for i = 1, len do
            self.dt.pixelBuffer[i] = 0
        end

        -- Clear RT
        self:clear()
    end,

    getRenderTarget = function(self)
        return self.dt.renderTarget
    end,

--[[
================================================================================
Canvas Size
================================================================================
]]
    setCanvasSize = function(self, w, h)
        if w <= 0 or h <= 0 then return false end
        self:setSize(w, h)
        self:createRenderTarget(w, h)
        self:markDirty()
        return true
    end,

    getCanvasSize = function(self)
        return self.dt.canvasWidth, self.dt.canvasHeight
    end,

--[[
================================================================================
Batch Mode
================================================================================
]]
    setBatchMode = function(self, enabled)
        self.dt.batchMode = enabled and true or false
        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
    end,

    getBatchMode = function(self)
        return self.dt.batchMode
    end,

--[[
================================================================================
Clear
================================================================================
]]
    clear = function(self, color)
        local buf = self.dt.pixelBuffer
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        local len = cw * ch * 4

        local cr, cg, cb, ca = 0, 0, 0, 0
        if color then
            cr, cg, cb, ca = getR(color), getG(color), getB(color), getA(color)
        end

        for i = 1, len, 4 do
            buf[i]     = cr
            buf[i + 1] = cg
            buf[i + 2] = cb
            buf[i + 3] = ca
        end

        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
        return true
    end,

--[[
================================================================================
Pixel Operations
================================================================================
]]
    setPixel = function(self, px, py, color)
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        if px < 0 or py < 0 or px >= cw or py >= ch then return false end

        local buf = self.dt.pixelBuffer
        local idx = (py * cw + px) * 4 + 1

        buf[idx]     = getR(color)
        buf[idx + 1] = getG(color)
        buf[idx + 2] = getB(color)
        buf[idx + 3] = getA(color)

        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
        return true
    end,

    setPixels = function(self, pixelTable)
        -- pixelTable: {{x, y, color}, {x, y, color}, ...}
        if type(pixelTable) ~= "table" then return false end

        local buf = self.dt.pixelBuffer
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight

        for _, p in ipairs(pixelTable) do
            local px, py, color = p[1], p[2], p[3]
            if px >= 0 and py >= 0 and px < cw and py < ch then
                local idx = (py * cw + px) * 4 + 1
                buf[idx]     = getR(color)
                buf[idx + 1] = getG(color)
                buf[idx + 2] = getB(color)
                buf[idx + 3] = getA(color)
            end
        end

        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
        return true
    end,

    getPixel = function(self, px, py)
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        if px < 0 or py < 0 or px >= cw or py >= ch then return false end

        local buf = self.dt.pixelBuffer
        local idx = (py * cw + px) * 4 + 1

        return tocolor(buf[idx], buf[idx + 1], buf[idx + 2], buf[idx + 3])
    end,

--[[
================================================================================
Draw Line (Bresenham Algorithm)
================================================================================
]]
    drawLine = function(self, x1, y1, x2, y2, color, thickness)
        thickness = thickness or 1
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        local buf = self.dt.pixelBuffer
        local r, g, b, a = getR(color), getG(color), getB(color), getA(color)

        -- Bresenham's line algorithm
        local dx = math.abs(x2 - x1)
        local dy = math.abs(y2 - y1)
        local sx = x1 < x2 and 1 or -1
        local sy = y1 < y2 and 1 or -1
        local err = dx - dy

        local cx, cy = math.floor(x1), math.floor(y1)
        local ex, ey = math.floor(x2), math.floor(y2)

        while true do
            -- Draw thickness (centered)
            local halfT = math.floor(thickness / 2)
            for ty = -halfT, halfT do
                for tx = -halfT, halfT do
                    local px, py = cx + tx, cy + ty
                    if px >= 0 and py >= 0 and px < cw and py < ch then
                        local idx = (py * cw + px) * 4 + 1
                        buf[idx]     = r
                        buf[idx + 1] = g
                        buf[idx + 2] = b
                        buf[idx + 3] = a
                    end
                end
            end

            if cx == ex and cy == ey then break end

            local e2 = 2 * err
            if e2 > -dy then
                err = err - dy
                cx = cx + sx
            end
            if e2 < dx then
                err = err + dx
                cy = cy + sy
            end
        end

        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
        return true
    end,

--[[
================================================================================
Draw Rectangle
================================================================================
]]
    drawRect = function(self, rx, ry, rw, rh, color, filled)
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        local buf = self.dt.pixelBuffer
        local r, g, b, a = getR(color), getG(color), getB(color), getA(color)

        local x1 = math.max(0, math.floor(rx))
        local y1 = math.max(0, math.floor(ry))
        local x2 = math.min(cw - 1, math.floor(rx + rw - 1))
        local y2 = math.min(ch - 1, math.floor(ry + rh - 1))

        if x1 > x2 or y1 > y2 then return false end

        if filled ~= false then
            -- Filled rectangle
            for py = y1, y2 do
                for px = x1, x2 do
                    local idx = (py * cw + px) * 4 + 1
                    buf[idx]     = r
                    buf[idx + 1] = g
                    buf[idx + 2] = b
                    buf[idx + 3] = a
                end
            end
        else
            -- Outline only
            for px = x1, x2 do
                -- Top edge
                local idxTop = (y1 * cw + px) * 4 + 1
                buf[idxTop]     = r; buf[idxTop + 1] = g
                buf[idxTop + 2] = b; buf[idxTop + 3] = a
                -- Bottom edge
                local idxBot = (y2 * cw + px) * 4 + 1
                buf[idxBot]     = r; buf[idxBot + 1] = g
                buf[idxBot + 2] = b; buf[idxBot + 3] = a
            end
            for py = y1, y2 do
                -- Left edge
                local idxLeft = (py * cw + x1) * 4 + 1
                buf[idxLeft]     = r; buf[idxLeft + 1] = g
                buf[idxLeft + 2] = b; buf[idxLeft + 3] = a
                -- Right edge
                local idxRight = (py * cw + x2) * 4 + 1
                buf[idxRight]     = r; buf[idxRight + 1] = g
                buf[idxRight + 2] = b; buf[idxRight + 3] = a
            end
        end

        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
        return true
    end,

--[[
================================================================================
Draw Circle (Midpoint Circle Algorithm)
================================================================================
]]
    drawCircle = function(self, cx, cy, radius, color, filled)
        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        local buf = self.dt.pixelBuffer
        local r, g, b, a = getR(color), getG(color), getB(color), getA(color)

        cx = math.floor(cx)
        cy = math.floor(cy)
        radius = math.floor(radius)

        if radius <= 0 then return false end

        local function setCirclePixel(px, py)
            if px >= 0 and py >= 0 and px < cw and py < ch then
                local idx = (py * cw + px) * 4 + 1
                buf[idx]     = r
                buf[idx + 1] = g
                buf[idx + 2] = b
                buf[idx + 3] = a
            end
        end

        if filled ~= false then
            -- Filled circle: draw horizontal lines for each y
            for dy = -radius, radius do
                local dx = math.floor(math.sqrt(radius * radius - dy * dy) + 0.5)
                for px = cx - dx, cx + dx do
                    setCirclePixel(px, cy + dy)
                end
            end
        else
            -- Outlined circle using midpoint algorithm
            local x = radius
            local y = 0
            local p = 1 - radius

            while x >= y do
                setCirclePixel(cx + x, cy + y)
                setCirclePixel(cx - x, cy + y)
                setCirclePixel(cx + x, cy - y)
                setCirclePixel(cx - x, cy - y)
                setCirclePixel(cx + y, cy + x)
                setCirclePixel(cx - y, cy + x)
                setCirclePixel(cx + y, cy - x)
                setCirclePixel(cx - y, cy - x)

                y = y + 1
                if p <= 0 then
                    p = p + 2 * y + 1
                else
                    x = x - 1
                    p = p + 2 * (y - x) + 1
                end
            end
        end

        if not self.dt.batchMode then
            self:updateRenderTarget()
        end
        return true
    end,

--[[
================================================================================
Draw Text
================================================================================
]]
    drawText = function(self, text, tx, ty, color, scaleX, scaleY, font)
        -- Use dxDrawText rendered to RT
        local rt = self.dt.renderTarget
        if not isElement(rt) then return false end

        scaleX = scaleX or 1
        scaleY = scaleY or 1
        font = font or "default"
        color = color or tocolor(255, 255, 255, 255)

        local oldBlend = dxGetBlendMode()
        local oldTarget = dxGetRenderTarget()

        dxSetBlendMode("blend")
        dxSetRenderTarget(rt, true)

        -- The RT already has the pixelBuffer rendered; draw text on top
        dxDrawText(text, tx, ty, tx + 1000, ty + 1000,
            color, scaleX, scaleY, font,
            "left", "top", false, false, false)

        dxSetRenderTarget(oldTarget)
        if oldBlend then dxSetBlendMode(oldBlend) end

        self:readRenderTargetToBuffer()
        return true
    end,

--[[
================================================================================
Update RenderTarget from Pixel Buffer
================================================================================
]]
    updateRenderTarget = function(self)
        local rt = self.dt.renderTarget
        if not isElement(rt) then return end

        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight
        local buf = self.dt.pixelBuffer

        -- Convert pixel buffer to a texture
        local pixels = dxConvertPixels(
            table.concat(buf),
            "rgba", cw, ch
        )

        if pixels then
            local oldBlend = dxGetBlendMode()
            local oldTarget = dxGetRenderTarget()

            dxSetBlendMode("overwrite")
            dxSetRenderTarget(rt, true)

            -- Draw the pixel data as a full-size image
            dxDrawImage(0, 0, cw, ch, pixels, 0, 0, 0, tocolor(255, 255, 255, 255), false)

            dxSetRenderTarget(oldTarget)
            if oldBlend then dxSetBlendMode(oldBlend) end

            if isElement(pixels) then
                destroyElement(pixels)
            end
        end

        self.dt.renderDirty = false
    end,

--[[
================================================================================
Read RenderTarget back to Pixel Buffer
================================================================================
]]
    readRenderTargetToBuffer = function(self)
        -- Note: dxGetTexturePixels may not be available in all MTA builds.
        -- The pixel buffer is the source of truth; RT is a visual cache.
        -- Use dxGetTexturePixels if available.
        if not dxGetTexturePixels then return end

        local rt = self.dt.renderTarget
        if not isElement(rt) then return end

        local cw = self.dt.canvasWidth
        local ch = self.dt.canvasHeight

        local pixels = dxGetTexturePixels(rt)
        if pixels then
            local buf = self.dt.pixelBuffer
            -- Unpack RGBA pixels back to buffer
            for i = 0, cw * ch - 1 do
                local pi = i * 4
                local bi = i * 4 + 1
                buf[bi]     = tonumber(pixels:sub(pi + 1, pi + 1)) or 0
                buf[bi + 1] = tonumber(pixels:sub(pi + 2, pi + 2)) or 0
                buf[bi + 2] = tonumber(pixels:sub(pi + 3, pi + 3)) or 0
                buf[bi + 3] = tonumber(pixels:sub(pi + 4, pi + 4)) or 0
            end
        end
    end,

--[[
================================================================================
Auto Update Control
================================================================================
]]
    setAutoUpdate = function(self, enabled)
        self.dt.autoUpdate = enabled and true or false
    end,

    getAutoUpdate = function(self)
        return self.dt.autoUpdate
    end,

--[[
================================================================================
Update
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        local cache = self.dt.cache
        local w, h = cache.size.w, cache.size.h

        -- If size changed, recreate RT
        if w ~= self.dt.canvasWidth or h ~= self.dt.canvasHeight then
            self:createRenderTarget(math.floor(w), math.floor(h))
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
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        if not (x and y and w and h) then return end

        local rt = self.dt.renderTarget
        if not isElement(rt) then return end

        -- Compute tint color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- Draw the RenderTarget as the canvas content
        dxDrawImage(x, y, w, h,
            rt, 0, 0, 0, color, self.dt.postGUI)

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-canvas", { plugin = true })

--[[
================================================================================
DGS4 进度条元素 - dgsProgressBar
================================================================================

进度条显示控件，支持水平和垂直方向。
进度值范围 0-100。
继承链：dgsElement → dgsElement2D → dgsProgressBar
]]

-- @dgsLazy 首次调用 dgsProgressBar 才加载
class "dgsProgressBar" { extends = {dgsElement2D},
    dgsProgressBar = function(self, parent, x, y, w, h, progress)
        -- 调用父类初始化
        dgsElement2D.dgsElement2D(self, "dgs-progressbar")

        x = x or 0
        y = y or 0
        w = w or 200
        h = h or 20

        -- 核心数据
        self.dt.progress = math.clamp(progress or 0, 0, 100)
        self.dt.progressReverse = false
        self.dt.map = {0, 100}                  -- 进度映射范围

        -- 样式
        self.dt.style = "normal-horizontal"     -- "normal-horizontal" or "normal-vertical"
        self.dt.indicatorMode = false           -- false=两段式, true=UV裁剪

        -- 颜色
        self.dt.bgColor = tocolor(5, 10, 20, 200)
        self.dt.indicatorColor = tocolor(80, 140, 210, 200)

        -- 图片
        self.dt.bgImage = nil
        self.dt.indicatorImage = nil

        -- 内边距: {horizontal, vertical}
        self.dt.padding = {2, 2}

        -- 环形样式专用（预留）
        self.dt.isClockwise = false
        self.dt.rotation = 0
        self.dt.radius = 0.2
        self.dt.thickness = 0.02
        self.dt.antiAliased = 0.005

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    -- 辅助函数: 应用透明度
    _applyAlpha = function(self, color)
        local r = getR(color)
        local g = getG(color)
        local b = getB(color)
        local a = math.floor(getA(color) * self.dt.transparent)
        return tocolor(r, g, b, a)
    end,

--[[
================================================================================
进度管理
================================================================================
]]
    setProgress = function(self, progress)
        progress = math.clamp(progress or 0, 0, 100)
        if self.dt.progress ~= progress then
            local oldProgress = self.dt.progress
            self.dt.progress = progress
            self:markDirty()
            self:triggerEvent("onDgsStateChange", progress, oldProgress)
        end
    end,
    getProgress = function(self)
        return self.dt.progress
    end,

    setProgressReverse = function(self, reverse)
        self.dt.progressReverse = reverse and true or false
        self:markDirty()
    end,
    getProgressReverse = function(self)
        return self.dt.progressReverse
    end,

--[[
================================================================================
样式管理
================================================================================
]]
    setStyle = function(self, style)
        if style == "normal-horizontal" or style == "normal-vertical" then
            self.dt.style = style
            self:markDirty()
        end
    end,
    getStyle = function(self)
        return self.dt.style
    end,

    setIndicatorMode = function(self, mode)
        self.dt.indicatorMode = mode and true or false
        self:markDirty()
    end,
    getIndicatorMode = function(self)
        return self.dt.indicatorMode
    end,

--[[
================================================================================
颜色管理
================================================================================
]]
    setBackgroundColor = function(self, color)
        self.dt.bgColor = color
        self:markDirty()
    end,
    getBackgroundColor = function(self)
        return self.dt.bgColor
    end,

    setIndicatorColor = function(self, color)
        self.dt.indicatorColor = color
        self:markDirty()
    end,
    getIndicatorColor = function(self)
        return self.dt.indicatorColor
    end,

--[[
================================================================================
图片管理
================================================================================
]]
    setBackgroundImage = function(self, image)
        self.dt.bgImage = image
        self:markDirty()
    end,
    getBackgroundImage = function(self)
        return self.dt.bgImage
    end,

    setIndicatorImage = function(self, image)
        self.dt.indicatorImage = image
        self:markDirty()
    end,
    getIndicatorImage = function(self)
        return self.dt.indicatorImage
    end,

--[[
================================================================================
内边距管理
================================================================================
]]
    setPadding = function(self, horizontal, vertical)
        self.dt.padding = {
            horizontal or self.dt.padding[1] or 2,
            vertical or self.dt.padding[2] or 2
        }
        self:markDirty()
    end,
    getPadding = function(self)
        return self.dt.padding[1], self.dt.padding[2]
    end,

--[[
================================================================================
进度映射
================================================================================
]]
    setMap = function(self, minVal, maxVal)
        self.dt.map = {minVal or 0, maxVal or 100}
        self:markDirty()
    end,
    getMap = function(self)
        return self.dt.map[1], self.dt.map[2]
    end,

--[[
================================================================================
更新与渲染
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
    end,

    render = function(self)
        if not self:isVisible() then return end
        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        local bgColor = self:_applyAlpha(self.dt.bgColor)
        local bgImage = self.dt.bgImage
        local indicatorImage = self.dt.indicatorImage
        local indicatorColor = self.dt.indicatorColor

        -- 指示器颜色可能为 {color1, color2} 双色数组
        if type(indicatorColor) == "table" then
            indicatorColor = {
                self:_applyAlpha(indicatorColor[1] or tocolor(255,255,255,255)),
                self:_applyAlpha(indicatorColor[2] or tocolor(255,255,255,255))
            }
        else
            indicatorColor = self:_applyAlpha(indicatorColor)
        end

        local padding = self.dt.padding
        local progress = self.dt.progress * 0.01  -- 0-1
        if self.dt.progressReverse then
            progress = 1 - progress
        end

        if self.dt.style == "normal-horizontal" then
            -- 水平进度条
            local iX = x + padding[1]
            local iY = y + padding[2]
            local iW = w - padding[1] * 2
            local iH = h - padding[2] * 2
            local fillW = iW * progress

            -- 背景
            if bgImage then
                dxDrawImage(x, y, w, h, bgImage, 0, 0, 0, bgColor, self.dt.postGUI)
            else
                dxDrawRectangle(x, y, w, h, bgColor, self.dt.postGUI)
            end

            -- 指示器 (前景)
            if indicatorImage then
                if type(indicatorImage) == "table" then
                    -- 双图片模式: [1]=完成段, [2]=未完成段
                    if self.dt.indicatorMode then
                        -- UV 裁剪模式
                        local matW, matH = 0, 0
                        if indicatorImage[1] then
                            matW, matH = dxGetMaterialSize(indicatorImage[1])
                        end
                        if indicatorImage[1] then
                            dxDrawImageSection(iX, iY, fillW, iH,
                                0, 0, matW * progress, matH,
                                indicatorImage[1], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                                self.dt.postGUI)
                        end
                        if indicatorImage[2] then
                            local matW2, matH2 = dxGetMaterialSize(indicatorImage[2])
                            dxDrawImageSection(iX + fillW, iY, iW - fillW, iH,
                                matW2 * progress, 0, matW2 * (1 - progress), matH2,
                                indicatorImage[2], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[2] or indicatorColor,
                                self.dt.postGUI)
                        end
                    else
                        -- 两段式
                        if indicatorImage[1] then
                            dxDrawImage(iX, iY, fillW, iH, indicatorImage[1], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                                self.dt.postGUI)
                        end
                        if indicatorImage[2] then
                            dxDrawImage(iX + fillW, iY, iW - fillW, iH, indicatorImage[2], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[2] or indicatorColor,
                                self.dt.postGUI)
                        end
                    end
                else
                    -- 单图片模式
                    if self.dt.indicatorMode then
                        local matW, matH = dxGetMaterialSize(indicatorImage)
                        dxDrawImageSection(iX, iY, fillW, iH,
                            0, 0, matW * progress, matH,
                            indicatorImage, 0, 0, 0,
                            type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                            self.dt.postGUI)
                    else
                        dxDrawImage(iX, iY, fillW, iH, indicatorImage, 0, 0, 0,
                            type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                            self.dt.postGUI)
                    end
                end
            else
                -- 纯色前景
                if type(indicatorColor) == "table" then
                    dxDrawRectangle(iX, iY, fillW, iH, indicatorColor[1], self.dt.postGUI)
                    local remainW = iW - fillW
                    if remainW > 0 then
                        dxDrawRectangle(iX + fillW, iY, remainW, iH, indicatorColor[2], self.dt.postGUI)
                    end
                else
                    dxDrawRectangle(iX, iY, fillW, iH, indicatorColor, self.dt.postGUI)
                end
            end

        elseif self.dt.style == "normal-vertical" then
            -- 垂直进度条（从底部向上填充）
            local iX = x + padding[1]
            local iY = y + padding[2]
            local iW = w - padding[1] * 2
            local iH = h - padding[2] * 2
            local fillH = iH * progress
            local fillY = iY + iH - fillH  -- 底部对齐

            -- 背景
            if bgImage then
                dxDrawImage(x, y, w, h, bgImage, 0, 0, 0, bgColor, self.dt.postGUI)
            else
                dxDrawRectangle(x, y, w, h, bgColor, self.dt.postGUI)
            end

            -- 指示器 (前景)
            if indicatorImage then
                if type(indicatorImage) == "table" then
                    if self.dt.indicatorMode then
                        local matW, matH = 0, 0
                        if indicatorImage[1] then
                            matW, matH = dxGetMaterialSize(indicatorImage[1])
                        end
                        if indicatorImage[1] then
                            dxDrawImageSection(iX, fillY, iW, fillH,
                                0, matH * (1 - progress), matW, matH * progress,
                                indicatorImage[1], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                                self.dt.postGUI)
                        end
                        if indicatorImage[2] then
                            local matW2, matH2 = dxGetMaterialSize(indicatorImage[2])
                            dxDrawImageSection(iX, iY, iW, iH - fillH,
                                0, 0, matW2, matH2 * (1 - progress),
                                indicatorImage[2], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[2] or indicatorColor,
                                self.dt.postGUI)
                        end
                    else
                        if indicatorImage[1] then
                            dxDrawImage(iX, fillY, iW, fillH, indicatorImage[1], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                                self.dt.postGUI)
                        end
                        if indicatorImage[2] then
                            dxDrawImage(iX, iY, iW, iH - fillH, indicatorImage[2], 0, 0, 0,
                                type(indicatorColor) == "table" and indicatorColor[2] or indicatorColor,
                                self.dt.postGUI)
                        end
                    end
                else
                    if self.dt.indicatorMode then
                        local matW, matH = dxGetMaterialSize(indicatorImage)
                        dxDrawImageSection(iX, fillY, iW, fillH,
                            0, matH * (1 - progress), matW, matH * progress,
                            indicatorImage, 0, 0, 0,
                            type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                            self.dt.postGUI)
                    else
                        dxDrawImage(iX, fillY, iW, fillH, indicatorImage, 0, 0, 0,
                            type(indicatorColor) == "table" and indicatorColor[1] or indicatorColor,
                            self.dt.postGUI)
                    end
                end
            else
                if type(indicatorColor) == "table" then
                    dxDrawRectangle(iX, fillY, iW, fillH, indicatorColor[1], self.dt.postGUI)
                    local remainH = iH - fillH
                    if remainH > 0 then
                        dxDrawRectangle(iX, iY, iW, remainH, indicatorColor[2], self.dt.postGUI)
                    end
                else
                    dxDrawRectangle(iX, fillY, iW, fillH, indicatorColor, self.dt.postGUI)
                end
            end
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

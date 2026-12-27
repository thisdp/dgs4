--[[
================================================================================
DGS4 滚动面板元素 - dgsScrollPane
================================================================================

带滚动条的容器面板。包含垂直和水平两个子 dgsScrollBar。
子元素超出面板边界时可通过滚动条滚动查看。

继承链：dgsElement → dgsElement2D → dgsScrollPane
类型名: "dgs-scrollpane"

关键设计：
  - scrollBarState: {vertical, horizontal} (true=强制显示, false=强制隐藏, nil=自动)
  - 内容区域 = 元素尺寸 - 滚动条占用空间
  - 自动检测内容是否超出可视区域来决定滚动条显隐
  - 通过调整子元素 dt.position 实现滚动位移
================================================================================
]]

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsScrollPane" { extends = {dgsElement2D},
--[[
================================================================================
构造函数
================================================================================
]]
    dgsScrollPane = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-scrollpane")

        x = x or 0
        y = y or 0
        w = w or 300
        h = h or 200

        -- 滚动条配置
        self.dt.scrollBarThick = 16
        self.dt.scrollBarState = {nil, nil}          -- {vertical, horizontal}: true=强制显示, false=强制隐藏, nil=自动
        self.dt.scrollBarAlignment = {"right", "bottom"}  -- {水平方向对齐, 垂直方向对齐}
        self.dt.moveHardness = {0.15, 0.9}           -- {慢速(滚轮), 快速(拖动)} lerp系数

        -- 内容区域配置
        self.dt.padding = {0, 0, false}              -- {x, y, isRelative}
        self.dt.minViewSize = {0, 0, false}          -- {w, h, isRelative}: 最小内容区域
        self.dt.overflow = "auto"                    -- "scroll"=始终显示, "hidden"=隐藏滚动, "auto"=自动

        -- 外观
        self.dt.bgColor = nil                        -- 背景色
        self.dt.bgImage = nil                        -- 背景图

        -- 内部状态
        self.dt._scrollBarV = nil
        self.dt._scrollBarH = nil
        self.dt._contentWidth = 0                    -- 内容总宽度(相对坐标)
        self.dt._contentHeight = 0                   -- 内容总高度(相对坐标)
        self.dt._scrollOffsetX = 0                   -- 当前水平滚动偏移(像素)
        self.dt._scrollOffsetY = 0                   -- 当前垂直滚动偏移(像素)
        self.dt._targetOffsetX = 0                   -- 目标水平偏移(用于平滑滚动)
        self.dt._targetOffsetY = 0                   -- 目标垂直偏移(用于平滑滚动)
        self.dt._childOrigins = {}                   -- {[child] = {x=原始dt.pos.x, y=原始dt.pos.y}} 子元素原始位置
        self.dt._prevScrollPosV = 0                  -- 上一帧垂直滚动条位置
        self.dt._prevScrollPosH = 0                  -- 上一帧水平滚动条位置
        self.dt._configPending = true                -- 需要在render时配置滚动条

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)

        -- 创建垂直滚动条
        local sbV = dgsScrollBar(nil, 0, 0, self.dt.scrollBarThick, h, false)
        sbV:setParent(self)
        self.dt._scrollBarV = sbV

        -- 创建水平滚动条
        local sbH = dgsScrollBar(nil, 0, 0, w, self.dt.scrollBarThick, true)
        sbH:setParent(self)
        self.dt._scrollBarH = sbH

        -- 监听滚动条位置变化
        sbV:addEventListener("onDgsScroll", function(newPos, oldPos)
            if self:isValid() then
                self:markDirty()
                self.dt._configPending = true
            end
        end)
        sbH:addEventListener("onDgsScroll", function(newPos, oldPos)
            if self:isValid() then
                self:markDirty()
                self.dt._configPending = true
            end
        end)

        -- 初始隐藏滚动条
        sbV:setVisible(false)
        sbH:setVisible(false)

        return self
    end,

--[[
================================================================================
属性 Getter/Setter
================================================================================
]]

    setScrollBarThick = function(self, thick)
        self.dt.scrollBarThick = tonumber(thick) or 16
        self.dt._configPending = true
        self:markDirty()
        return true
    end,
    getScrollBarThick = function(self)
        return self.dt.scrollBarThick
    end,

    setScrollBarState = function(self, vertical, horizontal)
        self.dt.scrollBarState = {vertical, horizontal}
        self.dt._configPending = true
        self:markDirty()
        return true
    end,
    getScrollBarState = function(self)
        return self.dt.scrollBarState[1], self.dt.scrollBarState[2]
    end,

    setScrollPosition = function(self, vertical, horizontal)
        local sbv = self.dt._scrollBarV
        local sbh = self.dt._scrollBarH
        if vertical and sbv then sbv:setScrollPosition(vertical) end
        if horizontal and sbh then sbh:setScrollPosition(horizontal) end
        return true
    end,
    getScrollPosition = function(self)
        local v = self.dt._scrollBarV
        local h = self.dt._scrollBarH
        return (v and v:getScrollPosition() or 0), (h and h:getScrollPosition() or 0)
    end,

    getScrollBar = function(self)
        return self.dt._scrollBarV, self.dt._scrollBarH
    end,

    setOverflow = function(self, mode)
        if mode == "scroll" or mode == "hidden" or mode == "auto" then
            self.dt.overflow = mode
            self.dt._configPending = true
            self:markDirty()
            return true
        end
        return false
    end,
    getOverflow = function(self)
        return self.dt.overflow
    end,

    setBackgroundColor = function(self, color)
        self.dt.bgColor = color
        self:markDirty()
        return true
    end,
    getBackgroundColor = function(self)
        return self.dt.bgColor
    end,

    setBackgroundImage = function(self, image)
        self.dt.bgImage = image
        self:markDirty()
        return true
    end,
    getBackgroundImage = function(self)
        return self.dt.bgImage
    end,

    setMoveHardness = function(self, slow, fast)
        self.dt.moveHardness = {slow or 0.15, fast or 0.9}
        return true
    end,
    getMoveHardness = function(self)
        return self.dt.moveHardness[1], self.dt.moveHardness[2]
    end,

    setPadding = function(self, x, y, relative)
        self.dt.padding = {x or 0, y or 0, relative or false}
        self.dt._configPending = true
        self:markDirty()
        return true
    end,
    getPadding = function(self)
        return self.dt.padding[1], self.dt.padding[2], self.dt.padding[3]
    end,

    setScrollBarAlignment = function(self, horizontal, vertical)
        if horizontal == "left" or horizontal == "right" then
            self.dt.scrollBarAlignment[1] = horizontal
        end
        if vertical == "top" or vertical == "bottom" then
            self.dt.scrollBarAlignment[2] = vertical
        end
        self.dt._configPending = true
        self:markDirty()
        return true
    end,
    getScrollBarAlignment = function(self)
        return self.dt.scrollBarAlignment[1], self.dt.scrollBarAlignment[2]
    end,

--[[
================================================================================
内部方法
================================================================================
]]

    -- 配置滚动条: 位置/大小/滑块长度/显隐
    _configScrollBars = function(self)
        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h

        local sbv = self.dt._scrollBarV
        local sbh = self.dt._scrollBarH
        if not sbv or not sbh then return end
        if not sbv:isValid() or not sbh:isValid() then return end

        local scbThick = self.dt.scrollBarThick
        local overflow = self.dt.overflow
        local forceState = self.dt.scrollBarState
        local align = self.dt.scrollBarAlignment

        -- 解析 minViewSize 和 padding
        local minViewW = self.dt.minViewSize[3] and self.dt.minViewSize[1] * w or self.dt.minViewSize[1]
        local minViewH = self.dt.minViewSize[3] and self.dt.minViewSize[2] * h or self.dt.minViewSize[2]
        local padX = self.dt.padding[3] and self.dt.padding[1] * w or self.dt.padding[1]
        local padY = self.dt.padding[3] and self.dt.padding[2] * h or self.dt.padding[2]

        -- 计算内容边界(含padding和minViewSize)
        local contentW = math.max(self.dt._contentWidth + padX * 2, minViewW)
        local contentH = math.max(self.dt._contentHeight + padY * 2, minViewH)

        -- 判断滚动条是否应该显示
        local showV, showH
        if overflow == "scroll" then
            showV, showH = true, true
        elseif overflow == "hidden" then
            showV, showH = false, false
        else  -- "auto"
            -- 垂直: 内容高度超出容器高度时显示
            -- 水平: 内容宽度超出容器宽度时显示
            -- 但当其中一个方向显示后,会占用另一方向的空间,需要二次判断
            showV = (contentH > h)
            showH = (contentW > w)

            -- 二次判断: 如果垂直显示,占用水平空间; 如果水平显示,占用垂直空间
            if showV and not showH then
                if contentW > w - scbThick then showH = true end
            elseif showH and not showV then
                if contentH > h - scbThick then showV = true end
            end
        end

        -- 强制状态覆盖
        if forceState[1] ~= nil then showV = forceState[1] end
        if forceState[2] ~= nil then showH = forceState[2] end

        -- 计算滚动条占据的空间
        local scbThickV = showV and scbThick or 0
        local scbThickH = showH and scbThick or 0

        -- 可见区域尺寸(减去滚动条厚度)
        local viewW = w - scbThickV
        local viewH = h - scbThickH

        -- 设置滚动条可见性
        sbv:setVisible(showV)
        sbh:setVisible(showH)

        if showV then
            -- 垂直滚动条位置
            if align[1] == "left" then
                sbv:setPosition(0, 0)
            else  -- "right"
                -- 相对位置: 滚动条在右侧
                sbv.dt.position.x = w - scbThick
                sbv.dt.position.y = 0
            end
            sbv:setSize(scbThick, viewH)

            -- 计算滑块长度(相对于可视区域)
            if contentH > 0 then
                local cursorRatio = viewH / contentH
                if cursorRatio > 1 then cursorRatio = 1 end
                -- 限制最大0.95, 保证最小可拖动
                if cursorRatio > 0.95 then cursorRatio = 0.95 end
                sbv.dt.cursorLength = {cursorRatio, true}
            end

            -- 设置滚动倍率(使滚轮滚动一致)
            local scrollRange = contentH - viewH
            if scrollRange > 0 then
                local multiplier = 60 / scrollRange  -- 每次滚轮滚动60像素
                sbv.dt.multiplier = {multiplier, true}
            end
        end

        if showH then
            -- 水平滚动条位置
            if align[2] == "top" then
                sbh:setPosition(0, 0)
            else  -- "bottom"
                sbh.dt.position.x = 0
                sbh.dt.position.y = h - scbThick
            end
            sbh:setSize(viewW, scbThick)

            if contentW > 0 then
                local cursorRatio = viewW / contentW
                if cursorRatio > 1 then cursorRatio = 1 end
                if cursorRatio > 0.95 then cursorRatio = 0.95 end
                sbh.dt.cursorLength = {cursorRatio, true}
            end

            local scrollRange = contentW - viewW
            if scrollRange > 0 then
                local multiplier = 60 / scrollRange
                sbh.dt.multiplier = {multiplier, true}
            end
        end

        -- 存储可视区域信息
        self.dt._viewW = viewW
        self.dt._viewH = viewH
        self.dt._contentW = contentW
        self.dt._contentH = contentH
    end,

    -- 计算滚动偏移(含平滑插值)
    _calcScrollOffset = function(self)
        local c = self.dt.cache
        local contentW = self.dt._contentW or c.size.w
        local contentH = self.dt._contentH or c.size.h
        local viewW = self.dt._viewW or c.size.w
        local viewH = self.dt._viewH or c.size.h

        local sbv = self.dt._scrollBarV
        local sbh = self.dt._scrollBarH

        -- 计算目标偏移(从滚动条位置推导)
        local targetX = 0
        local targetY = 0

        if sbh and sbh:isValid() and sbh:isVisible() then
            local scrollRange = contentW - viewW
            if scrollRange > 0 then
                targetX = -(scrollRange * sbh:getScrollPosition() / 100)
            end
        end

        if sbv and sbv:isValid() and sbv:isVisible() then
            local scrollRange = contentH - viewH
            if scrollRange > 0 then
                targetY = -(scrollRange * sbv:getScrollPosition() / 100)
            end
        end

        self.dt._targetOffsetX = targetX
        self.dt._targetOffsetY = targetY

        -- 平滑插值(lerp)
        local mh = self.dt.moveHardness
        local curX = self.dt._scrollOffsetX
        local curY = self.dt._scrollOffsetY

        -- 检测滚动条是否处于"快速"模式(拖动)或"慢速"模式(滚轮)
        -- 如果差值较大, 使用快速硬度; 否则使用慢速硬度
        local hx = (math.abs(targetX - curX) > 2) and mh[2] or mh[1]
        local hy = (math.abs(targetY - curY) > 2) and mh[2] or mh[1]

        local newX = curX + (targetX - curX) * hx
        local newY = curY + (targetY - curY) * hy

        -- 如果接近目标(< 1px), 直接对齐
        if math.abs(targetX - newX) < 0.5 then newX = targetX end
        if math.abs(targetY - newY) < 0.5 then newY = targetY end

        -- 偏移量不能为正(不能滚出内容区域)
        if newX > 0 then newX = 0 end
        if newY > 0 then newY = 0 end

        self.dt._scrollOffsetX = newX
        self.dt._scrollOffsetY = newY
    end,

--[[
================================================================================
更新与渲染
================================================================================
]]

    update = function(self)
        dgsElement2D.update(self)
        local c = self.dt.cache

        -- Step 1: 计算内容总大小(遍历子元素, 排除滚动条)
        local maxW, maxH = 0, 0
        if self.children then
            for _, child in ipairs(self.children) do
                if child ~= self.dt._scrollBarV and child ~= self.dt._scrollBarH then
                    if child:isValid() and child:isVisible() then
                        local cc = child.dt.cache
                        -- 子元素在scrollpane内的相对位置
                        local relX = child.dt.position.x
                        local relY = child.dt.position.y
                        local childRight = relX + (cc.size.w or 0)
                        local childBottom = relY + (cc.size.h or 0)
                        if childRight > maxW then maxW = childRight end
                        if childBottom > maxH then maxH = childBottom end
                    end
                end
            end
        end
        self.dt._contentWidth = maxW
        self.dt._contentHeight = maxH

        -- Step 2: 配置滚动条(显隐/位置/大小/滑块长度)
        if self.dt._configPending then
            self:_configScrollBars()
            self.dt._configPending = false
        end

        -- Step 3: 计算滚动偏移(含平滑插值)
        self:_calcScrollOffset()

        local offsetX = self.dt._scrollOffsetX
        local offsetY = self.dt._scrollOffsetY

        -- Step 4: 更新和调整子元素位置(应用滚动偏移)
        -- 使用child origin追踪: 记录每个子元素第一次出现时的原始位置
        -- 然后每帧设置 = 原始位置 + 滚动偏移
        local activeChildren = {}
        if self.children then
            for _, child in ipairs(self.children) do
                if child ~= self.dt._scrollBarV and child ~= self.dt._scrollBarH then
                    if child:isValid() then
                        activeChildren[child] = true
                        local origins = self.dt._childOrigins
                        if not origins[child] then
                            -- 首次记录原始位置
                            origins[child] = {
                                x = child.dt.position.x,
                                y = child.dt.position.y
                            }
                        end

                        local origin = origins[child]
                        local newRelX = origin.x + offsetX
                        local newRelY = origin.y + offsetY

                        -- 更新子元素的相对位置
                        if child.dt.position.x ~= newRelX or child.dt.position.y ~= newRelY then
                            child.dt.position.x = newRelX
                            child.dt.position.y = newRelY

                            -- 立即更新子元素的缓存位置, 避免等待下一帧update
                            child.dt.cache.position.x = c.position.x + newRelX
                            child.dt.cache.position.y = c.position.y + newRelY
                            child.dt.cache.size.w = child:resolveValue(child.dt.size.w, c.size.w, "w")
                            child.dt.cache.size.h = child:resolveValue(child.dt.size.h, c.size.h, "h")
                        end
                    end
                end
            end
        end

        -- 清理已不存在的子元素的origin记录
        for child, _ in pairs(self.dt._childOrigins) do
            if not activeChildren[child] then
                self.dt._childOrigins[child] = nil
            end
        end

        -- 更新滚动条自身的缓存(它们也需要正确的绝对位置)
        local sbv = self.dt._scrollBarV
        local sbh = self.dt._scrollBarH
        if sbv and sbv:isValid() then
            sbv.dt.cache.position.x = c.position.x + sbv.dt.position.x
            sbv.dt.cache.position.y = c.position.y + sbv.dt.position.y
            sbv.dt.cache.size.w = sbv:resolveValue(sbv.dt.size.w, c.size.w, "w")
            sbv.dt.cache.size.h = sbv:resolveValue(sbv.dt.size.h, c.size.h, "h")
        end
        if sbh and sbh:isValid() then
            sbh.dt.cache.position.x = c.position.x + sbh.dt.position.x
            sbh.dt.cache.position.y = c.position.y + sbh.dt.position.y
            sbh.dt.cache.size.w = sbh:resolveValue(sbh.dt.size.w, c.size.w, "w")
            sbh.dt.cache.size.h = sbh:resolveValue(sbh.dt.size.h, c.size.h, "h")
        end
    end,

    render = function(self)
        if not self:isVisible() then return end
        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h

        -- 绘制背景
        if self.dt.bgColor then
            local r = getR(self.dt.bgColor)
            local g = getG(self.dt.bgColor)
            local b = getB(self.dt.bgColor)
            local a = math.floor(getA(self.dt.bgColor) * self.dt.transparent)
            local bgColor = tocolor(r, g, b, a)

            if self.dt.bgImage then
                dxDrawImage(x, y, w, h, self.dt.bgImage, 0, 0, 0, bgColor, self.dt.postGUI)
            else
                dxDrawRectangle(x, y, w, h, bgColor, self.dt.postGUI)
            end
        end

        -- 滚动条由 DGS4 中央渲染循环的 dgsRenderElement 遍历 children 进行绘制
        -- 因为滚动条已正确设置了 dt.position 和 dt.cache, 它们会在正确位置渲染
        -- 内容子元素也由中央循环渲染, 且位置已在 update() 中被调整为含滚动偏移

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
销毁
================================================================================
]]
    destroy = function(self)
        -- 子滚动条会随父类destroy递归销毁(self.children中包含它们)
        -- 清理origin缓存
        self.dt._childOrigins = {}
        return dgsElement2D.destroy(self)
    end,
}

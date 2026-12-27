--[[
================================================================================
DGS4 布局管理器元素 - dgsLayout
================================================================================

自动排列子元素的位置和大小。

继承链: dgsElement -> dgsElement2D -> dgsLayout
类型名: "dgs-layout"

支持的布局类型:
  - "horizontal": 水平排列
  - "vertical":   垂直排列
  - "grid":       网格排列
  - "absolute":   绝对定位(保留子元素原有位置)

特性:
  - 间距控制 (gap)
  - 边距 (padding)
  - 尺寸模式: fixed/auto/fill
  - 对齐方式: start/center/end/stretch
  - 子元素权重 (flex-grow)
  - 支持百分比大小 (如 "50%")
  - update() 中自动计算并应用子元素位置

================================================================================
]]

class "dgsLayout" { extends = {dgsElement2D},
--[[
================================================================================
构造函数
================================================================================
]]
    dgsLayout = function(self, parent, x, y, w, h, layoutType)
        dgsElement2D.dgsElement2D(self, "dgs-layout")

        x = x or 0
        y = y or 0
        w = w or 300
        h = h or 200

        self.dt.position = {x = x, y = y}
        self.dt.size = {w = w, h = h}

        -- 布局类型: "horizontal" / "vertical" / "grid" / "absolute"
        self.dt.layoutType = layoutType or "vertical"

        -- 间距: 子元素之间的间隙
        self.dt.gap = 5

        -- 边距: 内容区域的内边距 {left, top, right, bottom}
        self.dt.padding = {0, 0, 0, 0}

        -- 尺寸模式: "fixed"-固定大小 / "auto"-自动计算(根据子元素) / "fill"-填充可用空间
        self.dt.sizeMode = "fixed"

        -- 水平/垂直对齐: "start" / "center" / "end" / "stretch"
        self.dt.alignment = {horizontal = "start", vertical = "start"}

        -- 网格列数(仅 grid 布局)
        self.dt.columns = 3

        -- 子元素权重表: {[child] = weight} 用于 flex-grow 剩余空间分配
        self.dt.childWeights = {}

        -- CSS flex 语义（layoutType == "flex" 时生效）
        --   direction: row / row-reverse / column / column-reverse
        --   justify:   flex-start / center / flex-end / space-between / space-around / space-evenly
        --   align:     flex-start / center / flex-end / stretch
        self.dt.flex = {
            direction = "row",
            justify = "flex-start",
            align = "stretch",
        }

        -- 子元素原始位置存储: {[child] = {x, y, w, h}} 用于 absolute 布局
        self.dt._childOrigins = {}

        -- 自动更新开关
        self.dt.autoUpdate = true

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)

        return self
    end,

--[[
================================================================================
布局属性
================================================================================
]]

    setLayoutType = function(self, layoutType)
        -- CSS flex 方向名：直接切到 flex 模式
        if layoutType == "row" or layoutType == "row-reverse"
           or layoutType == "column" or layoutType == "column-reverse" then
            return self:setFlexDirection(layoutType)
        end
        if layoutType == "horizontal" or layoutType == "vertical" or
           layoutType == "grid" or layoutType == "absolute" or layoutType == "flex" then
            self.dt.layoutType = layoutType
            self:markDirty()
            return true
        end
        return false
    end,
    getLayoutType = function(self)
        return self.dt.layoutType
    end,

--[[
================================================================================
CSS flex 语义
================================================================================
]]
    setFlexDirection = function(self, direction)
        local map = {
            row = "row", ["row-reverse"] = "row-reverse",
            column = "column", ["column-reverse"] = "column-reverse",
            -- 老名字兼容
            horizontal = "row", vertical = "column",
        }
        local dir = map[direction]
        if not dir then return false end
        self.dt.flex.direction = dir
        self.dt.layoutType = "flex"
        self:markDirty()
        return true
    end,
    getFlexDirection = function(self)
        return self.dt.flex.direction
    end,

    -- justifyContent：主轴剩余空间的分配方式
    setJustifyContent = function(self, justify)
        local map = {
            ["flex-start"] = "flex-start", ["start"] = "flex-start",
            center = "center",
            ["flex-end"] = "flex-end", ["end"] = "flex-end",
            ["space-between"] = "space-between",
            ["space-around"] = "space-around",
            ["space-evenly"] = "space-evenly",
        }
        local j = map[justify]
        if not j then return false end
        self.dt.flex.justify = j
        self.dt.layoutType = "flex"
        self:markDirty()
        return true
    end,
    getJustifyContent = function(self)
        return self.dt.flex.justify
    end,

    -- alignItems：交叉轴对齐（stretch 会把子元素拉满交叉轴）
    setAlignItems = function(self, align)
        local map = {
            ["flex-start"] = "flex-start", ["start"] = "flex-start",
            center = "center",
            ["flex-end"] = "flex-end", ["end"] = "flex-end",
            stretch = "stretch",
        }
        local a = map[align]
        if not a then return false end
        self.dt.flex.align = a
        self.dt.layoutType = "flex"
        self:markDirty()
        return true
    end,
    getAlignItems = function(self)
        return self.dt.flex.align
    end,

    setGap = function(self, gap)
        self.dt.gap = tonumber(gap) or 5
        self:markDirty()
        return true
    end,
    getGap = function(self)
        return self.dt.gap
    end,

    setPadding = function(self, left, top, right, bottom)
        self.dt.padding = {
            tonumber(left) or 0,
            tonumber(top) or 0,
            tonumber(right) or 0,
            tonumber(bottom) or 0
        }
        self:markDirty()
        return true
    end,
    getPadding = function(self)
        local p = self.dt.padding
        return p[1], p[2], p[3], p[4]
    end,

    setSizeMode = function(self, mode)
        if mode == "fixed" or mode == "auto" or mode == "fill" then
            self.dt.sizeMode = mode
            self:markDirty()
            return true
        end
        return false
    end,
    getSizeMode = function(self)
        return self.dt.sizeMode
    end,

    setHorizontalAlignment = function(self, align)
        if align == "start" or align == "center" or align == "end" or align == "stretch" then
            self.dt.alignment.horizontal = align
            self:markDirty()
            return true
        end
        return false
    end,
    getHorizontalAlignment = function(self)
        return self.dt.alignment.horizontal
    end,

    setVerticalAlignment = function(self, align)
        if align == "start" or align == "center" or align == "end" or align == "stretch" then
            self.dt.alignment.vertical = align
            self:markDirty()
            return true
        end
        return false
    end,
    getVerticalAlignment = function(self)
        return self.dt.alignment.vertical
    end,

    setAlignment = function(self, hAlign, vAlign)
        if hAlign then self:setHorizontalAlignment(hAlign) end
        if vAlign then self:setVerticalAlignment(vAlign) end
        return true
    end,

    setColumns = function(self, columns)
        self.dt.columns = math.max(1, tonumber(columns) or 3)
        self:markDirty()
        return true
    end,
    getColumns = function(self)
        return self.dt.columns
    end,

    -- 设置子元素权重(类似CSS flex-grow)
    setChildWeight = function(self, child, weight)
        if not child or not child:isValid() then return false end
        if self.dt.layoutType == "absolute" then return false end  -- absolute布局不支持权重

        self.dt.childWeights[child] = tonumber(weight) or 0
        self:markDirty()
        return true
    end,
    getChildWeight = function(self, child)
        return self.dt.childWeights[child] or 0
    end,

    setAutoUpdate = function(self, enabled)
        self.dt.autoUpdate = enabled and true or false
        return true
    end,
    getAutoUpdate = function(self)
        return self.dt.autoUpdate
    end,

--[[
================================================================================
更新逻辑 - 核心布局计算
================================================================================
]]

    update = function(self)
        dgsElement2D.update(self)
        if not self.dt.autoUpdate then return end

        local c = self.dt.cache
        local layoutW = c.size.w
        local layoutH = c.size.h
        local padding = self.dt.padding
        local gap = self.dt.gap
        local layoutType = self.dt.layoutType
        local hAlign = self.dt.alignment.horizontal
        local vAlign = self.dt.alignment.vertical

        -- 计算内容可用区域
        local contentX = padding[1]
        local contentY = padding[2]
        local contentW = layoutW - padding[1] - padding[3]
        local contentH = layoutH - padding[2] - padding[4]

        -- 过滤有效且参与布局的子元素
        local validChildren = {}
        if self.children then
            for _, child in ipairs(self.children) do
                if child:isValid() then
                    table.insert(validChildren, child)
                end
            end
        end

        if #validChildren == 0 then return end

        if layoutType == "absolute" then
            -- 绝对定位: 保留子元素原有位置(首次记录origin)
            self:_updateAbsolute(validChildren, c, contentX, contentY)
        elseif layoutType == "flex" then
            self:_updateFlex(validChildren, c, contentX, contentY, contentW, contentH, gap)
        elseif layoutType == "grid" then
            self:_updateGrid(validChildren, c, contentX, contentY, contentW, contentH, gap)
        elseif layoutType == "horizontal" then
            self:_updateHorizontal(validChildren, c, contentX, contentY, contentW, contentH, gap, hAlign, vAlign)
        elseif layoutType == "vertical" then
            self:_updateVertical(validChildren, c, contentX, contentY, contentW, contentH, gap, hAlign, vAlign)
        end

        -- 清理已销毁子元素的origin记录
        local activeChildren = {}
        for _, child in ipairs(validChildren) do
            activeChildren[child] = true
        end
        for child, _ in pairs(self.dt._childOrigins) do
            if not activeChildren[child] then
                self.dt._childOrigins[child] = nil
                self.dt.childWeights[child] = nil
            end
        end
    end,

--[[
================================================================================
内部: 绝对定位
================================================================================
]]

    _updateAbsolute = function(self, children, cache, contentX, contentY)
        for _, child in ipairs(children) do
            local origins = self.dt._childOrigins
            if not origins[child] then
                origins[child] = {
                    x = child.dt.position.x,
                    y = child.dt.position.y
                }
            end

            local origin = origins[child]
            -- 绝对定位: 保持原始偏移,但加上布局边距
            child.dt.cache.position.x = cache.position.x + contentX + origin.x
            child.dt.cache.position.y = cache.position.y + contentY + origin.y
            child.dt.cache.size.w = child:resolveValue(child.dt.size.w, cache.size.w, "w")
            child.dt.cache.size.h = child:resolveValue(child.dt.size.h, cache.size.h, "h")
        end
    end,

--[[
================================================================================
内部: CSS flex 布局
================================================================================

主轴 = direction（row/column），交叉轴自动取另一条。
  · justify  控制主轴起点与剩余空间（space-* 直接变成额外间距）
  · align    控制交叉轴位置，stretch 拉满交叉轴
  · gap      主轴子元素间距
  · childWeights（flex-grow）分配主轴剩余空间

reverse 只是把"放置顺序"反过来，不改变起始边（CSS 的 row-reverse 语义）。
]]

    _updateFlex = function(self, children, cache, contentX, contentY, contentW, contentH, gap)
        local flex = self.dt.flex
        local dir = flex.direction
        local isRow = (dir == "row" or dir == "row-reverse")
        local reverse = (dir == "row-reverse" or dir == "column-reverse")

        local contentMain = isRow and contentW or contentH
        local contentCross = isRow and contentH or contentW

        -- 1. 解析尺寸 + flex-grow 权重
        local infos = {}
        local fixedMain, totalWeight = 0, 0

        for _, child in ipairs(children) do
            local w = child:resolveValue(child.dt.size.w, contentW, "w")
            local h = child:resolveValue(child.dt.size.h, contentH, "h")
            local weight = self.dt.childWeights[child] or 0
            local main = isRow and w or h

            if weight > 0 then
                totalWeight = totalWeight + weight
            else
                fixedMain = fixedMain + main
            end

            infos[#infos + 1] = { child = child, w = w, h = h, weight = weight, main = main }
        end

        local gapTotal = gap * (#infos - 1)
        if gapTotal < 0 then gapTotal = 0 end

        -- 2. 剩余主轴空间分给 flex-grow
        local remaining = contentMain - fixedMain - gapTotal
        if remaining < 0 then remaining = 0 end

        if totalWeight > 0 then
            for _, info in ipairs(infos) do
                if info.weight > 0 then
                    local grown = remaining * (info.weight / totalWeight)
                    info.main = grown
                    if isRow then info.w = grown else info.h = grown end
                end
            end
            remaining = 0
        end

        -- 3. 主轴总长 / 剩余空白
        local usedMain = gapTotal
        for _, info in ipairs(infos) do usedMain = usedMain + info.main end
        local free = contentMain - usedMain
        if free < 0 then free = 0 end

        local startOffset, extraGap = 0, 0
        local justify = flex.justify
        if justify == "center" then
            startOffset = free / 2
        elseif justify == "flex-end" then
            startOffset = free
        elseif justify == "space-between" then
            if #infos > 1 then extraGap = free / (#infos - 1) end
        elseif justify == "space-around" then
            if #infos > 0 then
                local unit = free / #infos
                startOffset, extraGap = unit / 2, unit
            end
        elseif justify == "space-evenly" then
            if #infos > 0 then
                local unit = free / (#infos + 1)
                startOffset, extraGap = unit, unit
            end
        end

        -- 4. 放置顺序（row-reverse / column-reverse）
        local order = infos
        if reverse then
            order = {}
            for i = #infos, 1, -1 do order[#order + 1] = infos[i] end
        end

        local align = flex.align
        local cursor = startOffset
        local origins = self.dt._childOrigins

        for _, info in ipairs(order) do
            local child = info.child

            local crossSize = isRow and info.h or info.w
            if align == "stretch" then crossSize = contentCross end

            local crossPos = 0
            if align == "center" then
                crossPos = (contentCross - crossSize) / 2
            elseif align == "flex-end" then
                crossPos = contentCross - crossSize
            end

            local cx, cy, cw, ch
            if isRow then
                cx, cy = contentX + cursor, contentY + crossPos
                cw, ch = info.main, crossSize
            else
                cx, cy = contentX + crossPos, contentY + cursor
                cw, ch = crossSize, info.main
            end

            child.dt.cache.position.x = cache.position.x + cx
            child.dt.cache.position.y = cache.position.y + cy
            child.dt.cache.size.w = cw
            child.dt.cache.size.h = ch

            if not origins[child] then origins[child] = { x = 0, y = 0 } end
            origins[child].x = cx - contentX
            origins[child].y = cy - contentY

            cursor = cursor + info.main + gap + extraGap
        end
    end,

--[[
================================================================================
内部: 水平布局
================================================================================
]]

    _updateHorizontal = function(self, children, cache, contentX, contentY, contentW, contentH, gap, hAlign, vAlign)
        -- 先计算所有子元素的目标尺寸
        local fixedTotalW = 0
        local totalWeight = 0
        local childSizes = {}

        for _, child in ipairs(children) do
            local cw = child:resolveValue(child.dt.size.w, contentW, "w")
            local ch = child:resolveValue(child.dt.size.h, contentH, "h")

            local weight = self.dt.childWeights[child] or 0
            if weight > 0 then
                totalWeight = totalWeight + weight
            else
                fixedTotalW = fixedTotalW + cw
            end
            childSizes[child] = {w = cw, h = ch, weight = weight}
        end

        -- 计算剩余可分配宽度
        local gapTotal = gap * (#children - 1)
        local remainingW = contentW - fixedTotalW - gapTotal
        if remainingW < 0 then remainingW = 0 end

        -- 分配剩余空间给有权重的子元素
        if totalWeight > 0 then
            for _, child in ipairs(children) do
                local info = childSizes[child]
                if info.weight > 0 then
                    info.w = (remainingW * (info.weight / totalWeight))
                end
            end
            remainingW = 0  -- 已全部分配
        end

        -- 计算总宽度
        local totalW = gapTotal
        for _, child in ipairs(children) do
            totalW = totalW + childSizes[child].w
        end

        -- 水平起始位置(根据对齐)
        local startX = contentX
        if hAlign == "center" then
            startX = contentX + (contentW - totalW) / 2
        elseif hAlign == "end" then
            startX = contentX + contentW - totalW
        end

        -- 应用位置
        local curX = startX
        for _, child in ipairs(children) do
            local info = childSizes[child]
            local childH = info.h
            if vAlign == "stretch" then
                childH = contentH
            end

            -- 垂直位置(根据对齐)
            local childY = contentY
            if vAlign == "center" then
                childY = contentY + (contentH - childH) / 2
            elseif vAlign == "end" then
                childY = contentY + contentH - childH
            end

            child.dt.cache.position.x = cache.position.x + curX
            child.dt.cache.position.y = cache.position.y + childY
            child.dt.cache.size.w = info.w
            child.dt.cache.size.h = childH

            -- 保存原始位置(用于下次布局参考)
            local origins = self.dt._childOrigins
            if not origins[child] then
                origins[child] = {x = child.dt.position.x, y = child.dt.position.y}
            end
            origins[child].x = curX - contentX
            origins[child].y = childY - contentY

            curX = curX + info.w + gap
        end
    end,

--[[
================================================================================
内部: 垂直布局
================================================================================
]]

    _updateVertical = function(self, children, cache, contentX, contentY, contentW, contentH, gap, hAlign, vAlign)
        -- 先计算所有子元素的目标尺寸
        local fixedTotalH = 0
        local totalWeight = 0
        local childSizes = {}

        for _, child in ipairs(children) do
            local cw = child:resolveValue(child.dt.size.w, contentW, "w")
            local ch = child:resolveValue(child.dt.size.h, contentH, "h")

            local weight = self.dt.childWeights[child] or 0
            if weight > 0 then
                totalWeight = totalWeight + weight
            else
                fixedTotalH = fixedTotalH + ch
            end
            childSizes[child] = {w = cw, h = ch, weight = weight}
        end

        -- 计算剩余可分配高度
        local gapTotal = gap * (#children - 1)
        local remainingH = contentH - fixedTotalH - gapTotal
        if remainingH < 0 then remainingH = 0 end

        -- 分配剩余空间给有权重的子元素
        if totalWeight > 0 then
            for _, child in ipairs(children) do
                local info = childSizes[child]
                if info.weight > 0 then
                    info.h = (remainingH * (info.weight / totalWeight))
                end
            end
            remainingH = 0
        end

        -- 计算总高度
        local totalH = gapTotal
        for _, child in ipairs(children) do
            totalH = totalH + childSizes[child].h
        end

        -- 垂直起始位置(根据对齐)
        local startY = contentY
        if vAlign == "center" then
            startY = contentY + (contentH - totalH) / 2
        elseif vAlign == "end" then
            startY = contentY + contentH - totalH
        end

        -- 应用位置
        local curY = startY
        for _, child in ipairs(children) do
            local info = childSizes[child]
            local childW = info.w
            if hAlign == "stretch" then
                childW = contentW
            end

            -- 水平位置(根据对齐)
            local childX = contentX
            if hAlign == "center" then
                childX = contentX + (contentW - childW) / 2
            elseif hAlign == "end" then
                childX = contentX + contentW - childW
            end

            child.dt.cache.position.x = cache.position.x + childX
            child.dt.cache.position.y = cache.position.y + curY
            child.dt.cache.size.w = childW
            child.dt.cache.size.h = info.h

            -- 保存原始位置
            local origins = self.dt._childOrigins
            if not origins[child] then
                origins[child] = {x = child.dt.position.x, y = child.dt.position.y}
            end
            origins[child].x = childX - contentX
            origins[child].y = curY - contentY

            curY = curY + info.h + gap
        end
    end,

--[[
================================================================================
内部: 网格布局
================================================================================
]]

    _updateGrid = function(self, children, cache, contentX, contentY, contentW, contentH, gap)
        local cols = self.dt.columns
        if cols < 1 then cols = 1 end
        local rows = math.ceil(#children / cols)
        if rows < 1 then rows = 1 end

        -- 计算每个单元格尺寸
        local gapW = gap * (cols - 1)
        local gapH = gap * (rows - 1)
        local cellW = (contentW - gapW) / cols
        local cellH = (contentH - gapH) / rows

        local hAlign = self.dt.alignment.horizontal
        local vAlign = self.dt.alignment.vertical

        for i, child in ipairs(children) do
            local col = (i - 1) % cols
            local row = math.floor((i - 1) / cols)

            local childW = child:resolveValue(child.dt.size.w, cellW, "w")
            local childH = child:resolveValue(child.dt.size.h, cellH, "h")

            -- 单元格起始位置
            local cellX = contentX + col * (cellW + gap)
            local cellY = contentY + row * (cellH + gap)

            -- 子元素在单元格内的对齐
            local childX = cellX
            local childY = cellY

            if hAlign == "center" then
                childX = cellX + (cellW - childW) / 2
            elseif hAlign == "end" then
                childX = cellX + cellW - childW
            elseif hAlign == "stretch" then
                childW = cellW
            end

            if vAlign == "center" then
                childY = cellY + (cellH - childH) / 2
            elseif vAlign == "end" then
                childY = cellY + cellH - childH
            elseif vAlign == "stretch" then
                childH = cellH
            end

            child.dt.cache.position.x = cache.position.x + childX
            child.dt.cache.position.y = cache.position.y + childY
            child.dt.cache.size.w = childW
            child.dt.cache.size.h = childH

            -- 保存原始位置
            local origins = self.dt._childOrigins
            if not origins[child] then
                origins[child] = {x = child.dt.position.x, y = child.dt.position.y}
            end
            origins[child].x = childX - contentX
            origins[child].y = childY - contentY
        end
    end,

--[[
================================================================================
渲染 - Layout本身不绘制任何内容,是纯布局容器
================================================================================
]]

    render = function(self)
        -- Layout不绘制任何视觉内容。
        -- 子元素由中央渲染循环(dgsRenderElement)独立渲染。
        if not self:isVisible() then return end
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
销毁
================================================================================
]]

    destroy = function(self)
        self.dt._childOrigins = {}
        self.dt.childWeights = {}
        return dgsElement2D.destroy(self)
    end,
}

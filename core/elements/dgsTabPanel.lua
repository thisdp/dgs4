--[[
================================================================================
DGS4 标签页面板元素 - dgsTabPanel
================================================================================

标签页面板容器。管理多个标签页,每个标签页可包含不同的子元素。
标签栏在顶部水平排列,内容区域显示当前激活标签的子元素。

继承链: dgsElement -> dgsElement2D -> dgsTabPanel
类型名: "dgs-tabpanel"

特性:
  - 标签栏渲染在顶部,支持水平滚动(标签太多时)
  - 标签管理: addTab/removeTab/setActiveTab/getActiveTab
  - 标签图标支持(可选)
  - 点击标签切换
  - 触发 onDgsTabSelect 事件

================================================================================
]]

-- Localize MTA dx functions
local dxDrawText = dxDrawText
local dxDrawRectangle = dxDrawRectangle
local dxDrawImage = dxDrawImage
local dxGetTextWidth = dxGetTextWidth
local dxGetFontHeight = dxGetFontHeight

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsTabPanel" { extends = {dgsElement2D},
--[[
================================================================================
构造函数
================================================================================
]]
    dgsTabPanel = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-tabpanel")

        x = x or 0
        y = y or 0
        w = w or 300
        h = h or 200

        self.dt.position = {x = x, y = y}
        self.dt.size = {w = w, h = h}

        -- 标签列表: {{text, icon, _childSet}}
        self.dt.tabs = {}
        self.dt.activeTab = 0                     -- 当前激活的标签索引(1-based), 0 = 无

        -- 标签栏尺寸
        self.dt.tabHeight = 28                    -- 标签栏高度
        self.dt.tabMinWidth = 40                  -- 标签最小宽度
        self.dt.tabMaxWidth = 200                 -- 标签最大宽度
        self.dt.tabPadding = 8                    -- 标签文字水平内边距

        -- 标签间距与偏移
        self.dt.tabGap = 2                        -- 标签之间的间隙
        self.dt.tabOffset = 0                     -- 标签起始偏移
        self.dt.scrollOffset = 0                  -- 水平滚动偏移

        -- 颜色
        self.dt.tabColor = tocolor(60, 63, 70, 255)           -- 标签普通态背景色
        self.dt.tabColorSelected = tocolor(80, 83, 90, 255)   -- 标签选中态背景色
        self.dt.tabColorHover = tocolor(70, 73, 80, 255)      -- 标签悬停态背景色
        self.dt.tabTextColor = tocolor(200, 200, 200, 255)    -- 标签文字色
        self.dt.tabTextColorSelected = tocolor(255, 255, 255, 255)  -- 选中标签文字色
        self.dt.tabTextColorHover = tocolor(230, 230, 230, 255)     -- 悬停标签文字色
        self.dt.contentBgColor = tocolor(54, 57, 64, 255)     -- 内容区背景色

        -- 文字样式
        self.dt.font = "default"
        self.dt.textScale = 1

        -- 内部状态
        self.dt._hoveredTab = 0                   -- 当前鼠标悬停的tab索引, 0=none
        self.dt._tabWidths = {}                   -- 缓存各标签宽度
        self.dt._totalTabWidth = 0                -- 标签总宽度(含间距)
        self.dt._scrollDragActive = false         -- 是否正在拖拽滚动
        self.dt._lastMouseX = 0                   -- 上一帧鼠标X
        self.dt._pendingChildren = {}             -- 待分配到激活标签的子元素

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)

        return self
    end,

--[[
================================================================================
标签管理
================================================================================
]]

    -- 添加标签。返回标签索引(1-based)
    addTab = function(self, text, icon)
        local tab = {
            text = text or "",
            icon = icon or nil,
            _childSet = {},  -- {[child] = true} 关联到此标签的子元素
        }
        table.insert(self.dt.tabs, tab)

        -- 如果之前没有激活的标签,激活第一个
        if self.dt.activeTab == 0 then
            self.dt.activeTab = 1
        end

        self:markDirty()
        return #self.dt.tabs
    end,

    -- 移除指定标签及其关联的子元素
    removeTab = function(self, index)
        if not self.dt.tabs[index] then return false end

        local tab = self.dt.tabs[index]

        -- 销毁该标签的子元素
        for child, _ in pairs(tab._childSet) do
            if child:isValid() then
                child:destroy()
            end
        end

        -- 调整后续标签的索引
        table.remove(self.dt.tabs, index)

        -- 调整激活标签索引
        if self.dt.activeTab == index then
            if #self.dt.tabs > 0 then
                self.dt.activeTab = math.min(index, #self.dt.tabs)
            else
                self.dt.activeTab = 0
            end
        elseif self.dt.activeTab > index then
            self.dt.activeTab = self.dt.activeTab - 1
        end

        self:markDirty()
        return true
    end,

    -- 设置激活标签
    setActiveTab = function(self, index)
        if index < 1 or index > #self.dt.tabs then return false end
        if self.dt.activeTab == index then return true end

        local oldIndex = self.dt.activeTab
        self.dt.activeTab = index
        self:markDirty()

        -- 触发事件
        self:triggerEvent("onDgsTabSelect", index, oldIndex)
        return true
    end,

    -- 获取当前激活标签索引
    getActiveTab = function(self)
        return self.dt.activeTab
    end,

    -- 获取标签数量
    getTabCount = function(self)
        return #self.dt.tabs
    end,

    -- 设置标签文本
    setTabText = function(self, index, text)
        if not self.dt.tabs[index] then return false end
        self.dt.tabs[index].text = text or ""
        self:markDirty()
        return true
    end,

    -- 获取标签文本
    getTabText = function(self, index)
        if not self.dt.tabs[index] then return nil end
        return self.dt.tabs[index].text
    end,

    -- 设置标签图标
    setTabIcon = function(self, index, icon)
        if not self.dt.tabs[index] then return false end
        self.dt.tabs[index].icon = icon
        self:markDirty()
        return true
    end,

    -- 将子元素添加到指定标签
    addChildToTab = function(self, tabIndex, child)
        if not self.dt.tabs[tabIndex] then return false end
        if not child or not child:isValid() then return false end

        local tab = self.dt.tabs[tabIndex]
        tab._childSet[child] = true

        -- 设为自身子元素(继承父类父子关系)
        if child.parent ~= self then
            child:setParent(self)
        end

        self:markDirty()
        return true
    end,

--[[
================================================================================
标签栏样式属性
================================================================================
]]

    setTabHeight = function(self, height)
        self.dt.tabHeight = tonumber(height) or 28
        self:markDirty()
        return true
    end,
    getTabHeight = function(self)
        return self.dt.tabHeight
    end,

    setTabMinWidth = function(self, width)
        self.dt.tabMinWidth = tonumber(width) or 40
        self:markDirty()
        return true
    end,
    getTabMinWidth = function(self)
        return self.dt.tabMinWidth
    end,

    setTabMaxWidth = function(self, width)
        self.dt.tabMaxWidth = tonumber(width) or 200
        self:markDirty()
        return true
    end,
    getTabMaxWidth = function(self)
        return self.dt.tabMaxWidth
    end,

    setTabPadding = function(self, padding)
        self.dt.tabPadding = tonumber(padding) or 8
        self:markDirty()
        return true
    end,
    getTabPadding = function(self)
        return self.dt.tabPadding
    end,

    setTabGap = function(self, gap)
        self.dt.tabGap = tonumber(gap) or 2
        self:markDirty()
        return true
    end,
    getTabGap = function(self)
        return self.dt.tabGap
    end,

    setFont = function(self, font)
        self.dt.font = font or "default"
        self:markDirty()
        return true
    end,
    getFont = function(self)
        return self.dt.font
    end,

    setTextScale = function(self, scale)
        self.dt.textScale = tonumber(scale) or 1
        self:markDirty()
        return true
    end,
    getTextScale = function(self)
        return self.dt.textScale
    end,

--[[
================================================================================
颜色属性
================================================================================
]]

    setTabColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.tabColor = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.tabColor = r
        end
        self:markDirty()
        return true
    end,
    getTabColor = function(self) return self.dt.tabColor end,

    setTabColorSelected = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.tabColorSelected = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.tabColorSelected = r
        end
        self:markDirty()
        return true
    end,
    getTabColorSelected = function(self) return self.dt.tabColorSelected end,

    setTabColorHover = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.tabColorHover = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.tabColorHover = r
        end
        self:markDirty()
        return true
    end,
    getTabColorHover = function(self) return self.dt.tabColorHover end,

    setTabTextColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.tabTextColor = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.tabTextColor = r
        end
        self:markDirty()
        return true
    end,
    getTabTextColor = function(self) return self.dt.tabTextColor end,

    setTabTextColorSelected = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.tabTextColorSelected = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.tabTextColorSelected = r
        end
        self:markDirty()
        return true
    end,
    getTabTextColorSelected = function(self) return self.dt.tabTextColorSelected end,

    setTabTextColorHover = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.tabTextColorHover = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.tabTextColorHover = r
        end
        self:markDirty()
        return true
    end,
    getTabTextColorHover = function(self) return self.dt.tabTextColorHover end,

    setContentBgColor = function(self, r, g, b, a)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            self.dt.contentBgColor = tocolor(r, g, b, a or 255)
        elseif type(r) == "number" and g == nil then
            self.dt.contentBgColor = r
        end
        self:markDirty()
        return true
    end,
    getContentBgColor = function(self) return self.dt.contentBgColor end,

--[[
================================================================================
更新逻辑
================================================================================
]]

    update = function(self)
        dgsElement2D.update(self)
        local c = self.dt.cache
        local th = self.dt.tabHeight

        -- Step 1: 将新加入的子元素分配到激活标签
        if self.children and self.dt.activeTab > 0 then
            local activeTab = self.dt.tabs[self.dt.activeTab]
            for _, child in ipairs(self.children) do
                if child:isValid() then
                    -- 检查是否已属于某个标签
                    local assigned = false
                    for _, tab in ipairs(self.dt.tabs) do
                        if tab._childSet[child] then
                            assigned = true
                            break
                        end
                    end
                    if not assigned then
                        activeTab._childSet[child] = true
                    end
                end
            end
        end

        -- Step 2: 计算各标签宽度
        self.dt._tabWidths = {}
        self.dt._totalTabWidth = 0
        local font = self.dt.font
        local scale = self.dt.textScale
        local pad = self.dt.tabPadding
        local minW = self.dt.tabMinWidth
        local maxW = self.dt.tabMaxWidth
        local gap = self.dt.tabGap

        for i, tab in ipairs(self.dt.tabs) do
            local iconWidth = 0
            if tab.icon then
                iconWidth = th - 4  -- 图标高度约为标签栏高度-4
            end
            local textWidth = dxGetTextWidth(tab.text, scale, font) or 40
            local tw = textWidth + iconWidth + pad * 2
            if tw < minW then tw = minW end
            if tw > maxW then tw = maxW end
            self.dt._tabWidths[i] = tw
            if i > 1 then
                self.dt._totalTabWidth = self.dt._totalTabWidth + gap
            end
            self.dt._totalTabWidth = self.dt._totalTabWidth + tw
        end

        -- Step 3: 管理子元素可见性 & 调整激活标签子元素位置
        for i, tab in ipairs(self.dt.tabs) do
            local isActive = (i == self.dt.activeTab)
            for child, _ in pairs(tab._childSet) do
                if child:isValid() then
                    if child.dt.visible ~= isActive then
                        child.dt.visible = isActive
                    end
                    if isActive then
                        -- 子元素相对于内容区定位: Y偏移为tabHeight
                        local childX, childY = child:getPosition()
                        child.dt.cache.position.x = c.position.x + (childX or 0)
                        child.dt.cache.position.y = c.position.y + th + (childY or 0)
                        child.dt.cache.size.w = child:resolveValue(child.dt.size.w, c.size.w, "w")
                        child.dt.cache.size.h = child:resolveValue(child.dt.size.h, c.size.h - th, "h")
                    end
                end
            end
        end

        -- 清理已销毁子元素的引用
        for _, tab in ipairs(self.dt.tabs) do
            for child, _ in pairs(tab._childSet) do
                if not child:isValid() then
                    tab._childSet[child] = nil
                end
            end
        end
    end,

--[[
================================================================================
渲染
================================================================================
]]

    render = function(self)
        if not self:isVisible() then return end
        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        local th = self.dt.tabHeight

        -- 绘制内容区背景
        local bg = self.dt.contentBgColor
        local bgR = getR(bg)
        local bgG = getG(bg)
        local bgB = getB(bg)
        local bgA = math.floor(getA(bg) * self.dt.transparent)
        dxDrawRectangle(x, y + th, w, h - th, tocolor(bgR, bgG, bgB, bgA), self.dt.postGUI)

        -- 绘制标签栏
        local font = self.dt.font
        local scale = self.dt.textScale
        local pad = self.dt.tabPadding
        local gap = self.dt.tabGap
        local tw = self.dt._tabWidths
        local totalW = self.dt._totalTabWidth

        -- 计算滚动偏移钳制
        local scrollOffset = self.dt.scrollOffset
        local maxScroll = math.max(0, totalW - w)
        if maxScroll > 0 then
            if scrollOffset < 0 then scrollOffset = 0 end
            if scrollOffset > maxScroll then scrollOffset = maxScroll end
            self.dt.scrollOffset = scrollOffset
        else
            self.dt.scrollOffset = 0
            scrollOffset = 0
        end

        local tabX = x + self.dt.tabOffset - scrollOffset

        for i, tab in ipairs(self.dt.tabs) do
            local tabWidth = tw[i] or 60

            -- 仅绘制可见区域内的标签(性能优化)
            if tabX + tabWidth >= x and tabX <= x + w then
                -- 选择颜色
                local color
                local textColor
                if i == self.dt.activeTab then
                    color = self.dt.tabColorSelected
                    textColor = self.dt.tabTextColorSelected
                elseif i == self.dt._hoveredTab then
                    color = self.dt.tabColorHover
                    textColor = self.dt.tabTextColorHover
                else
                    color = self.dt.tabColor
                    textColor = self.dt.tabTextColor
                end

                -- 应用透明度
                local tr = self.dt.transparent
                local cr = getR(color)
                local cg = getG(color)
                local cb = getB(color)
                local ca = math.floor(getA(color) * tr)
                local tcr = getR(textColor)
                local tcg = getG(textColor)
                local tcb = getB(textColor)
                local tca = math.floor(getA(textColor) * tr)

                -- 绘制标签背景
                dxDrawRectangle(tabX, y, tabWidth, th, tocolor(cr, cg, cb, ca), self.dt.postGUI)

                -- 绘制图标(如有)
                local textStartX = tabX + pad
                if tab.icon then
                    local iconSize = th - 4
                    local iconY = y + 2
                    dxDrawImage(tabX + pad, iconY, iconSize, iconSize, tab.icon, 0, 0, 0,
                        tocolor(255, 255, 255, ca), self.dt.postGUI)
                    textStartX = tabX + pad + iconSize + 4
                end

                -- 绘制标签文字
                local textEndX = textStartX + tabWidth - pad * 2
                if tab.icon then
                    textEndX = tabX + tabWidth - pad
                end
                dxDrawText(tab.text,
                    textStartX, y,
                    textEndX, y + th,
                    tocolor(tcr, tcg, tcb, tca),
                    scale, scale, font,
                    "left", "center",
                    true, false, self.dt.postGUI,
                    false, false, 0, 0, 0)
            end

            tabX = tabX + tabWidth + gap
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
命中测试 - 检测标签点击
================================================================================
]]

    isHit = function(self, mouseX, mouseY)
        -- 先调用父类矩形命中检测
        local baseHit = dgsElement2D.isHit(self, mouseX, mouseY)
        if not baseHit then return false end

        -- 检查是否点击在标签栏区域内,执行标签切换
        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w = c.size.w
        local th = self.dt.tabHeight

        if mouseY >= y and mouseY <= y + th then
            -- 计算点击了哪个标签
            local tabX = x + self.dt.tabOffset - self.dt.scrollOffset
            for i, tab in ipairs(self.dt.tabs) do
                local tabWidth = self.dt._tabWidths[i] or 60
                if mouseX >= tabX and mouseX <= tabX + tabWidth then
                    self:setActiveTab(i)
                    break
                end
                tabX = tabX + tabWidth + self.dt.tabGap
            end
        end

        return true
    end,

--[[
================================================================================
销毁
================================================================================
]]

    destroy = function(self)
        -- 清理子元素引用
        for _, tab in ipairs(self.dt.tabs) do
            tab._childSet = {}
        end
        self.dt.tabs = {}
        return dgsElement2D.destroy(self)
    end,
}

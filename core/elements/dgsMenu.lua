--[[
================================================================================
DGS4 菜单元素 - dgsMenu
================================================================================

弹出式菜单系统。支持多级子菜单、分隔线、图标、快捷键、选中/禁用状态。

继承链：dgsElement -> dgsElement2D -> dgsMenu
类型名: "dgs-menu"

数据结构:
    menuItems = {
        {text = "File", children = {
            {text = "New", icon = ..., shortcut = "Ctrl+N"},
            {text = "Open", icon = ..., shortcut = "Ctrl+O"},
            {type = "separator"},
            {text = "Exit", icon = ...},
        }},
        {text = "Edit", children = {...}},
    }
]]

-- Localize dx functions
local dxDrawRectangle = dxDrawRectangle
local dxDrawText = dxDrawText
local dxDrawImage = dxDrawImage
local dxDrawLine = dxDrawLine
local dxGetTextWidth = dxGetTextWidth
local dxGetFontHeight = dxGetFontHeight

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsMenu" { extends = {dgsElement2D},
--[[
================================================================================
构造函数
================================================================================
]]
    dgsMenu = function(self, parent, x, y, menuItems)
        dgsElement2D.dgsElement2D(self, "dgs-menu")

        x = x or 0
        y = y or 0

        -- 菜单项数据
        self.dt.menuItems = menuItems or {}

        -- 菜单外观
        self.dt.itemHeight = 22
        self.dt.itemPadding = {x = 6, y = 2}
        self.dt.separatorHeight = 1
        self.dt.separatorMargin = 4
        self.dt.bgColor = tocolor(43, 43, 43, 240)
        self.dt.hoverColor = tocolor(65, 65, 65, 255)
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.disabledColor = tocolor(128, 128, 128, 150)
        self.dt.separatorColor = tocolor(100, 100, 100, 200)
        self.dt.checkColor = tocolor(255, 255, 255, 255)
        self.dt.font = "default"
        self.dt.textScale = 1
        self.dt.shadowColor = tocolor(0, 0, 0, 120)

        -- 子菜单系统
        self.dt.isSubMenu = false          -- 是否为子菜单（垂直渲染）
        self.dt.parentMenu = nil           -- 父菜单引用
        self.dt.openSubMenu = nil          -- 当前打开的子菜单
        self.dt.hoverIndex = -1            -- 当前悬停的项索引
        self.dt.openIndex = -1             -- 当前展开子菜单的项索引
        self.dt.subMenuDelay = 0           -- 子菜单延迟计时器

        -- 计算初始大小
        self:_recalculateSize()

        self:setPosition(x, y)
        self:setColor(self.dt.bgColor)

        if parent then
            -- 如果 parent 是 dgsMenu，则为子菜单
            if parent.dt and parent.dt.type == "dgs-menu" then
                self.dt.isSubMenu = true
                self.dt.parentMenu = parent
                -- 重新计算作为子菜单（垂直布局）的大小
                self:_recalculateSize()
            end
            self:setParent(parent)
        end

        return self
    end,

--[[
================================================================================
菜单项管理
================================================================================
]]
    setMenuItems = function(self, menuItems)
        self.dt.menuItems = menuItems or {}
        self:_closeSubMenu()
        self:_recalculateSize()
        self:markDirty()
        return true
    end,

    getMenuItems = function(self)
        return self.dt.menuItems
    end,

    addMenuItem = function(self, item, pos)
        local items = self.dt.menuItems
        pos = pos or (#items + 1)
        table.insert(items, pos, item or {})
        self:_recalculateSize()
        self:markDirty()
        return true
    end,

    removeMenuItem = function(self, pos)
        local items = self.dt.menuItems
        if pos < 1 or pos > #items then return false end
        table.remove(items, pos)
        self:_recalculateSize()
        self:markDirty()
        return true
    end,


--[[
================================================================================
外观属性
================================================================================
]]
    setItemHeight = function(self, height)
        self.dt.itemHeight = tonumber(height) or 22
        self:_recalculateSize()
        self:markDirty()
        return true
    end,

    getItemHeight = function(self)
        return self.dt.itemHeight
    end,

    setBackgroundColor = function(self, color)
        self.dt.bgColor = color
        self:markDirty()
        return true
    end,

    getBackgroundColor = function(self)
        return self.dt.bgColor
    end,

    setHoverColor = function(self, color)
        self.dt.hoverColor = color
        self:markDirty()
        return true
    end,

    getHoverColor = function(self)
        return self.dt.hoverColor
    end,

    setTextColor = function(self, color)
        self.dt.textColor = color
        self:markDirty()
        return true
    end,

    getTextColor = function(self)
        return self.dt.textColor
    end,

    setFont = function(self, font, scale)
        self.dt.font = font or "default"
        if scale then self.dt.textScale = scale end
        self:_recalculateSize()
        self:markDirty()
        return true
    end,

    getFont = function(self)
        return self.dt.font, self.dt.textScale
    end,

--[[
================================================================================
内部方法：大小计算
================================================================================
]]
    _recalculateSize = function(self)
        local items = self.dt.menuItems
        local itemH = self.dt.itemHeight
        local padX = self.dt.itemPadding.x
        local padY = self.dt.itemPadding.y
        local font = self.dt.font
        local scale = self.dt.textScale
        local sepH = self.dt.separatorHeight
        local sepM = self.dt.separatorMargin

        if self.dt.isSubMenu then
            -- 子菜单：垂直布局
            local maxW = 40  -- 最小宽度
            local totalH = padY * 2

            for _, item in ipairs(items) do
                if item.type == "separator" then
                    totalH = totalH + sepM * 2 + sepH
                else
                    local text = item.text or ""
                    local textW = dxGetTextWidth(text, scale, font)
                    local itemW = padX * 2 + textW
                    -- 考虑快捷键
                    if item.shortcut then
                        local shortW = dxGetTextWidth(item.shortcut, scale, font)
                        itemW = itemW + 8 + shortW
                    end
                    -- 考虑图标
                    if item.icon then
                        itemW = itemW + itemH + padX
                    end
                    -- 考虑勾选标记
                    itemW = itemW + padX  -- 勾选区域
                    -- 考虑子菜单箭头
                    if item.children and #item.children > 0 then
                        itemW = itemW + 16
                    end

                    if itemW > maxW then maxW = itemW end
                    totalH = totalH + padY * 2 + itemH
                end
            end

            self.dt.size.w = maxW
            self.dt.size.h = totalH
        else
            -- 顶级菜单：水平布局
            local totalW = padX * 2
            local maxH = itemH + padY * 2

            for _, item in ipairs(items) do
                if item.type ~= "separator" then
                    local text = item.text or ""
                    local textW = dxGetTextWidth(text, scale, font)
                    local itemW = padX * 2 + textW
                    totalW = totalW + itemW
                end
            end

            self.dt.size.w = totalW
            self.dt.size.h = maxH
        end
    end,

--[[
================================================================================
内部方法：获取项布局信息
================================================================================
]]
    _getItemRect = function(self, index)
        local items = self.dt.menuItems
        if index < 1 or index > #items then return nil end

        local c = self.dt.cache
        local baseX = c.position.x
        local baseY = c.position.y
        local itemH = self.dt.itemHeight
        local padX = self.dt.itemPadding.x
        local padY = self.dt.itemPadding.y
        local font = self.dt.font
        local scale = self.dt.textScale
        local sepH = self.dt.separatorHeight
        local sepM = self.dt.separatorMargin

        if self.dt.isSubMenu then
            -- 子菜单：垂直遍历
            local curY = baseY + padY
            for i = 1, index do
                local item = items[i]
                if item.type == "separator" then
                    curY = curY + sepM * 2 + sepH
                else
                    if i == index then
                        return baseX, curY, c.size.w, itemH, item
                    end
                    curY = curY + padY * 2 + itemH
                end
            end
        else
            -- 顶级菜单：水平遍历
            local curX = baseX + padX
            for i = 1, index do
                local item = items[i]
                if item.type ~= "separator" then
                    local text = item.text or ""
                    local textW = dxGetTextWidth(text, scale, font)
                    local itemW = padX * 2 + textW

                    if i == index then
                        return curX, baseY, itemW, c.size.h, item
                    end
                    curX = curX + itemW
                end
            end
        end

        return nil
    end,

--[[
================================================================================
内部方法：子菜单管理
================================================================================
]]
    _openSubMenu = function(self, index)
        local items = self.dt.menuItems
        local item = items[index]
        if not item or not item.children or #item.children == 0 then return end
        if self.dt.openIndex == index and self.dt.openSubMenu then return end

        self:_closeSubMenu()

        local rx, ry, rw, rh = self:_getItemRect(index)
        if not rx then return end

        local c = self.dt.cache
        local sx, sy
        if self.dt.isSubMenu then
            -- 子菜单的弹出：在右侧
            sx = c.position.x + c.size.w
            sy = ry
        else
            -- 顶级菜单的弹出：在下方
            sx = rx
            sy = c.position.y + c.size.h
        end

        local subMenu = dgsMenu(nil, sx, sy, item.children)
        subMenu.dt.isSubMenu = true
        subMenu.dt.parentMenu = self
        -- 继承父菜单的外观
        subMenu.dt.itemHeight = self.dt.itemHeight
        subMenu.dt.bgColor = self.dt.bgColor
        subMenu.dt.hoverColor = self.dt.hoverColor
        subMenu.dt.textColor = self.dt.textColor
        subMenu.dt.disabledColor = self.dt.disabledColor
        subMenu.dt.separatorColor = self.dt.separatorColor
        subMenu.dt.font = self.dt.font
        subMenu.dt.textScale = self.dt.textScale
        subMenu.dt.shadowColor = self.dt.shadowColor
        -- 重新计算大小以反映 isSubMenu 的垂直布局和继承的外观属性
        subMenu:_recalculateSize()
        subMenu:setParent(self)
        subMenu:setVisible(true)

        self.dt.openSubMenu = subMenu
        self.dt.openIndex = index
    end,

    _closeSubMenu = function(self)
        if self.dt.openSubMenu then
            self.dt.openSubMenu:_closeSubMenu()
            self.dt.openSubMenu:destroy()
            self.dt.openSubMenu = nil
        end
        self.dt.openIndex = -1
    end,

    _closeAllMenus = function(self)
        -- 向根菜单递归关闭所有子菜单
        local root = self
        while root.dt.parentMenu do
            root = root.dt.parentMenu
        end
        root:_closeSubMenu()
        root.dt.openIndex = -1
        root.dt.hoverIndex = -1
    end,

--[[
================================================================================
命中测试
================================================================================
]]
    _getItemAtPosition = function(self, mouseX, mouseY)
        local items = self.dt.menuItems
        local c = self.dt.cache
        local itemH = self.dt.itemHeight
        local padX = self.dt.itemPadding.x
        local padY = self.dt.itemPadding.y
        local font = self.dt.font
        local scale = self.dt.textScale
        local sepH = self.dt.separatorHeight
        local sepM = self.dt.separatorMargin

        if self.dt.isSubMenu then
            local curY = c.position.y + padY
            for i, item in ipairs(items) do
                if item.type == "separator" then
                    curY = curY + sepM * 2 + sepH
                else
                    local itemRectY = curY
                    local itemRectH = padY * 2 + itemH
                    if mouseX >= c.position.x and mouseX <= c.position.x + c.size.w
                       and mouseY >= itemRectY and mouseY <= itemRectY + itemRectH then
                        return i, item
                    end
                    curY = curY + itemRectH
                end
            end
        else
            local curX = c.position.x + padX
            for i, item in ipairs(items) do
                if item.type ~= "separator" then
                    local text = item.text or ""
                    local textW = dxGetTextWidth(text, scale, font)
                    local itemW = padX * 2 + textW
                    if mouseX >= curX and mouseX <= curX + itemW
                       and mouseY >= c.position.y and mouseY <= c.position.y + c.size.h then
                        return i, item
                    end
                    curX = curX + itemW
                end
            end
        end

        return -1, nil
    end,

    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end

        local c = self.dt.cache
        if not c or not c.position or not c.size then return false end

        -- 检查是否在菜单矩形内
        if mouseX >= c.position.x and mouseX <= c.position.x + c.size.w
           and mouseY >= c.position.y and mouseY <= c.position.y + c.size.h then
            return true
        end

        -- 检查是否在打开的子菜单内（子菜单可能超出父菜单范围）
        if self.dt.openSubMenu then
            local sub = self.dt.openSubMenu
            local sc = sub.dt.cache
            if sc and sc.position and sc.size then
                if mouseX >= sc.position.x and mouseX <= sc.position.x + sc.size.w
                   and mouseY >= sc.position.y and mouseY <= sc.position.y + sc.size.h then
                    return true
                end
                -- 递归检查更深层的子菜单
                return sub:isHit(mouseX, mouseY)
            end
        end

        return false
    end,

--[[
================================================================================
更新
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        -- 子菜单延迟：悬停一定时间后才打开
        if self.dt.hoverIndex ~= self.dt.openIndex then
            if self.dt.hoverIndex > 0 then
                local items = self.dt.menuItems
                local item = items[self.dt.hoverIndex]
                if item and item.children and #item.children > 0 then
                    self.dt.subMenuDelay = (self.dt.subMenuDelay or 0) + 1
                    -- 延迟约 200ms（假设 60fps，12帧）
                    if self.dt.subMenuDelay > 12 then
                        self:_openSubMenu(self.dt.hoverIndex)
                        self.dt.subMenuDelay = 0
                    end
                end
            end
        else
            self.dt.subMenuDelay = 0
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

        if not (x and y and w and h) then return end

        local items = self.dt.menuItems
        local itemH = self.dt.itemHeight
        local padX = self.dt.itemPadding.x
        local padY = self.dt.itemPadding.y
        local font = self.dt.font
        local scale = self.dt.textScale
        local sepH = self.dt.separatorHeight
        local sepM = self.dt.separatorMargin

        -- 计算透明色
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local bgColor = tocolor(r, g, b, a)

        -- 绘制背景（含阴影）
        local shadowOff = 2
        dxDrawRectangle(x + shadowOff, y + shadowOff, w, h, self.dt.shadowColor, self.dt.postGUI)
        dxDrawRectangle(x, y, w, h, bgColor, self.dt.postGUI)

        if self.dt.isSubMenu then
            -- === 子菜单：垂直渲染 ===
            local curY = y + padY
            for i, item in ipairs(items) do
                if item.type == "separator" then
                    -- 分隔线
                    curY = curY + sepM
                    local sepR = getR(self.dt.separatorColor)
                    local sepG = getG(self.dt.separatorColor)
                    local sepB = getB(self.dt.separatorColor)
                    local sepA = math.floor(getA(self.dt.separatorColor) * self.dt.transparent)
                    dxDrawLine(x + padX, curY, x + w - padX, curY, tocolor(sepR, sepG, sepB, sepA), sepH, self.dt.postGUI)
                    curY = curY + sepH + sepM
                else
                    local isHovered = (i == self.dt.hoverIndex)
                    local isDisabled = item.disabled
                    local rectH = padY * 2 + itemH

                    -- 悬停高亮
                    if isHovered and not isDisabled then
                        local hr = getR(self.dt.hoverColor)
                        local hg = getG(self.dt.hoverColor)
                        local hb = getB(self.dt.hoverColor)
                        local ha = math.floor(getA(self.dt.hoverColor) * self.dt.transparent)
                        dxDrawRectangle(x, curY, w, rectH, tocolor(hr, hg, hb, ha), self.dt.postGUI)
                    end

                    local drawX = x + padX

                    -- 勾选标记区域
                    if item.checked then
                        local checkR = getR(self.dt.checkColor)
                        local checkG = getG(self.dt.checkColor)
                        local checkB = getB(self.dt.checkColor)
                        local checkA = math.floor(getA(self.dt.checkColor) * self.dt.transparent)
                        dxDrawText("V", drawX, curY + padY, drawX + itemH, curY + padY + itemH,
                                   tocolor(checkR, checkG, checkB, checkA), scale, scale, font,
                                   "left", "center", false, false, self.dt.postGUI)
                    end
                    drawX = drawX + itemH * 0.6

                    -- 图标
                    if item.icon then
                        dxDrawImage(drawX, curY + padY, itemH - padY * 2, itemH - padY * 2,
                                    item.icon, 0, 0, 0,
                                    tocolor(255, 255, 255, math.floor(255 * self.dt.transparent)),
                                    self.dt.postGUI)
                        drawX = drawX + itemH
                    end

                    -- 文本
                    local textColor = isDisabled and self.dt.disabledColor or self.dt.textColor
                    local tr = getR(textColor)
                    local tg = getG(textColor)
                    local tb = getB(textColor)
                    local ta = math.floor(getA(textColor) * self.dt.transparent)
                    local text = item.text or ""
                    dxDrawText(text, drawX, curY + padY, drawX + w - padX * 2, curY + padY + itemH,
                               tocolor(tr, tg, tb, ta), scale, scale, font,
                               "left", "center", true, false, self.dt.postGUI)

                    -- 快捷键（右侧）
                    if item.shortcut then
                        local shortW = dxGetTextWidth(item.shortcut, scale, font)
                        local shortR = getR(self.dt.disabledColor)
                        local shortG = getG(self.dt.disabledColor)
                        local shortB = getB(self.dt.disabledColor)
                        local shortA = math.floor(getA(self.dt.disabledColor) * self.dt.transparent)
                        dxDrawText(item.shortcut, x + w - padX - shortW, curY + padY,
                                   x + w - padX, curY + padY + itemH,
                                   tocolor(shortR, shortG, shortB, shortA), scale, scale, font,
                                   "right", "center", false, false, self.dt.postGUI)
                    end

                    -- 子菜单箭头
                    if item.children and #item.children > 0 then
                        local arrowR = getR(self.dt.textColor)
                        local arrowG = getG(self.dt.textColor)
                        local arrowB = getB(self.dt.textColor)
                        local arrowA = math.floor(getA(self.dt.textColor) * self.dt.transparent)
                        dxDrawText(">", x + w - padX - 10, curY + padY,
                                   x + w, curY + padY + itemH,
                                   tocolor(arrowR, arrowG, arrowB, arrowA), scale, scale, font,
                                   "right", "center", false, false, self.dt.postGUI)
                    end

                    curY = curY + rectH
                end
            end
        else
            -- === 顶级菜单：水平渲染 ===
            local curX = x + padX
            for i, item in ipairs(items) do
                if item.type ~= "separator" then
                    local text = item.text or ""
                    local textW = dxGetTextWidth(text, scale, font)
                    local itemW = padX * 2 + textW
                    local isHovered = (i == self.dt.hoverIndex)

                    -- 悬停/打开高亮
                    if isHovered or i == self.dt.openIndex then
                        local hr = getR(self.dt.hoverColor)
                        local hg = getG(self.dt.hoverColor)
                        local hb = getB(self.dt.hoverColor)
                        local ha = math.floor(getA(self.dt.hoverColor) * self.dt.transparent)
                        dxDrawRectangle(curX, y, itemW, h, tocolor(hr, hg, hb, ha), self.dt.postGUI)
                    end

                    -- 文本
                    local textColor = item.disabled and self.dt.disabledColor or self.dt.textColor
                    local tr = getR(textColor)
                    local tg = getG(textColor)
                    local tb = getB(textColor)
                    local ta = math.floor(getA(textColor) * self.dt.transparent)
                    dxDrawText(text, curX, y, curX + itemW, y + h,
                               tocolor(tr, tg, tb, ta), scale, scale, font,
                               "center", "center", false, false, self.dt.postGUI)

                    curX = curX + itemW
                end
            end
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
事件处理：鼠标进入
================================================================================
]]
    onMouseEnter = function(self, mouseX, mouseY)
        -- 由输入系统调用
    end,

--[[
================================================================================
事件处理：鼠标移动
================================================================================
]]
    onMouseMove = function(self, mouseX, mouseY)
        local index, item = self:_getItemAtPosition(mouseX, mouseY)

        if index ~= self.dt.hoverIndex then
            local oldIndex = self.dt.hoverIndex
            self.dt.hoverIndex = index
            self.dt.subMenuDelay = 0

            -- 如果移动到不同的顶级菜单项且有父菜单打开，关闭旧的子菜单
            if not self.dt.isSubMenu and index ~= self.dt.openIndex and self.dt.openSubMenu then
                self:_closeSubMenu()
            end

            -- 如果移动到不同的子菜单项
            if self.dt.isSubMenu and self.dt.parentMenu then
                if index < 1 then
                    -- 鼠标移出子菜单，可能移动到父菜单的其他项
                    -- 先检查是否在父菜单的其他项上
                    local parentIdx, parentItem = self.dt.parentMenu:_getItemAtPosition(mouseX, mouseY)
                    if parentIdx > 0 and parentIdx ~= self.dt.parentMenu.dt.openIndex then
                        -- 在父菜单的其他项上移动，关闭当前子菜单
                        self.dt.parentMenu:_closeSubMenu()
                    end
                end
            end

            -- 触发悬停事件
            self:triggerEvent("onDgsMenuHover", index, item)
            if self.dt.parentMenu then
                self.dt.parentMenu:triggerEvent("onDgsMenuHover", index, item)
            end
        end
    end,

--[[
================================================================================
事件处理：鼠标点击
================================================================================
]]
    onMouseClick = function(self, button, state, mouseX, mouseY)
        if button ~= "left" or state ~= "up" then return end

        local index, item = self:_getItemAtPosition(mouseX, mouseY)

        if index < 1 or not item then
            -- 点击了菜单外的区域，关闭所有菜单
            self:_closeAllMenus()
            return
        end

        if item.type == "separator" then return end
        if item.disabled then return end

        -- 如果有子菜单，切换展开状态
        if item.children and #item.children > 0 then
            if self.dt.openIndex == index and self.dt.openSubMenu then
                -- 已打开，关闭
                self:_closeSubMenu()
            else
                -- 打开子菜单
                self:_openSubMenu(index)
            end
            return
        end

        -- 没有子菜单的普通项：触发选择事件
        local root = self
        while root.dt.parentMenu do
            root = root.dt.parentMenu
        end

        -- 触发 onDgsMenuSelect 事件
        root:triggerEvent("onDgsMenuSelect", self, index, item)

        -- 如果 item 有 callback，调用它
        if item.callback and type(item.callback) == "function" then
            item.callback(item)
        end

        -- 关闭所有菜单
        self:_closeAllMenus()
    end,

--[[
================================================================================
销毁
================================================================================
]]
    destroy = function(self)
        self:_closeSubMenu()
        self.dt.menuItems = nil
        self.dt.parentMenu = nil
        dgsElement2D.destroy(self)
    end,
}

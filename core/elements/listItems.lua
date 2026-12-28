--[[
================================================================================
DGS4 列表共用的部分
================================================================================

表格、下拉框、选项切换都有"一条一条带颜色、字体、图片的文字"，公用的放在这里：

  dgsListItems.SORTS            排序方法
  dgsListItems.sort(…)          排序，一样大的保持原来的先后
  dgsListItems.drawText(…)      画一格文字，只露出一半时自己裁剪，不需要画布
  dgsListItems.addTo(类)        单列的列表用的方法：addItem、setItemText、setItemColor……

单列列表的数据放在 dt.items：
  { text, source = 翻译用的原文, color, coded, scaleX, scaleY, font, fontSource, image, align, bgColor, bgImage, data, keyed }
颜色、字体没单独设过就跟着整个列表的设置走。
]]

local floor, max, min = math.floor, math.max, math.min
local type, tostring, tonumber, unpack = type, tostring, tonumber, unpack
local find = string.find
local insert, remove = table.insert, table.remove

local COLOR_CODE = "#%x%x%x%x%x%x"

dgsListItems = {}

-- ==================== 排序 ====================

--[[
每种排序：key 把文字换成比较用的值，less(a, b) 只在两个值不同时调用。
名字里 Upper 是从小到大，Lower 是从大到小；NumFirst / StrFirst 决定数字和文字混在一起时谁在前面。
]]
local function plain(a, b) return a < b end
local function reversed(a, b) return a > b end
local function number(text)
    local value = tonumber(text)
    return value and value == value and value or text
end
local function mixed(less, numbersFirst)
    return function(a, b)
        local x, y = type(a) == "number", type(b) == "number"
        if x ~= y then return x == numbersFirst end
        return less(a, b)
    end
end
local SORTS = {
    greaterUpper = { less = plain }, greaterLower = { less = reversed },
    numGreaterUpperNumFirst = { key = number, less = mixed(plain, true) },
    numGreaterLowerNumFirst = { key = number, less = mixed(reversed, false) },
    numGreaterUpperStrFirst = { key = number, less = mixed(plain, false) },
    numGreaterLowerStrFirst = { key = number, less = mixed(reversed, true) },
    longerUpper = { key = utf8.len, less = plain }, longerLower = { key = utf8.len, less = reversed },
}
SORTS.numGreaterUpper, SORTS.numGreaterLower = SORTS.numGreaterUpperNumFirst, SORTS.numGreaterLowerNumFirst
dgsListItems.SORTS = SORTS

-- 按名字、函数或一段 Lua 代码设置排序方法：存成 dt.sortName（SORTS 里的）或 dt.sortCustom。
-- 自己写的函数里能用 self（元素）和 dgsElementData[self].sortColumn，和旧版一样
function dgsListItems.setSortMethod(self, method, caller)
    local dt = self.dt
    dt.sortName, dt.sortCustom = nil, nil
    if SORTS[method] then
        dt.sortName = method
    elseif method then
        if type(method) == "string" then
            local fn, problem = loadstring(method)
            if not fn then error("[DGS] " .. caller .. ": " .. problem, 3) end
            method = fn
        end
        local element = dt.element
        dt.sortCustom = setfenv(method, setmetatable({ self = element,
            dgsElementData = setmetatable({}, { __index = function(_, key)
                return key == element and { sortColumn = dt.sortColumn } or nil
            end }) }, { __index = _G }))
    end
end

-- 给 rows 排序。textOf(行) 是比较用的文字；自己写的函数收到的是 rawOf(行)，旧版的结构。
-- 返回 { [原来第几行] = 现在第几行 }，没有排序方法就返回 nil
function dgsListItems.sort(self, rows, textOf, rawOf)
    local method, custom = SORTS[self.dt.sortName], self.dt.sortCustom
    if not method and not custom then return nil end
    local keys, index = {}, {}
    for i = 1, #rows do
        local row = rows[i]
        index[row] = i
        if custom then
            keys[row] = rawOf(row)
        else
            local text = textOf(row)
            keys[row] = method.key and method.key(text) or text
        end
    end
    local less = custom or method.less
    local ok, problem = pcall(table.sort, rows, function(a, b)
        local x, y = keys[a], keys[b]
        if custom then
            if less(x, y) then return true end
            if less(y, x) then return false end
        elseif x ~= y then
            return less(x, y)
        end
        return index[a] < index[b]
    end)
    if not ok then outputDebugString("[DGS] sort function: " .. tostring(problem), 2) end
    local now = {}
    for i = 1, #rows do now[index[rows[i]]] = i end
    return now
end

-- ==================== 小工具 ====================

-- 富文本取回纯文字
function dgsListItems.plainText(text)
    if type(text) ~= "table" then return text end
    return (dgsParseRichText(text))
end

function dgsListItems.outOfRange(what, value, count)
    error("[DGS] " .. what .. " " .. tostring(value) .. " is out of range (1~" .. count .. ")", 4)
end

-- 三态的颜色参数：一个颜色、{ 平常, 悬停, 选中 }，或 r, g, b, a
function dgsListItems.colorArguments(a, b, c, d)
    if b and c then a = tocolor(a, b, c, d or 255) end
    a = dgsReadColor(a)
    if type(a) == "table" then return { a[1], a[2] or a[1], a[3] or a[1] } end
    return a and { a, a, a } or nil
end

function dgsListItems.splitColors(colors, whole)
    local a, b, c = dgsPickState(colors, 1), dgsPickState(colors, 2), dgsPickState(colors, 3)
    if whole then return a, b, c end
    local r1, g1, b1, a1 = fromcolor(a)
    local r2, g2, b2, a2 = fromcolor(b)
    return r1, g1, b1, a1, r2, g2, b2, a2, fromcolor(c)
end

-- 显示的文字，和翻译用的原文（没有就是 nil）。{ { text = … }, { image = … } } 这样的富文本原样留着
function dgsListItems.readText(self, value)
    if type(value) == "string" then return value end
    if value == nil or value == false then return "" end
    if type(value) == "table" then
        if type(value[1]) == "string" then return dgsTranslate(self, value, sourceResource) or "", value end
        return value
    end
    return tostring(value)
end

-- setItemImage(…, 图片, 颜色, x, y, 宽, 高, 是否比例)：没写的沿用原来的
function dgsListItems.mergeImage(old, image, color, x, y, w, h, relative, width, height)
    old = old or {}
    return { image or old[1], color or old[2] or 0xFFFFFFFF, x or old[3] or 0, y or old[4] or 0,
        w or old[5] or relative and 1 or width, h or old[6] or relative and 1 or height, relative or false }
end

-- 旧版 itemData 里一条的结构，自己写的排序函数和 dgsGetProperty(…, "itemData") 用
function dgsListItems.asLegacy(self, item)
    local dt = self.dt
    local size, coded = dt.itemTextSize, item.coded
    if coded == nil then coded = dt.colorCoded end
    return { item.text, [0] = item.bgColor or dt.itemColor, [-1] = item.bgImage or dt.itemImage, [-2] = item.color or dt.itemTextColor,
        [-3] = { item.scaleX or size[1], item.scaleY or size[2] or size[1] }, [-4] = item.font, [-5] = coded, [-6] = item.image,
        [-7] = item.data, [-8] = item.keyed }
end

-- 在 (x, y) 这一格里画 mergeImage 那种图片，只画 L、T、R、B 以内的
function dgsListItems.drawImage(image, x, y, w, h, L, T, R, B, alpha, postGUI)
    if not image or not image[1] then return end
    local kx, ky = image[7] and w or 1, image[7] and h or 1
    dgsDrawClippedFill(image[1], x + image[3] * kx, y + image[4] * ky, image[5] * kx, image[6] * ky, L, T, R, B,
        applyColorAlpha(image[2], alpha), postGUI)
end

--[[
在 (x1, y1)~(x2, y2) 里画一格文字。dt.clip 时不越出这一格；o.L、T、R、B 是整个列表看得见的范围，不管怎样都不越出。
o：{ color, alpha, postGUI, font, sx, sy, align, valign（默认竖着居中）, coded, wordBreak, multiline（几行一起居中）, shadow, L, T, R, B, parsed }
整格都看得见的单行纯文字一次 dxDrawText；其它的（露出一半、带颜色码、富文本、折行）交给 textLayout.lua，它能按坐标裁剪。
]]
function dgsListItems.drawText(dt, text, x1, y1, x2, y2, o)
    local rich = type(text) == "table"
    local coded = not rich and o.coded and find(text, COLOR_CODE)
    local part = o.valign == "top" and 0 or o.valign == "bottom" and 1 or 0.5      -- 多出来的高度有多少放在上面
    if not rich and not coded and not o.wordBreak and x1 >= o.L and x2 <= o.R and y1 >= o.T and y2 <= o.B then
        -- 竖直位置自己算，不用 "center"：两种画法取整要一样，否则行滚到边上时文字会跳一个像素
        local lines = 1
        if o.multiline and find(text, "\n", 1, true) then lines = select(2, string.gsub(text, "\n", "")) + 1 end
        local spare = y2 - y1 - dgsFontHeight(o.font, o.sy) * lines
        if spare >= 0 or not dt.clip then
            local top, color = y1 + floor(spare * part), applyColorAlpha(o.color, o.alpha)
            if o.shadow then
                dgsDrawShadowedText(text, x1, top, x2, y2, color, o.sx, o.sy, o.font,
                    o.align, "top", dt.clip, false, o.postGUI, false, false, o.shadow, o.alpha)
            else
                dgsDrawPlainText(text, x1, top, x2, y2, color, o.sx, o.sy, o.font, o.align, "top", dt.clip, o.postGUI)
            end
            return
        end
    end
    -- 排好的段落留着，下次画还用；这一次没用到的画完就扔
    local p = o.parsed[text] or dt.parsed[text]
    coded = coded and true or false
    if not p or p.coded ~= coded then
        if rich then p = dgsParagraph(dgsParseRichText(text))
        elseif coded then p = dgsParagraph(dgsParseColorCodes(text))
        else p = dgsParagraph(text) end
        p.coded = coded
    end
    o.parsed[text] = p
    local width = o.wordBreak and max(1, x2 - x1) or nil
    local base = p.layoutBase
    if not base or base.font ~= o.font or base.sx ~= o.sx or base.sy ~= o.sy or p.layoutWidth ~= width then
        base = { font = o.font, sx = o.sx, sy = o.sy }
        p.layoutBase, p.layoutWidth = base, width
        dgsLayoutParagraph(p, width, base, width and "word" or nil)
    end
    local L, T, R, B = o.L, o.T, o.R, o.B
    if dt.clip then L, T, R, B = max(L, x1), max(T, y1), min(R, x2), min(B, y2) end
    if R <= L or B <= T then return end
    local y = y1 + floor((y2 - y1 - p.height) * part)
    for i = 1, #p.lines do
        local line = p.lines[i]
        local x = x1
        if o.align ~= "left" then
            local free = x2 - x1 - dgsLineWidth(p, line, base)
            x = x1 + (o.align == "right" and free or floor(free / 2))
        end
        if y + line.y < B and y + line.y + line.h > T then dgsDrawLine(p, line, x, y + line.y, base, L, T, R, B, o) end
    end
end

-- ==================== 单列列表的方法 ====================

--[[
类里要有：
  itemsChanged(结构有没有变)     重新布局或重画
  getItemRoom()                 图片没写宽高时用多大
选中的是 dt.select（-1 表示没有），一直跟着同一条走。
]]
local METHODS = {
    -- 第 i 条；错的编号直接报错
    checkItem = function(self, i)
        local items = self.dt.items
        i = tonumber(i)
        if not i or i < 1 or i >= #items + 1 then dgsListItems.outOfRange("Item", i, #items) end
        i = floor(i)
        return items[i], i
    end,

    addItem = function(self, text, i)
        local dt = self.dt
        local count = #dt.items
        i = max(1, min(count + 1, floor(tonumber(i) or count + 1)))
        local shown, source = dgsListItems.readText(self, text)
        insert(dt.items, i, { text = shown, source = source })
        if dt.select >= i then dt.select = dt.select + 1 end
        self:itemsChanged(true)
        return i
    end,
    removeItem = function(self, i)
        local dt, _ = self.dt
        _, i = self:checkItem(i)
        remove(dt.items, i)
        if dt.select == i then dt.select = -1 elseif dt.select > i then dt.select = dt.select - 1 end
        self:itemsChanged(true)
        return true
    end,
    clear = function(self)
        self.dt.items, self.dt.select = {}, -1
        self:itemsChanged(true)
        return true
    end,
    getItemCount = function(self) return #self.dt.items end,

    setItemText = function(self, i, text)
        local item = self:checkItem(i)
        item.text, item.source = dgsListItems.readText(self, text)
        self:itemsChanged(true)
        return true
    end,
    -- original 为 true 时返回翻译用的原文
    getItemText = function(self, i, original)
        local item = self:checkItem(i)
        return original and item.source or item.text
    end,

    -- (i, 值) 存一个值；(i, 名字, 值) 按名字存
    setItemData = function(self, i, ...)
        local item = self:checkItem(i)
        if select("#", ...) < 2 then
            item.data = (...)
        else
            local key, value = ...
            item.keyed = item.keyed or {}
            item.keyed[key] = value
        end
        return true
    end,
    getItemData = function(self, i, key)
        local item = self:checkItem(i)
        if key == nil then return item.data end
        return item.keyed and item.keyed[key] or false
    end,

    setItemColor = function(self, i, ...)
        self:checkItem(i).color = dgsListItems.colorArguments(...)
        self:markItems()
        return true
    end,
    getItemColor = function(self, i)
        local item = self:checkItem(i)
        local colors = item.color
        if colors and colors[1] == colors[2] and colors[1] == colors[3] then return colors[1] end
        return colors or self.dt.itemTextColor
    end,

    setItemTextSize = function(self, i, sx, sy)
        if type(sx) ~= "number" then error(dgsGenAsrt(sx, "setItemTextSize", 3, "number"), 3) end
        local item = self:checkItem(i)
        item.scaleX, item.scaleY = sx, sy or sx
        self:markItems()
        return true
    end,
    getItemTextSize = function(self, i)
        local item, size = self:checkItem(i), self.dt.itemTextSize
        return item.scaleX or size[1], item.scaleY or size[2] or size[1]
    end,

    setItemFont = function(self, i, font)
        local item = self:checkItem(i)
        item.fontSource = type(font) == "table" and font or nil
        if item.fontSource then font = dgsGetTranslationFont(self, font, sourceResource) end
        item.font = font or nil
        self:markItems()
        return true
    end,
    getItemFont = function(self, i) return self:checkItem(i).font end,

    setItemImage = function(self, i, image, color, x, y, w, h, relative)
        local item = self:checkItem(i)
        item.image = dgsListItems.mergeImage(item.image, image, color, x, y, w, h, relative, self:getItemRoom())
        self:markItems()
        return true
    end,
    getItemImage = function(self, i)
        local image = self:checkItem(i).image
        if image then return unpack(image, 1, 7) end
    end,
    removeItemImage = function(self, i)
        self:checkItem(i).image = nil
        self:markItems()
        return true
    end,

    -- 换了语言：重新翻译文字和字体
    retranslateItems = function(self)
        for _, item in ipairs(self.dt.items) do
            if item.source then item.text = dgsTranslate(self, item.source) or item.text end
            if item.fontSource then item.font = dgsGetTranslationFont(self, item.fontSource) end
        end
        self:itemsChanged(true)
    end,

    -- 第 i 条画出来用的字体、大小、对齐
    itemStyle = function(self, item, o)
        local dt = self.dt
        local size, align = dt.itemTextSize, item.align or dt.itemAlignment
        o.font = item.font or dgsGetElementFont(self)
        o.sx, o.sy = item.scaleX or size[1], item.scaleY or size[2] or size[1]
        o.align, o.valign = align[1] or "left", align[2] or "center"
        o.coded = item.coded
        if o.coded == nil then o.coded = dt.colorCoded end
        return o
    end,
}

dgsListItems.METHODS = METHODS

function dgsListItems.addTo(class)
    for name, method in pairs(METHODS) do
        if class[name] == nil then class[name] = method end
    end
end

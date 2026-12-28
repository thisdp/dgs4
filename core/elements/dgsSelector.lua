--[[
================================================================================
DGS4 选项切换
================================================================================

  local quality = dgsSelector(父元素, x, y, 宽, 高)
  quality:addItem("低")   quality:addItem("中")   quality:addItem("高")
  quality:setSelectedItem(2)              显示成  <  中  >

点两头的箭头或者滚滚轮换一条，按住箭头不放会越换越快。一条条的内容用 listItems.lua，和下拉框一样。

  selectorText / selectorTextColor / selectorTextSize      箭头的文字、三态颜色、大小
  selectorImageLeft / Right、selectorImageColorLeft / Right 箭头的图片。没有写颜色就不画
  selectorSize        箭头占多大 { 宽, 高, 是否比例 }，空着的一边和另一边一样
  isHorizontal        false 时箭头在上下两头
  isReversed          两个箭头的作用对调
  circularNavigation  到头以后从另一头继续
  quickLeap           按住不放时加速多快，0 到 1
  placeHolder         一条都没有时显示的文字

事件：onDgsSelectorSelect(选中的, 原来选中的)
（以前这个名字是取色器，取色器现在是 dgsColorPicker）
]]

local floor, max, min = math.floor, math.max, math.min

local items = dgsNeed("dgsListItems")
local PREVIOUS, MIDDLE, NEXT = 1, 2, 3          -- 鼠标在哪一块
local LEAP_LIMIT = 0.1                          -- 按住不放时一次最多跳过全部条目的几成
local EVERYWHERE = 1e6

class "dgsSelector" { extends = { dgsElement2D },
    dgsSelector = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-selector")
        local style = self:useStyle("selector")
        local dt, owner = self.dt, self.dt.styleOwner
        dt.items, dt.select, dt.parsed = {}, -1, {}
        dt.itemTextColor, dt.itemTextSize = style.itemTextColor, { style.itemTextSize[1], style.itemTextSize[2] }
        dt.itemAlignment = { "center", "center" }
        dt.colorCoded, dt.clip, dt.wordBreak = false, false, false
        dt.selectorText = { style.selectorText[1], style.selectorText[2] }
        dt.selectorTextSize, dt.selectorTextColor = style.selectorTextSize, style.selectorTextColor
        dt.selectorSize = { false, 1, true }
        dt.selectorImageLeft = dgsStyleImages(style, owner, "selectorImageLeft")
        dt.selectorImageRight = dgsStyleImages(style, owner, "selectorImageRight")
        dt.selectorImageColorLeft, dt.selectorImageColorRight = style.selectorImageColorLeft or {}, style.selectorImageColorRight or {}
        dt.placeHolder = "-"
        dt.isHorizontal, dt.isReversed = true, false
        dt.enableScroll, dt.circularNavigation = true, false
        dt.quickLeap, dt.leap = 0.02, 0
        dt.hoverPart, dt.heldPart = false, false
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 150, h or 30)
        self:setParent(parent)
        return self
    end,

    itemsChanged = function(self)
        local dt = self.dt
        if dt.select == -1 and #dt.items > 0 then dt.select = 1 end
        self:markPaint()
    end,
    markItems = function(self) self:markPaint() end,
    getItemRoom = function(self)
        dgsUpdateDirtyElements()
        return self.dt.cache.exactW, self.dt.cache.exactH
    end,

    -- 删掉选中的那一条时，选中补上来的；删到空才是 -1
    removeItem = function(self, i)
        local dt, old = self.dt, self.dt.select
        items.METHODS.removeItem(self, i)
        if dt.select == -1 or old == floor(i) then dt.select = #dt.items > 0 and max(1, min(#dt.items, old)) or -1 end
        return true
    end,

    setItemAlignment = function(self, i, alignX, alignY)
        local item = self:checkItem(i)
        local old = item.align or self.dt.itemAlignment
        item.align = { alignX or old[1], alignY or old[2] }
        self:markPaint()
        return true
    end,
    getItemAlignment = function(self, i)
        local align = self:checkItem(i).align or self.dt.itemAlignment
        return align[1], align[2]
    end,

    -- ---------- 选择 ----------

    setSelectedItem = function(self, i)
        if type(i) ~= "number" then error(dgsGenAsrt(i, "dgsSelectorSetSelectedItem", 2, "number"), 3) end
        local dt = self.dt
        local old, count = dt.select, #dt.items
        dt.select = i == -1 and -1 or count == 0 and -1 or max(1, min(count, floor(i)))
        self:markPaint()
        dgsTriggerEvent("onDgsSelectorSelect", self, dt.select, old)
        return true
    end,
    getSelectedItem = function(self) return self.dt.select end,

    -- 往后（amount 是负数时往前）换几条
    step = function(self, amount)
        local dt = self.dt
        local count = #dt.items
        if count == 0 or dt.select == -1 then return end
        local i = dt.select + amount
        i = dt.circularNavigation and floor(i - 1) % count + 1 or max(1, min(count, floor(i)))
        self:setSelectedItem(i)
    end,

    -- ---------- 鼠标 ----------

    -- 两个箭头各占多大，横着和竖着的中间在哪里
    getArrowSize = function(self, w, h)
        local dt = self.dt
        local size = dt.selectorSize
        local along, across = w, h
        if not dt.isHorizontal then along, across = h, w end
        local aw = size[1] and size[1] * (size[3] and along or 1)
        local ah = size[2] and size[2] * (size[3] and across or 1)
        return aw or ah or 0, ah or aw or 0
    end,

    getPartAt = function(self, x, y)
        local dt = self.dt
        local cache = dt.cache
        local w, h = cache.size.w, cache.size.h
        local aw, ah = self:getArrowSize(w, h)
        local along, across, length, thick, arrow, wide = x - cache.position.x, y - cache.position.y, w, h, aw, ah
        if not dt.isHorizontal then along, across, length, thick, arrow, wide = across, along, h, w, ah, aw end
        if math.abs(across - thick / 2) > wide / 2 then return false end
        if along <= arrow then return dt.isReversed and NEXT or PREVIOUS end
        if along >= length - arrow then return dt.isReversed and PREVIOUS or NEXT end
        return MIDDLE
    end,

    setHoverPart = function(self, part)
        if self.dt.hoverPart == part then return end
        self.dt.hoverPart = part
        self:markPaint()
    end,
    onMouseEnter = function(self) self:onMouseMove(gInputState.mousePos.x, gInputState.mousePos.y) end,
    onMouseMove = function(self, x, y) self:setHoverPart(self:getPartAt(x, y)) end,
    onMouseLeave = function(self) self:setHoverPart(false) end,
    onMouseDown = function(self, button, x, y)
        if not dgsIsButtonAllowed(self, button) then return end
        self:setHoverPart(self:getPartAt(x, y))
        self.dt.heldPart = self.dt.hoverPart
    end,
    onMouseUp = function(self)
        self.dt.heldPart = false
        self:markPaint()
    end,
    onHold = function(self, _, repeated)
        local dt = self.dt
        if dt.heldPart ~= PREVIOUS and dt.heldPart ~= NEXT then return end
        dt.leap = repeated and dt.leap + (LEAP_LIMIT - dt.leap) * dt.quickLeap or 0
        local amount = repeated and dt.leap * #dt.items or 1
        dt.rest = repeated and (dt.rest or 0) + amount or amount       -- 不够一条的攒着
        local whole = floor(dt.rest)
        if whole < 1 then return end
        dt.rest = dt.rest - whole
        self:step(dt.heldPart == NEXT and whole or -whole)
    end,
    onScroll = function(self, down)
        local dt = self.dt
        if not dt.enableScroll then return false end
        dgsSetFocusedElement(self)
        self:step((down and 1 or -1) * (dt.isReversed and -1 or 1))
        return true
    end,

    -- ---------- 绘制 ----------

    render = function(self)
        local dt = self.dt
        local cache = dt.cache
        local alpha, postGUI = cache.alpha, dt.postGUI
        local x, y, w, h = cache.position.x, cache.position.y, cache.size.w, cache.size.h
        local aw, ah = self:getArrowSize(w, h)
        local states = { 1, 1, 1 }
        if dt.heldPart then states[dt.heldPart] = gElementState.hovered == self and dgsGetElementState(self) or 1
        elseif dt.hoverPart then states[dt.hoverPart] = 2 end

        local item = dt.items[dt.select]
        local o = { L = -EVERYWHERE, T = -EVERYWHERE, R = EVERYWHERE, B = EVERYWHERE, alpha = alpha, postGUI = postGUI, parsed = {},
            shadow = dt.shadow, wordBreak = dt.wordBreak, multiline = true }
        self:itemStyle(item or {}, o)
        if item then items.drawImage(item.image, x, y, w, h, o.L, o.T, o.R, o.B, alpha, postGUI) end
        o.color = dgsPickState(item and item.color or dt.itemTextColor, states[MIDDLE])
        local gap = dt.isHorizontal and aw or 0
        items.drawText(dt, item and item.text or dt.placeHolder, x + gap, y, x + w - gap, y + h, o)

        local font, size, align = dgsGetElementFont(self), dt.selectorTextSize, dt.itemAlignment
        for place = 1, 2 do                             -- 先是左边（上面）的，再是右边（下面）的
            local role = (place == 1) ~= (dt.isReversed and true or false) and 1 or 2
            local state = states[role == 1 and PREVIOUS or NEXT]
            local ax, ay
            if dt.isHorizontal then ax, ay = place == 1 and x or x + w - aw, y + (h - ah) / 2
            else ax, ay = x + (w - aw) / 2, place == 1 and y or y + h - ah end
            local side = role == 1 and "Left" or "Right"
            local tint = dgsPickState(dt["selectorImageColor" .. side], state)
            if tint then dgsDrawFill(dgsPickState(dt["selectorImage" .. side], state) or nil, ax, ay, aw, ah, applyColorAlpha(tint, alpha), postGUI) end
            dgsDrawShadowedText(tostring(dt.selectorText[role] or ""), ax, ay, ax + aw, ay + ah, applyColorAlpha(dgsPickState(dt.selectorTextColor, state), alpha),
                size[1], size[2] or size[1], font, align[1], align[2], false, false, postGUI, false, false, dt.shadow, alpha)
        end
        dt.parsed = o.parsed
    end,

    setTextSize = function(self, sx, sy)
        self.dt.itemTextSize = { sx or 1, sy or sx or 1 }
        self:markPaint()
        return true
    end,
}
items.addTo(dgsSelector)

dgsOnTranslationUpdate["dgs-selector"] = function(self) self:retranslateItems() end

dgsRegisterProperties("dgs-selector", dgsMergeProperties(
    dgsPlainProperties("paint", "itemTextColor", "itemTextSize", "colorCoded", "clip", "wordBreak", "shadow", "font", "selectorText", "selectorTextSize",
        "selectorTextColor", "selectorSize", "selectorImageLeft", "selectorImageRight", "selectorImageColorLeft", "selectorImageColorRight",
        "placeHolder", "isHorizontal", "isReversed"),
    dgsPlainProperties("none", "enableScroll", "circularNavigation", "quickLeap"), {
        -- DGS3 的 selector 数据里 shadow 默认是空表（不画阴影）；DGS4 用 nil，读取时补回
        shadow = { plain = "paint", default = function() return {} end },
        alignment = { onSet = function(self, align) self.dt.itemAlignment = align end, onGet = function(self) return self.dt.itemAlignment end, dirty = false },
        select = { onSet = function(self, i) self.dt.select = i end, onGet = function(self) return self.dt.select end, dirty = false },
        itemData = { readOnly = true, onGet = function(self)
            local out = {}
            for i, item in ipairs(self.dt.items) do out[i] = items.asLegacy(self, item) end
            return out
        end },
    }))

--[[
DGS4 Button — uses dgsTextRenderer for ALL text.
  setText("Click")     → auto-wraps
  setText({{text="OK", color=green}})  → table segments
  setText(dgsHTMLLoader.parse("<b>Bold</b>"))

Three visual states: normal(1), hovering(2), clicked(3).
]]

-- @dgsLazy 首次调用 dgsButton 才加载
class "dgsButton" { extends = {dgsElement2D},
    dgsButton = function(self, parent, x, y, w, h, text, color)
        dgsElement2D.dgsElement2D(self, "dgs-button")
        x = x or 0; y = y or 0; w = w or 100; h = h or 30
        self:setPosition(x, y); self:setSize(w, h)

        self.dt.bgColor = {
            color or tocolor(100, 150, 200, 255),
            tocolor(120, 170, 220, 255),
            tocolor(80, 130, 180, 255),
        }
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.font = "default"
        self.dt.textSize = {1, 1}
        self.dt.alignment = {"center", "center"}
        self.dt.state = 1
        self.dt.focusable = true
        self.dt._tr = dgsTextRenderer(nil, { width = w, height = h,
            alignX = "center", alignY = "center" })

        self:setParent(parent)
        if text then self:setText(text) end
        return self
    end,

    destroy = function(self)
        if self.dt._tr then self.dt._tr:destroy(); self.dt._tr = nil end
        dgsElement2D.destroy(self)
    end,

    setText = function(self, data)
        -- 翻译入口：data 是翻译文本（{ "key", var = ... }）时翻译成 string，
        -- 是分段文本（{ { text = ... } }）时原样放行。见 translation.lua。
        local text = dgsTranslateSetText(self, data)
        self.dt.text = text
        self.dt._tr:setText(text, self.dt.textColor, self.dt.font, self.dt.textSize[1])
        self:markDirty()
        return true
    end,
    getText = function(self) return self.dt.text end,
    getTextData = function(self) return self.dt._tr:getTextData() end,
    getTextRenderer = function(self) return self.dt._tr end,

    setTextColor = function(self, r, g, b, a)
        if type(r) == "number" and g == nil then self.dt.textColor = r
        else self.dt.textColor = tocolor(r, g, b, a or 255) end
        self.dt._tr:setDefaultColor(self.dt.textColor)
        self:markDirty()
        return true
    end,
    getTextColor = function(self) return self.dt.textColor end,
    setFont = function(self, f)
        self.dt.font = dgsTranslateSetFont(self, f) or "default"
        self.dt._tr:setDefaultFont(self.dt.font)
        self:markDirty()
        return true
    end,
    getFont = function(self) return self.dt.font end,
    setTextSize = function(self, sx, sy)
        sx = sx or 1
        self.dt.textSize = {sx, sy or sx}
        self.dt._tr:setDefaultScale(sx, sy or sx)
        self:markDirty()
        return true
    end,
    getTextSize = function(self) return self.dt.textSize[1], self.dt.textSize[2] end,
    setBgColor = function(self, r, g, b, a, state)
        state = state or 1
        self.dt.bgColor[state] = type(r) == "number" and g and tocolor(r, g, b, a or 255) or r
        self:markDirty()
    end,

    render = function(self)
        if not self:isVisible() then return end
        local c = self.dt.cache
        local x, y, w, h = c.position.x, c.position.y, c.size.w, c.size.h
        if w <= 0 or h <= 0 then return end

        local bg = self.dt.bgColor[self.dt.state or 1]
        local a = getA(bg) * self.dt.transparent; a = a - a % 1
        dxDrawRectangle(x, y, w, h, tocolor(getR(bg), getG(bg), getB(bg), a), self.dt.postGUI)

        if self.dt._tr then
            local tr = self.dt._tr
            tr:setRenderArea(x, y, w, h)
            tr:setAlignX(self.dt.alignment[1])
            tr:setAlignY(self.dt.alignment[2])
            -- 文字颜色/字体可能在 setText 之后才改，这里每帧同步默认值（内部有变更检查）
            tr:setDefaultColor(self.dt.textColor)
            tr:setDefaultFont(self.dt.font)
            tr:setDefaultScale(self.dt.textSize[1], self.dt.textSize[2])
            tr:setAlpha(self.dt.transparent or 1)
            tr:setPostGUI(self.dt.postGUI)
            tr:render(false)
        end
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

-- 类型 schema：dgs-button（继承 dgs-element2d 的全部属性，这里只声明自己的）
dgsRegisterProperties("dgs-button", {
    text = {
        type = "any",
        onSet = function(instance, data) instance:setText(data) end,
        onGet = function(instance) return instance.dt.text end,
    },

    textColor = {
        type = "color", default = 0xFFFFFFFF,
        onSet = function(instance, r, g, b, a) instance:setTextColor(r, g, b, a) end,
    },

    textSize = {
        onSet = function(instance, sx, sy) instance:setTextSize(sx, sy) end,
        onGet = function(instance)
            local t = instance.dt.textSize
            return t[1], t[2]
        end,
    },

    font = {
        type = "any", default = "default",
        onSet = function(instance, value) instance:setFont(value) end,
    },

    -- bgColor 是"按状态分的三个颜色"：{正常, 悬停, 按下}。
    -- onSet 因此要认两种输入：整表替换，或 setBgColor(r,g,b,a,state) 形式。
    bgColor = {
        type = "any",
        onSet = function(instance, a, b, c, d, e)
            if type(a) == "table" then
                instance.dt.bgColor = a
                instance:markDirty()
            else
                instance:setBgColor(a, b, c, d, e)
            end
        end,
        onGet = function(instance) return instance.dt.bgColor end,
    },

    alignment = { type = "table", default = { "center", "center" } },
})

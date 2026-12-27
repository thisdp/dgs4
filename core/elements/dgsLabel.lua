--[[
================================================================================
DGS4 Label
================================================================================

label 的 text 默认就是富文本：
  setText("Hello")                       → 纯文本快路径（1 次 dxDrawText）
  setText("مرحبا بالعالم")                → 纯文本 + 阿拉伯，仍是一次 dxDrawText
  setText("#FF6464بسم #64FFC8الله")      → 颜色码在模型层解析成 run 再逐段绘制
  setText({{text="A", color=red}, ...})  → 多段富文本（flow 排版）
  setText(dgsHTMLLoader.parse("<b>X</b>")) → 同上

注意：绘制端不使用 dxDrawText 的 colorCoded（它会强制关闭 clip/wordBreak、
不支持逐段 alpha），颜色码一律由 DGS 自己解析。

所有样式（颜色/字体/缩放/对齐/裁剪/换行）都直接下发到 textRenderer 的默认值，
不需要重新 setText —— 旧实现里 setTextColor 之后颜色不生效就是因为只改了 dt。
]]

-- @dgsLazy 首次调用 dgsLabel 才加载
class "dgsLabel" { extends = {dgsElement2D},
    dgsLabel = function(self, parent, x, y, w, h, text, color)
        dgsElement2D.dgsElement2D(self, "dgs-label")
        x = x or 0; y = y or 0; w = w or 100; h = h or 20
        self:setPosition(x, y); self:setSize(w, h)

        self.dt.textColor = color or tocolor(255, 255, 255, 255)
        self.dt.font = "default"
        self.dt.textSize = {1, 1}
        self.dt.alignment = {"left", "top"}
        self.dt.clip = false
        self.dt.wordBreak = false
        self.dt.shadow = nil
        self.dt.text = ""

        self.dt._tr = dgsTextRenderer(nil, {
            width = w, height = h,
            alignX = self.dt.alignment[1], alignY = self.dt.alignment[2],
            color = self.dt.textColor, font = self.dt.font,
        })

        self:setParent(parent)
        if text then self:setText(text) end
        return self
    end,

    destroy = function(self)
        if self.dt._tr then self.dt._tr:destroy(); self.dt._tr = nil end
        dgsElement2D.destroy(self)
    end,

--[[ 文本 ]]

    setText = function(self, data)
        -- 翻译入口：{"key", ...} 会被翻译成 string；分段表原样放行
        local text = dgsTranslateSetText(self, data)
        self.dt.text = text
        self.dt._tr:setText(text, self.dt.textColor, self.dt.font, self.dt.textSize[1])
        self:markDirty()
        return true
    end,
    getText = function(self) return self.dt.text end,
    -- 富文本对象（只读用途：查 run 数、纯文本、是否含阿拉伯文…）
    getTextData = function(self) return self.dt._tr:getTextData() end,
    getTextRenderer = function(self) return self.dt._tr end,

--[[ 样式 ]]

    setTextColor = function(self, r, g, b, a)
        if type(r) == "number" and g == nil then
            self.dt.textColor = r
        else
            self.dt.textColor = tocolor(r, g, b, a or 255)
        end
        self.dt._tr:setDefaultColor(self.dt.textColor)
        self:markDirty()
        return true
    end,
    getTextColor = function(self) return self.dt.textColor end,

    setFont = function(self, font)
        self.dt.font = dgsTranslateSetFont(self, font) or "default"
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

    setHorizontalAlign = function(self, align)
        if align ~= "left" and align ~= "center" and align ~= "right" then return false end
        self.dt.alignment[1] = align
        self.dt._tr:setAlignX(align)
        self:markDirty()
        return true
    end,
    getHorizontalAlign = function(self) return self.dt.alignment[1] end,

    setVerticalAlign = function(self, align)
        if align ~= "top" and align ~= "center" and align ~= "bottom" then return false end
        self.dt.alignment[2] = align
        self.dt._tr:setAlignY(align)
        self:markDirty()
        return true
    end,
    getVerticalAlign = function(self) return self.dt.alignment[2] end,

    setClip = function(self, clip)
        self.dt.clip = clip and true or false
        self.dt._tr:setClip(self.dt.clip)
        self:markDirty()
        return true
    end,
    getClip = function(self) return self.dt.clip end,

    setWordBreak = function(self, wordBreak)
        self.dt.wordBreak = wordBreak and true or false
        self.dt._tr:setWordBreak(self.dt.wordBreak)
        self:markDirty()
        return true
    end,
    getWordBreak = function(self) return self.dt.wordBreak end,

    -- CSS text-shadow：
    --   setShadow("2px 3px 10px #FF6464")            CSS 字符串（可逗号多条）
    --   setShadow(2, 3, color, 10)                    参数形式
    --   setShadow({x=, y=, color=, blur=})             表形式
    setTextShadow = function(self, ox, oy, color, blur)
        if type(ox) == "string" then
            -- 直接交给渲染器解析（保留原串，renderer 负责整形/缓存）
            self.dt.shadow = ox
            self.dt._tr:setTextShadow(ox)
            self:markDirty()
            return true
        end

        if type(ox) == "table" and (ox.x or ox[1]) then
            local s = ox
            ox, oy, color, blur = s.x or s[1], s.y or s[2], s.color or s[3], s.blur or s[4]
        end

        self.dt.shadow = ox and { ox, oy or 0, tonumber(blur) or 0, color or tocolor(0, 0, 0, 180) } or nil
        self.dt._tr:setTextShadow(self.dt.shadow)
        self:markDirty()
        return true
    end,
    getTextShadow = function(self) return self.dt.shadow end,


    -- text-shadow 强度（1 = 默认，0 = 关闭，>1 加强）
    setTextShadowIntensity = function(self, v)
        self.dt._tr:setTextShadowIntensity(v)
        return self
    end,

    getTextShadowIntensity = function(self)
        return self.dt._tr:getTextShadowIntensity()
    end,


    setBackgroundColor = function(self, color)
        self.dt._tr:setBackgroundColor(color)
        self:markDirty()
        return true
    end,
    getBackgroundColor = function(self)
        return self.dt._tr:getBackgroundColor()
    end,

    -- 兼容旧 API：shaping 现在始终开启（阿拉伯文按需自动处理）
    setShaping = function(self, value)
        self.dt._tr.shaping = value and true or false
        return true
    end,
    isShaping = function(self) return true end,

--[[ 度量 ]]

    getTextExtent = function(self)
        local w = dgsTextMeasureWidth(self.dt._tr:getText(), self.dt.textSize[1], self.dt.font)
        return w
    end,

    getFontHeight = function(self)
        return dxGetFontHeight(self.dt.textSize[2], self.dt.font)
    end,

    -- 供 "auto" 尺寸使用
    getNaturalSize = function(self)
        local text = self.dt._tr and self.dt._tr:getText() or ""
        if text == "" then
            return 0, dxGetFontHeight(self.dt.textSize[2], self.dt.font)
        end
        return dgsTextMeasureSize(text, 0, self.dt.textSize[1], self.dt.textSize[2],
                                  self.dt.font, false, false)
    end,

--[[ 渲染 ]]

    update = function(self)
        dgsElement2D.update(self)
        local c = self.dt.cache
        if c.position and c.size and self.dt._tr then
            local tr = self.dt._tr
            tr:setRenderArea(c.position.x, c.position.y, c.size.w, c.size.h)
            tr:setAlignX(self.dt.alignment[1])
            tr:setAlignY(self.dt.alignment[2])
            tr:setClip(self.dt.clip)
            tr:setWordBreak(self.dt.wordBreak)
            tr:setAlpha(self.dt.transparent or 1)
            tr:setPostGUI(self.dt.postGUI)
            tr:setTextShadow(self.dt.shadow)
        end
    end,

    render = function(self)
        if not self:isVisible() then return end
        if self.dt._tr then
            self.dt._tr:render(self.dt.clip)
        end
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

-- 类型 schema：text / 字体 / 对齐等都能走 dgsSetProperty("...") 统一管线
dgsRegisterProperties("dgs-label", {
    text = {
        type = "any",
        onSet = function(instance, data) instance:setText(data) end,
        onGet = function(instance) return instance.dt.text end,
    },
    textColor = {
        type = "color",
        default = 0xFFFFFFFF,
        onSet = function(instance, r, g, b, a) instance:setTextColor(r, g, b, a) end,
        onGet = function(instance) return instance.dt.textColor end,
    },
    font = {
        type = "any",
        default = "default",
        onSet = function(instance, value) instance:setFont(value) end,
        onGet = function(instance) return instance.dt.font end,
    },
    textSize = {
        onSet = function(instance, sx, sy) instance:setTextSize(sx, sy) end,
        onGet = function(instance) return instance.dt.textSize[1], instance.dt.textSize[2] end,
    },
    alignment = {
        type = "table",
        default = { "left", "top" },
        onSet = function(instance, value)
            if type(value) == "table" then
                instance:setHorizontalAlign(value[1] or "left")
                instance:setVerticalAlign(value[2] or "top")
            end
        end,
        onGet = function(instance) return instance.dt.alignment end,
    },
    clip = {
        type = "boolean",
        default = false,
        onSet = function(instance, value) instance:setClip(value) end,
    },
    -- 文字阴影：属性名与函数名一一对应
    --   textShadow          ↔ setTextShadow / getTextShadow
    --   textShadowIntensity ↔ setTextShadowIntensity / getTextShadowIntensity
    textShadow = {
        type = "any",
        onSet = function(instance, v) instance:setTextShadow(v) end,
        onGet = function(instance) return instance:getTextShadow() end,
    },
    textShadowIntensity = {
        type = "number",
        default = 1,
        onSet = function(instance, v) instance:setTextShadowIntensity(v) end,
        onGet = function(instance) return instance:getTextShadowIntensity() end,
    },
    wordBreak = {
        type = "boolean",
        default = false,
        onSet = function(instance, value) instance:setWordBreak(value) end,
    },
})

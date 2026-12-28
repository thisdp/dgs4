--[[
================================================================================
DGS4 单选按钮：同一个父元素里的只能选中一个
================================================================================
]]

-- 没有父元素的单选按钮算一组
local rootGroup = {}

local function groupOf(self) return self.parent and self.parent.dt or rootGroup end

class "dgsRadioButton" { extends = { dgsNeed("dgsCheckBox") },
    dgsRadioButton = function(self, parent, x, y, w, h, text)
        self:setup("dgs-radiobutton", "radiobutton", parent, x, y, w, h, text)
        return self
    end,

    destroy = function(self)
        local group = groupOf(self)
        if group.selectedRadio == self then group.selectedRadio = nil end
        return dgsCheckBox.destroy(self)
    end,

    isSelected = function(self) return groupOf(self).selectedRadio == self end,
    setSelected = function(self, selected)
        local group = groupOf(self)
        local old = group.selectedRadio
        if selected and old == self then return true end
        group.selectedRadio = selected and self or nil
        self:markPaint()
        if selected and old and old.dt.valid then
            old:markPaint()
            dgsTriggerEvent("onDgsRadioButtonChange", old, false)
        end
        if self.dt.valid then dgsTriggerEvent("onDgsRadioButtonChange", self, selected and true or false) end
        return true
    end,
    getState = function(self) return self:isSelected() end,
    setState = function(self, state) return self:setSelected(state) end,

    onMouseDown = function(self, button)
        if dgsIsButtonAllowed(self, button) then self:setSelected(true) end
    end,

    getLook = function(self)
        local dt = self.dt
        if self:isSelected() then return dt.imageChecked, dt.colorChecked end
        return dt.imageUnchecked, dt.colorUnchecked
    end,
}

dgsRegisterProperties("dgs-radiobutton", {
    -- DGS3 的 radio 数据里 shadow 默认是空表（不画阴影）；和 checkbox 共用文字属性，这里补回
    shadow = { plain = "paint", default = function() return {} end },
    state = {
        onSet = function(instance, value) instance:setSelected(value) end,
        onGet = function(instance) return instance:isSelected() end, dirty = false,
    },
})

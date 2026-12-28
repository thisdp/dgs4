--[[
================================================================================
DGS4 radio button: only one can be selected per parent element
================================================================================
]]

-- Radio buttons with no parent count as one group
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
        if gStyleHook then gStyleHook("checked", self) end
        if selected and old and old.dt.valid then
            old:markPaint()
            if gStyleHook then gStyleHook("checked", old) end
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
    -- DGS3's radio data defaults shadow to an empty table (no shadow); it shares text properties with checkbox, filled back here
    shadow = { plain = "paint", default = function() return {} end },
    state = {
        onSet = function(instance, value) instance:setSelected(value) end,
        onGet = function(instance) return instance:isSelected() end, dirty = false,
    },
})

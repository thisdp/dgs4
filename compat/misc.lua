--[[
================================================================================
DGS 3 compatibility: miscellaneous exported functions
================================================================================

dgsGetSide / dgsSetSide had their implementation removed in the old snapshot (3.523), but meta.xml still exports them.
Here is the last implementation from DGS 3.519: dgsSetSide(element, "lor"/"tob", where) writes
positionAlignment, and dgsGetSide(element, "lor"/"tob") reads the corresponding axis; it also accepts the older
dgsSetSide(element, side, topleft) / dgsGetSide(element, topleft).
]]

local function need(handle, name)
    return dgsNeedElement(handle, name, 1)
end

function dgsGetSide(handle, which)
    need(handle, "dgsGetSide")
    local horizontal, vertical = dgsGetPositionAlignment(handle)
    if which == "lor" then
        return horizontal
    elseif which == "tob" then
        return vertical
    end
    -- The older form: the second argument is topleft; true means the vertical axis, otherwise the horizontal axis
    return which and vertical or horizontal
end

function dgsSetSide(handle, side, where)
    need(handle, "dgsSetSide")
    if side == "lor" then
        dgsSetPositionAlignment(handle, where)
    elseif side == "tob" then
        dgsSetPositionAlignment(handle, nil, where)
    elseif where then
        -- The older dgsSetSide(element, side, topleft)
        dgsSetPositionAlignment(handle, nil, side)
    else
        dgsSetPositionAlignment(handle, side)
    end
    return true
end

-- The old propertyTemplate is a bitmask: 1 Nil, 2 Number, 4 Bool, 8 String, 16 Table,
-- 32 Font, 64 Material, 128 Color, 256 Text. DGS 4 property validation no longer uses bitmasks,
-- but this export keeps the old algorithm for scripts that still inspect types by template.
local PROPERTY_TYPES = { "Nil", "Number", "Bool", "String", "Table", "Font", "Material", "Color", "Text" }

function dgsListPropertyTypes(propertyTemplateValue)
    if type(propertyTemplateValue) ~= "number" then return type(propertyTemplateValue) end
    local list = {}
    local index = 0
    while propertyTemplateValue > 0 do
        index = index + 1
        local bit = propertyTemplateValue % 2
        propertyTemplateValue = math.floor(propertyTemplateValue / 2)
        if bit == 1 then
            list[#list + 1] = PROPERTY_TYPES[index]
        end
    end
    return list
end

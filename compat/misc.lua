--[[
================================================================================
兼容 DGS 3：零散的导出函数
================================================================================

dgsGetSide / dgsSetSide 在旧版快照（3.523）里已经删掉实现，但 meta.xml 仍导出。
这里按 DGS 3.519 最后一份实现：dgsSetSide(element, "lor"/"tob", where) 写
positionAlignment，dgsGetSide(element, "lor"/"tob") 读对应轴；同时也认更早的
dgsSetSide(element, side, topleft) / dgsGetSide(element, topleft)。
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
    -- 更早的写法：第二个参数是 topleft，真为上下轴，否则左右轴
    return which and vertical or horizontal
end

function dgsSetSide(handle, side, where)
    need(handle, "dgsSetSide")
    if side == "lor" then
        dgsSetPositionAlignment(handle, where)
    elseif side == "tob" then
        dgsSetPositionAlignment(handle, nil, where)
    elseif where then
        -- 更早的 dgsSetSide(element, side, topleft)
        dgsSetPositionAlignment(handle, nil, side)
    else
        dgsSetPositionAlignment(handle, side)
    end
    return true
end

-- 旧版 propertyTemplate 是位掩码：1 Nil、2 Number、4 Bool、8 String、16 Table、
-- 32 Font、64 Material、128 Color、256 Text。DGS 4 的属性校验不再用位掩码，
-- 但这个导出保留旧算法给还在按模板判断类型的脚本用。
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

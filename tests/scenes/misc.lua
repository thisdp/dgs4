-- 零散导出：dgsGetSide/dgsSetSide、dgsListPropertyTypes
-- 旧版快照（3.523）的 meta.xml 仍导出 dgsGetSide/dgsSetSide，但实现已经删了。
-- 这里给 DGS 3 补上 DGS 3.519 最后一份实现（转给 dgsSetPositionAlignment /
-- dgsGetPositionAlignment），这样才能和 DGS 4 的兼容版对照。
if version == "dgs3" and type(Sim.resources.dgs.env.dgsSetSide) ~= "function" then
    local setAlignment, getAlignment = dgsSetPositionAlignment, dgsGetPositionAlignment
    function dgsSetSide(handle, which, where)
        if which == "lor" then
            setAlignment(handle, where)
        elseif which == "tob" then
            setAlignment(handle, nil, where)
        end
        return true
    end
    function dgsGetSide(handle, which)
        local horizontal, vertical = getAlignment(handle)
        if which == "lor" then
            return horizontal
        elseif which == "tob" then
            return vertical
        end
    end
end

note("api", type(dgsGetSide), type(dgsSetSide), type(dgsListPropertyTypes))

local window = dgsCreateWindow(100, 100, 300, 200, "", false)
local button = dgsCreateButton(20, 30, 80, 30, "OK", false, window)
note("default", dgsGetPositionAlignment(button), dgsGetSide(button, "lor"), dgsGetSide(button, "tob"))
dgsSetSide(button, "lor", "right")
dgsSetSide(button, "tob", "bottom")
note("set", dgsGetPositionAlignment(button), dgsGetSide(button, "lor"), dgsGetSide(button, "tob"))
note("position", dgsGetPosition(button, false, true))

for _, value in ipairs({ 0, 1, 2, 3, 7, 8, 16, 32, 64, 128, 255, 256, 511 }) do
    local types = dgsListPropertyTypes(value)
    note("property " .. value, table.concat(types, ","))
end
note("not number", dgsListPropertyTypes("number"), dgsListPropertyTypes({}))

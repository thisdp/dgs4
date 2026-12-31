-- Miscellaneous exports: dgsGetSide/dgsSetSide, dgsListPropertyTypes
-- The old snapshot's (3.523) meta.xml still exports dgsGetSide/dgsSetSide, but the implementation was removed.
-- Here DGS 3 is given the last DGS 3.519 implementation (forwarded to dgsSetPositionAlignment /
-- dgsGetPositionAlignment), so it can be compared with DGS 4's compatibility version.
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

-- Deferred root table compaction: mixing deletion, insertion and within-layer reordering, without reading the root table early.
if version ~= "dgs4" then return end
local dgs = Sim.resources.dgs.env
local function label()
    return dgs.dgsLabel(nil, 0, 0, 10, 10, "root")
end
local a, b, c, d, e = label(), label(), label(), label(), label()
local handle = a.dt.element
local native, logical = 0, 0
addEventHandler("onClientElementDestroy", handle, function() native = native + 1 end, false)
addEventHandler("onDgsDestroy", handle, function() logical = logical + 1 end, false)
destroyElement(handle)
assert(native == 1 and logical == 1 and not isElement(handle), "原生和 DGS 销毁事件各发一次")
b:destroy()
e:destroy()
local f = label()
dgs.dgsLowerElement(f)
dgs.dgsSetRootLayerIndex(d, 2)
dgs.dgsSetElementLayer(c, "bottom")
local roots = dgs.dgsGetRootElements()
assert(#roots == 3 and roots[1] == c and roots[2] == f and roots[3] == d, "整理后根级顺序")
c:destroy()
f:destroy()
d:destroy()
assert(#dgs.dgsGetRootElements() == 0, "无残留根元素")
local g = label()
assert(#dgs.dgsGetRootElements() == 1 and dgs.dgsGetRootElements()[1] == g, "清空后重新插入")
note("根表批量销毁与重排", "全部通过")

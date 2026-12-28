-- 根级元素的顺序：bottom < center < top；同层后建的在上面；dgsLowerElement 放到
-- 本层最底下。随机建 200 个、反复改层/前后移动/设层内序号，每一步都和旧写法的
-- 顺序表逐个元素比对。根表的成员缓存、从尾往前找都不能改变这四条规则。
-- 只测 DGS4（用的是 DGS4 的根表和内部元素类）。
if version ~= "dgs4" then return end
local dgs = Sim.resources.dgs.env
local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL", name, tostring(got), "应为", tostring(want))
    end
end

-- 先建再毁一个，把元素模块的懒加载做掉，免得它偷偷动根表
local warm = dgs.dgsImage(nil, 0, 0, 1, 1)
warm:destroy()

math.randomseed(20261228)
local ref = {}
for i, element in ipairs(dgs.dgsGetRootElements()) do ref[i] = element end

-- 旧写法：从头往后扫的 rootIndex / layerSlot。只用来生成参考顺序。
local layerOrder = { bottom = 1, center = 2, top = 3 }
local function clamp(value, low, high)
    if value < low then return low elseif value > high then return high else return value end
end
local function oldRootIndex(element)
    for i = 1, #ref do
        if ref[i] == element then return i end
    end
end
local function oldLayerSlot(layer, atBack)
    local order = layerOrder[layer or "center"] or 2
    for i = 1, #ref do
        local other = layerOrder[ref[i].dt.layer or "center"] or 2
        if other > order or atBack and other == order then return i end
    end
    return #ref + 1
end
local function oldAdd(element)
    if oldRootIndex(element) then return end
    table.insert(ref, oldLayerSlot(element.dt.layer), element)
end
local function oldRemove(element)
    local i = oldRootIndex(element)
    if i then table.remove(ref, i) end
end
local function oldSetLayer(element)
    oldRemove(element)
    table.insert(ref, oldLayerSlot(element.dt.layer), element)
end
local function oldReorder(element, toBack)
    local i = oldRootIndex(element)
    if i then
        table.remove(ref, i)
        table.insert(ref, oldLayerSlot(element.dt.layer, toBack), element)
    end
end
local function oldSetCurrentLayerIndex(element, wanted)
    local layer = element.dt.layer or "center"
    oldRemove(element)
    local first, count = 0, 0
    for i, item in ipairs(ref) do
        if (item.dt.layer or "center") == layer then
            if first == 0 then first = i end
            count = count + 1
        end
    end
    if first == 0 then first = oldLayerSlot(layer, true) end      -- 旧写法放到整张表最后，会盖住上面的层；这是有意改的
    table.insert(ref, first + clamp(wanted, 1, count + 1) - 1, element)
end

local function compare(label)
    local actual = dgs.dgsGetRootElements()
    if #actual ~= #ref then
        bad = bad + 1
        if bad <= 5 then note("FAIL", label, "长度", #actual, "应为", #ref) end
        return
    end
    for i = 1, #actual do
        if actual[i] ~= ref[i] then
            bad = bad + 1
            if bad <= 5 then note("FAIL", label, "第 " .. i .. " 个不一样") end
            return
        end
    end
end

local layers = { "bottom", "center", "top" }
local created = {}
for i = 1, 200 do
    local element = dgs.dgsImage(nil, 0, 0, 1, 1)
    created[#created + 1] = element
    oldAdd(element)
    compare("create " .. i)

    -- 建成后再打乱层：每次 setLayer 都要从根表拿掉再按新层插回去
    dgs.dgsSetElementLayer(element, layers[math.random(1, 3)])
    oldSetLayer(element)
    compare("layer " .. i)

    if math.random() < 0.35 then
        local other = created[math.random(1, #created)]
        if math.random() < 0.5 then
            dgs.dgsLowerElement(other)
            oldReorder(other, true)
        else
            dgs.dgsRaiseElement(other)
            oldReorder(other, false)
        end
        compare("reorder " .. i)
    end
end

-- compat 的 dgsSetCurrentLayerIndex 以前直接 table.remove/insert gRenderRoots；
-- 现在走根表函数，也要和旧算法一致。
for i = 1, 40 do
    local element = created[math.random(1, #created)]
    local wanted = math.random(1, 5)
    dgs.dgsSetCurrentLayerIndex(element.dt.element, wanted)
    oldSetCurrentLayerIndex(element, wanted)
    compare("layer index " .. i)
end

-- 这一层只有它自己时，设序号也不能跑到上面的层里
do
    local bottoms = {}
    for _, element in ipairs(created) do if element.dt.layer == "bottom" then bottoms[#bottoms + 1] = element end end
    for i = 2, #bottoms do
        dgs.dgsSetElementLayer(bottoms[i], "center")
        oldSetLayer(bottoms[i])
    end
    dgs.dgsSetCurrentLayerIndex(bottoms[1].dt.element, 1)
    oldSetCurrentLayerIndex(bottoms[1], 1)
    compare("only one in layer")
    eq("最底层还在最底下", dgs.dgsGetRootElements()[1] == bottoms[1], true)
end

-- 按创建顺序销毁（批量删根元素时位置提示要能跟上，剩余顺序也不能变）
for i = 1, #created do
    created[i]:destroy()
    oldRemove(created[i])
    compare("destroy " .. i)
end
eq("errors", Sim.errors or 0, 0)

note("root order", bad == 0 and "全部通过" or (bad .. " 项没过"))

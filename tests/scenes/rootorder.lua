-- Root element order: bottom < center < top; within a layer, later-created ones are on top; dgsLowerElement puts one
-- at the bottom of its layer. Randomly create 200 elements, repeatedly change layers/move before/after/set the slot within the layer, and compare each step element by element against the old code's
-- order list. The root table's membership cache and searching from the tail backwards must not change these four rules.
-- Only tests DGS4 (uses DGS4's root table and internal element classes).
if version ~= "dgs4" then return end
local dgs = Sim.resources.dgs.env
local bad = 0
local function eq(name, got, want)
    if got ~= want then
        bad = bad + 1
        note("FAIL", name, tostring(got), "应为", tostring(want))
    end
end

-- Create and destroy one first to finish lazy-loading the element module, so it does not quietly touch the root table
local warm = dgs.dgsImage(nil, 0, 0, 1, 1)
warm:destroy()

math.randomseed(20261228)
local ref = {}
for i, element in ipairs(dgs.dgsGetRootElements()) do ref[i] = element end

-- Old approach: rootIndex / layerSlot scanning forward from the head. Used only to generate the reference order.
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
    if first == 0 then first = oldLayerSlot(layer, true) end      -- The old approach placed it at the end of the whole table, covering layers above; this change is intentional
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

    -- Shuffle layers after creation: every setLayer removes from the root table and reinserts according to the new layer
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

-- The compat dgsSetCurrentLayerIndex used to table.remove/insert gRenderRoots directly;
-- now it goes through the root table functions and must also match the old algorithm.
for i = 1, 40 do
    local element = created[math.random(1, #created)]
    local wanted = math.random(1, 5)
    dgs.dgsSetCurrentLayerIndex(element.dt.element, wanted)
    oldSetCurrentLayerIndex(element, wanted)
    compare("layer index " .. i)
end

-- When it is the only one in its layer, setting the index must not move it into a higher layer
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

-- Destroy in creation order (when batch-deleting root elements the position hint must keep up, and the remaining order must not change)
for i = 1, #created do
    created[i]:destroy()
    oldRemove(created[i])
    compare("destroy " .. i)
end
eq("errors", Sim.errors or 0, 0)

note("root order", bad == 0 and "全部通过" or (bad .. " 项没过"))

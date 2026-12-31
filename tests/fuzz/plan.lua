-- Own PRNG: the two DGS libraries may consume Lua's global math.random differently.
local P = {}
local types = {"Label","Button","Window","Edit","Memo","CheckBox","RadioButton","SwitchButton",
    "ProgressBar","ScrollBar","ScrollPane","GridList","ComboBox","Selector","Image"}
local containers = { Window=true, ScrollPane=true, Image=true }
local textTypes = { Label=true, Button=true, Window=true, Edit=true, Memo=true,
    CheckBox=true, RadioButton=true, SwitchButton=true, ComboBox=true }
local texts = {"alpha", "two words", "", "中文换行", "العربية", "#FF8000color", "line\ntwo"}
local function pick(r, t) return t[r(1, #t)] end

function P.generate(seed, coverage)
    local state = seed % 2147483646 + 1
    local function r(lo, hi)
        state = (state * 48271) % 2147483647
        return lo + state % (hi - lo + 1)
    end
    local plan, kind, parents, dead, origins, layered, byRatio = {}, {}, {}, {}, {}, {}, {}
    local function add(...) plan[#plan + 1] = {...} end
    -- dgs3 的悬停是画的时候算的，移动鼠标后要过一帧再按，不然用的是上一帧的部位
    local function click(x, y, button)
        -- 300 毫秒：dgs3 刚点过别的元素时，这一次点击不计入连击
        add("move", x, y)
        add("frame", 2, 150)
        add("click", x, y, button)
        if r(1,4) == 1 then add("click", x, y, button) end      -- 连点两下
    end
    local hidden, disabled = {}, {}
    local function enclosed(id, wanted)
        repeat
            id = parents[id]
            if kind[id] == wanted then return true end
        until not id or id == 0
        return false
    end
    local function off(id)
        while id and id ~= 0 do
            if hidden[id] or disabled[id] then return true end
            id = parents[id]
        end
        return false
    end
    local n, steps = r(5, 30), r(50, 200)
    local function parentFor(id)
        if r(1, 3) ~= 1 then return 0 end
        local valid = {}
        for j = 1, #kind do
            if j ~= id and not dead[j] and containers[kind[j]] then
                local p = parents[j]
                while p and p ~= 0 and p ~= id do p = parents[p] end
                if p ~= id then valid[#valid + 1] = j end
            end
        end
        return #valid > 0 and pick(r, valid) or 0
    end
    local function pos(rel)
        if rel then return r(0, 16)/20, r(0, 16)/20 end
        return r(8, 545), r(12, 310)
    end
    local function size(rel)
        if rel then return r(2, 12)/20, r(2, 10)/20 end
        return r(45, 250), r(22, 145)
    end
    -- 单行输入框里的换行符：dgs3 原样留着，dgs4 换成空格
    local function textFor(t)
        local text = pick(r, texts)
        if t == "Edit" then text = text:gsub("\n", " ") end
        -- 从右往左的文字里光标在哪，dgs3 不管；画面由场景 rtl* 对比
        if (t == "Edit" or t == "Memo") and text:find("[\216-\219]") then text = "alpha" end
        return text
    end
    for i=1,n do
        local t = pick(r, types)
        local rel = r(1, 4) == 1
        -- dgsCreateWindow 没有 parent 参数（第 7 个是标题颜色）；要放进容器时靠后面的 dgsSetParent
        local parent, x, y = t == "Window" and 0 or parentFor(i), pos(rel)
        local w,h = size(rel)
        if t == "ScrollBar" then        -- 竖的滚动条：又窄又长，不然两个箭头就叠在一起了
            if rel then w, h = r(2,3)/40, r(8,14)/20 else w, h = r(12,24), r(80,200) end
        end
        if t == "Window" and not rel then w, h = math.max(w, 60), math.max(h, 60) end      -- 再小的话，在边上点一下 dgs3 就撑到 60
        kind[i], parents[i] = t, parent
        byRatio[i] = rel
        origins[i] = {math.floor((x+w/2)*(rel and 640 or 1)), math.floor((y+h/2)*(rel and 360 or 1))}
        add("create", i, t, parent, x, y, w, h, rel, textFor(t))
        if t == "GridList" then
            add("call", i, "dgsGridListAddColumn", "A", 0.4)
            add("call", i, "dgsGridListAddColumn", "B", 0.5)
            for row=1,3 do add("call", i, "dgsGridListAddRow", nil, textFor("Edit"), tostring(row)) end
        elseif t == "ScrollPane" then
            add("call", i, "dgsSetProperty", "changeOrder", false)      -- 点一下提到最前时，dgs3 会盖住自己的滚动条
        elseif t == "ComboBox" or t == "Selector" then
            for j=1,3 do add("call", i, "dgs"..t.."AddItem", pick(r,texts)) end
        end
    end
    add("frame", 2)
    for _=1,steps do
        local id, which = r(1,n), r(1,21)
        while dead[id] do id = id % n + 1 end
        local t = kind[id]
        if which == 2 and t == "ScrollBar" then which = 1 end
        -- dgs3 搬动滚动面板时滚动条留在原地；里面的东西搬动、变大变小、挪走时不重算要不要滚动条
        local inPane = kind[parents[id]] == "ScrollPane"
        if which == 1 and t == "ScrollPane" or (which <= 2 or which == 8) and inPane then which = 4 end
        if which == 1 or which == 2 then
            local rel = r(1, 4) == 1
            local x,y
            if t == "ScrollPane" or t == "GridList" or t == "Memo" then rel = false end     -- 按比例搬动时，dgs3 的内部滚动条留在原地
            if which == 1 then x,y = pos(rel) else x,y = size(rel) end
            if r(1, 12) == 1 then
                x = pick(r, rel and {0,-0.125,2} or {0,-12,1800})
                -- DGS3 会把负尺寸的窗口/图片/进度条反画。仍测负坐标和零尺寸。
                if which == 2 and (t == "Window" or t == "Image" or t == "ProgressBar") then x = math.max(0,x) end
            end
            byRatio[id] = byRatio[id] or rel
            add("call", id, which == 1 and "dgsSetPosition" or "dgsSetSize", x, y, rel)
        elseif which == 3 and textTypes[t] and t ~= "SwitchButton" then     -- 开关的文字是 textOn/textOff
            add("call", id, "dgsSetText", textFor(t))
        elseif which == 4 then
            add("call", id, "dgsSetProperty", "alpha", pick(r,{0,0.25,0.75,1}))
        elseif which == 5 then
            hidden[id] = r(0,1) ~= 0
            add("call", id, "dgsSetVisible", not hidden[id])
        elseif which == 6 and t ~= "ScrollPane" then       -- dgs3 停用滚动面板后，它的滚动条还挡着鼠标、还能点
            disabled[id] = r(0,1) ~= 0
            add("call", id, "dgsSetEnabled", not disabled[id])
        elseif which == 7 then
            layered[id] = true
            add("call", id, "dgsSetLayer", pick(r,{"bottom","center","top"}))
        elseif which == 8 then
            local p = parentFor(id)
            -- 不比的两种：换过层级再脱离上级，dgs3 回到中间层，dgs4 留在设的那层；
            -- 按比例定大小的放进滚动面板，dgs3 用旧的像素大小算要不要滚动条
            -- 原来或新的上级停用、隐藏着，dgs3 换上级时不重算“继承来的”状态
            -- 按比例定大小的表格换上级时，dgs3 的列宽会算成负数
            if not layered[id] and not (byRatio[id] and (kind[p] == "ScrollPane" or t == "GridList")) and not off(id) and not off(p) then
                parents[id] = p
                add("parent", id, p)
            end
        elseif which == 9 and id ~= 1 and not containers[t] then
            -- Only destroy the leaf-style controls here: retain at least one live target.
            dead[id] = true
            add("destroy", id)
        elseif which == 10 then
            add("move", r(0,620), r(0,360))
        elseif which == 11 then
            click(r(0,620), r(0,360), pick(r,{"left","left","right"}))
        elseif which == 12 then
            add("frame", 2)
            add("wheel", r(0,1)==0, r(1,2))
        elseif which == 13 then
            add("type", textFor("Edit"))        -- 键盘打不出换行符
        elseif which == 14 then
            add("press", pick(r,{"arrow_l","arrow_r","arrow_u","arrow_d","tab","enter","backspace","delete","home","end"}))
        elseif which == 15 then
            local p = origins[id]; click(p[1], p[2], "left")
        elseif which == 16 then
            if t == "ProgressBar" then add("call", id, "dgsProgressBarSetProgress", pick(r,{0,13,50,99,100}))
            elseif t == "ScrollBar" then add("call", id, "dgsScrollBarSetScrollPosition", r(0,100))
            elseif t == "GridList" then add("call", id, "dgsGridListSetSelectedItem", r(1,3), r(1,2))
            elseif t == "Selector" or t == "ComboBox" then add("call", id, "dgs"..t.."SetSelectedItem", r(1,3))
            elseif t == "RadioButton" or t == "CheckBox" then add("call", id, "dgs"..t.."SetSelected", r(0,1)==0)
            elseif t == "SwitchButton" then add("call", id, "dgsSwitchButtonSetState", r(0,1)==0)
            else add("call", id, "dgsSetAlpha", r(0,10)*0.1) end
        elseif which == 17 then
            -- 不用 dgsSetCurrentLayerIndex：dgs3 把滚动面板的内部滚动条也排进根层级，同一个序号在两版里不是同一个位置
            -- 有内部滚动条的控件不提：dgs3 提到最前时把自己的滚动条落在后面
            local action = pick(r,{"dgsBringToFront","dgsMoveToBack"})
            if t ~= "ScrollPane" and t ~= "GridList" and t ~= "Memo" and t ~= "ComboBox" then
                if action == "dgsBringToFront" and enclosed(id, "ScrollPane") then
                    -- DGS3 忽略外层面板的 changeOrder=false。只提当前元素，保留初始面板层级。
                    add("call", id, action, nil, true)
                else add("call", id, action) end
            end
        elseif which == 18 then
            add("call", id, "dgsSetProperty", "postGUI", r(0,1)==0)
        elseif which == 19 and t == "Edit" then
            add("call", id, "dgsEditSetMasked", r(0,1)==0)
        elseif which == 20 then
            local x, y = r(10,500), r(10,300)
            add("move", x, y)
            add("frame", 2, 150)
            add("drag", x, y, r(10,500), r(10,300), r(1,3))
        else
            add("frame", r(2,4))        -- 至少两帧：鼠标下换了谁，两版会差一帧知道
        end
    end
    -- Optional component fixture: the base seed keeps an unchanged PRNG stream and plan.
    -- Build visible geometry after the generic steps; selection is exercised by API and click.
    if coverage == "tabs-menu" then
        local panel, first, second, menu, leftLabel, rightLabel = n+1, n+2, n+3, n+4, n+5, n+6
        local x,y = r(15,65),r(18,70)
        add("create",panel,"TabPanel",0,x,y,250,155,false)
        add("call",panel,"dgsSetLayer","top")
        add("create",first,"Tab",panel,0,0,0,0,false,"First")
        add("create",second,"Tab",panel,0,0,0,0,false,"第二页")
        add("create",leftLabel,"Label",first,8,8,140,24,false,"First contents")
        add("create",rightLabel,"Label",second,8,8,140,24,false,"第二页内容")
        add("call",panel,"dgsSetSelectedTab",2)
        click(x+12,y+8,"left")
        add("create",menu,"Menu",0,360,90,150,140,false)
        add("call",menu,"dgsMenuAddItem",textFor("Edit"),"one")
        add("call",menu,"dgsMenuAddSeparator")
        add("call",menu,"dgsMenuAddItem","Next","two")
        add("call",menu,"dgsMenuShow",360,90)
        click(371,98,"left")
        if r(1,2)==1 then add("call",menu,"dgsMenuHide") end
        add("frame",3)
    end
    return plan
end

-- Lua source is shared by replay and the standalone reproducer, without runtime code from the game log.
function P.literal(v)
    if type(v) == "string" then return (("%q"):format(v):gsub("\\\n","\\n")) end
    if type(v) == "table" then
        local f = {}
        for i=1,table.maxn(v) do f[i] = P.literal(v[i]) end
        return "{" .. table.concat(f, ", ") .. "}"
    end
    return tostring(v)
end
local Q = P.literal
function P.expression(op)
    local action, id = op[1], op[2]
    local e = "E["..tostring(id).."]"
    if action == "create" then
        local t, p = op[3], op[4]
        if t == "Tab" then return "dgsCreateTab("..Q(op[10])..", E["..p.."])" end
        local a = {}
        for i=5,8 do a[#a+1] = Q(op[i]) end
        if t == "Image" then a[#a+1] = "nil"
        elseif t == "SwitchButton" then a[#a+1] = Q(op[10]); a[#a+1] = '"off"'; a[#a+1] = "false"
        elseif t == "CheckBox" then a[#a+1] = Q(op[10]); a[#a+1] = "false"
        elseif t == "ScrollBar" then a[#a+1] = "false"
        elseif textTypes[t] then a[#a+1] = Q(op[10]) end
        a[#a+1] = Q(op[9])
        if t ~= "Window" then a[#a+1] = p == 0 and "nil" or ("E["..p.."]") end
        return "dgsCreate"..t.."("..table.concat(a,", ")..")"
    elseif action == "call" then
        local a = {e}
        for i=4,table.maxn(op) do a[#a+1] = Q(op[i]) end
        return op[3].."("..table.concat(a,", ")..")"
    elseif action == "parent" then return "dgsSetParent("..e..", "..(op[3]==0 and "nil" or ("E["..op[3].."]"))..")"
    elseif action == "destroy" then return "destroyElement("..e..")"
    else
        local names = {frame="step", move="move", click="click", wheel="wheel", type="type", press="press", drag="drag"}
        local a = {}
        for i=2,table.maxn(op) do a[#a+1] = Q(op[i]) end
        return "Sim."..assert(names[action]).."("..table.concat(a,", ")..")"
    end
end
return P

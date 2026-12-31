-- Run from the DGS4 Git worktree with lua5.1. The launcher keeps it offline in Docker.
local basedir = "tests/fuzz/"
local P, G, K = dofile(basedir.."plan.lua"), dofile(basedir.."getters.lua"), dofile(basedir.."known.lua")
local export = dofile("tests/sim/export.lua")
local out, first, count = assert(arg[1]), tonumber(arg[2]) or 1, tonumber(arg[3]) or 1
local graphics, minimize = arg[4] == "screens", arg[5] == "reduce"
local refs = assert(os.getenv("DGS3"), "set DGS3 to the folder of the old dgs (https://github.com/thisdp/dgs)")
local function pack(...) return {n=select("#",...),...} end
local function safe(v) return tostring(v):gsub("[\r\n\t]", " "):sub(1,4000) end
local function err(s) return "error:"..s end
local function keys(t)
    local a={}; for k in pairs(t) do a[#a+1]=k end; table.sort(a); return a
end
local function world(version)
    local S = dofile("tests/sim/mta.lua")
    S.width, S.height, S.cursor.x, S.cursor.y = 640,360,580,340
    local _, res = S.load("dgs", version==3 and refs or ".")
    assert(not S.errors, "DGS "..version.." 启动失败")
    local env = S.load("fuzz", basedir, {scripts={}})
    assert(S.run(env, 'loadstring(exports.dgs:dgsImportFunction())()'))
    env.E, env.Sim = {}, S
    local test = { S=S, env=env, res=res, ids={}, events={}, kinds={}, cache={}, errorCount=0, stepErrors={}, paneBars={}, version=version }
    local originalLog = S.log
    S.log = function(level, msg, context)
        if level == 1 then
            test.errorCount = test.errorCount + 1
            test.stepErrors[#test.stepErrors+1] = tostring(msg):match("^[^\n]+") or "unknown"
        elseif S.verbose then
            originalLog(level,msg,context)
        end
    end
    function test.handle(h)
        local id = test.ids[h]
        if id then return "E"..id end
        local d = S.info[h]
        if not d then return type(h) end
        if h==S.root then return "root" end
        if h==res.root then return "dgs-root" end
        local parent, ptype = d.parent, nil
        for _=1,5 do
            if not parent then break end
            ptype = test.kinds[test.ids[parent]]
            if ptype then break end
            local pi = S.info[parent]
            parent = pi and pi.parent
        end
        return d.type..(ptype and ("@"..ptype) or "")
    end
    local function value(x, seen, depth)
        local t = type(x)
        if t=="userdata" then return "<"..test.handle(x)..">" end
        if t=="number" then
            if x~=x then return "nan" end
            if x==math.huge or x==-math.huge then return tostring(x) end
            return ("%.9g"):format(x==0 and 0 or x)
        elseif t=="string" then return P.literal(x)
        elseif t~="table" then return tostring(x):match("^function:") and "<function>" or tostring(x) end
        if depth>8 then return "<depth>" end
        seen=seen or {}
        if seen[x] then return "<cycle>" end
        seen[x]=true
        local a={}
        for k,v in pairs(x) do a[#a+1]=value(k,seen,depth+1).."="..value(v,seen,depth+1) end
        table.sort(a); seen[x]=nil
        return "{"..table.concat(a,",").."}"
    end
    function test.tuple(x)
        if x.n==0 then return "()" end
        if x.n==1 then return "("..value(x[1],nil,0)..")" end
        local a={}
        for i=1,x.n do a[i]=value(x[i],nil,0) end
        return "("..table.concat(a,",")..")"
    end
    for _,event in ipairs(keys(S.events or {})) do
        if event:match("^onDgs") and not event:match("%-C$") then
            env.addEventHandler(event, env.root, function(...)
                local events = test.events
                events[#events+1] = {event,env.source,pack(...)}
            end, true, "high")
        end
    end
    env.showCursor(true)
    S.move(580,340)
    S.step(2)
    test.events={}
    function test.step(op)
        local action,id = op[1],op[2]
        test.events,test.stepErrors={},{}
        local prev = test.errorCount
        if (action=="call" or action=="destroy" or action=="parent" or action=="hit") and not S.isElement(env.E[id])
            or action=="parent" and op[3]~=0 and not S.isElement(env.E[op[3]])
            or action=="create" and op[4]~=0 and not S.isElement(env.E[op[4]]) then
            return "(skip)", {}, false
        end
        local expr = P.expression(op)
        local fn = test.cache[expr]
        if not fn then
            fn = assert(loadstring("return table.packFuzz("..expr..")", "=fuzz:"..(action=="call" and op[3] or action)))
            test.cache[expr]=fn; env.table.packFuzz = pack
        end
        local ok, result = S.run(env,fn)
        if action=="create" and ok and S.isElement(result[1]) then
            env.E[id], test.ids[result[1]], test.kinds[id] = result[1], id, op[3]
            if op[3] == "ScrollPane" then
                local bars = env.dgsScrollPaneGetScrollBar(result[1])
                if type(bars) == "table" then
                    for _,bar in ipairs(bars) do test.paneBars[bar] = "E"..id end
                end
            end
        end
        if action=="create" then S.step(2) end      -- 新元素要过一两帧才能点到、指到
        return ok and test.tuple(result) or err("lua"), test.events, test.errorCount>prev
    end
    return test
end
local function getterLabel(q)
    if not q.label then q.label=q[1]..(#q[2]>0 and (" "..P.literal(q[2])) or "") end
    return q.label
end
local function getter(w, q, handle)
    local fn = w.env[q[1]]
    if type(fn)~="function" then return err("unavailable") end
    local prev = w.errorCount
    local t
    if handle then t=pack(pcall(fn,handle,unpack(q[2]))) else t=pack(pcall(fn,unpack(q[2]))) end
    if not t[1] or w.errorCount>prev then return err("lua") end
    for i=1,t.n do t[i]=t[i+1] end; t.n=t.n-1
    return w.tuple(t)
end
local function eventList(w, ev, common, context, target)
    local by, order = {}, {}
    for _,e in ipairs(ev) do
        local name, src, args = e[1], w.handle(e[2]), e[3]
        src = K.eventSource(name,src,w.paneBars[e[2]],w.kinds[w.ids[e[2]]],args,context,w.version)
        if src and common[name] and K.event(name,src,args,context,target) then
            if not by[name] then by[name]={} end
            local row = src..w.tuple(args)
            -- dgs3 点别处时会对同一个元素连发两次 Blur
            if name == "onDgsBlur" and by[name][#by[name]] == row then row = nil end
            -- 选中文字后打字：dgs3 删选区和插入各发一次
            if name == "onDgsTextChange" and context == "type" and by[name][#by[name]] == row then row = nil end
            if row then by[name][#by[name]+1] = row end
            if row and name ~= "onDgsRender" and name ~= "onDgsMouseEnter" and name ~= "onDgsMouseLeave" then order[#order+1] = name end
        end
    end
    if by.onDgsDestroy then table.sort(by.onDgsDestroy) end        -- 子元素谁先销毁：dgs3 从前往后，dgs4 从后往前
    return by, order
end
local function difference(plan, screens, only)
    local a,b = world(3),world(4)
    local global, getFamily = G.make(a.res.exports)
    local common = {}
    for ev in pairs(a.S.events or {}) do common[ev]=true end
    local groups, checked, muted, reparented, dragged, wheeled = {},0,{},false,false,false
    local mutedSet, reasons = {}, {}
    local function saveScreens(beforeA,beforeB)
        export(a.S,{{frame=beforeA,name="last"}},screens.."_dgs3")
        export(b.S,{{frame=beforeB,name="last"}},screens.."_dgs4")
    end
    for i,op in ipairs(plan) do
        local action, id = op[1], op[2]
        reparented, dragged = reparented or action=="parent", dragged or action=="drag"
        wheeled = wheeled or action=="wheel"
        local opName = action=="call" and op[3] or action=="create" and ("create:"..op[3]) or action
        local beforeA,beforeB = a.S.frame,b.S.frame
        -- Sim.step may prune old draw lists during a multi-frame input operation.
        if screens and #muted==0 then
            a.S.keepFrames,b.S.keepFrames = {[beforeA]=true},{[beforeB]=true}
        end
        local ra, ea, xa = a.step(op)
        local rb, eb, xb = b.step(op)
        local found
        local function add(k,l,r, target, q)
            if l==r or K.nothing[l] and K.nothing[r] and not k:match("^e") then return end
            l, r = l:gsub("@%w+>",">"), r:gsub("@%w+>",">")         -- 内部零件挂在谁下面两版不同
            if l==r then return end
            if k:find("dgsGetPosition {false, true}",1,true) then       -- 滚动中的位置：两版的缓动不同，dgs4 取整到像素
                if wheeled then return end
                local x1,y1 = l:match("^%((%-?[%d.]+),(%-?[%d.]+)%)$")
                local x2,y2 = r:match("^%((%-?[%d.]+),(%-?[%d.]+)%)$")
                if x1 and x2 and math.abs(x1-x2)<2 and math.abs(y1-y2)<2 then return end
            end
            for _,p in ipairs(muted) do if k==p or k:match(p) then return end end
            local known = K.mute(k,action,l,r,reparented,dragged)
            if known then
                local fresh=false
                for _,p in ipairs(known) do
                    if not mutedSet[p] then
                        mutedSet[p]=true
                        muted[#muted+1]=p
                        fresh=true
                    end
                end
                if fresh then reasons[#reasons+1] = opName..": "..k end
                return
            end
            if only and (only.key~=k or only.a~=l or only.b~=r or only.op~=opName or only.target~=target) then return end
            if not groups[k] then groups[k] = {key=k,a=l,b=r,i=i,target=target,query=q,op=opName} end
            found=true
        end
        if xa and not xb and K.dgs3OnlyError(a.stepErrors) then     -- dgs3 自己出错，后面的画面和事件都不可信
            if screens and #muted==0 then
                saveScreens(beforeA,beforeB)
                return groups,checked,"before-dgs3-error",a.stepErrors[1],i-1
            end
            return groups,checked,"dgs3-error",a.stepErrors[1]
        elseif xa~=xb then add("error:"..opName,tostring(xa),tostring(xb))
        else add("return:"..opName,ra,rb) end
        local av, ao = eventList(a,ea,common,action,"E"..tostring(id))
        local bv, bo = eventList(b,eb,common,action,"E"..tostring(id))
        if action=="create" and op[3]=="ComboBox" then K.combo(av,bv,bo,"onDgsCreate")
        elseif action=="destroy" and a.kinds[id]=="ComboBox" then K.combo(av,bv,bo,"onDgsDestroy") end
        local counts = true
        for ev in pairs(av) do
            local l,r = av[ev],bv[ev] or {}
            if #l~=#r then counts=false end
            add("event:"..ev,table.concat(l,";"),table.concat(r,";"))
        end
        for ev in pairs(bv) do
            if not av[ev] then counts=false; add("event:"..ev,"",table.concat(bv[ev],";")) end
        end
        if counts and action~="press" then add("order",table.concat(ao,","),table.concat(bo,",")) end
        if found and only then return groups,checked end
        local function compareGetter(key, q, ha, hb, j)
            local label = getterLabel(q)
            if K.skipGetters[q[1]] or K.skipGetter[q[1]] or j and K.skipGetter[(a.kinds[j] or "")..":"..label] then return end
            -- 放在容器里、按像素定的位置：容器变大变小后 dgs3 的相对值还是旧的
            if ha and q[2][1]==true and (q[1]=="dgsGetPosition" or q[1]=="dgsGetSize")
                and not K.nothing[getter(a,{"dgsGetParent",{}},ha)] then return end
            -- 带颜色码的文字：dgs3 把颜色码也算进宽度，画的时候又不画。阿拉伯文：dgs4 按连写后的宽度算
            if ha and q[1]:match("GetText[ES]%a+$") and (getter(a,{"dgsGetText",{}},ha):match("[#\216-\219]") or getter(a,{"dgsGetText",{}},ha):find("\\n",1,true)) then return end
            local left,right = getter(a,q,ha),getter(b,q,hb)
            if left=="error:lua" and right~="error:lua" then checked=checked+1; return end       -- dgs3 自己报错
            local known = K.dgs3Getters[q[1]]
            local oldValue = K.dgs3GetterValues[q[1]]
            if not (not right:match("^error:") and (oldValue or known and left:match("^error:"))) then
                local staleVisibility = q[1]=="dgsGetVisible" and #q[2]==0 and action=="parent"
                    and id==j and (left=="(true)" and right=="(false)" or left=="(false)" and right=="(true)")
                if not staleVisibility then add(key,left,right,j,q) end
            end
            checked=checked+1
        end
        if not only or only.key:match("^get:") then
            for _,q in ipairs(global) do
                local key = "get:global:"..getterLabel(q)
                if not only or key==only.key then
                    compareGetter(key,q)
                end
            end
            for j=1,math.max(table.maxn(a.env.E),table.maxn(b.env.E)) do
                local ha,hb = a.env.E[j],b.env.E[j]
                local t = a.kinds[j] or b.kinds[j]
                if t and a.S.isElement(ha) and b.S.isElement(hb) then
                    for _,q in ipairs(getFamily(t)) do
                        local key = "get:"..t..":"..getterLabel(q)
                        if not only or key==only.key then
                            compareGetter(key,q,ha,hb,j)
                        end
                    end
                end
            end
        end
        if found and only then return groups,checked end
    end
    if screens then
        if #muted > 0 then return groups,checked,"known-state",table.concat(reasons,"; ") end
        local beforeA,beforeB=a.S.frame,b.S.frame
        a.S.keepFrames,b.S.keepFrames={[beforeA]=true},{[beforeB]=true}
        local errors = {a.errorCount,b.errorCount}
        for _,w in ipairs({a,b}) do
            w.stepErrors={}
            w.S.step(60)            -- 等滚动停下来
        end
        if a.errorCount > errors[1] and b.errorCount == errors[2] then
            saveScreens(beforeA,beforeB)
            return groups,checked,"before-dgs3-error",a.stepErrors[1],#plan
        end
        if b.errorCount > errors[2] then
            groups["error:settle"] = {i=#plan,a=tostring(a.errorCount>errors[1]),b="true",op="settle"}
        end
        saveScreens(a.S.frame,b.S.frame)
        return groups,checked,"ready"
    end
    return groups,checked,"not-requested"
end

-- ddmin keeps the same typed left/right difference, not just any failure.
local function reduce(plan, symptom)
    local subset={}
    for i=1,symptom.i do subset[i]=plan[i] end
    local size=2
    while #subset>1 do
        local n, removed = #subset, false
        local chunk=math.ceil(n/size)
        for start=1,n,chunk do
            local candidate={}
            for j=1,n do if j<start or j>=start+chunk then candidate[#candidate+1]=subset[j] end end
            if #candidate>0 and difference(candidate,nil,symptom)[symptom.key] then
                subset, size, removed = candidate, math.max(2,size-1), true
                break
            end
        end
        if not removed then
            if size>=n then break end
            size=math.min(n,size*2)
        end
    end
    local confirmed=assert(difference(subset,nil,symptom)[symptom.key],"reduction no longer reproduces")
    return subset, confirmed
end
local function emitScene(path,plan,symptom,seed)
    local f=assert(io.open(path,"w"))
    local q=P.literal
    f:write("-- sim-viewport: 640 360\n-- DGS differential case, seed ",seed,"\n-- ",safe(symptom.key),"\n-- DGS3 ",safe(symptom.a),"\n-- DGS4 ",safe(symptom.b),
        "\nlocal E = {}\nshowCursor(true)\nSim.move(580, 340)\nSim.step(2)\n")
    local event=symptom.key:match("^event:(.+)$")
    if event then
        f:write("addEventHandler(",q(event),",root,function(...) note(eventName,dgsGetType(source),...) end)\n")
    elseif symptom.key=="order" then
        f:write("local events = {}\nfor name in pairs(Sim.events) do if name:match('^onDgs') then\n",
                "    addEventHandler(name,root,function() events[#events+1]=eventName end)\nend end\n")
    end
    local last=symptom.i
    for i,op in ipairs(plan) do
        local expr=P.expression(op)
        local action,id=op[1],op[2]
        if action=="create" then
            local stmt=("E[%d] = %s; Sim.step(2)"):format(id,expr)
            if op[4]~=0 then stmt=("if isElement(E[%d]) then %s end"):format(op[4],stmt) end
            f:write(stmt,"\n")
        else
            local scoped=action=="call" or action=="destroy" or action=="parent" or action=="hit"
            local stmt=i==last and ("note('step',pcall(function() return "..expr.." end))") or expr
            if scoped then
                local guard=("isElement(E[%d])"):format(id)
                if action=="parent" and op[3]~=0 then guard=guard..(" and isElement(E[%d])"):format(op[3]) end
                stmt="if "..guard.." then "..stmt.." end"
            end
            f:write(stmt,"\n")
        end
    end
    if symptom.query then
        local args={}
        if symptom.target then args[1]="E["..symptom.target.."]" end
        for _,v in ipairs(symptom.query[2]) do args[#args+1]=q(v) end
        f:write("note('getter',pcall(",symptom.query[1],#args>0 and "," or "",table.concat(args,","),"))\n")
    elseif symptom.key=="order" then
        f:write("note('order',table.concat(events,','))\n")
    end
    if symptom.currentFrame then
        f:write("note('sim errors',Sim.errors or 0)\nshot('last', 0)\n")
    else
        if symptom.settle then f:write("Sim.step(59)\n") end
        f:write("note('sim errors',Sim.errors or 0)\nshot('last')\n")
    end
    f:close()
end

if out == "--library" then
    return {plan=P, replay=difference, emitScene=emitScene}
end
local singleKey = arg[6]
for seed=first,first+count-1 do
    local plan=P.generate(seed,arg[7])
    local path=out.."/"..seed
    local groups,checked,status,detail=difference(plan,graphics and path)
    local f=assert(io.open(path..".tsv","w"))
    f:write("seed\t",seed,"\tsteps\t",#plan,"\tprobes\t",checked,"\t",status or "not-requested","\t",safe(detail or ""), "\n")
    for _,key in ipairs(keys(groups)) do
        local g=groups[key]
        f:write(safe(key),"\t",g.i,"\t",safe(g.a),"\t",safe(g.b),"\t",g.op,"\n")
    end
    f:close()
    if minimize then
        local key=singleKey ~= "first" and singleKey or keys(groups)[1]
        if key and groups[key] then
            local reduced, symptom = reduce(plan,groups[key])
            emitScene(path.."-repro.lua",reduced,symptom,seed)
            print(("seed %d | operations %d → %d | %s"):format(seed,#plan,#reduced,key))
        elseif singleKey then
            error("seed "..seed.." has no difference "..singleKey)
        end
    end
    print(("seed %d | %d operations | %d probes | %d difference keys"):format(seed,#plan,checked,#keys(groups)))
    collectgarbage()
end

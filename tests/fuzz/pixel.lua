-- Preparation/replay CLI for the visual delta debugger.
local a = arg
arg = {"--library"}
local fuzz = dofile("tests/fuzz/fuzz.lua")
arg = a
local action, seed = a[1], tonumber(a[2])
assert(seed, "seed required")
if action == "plan" then
    local f = assert(io.open(a[3],"w"))
    for _,op in ipairs(fuzz.plan.generate(seed,a[5])) do f:write(fuzz.plan.literal(op),",\n") end
    f:close()
else
    local f = assert(io.open(a[3],"r"))
    local source = f:read("*a")
    f:close()
    local plan = assert(loadstring("return {\n"..source.."\n}", "=generated-ops"))()
    if action == "render" then
        local _,_,status,_,cutoff = fuzz.replay(plan,a[4])
        local info=assert(io.open(a[4]..".status","w"))
        info:write(status or "unknown","\n",cutoff or #plan,"\n")
        info:close()
    elseif action == "scene" then
        local info=assert(io.open(a[5],"r"))
        local status,cutoff=info:read("*l","*n")
        info:close()
        assert(cutoff and cutoff>=0 and cutoff<=#plan)
        for i=#plan,cutoff+1,-1 do plan[i]=nil end
        fuzz.emitScene(a[4],plan,{key="screenshot",a="See cmp.py result",b="See cmp.py result",
            i=#plan+1,currentFrame=status=="before-dgs3-error",settle=status=="ready"},seed)
    else error("expected plan, render or scene") end
end

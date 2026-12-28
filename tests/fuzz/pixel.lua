-- Preparation/replay CLI for the visual delta debugger.
local a = arg
arg = {"--library"}
local fuzz = dofile("tests/fuzz/fuzz.lua")
arg = a
local action, seed = a[1], tonumber(a[2])
assert(seed, "seed required")
if action == "plan" then
    local f = assert(io.open(a[3],"w"))
    for _,op in ipairs(fuzz.plan.generate(seed)) do f:write(fuzz.plan.literal(op),",\n") end
    f:close()
else
    local f = assert(io.open(a[3],"r"))
    local source = f:read("*a")
    f:close()
    local plan = assert(loadstring("return {\n"..source.."\n}", "=generated-ops"))()
    if action == "render" then fuzz.replay(plan,a[4])
    elseif action == "scene" then
        fuzz.emitScene(a[4],plan,{key="screenshot",a="See cmp.py result",b="See cmp.py result",i=#plan},seed)
    else error("expected plan, render or scene") end
end

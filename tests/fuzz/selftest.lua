-- Small deterministic checks; no resource rendering or benchmark workload.
local P = dofile("tests/fuzz/plan.lua")
local K = dofile("tests/fuzz/known.lua")
local function check(a,b)
    assert(a==b, tostring(a).." ~= "..tostring(b))
end
check(K.eventSource("onDgsFocus","internal","E2",nil,{},"click",3),"E2")
check(K.eventSource("onDgsBlur","internal","E2",nil,{},"click",4),"E2")
check(K.eventSource("onDgsTextChange","internal","E2",nil,{},"click",3),"internal")
local idle = {false,50,50,50,50}
check(K.eventSource("onDgsElementScroll","E3",nil,"ScrollBar",idle,"click",3),nil)
check(K.eventSource("onDgsElementScroll","E3",nil,"ScrollBar",idle,"click",4),"E3")
check(K.eventSource("onDgsElementScroll","E3",nil,"ScrollPane",idle,"click",3),"E3")
check(K.eventSource("onDgsElementScroll","E3",nil,"ScrollBar",{false,60,50,60,50},"click",3),"E3")
local seenRestricted, seenPosition=0,0
for seed=5001,5200 do
    local kind={}
    for _,op in ipairs(P.generate(seed)) do
        if op[1]=="create" then kind[op[2]]=op[3] end
        if op[3]=="dgsSetSize" and (kind[op[2]]=="Window" or kind[op[2]]=="Image" or kind[op[2]]=="ProgressBar") then
            assert(op[4]>=0 and op[5]>=0)
            seenRestricted=seenRestricted+1
        end
        if op[3]=="dgsSetPosition" and op[4]<0 then seenPosition=seenPosition+1 end
    end
end
assert(seenRestricted>0 and seenPosition>0)
local original, extended=P.generate(5301),P.generate(5301,"tabs-menu")
for i,op in ipairs(original) do check(P.literal(op),P.literal(extended[i])) end
local operations={}
for i=#original+1,#extended do
    local op=extended[i]
    if op[1]=="create" or op[1]=="call" then operations[op[3]]=true end
end
for _,name in ipairs({"Tab","TabPanel","Menu","dgsSetSelectedTab","dgsMenuShow"}) do assert(operations[name],name) end
print("fuzz rule and generator selftest passed")

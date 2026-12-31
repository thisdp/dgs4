-- Baseline exports are discovered, but only called with applicable signatures.
-- Global configuration/style/plugin getters need their own domain and are not guessed.
local G = {}
local common = {
    dgsGetAlpha=true, dgsGetAttachedGridList=true, dgsGetChildren=true, dgsGetChild={1},
    dgsGetClickingSound=true, dgsGetClickingSoundVolume=true, dgsGetCurrentLayerIndex=true,
    dgsGetDetectArea=true, dgsGetEnabled=true, dgsGetFont=true, dgsGetLayer=true,
    dgsGetListenedProperties=true, dgsGetParent=true, dgsGetPosition={false},
    dgsGetPositionAlignment=true, dgsGetPostGUI=true, dgsGetSize={false}, dgsGetText=true,
    dgsGetType=true, dgsGetVisible=true, dgsGetSide=true,
}
local global = {
    dgsGetCursorPosition=true, dgsGetCustomCursorColor=true, dgsGetCustomCursorEnabled=true,
    dgsGetCustomCursorSize=true, dgsGetCustomCursorType=true, dgsGetElementsInLayer={"center"},
    dgsGetDxGUINoParent=true, dgsGetFocusedGUI=true, dgsGetInputEnabled=true, dgsGetInputMode=true,
    dgsGetMouseEnterGUI=true, dgsGetMouseLeaveGUI=true, dgsGetMouseStayDelay=true,
    dgsGetMultiClickInterval=true, dgsGetScreenSize=true, dgsGetStyle=true, dgsGetSystemFont=true,
}
local function ordered(t)
    local k = {}; for name in pairs(t) do k[#k+1]=name end; table.sort(k); return k
end
local function familyArgs(t, suffix)
    if suffix == "PartOfText" then
        if t == "Memo" then return {0,1,1,1} else return {0,1} end
    end
    if suffix == "LineLength" then return {1} end
    if t == "GridList" then
        if suffix:match("^Item") then return {1,1} end
        if (suffix:match("^Row") and suffix ~= "RowCount") or
            (suffix:match("^Column") and
            suffix ~= "ColumnCount" and suffix ~= "ColumnAllWidth" and suffix ~= "ColumnHeight" and suffix ~= "ColumnRelative") then
            return {1}
        end
    end
    if t == "Menu" and suffix:match("^Item") and suffix~="ItemCount" then return {1} end
    if (t=="ComboBox" or t=="Selector") and suffix:match("^Item") and suffix~="ItemCount" then return {1} end
    return {}
end
function G.make(exports)
    local all, globalList, shared, families = ordered(exports), {}, {}, {}
    for _,name in ipairs(all) do
        if common[name] then shared[#shared+1] = {name, common[name] == true and {} or common[name]} end
        if global[name] then globalList[#globalList+1] = {name, global[name] == true and {} or global[name]} end
    end
    for _,args in ipairs({{"dgsGetEnabled",{true}},{"dgsGetVisible",{true}},{"dgsGetSize",{true}},
            {"dgsGetPosition",{true}},{"dgsGetPosition",{false,true}}}) do
        if exports[args[1]] then shared[#shared+1]=args end
    end
    for _,key in ipairs({"alpha","enabled","visible","postGUI","text","textSize","colorCoded"}) do
        if exports.dgsGetProperty then shared[#shared+1] = {"dgsGetProperty",{key}} end
    end
    return globalList, function(t)
        if families[t] then return families[t] end
        local list = {}; for i,v in ipairs(shared) do list[i]=v end
        if t=="TabPanel" and exports.dgsGetSelectedTab then list[#list+1]={"dgsGetSelectedTab",{}} end
        local prefix = "dgs"..t.."Get"
        for _,name in ipairs(all) do
            if name:sub(1,#prefix)==prefix then list[#list+1]={name,familyArgs(t,name:sub(#prefix+1))} end
        end
        families[t] = list; return list
    end
end
return G

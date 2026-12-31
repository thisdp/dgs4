-- Files that failed to load during startup: {{path = , error = }, …}. If this is not empty, the startup was incomplete
gDGSBootErrors = {}

-- Component load failures must be loud. Previously this only used outputDebugString(...,3),
-- and level 3 does not show up in any log by default — one syntax error made the whole component
-- silently disappear until someone went digging by hand. Now it reports three ways: error + chat box + debug output.
function dgsBootError(scriptPath, err)
    local msg = "[DGS4 Boot] 组件加载失败: "..scriptPath.."\n  "..tostring(err)
    outputDebugString(msg, 1)      -- level 1 = error level, goes into the log
    outputChatBox(msg, 255, 60, 60)
    gDGSBootErrors[#gDGSBootErrors + 1] = {path = scriptPath, error = tostring(err)}
end

-- Read the execution manifest: eagerly loaded files, function name -> files that run on the first call of that function,
-- and those files once more as a plain list
function dgsListScriptFiles()
    local eager, lazy, later = {}, {}, {}
    local list = xmlLoadFile("dgsComponents.xml", true)
    for _, node in ipairs(list and xmlNodeGetChildren(list) or {}) do
        local src, wake = xmlNodeGetAttribute(node, "src"), xmlNodeGetAttribute(node, "wake")
        if xmlNodeGetName(node) == "script" and src then
            if not wake then eager[#eager + 1] = src end
            if wake then later[#later + 1] = src end
            for name in (wake or ""):gmatch("[^,]+") do
                lazy[name] = lazy[name] or {}
                table.insert(lazy[name], src)
            end
        end
    end
    if list then xmlUnloadFile(list) end
    if not eager[1] then dgsBootError("dgsComponents.xml", "the list of files is missing or empty") end
    return eager, lazy, later
end

gMacroMs, gParseMs = 0, 0

function dgsLoadScript(scriptPath)
    assert(fileExists(scriptPath),"[DGS Error]Script file '"..scriptPath.."' not found!")
    local file = fileOpen(scriptPath)
    local fileContent = fileGetContents(file)
    fileClose(file)

    -- A macro-expansion failure (e.g. wrong macro argument count) makes macroReplace throw,
    -- so catch it here and avoid one bad file interrupting the whole bootloader.
    local mt0 = os.clock()
    local ok, replaced = pcall(macroReplace, fileContent)
    gMacroMs = gMacroMs + (os.clock() - mt0) * 1000
    if not ok then
        dgsBootError(scriptPath, "macroReplace: "..tostring(replaced))
        return nil
    end
    fileContent = replaced

    -- Turn this on to inspect macro expansion: an extra .processed is written next to each file
    if gDGSKeepProcessed then
        if fileExists(scriptPath..".processed") then fileDelete(scriptPath..".processed") end
        local nFile = fileCreate(scriptPath..".processed")
        fileWrite(nFile,fileContent)
        fileClose(nFile)
    end

    local pt0 = os.clock()
    local scriptBlock,err = loadstring(fileContent, "@"..scriptPath)
    gParseMs = gParseMs + (os.clock() - pt0) * 1000
    if not scriptBlock then
        dgsBootError(scriptPath, "loadstring: "..tostring(err))
        return nil
    end
    return scriptBlock
end

--[[
Files with a wake function run on first use, but they are compiled right at the start like all others.

MTA hands every text given to loadstring to its network module (netc.dll). When the player had typed a command of DGS and
that command was the first to need a file (/debugdgs), the module ended the game: exit code 0xC0000409, "terminated due
to an integrity violation". So once DGS runs there must be nothing left to compile.
]]
local compiled = {}
local function takeScript(path)
    local fn = compiled[path] or dgsLoadScript(path)
    compiled[path] = nil
    return fn
end

-- Component files run on first use: calling the class name directly triggers it; use dgsNeed(class name) when only the class itself is needed (inheritance, calling parent methods)
local wakers = {}
function dgsGenWakeUp(scriptList)
    for wakeupFncName, files in pairs(scriptList) do
        local function wake()
            wakers[wakeupFncName] = nil
            _G[wakeupFncName] = nil
            for k, v in ipairs(files) do
                takeScript(v)()
            end
            assert(_G[wakeupFncName],"[DGS Error]Wakeup function '"..wakeupFncName.."' is not overwritten")
        end
        wakers[wakeupFncName] = wake
        _G[wakeupFncName] = function(...)
            if wakers[wakeupFncName] then wake() end
            return _G[wakeupFncName](...)
        end
    end
end

function dgsNeed(name)
    if wakers[name] then wakers[name]() end
    return _G[name]
end

function dgsImmediateLoad(scriptList)
    -- A single component throwing at runtime should not stop all later components from loading.
    -- Previously this called fn() directly: one file throwing at runtime → every later component vanished,
    -- and the error only went to the console, looking like "some feature mysteriously does not exist".
    -- Now pcall catches it and records it in gDGSBootErrors (the debug layer writes it out).
    for index,src in ipairs(scriptList) do
        local fn = dgsLoadScript(src)
        if fn then
            local ok, err = xpcall(fn, function(e) return debug.traceback(e, 2) end)
            if not ok then
                dgsBootError(src, "runtime: "..tostring(err))
            end
        end
    end
end

local immediateLoadList,wakeupList,laterList = dgsListScriptFiles()
local wakeCount = 0
for _ in pairs(wakeupList) do wakeCount = wakeCount + 1 end

local bootStart = os.clock()
dgsGenWakeUp(wakeupList)
dgsImmediateLoad(immediateLoadList)
for _, path in ipairs(laterList) do compiled[path] = compiled[path] or dgsLoadScript(path) end
outputDebugString(("[DGS4 Boot] immediate %.1f ms (macro %.1f, parse %.1f), %d lazy, %d eager"):format((os.clock() - bootStart) * 1000, gMacroMs, gParseMs, wakeCount, #immediateLoadList), 3)

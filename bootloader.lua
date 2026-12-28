-- 启动中加载失败的文件：{{path = , error = }, …}。不是空的就说明这次启动不完整
gDGSBootErrors = {}

-- 组件加载失败必须【响亮】。以前这里只有 outputDebugString(...,3)，
-- 而 level 3 默认不会出现在任何日志里 —— 一个语法错误会让整个组件
-- 静默消失，直到某天有人手动排查才发现。现在改为错误 + 聊天框 + 调试输出三重上报。
function dgsBootError(scriptPath, err)
    local msg = "[DGS4 Boot] 组件加载失败: "..scriptPath.."\n  "..tostring(err)
    outputDebugString(msg, 1)      -- level 1 = 错误级，会进日志
    outputChatBox(msg, 255, 60, 60)
    gDGSBootErrors[#gDGSBootErrors + 1] = {path = scriptPath, error = tostring(err)}
end

-- 读执行清单：立即加载的文件，和 函数名 -> 第一次调用它时才加载的文件
function dgsListScriptFiles()
    local eager, lazy = {}, {}
    local list = xmlLoadFile("dgsComponents.xml", true)
    for _, node in ipairs(list and xmlNodeGetChildren(list) or {}) do
        local src, wake = xmlNodeGetAttribute(node, "src"), xmlNodeGetAttribute(node, "wake")
        if xmlNodeGetName(node) == "script" and src then
            if not wake then eager[#eager + 1] = src end
            for name in (wake or ""):gmatch("[^,]+") do
                lazy[name] = lazy[name] or {}
                table.insert(lazy[name], src)
            end
        end
    end
    if list then xmlUnloadFile(list) end
    if not eager[1] then dgsBootError("dgsComponents.xml", "the list of files is missing or empty") end
    return eager, lazy
end

gMacroMs, gParseMs = 0, 0

function dgsLoadScript(scriptPath)
    assert(fileExists(scriptPath),"[DGS Error]Script file '"..scriptPath.."' not found!")
    local file = fileOpen(scriptPath)
    local fileContent = fileGetContents(file)
    fileClose(file)

    -- 宏展开失败（如宏参数个数不匹配）会让 macroReplace 直接 error，
    -- 这里兜住它，避免一个坏文件中断整个 bootloader。
    local mt0 = os.clock()
    local ok, replaced = pcall(macroReplace, fileContent)
    gMacroMs = gMacroMs + (os.clock() - mt0) * 1000
    if not ok then
        dgsBootError(scriptPath, "macroReplace: "..tostring(replaced))
        return nil
    end
    fileContent = replaced

    -- 想看宏展开后的样子时打开：每个文件旁边多写一份 .processed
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

-- 组件文件第一次用到时才加载：直接调用类名会触发，只想要类本身（继承、调用父类方法）时用 dgsNeed(类名)
local wakers = {}
function dgsGenWakeUp(scriptList)
    for wakeupFncName, files in pairs(scriptList) do
        local function wake()
            wakers[wakeupFncName] = nil
            _G[wakeupFncName] = nil
            for k, v in ipairs(files) do
                dgsLoadScript(v)()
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
    -- 单个组件在【运行时】抛错不应该让后面的组件全部不加载。
    -- 以前这里直接 fn()：一个文件运行时报错 → 后续所有组件消失，
    -- 而且错误只进控制台，表现为"某个功能莫名其妙没有"。
    -- 现在 pcall 住并记进 gDGSBootErrors（调试层里会写出来）。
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

local immediateLoadList,wakeupList = dgsListScriptFiles()
local wakeCount = 0
for _ in pairs(wakeupList) do wakeCount = wakeCount + 1 end

local bootStart = os.clock()
dgsGenWakeUp(wakeupList)
dgsImmediateLoad(immediateLoadList)
outputDebugString(("[DGS4 Boot] immediate %.1f ms (macro %.1f, parse %.1f), %d lazy, %d eager"):format((os.clock() - bootStart) * 1000, gMacroMs, gParseMs, wakeCount, #immediateLoadList), 3)

function dgsListScriptFiles()
    local xmlFile = xmlLoadFile("dgsComponents.xml")
    if not xmlFile then
        outputChatBox("Failed to load dgsComponents.xml")
        return {}, {}
    end
    local wakeupList = {}
    local immediateLoadList = {}
    local children = xmlNodeGetChildren(xmlFile)
    --outputDebugString("[DGS4 Boot] dgsComponents.xml children: "..#children, 3)
    for i, child in ipairs(children) do
        if xmlNodeGetName(child) == "script" then
            local src = xmlNodeGetAttribute(child, "src")
            local wakeup = xmlNodeGetAttribute(child, "wake")
            if src then
                if wakeup then
                    for w in wakeup:gmatch("[^,]+") do
                        if not wakeupList[w] then wakeupList[w] = {} end
                        table.insert(wakeupList[w], src)
                    end
                else
                    table.insert(immediateLoadList, src)
                end
            end
        end
    end
    xmlUnloadFile(xmlFile)
    local wakeCount = 0; for _ in pairs(wakeupList) do wakeCount = wakeCount + 1 end
    --outputDebugString("[DGS4 Boot] Found "..#immediateLoadList.." immediate + "..wakeCount.." wake scripts", 3)
    return immediateLoadList, wakeupList
end

-- 组件加载失败必须【响亮】。以前这里只有 outputDebugString(...,3)，
-- 而 level 3 默认不会出现在任何日志里 —— 一个语法错误会让整个组件
-- 静默消失，直到某天有人手动排查才发现。现在改为错误 + 聊天框 + 调试输出三重上报。
function dgsBootError(scriptPath, err)
    local msg = "[DGS4 Boot] 组件加载失败: "..scriptPath.."\n  "..tostring(err)
    outputDebugString(msg, 1)      -- level 1 = 错误级，会进日志
    outputChatBox(msg, 255, 60, 60)
    if gDGSBootErrors then
        gDGSBootErrors[#gDGSBootErrors + 1] = {path = scriptPath, error = tostring(err)}
    end
end

-- 记录本次启动中所有加载失败的组件，供 /dgsboot 查询
gDGSBootErrors = {}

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

    if fileExists(scriptPath..".processed") then fileDelete(scriptPath..".processed") end
    local nFile = fileCreate(scriptPath..".processed")
    fileWrite(nFile,fileContent)
    fileClose(nFile)

    local pt0 = os.clock()
    local scriptBlock,err = loadstring(fileContent, "@"..scriptPath)
    gParseMs = gParseMs + (os.clock() - pt0) * 1000
    if not scriptBlock then
        dgsBootError(scriptPath, "loadstring: "..tostring(err))
        return nil
    end
    return scriptBlock
end

function dgsGenWakeUp(scriptList)
    for wakeupFncName, files in pairs(scriptList) do
        _G[wakeupFncName] = function(...)
            _G[wakeupFncName] = nil
            for k, v in ipairs(files) do
                dgsLoadScript(v)()
            end
            assert(_G[wakeupFncName],"[DGS Error]Wakeup function '"..wakeupFncName.."' is not overwritten")
            return _G[wakeupFncName](...)
        end
    end
end

function dgsImmediateLoad(scriptList)
    -- 单个组件在【运行时】抛错不应该让后面的组件全部不加载。
    -- 以前这里直接 fn()：一个文件运行时报错 → 后续所有组件消失，
    -- 而且错误只进控制台，表现为"某个功能莫名其妙没有"。
    -- 现在 pcall 住并记进 gDGSBootErrors（/dgsboot 可查）。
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
outputDebugString(("[DGS4 Boot] immediate %.1f ms (macro %.1f, parse %.1f), %d lazy, %d eager"):format((os.clock() - bootStart) * 1000, gMacroMs, gParseMs, wakeCount, #immediateLoadList), 1)

--[[
================================================================================
DGS4 CMD 命令控制台 —— 老版 plugin/cmd.lua 的核心移植
================================================================================

一个由「只读 memo（输出区）+ edit（底部输入栏）+ 命令处理器系统」组成的开发调试
控制台。dgsCreateCmd 返回 memo 实例（dt.asPlugin="dgs-cmd" 标记），edit 挂在
memo 底部（y = h-20，相对 memo 左上角）。

相对老版的改动：
  1. 【数据存储】dgsSetData/dgsElementData → self.dt 字段（memo/edit 都是 DGS 实例）。
  2. 【类型标记】dgsRegisterPluginType("dgs-dxcmd") → dgsRegisterType("dgs-cmd",{plugin=true})
     + memo.dt.asPlugin="dgs-cmd"；判断用 dgsGetPluginType(cmd)=="dgs-cmd"。
  3. 【方法映射】dgsMemoAppendText → memo:setText(getText()..text)（新版 memo 无 appendText，
     且 memo 只读时 insertText 也会拒绝）；dgsMemoSetCaretPosition(char,line) →
     memo:setCaretPosition(line,char)【参数顺序反了】；dgsEditClearText → edit:setText("")。
  4. 【修老版 bug】① dgsCreateCmd 里 dgsSetData(cmdmemo,..) 变量名拼错（cmdMemo）；② preinstallWhiteList
     从未定义（table.find(nil,..) 会炸），这里补定义为空表；③ onDgsTextChange 里覆盖全局
     parent；④ dgsCmdRemoveCommandHandler 3 参版误碰全局 commandHandlers。
  5. 【事件】dgsAddEventHandler(ev,edit,fn) → addEventHandler(ev, edit:getMTAElement(), fn, false)，
     handler 里经 dgsResolveInstanceStrict(source) 取回 edit 实例。

⚠️ 暂缓（依赖未移植组件，不影响核心命令台）：
  - 内置监控窗口命令 dxstatus/performancebrowser/netstatus —— 依赖老版 dgsCreateGridList
    （新版无 gridlist）、dgsCreateAnimationWindow、dgsMoveTo/dgsSizeTo 动画系统。
  - /dgscmd 内置窗口 dgsBuildInCMD、AboutDGS（fetchRemote）、游标管理 dgsShowCursor。
  - 老版 memo 的 leading/preName/readOnlyCaretShow 属性新版无对应，已省略（不影响命令收发）。
================================================================================
]]

local utf8Len = utf8 and utf8.len or function(s) return #s end

-- ==================== 全局状态 ====================

cmdBaseWhiteList = cmdBaseWhiteList or {}      -- 全局基础白名单
commandHandlers = commandHandlers or {}        -- 全局命令处理器表（dgsCmdApplyDefaultCommands 用）
preinstallWhiteList = preinstallWhiteList or {} -- 预设白名单（老版从未定义，是 bug；这里补空表）

-- ==================== 类型判断 ====================

local function isCmd(cmd)
    return type(cmd) == "table" and cmd.dt and dgsGetPluginType(cmd) == "dgs-cmd"
end

-- ==================== 创建 ====================

-- @dgsLazy 首次调用 dgsCreateCmd 才加载
function dgsCreateCmd(x, y, w, h, relative, parent)
    if type(x) ~= "number" then error(dgsGenAsrt(x, "dgsCreateCmd", 1, "number"), 2) end
    if type(y) ~= "number" then error(dgsGenAsrt(y, "dgsCreateCmd", 2, "number"), 2) end
    if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateCmd", 3, "number"), 2) end
    if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateCmd", 4, "number"), 2) end

    -- 输出区：只读 memo（cmd 本体，返回值）
    local cmdMemo = dgsMemo(parent, x, y, w, h)
    if relative then
        cmdMemo:setPosition(x, y, true)
        cmdMemo:setSize(w, h, true)
    end
    cmdMemo:setReadOnly(true)
    cmdMemo.dt.asPlugin = "dgs-cmd"
    cmdMemo:setTextScale(1.3, 1.3)
    cmdMemo:setWordWrap(2)                     -- 按单词换行（老版 wordWrapState=true）
    cmdMemo:setBGColor(tocolor(0, 0, 0, 180))
    cmdMemo:setTextColor(tocolor(255, 255, 255, 255))
    cmdMemo:setFont("arial")
    cmdMemo.dt.commandHandlers = {}
    cmdMemo.dt.whitelist = cmdBaseWhiteList
    cmdMemo.dt.cmdHistory = {""}               -- 1-based（老版 {[0]=""}）
    cmdMemo.dt.cmdCurrentHistory = 0
    cmdMemo.dt.enableCommandInfo = true
    cmdMemo.dt.autoCompleteList = {}

    -- 输入区：edit 挂在 memo 底部（相对 memo 左上角 h-20 像素处）
    local edit = dgsEdit(cmdMemo, 0, h - 20, w, 20)
    edit:setTextScale(1.3, 1.3)
    edit:setFont("arial")
    edit:setCaretStyle(1)                      -- 下划线光标（老版 cursorStyle=1）
    edit:setCaretThickness(1.2)
    edit.dt.mycmd = cmdMemo
    cmdMemo.dt.cmdEdit = edit

    -- 回车提交命令
    addEventHandler("onDgsEditAccepted", edit:getMTAElement(), function()
        local editInst = dgsResolveInstanceStrict(source)
        if not editInst then return end
        local cmd = editInst.dt.mycmd
        if isCmd(cmd) then
            local text = editInst.dt.text
            editInst:setText("")
            if text ~= "" then
                receiveCmdEditInput(cmd, text)
            end
        end
    end, false)

    -- 文本变化 → 历史索引重置
    addEventHandler("onDgsTextChange", edit:getMTAElement(), function()
        local editInst = dgsResolveInstanceStrict(source)
        if not editInst then return end
        local parentInst = editInst.dt.mycmd
        if isCmd(parentInst) then
            local hisid = parentInst.dt.cmdCurrentHistory
            local history = parentInst.dt.cmdHistory
            if history[hisid] ~= editInst.dt.text then
                parentInst.dt.cmdCurrentHistory = 0
            end
        end
    end, false)

    dgsTriggerEvent("onDgsPluginCreate", cmdMemo, sourceResource)
    return cmdMemo
end

-- ==================== 命令处理器管理 ====================

function dgsCmdApplyDefaultCommands(cmd)
    if not isCmd(cmd) then error(dgsGenAsrt(cmd, "dgsCmdApplyDefaultCommands", 1, "plugin dgs-cmd"), 2) end
    for command, functions in pairs(commandHandlers) do
        for index, fnc in ipairs(functions) do
            dgsCmdAddCommandHandler(cmd, command, fnc)
        end
    end
end

function dgsCmdAddCommandHandler(...)
    if select("#", ...) == 2 then
        -- 全局注册（后续创建的 CMD 经 dgsCmdApplyDefaultCommands 自动应用）
        local str, func = ...
        if type(str) ~= "string" then error(dgsGenAsrt(str, "dgsCmdAddCommandHandler", 1, "string"), 2) end
        if type(func) ~= "function" then error(dgsGenAsrt(func, "dgsCmdAddCommandHandler", 2, "function"), 2) end
        commandHandlers[str] = commandHandlers[str] or {}
        return table.insert(commandHandlers[str], func)
    elseif select("#", ...) == 3 then
        -- 特定 CMD 注册
        local cmd, str, func = ...
        if not isCmd(cmd) then error(dgsGenAsrt(cmd, "dgsCmdAddCommandHandler", 1, "plugin dgs-cmd"), 2) end
        if type(str) ~= "string" then error(dgsGenAsrt(str, "dgsCmdAddCommandHandler", 2, "string"), 2) end
        if type(func) ~= "function" then error(dgsGenAsrt(func, "dgsCmdAddCommandHandler", 3, "function"), 2) end
        local cmdHandlers = cmd.dt.commandHandlers
        cmdHandlers[str] = cmdHandlers[str] or {}
        table.insert(cmdHandlers[str], func)
        -- 自动完成：维护列表 → edit:setAutoCompleteList（新版无逐条 addAutoComplete）
        local acList = cmd.dt.autoCompleteList
        if not table.find(acList, str) then
            table.insert(acList, str)
            if cmd.dt.cmdEdit then
                cmd.dt.cmdEdit:setAutoCompleteList(acList)
                cmd.dt.cmdEdit:setAutoComplete(true)
            end
        end
    end
end

function dgsCmdRemoveCommandHandler(...)
    if select("#", ...) == 2 then
        local str, func = ...
        if type(str) ~= "string" then error(dgsGenAsrt(str, "dgsCmdRemoveCommandHandler", 1, "string"), 2) end
        if type(func) ~= "function" then error(dgsGenAsrt(func, "dgsCmdRemoveCommandHandler", 2, "function"), 2) end
        commandHandlers[str] = commandHandlers[str] or {}
        local id = table.find(commandHandlers[str], func)
        if id then return table.remove(commandHandlers[str], id) end
        return true
    elseif select("#", ...) == 3 then
        local cmd, str, func = ...
        if not isCmd(cmd) then error(dgsGenAsrt(cmd, "dgsCmdRemoveCommandHandler", 1, "plugin dgs-cmd"), 2) end
        if type(str) ~= "string" then error(dgsGenAsrt(str, "dgsCmdRemoveCommandHandler", 2, "string"), 2) end
        if type(func) ~= "function" then error(dgsGenAsrt(func, "dgsCmdRemoveCommandHandler", 3, "function"), 2) end
        local cmdHandlers = cmd.dt.commandHandlers or {}
        local id = table.find(cmdHandlers[str], func)
        if id then table.remove(cmdHandlers[str], id) end
        if not cmdHandlers[str] or #cmdHandlers[str] == 0 then cmdHandlers[str] = nil end
        return true
    end
end

-- ==================== 文本输出 ====================

function outputCmdMessage(cmd, str)
    if not isCmd(cmd) then error(dgsGenAsrt(cmd, "outputCmdMessage", 1, "plugin dgs-cmd"), 2) end
    cmd:setText((cmd:getText() or "") .. str .. "\n")
    local lines = cmd:getTextLines()
    local toLine = math.max(0, #lines - 1)          -- 0-based caretLine
    local lastLine = lines[#lines] or ""
    cmd:setCaretPosition(toLine, utf8Len(lastLine))  -- (line, char)，老版是 (char, line)
end

function dgsCmdClearText(cmd)
    if not isCmd(cmd) then error(dgsGenAsrt(cmd, "dgsCmdClearText", 1, "plugin dgs-cmd"), 2) end
    cmd:setText("")
end

-- ==================== 命令执行 ====================

function receiveCmdEditInput(cmd, str)
    if not isCmd(cmd) then error(dgsGenAsrt(cmd, "receiveCmdEditInput", 1, "plugin dgs-cmd"), 2) end
    local history = cmd.dt.cmdHistory
    if history[1] ~= str then
        table.insert(history, 1, str)
    end
    executeCmdCommand(cmd, unpack(string.split(str, " ")))
end

function executeCmdCommand(cmd, str, ...)
    local arg = {...}
    local ifound = false
    if cmd.dt.enableCommandInfo then
        outputCmdMessage(cmd, "Execute: " .. str)
    end
    local cmdHandlers = cmd.dt.commandHandlers or {}
    for k, v in pairs(cmdHandlers[str] or {}) do
        if type(v) == "function" then
            ifound = true
            v(cmd, unpack(arg))
            break
        end
    end
    if cmd.dt.enableCommandInfo then
        if not ifound then
            outputCmdMessage(cmd, "Could't Find Command:" .. str)  -- 保留老版 typo
        end
    end
end

-- ==================== 查询 ====================

function dgsCmdGetEdit(cmd)
    if isCmd(cmd) then
        return cmd.dt.cmdEdit
    end
    return false
end

function dgsCmdIsInWhiteList(cmd, rule)
    if not (dgsGetPluginType(cmd) == "dgs-cmd" or cmd == "all") then
        error(dgsGenAsrt(cmd, "dgsCmdIsInWhiteList", 1, "plugin dgs-cmd/string", "all"), 2)
    end
    if type(rule) ~= "string" then
        error(dgsGenAsrt(rule, "dgsCmdIsInWhiteList", 2, "string"), 2)
    end
    if table.find(preinstallWhiteList, rule) then
        return true
    else
        if cmd == "all" then
            if table.find(cmdBaseWhiteList, rule) then
                return true
            end
        else
            local wtlist = cmd.dt.whitelist
            if table.find(wtlist, rule) then
                return true
            end
        end
    end
    return false
end

-- ==================== 内置命令（纯文本，不依赖 UI 组件）====================

dgsCmdAddCommandHandler("version", function(cmd)
    local version = getElementData(resourceRoot, "Version") or "N/A"
    outputCmdMessage(cmd, version)
end)

dgsCmdAddCommandHandler("serial", function(cmd)
    -- 老版此处调 getPlayerSerial()，但那是 server-only 函数、客户端无（latent bug，
    -- 一输入 serial 即崩）。改为客户端可用的 getPlayerName()。
    outputCmdMessage(cmd, "Player:" .. getPlayerName())
end)

dgsCmdAddCommandHandler("mtaversion", function(cmd)
    outputCmdMessage(cmd, "MTA Client Version:")
    for k, v in pairs(getVersion()) do
        outputCmdMessage(cmd, k .. ":  " .. tostring(v))
    end
end)

-- 类型登记（插件类型标记，供 dgsIsPluginType 查询）
dgsRegisterType("dgs-cmd", { plugin = true })

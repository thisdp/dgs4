--[[
================================================================================
兼容 DGS 3：CMD 命令控制台（老版 plugin/cmd.lua 的核心移植）
================================================================================

一个由「只读 memo（输出区）+ edit（底部输入栏）+ 命令处理器系统」组成的开发调试
控制台。dgsCreateCmd 返回 memo 元素（和 DGS3 一样），内部实例带 dt.props.asPlugin=
"dgs-cmd" 标记，edit 挂在 memo 底部（底部对齐，memo 大小变了会跟着走）。

只执行脚本注册进来的命令处理器；不会去调用 MTA 的 / 命令，也没有额外的白名单
放行逻辑。没有搬旧版 /dgscmd 内置窗口和 dxstatus/performancebrowser/netstatus
监控窗口：
  - /dgscmd 在旧版由服务端 DGSConfig.CMD 写入 DGS-allowCMD 才可打开，DGS 4 目前
    没有这层服务端配置。直接加一个客户端 /dgscmd 要么绕过权限，要么永远拒绝。
    这里不添加，避免多给权限。
  - 三个监控窗口依赖旧版 dgsCreateAnimationWindow、dgsGridList 的 rowData/
    renderEventCall 渲染钩子，属于另一批 UI 移植，暂缓。

相对旧版的改动：
  1. 数据存 instance.dt，不再用 dgsElementData；创建时打开插件标记
     dt.asPlugin 与 dt.props.asPlugin（DGS 4 的绘制查找和 compat 查询各读一个）。
  2. 创建/输出走 DGS 4 的 memo/edit 实例方法：setTextSize、setCaretThick、
     dgsEditAddAutoComplete、dgsMemoAppendText；输出后光标定位到最后一段末尾。
  3. 修旧版 bug：dgsCreateCmd 里 dgsSetData(cmdmemo,..) 变量名拼错、preinstallWhiteList
     从未定义、onDgsTextChange 覆盖全局 parent、3 参 dgsCmdRemoveCommandHandler
     误碰全局表、serial 命令在客户端调用 getPlayerSerial（DGS 4 客户端有该函数，
     模拟器没有时退回 N/A）。
  4. 事件从 dgsAddEventHandler(ev,edit,fn) 改为 addEventHandler(ev, edit 的 MTA
     element, fn, false)，处理器里用 dgsResolveInstanceStrict(source) 取回实例。
  5. dgsCreateCmd / dgsCmdGetEdit 对外返回 MTA element（导出后跨资源才能继续当
     句柄用）；dgsCmdClearText / outputCmdMessage 同时接受 element 和实例。
================================================================================
]]

local utf8Len = utf8 and utf8.len or function(s) return #s end

-- ==================== 全局状态 ====================

cmdBaseWhiteList = cmdBaseWhiteList or {}        -- 全局基础白名单
commandHandlers = commandHandlers or {}          -- 全局命令处理器表（dgsCmdApplyDefaultCommands 用）
preinstallWhiteList = preinstallWhiteList or {}  -- 预设白名单（老版从未定义，是 bug；这里补空表）

-- ==================== 类型判断 ====================

local function isCmd(cmd)
    if type(cmd) ~= "table" or not cmd.dt then return false end
    local pluginType = dgsGetPluginType(cmd)
    return pluginType == "dgs-cmd" or pluginType == "dgs-dxcmd"
end

-- element 或实例都能取回真正的 cmd 实例；导出边界传回来的数据表也从 dt.element 找回
local function resolveCmd(cmd)
    local instance = dgsResolveInstanceStrict(cmd)
    if not instance then return nil end
    local real = instance.dt.element and dgsResolveInstanceStrict(instance.dt.element)
    if real then instance = real end
    return isCmd(instance) and instance or nil
end

-- ==================== 创建 ====================

function dgsCreateCmd(x, y, w, h, relative, parent)
    if type(x) ~= "number" then error(dgsGenAsrt(x, "dgsCreateCmd", 1, "number"), 2) end
    if type(y) ~= "number" then error(dgsGenAsrt(y, "dgsCreateCmd", 2, "number"), 2) end
    if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateCmd", 3, "number"), 2) end
    if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateCmd", 4, "number"), 2) end

    -- 输出区：只读 memo（cmd 本体，返回值是它的 DGS 4 实例）
    local cmdMemoElement = dgsCreateMemo(x, y, w, h, "", relative, parent)
    if not cmdMemoElement then return false end
    local cmdMemo = dgsResolveInstanceStrict(cmdMemoElement)
    if not cmdMemo then return false end
    cmdMemo:setReadOnly(true)
    cmdMemo.dt.readOnlyCaretShow = true
    cmdMemo.dt.asPlugin = "dgs-cmd"
    cmdMemo.dt.props.asPlugin = "dgs-cmd"
    cmdMemo:setTextSize(1.3, 1.3)
    cmdMemo:setWordWrap(2)                     -- 按单词换行（老版 wordWrapState=true）
    cmdMemo:setBGColor(tocolor(0, 0, 0, 180))
    cmdMemo:setTextColor(tocolor(255, 255, 255, 255))
    cmdMemo:setFont("arial")
    cmdMemo.dt.commandHandlers = {}
    cmdMemo.dt.whitelist = cmdBaseWhiteList
    cmdMemo.dt.cmdHistory = { [0] = "" }       -- 老版是 0-based，[0] 为空串
    cmdMemo.dt.cmdCurrentHistory = 0
    cmdMemo.dt.enableCommandInfo = true

    -- 输入区：edit 贴在 memo 底部（老版 -20 定位 + 底部对齐）
    local sx, sy = dgsGetSize(cmdMemo, false)
    local editElement = dgsCreateEdit(0, 0, sx, 20, "", false, cmdMemo, tocolor(255, 255, 255, 255))
    if not editElement then return false end
    local edit = dgsResolveInstanceStrict(editElement)
    if not edit then return false end
    dgsSetPositionAlignment(edit, nil, "bottom")
    edit:setTextSize(1.3, 1.3)
    edit:setFont("arial")
    edit:setCaretStyle(1)                      -- 下划线光标（老版 cursorStyle=1）
    edit:setCaretThick(1.2)
    edit.dt.mycmd = cmdMemo
    cmdMemo.dt.cmdEdit = edit

    -- 回车提交命令
    addEventHandler("onDgsEditAccepted", edit:getMTAElement(), function()
        local editInst = dgsResolveInstanceStrict(source)
        if not editInst then return end
        local cmd = editInst.dt.mycmd
        if isCmd(cmd) then
            local text = editInst:getText()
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
            if history[hisid] ~= editInst:getText() then
                parentInst.dt.cmdCurrentHistory = 0
            end
        end
    end, false)

    dgsTriggerEvent("onDgsPluginCreate", cmdMemoElement, sourceResource)
    return cmdMemo.dt.valid and cmdMemo.dt.element or false
end

-- ==================== 命令处理器管理 ====================

function dgsCmdApplyDefaultCommands(cmd)
    if not isCmd(cmd) then error(dgsGenAsrt(cmd, "dgsCmdApplyDefaultCommands", 1, "plugin dgs-cmd"), 2) end
    for command, functions in pairs(commandHandlers) do
        for _, fnc in ipairs(functions) do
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
        -- 自动完成：和旧版一样逐条加进 edit
        if cmd.dt.cmdEdit then
            dgsEditAddAutoComplete(cmd.dt.cmdEdit, str, false)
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
        local id = cmdHandlers[str] and table.find(cmdHandlers[str], func)
        if id then table.remove(cmdHandlers[str], id) end
        if not cmdHandlers[str] or #cmdHandlers[str] == 0 then cmdHandlers[str] = nil end
        return true
    end
end

-- ==================== 文本输出 ====================

function outputCmdMessage(cmd, str)
    local instance = resolveCmd(cmd)
    if not instance then error(dgsGenAsrt(cmd, "outputCmdMessage", 1, "plugin dgs-cmd"), 2) end
    dgsMemoAppendText(instance, str .. "\n", true)
    local lines = instance:getTextLines()
    local toLine = #lines
    local lastLine = lines[toLine] or ""
    instance:setCaretPosition(toLine, utf8Len(lastLine))
end

function dgsCmdClearText(cmd)
    local instance = resolveCmd(cmd)
    if not instance then error(dgsGenAsrt(cmd, "dgsCmdClearText", 1, "plugin dgs-cmd"), 2) end
    instance:setText("")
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
    if not isCmd(cmd) then error(dgsGenAsrt(cmd, "executeCmdCommand", 1, "plugin dgs-cmd"), 2) end
    local arg = { ... }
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
    local instance = resolveCmd(cmd)
    if not instance then return false end
    local edit = instance.dt.cmdEdit
    return edit and edit.dt.valid and edit.dt.element or false
end

function dgsCmdIsInWhiteList(cmd, rule)
    if not (dgsGetPluginType(cmd) == "dgs-cmd" or dgsGetPluginType(cmd) == "dgs-dxcmd" or cmd == "all") then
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
    -- 旧版用 getPlayerSerial()；客户端有这个函数，模拟器没有，缺函数时给 N/A。
    local serial = getPlayerSerial and getPlayerSerial() or "N/A"
    outputCmdMessage(cmd, "Serial:" .. tostring(serial))
end)

dgsCmdAddCommandHandler("mtaversion", function(cmd)
    outputCmdMessage(cmd, "MTA Client Version:")
    for k, v in pairs(getVersion()) do
        outputCmdMessage(cmd, k .. ":  " .. tostring(v))
    end
end)

-- 类型登记：老名 dgs-dxcmd 和 DGS 4 的新名 dgs-cmd 都登记，实例标记写 dgs-cmd
dgsRegisterPluginType("dgs-dxcmd")
dgsRegisterPluginType("dgs-cmd")
dgsRegisterType("dgs-dxcmd", { plugin = true })
dgsRegisterType("dgs-cmd", { plugin = true })

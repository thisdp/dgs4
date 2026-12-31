--[[
================================================================================
DGS 3 compatibility: CMD command console (core port of the old plugin/cmd.lua)
================================================================================

A developer/debug console made of [read-only memo (output area) + edit (bottom input bar) + command handler system].
dgsCreateCmd returns the memo element (same as DGS3), with the internal instance carrying dt.props.asPlugin=
"dgs-cmd", and edit is attached at the bottom of the memo (bottom aligned, follows the memo when its size changes).

Only command handlers registered by scripts are executed; MTA / commands are not called, and there is no extra whitelist
gate. The old /dgscmd built-in window and the dxstatus/performancebrowser/netstatus
monitor windows were not ported:
  - /dgscmd in the old version could only be opened after the server wrote DGS-allowCMD via DGSConfig.CMD; DGS 4 has
    no such server configuration at present. Adding a client-side /dgscmd directly would either bypass permissions or always refuse.
    It is omitted here to avoid granting extra permissions.
  - The three monitor windows rely on the old dgsCreateAnimationWindow and dgsGridList's rowData/
    renderEventCall render hooks; they belong to another UI port and are deferred.

Changes from the old version:
  1. Data lives in instance.dt, no longer in dgsElementData; creation turns on the plugin markers
     dt.asPlugin and dt.props.asPlugin (DGS 4's draw lookup and compat queries each read one).
  2. Creation/output use DGS 4's memo/edit instance methods: setTextSize, setCaretThick,
     dgsEditAddAutoComplete, dgsMemoAppendText; after output the caret is placed at the end of the last segment.
  3. Fix old bugs: in dgsCreateCmd, dgsSetData(cmdmemo,..) had a misspelled variable name; preinstallWhiteList
     was never defined; onDgsTextChange overwrote the global parent; the 3-argument dgsCmdRemoveCommandHandler
     touched the global table by mistake; the serial command called getPlayerSerial on the client (DGS 4's client has that function,
     and falls back to N/A in the simulator when it is absent).
  4. Events changed from dgsAddEventHandler(ev,edit,fn) to addEventHandler(ev, edit's MTA
     element, fn, false); handlers recover the instance with dgsResolveInstanceStrict(source).
  5. dgsCreateCmd / dgsCmdGetEdit return MTA elements externally (so handles keep working across resources after export);
     dgsCmdClearText / outputCmdMessage accept both elements and instances.
================================================================================
]]

local utf8Len = utf8 and utf8.len or function(s) return #s end

-- ==================== Global state ====================

cmdBaseWhiteList = cmdBaseWhiteList or {}        -- Global base whitelist
commandHandlers = commandHandlers or {}          -- Global command handler table (used by dgsCmdApplyDefaultCommands)
preinstallWhiteList = preinstallWhiteList or {}  -- Preinstalled whitelist (never defined in the old version, a bug; fill in an empty table here)

-- ==================== Type checks ====================

local function isCmd(cmd)
    if type(cmd) ~= "table" or not cmd.dt then return false end
    local pluginType = dgsGetPluginType(cmd)
    return pluginType == "dgs-cmd" or pluginType == "dgs-dxcmd"
end

-- Both an element and an instance resolve to the real cmd instance; data tables passed back across the export boundary are also recovered from dt.element
local function resolveCmd(cmd)
    local instance = dgsResolveInstanceStrict(cmd)
    if not instance then return nil end
    local real = instance.dt.element and dgsResolveInstanceStrict(instance.dt.element)
    if real then instance = real end
    return isCmd(instance) and instance or nil
end

-- ==================== Creation ====================

function dgsCreateCmd(x, y, w, h, relative, parent)
    if type(x) ~= "number" then error(dgsGenAsrt(x, "dgsCreateCmd", 1, "number"), 2) end
    if type(y) ~= "number" then error(dgsGenAsrt(y, "dgsCreateCmd", 2, "number"), 2) end
    if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateCmd", 3, "number"), 2) end
    if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateCmd", 4, "number"), 2) end

    -- Output area: read-only memo (the cmd itself; the return value is its DGS 4 instance)
    local cmdMemoElement = dgsCreateMemo(x, y, w, h, "", relative, parent)
    if not cmdMemoElement then return false end
    local cmdMemo = dgsResolveInstanceStrict(cmdMemoElement)
    if not cmdMemo then return false end
    cmdMemo:setReadOnly(true)
    cmdMemo.dt.readOnlyCaretShow = true
    cmdMemo.dt.asPlugin = "dgs-cmd"
    cmdMemo.dt.props.asPlugin = "dgs-cmd"
    cmdMemo:setTextSize(1.3, 1.3)
    cmdMemo:setWordWrap(2)                     -- Word wrap (old wordWrapState=true)
    cmdMemo:setBGColor(tocolor(0, 0, 0, 180))
    cmdMemo:setTextColor(tocolor(255, 255, 255, 255))
    cmdMemo:setFont("arial")
    cmdMemo.dt.commandHandlers = {}
    cmdMemo.dt.whitelist = cmdBaseWhiteList
    cmdMemo.dt.cmdHistory = { [0] = "" }       -- The old version was 0-based, with [0] as the empty string
    cmdMemo.dt.cmdCurrentHistory = 0
    cmdMemo.dt.enableCommandInfo = true

    -- Input area: edit attached at the bottom of the memo (old -20 positioning + bottom alignment)
    local sx, sy = dgsGetSize(cmdMemo, false)
    local editElement = dgsCreateEdit(0, 0, sx, 20, "", false, cmdMemo, tocolor(255, 255, 255, 255))
    if not editElement then return false end
    local edit = dgsResolveInstanceStrict(editElement)
    if not edit then return false end
    dgsSetPositionAlignment(edit, nil, "bottom")
    edit:setTextSize(1.3, 1.3)
    edit:setFont("arial")
    edit:setCaretStyle(1)                      -- Underscore caret (old cursorStyle=1)
    edit:setCaretThick(1.2)
    edit.dt.mycmd = cmdMemo
    cmdMemo.dt.cmdEdit = edit

    -- Enter submits the command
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

    -- Text changes → reset history index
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

-- ==================== Command handler management ====================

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
        -- Global registration (CMD instances created later apply it automatically via dgsCmdApplyDefaultCommands)
        local str, func = ...
        if type(str) ~= "string" then error(dgsGenAsrt(str, "dgsCmdAddCommandHandler", 1, "string"), 2) end
        if type(func) ~= "function" then error(dgsGenAsrt(func, "dgsCmdAddCommandHandler", 2, "function"), 2) end
        commandHandlers[str] = commandHandlers[str] or {}
        return table.insert(commandHandlers[str], func)
    elseif select("#", ...) == 3 then
        -- Register for a specific CMD
        local cmd, str, func = ...
        if not isCmd(cmd) then error(dgsGenAsrt(cmd, "dgsCmdAddCommandHandler", 1, "plugin dgs-cmd"), 2) end
        if type(str) ~= "string" then error(dgsGenAsrt(str, "dgsCmdAddCommandHandler", 2, "string"), 2) end
        if type(func) ~= "function" then error(dgsGenAsrt(func, "dgsCmdAddCommandHandler", 3, "function"), 2) end
        local cmdHandlers = cmd.dt.commandHandlers
        cmdHandlers[str] = cmdHandlers[str] or {}
        table.insert(cmdHandlers[str], func)
        -- Auto-complete: add each entry to edit one by one, like the old version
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

-- ==================== Text output ====================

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

-- ==================== Command execution ====================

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
            outputCmdMessage(cmd, "Could't Find Command:" .. str)  -- Keep the old version's typo
        end
    end
end

-- ==================== Queries ====================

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

-- ==================== Built-in commands (plain text, no UI component dependency) ====================

dgsCmdAddCommandHandler("version", function(cmd)
    local version = getElementData(resourceRoot, "Version") or "N/A"
    outputCmdMessage(cmd, version)
end)

dgsCmdAddCommandHandler("serial", function(cmd)
    -- The old version used getPlayerSerial(); the client has this function, the simulator does not, so give N/A when it is missing.
    local serial = getPlayerSerial and getPlayerSerial() or "N/A"
    outputCmdMessage(cmd, "Serial:" .. tostring(serial))
end)

dgsCmdAddCommandHandler("mtaversion", function(cmd)
    outputCmdMessage(cmd, "MTA Client Version:")
    for k, v in pairs(getVersion()) do
        outputCmdMessage(cmd, k .. ":  " .. tostring(v))
    end
end)

-- Type registration: both the old name dgs-dxcmd and the DGS 4 new name dgs-cmd are registered, and the instance marker is dgs-cmd
dgsRegisterPluginType("dgs-dxcmd")
dgsRegisterPluginType("dgs-cmd")
dgsRegisterType("dgs-dxcmd", { plugin = true })
dgsRegisterType("dgs-cmd", { plugin = true })

--[[
================================================================================
DGS 3 compatibility: import exported functions into another resource
================================================================================

Usage: loadstring(exports.dgs:dgsImportFunction())()
After that you can call dgsCreateButton(...) directly. DGS reconnects automatically when it restarts.
]]

local dgsName = getResourceName(resource)

local HEAD = [[
if not dgsImportHead then
	local call, tostring, type = call, tostring, type
	local dgs = getResourceFromName("%s")
	dgsImportHead = { dgsName = "%s", dgsResource = dgs }
	dgsRoot = getResourceRootElement(dgs)
	addEventHandler("onClientResourceStop", dgsRoot, function()
		outputDebugString("[DGS] DGS has stopped. " .. getResourceName(getThisResource()) .. " will reconnect when it starts again", 2)
		dgsImportHead, dgsRoot = nil, nil
		local function onDgsStart(name)
			if name ~= "%s" then return end		-- another DGS may be installed as well
			removeEventHandler("onDgsStart", root, onDgsStart)
			local code = exports[name]:dgsImportFunction()
			if code then loadstring(code)() end
		end
		addEventHandler("onDgsStart", root, onDgsStart)
	end)
	addEventHandler("DGSI_onDebugTracer", dgsRoot, function(enabled) dgsImportHead.tracing = enabled end)
	DGS = setmetatable({}, { __index = function(self, name)
		if type(name) ~= "string" then name = tostring(name) end
		local function forward(...)
			if not dgsImportHead then return nil end
			if dgsImportHead.tracing then	-- tells DGS which line called it
				local caller = debug.getinfo(2, "Sl")
				-- The first function of a coroutine has no caller
				triggerEvent("DGSI_onTrace", dgsRoot, caller and caller.short_src .. ":" .. caller.currentline or nil)
			end
			return call(dgs, name, ...)
		end
		self[name] = forward
		return forward
	end })
	triggerEvent("DGSI_onImport", root, resourceRoot)
end
]]

local code, tracing
function dgsImportFunction()
    if not sourceResource or sourceResource == resource then return "return true" end
    if not code then
        local lines = { HEAD:format(dgsName, dgsName, dgsName) }
        for _, name in ipairs(getResourceExportedFunctions(resource)) do lines[#lines + 1] = name .. " = DGS." .. name end
        code = table.concat(lines, "\n")
    end
    return tracing and code .. '\ntriggerEvent("DGSI_onDebugTracer", dgsRoot, true)' or code
end

-- Record which line of code created each element from now on; the debug layer writes it out
gTracedLine = nil
addEventHandler("DGSI_onTrace", resourceRoot, function(line) gTracedLine = line end, false)
function dgsSetDebugTracerEnabled(enabled)
    tracing, gTracedLine = enabled and true or nil, nil
    return triggerEvent("DGSI_onDebugTracer", resourceRoot, enabled and true or false)
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerEvent("onDgsStart", resourceRoot, dgsName)
end)

-- DGS 3's classlib / G2D hooker find DGS from data on the resource root; write the same entry here
setElementData(root, "__DGSRes", resource, false)
addEventHandler("onClientResourceStop", resourceRoot, function()
    if getElementData(root, "__DGSRes", false) == resource then setElementData(root, "__DGSRes", false, false) end
end)

-- Replace native gui functions with DGS components, and object-oriented syntax: the code is in compat/import/
local function readFile(path)
    local file = fileOpen(path, true)
    if not file then
        outputDebugString("[DGS] failed to load " .. path, 1)
        return ""
    end
    local text = fileGetContents(file) or ""
    fileClose(file)
    return text
end
function dgsImportOOPClass() return readFile("compat/import/classlib.lua") end
function dgsG2DLoadHooker(isLocal)
    local text = readFile("compat/import/gui2dgs.lua"):gsub("%$DGSRES", dgsName)
    text = text:gsub("%$LOCAL", isLocal and "local" or "")
    return text
end

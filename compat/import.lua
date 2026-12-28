--[[
================================================================================
兼容 DGS 3：把导出函数引入到别的资源
================================================================================

用法：loadstring(exports.dgs:dgsImportFunction())()
之后就能直接写 dgsCreateButton(…)。DGS 重启时会自动重新接上。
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
			if name ~= "%s" then return end		-- 可能还装着另一套 DGS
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
			if dgsImportHead.tracing then	-- 调试时告诉 DGS 是哪一行调用的
				local caller = debug.getinfo(2, "Sl")
				triggerEvent("DGSI_onTrace", dgsRoot, caller.short_src .. ":" .. caller.currentline)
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

-- 记下以后每个元素是哪一行代码创建的，调试层里会写出来
gTracedLine = nil
addEventHandler("DGSI_onTrace", resourceRoot, function(line) gTracedLine = line end, false)
function dgsSetDebugTracerEnabled(enabled)
    tracing, gTracedLine = enabled and true or nil, nil
    return triggerEvent("DGSI_onDebugTracer", resourceRoot, enabled and true or false)
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerEvent("onDgsStart", resourceRoot, dgsName)
end)

-- DGS 3 的 classlib / G2D hooker 从资源根元素上的数据找 DGS，这里照旧写一份
setElementData(root, "__DGSRes", resource, false)
addEventHandler("onClientResourceStop", resourceRoot, function()
    if getElementData(root, "__DGSRes", false) == resource then setElementData(root, "__DGSRes", false, false) end
end)

-- 用 DGS 的组件代替原生 gui 函数，以及面向对象的写法：代码在 compat/import/ 里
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

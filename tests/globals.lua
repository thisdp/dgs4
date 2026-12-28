--[[
================================================================================
Undefined global check
================================================================================

Lists every GETGLOBAL in the resource and fails when the name is never defined.
A misspelled local turns into a global read that only fails when that line runs.

Run with luac5.1 (tests/test.lua does this in the default and compile modes):
  * luac5.1 -l -p gives GETGLOBAL/SETGLOBAL and line numbers.
  * names generated at run time count as defined: <export function> in meta.xml,
    wake= in dgsComponents.xml, class "Name", define "Name(...)", and direct
    _G.name / _G["name"] assignments.
  * MTA client functions come from tests/sim/builtin.lua.
  * tests/globals_allowlist.lua holds the remaining platform globals.

Usage:
  local globals = runFile("tests/globals.lua")
  local findings = globals.scan{
      files = { "main.lua", ... },
      definitionFiles = { ... },    -- optional: count definitions here, do not check this file's reads
      metaFiles = { "meta.xml" },
      componentFiles = { "dgsComponents.xml" },
      builtinFile = "tests/sim/builtin.lua",
      allowlistFile = "tests/globals_allowlist.lua",
  }
================================================================================
]]

local M = {}

local function quote(text)
    return "'" .. tostring(text):gsub("'", "'\\''") .. "'"
end

local function readFile(path)
    local file, err = io.open(path, "rb")
    if not file then error("cannot open " .. path .. ": " .. tostring(err), 3) end
    local data = file:read("*a")
    file:close()
    return data
end

local function loadTable(path)
    local chunk, err = loadstring(readFile(path), "@" .. path)
    if not chunk then error("cannot load " .. path .. ": " .. tostring(err), 3) end
    local value = chunk()
    if type(value) ~= "table" then error(path .. " must return a table", 3) end
    return value
end

local function addList(set, list)
    if type(list) ~= "table" then return end
    for key, value in pairs(list) do
        if type(value) == "string" then set[value] = true end
        if type(key) == "string" then set[key] = true end
    end
end

-- All .lua files below dir, sorted. Also works with brackets in the path.
function M.findLua(dir)
    local pipe, err = io.popen("find " .. quote(dir) .. " -type f -name '*.lua' 2>/dev/null")
    if not pipe then error("cannot run find: " .. tostring(err), 2) end
    local files = {}
    for path in pipe:lines() do files[#files + 1] = path end
    pipe:close()
    table.sort(files)
    return files
end

-- GETGLOBAL/SETGLOBAL from one file's bytecode listing.
local function globalsOf(path)
    local pipe, err = io.popen("luac5.1 -l -p " .. quote(path) .. " 2>&1")
    if not pipe then error("cannot run luac5.1: " .. tostring(err), 2) end
    local output = pipe:read("*a")
    pipe:close()
    if not output:find("main <", 1, true) then
        error("luac5.1 could not list " .. path .. ":\n" .. output, 2)
    end

    local used, defined = {}, {}
    for line in output:gmatch("[^\n]+") do
        local op = line:find("GETGLOBAL", 1, true) and "GETGLOBAL"
            or line:find("SETGLOBAL", 1, true) and "SETGLOBAL"
        if op then
            local name = line:match(";%s*([%w_]+)%s*$")
            if name then
                if op == "SETGLOBAL" then
                    defined[name] = true
                else
                    local sourceLine = line:match("%[(%d+)%]") or "?"
                    used[name] = used[name] or {}
                    used[name][#used[name] + 1] = path .. ":" .. sourceLine
                end
            end
        end
    end
    return used, defined
end

-- Globals assigned by helpers that luac reports as SETTABLE, not SETGLOBAL.
local function dynamicGlobals(path)
    local text = readFile(path)
    local names = {}
    for name in text:gmatch('class%s+"([%w_]+)"') do names[name] = true end
    for name in text:gmatch('define%s+"([%w_]+)') do names[name] = true end
    for name in text:gmatch('define%s*%(%s*"([%w_]+)"') do names[name] = true end
    for name in text:gmatch("_G%.([%w_]+)%s*=") do names[name] = true end
    for name in text:gmatch('_G%s*%[%s*["\']([%w_]+)["\']%s*%]%s*=') do names[name] = true end
    for name in text:gmatch("function%s+_G%.([%w_]+)") do names[name] = true end
    return names
end

local function metaExports(path)
    local names = {}
    for name in readFile(path):gmatch('<export%s+function="([%w_]+)"') do names[name] = true end
    return names
end

local function wakeNames(path)
    local names = {}
    for list in readFile(path):gmatch('wake="([^"]+)"') do
        for name in list:gmatch("[^,%s]+") do names[name] = true end
    end
    return names
end

-- files: list of .lua files. Returns { { name = ..., locations = { "file:line", ... } }, ... }.
function M.scan(options)
    local files = options.files
    if type(files) ~= "table" or not files[1] then error("no files to scan", 2) end

    local used, defined, allowed = {}, {}, {}

    local builtin = loadTable(options.builtinFile)
    addList(allowed, builtin.functions)
    addList(allowed, loadTable(options.allowlistFile))
    addList(allowed, options.allowed)

    for _, meta in ipairs(options.metaFiles or {}) do
        for name in pairs(metaExports(meta)) do defined[name] = true end
    end
    for _, components in ipairs(options.componentFiles or {}) do
        for name in pairs(wakeNames(components)) do defined[name] = true end
    end

    for _, path in ipairs(files) do
        local fileUsed, fileDefined = globalsOf(path)
        for name, locations in pairs(fileUsed) do
            used[name] = used[name] or {}
            for _, where in ipairs(locations) do used[name][#used[name] + 1] = where end
        end
        for name in pairs(fileDefined) do defined[name] = true end
        for name in pairs(dynamicGlobals(path)) do defined[name] = true end
    end
    for _, path in ipairs(options.definitionFiles or {}) do
        local _, fileDefined = globalsOf(path)
        for name in pairs(fileDefined) do defined[name] = true end
        for name in pairs(dynamicGlobals(path)) do defined[name] = true end
    end

    local findings = {}
    for name, locations in pairs(used) do
        if not defined[name] and not allowed[name] then
            findings[#findings + 1] = { name = name, locations = locations }
        end
    end
    table.sort(findings, function(a, b) return a.name < b.name end)
    return findings
end

return M

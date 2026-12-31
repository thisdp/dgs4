macros = {}

--define "name(@arg1,@arg2)" "@arg1 + @arg2"
-->macros[name] = {{"@arg1","@arg2"},"@arg1 + @arg2"}
--define "name" "content"
-->macros[name] = "content"
function define(macroDeclear)
    return function(macroContent)
        if type(macroContent) == "string" and macroContent:find("\n", 1, true) then
            error("Macro content must be single-line: " .. tostring(macroDeclear))
        end
        local macroName, macroArgs = macroDeclear:match("([%w_]+)%s*%((.-)%)")
        if macroName and macroArgs then
            local argTable = {}
            for arg in macroArgs:gmatch("[^,%s]+") do
                argTable[#argTable+1] = arg
            end
            macros[macroName] = {argTable, macroContent}
        else
            macroName = macroDeclear:match("([%w_]+)")
            if macroName then
                macros[macroName] = macroContent
            else
                error("Invalid macro declaration: " .. macroDeclear)
            end
        end
    end
end

function macroReplace(codeString, macroTable)
    if not macroTable then macroTable = macros end

    local funcMacros, objMacros = {}, {}
    for name, data in pairs(macroTable) do
        local t = type(data)
        if t == "table" then
            funcMacros[name] = data
        elseif t == "string" or t == "number" then
            objMacros[name] = data
        end
    end

    local function splitParams(params)
        local masked = params:gsub("%b()", function(m)
            return string.rep("x", #m)
        end)
        local lens, n = {}, 0
        for piece in masked:gmatch("[^,]+") do
            n = n + 1
            lens[n] = #piece
        end
        local out, startIdx = {}, 1
        for i = 1, n do
            local len = lens[i]
            out[i] = params:sub(startIdx, startIdx + len - 1)
            startIdx = startIdx + len + 1
        end
        return out
    end

    --[[
    Expand function macros in a single pass.

    Key point: on a non-macro function (e.g. math.floor(...)) skip only the function name and keep scanning inside the parentheses,
    otherwise getA(...) nested in math.floor(getA(x) * t) would never be expanded.
    The old implementation ran gsub over the whole file once per macro, about 90ms for 62KB; this single pass is about 10ms.
    ]]
    local function expandPass(str)
        local out = {}
        local i, n = 1, #str
        while i <= n do
            local nameStart, nameEnd, name = str:find("([%a_][%w_]*)[ \t]*%(", i)
            if not nameStart then
                out[#out + 1] = str:sub(i)
                break
            end

            out[#out + 1] = str:sub(i, nameStart - 1)

            -- find's second return value is the end of the whole match, exactly the position of '('
            local openPos = nameEnd
            local parens = str:sub(openPos):match("^%b()")

            if not parens then
                out[#out + 1] = str:sub(nameStart, nameEnd)
                i = nameEnd + 1
            else
                local data = funcMacros[name]
                if data then
                    local params = splitParams(parens:sub(2, -2))
                    if #params ~= #data[1] then
                        -- Comments/strings may contain text like getA(a,b); when the argument count does not match
                        -- leave it as is so doc comments are not expanded as code.
                        out[#out + 1] = str:sub(nameStart, openPos + #parens - 1)
                        i = openPos + #parens
                    else

                    local expr = data[2]
                    for k = 1, #data[1] do
                        local safe = params[k]:gsub("%%", "%%%%")
                        expr = expr:gsub(data[1][k], safe)
                    end

                    -- Line numbers must stay 1:1 with the source: neither macro calls nor expansions may cross lines
                    if parens:find("\n", 1, true) or expr:find("\n", 1, true) then
                        error("[DGS]Macro '" .. name .. "' must stay on one line")
                    end
                        out[#out + 1] = expr
                        i = openPos + #parens
                    end
                else
                    -- Non-macro: output up to '(' and continue scanning inside the parentheses
                    out[#out + 1] = str:sub(nameStart, openPos)
                    i = openPos + 1
                end
            end
        end
        return table.concat(out)
    end

    local function replaceObjectMacros(str)
        if not next(objMacros) then return str end
        return (str:gsub("%f[%w_]([%a_][%w_]*)%f[^%w_]", function(name)
            local value = objMacros[name]
            if value ~= nil then return tostring(value) end
            return name
        end))
    end

    local depth = 0
    while true do
        local before = codeString
        codeString = expandPass(codeString)
        codeString = replaceObjectMacros(codeString)
        if codeString == before then break end
        depth = depth + 1
        if depth >= 50 then
            error("[DGS]Infinity macro expansion")
        end
    end

    return codeString
end
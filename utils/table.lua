--[[
================================================================================
DGS4 table utility library - table operations from old_dgs
================================================================================
]]

-- ==================== Local acceleration ====================
local tableInsert = table.insert
local tableRemove = table.remove

-- ==================== Basic lookup and removal ====================

function table.find(t, key)
    for k, v in next, t do
        if v == key then
            return k
        end
    end
    return nil
end

function table.findNest(t, key, nkey)
    for k, v in next, t do
        if v[nkey] == key then
            return k
        end
    end
    return nil
end

function table.removeItemFromArray(t, item)
    for i = 1, #t do
        if t[i] == item then
            table.remove(t, i)
            return true
        end
    end
    return false
end

-- ==================== Counting ====================

function table.count(t)
    local cnt = 0
    for _ in next, t do
        cnt = cnt + 1
    end
    return cnt
end

function table.deepcount(tabl)
    local cnt = 0
    for k, v in pairs(tabl) do
        cnt = cnt + 1
        if type(v) == "table" then
            cnt = cnt + table.deepcount(v)
        end
    end
    return cnt
end

-- ==================== Copy ====================

function table.deepCopy(obj)
    local InTable = {}
    local function Func(obj)
        if type(obj) ~= "table" then
            return obj
        end
        local NewTable = {}
        InTable[obj] = NewTable
        for k, v in pairs(obj) do
            NewTable[Func(k)] = Func(v)
        end
        return setmetatable(NewTable, getmetatable(obj))
    end
    return Func(obj)
end

function table.shallowCopy(obj)
    local InTable = {}
    for k, v in pairs(obj) do
        InTable[k] = v
    end
    return InTable
end

-- ==================== Key operations ====================

function table.getKeys(obj)
    local newTable = {}
    for k in pairs(obj) do
        newTable[#newTable + 1] = k
    end
    table.sort(newTable)
    return newTable
end

-- ==================== Merge and complement ====================

function table.merger(...)
    local tab = {...}
    if #tab > 1 then
        local result = {}
        for k, v in ipairs(tab) do
            if type(v) ~= "table" then
                assert(false, "Bad argument @table.merger at argument " .. k .. ", expect table got " .. type(v))
                return false
            end
            for _k, _v in pairs(v) do
                result[_k] = _v
            end
        end
        return result
    else
        return tab[1] or false
    end
end

function table.complement(theall, ...)
    assert(type(theall) == "table", "Bad argument @table.complement at argument 1, expect table got " .. type(theall))
    local remove = table.merger(...)
    local newtable = {}
    for k, v in pairs(theall) do
        if not table.find(remove) then
            tableInsert(newtable, v)
        end
    end
    return newtable
end

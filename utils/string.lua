--[[
================================================================================
DGS4 string utility library - string and UTF8 operations
================================================================================
]]

-- ==================== Local acceleration ====================
local len, find, sub = string.len, string.find, string.sub
local utf8Len, utf8Byte, utf8Sub = utf8.len, utf8.byte, utf8.sub

-- ==================== String splitting ====================

function string.split(s, delim)
    local delimLen = len(delim)
    if type(delim) ~= "string" or delimLen <= 0 then
        return false
    end
    local start, index, t = 1, 1, {}
    while true do
        local pos = find(s, delim, start, true)
        if not pos then
            break
        end
        t[index] = sub(s, start, pos - 1)
        start = pos + delimLen
        index = index + 1
    end
    t[index] = sub(s, start)
    return t
end

-- ==================== UTF8 utilities ====================

--[[
Get character type:
0: symbol
1: character
]]
function utf8.getCharType(c)
    local cCode = utf8Byte(c)
    local cType = 1
    if cCode <= 47 then
        cType = 0
    elseif cCode <= 57 then
        cType = 1
    elseif cCode <= 64 then
        cType = 0
    elseif cCode <= 90 then
        cType = 1
    elseif cCode <= 96 then
        cType = 0
    elseif cCode <= 122 then
        cType = 1
    elseif cCode <= 127 then
        cType = 0
    end
    return cType
end

local utf8GetCharType = utf8.getCharType

--[[
Find complete word boundaries
Returns: start position, end position, character type
]]
function dgsSearchFullWordType(text, index, side)
    local textLen = utf8Len(text)
    if side == 1 then
        index = index + 1
    end
    local startStr = utf8Sub(text, index, index)
    if not startStr or startStr == "" then
        return 0, textLen
    end
    local startType = utf8GetCharType(startStr)
    local frontPos = index
    local backPos = index
    while true do
        frontPos = frontPos - 1
        if frontPos < 0 then
            break
        end
        local searchChar = utf8Sub(text, frontPos, frontPos)
        if not searchChar or searchChar == "" then
            break
        end
        if utf8GetCharType(searchChar) ~= startType then
            break
        end
    end
    while true do
        backPos = backPos + 1
        if backPos > textLen then
            break
        end
        local searchChar = utf8Sub(text, backPos, backPos)
        if not searchChar or searchChar == "" then
            break
        end
        if utf8GetCharType(searchChar) ~= startType then
            break
        end
    end
    return frontPos, backPos - 1, startType
end

--[[
Check whether a string contains Arabic characters
]]
function utf8.isContainsArabic(text)
    local len = #text
    local i = 1
    while i <= len do
        local b1 = text:byte(i)
        if not b1 then
            break
        end
        if b1 >= 216 and b1 <= 219 then  -- U+0600–U+06FF
            return true
        elseif b1 == 217 then  -- U+0750–U+075F
            local b2 = text:byte(i + 1)
            if b2 and b2 >= 144 and b2 <= 159 then
                return true
            end
        elseif b1 == 218 then  -- U+0760–U+077F
            local b2 = text:byte(i + 1)
            if b2 and b2 >= 128 and b2 <= 191 then
                return true
            end
        elseif b1 == 224 then  -- U+08A0–U+08FF
            local b2 = text:byte(i + 1)
            local b3 = text:byte(i + 2)
            if b2 == 162 and b3 and b3 >= 160 and b3 <= 191 then
                return true
            elseif b2 == 163 and b3 and b3 >= 128 and b3 <= 191 then
                return true
            end
        elseif b1 == 239 then  -- U+FB50–U+FDFF, U+FE70–U+FEFF
            local b2 = text:byte(i + 1)
            local b3 = text:byte(i + 2)
            if b2 and b3 then
                if (b2 >= 172 and b2 <= 175) or (b2 >= 186 and b2 <= 191) then
                    return true
                end
            end
        elseif b1 == 240 then  -- U+1EE00–U+1EEFF
            local b2 = text:byte(i + 1)
            local b3 = text:byte(i + 2)
            local b4 = text:byte(i + 3)
            if b2 == 158 and b3 and b4 and
               b3 >= 184 and b3 <= 187 and
               b4 >= 128 and b4 <= 191 then
                return true
            end
        end
        if b1 < 128 then
            i = i + 1
        elseif b1 < 192 then
            i = i + 1
        elseif b1 < 224 then
            i = i + 2
        elseif b1 < 240 then
            i = i + 3
        else
            i = i + 4
        end
    end
    return false
end

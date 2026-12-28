--[[
================================================================================
Updater (server side)
================================================================================

Looks for a newer DGS on GitHub and tells the server log about it.
An admin installs it with /updatedgs; nothing is ever installed without that command.

  1. update.cfg on the branch holds the version number. Higher than ours: there is an update.
  2. The branch is pinned to its current commit, so every file comes from the same version.
  3. The git tree gives the hash of each file. Only files that differ are downloaded,
     and each one is checked against its hash.
  4. Files are written after all of them have arrived; meta.xml and update.cfg go last.
     A failed download leaves the installed version as it was.

An update keeps: the values of <setting> in meta.xml, the lines between the two
"Add Your Styles Here" comments, and styleManager/styleMapper.lua.
The previous meta.xml is saved as meta.xml.bak.

To publish a new version, raise the number in update.cfg.
]]

local REPOSITORY = "thisdp/dgs4"
local PARALLEL = 4                                          -- downloads at the same time
local KEEP = { ["styleManager/styleMapper.lua"] = true }    -- edited by server owners, only written when missing
local STYLES = "(<!%-%-%$Add Your Styles Here%-%->)(.-)(<!%-%-&Add Your Styles Here%-%->)"

local function setting(name) return tostring(get("*" .. name)) end
local branch = setting("updateBranch")

local function say(text, level, player)
    text = "[DGS Updater] " .. text
    outputDebugString(text, level or 3)
    if isElement(player) and getElementType(player) == "player" then outputChatBox(text, player, 120, 200, 255) end
end

local function readFile(path)
    local file = fileExists(path) and fileOpen(path, true)
    if not file then return end
    local size = fileGetSize(file)
    local data = size > 0 and fileRead(file, size) or ""
    fileClose(file)
    return data
end

local function writeFile(path, data)
    if fileExists(path) then fileDelete(path) end
    local file = fileCreate(path)
    if not file then return false end
    local written = data == "" or fileWrite(file, data)
    fileClose(file)
    return written and true or false
end

local function gitHash(data) return hash("sha1", "blob " .. #data .. "\0" .. data):lower() end

local version = tonumber(readFile("update.cfg") or "") or 0
setElementData(resourceRoot, "Version", tostring(version))
addCommandHandler("dgsver", function(player) say("Current version: " .. version, 3, player) end)

if setting("updater") ~= "true" then return end

-- ==================== Requests ====================

local function request(url, onDone, onFail, headers)
    local sent = fetchRemote(url, { connectionAttempts = 3, connectTimeout = 15000, headers = headers or {} }, function(data, info)
        if info.success then onDone(data) else onFail(tostring(info.statusCode)) end
    end)
    if not sent then onFail("the request could not be sent") end
end

local function rawURL(ref, path)
    path = path:gsub("[^%w/%.%-_~]", function(c) return ("%%%02X"):format(c:byte()) end)
    return ("https://raw.githubusercontent.com/%s/%s/%s"):format(REPOSITORY, ref, path)
end

local function apiURL(path) return ("https://api.github.com/repos/%s/%s"):format(REPOSITORY, path) end

local function allowed(player)
    if hasObjectPermissionTo(resource, "function.fetchRemote", false) then return true end
    say(("No permission to use fetchRemote. Allow it with: aclrequest allow %s function.fetchRemote"):format(getResourceName(resource)), 2, player)
end

-- ==================== Check ====================

local function check(onNewer, onLatest, player)
    request(rawURL(branch, "update.cfg"), function(data)
        local latest = tonumber(data:match("[%d%.]+") or "")
        if not latest then return onLatest("update.cfg on GitHub holds no version number", 2) end
        if latest > version then return onNewer(latest) end
        onLatest(("Version %s is the latest"):format(version))
    end, function(reason)
        onLatest(("Could not read the latest version from branch '%s' (%s)"):format(branch, reason), 2)
    end)
end

local command = setting("updateCommand")
local function periodicCheck()
    if not allowed() then return end
    check(function(latest)
        say(("New version available: %s -> %s. Read the changes at https://github.com/%s/commits/%s, then install it with /%s")
            :format(version, latest, REPOSITORY, branch, command))
    end, say)
end

if setting("updateCheck") == "true" then
    periodicCheck()
    setTimer(periodicCheck, math.max(tonumber(setting("updateCheckInterval")) or 120, 10) * 60000, 0)
end

-- ==================== Install ====================

-- Carry the owner's settings and style files over to the new meta.xml
local function mergeMeta(old, new)
    local _, styles = old:match(STYLES)
    if styles then new = new:gsub(STYLES, function(head, _, tail) return head .. styles .. tail end, 1) end
    local values = {}
    for tag in old:gmatch("<setting%s[^>]*>") do
        local name = tag:match('%sname="([^"]*)"')
        if name then values[name] = tag:match('%svalue="([^"]*)"') end
    end
    return (new:gsub("<setting%s[^>]*>", function(tag)
        local value = values[tag:match('%sname="([^"]*)"') or ""]
        return value and (tag:gsub('(%svalue=")[^"]*', function(head) return head .. value end, 1))
    end))
end

-- The list comes from the internet, so never let it point outside this resource
local function isInside(path) return not (path:find("..", 1, true) or path:find("\\", 1, true) or path:find("^[:@/]")) end

local busy = false
local function install(latest, player)
    busy = true
    local function stop(text, level)
        busy = false
        say(text, level or 2, player)
    end
    local function failed(what) return function(reason) stop(("Update cancelled, nothing was changed: %s (%s)"):format(what, reason)) end end

    local commit, hashes, meta
    local function write(files, list)
        for _, path in ipairs(list) do
            if not writeFile(path, files[path]) then
                return stop(("Could not write %s. The update is incomplete, use /%s again"):format(path, command), 1)
            end
        end
        local old = readFile("meta.xml")
        writeFile("meta.xml.bak", old)
        if not writeFile("meta.xml", mergeMeta(old, meta)) or not writeFile("update.cfg", tostring(latest)) then
            return stop("Could not write meta.xml. The previous one is meta.xml.bak", 1)
        end
        version = latest
        stop(("Updated to %s, %d files changed. Restart %s to use it"):format(latest, #list, getResourceName(resource)), 3)
    end

    local function download()
        local list, seen = {}, {}
        for path in meta:gsub("<!%-%-.-%-%->", ""):gmatch('<%a+%s[^>]-src="([^"]+)"') do
            if not seen[path] then
                seen[path] = true
                if not hashes[path] or not isInside(path) then return failed("meta.xml lists a file that is not in the repository")(path) end
                local current = readFile(path)
                if not (current and (KEEP[path] or gitHash(current) == hashes[path])) then list[#list + 1] = path end
            end
        end
        if #list == 0 then return write({}, list) end
        say(("Downloading %d files"):format(#list), 3, player)

        local files, started, arrived, cancelled = {}, 0, 0, false
        local function cancel(reason)
            if cancelled then return end
            cancelled = true
            failed("a file could not be downloaded")(reason)
        end
        local function next()
            started = started + 1
            local path = list[started]
            if not path or cancelled then return end
            request(rawURL(commit, path), function(data)
                if gitHash(data) ~= hashes[path] then return cancel(path .. ": wrong hash") end
                files[path], arrived = data, arrived + 1
                if cancelled then return end
                if arrived == #list then return write(files, list) end
                next()
            end, function(reason) cancel(path .. ": " .. reason) end)
        end
        for _ = 1, PARALLEL do next() end
    end

    request(apiURL("commits/" .. branch), function(data)
        commit = data:match("^%x+$")
        if not commit then return failed("the latest commit")("bad answer") end
        request(apiURL("git/trees/" .. commit .. "?recursive=1"), function(data)
            local tree = fromJSON(data)
            if type(tree) ~= "table" or type(tree.tree) ~= "table" or tree.truncated == true then return failed("the file list")("bad answer") end
            hashes = {}
            for _, entry in ipairs(tree.tree) do
                if entry.type == "blob" then hashes[entry.path] = entry.sha end
            end
            request(rawURL(commit, "meta.xml"), function(data)
                if gitHash(data) ~= hashes["meta.xml"] then return failed("meta.xml")("wrong hash") end
                meta = data
                download()
            end, failed("meta.xml"))
        end, failed("the file list"))
    end, failed("the latest commit"), { Accept = "application/vnd.github.sha" })
end

local function isAdmin(player)
    if hasObjectPermissionTo(player, "command." .. command, false) then return true end
    local user = "user." .. getAccountName(getPlayerAccount(player))
    for _, name in ipairs({ "Admin", "Console" }) do
        local group = aclGetGroup(name)
        if group and isObjectInACLGroup(user, group) then return true end
    end
    return false
end

addCommandHandler(command, function(player)
    if not isAdmin(player) then
        say(getPlayerName(player) .. " tried to update DGS without permission", 2)
        return outputChatBox("[DGS Updater] Access denied", player, 255, 80, 80)
    end
    if busy then return say("An update is already running", 3, player) end
    if not allowed(player) then return end
    busy = true
    say("Update requested by " .. getPlayerName(player), 3, player)
    check(function(latest) install(latest, player) end, function(text, level)
        busy = false
        say(text, level, player)
    end)
end)

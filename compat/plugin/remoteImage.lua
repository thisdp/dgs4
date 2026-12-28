--[[
================================================================================
DGS 3 compatibility: remote image (used as an image: show a placeholder first, swap in the downloaded image when done)
================================================================================

dgsGetProperty(image, "loadState"): 0 not loaded, 1 downloading, 2 done, 3 failed.
Placeholders are changed with dgsSetProperty(image, "defaultImages", { unloadedTex = , loadingTex = , failedTex = }).

Unlike the old version: a failed download or a non-image download gives 3 and shows failedTex (the old version wrote 0 or errored); while downloading it shows loadingTex.
]]
dgsRegisterPluginType("dgs-dxremoteimage")

local SHADER = [[
texture textureRef;
technique remoteImage { Pass P0 { Texture[0] = textureRef; } }
]]
local BLANK = DGSBuiltInTex.transParent_1x1
remoteImageDefaultImages = { unloadedTex = BLANK, loadingTex = BLANK, failedTex = BLANK }
local PLACEHOLDER = { [0] = "unloadedTex", [1] = "loadingTex", [3] = "failedTex" }

local function check(image, name)
    if dgsGetPluginType(image) ~= "dgs-dxremoteimage" then error(dgsGenAsrt(image, name, 1, "plugin dgs-dxremoteimage"), 3) end
    return dgsElementData[image]
end

-- Change state. texture is the downloaded texture; if absent show the placeholder for this state, and keep the old image if one is already present (redownload)
local function setState(image, state, texture)
    dgsSetData(image, "loadState", state)
    local data = dgsElementData[image]
    if texture then
        dgsSetData(image, "textureRef", texture)
    elseif not (state == 1 and data.downloaded) then
        texture = data.defaultImages[PLACEHOLDER[state]]
        dgsSetData(image, "textureRef", isElement(texture) and texture or false)
    end
    if isElement(texture) then dxSetShaderValue(image, "textureRef", texture) end
end

local function dropTexture(data)
    local texture = data.downloaded
    data.downloaded = nil
    if isElement(texture) then destroyElement(texture) end
end

function dgsCreateRemoteImage(website)
    local image = dxCreateShader(SHADER)
    dgsSetData(image, "asPlugin", "dgs-dxremoteimage")
    dgsSetData(image, "defaultImages", table.shallowCopy(remoteImageDefaultImages))
    setState(image, 0)
    addEventHandler("onClientElementDestroy", image, function()
        local data = dgsElementData[source]
        if not data then return end
        dgsRemoteImageAbort(source)
        if not data.keepTexture then dropTexture(data) end
    end, false, "high")
    if website then dgsRemoteImageRequest(image, website) end
    dgsTriggerEvent("onDgsPluginCreate", image, sourceResource)
    return image
end

function dgsRemoteImageRequest(image, website, forceReload)
    local data = check(image, "dgsRemoteImageRequest")
    if type(website) ~= "string" then error(dgsGenAsrt(website, "dgsRemoteImageRequest", 2, "string"), 2) end
    if data.loadState == 1 then
        if not forceReload then return false end
        dgsRemoteImageAbort(image)
    end
    setState(image, 1)
    -- The client can only download from websites the player has allowed
    local host = website:match("^%s*%a[%w+.-]*://([^/\\?#]+)") or website:match("^%s*([^/\\?#]+)") or ""
    host = host:gsub("^.*@", ""):gsub(":%d+$", "")
    if not isBrowserDomainBlocked(host) then return dgsRemoteImageDoRequest(image, website) end
    requestBrowserDomains({ host }, false, function(accepted)
        if not isElement(image) then return end
        if accepted then dgsRemoteImageDoRequest(image, website) else setState(image, 3) end
    end)
    return true
end

function dgsRemoteImageDoRequest(image, website)
    local data = check(image, "dgsRemoteImageDoRequest")
    if type(website) ~= "string" then error(dgsGenAsrt(website, "dgsRemoteImageDoRequest", 2, "string"), 2) end
    local request
    request = fetchRemote(website, { queueName = tostring(image) }, function(content, response)
        if isElement(image) and data.fetchRemoteHandler == request then dgsOnRemoteImageReceive(image, content, response) end
    end)
    data.fetchRemoteHandler = request
    if not request then setState(image, 3) return false end
    return true
end

function dgsRemoteImageAbort(image)
    local data = check(image, "dgsRemoteImageAbort")
    local request = data.fetchRemoteHandler
    data.fetchRemoteHandler = nil
    if request and table.find(getRemoteRequests(), request) then abortRemoteRequest(request) end
    if data.loadState == 1 then setState(image, data.downloaded and 2 or 0, data.downloaded) end
    return true
end

function dgsRemoteImageGetTexture(image) return check(image, "dgsRemoteImageGetTexture").textureRef end
function dgsGetRemoteImageLoadState(image) return check(image, "dgsGetRemoteImageLoadState").loadState end

function dgsOnRemoteImageReceive(image, content, response)
    local data = dgsElementData[image]
    if not data then return end
    data.fetchRemoteHandler = nil
    local texture = response.success and dxCreateTexture(content) or nil
    if data.keepTexture then data.downloaded = nil else dropTexture(data) end
    if texture then
        data.downloaded = texture
        addEventHandler("onClientElementDestroy", texture, function()       -- Another script deleted the texture
            local now = isElement(image) and dgsElementData[image]
            if now and now.downloaded == source then now.downloaded = nil; setState(image, 0) end
        end, false)
        setState(image, 2, texture)
    else
        setState(image, 3)
    end
    dgsTriggerEvent("onDgsRemoteImageLoad", image, response)
end

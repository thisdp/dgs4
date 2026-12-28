--[[
================================================================================
兼容 DGS 3：网络图片（当图片用：先显示占位图，下载完换成下载的图）
================================================================================

dgsGetProperty(图, "loadState")：0 没有载入，1 正在下载，2 好了，3 失败。
占位图用 dgsSetProperty(图, "defaultImages", { unloadedTex = , loadingTex = , failedTex = }) 换。

和旧版不同：下载失败、下载来的不是图片时是 3 并显示 failedTex（旧版写成 0，或者报错）；下载途中显示 loadingTex。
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

-- 换状态。texture 是下载好的贴图；没有就显示这个状态的占位图，已经有图时（重新下载）留着旧的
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
    -- 客户端只能从玩家允许过的网站下载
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
        addEventHandler("onClientElementDestroy", texture, function()       -- 别的脚本把贴图删了
            local now = isElement(image) and dgsElementData[image]
            if now and now.downloaded == source then now.downloaded = nil; setState(image, 0) end
        end, false)
        setState(image, 2, texture)
    else
        setState(image, 3)
    end
    dgsTriggerEvent("onDgsRemoteImageLoad", image, response)
end

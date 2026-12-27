--[[
================================================================================
DGS4 RemoteImage - dgsCreateRemoteImage
================================================================================

remoteImage 是原生 shader element（dxCreateShader 返回），不是 DGS class 实例，
所以和 effect3D 一样保持【函数式 API】。它从远程 URL fetch 图片，下载完成后作为
shader 的 textureRef 显示。

状态用 module 级弱表 dgsRemoteImageState（shader element → 状态表），替代老版的
dgsSetData/dgsElementData，shader 销毁后自动清理。

loadState:
    0 = unloaded
    1 = loading
    2 = loaded
    3 = failed

相对老版 remoteImage.lua 的改动（bug 修正）：
  1. 老版 dgsOnRemoteImageReceive 失败分支写 `loadState = 0`（注释却写 "Failed"），
     且用 unloadedTex 占位 —— 应为 loadState = 3 + failedTex。已修正。
  2. 老版 `dxCreateTexture(data)` 失败（返回 false）未检查，继续 dgsSetData(false,...)
     会崩。已加 `if texture then` 保护。

降级（依赖缺失，见 memory dgs4-port-gaps）：
  - 老版 dgsRemoteImageRequest 里检查 browser domain 白名单（isBrowserDomainBlocked
    + requestBrowserDomains），新版无此机制。fetchRemote 走 ACL（meta.xml 已授权
    function.fetchRemote），不依赖 CEF domain 白名单，故直接请求，跳过该检查。
  - 老版用 dgsElementData[texture].DGSContainer 在 texture 销毁时反查容器，新版
    改用闭包捕获 remoteImage（更简单，且避免把 DGS 实例塞进 MTA element data）。
================================================================================
]]

local remoteImagePlaceHolder = [[
texture textureRef;
technique remoteImage {
	Pass P0 {
		Texture[0] = textureRef;
	}
}
]]

-- shader element → { loadState, textureRef, defaultImages, fetchRemoteHandler, keepTexture }
local dgsRemoteImageState = setmetatable({}, {__mode = "k"})

-- 三个默认占位图在老版都是 DGSBuiltInTex.transParent_1x1，比较时统一用该常量。
local dgsRemoteImagePlaceholderTex = DGSBuiltInTex.transParent_1x1

-- @dgsLazy 首次调用 dgsCreateRemoteImage 才加载
function dgsCreateRemoteImage(website)
	local remoteImage = dxCreateShader(remoteImagePlaceHolder)
	if not remoteImage then return false end
	dgsRemoteImageState[remoteImage] = {
		loadState = 0,        -- unloaded
		textureRef = dgsRemoteImagePlaceholderTex,
		defaultImages = {
			unloadedTex = dgsRemoteImagePlaceholderTex,
			loadingTex = dgsRemoteImagePlaceholderTex,
			failedTex = dgsRemoteImagePlaceholderTex,
		},
		fetchRemoteHandler = nil,
		keepTexture = false,
	}
	dxSetShaderValue(remoteImage, "textureRef", dgsRemoteImagePlaceholderTex)

	addEventHandler("onClientElementDestroy", remoteImage, function()
		local state = dgsRemoteImageState[source]
		if not state then return end
		-- 中止进行中的 fetchRemote（此处不调带校验的 dgsRemoteImageAbort，
		-- 弱表 key 在销毁回调里可能已被清空，直接内联更安全）
		local h = state.fetchRemoteHandler
		if h then
			local index = table.find(getRemoteRequests(), h)
			state.fetchRemoteHandler = nil
			if index then abortRemoteRequest(h) end
		end
		-- 清理已加载的远程纹理（占位图不销毁）
		local textureRef = state.textureRef
		if isElement(textureRef) and textureRef ~= dgsRemoteImagePlaceholderTex then
			destroyElement(textureRef)
		end
	end, false)

	if website then
		dgsRemoteImageRequest(remoteImage, website)
	end
	dgsTriggerEvent("onDgsPluginCreate", remoteImage, sourceResource)
	return remoteImage
end

function dgsRemoteImageRequest(remoteImage, website, forceReload)
	if not dgsRemoteImageState[remoteImage] then
		error(dgsGenAsrt(remoteImage, "dgsRemoteImageRequest", 1, "plugin dgs-remoteimage"))
	end
	if type(website) ~= "string" then
		error(dgsGenAsrt(remoteImage, "dgsRemoteImageRequest", 2, "string"))
	end
	local state = dgsRemoteImageState[remoteImage]
	if state.loadState == 1 then    -- 正在加载
		if not forceReload then return false end
		dgsRemoteImageAbort(remoteImage)
	end
	state.loadState = 1             -- loading
	-- 降级：老版在此检查 browser domain 白名单并可能弹授权，新版无此机制，
	-- fetchRemote 走 ACL，直接请求。
	dgsRemoteImageDoRequest(remoteImage, website)
end

function dgsRemoteImageDoRequest(remoteImage, website)
	if not dgsRemoteImageState[remoteImage] then
		error(dgsGenAsrt(remoteImage, "dgsRemoteImageDoRequest", 1, "plugin dgs-remoteimage"))
	end
	if type(website) ~= "string" then
		error(dgsGenAsrt(remoteImage, "dgsRemoteImageDoRequest", 2, "string"))
	end
	local frHandler = fetchRemote(website, {
		["queueName"] = tostring(remoteImage),    -- 每个 remoteImage 独立队列
	}, function(data, response)
		dgsOnRemoteImageReceive(remoteImage, data, response)
	end)
	dgsRemoteImageState[remoteImage].fetchRemoteHandler = frHandler
end

function dgsRemoteImageAbort(remoteImage)
	if not dgsRemoteImageState[remoteImage] then
		error(dgsGenAsrt(remoteImage, "dgsRemoteImageAbort", 1, "plugin dgs-remoteimage"))
	end
	local state = dgsRemoteImageState[remoteImage]
	local h = state.fetchRemoteHandler
	if not h then return true end
	local index = table.find(getRemoteRequests(), h)
	state.fetchRemoteHandler = nil
	if not index then return true end
	abortRemoteRequest(h)
end

function dgsRemoteImageGetTexture(remoteImage)
	local state = dgsRemoteImageState[remoteImage]
	return state and state.textureRef or nil
end

function dgsGetRemoteImageLoadState(remoteImage)
	if not dgsRemoteImageState[remoteImage] then
		error(dgsGenAsrt(remoteImage, "dgsGetRemoteImageLoadState", 1, "plugin dgs-remoteimage"))
	end
	return dgsRemoteImageState[remoteImage].loadState
end

function dgsOnRemoteImageReceive(remoteImage, data, response)
	if not isElement(remoteImage) then return end
	local state = dgsRemoteImageState[remoteImage]
	if not state then return end

	local textureRef = state.textureRef
	if isElement(textureRef) and not state.keepTexture then
		if textureRef ~= dgsRemoteImagePlaceholderTex then
			destroyElement(textureRef)
		end
	end

	if response.success then
		local texture = dxCreateTexture(data)
		if texture then
			addEventHandler("onClientElementDestroy", texture, function()
				if not isElement(remoteImage) then return end
				local cstate = dgsRemoteImageState[remoteImage]
				if cstate then
					cstate.textureRef = false
					cstate.loadState = 0   -- unloaded
					if isElement(cstate.defaultImages.unloadedTex) then
						dxSetShaderValue(remoteImage, "textureRef", cstate.defaultImages.unloadedTex)
					end
				end
			end, false)
			state.loadState = 2            -- loaded
			state.textureRef = texture
			dxSetShaderValue(remoteImage, "textureRef", texture)
		else
			-- dxCreateTexture 失败（data 不是合法图片），走 failed 分支
			state.loadState = 3
			if isElement(state.defaultImages.failedTex) then
				dxSetShaderValue(remoteImage, "textureRef", state.defaultImages.failedTex)
			end
		end
	else
		state.loadState = 3                -- failed（老版误设 0，此处修正）
		if isElement(state.defaultImages.failedTex) then
			dxSetShaderValue(remoteImage, "textureRef", state.defaultImages.failedTex)
		end
	end
	dgsTriggerEvent("onDgsRemoteImageLoad", remoteImage, response)
end

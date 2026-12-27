--[[
================================================================================
DGS4 QRCode - dgsRequestQRCode（本地生成版）
================================================================================

QRCode 是原生 texture element（dxCreateTexture 返回），不是 DGS class 实例，
保持【函数式 API】。

相对老版 plugin/QRCode.lua 的改动：
  1. 【本地生成】不再 fetchRemote qrserver.com。改用 utils/qrcodegen.lua 的
     dgsQrEncode 在客户端本地生成 QR 模块矩阵，再用 dxSetTexturePixels 填进
     texture。无网络依赖、同步返回、无队列。
  2. 保留 dgsOnQRCodeReceive / dgsGetQRCodeLoaded 签名做 API 兼容（后者对本地
     生成恒返回 true；前者保留"把图片字节填进 texture"的遗留语义）。

状态用 module 级弱表 dgsQRCodeState（texture element → 状态表），texture 销毁后
自动清理。

依赖：utils/qrcodegen.lua（纯 Lua QR 生成器，须先于本文件加载，见执行清单）。
================================================================================
]]

-- texture element → { loaded = true }
local dgsQRCodeState = setmetatable({}, {__mode = "k"})

-- 把 QR 模块矩阵（含 4 模块 quiet zone）渲染成 w×h 的 plain 像素表
-- {{r,g,b,a}, ...}，供 dxSetTexturePixels 使用。
local function buildQRPixels(qr, w, h)
	local qrsize = qr.size
	local border = 4
	local scale = math.floor(math.min(w, h) / (qrsize + border * 2))
	if scale < 1 then scale = 1 end
	local drawSize = qrsize * scale
	local offsetX = math.floor((w - drawSize) / 2)
	local offsetY = math.floor((h - drawSize) / 2)

	-- dxSetTexturePixels 需要的是 RGBA 字节串（每像素 4 字节），不是 table。
	-- 先收集字节值到数组，最后分块 string.char 拼成字符串。
	local bytes = {}
	local n = 0
	for py = 0, h - 1 do
		for px = 0, w - 1 do
			local dark = false
			local qx = math.floor((px - offsetX) / scale)
			local qy = math.floor((py - offsetY) / scale)
			if qx >= 0 and qx < qrsize and qy >= 0 and qy < qrsize then
				dark = dgsQrGetModule(qr, qx, qy)
			end
			local c = dark and 0 or 255
			n = n + 1; bytes[n] = c
			n = n + 1; bytes[n] = c
			n = n + 1; bytes[n] = c
			n = n + 1; bytes[n] = 255
		end
	end

	-- 分块拼接，避免 unpack 一次性展开过多参数（Lua 参数上限）。
	local CHUNK = 4096
	local parts = {}
	local pi = 1
	local i = 1
	while i <= n do
		local j = math.min(i + CHUNK - 1, n)
		parts[pi] = string.char(unpack(bytes, i, j))
		pi = pi + 1
		i = j + 1
	end
	return table.concat(parts)
end

-- @dgsLazy 首次调用 dgsRequestQRCode 才加载
function dgsRequestQRCode(str, w, h)
	w, h = w or 128, h or 128
	local QRCode = dxCreateTexture(w, h)
	if not QRCode then return false end

	local qr = dgsQrEncode(str)
	local loaded = false
	if qr then
		dxSetTexturePixels(QRCode, buildQRPixels(qr, w, h))
		loaded = true
	end

	dgsQRCodeState[QRCode] = { loaded = loaded }
	dgsTriggerEvent("onDgsPluginCreate", QRCode, sourceResource)
	return QRCode
end

function dgsGetQRCodeLoaded(QRCode)
	if not dgsQRCodeState[QRCode] then
		error(dgsGenAsrt(QRCode, "dgsGetQRCodeLoaded", 1, "plugin dgs-qrcode"))
	end
	return dgsQRCodeState[QRCode].loaded
end

-- 遗留 API：把已下载的图片字节填进 texture（本地生成不再调用此函数，
-- 仅为兼容老版外部调用而保留）。
function dgsOnQRCodeReceive(QRCode, data, isSuccess)
	if not isElement(QRCode) then return end
	local state = dgsQRCodeState[QRCode]
	if not state then return end
	if isSuccess then
		local tmp = dxCreateTexture(data)
		if tmp then
			local pixels = dxGetTexturePixels(tmp)
			destroyElement(tmp)
			dxSetTexturePixels(QRCode, pixels)
			state.loaded = true
		end
	end
	dgsTriggerEvent("onDgsQRCodeLoad", QRCode, isSuccess)
end

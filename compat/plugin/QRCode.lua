--[[
================================================================================
兼容 DGS 3：二维码（当图片用；本地生成，不联网）
================================================================================

旧版把字符串发给服务端，由服务端请求 qrserver.com 再回传图片；DGS 4 没有对应的
服务端脚本，这里直接用 utils/qrcodegen.lua 生成。dgsRequestQRCode 同步返回已经
填好像素的贴图，dgsGetQRCodeLoaded 立即为 true；onDgsQRCodeLoad 放到下一帧触发，
这样调用方拿到元素以后再挂事件处理也能收到。
]]
dgsRegisterPluginType("dgs-dxqrcode")

local function check(QRCode, name)
    if dgsGetPluginType(QRCode) ~= "dgs-dxqrcode" then error(dgsGenAsrt(QRCode, name, 1, "dgs-dxqrcode"), 3) end
    return dgsElementData[QRCode]
end

-- dxSetTexturePixels 的像素串是每像素 4 字节，末尾再放 2 字节宽、2 字节高
local function texturePixels(qr, w, h)
    local scale = math.floor(math.min(w, h) / (qr.size + 8))
    if scale < 1 then scale = 1 end
    local offsetX, offsetY = math.floor((w - qr.size * scale) / 2), math.floor((h - qr.size * scale) / 2)
    local bytes, n = {}, 0
    for py = 0, h - 1 do
        local qy = math.floor((py - offsetY) / scale)
        for px = 0, w - 1 do
            local qx = math.floor((px - offsetX) / scale)
            local c = 255
            if qx >= 0 and qx < qr.size and qy >= 0 and qy < qr.size and dgsQrGetModule(qr, qx, qy) then c = 0 end
            bytes[n + 1], bytes[n + 2], bytes[n + 3], bytes[n + 4] = c, c, c, 255
            n = n + 4
        end
    end
    local parts, CHUNK = {}, 4096
    for i = 1, n, CHUNK do
        parts[#parts + 1] = string.char(unpack(bytes, i, math.min(i + CHUNK - 1, n)))
    end
    parts[#parts + 1] = string.char(w % 256, math.floor(w / 256) % 256, h % 256, math.floor(h / 256) % 256)
    return table.concat(parts)
end

function dgsRequestQRCode(str, w, h)
    w, h = math.floor(w or 128), math.floor(h or 128)
    local QRCode = dxCreateTexture(w, h)
    if not QRCode then return false end
    local qr = dgsQrEncode(str)
    local loaded = false
    if qr then
        dxSetTexturePixels(QRCode, texturePixels(qr, w, h))
        loaded = true
    end
    dgsSetData(QRCode, "asPlugin", "dgs-dxqrcode")
    dgsSetData(QRCode, "data", { str, type(str) == "string" and urlEncode(str) or false })
    dgsSetData(QRCode, "loaded", loaded)
    dgsTriggerEvent("onDgsPluginCreate", QRCode, sourceResource)
    setTimer(function()
        if isElement(QRCode) then dgsTriggerEvent("onDgsQRCodeLoad", QRCode, loaded) end
    end, 0, 1)
    return QRCode
end

function dgsGetQRCodeLoaded(QRCode)
    return check(QRCode, "dgsGetQRCodeLoaded").loaded
end

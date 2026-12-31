--[[
================================================================================
DGS 3 compatibility: QR code (used as an image; generated locally, no network)
================================================================================

The old version sent the string to the server, which requested qrserver.com and returned an image; DGS 4 has no
matching server script, so this generates it directly with utils/qrcodegen.lua. dgsRequestQRCode synchronously returns
a texture already filled with pixels, and dgsGetQRCodeLoaded is immediately true; onDgsQRCodeLoad is fired on the next frame,
so callers that attach an event handler after getting the element still receive it.
]]
dgsRegisterPluginType("dgs-dxqrcode")

local function check(QRCode, name)
    if dgsGetPluginType(QRCode) ~= "dgs-dxqrcode" then error(dgsGenAsrt(QRCode, name, 1, "dgs-dxqrcode"), 3) end
    return dgsElementData[QRCode]
end

-- The pixel string for dxSetTexturePixels is 4 bytes per pixel, followed by 2 bytes width and 2 bytes height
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

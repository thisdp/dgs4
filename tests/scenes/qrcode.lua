-- 二维码：DGS 4 本地生成；DGS 3 还走服务端，这里用同一张二维码 PNG 模拟服务端回传，
-- 让两版能逐像素对照。PNG 是本地生成器对同一字符串生成的像素做成的。
local fixture = Sim.unbase64("iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAACZUlEQVR42u3dUWrEMAwFwNz/0u0JCg3Rk2V7HuzP0mYXZyCSnXifH7k6jyEAQAAQAAQAAUAAEAAEAAFAABAABAABQAAQAAQAAUAAEAD+OuDzlL+qPus/x3l7/AnjAAAAAAAwEEDiOFUn4ssxJ4wDAAAAAMBGAN5e4768/3bQquqEznEAAAAAALgQwJdW9EvLlgADAAAAAABA+SAn/gYAAAAAAIBRM2CJz6parDETCAAAAFwOoHNgJ7/vhhAAAADgEgCdSS8MddYhy8YQAAAAACB/gtK3ZlXdHlb1farGCgAAAADggBqgqs3pfOijql1NtLcAAAAAAAcAqLqmJ2qPCcCOrwEAAACAkwAkWrlEOzkBSVV7CwAAAAAwEMCXljDRRlVdr78ATnwuAAAAAMDwGiBxJ23nSUksPB3/YAgAAABwG4AJs3mJ2mPCQhIAAAAAwAEzgRPaq6raI71v4ZGLQQAAAMANABLHSe80vks9AwAAAACwURvYue9f1WCu2oSqMwAAAAAADTXAqmfxVgGYcMcvAAAAAMDCGiA9IIm6YtVzi8dvEgUAAADcBqBzEWfVOn76dcw8AAAAAHDz4+ETUCVqg933IQQAAAAAaG730s/ifRn8HX/5FAAAAABg+GLQqmv9qu+TQAsAAAAAsCmAVT8enT65q34jCQAAAADgQgDT7iVI/O+RbSAAAAAAQA5A5yJO1Qk9fjEIAAAAAKB/JjC9KZMdQgAAAAAAlsyMJWqP9I7i0xaAAAAAAABCAGSvAACAACAACAACgAAgAAgAAoAAIAAIAAKAACAACAACgAAgAMgZ+QXZVz48jzrtFAAAAABJRU5ErkJggg==")

local qr = dgsRequestQRCode("https://wiki.multitheftauto.com", 128, 128)
local loads = {}
addEventHandler("onDgsQRCodeLoad", root, function(_, success)
    loads[#loads + 1] = tostring(success)
end)
note("type", dgsGetPluginType(qr), getElementType(qr), dxGetMaterialSize(qr))

if version == "dgs3" then
    -- 模拟器还没实现图片像素解码；旧版取一张图片的像素时会拿到全零，这里先直接返回原图数据
    Sim.decodeImage = function(info) return info.raw end
    -- 模拟旧版服务端回传二维码图片
    local request = Sim.sent[#Sim.sent]
    Sim.trigger("DGSI_ReceiveQRCode", Sim.localPlayer, fixture, true, request[#request])
end

Sim.step(1)
note("loaded", dgsGetQRCodeLoaded(qr))
note("loads", table.concat(loads, " "))
dgsCreateImage(100, 100, 128, 128, qr, false)
Sim.step(2) shot("qr")

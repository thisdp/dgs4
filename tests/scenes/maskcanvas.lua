-- 画布（RenderTarget）作为 dgsCreateMask 的源材质：wiki DgsCreateCanvas 的示例。
local source = dxCreateTexture(16, 16)
local circle = dgsCreateMask(source, "circle")
local canvas = dgsCreateCanvas(circle, 64, 64)

local ok, mask = pcall(dgsCreateMask, canvas, "backgroundFilter")
note("mask from canvas", ok, ok and dgsGetPluginType(mask) or "failed")
local ok2, invert = pcall(dgsCreateMask, canvas, "colorInverter")
note("inverter from canvas", ok2, ok2 and dgsGetPluginType(invert) or "failed")
note("errors", tostring(Sim.errors or 0))

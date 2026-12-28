-- Plugin events: remote image load, QR code load.
showCursor(true)
local fixture = Sim.unbase64("iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAACZUlEQVR42u3dUWrEMAwFwNz/0u0JCg3Rk2V7HuzP0mYXZyCSnXifH7k6jyEAQAAQAAQAAUAAEAAEAAFAABAABAABQAAQAAQAAUAAEAD+OuDzlL+qPus/x3l7/AnjAAAAAAAwEEDiOFUn4ssxJ4wDAAAAAMBGAN5e4768/3bQquqEznEAAAAAALgQwJdW9EvLlgADAAAAAABA+SAn/gYAAAAAAIBRM2CJz6parDETCAAAAFwOoHNgJ7/vhhAAAADgEgCdSS8MddYhy8YQAAAAACB/gtK3ZlXdHlb1farGCgAAAADggBqgqs3pfOijql1NtLcAAAAAAAcAqLqmJ2qPCcCOrwEAAACAkwAkWrlEOzkBSVV7CwAAAAAwEMCXljDRRlVdr78ATnwuAAAAAMDwGiBxJ23nSUksPB3/YAgAAABwG4AJs3mJ2mPCQhIAAAAAwAEzgRPaq6raI71v4ZGLQQAAAMANABLHSe80vks9AwAAAACwURvYue9f1WCu2oSqMwAAAAAADTXAqmfxVgGYcMcvAAAAAMDCGiA9IIm6YtVzi8dvEgUAAADcBqBzEWfVOn76dcw8AAAAAHDz4+ETUCVqg933IQQAAAAAaG730s/ifRn8HX/5FAAAAABg+GLQqmv9qu+TQAsAAAAAsCmAVT8enT65q34jCQAAAADgQgDT7iVI/O+RbSAAAAAAQA5A5yJO1Qk9fjEIAAAAAKB/JjC9KZMdQgAAAAAAlsyMJWqP9I7i0xaAAAAAAABCAGSvAACAACAACAACgAAgAAgAAoAAIAAIAAKAACAACAACgAAgAMgZ+QXZVz48jzrtFAAAAABJRU5ErkJggg==")
local WATCH = { "onDgsRemoteImageLoad", "onDgsQRCodeLoad" }
local SHORT = {}
for _, ev in ipairs(WATCH) do SHORT[ev] = ev:gsub("^onDgs", "") end
local names = {}
local function named(e, n) if isElement(e) then names[e] = n end return e end
local function nameOf(v)
    if isElement(v) then return names[v] or tostring(dgsGetType(v) or getElementType(v)) end
    if type(v) == "table" and v.dt and v.dt.element then return names[v.dt.element] or "instance" end
    return type(v)
end
local function value(v)
    local t = type(v)
    if t == "string" then return ("%q"):format(#v > 60 and v:sub(1, 60) or v)
    elseif t == "number" then return ("%g"):format(v)
    elseif t == "boolean" then return tostring(v)
    elseif isElement(v) then return "<" .. nameOf(v) .. ">"
    elseif t == "table" then
        local ok, json = pcall(function() return Sim.toJSON(v) end)
        if ok and type(json) == "string" then return "<table " .. (#json > 120 and json:sub(1, 120) or json) .. ">" end
        return "<table>"
    elseif t == "function" then return "<function>"
    else return "<" .. t .. ">" end
end
local function signature(src, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...) parts[i] = type(v) .. ":" .. value(v) end
    return "src=" .. nameOf(src) .. " args=" .. table.concat(parts, ",")
end
local counts, sigs, order = {}, {}, {}
local function reset() counts, sigs, order = {}, {}, {} end
for _, ev in ipairs(WATCH) do
    addEventHandler(ev, root, function(...)
        counts[ev] = (counts[ev] or 0) + 1
        local sig = signature(source, ...)
        local map = sigs[ev]
        if not map then map = {}; sigs[ev] = map end
        map[sig] = (map[sig] or 0) + 1
        order[#order + 1] = SHORT[ev]
    end)
end
local function report(name)
    local parts = {}
    for _, ev in ipairs(WATCH) do
        local map = sigs[ev]
        if map then
            local list = {}
            for sig, n in pairs(map) do list[#list + 1] = { sig, n } end
            table.sort(list, function(a, b) return a[1] < b[1] end)
            for _, item in ipairs(list) do parts[#parts + 1] = SHORT[ev] .. "×" .. item[2] .. "{" .. item[1] .. "}" end
        end
    end
    note(name, table.concat(parts, "; "))
    local runs = {}
    for i = 1, #order do
        local r = runs[#runs]
        if r and r[1] == order[i] then r[2] = r[2] + 1 else runs[#runs + 1] = { order[i], 1 } end
    end
    local text = {}
    for i, r in ipairs(runs) do text[i] = r[2] > 1 and (r[1] .. "×" .. r[2]) or r[1] end
    note(name .. " order", table.concat(text, " "))
end

-- 1) Remote image: after requesting, the simulator's fetchRemote callback answers
local img = named(dgsCreateRemoteImage(), "rim")
local shown = named(dgsCreateImage(40, 40, 128, 128, img, false), "rimShown")
Sim.step(2)
local f = fileOpen(":dgs/styleManager/Default/Images/radiobutton/rbChecked.png")
local png = f and fileRead(f, fileGetSize(f))
if f then fileClose(f) end
note("png", type(png), png and #png or 0)
reset()
dgsRemoteImageRequest(img, "https://example.com/a.png")
local req = table.remove(Sim.requests)
if req then req.args[#req.args](png, { success = true, statusCode = 200 }) end
Sim.step(2)
report("remote image loaded")
reset()

-- 2) QR code: DGS3 goes through the server, DGS4 generates locally
if version == "dgs3" then
    -- The simulator does not implement image pixel decoding yet; the old version gets all zeros when reading an image's pixels, so return the original image data directly for now
    Sim.decodeImage = function(info) return info.raw end
end
local qr = named(dgsRequestQRCode("https://wiki.multitheftauto.com", 128, 128), "qr")
Sim.step(2)
if version == "dgs3" then
    local request = Sim.sent[#Sim.sent]
    Sim.trigger("DGSI_ReceiveQRCode", Sim.localPlayer, fixture, true, request[#request])
    Sim.step(2)
else
    Sim.step(3)
end
report("qrcode loaded")
note("errors", Sim.errors or 0)

--[[
================================================================================
DGS4 GIF 插件 - dgsGIF（动图解码与播放）
================================================================================

老版 plugin/gif.lua 的移植：纯 Lua GIF 解析器（GIF87a/89a + LZW + 去隔行 + DDS
纹理构建）+ 后台协程逐帧解码队列 + 播放控制 API。

相对老版的改动：
  1. 【类型标记】createElement("dgs-dxgif") + dgsSetData → class "dgsGIF"
     （extends dgsElement2D）+ instance.dt。类型名 "dgs-gif"（老版 "dgs-dxgif"）。
  2. 【数据存储】dgsSetData(gif,k,v) / dgsElementData[gif].k → gif.dt.k。
  3. 【类型判断修 bug】老版 dgsGIFGetSize/GetImageCount/GetImages 用
     `not dgsGetPluginType(gif) == "dgs-dxgif"`（Lua 里 `not` 优先级高于 `==`，
     该判断恒为 false、永不报错也永不校验）。新版统一 isGIF() 判 `~=`。
  4. 【纹理生命周期】老版 decode 后 `pcall(dgsAttachToAutoDestroy, tex, gif)` 把
     纹理挂到 element 自毁列表；新版无该机制，改为 gif:destroy() 里遍历
     dt.frames 手动 destroyElement。decodeSingleFrame 创建纹理后检查 valid，
     若已销毁立即释放，杜绝协程与销毁的竞态泄漏。
  5. 【移除死代码】老版 ensureDecodedUpTo（同步全解码，无人调用）与 profiling
     分支（恒 false）及 iprint（客户端不存在）全部删除；dgsLogLuaMemory() 新版
     无此函数，删除。
  6. 【事件】addEvent("onDgsGIFPlay/Stop", true) → 局部 addEvent(_, false)（幂等）；
     dgsTriggerEvent(ev, gif) 传实例，内部 dgsResolveMTAElement 转 element。
  7. 【drawer】dgsCustomTexture["dgs-dxgif"] → dgsRegisterCustomTexture("dgs-gif", ...)，
     drawable 经 dgsResolveDrawableInstance 解析回实例。
================================================================================
]]

local strByte = string.byte
local strSub = string.sub
local strChar = string.char
local strRev = string.reverse
local mathFloor = math.floor
local mathMax = math.max
local mathMin = math.min
local mathClamp = math.clamp
local tableConcat = table.concat
local dxCreateTexture = dxCreateTexture
local dxDrawImage = dxDrawImage
local isElement = isElement

local powTable = {1,2,4,8,16,32,64,128,256,512,1024,2048,4096,8192,16384,32768,65536,131072,262144,524288,1048576,2097152,4194304,8388608,16777216,33554432,67108864,134217728,268435456,536870912,1073741824,2147483648}
local TRANSPARENT_PIXEL = "\0\0\0\0"
local DEFAULT_PIXEL = "\0\0\0\255"

-- 事件：局部注册（addEvent 对已注册事件返回 false，重复加载不报错）
addEvent("onDgsGIFPlay", false)
addEvent("onDgsGIFStop", false)

local MAX_FRAMES_DEFAULT = math.huge

local function readLE16(s, pos)
    local a, b = strByte(s, pos, pos + 1)
    return a + (b or 0) * 256
end

local decodeStack = {}
local stackTop = 0

local yieldEnabled = true  -- 由 processDecodeQueue 按 GIF 切换

local function tryYield()
    if yieldEnabled and coroutine.running() then coroutine.yield() end
end

-- ==================== LZW 解码（纯 Lua） ====================

local function lzwDecode(minCodeSize, data, expectedSize)
    local dataLen = #data
    local dataPos = 1
    local bitBuffer = 0
    local bitCount = 0

    local dictSize = powTable[minCodeSize + 1]
    local clearCode = dictSize
    local endCode = clearCode + 1
    local nextCodeInit = endCode + 1
    local codeSizeInit = minCodeSize + 1
    local limitInit = powTable[codeSizeInit + 1]

    local dictPrefix = {}
    local dictByte = {}
    dictPrefix[dictSize-1] = nil
    dictByte[dictSize-1] = nil
    for i = 0, dictSize-1 do
        dictPrefix[i] = -1
        dictByte[i] = i
    end

    local nextCode = nextCodeInit
    local codeSize = codeSizeInit
    local limit = limitInit
    local prevCode = -1
    local out = {}
    out[8192] = nil
    local outLen = 0
    local iterCount = 0
    while true do
        local code
        do
            while bitCount < codeSize and dataPos <= dataLen do
                local b = data[dataPos] or 0
                bitBuffer = bitBuffer + b * powTable[bitCount + 1]
                dataPos = dataPos + 1
                bitCount = bitCount + 8
            end
            local mask = powTable[codeSize + 1]
            code = bitBuffer % mask
            bitBuffer = (bitBuffer - code) / mask
            bitCount = bitCount - codeSize
        end
        if code == clearCode then
            nextCode = nextCodeInit
            codeSize = codeSizeInit
            limit = limitInit
            prevCode = -1
        elseif code == endCode then
            break
        else
            local firstByte
            stackTop = 0
            local cur = code
            if cur >= nextCode then
                cur = prevCode
                stackTop = stackTop + 1
                decodeStack[stackTop] = firstByte or dictByte[cur]
            end
            while cur >= 0 do
                local b = dictByte[cur]
                stackTop = stackTop + 1
                decodeStack[stackTop] = b
                firstByte = b
                cur = dictPrefix[cur]
            end
            for i = stackTop, 1, -1 do
                outLen = outLen + 1
                out[outLen] = decodeStack[i]
            end
            if prevCode >= 0 then
                dictPrefix[nextCode] = prevCode
                dictByte[nextCode] = firstByte
                nextCode = nextCode + 1
                if nextCode >= limit and codeSize < 12 then
                    codeSize = codeSize + 1
                    limit = limit * 2
                end
            end
            prevCode = code
        end
        iterCount = iterCount + 1
        if iterCount % 4000 == 0 then
            tryYield()
        end
        if expectedSize and outLen >= expectedSize then break end
    end
    return out
end

-- ==================== 去隔行扫描 ====================

local function deinterlace(indices, w, h)
    local out = {}
    local idx = 1
    local function pass(start, step)
        for y = start, h - 1, step do
            for x = 0, w - 1 do
                out[y * w + x + 1] = indices[idx]
                idx = idx + 1
            end
        end
    end
    pass(0, 8)
    pass(4, 8)
    pass(2, 4)
    pass(1, 2)
    return out
end

-- ==================== 调色板 / 画布 / DDS ====================

local function parseColorTable(data, pos, count)
    local palette = {}
    palette[count] = nil
    for i = 0, count-1 do
        local r,g,b = strByte(data, pos, pos+2)
        palette[i] = strChar(b, g, r, 255)  -- BGRA
        pos = pos + 3
    end
    return palette, pos
end

local function backupRegion(c, left, top, iw, ih, w, h)
    local x0 = left >= 0 and left or 0
    local y0 = top >= 0 and top or 0
    local x1 = mathMin(w-1, left+iw-1)
    local y1 = mathMin(h-1, top+ih-1)
    if x0 > x1 or y0 > y1 then return nil end

    local width = x1 - x0 + 1
    local height = y1 - y0 + 1
    local totalPixels = width * height
    if totalPixels == 0 then return nil end

    local buffer = {y0,x0,width,height}
    local idx = 5

    for y = y0, y1 do
        for x = x0, x1 do
            buffer[idx] = c[y * w + x + 1]
            idx = idx + 1
        end
    end

    return buffer
end

local function restoreRegion(c, backup, w)
    if not backup then return end
    local y0, x0, width, height = backup[1], backup[2], backup[3], backup[4]
    local idx = 5
    for y = y0, y0 + height - 1 do
        for x = x0, x0 + width - 1 do
            c[y * w + x + 1] = backup[idx]
            idx = idx + 1
        end
    end
end

local function writeLE32(n)
    local a = n % 0x100
    n = (n-a)/0x100
    local b = n % 0x100
    n = (n-b)/0x100
    local c = n % 0x100
    n = (n-c)/0x100
    local d = n % 0x100
    return strChar(a,b,c,d)
end

local DDSD_CAPS = 0x1
local DDSD_HEIGHT = 0x2
local DDSD_WIDTH = 0x4
local DDSD_PITCH = 0x8
local DDSD_PIXELFORMAT = 0x1000
local DDPF_ALPHAPIXELS = 0x1
local DDPF_RGB = 0x40
local DDSCAPS_TEXTURE = 0x1000
local LE32D0 = writeLE32(0)
local LE32D32 = writeLE32(32)
local DDSHeadA = tableConcat({
    "DDS ",
    writeLE32(124),
    writeLE32(DDSD_CAPS + DDSD_HEIGHT + DDSD_WIDTH + DDSD_PIXELFORMAT + DDSD_PITCH)
})
local DDSHeadB = tableConcat({
    LE32D0,LE32D0,
    LE32D0,LE32D0,LE32D0,LE32D0,LE32D0,LE32D0,
    LE32D0,LE32D0,LE32D0,LE32D0,LE32D0,
    LE32D32,
    writeLE32(DDPF_ALPHAPIXELS + DDPF_RGB),
    LE32D0,
    LE32D32,
    writeLE32(0x00FF0000),
    writeLE32(0x0000FF00),
    writeLE32(0x000000FF),
    writeLE32(0xFF000000),
    writeLE32(DDSCAPS_TEXTURE), LE32D0, LE32D0, LE32D0, LE32D0,
})

local function buildDDS(w, h, canvas)   -- canvas 是 BGRA 字符串表
    return tableConcat({DDSHeadA, writeLE32(h), writeLE32(w), writeLE32(w * 4), DDSHeadB, tableConcat(canvas)})
end

-- ==================== GIF 解析（对外 API） ====================

function dgsGIFDecode(input, maxFrames)
    maxFrames = maxFrames or MAX_FRAMES_DEFAULT
    if type(input) ~= "string" then error(dgsGenAsrt(input, "dgsGIFDecode", 1, "string or binary string"), 2) end
    local raw
    local sR = sourceResource or resource
    local name = getResourceName(sR)
    local finalPath = input
    if not input:find(":") then
        local firstOne = input:sub(1,1)
        if firstOne == "/" then input = input:sub(2) end
        finalPath = ":"..name.."/"..input
    end
    if fileExists(finalPath) then
        local f = fileOpen(finalPath)
        local fileSize = fileGetSize(f)
        raw = fileRead(f, fileSize)
        fileClose(f)
    else
        local hdr = input:sub(1,6)
        if hdr == "GIF87a" or hdr == "GIF89a" then
            raw = input
        else
            error(dgsGenAsrt(input, "dgsGIFDecode", 1, nil, nil, nil, "input is neither an existing file nor GIF binary data"), 2)
        end
    end
    local pos = 1
    local header = raw:sub(pos, pos+5); pos = pos + 6
    if header ~= "GIF87a" and header ~= "GIF89a" then error("Unsupported GIF header") end
    local width = readLE16(raw, pos); pos = pos + 2
    local height = readLE16(raw, pos); pos = pos + 2
    local packed = strByte(raw, pos); pos = pos + 1
    local gctFlag = mathFloor(packed / 128) % 2 == 1
    local gctSize = 2 ^ ((packed % 8) + 1)
    local bgIndex = strByte(raw, pos); pos = pos + 1
    local pixelAspect = strByte(raw, pos); pos = pos + 1
    local globalPalette = nil
    if gctFlag then
        globalPalette, pos = parseColorTable(raw, pos, gctSize)
    end
    local totalPixels = width * height
    local prevCanvas = {}
    local bgPixel = globalPalette and globalPalette[bgIndex] or DEFAULT_PIXEL
    for i = 1, totalPixels do
        prevCanvas[i] = bgPixel
    end

    local framesMeta = {}
    local delays = {}
    local gce = {delay = 0, transparent = false, transIndex = 0, disposal = 0}

    local function readSubBlocks()
        local out = {}
        local outLen = 0
        while true do
            local blockSize = strByte(raw, pos); pos = pos + 1
            if blockSize == 0 then break end
            local blockEnd = pos + blockSize - 1
            for i = pos, blockEnd do
                outLen = outLen + 1
                out[outLen] = strByte(raw, i)
            end
            pos = pos + blockSize
        end
        return out
    end

    while pos <= #raw do
        local b = strByte(raw, pos); pos = pos + 1
        if not b then break end
        if b == 0x2C then
            local left = readLE16(raw, pos); pos = pos + 2
            local top = readLE16(raw, pos); pos = pos + 2
            local iw = readLE16(raw, pos); pos = pos + 2
            local ih = readLE16(raw, pos); pos = pos + 2
            local ipacked = strByte(raw, pos); pos = pos + 1
            local lctFlag = mathFloor(ipacked / 128) % 2 == 1
            local interlaced = mathFloor(ipacked / 64) % 2 == 1
            local lctSize = powTable[(ipacked % 8) + 1+1]
            local palette = globalPalette
            if lctFlag then palette, pos = parseColorTable(raw, pos, lctSize) end
            local lzwMin = strByte(raw, pos); pos = pos + 1
            local imgData = readSubBlocks()

            if #framesMeta < maxFrames then
                framesMeta[#framesMeta+1] = {
                    left = left,
                    top = top,
                    iw = iw,
                    ih = ih,
                    lctFlag = lctFlag,
                    interlaced = interlaced,
                    lctSize = lctSize,
                    palette = palette,
                    lzwMin = lzwMin,
                    imgData = imgData,
                    gce = { delay = gce.delay, transparent = gce.transparent, transIndex = gce.transIndex, disposal = gce.disposal }
                }
                delays[#delays+1] = gce.delay
            end
            gce = {delay = 0, transparent = false, transIndex = 0, disposal = 0}
        elseif b == 0x21 then
            local label = strByte(raw, pos); pos = pos + 1
            if label == 0xF9 then
                local blockSize,packed,delayL,delayH,transIndex,terminator = strByte(raw, pos, pos + 5)
                local delay = delayL+delayH*256
                pos = pos+6
                gce.delay = delay <= 1 and 1 or delay
                gce.transparent = (packed % 2) == 1
                gce.transIndex = transIndex
                gce.disposal = mathFloor(packed / 4) % 8
            else
                local _ = readSubBlocks()
            end
        else
            break
        end
    end
    return framesMeta, delays, width, height, prevCanvas, globalPalette, bgIndex
end

-- ==================== 后台解码队列（协程） ====================

local decodeQueue = {}            -- [gif] = {target = N, co = coroutine}
local decodeHandlerAttached = false
local DECODE_BUDGET_MS = 8

local function decodeSingleFrame(gif, i)
    if not gif.dt.valid then return false end
    local framesMeta = gif.dt.framesMeta or {}
    local meta = framesMeta[i]
    if not meta then return false end

    local size = gif.dt.size or {0, 0}
    local width, height = size[1] or 0, size[2] or 0
    local prevCanvas = gif.dt.prevCanvas or {}
    local globalPalette = gif.dt.globalPalette
    local bgIndex = gif.dt.bgIndex

    local prevBackup
    if meta.gce and meta.gce.disposal == 3 then
        prevBackup = backupRegion(prevCanvas, meta.left, meta.top, meta.iw, meta.ih, width, height)
    end

    local indices = lzwDecode(meta.lzwMin, meta.imgData, meta.iw * meta.ih)
    tryYield()
    if meta.interlaced then
        indices = deinterlace(indices, meta.iw, meta.ih)
        tryYield()
    end

    -- 像素写入 prevCanvas
    local idx = 1
    local top = meta.top
    local left = meta.left
    local bottom = top + meta.ih - 1
    local right = left + meta.iw - 1
    local yStart = top > 0 and top or 0
    local yEnd = bottom < height and bottom or height - 1
    local xStart = left > 0 and left or 0
    local xEnd = right < width and right or width - 1
    if yStart <= yEnd and xStart <= xEnd then
        local skipBefore = (yStart - top) * meta.iw + (xStart - left)
        idx = idx + skipBefore
        local gce = meta.gce
        local isTransparent = gce and gce.transparent
        local transparentIndex = gce and gce.transIndex or 0
        local palette = meta.palette or globalPalette
        local rowCount = 0
        if isTransparent then
            for yPos = yStart * width, yEnd * width, width do
                for outX = xStart+1, xEnd+1 do
                    local paletteIndex = indices[idx]
                    if paletteIndex == transparentIndex then
                        prevCanvas[yPos+outX] = TRANSPARENT_PIXEL
                    else
                        prevCanvas[yPos+outX] = palette[paletteIndex] or DEFAULT_PIXEL
                    end
                    idx = idx + 1
                end
                rowCount = rowCount + 1
                if rowCount % 80 == 0 then tryYield() end
            end
        else
            for yPos = yStart * width, yEnd * width, width do
                for outX = xStart+1, xEnd+1 do
                    prevCanvas[yPos+outX] = palette[indices[idx]] or DEFAULT_PIXEL
                    idx = idx + 1
                end
                rowCount = rowCount + 1
                if rowCount % 80 == 0 then tryYield() end
            end
        end
    end

    -- 构建纹理
    tryYield()
    local dds = buildDDS(width, height, prevCanvas)
    tryYield()
    local tex = dxCreateTexture(dds)
    tryYield()

    -- 竞态防御：解码期间 gif 可能已销毁，此时立即释放新纹理
    if not gif.dt.valid then
        if isElement(tex) then destroyElement(tex) end
        return false
    end

    -- 应用处置方法
    if meta.gce and meta.gce.disposal == 2 then
        if yStart <= yEnd and xStart <= xEnd then
            local bgPixel = globalPalette and globalPalette[bgIndex] or DEFAULT_PIXEL
            local xS = xStart + 1
            local xE = xEnd + 1
            local rowCount = 0
            for yPos = yStart * width, yEnd * width, width do
                for xPos = xS, xE do
                    prevCanvas[yPos+xPos] = bgPixel
                end
                rowCount = rowCount + 1
                if rowCount % 80 == 0 then tryYield() end
            end
        end
    elseif meta.gce and meta.gce.disposal == 3 then
        if prevBackup then restoreRegion(prevCanvas, prevBackup, width) end
    end
    tryYield()

    gif.dt.prevCanvas = prevCanvas
    gif.dt.frames = gif.dt.frames or {}
    gif.dt.frames[i] = tex
    gif.dt.decodedUpTo = i

    if gif.dt.decodedUpTo == #framesMeta then
        gif.dt.prevCanvas = nil
        gif.dt.globalPalette = nil
        gif.dt.bgIndex = nil
        collectgarbage()
    end
    return true
end

local function gifDecodeWorker(gif)
    if gif.dt.lazyLoad == false then
        coroutine.yield()  -- eager：立即 yield，让 schedule 不阻塞
    end
    while true do
        local entry = decodeQueue[gif]
        if not entry then return end
        local decodedUpTo = gif.dt.decodedUpTo or 0
        if decodedUpTo >= entry.target then
            decodeQueue[gif] = nil
            return
        end
        if not gif.dt.valid then
            decodeQueue[gif] = nil
            return
        end
        if not decodeSingleFrame(gif, decodedUpTo + 1) then
            decodeQueue[gif] = nil
            return
        end
        if gif.dt.lazyLoad == false then
            coroutine.yield()  -- eager：每帧完成后 yield
        end
    end
end

local function processDecodeQueue()
    local start = getTickCount()
    for gif, entry in pairs(decodeQueue) do
        if not gif.dt.valid then
            decodeQueue[gif] = nil
        else
            local co = entry.co
            local status = coroutine.status(co)
            if status == "dead" then
                decodeQueue[gif] = nil
            else
                yieldEnabled = (gif.dt.lazyLoad ~= false)
                coroutine.resume(co)
                yieldEnabled = true
                if coroutine.status(co) == "dead" then
                    decodeQueue[gif] = nil
                end
            end
        end
        if getTickCount() - start >= DECODE_BUDGET_MS then break end
    end
    local empty = true
    for _ in pairs(decodeQueue) do empty = false; break end
    if empty and decodeHandlerAttached then
        removeEventHandler("onClientRender", root, processDecodeQueue)
        decodeHandlerAttached = false
    end
end

local function scheduleEnsureDecodedUpTo(gif, target)
    if not gif.dt.valid then return end
    target = mathMin(target, #(gif.dt.framesMeta or {}))
    if target <= (gif.dt.decodedUpTo or 0) then return end
    local entry = decodeQueue[gif]
    if not entry then
        local co = coroutine.create(gifDecodeWorker)
        decodeQueue[gif] = {target = target, co = co}
        coroutine.resume(co, gif)
    else
        entry.target = mathMax(entry.target, target)
    end
    if not decodeHandlerAttached then
        addEventHandler("onClientRender", root, processDecodeQueue)
        decodeHandlerAttached = true
    end
end

-- ==================== 当前帧纹理 ====================

local function getFrameTexture(gif)
    local imageCount = gif.dt.imageCount or (#(gif.dt.framesMeta or {}))
    if imageCount == 0 then return nil end
    local idx
    if gif.dt.playing then
        idx = dgsGIFCalculateCurrentFrameID(gif)
        gif.dt.currentFrame = idx
    else
        idx = gif.dt.currentFrame or 1
    end
    idx = mathClamp(idx, 1, imageCount)
    scheduleEnsureDecodedUpTo(gif, mathMin(idx + 3, imageCount))
    local frames = gif.dt.frames or {}
    local tex = frames[idx]
    if not isElement(tex) then
        local decodedUpTo = gif.dt.decodedUpTo or 0
        if decodedUpTo > 0 then tex = frames[decodedUpTo] end
    end
    if not isElement(tex) then return nil end
    return tex
end

-- ==================== 类型判断 ====================

local function isGIF(gif)
    return type(gif) == "table" and gif.dt and dgsGetPluginType(gif) == "dgs-gif"
end

-- ==================== class dgsGIF ====================

class "dgsGIF" { extends = {dgsElement2D},
    dgsGIF = function(self, parent)
        dgsElement2D.dgsElement2D(self, "dgs-gif")
        self.dt.asPlugin = "dgs-gif"
        -- 基础字段（dgsCreateGIF 会填充具体数据）
        self.dt.frames = {}
        self.dt.framesMeta = {}
        self.dt.delays = {}
        self.dt.size = {0, 0}
        self.dt.imageCount = 0
        self.dt.decodedUpTo = 0
        self.dt.currentFrame = 1
        self.dt.playing = false
        self.dt.loop = true
        self.dt.lazyLoad = true
        self:setParent(parent)
        return self
    end,

    destroy = function(self)
        -- 停止后台解码（协程会在下次 resume 时因 valid=false 退出）
        decodeQueue[self] = nil
        -- 销毁所有已解码纹理
        local frames = self.dt.frames
        if frames then
            for _, tex in pairs(frames) do
                if isElement(tex) then destroyElement(tex) end
            end
            self.dt.frames = nil
        end
        dgsElement2D.destroy(self)
    end,

    render = function(self)
        if not self:isVisible() then return end
        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h
        if w <= 0 or h <= 0 then return end
        local tex = getFrameTexture(self)
        if not tex then return end
        local a = mathFloor(getA(self.dt.color) * self.dt.transparent)
        dxDrawImage(x, y, w, h, tex, 0, 0, 0, tocolor(255, 255, 255, a), self.dt.postGUI)
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}

-- ==================== 创建 ====================

-- @dgsLazy 首次调用 dgsCreateGIF 才加载
function dgsCreateGIF(pathOrData, lazyLoad)
    if type(pathOrData) ~= "string" then error(dgsGenAsrt(pathOrData, "dgsCreateGIF", 1, "string or binary data"), 2) end
    if lazyLoad == nil then lazyLoad = true end
    local framesMeta, delays, width, height, initialPrevCanvas, globalPalette, bgIndex = dgsGIFDecode(pathOrData)
    local gif = dgsGIF(nil)
    local placeholders = {}
    for i = 1, #framesMeta do placeholders[i] = nil end
    gif.dt.frames = placeholders
    gif.dt.framesMeta = framesMeta
    gif.dt.delays = delays
    gif.dt.size = {width, height}
    gif.dt.imageCount = #framesMeta
    gif.dt.decodedUpTo = 0
    gif.dt.prevCanvas = initialPrevCanvas or {}
    gif.dt.globalPalette = globalPalette
    gif.dt.bgIndex = bgIndex
    gif.dt.currentFrame = 1
    gif.dt.playing = false
    gif.dt.loop = true
    gif.dt.lazyLoad = lazyLoad
    return gif
end

-- ==================== 播放控制 API ====================

function dgsGIFGetSize(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetSize", 1, "plugin dgs-gif"), 2) end
    local s = gif.dt.size or {0, 0}
    return s[1], s[2]
end

function dgsGIFGetImageCount(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetImageCount", 1, "plugin dgs-gif"), 2) end
    return gif.dt.imageCount or 0
end

function dgsGIFGetImages(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetImages", 1, "plugin dgs-gif"), 2) end
    scheduleEnsureDecodedUpTo(gif, gif.dt.imageCount or #(gif.dt.framesMeta or {}))
    return gif.dt.frames or {}
end

function dgsGIFPlay(gif, speed, frame)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFPlay", 1, "plugin dgs-gif"), 2) end
    local imageCount = gif.dt.imageCount or 0
    if imageCount == 0 then return false end

    local delays = gif.dt.delays or {}
    local spd = speed or gif.dt.speed or 1
    gif.dt.speed = spd

    local cur = (type(frame) == "number" and mathClamp(frame, 1, imageCount)) or gif.dt.currentFrame or 1
    cur = mathClamp(cur, 1, imageCount)
    gif.dt.currentFrame = cur

    local sum = 0
    for i = 1, cur-1 do
        local ms = (delays[i] or 1) * 10 / spd
        if ms < 10 then ms = 10 end
        sum = sum + ms
    end
    gif.dt.startTick = getTickCount() - sum
    gif.dt.pausedElapsed = nil
    gif.dt.playing = true
    scheduleEnsureDecodedUpTo(gif, mathMin(5, imageCount))
    dgsTriggerEvent("onDgsGIFPlay", gif)
    return true
end

function dgsGIFStop(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFStop", 1, "plugin dgs-gif"), 2) end
    if gif.dt.playing then
        local startTick = gif.dt.startTick or getTickCount()
        gif.dt.pausedElapsed = getTickCount() - startTick
    end
    gif.dt.playing = false
    dgsTriggerEvent("onDgsGIFStop", gif)
    return true
end

function dgsGIFSetSpeed(gif, speed)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFSetSpeed", 1, "plugin dgs-gif"), 2) end
    gif.dt.speed = speed
    return true
end

function dgsGIFGetSpeed(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetSpeed", 1, "plugin dgs-gif"), 2) end
    return gif.dt.speed
end

function dgsGIFGetPlaying(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetPlaying", 1, "plugin dgs-gif"), 2) end
    return gif.dt.playing
end

function dgsGIFSetLooped(gif, looped)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFSetLooped", 1, "plugin dgs-gif"), 2) end
    gif.dt.loop = looped
    return true
end

function dgsGIFGetLooped(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetLooped", 1, "plugin dgs-gif"), 2) end
    return gif.dt.loop
end

function dgsGIFSetFrameID(gif, frame)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFSetFrameID", 1, "plugin dgs-gif"), 2) end
    local imageCount = gif.dt.imageCount or 0
    frame = frame - frame % 1
    frame = mathClamp(frame, 1, imageCount)
    local delays = gif.dt.delays or {}
    local sum = 0
    local spd = gif.dt.speed or 1
    for i = 1, frame-1 do
        local ms = (delays[i] * 10) / spd
        if ms < 10 then ms = 10 end
        sum = sum + ms
    end
    gif.dt.pausedElapsed = sum
    if gif.dt.playing then
        gif.dt.startTick = getTickCount() - sum
    end
    gif.dt.currentFrame = frame
    return true
end

function dgsGIFGetFrameID(gif)
    if not isGIF(gif) then error(dgsGenAsrt(gif, "dgsGIFGetFrameID", 1, "plugin dgs-gif"), 2) end
    local cur = 1
    if gif.dt.playing then
        cur = dgsGIFCalculateCurrentFrameID(gif)
        gif.dt.currentFrame = cur
    else
        cur = gif.dt.currentFrame or 1
    end
    return cur
end

function dgsGIFCalculateCurrentFrameID(gif)
    local imageCount = gif.dt.imageCount or (#(gif.dt.framesMeta or {}))
    if imageCount == 0 then return 1 end
    local delays = gif.dt.delays or {}
    local speed = gif.dt.speed or 1
    local loop = gif.dt.loop
    local msDelays = {}
    local total = 0
    for i = 1, #delays do
        local ms = (delays[i] * 10) / speed
        if ms < 10 then ms = 10 end
        msDelays[i] = ms
        total = total + ms
    end
    if total == 0 then return 1 end
    local elapsed = 0
    if gif.dt.playing then
        local startTick = gif.dt.startTick or getTickCount()
        elapsed = getTickCount() - startTick
    else
        elapsed = gif.dt.pausedElapsed or 0
    end
    if loop then
        elapsed = elapsed % total
    else
        if elapsed >= total then
            return imageCount
        end
    end
    local acc = 0
    for i = 1, #msDelays do
        acc = acc + msDelays[i]
        if elapsed < acc then
            return i
        end
    end
    return imageCount
end

-- ==================== 注册为可绘制插件 ====================

dgsRegisterCustomTexture("dgs-gif", function(posX, posY, width, height, _, _, _, _, drawable, rotation, rotationX, rotationY, color, postGUI, isInRndTgt)
    local gif = dgsResolveDrawableInstance(drawable)
    if not gif then return end
    local tex = getFrameTexture(gif)
    if not tex then return end
    dxDrawImage(posX, posY, width, height, tex, rotation, rotationX, rotationY, color, postGUI)
end)

-- 类型标记：声明本组件为插件（位于 plugin/ 目录）。
dgsRegisterType("dgs-gif", { plugin = true })

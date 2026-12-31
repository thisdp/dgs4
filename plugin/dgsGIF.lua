--[[
================================================================================
DGS4 animated images
================================================================================

  local gif = dgsCreateGIF("smile.gif")         path, or the entire file contents
  dgsImageSetImage(image, gif)                  anywhere an image fits: images, buttons, rich text...
  dgsGIFPlay(gif)

Saves CPU: spend at most BUDGET milliseconds per frame decoding in the background, playing while decoding; if not finished, it waits on the last decoded frame.
        LZW assembles pixels "segment by segment", not one by one, so Lua does not create an entry per pixel.
Saves VRAM: each frame only stores the rectangle that changed, and playback draws onto the same canvas (browsers do this too).
        After KEEP milliseconds without drawing, all textures are dropped and only the original file remains; they are decoded again when shown.

Unlike DGS3: transparent pixels reveal the previous frame (DGS3 cuts holes); frames with a 0 delay play at 100 milliseconds, like browsers;
non-looping GIFs stop after the last frame and trigger onDgsGIFStop.
]]

local byte, sub, char, rep, concat = string.byte, string.sub, string.char, string.rep, table.concat
local floor, min, max = math.floor, math.min, math.max
local getTickCount, isElement = getTickCount, isElement

local BUDGET = 4                    -- Total milliseconds spent decoding per frame across all animated images
local AHEAD = 3                     -- How many frames to decode ahead
local KEEP = 10000                  -- How long without drawing before textures are dropped
local MAX_PIXELS = 4096 * 4096      -- Anything larger is not decoded
local CLEAR = "\0\0\0\0"
local POWER = {}
for i = 0, 40 do POWER[i] = 2 ^ i end

local deadline = 0

-- ==================== Read file structure ====================

local function u16(s, pos)
    local a, b = byte(s, pos, pos + 1)
    if not b then error("file is truncated", 0) end
    return a + b * 256
end

local function skipBlocks(s, pos)
    while true do
        local size = byte(s, pos)
        if not size or size == 0 then return pos + 1 end
        pos = pos + size + 1
    end
end

-- Only remember each frame's position in the file; do not copy data
local function parse(raw)
    local head = sub(raw, 1, 6)
    if head ~= "GIF87a" and head ~= "GIF89a" then error("not a GIF file", 0) end
    local gif = { w = u16(raw, 7), h = u16(raw, 9) }
    if gif.w * gif.h == 0 or gif.w * gif.h > MAX_PIXELS then error("bad size " .. gif.w .. "x" .. gif.h, 0) end
    local flags = byte(raw, 11) or 0
    local pos = 14
    local palette
    if flags >= 128 then
        palette = { pos, 2 ^ (flags % 8 + 1) }
        pos = pos + palette[2] * 3
    end
    local delay, transparent, disposal = 10, nil, 0
    while true do
        local kind = byte(raw, pos)
        if kind == 0x21 then
            if byte(raw, pos + 1) == 0xF9 and byte(raw, pos + 6) then
                local bits = byte(raw, pos + 3)
                delay, transparent, disposal = u16(raw, pos + 4), bits % 2 == 1 and byte(raw, pos + 6) or nil, floor(bits / 4) % 8
                if delay <= 1 then delay = 10 end
            end
            pos = skipBlocks(raw, pos + 2)
        elseif kind == 0x2C and byte(raw, pos + 10) then
            local frame = { x = u16(raw, pos + 1), y = u16(raw, pos + 3), w = u16(raw, pos + 5), h = u16(raw, pos + 7),
                delay = delay, transparent = transparent, disposal = disposal, palette = palette }
            local bits = byte(raw, pos + 9)
            frame.interlaced = floor(bits / 64) % 2 == 1
            pos = pos + 10
            if bits >= 128 then
                frame.palette = { pos, 2 ^ (bits % 8 + 1) }
                pos = pos + frame.palette[2] * 3
            end
            frame.data = pos
            pos = skipBlocks(raw, pos + 1)
            frame.full = frame.x == 0 and frame.y == 0 and frame.w >= gif.w and frame.h >= gif.h
            local last = gif[#gif]
            -- Which frame is enough to start from: a full-cover frame, or one whose previous frame clears the whole image
            frame.key = (not last or frame.full and not transparent or last.full and last.disposal == 2) and #gif + 1 or last.key
            if frame.w * frame.h <= MAX_PIXELS then gif[#gif + 1] = frame end
            delay, transparent, disposal = 10, nil, 0
        else
            break                   -- End marker, or the file ends here: the frames before it still play
        end
    end
    if #gif == 0 then error("no frames", 0) end
    return gif
end

-- ==================== Decode ====================

local function pause()
    if getTickCount() >= deadline then coroutine.yield() end
end

local function readPalette(raw, at)
    local colors = {}
    if not at then return colors end
    for i = 0, at[2] - 1 do
        local r, g, b = byte(raw, at[1] + i * 3, at[1] + i * 3 + 2)
        colors[i] = b and char(b, g, r, 255) or nil
    end
    return colors
end

--[[
LZW. dict[code] is a ready-made run of pixels (4 bytes each), and first[code] is its first pixel:
decoding a code appends a whole run; the loop runs once per code, far fewer than pixels.
A new code = a run from base + one pixel from last; most codes are never used, so they are built only when needed.
]]
local function unpackPixels(raw, frame)
    local palette = readPalette(raw, frame.palette)
    if frame.transparent then palette[frame.transparent] = CLEAR end
    local least = byte(raw, frame.data) or 2
    if least < 1 or least > 11 then error("bad code size", 0) end
    local parts, at = {}, frame.data + 1
    while true do
        local size = byte(raw, at)
        if not size or size == 0 then break end
        parts[#parts + 1] = sub(raw, at + 1, at + size)
        at = at + size + 1
    end
    local data = concat(parts)

    local reset = POWER[least]
    local stop = reset + 1
    local dict, first, base, last = {}, {}, {}, {}
    for i = 0, reset - 1 do
        local pixel = palette[i] or "\0\0\0\255"
        dict[i], first[i] = pixel, pixel
    end
    local width, limit, free = least + 1, reset * 2, reset + 2
    local buffer, bits, pos = 0, 0, 1
    local out, n, done, need = {}, 0, 0, frame.w * frame.h * 4
    local previous, head            -- The previous run, and its first pixel
    while done < need do
        if bits < width then
            local a, b, c = byte(data, pos, pos + 2)
            if not a then break end
            buffer = buffer + (a + (b or 0) * 256 + (c or 0) * 65536) * POWER[bits]
            bits, pos = bits + 24, pos + 3
        end
        local code = buffer % limit
        buffer, bits = (buffer - code) / limit, bits - width
        if code == reset then
            width, limit, free, previous = least + 1, reset * 2, reset + 2, nil
        elseif code == stop or code > free then
            break
        else
            if previous and free < 4096 then
                dict[free], base[free], first[free] = nil, previous, head
                last[free] = code == free and head or first[code]
                free = free + 1
                if free == limit and width < 12 then width, limit = width + 1, limit * 2 end
            end
            local piece = dict[code]
            if not piece then
                if code >= free then break end
                piece = base[code] .. last[code]
                dict[code] = piece
            end
            n = n + 1
            out[n] = piece
            done = done + #piece
            previous, head = piece, first[code]
            if n % 1000 == 0 then pause() end
        end
    end
    if done < need then out[n + 1] = rep(CLEAR, (need - done) / 4) end
    local pixels = concat(out)
    if done > need then pixels = sub(pixels, 1, need) end
    if frame.interlaced then
        local rows, stride, from = {}, frame.w * 4, 1
        for _, pass in ipairs({ { 0, 8 }, { 4, 8 }, { 2, 4 }, { 1, 2 } }) do
            for y = pass[1], frame.h - 1, pass[2] do
                rows[y + 1] = sub(pixels, from, from + stride - 1)
                from = from + stride
            end
        end
        pixels = concat(rows)
    end
    return pixels
end

local function decodeFrame(raw, frame)
    if frame.w * frame.h == 0 then frame.texture = false return end
    local pixels = unpackPixels(raw, frame)
    pause()
    -- Create an empty texture first, then write pixels, so the size is exact; creating it directly from pixels would round up to a power of 2 and look blurry
    local texture = dxCreateTexture(frame.w, frame.h, "argb", "clamp")
    if texture then
        dxSetTexturePixels(texture, pixels .. char(frame.w % 256, floor(frame.w / 256), frame.h % 256, floor(frame.h / 256)))
    end
    frame.texture = texture
end

-- ==================== Per frame ====================

local shown = {}            -- Recently drawn animated images
local queue = {}            -- Those needing decode, served in rotation

local function step(now)
    for gif in pairs(shown) do
        if gif.dt.valid and gif.used then
            gif.used, gif.usedAt = false, now
            gif:advance(now)
        elseif not gif.dt.valid or now - gif.usedAt > KEEP and not gif.images then
            shown[gif] = nil
            gif:release()
        end
    end
    if not queue[1] then return end
    deadline = getTickCount() + BUDGET
    repeat
        local gif = table.remove(queue, 1)
        if gif.dt.valid and gif:decodeSome() then queue[#queue + 1] = gif else gif.queued = false end
    until not queue[1] or getTickCount() >= deadline
end
gBeforeRender[#gBeforeRender + 1] = function() step(getTickCount()) end

addEventHandler("onClientRestore", root, function(cleared)
    if cleared then for gif in pairs(shown) do gif.composed = nil end end       -- Canvas contents are gone; compose from scratch next frame
end)

-- ==================== Animated images ====================

class "dgsGIF" { extends = { dgsElement },
    noLifeEvents = true,       -- Not in the UI tree, and like DGS 3 it does not trigger onDgsCreate/onDgsDestroy; when DGS 3 is also running, it errors on unrecognized types
    dgsGIF = function(self, input, lazyLoad)
        local raw = input
        if sub(input, 1, 4) ~= "GIF8" then
            local path = dgsGetCallerPath(input)
            local file = fileExists(path) and fileOpen(path, true)
            if not file then error(dgsGenAsrt(sub(input, 1, 100), "dgsCreateGIF", 1, nil, nil, nil, "Can't find the file and it is not GIF data"), 3) end
            raw = fileRead(file, fileGetSize(file))
            fileClose(file)
        end
        local ok, frames = pcall(parse, raw)
        if not ok then error(dgsGenAsrt("GIF", "dgsCreateGIF", 1, nil, nil, nil, "Failed to read GIF: " .. tostring(frames)), 3) end
        dgsElement.dgsElement(self, "dgs-gif")
        local dt = self.dt
        dt.asPlugin = "dgs-gif"
        dt.size = { frames.w, frames.h }
        dt.playing, dt.loop, dt.speed, dt.lazyLoad = false, true, 1, lazyLoad ~= false
        self.raw, self.frames, self.decoded, self.current, self.time = raw, frames, 0, 1, 0
        self.starts = {}                    -- Millisecond timestamp at which each frame starts
        local at, direct = 0, true
        for i = 1, #frames do
            self.starts[i] = at
            at = at + frames[i].delay * 10
            direct = direct and frames[i].full and frames[i].key == i and frames[i].w == frames.w and frames[i].h == frames.h
        end
        self.length = at
        self.direct = direct                -- Each frame is a complete image: no canvas, just draw that frame
        if not dt.lazyLoad then self:want(#frames) end
        return self
    end,

    destroy = function(self)
        self:release()
        return dgsElement.destroy(self)
    end,

    release = function(self)
        for i = 1, #self.frames do
            local frame = self.frames[i]
            if frame.texture and isElement(frame.texture) then destroyElement(frame.texture) end
            frame.texture = nil
        end
        if isElement(self.canvas) then destroyElement(self.canvas) end
        self.canvas, self.composed, self.decoded, self.worker, self.target = nil, nil, 0, nil, nil
    end,

    -- ==================== Decode ====================

    -- Decode up to frame count
    want = function(self, count)
        count = min(count, #self.frames)
        if count <= max(self.target or 0, self.decoded) or self.failed then return end
        self.target = count
        if not self.queued then
            self.queued = true
            queue[#queue + 1] = self
        end
    end,

    decodeSome = function(self)
        if self.decoded >= (self.target or 0) then return false end
        if not self.worker then
            self.worker = coroutine.create(function()
                for i = self.decoded + 1, #self.frames do
                    decodeFrame(self.raw, self.frames[i])
                    self.decoded = i
                    if self.images then self:addImage(i) end
                    coroutine.yield()
                end
            end)
        end
        local ok, problem = coroutine.resume(self.worker)
        if not ok then
            self.failed = problem
            outputDebugString("[DGS4] GIF 第 " .. self.decoded + 1 .. " 帧解码失败：" .. tostring(problem), 2)
            return false
        end
        return self.decoded < (self.target or 0)
    end,

    -- ==================== Compose ====================

    -- Make the canvas show frame n
    compose = function(self, n)
        if self.direct or self.composed == n then return end
        local frames = self.frames
        if not isElement(self.canvas) then
            self.canvas, self.composed = dxCreateRenderTarget(frames.w, frames.h, true), nil
            if not self.canvas then return end
        end
        local from = self.composed
        local fresh = not from or from > n or from < frames[n].key or frames[from].disposal == 3
        if fresh then from = frames[n].key - 1 end
        dxSetRenderTarget(self.canvas, fresh)
        for i = from + 1, n do
            local last = i > 1 and not (fresh and i == from + 1) and frames[i - 1]
            if last and last.disposal == 2 then             -- Erase when the previous frame finishes
                dxSetBlendMode("overwrite")
                dxDrawRectangle(last.x, last.y, last.w, last.h, 0)
            end
            local frame = frames[i]
            if frame.texture and (i == n or frame.disposal ~= 3) then      -- 3: when finished, restore to the state before it played; do not draw while passing through
                dxSetBlendMode("blend")
                dxDrawImage(frame.x, frame.y, frame.w, frame.h, frame.texture)
            end
        end
        dxSetRenderTarget()
        dxSetBlendMode("blend")
        self.composed = n
    end,

    advance = function(self, now)
        local dt = self.dt
        local index = self:frameAt(self:getTime(now))
        if self.decoded == 0 then
            self:want(index + AHEAD)
            return
        end
        if index > self.decoded then
            self:want(index + AHEAD)
            index = self.decoded
            if dt.playing then self:setTime(self.starts[index + 1] - 1, now) end       -- Waiting for decode, pause time
        elseif dt.playing then
            self:want(index + AHEAD)
        end
        self.current = index
        self:compose(index)
        if dt.playing and not dt.loop and self:getTime(now) >= self.length then self:stop() end
    end,

    -- The drawing code asks each frame which texture to use now (see dgsDrawProvider in renderer.lua)
    getDrawTexture = function(self)
        self.used = true
        if not shown[self] then
            shown[self], self.usedAt = true, getTickCount()
        end
        if self.direct then
            local frame = self.frames[self.current]
            return frame.texture or nil
        end
        return self.composed and self.canvas or nil
    end,
    getImageSize = function(self) return self.frames.w, self.frames.h end,

    -- ==================== Playback ====================

    frameAt = function(self, time)
        local starts, i = self.starts, self.current
        if starts[i] > time then i = 1 end
        while starts[i + 1] and starts[i + 1] <= time do i = i + 1 end
        return i
    end,

    -- Playback position in milliseconds (at the original speed)
    getTime = function(self, now)
        local dt = self.dt
        if not dt.playing then return self.time end
        local time = ((now or getTickCount()) - self.startTick) * dt.speed
        return dt.loop and time % self.length or min(time, self.length)
    end,
    setTime = function(self, time, now)
        self.time = time
        self.startTick = (now or getTickCount()) - time / self.dt.speed
    end,

    play = function(self, speed, frame)
        local dt = self.dt
        local time = frame and self.starts[max(1, min(#self.frames, floor(frame)))] or self:getTime()
        if time >= self.length then time = 0 end            -- The last run finished; start over
        if speed and speed > 0 then dt.speed = speed end
        self:setTime(time)
        dt.playing = true
        self:want(self:frameAt(time) + AHEAD)
        dgsTriggerEvent("onDgsGIFPlay", self)
        return true
    end,
    stop = function(self)
        self.time = self:getTime()
        self.dt.playing = false
        dgsTriggerEvent("onDgsGIFStop", self)
        return true
    end,

    setSpeed = function(self, speed)
        if type(speed) ~= "number" or speed <= 0 then return false end
        local time = self:getTime()
        self.dt.speed = speed
        self:setTime(time)
        return true
    end,
    getSpeed = function(self) return self.dt.speed end,
    getPlaying = function(self) return self.dt.playing end,
    setLooped = function(self, looped)
        local time = self:getTime()
        self.dt.loop = looped and true or false
        self:setTime(time)
        return true
    end,
    getLooped = function(self) return self.dt.loop end,
    setFrameID = function(self, frame)
        self:setTime(self.starts[max(1, min(#self.frames, floor(frame)))])
        return true
    end,
    getFrameID = function(self) return self:frameAt(self:getTime()) end,
    getSize = function(self) return self.frames.w, self.frames.h end,
    getImageCount = function(self) return #self.frames end,

    -- Complete images for every frame. Decoding happens in the background and the returned table fills in over time; once called, textures stay around
    getImages = function(self)
        if not self.images then
            self.images = {}
            for i = 1, self.decoded do self:addImage(i) end
            self:want(#self.frames)
        end
        return self.images
    end,
    addImage = function(self, i)
        if self.direct then self.images[i] = self.frames[i].texture return end
        self:compose(i)
        local copy = isElement(self.canvas) and dxCreateRenderTarget(self.frames.w, self.frames.h, true)
        if not copy then return end
        dxSetRenderTarget(copy, true)
        dxSetBlendMode("overwrite")
        dxDrawImage(0, 0, self.frames.w, self.frames.h, self.canvas)
        dxSetRenderTarget()
        dxSetBlendMode("blend")
        self:addToDestructionList(copy)
        self.images[i] = copy
    end,
}

dgsRegisterCustomTexture("dgs-gif", dgsDrawProvider)
dgsRegisterProperties("dgs-gif", {
    size = { readOnly = true }, playing = { readOnly = true },
    loop = { dirty = false, onGet = function(self) return self.dt.loop end, onSet = function(self, value) self:setLooped(value) end },
    speed = { dirty = false, onGet = function(self) return self.dt.speed end, onSet = function(self, value) self:setSpeed(value) end },
    currentFrame = { dirty = false, onGet = function(self) return self:getFrameID() end, onSet = function(self, value) self:setFrameID(value) end },
    imageCount = { readOnly = true, onGet = function(self) return #self.frames end },
})

--[[
================================================================================
DGS4 动图
================================================================================

  local gif = dgsCreateGIF("smile.gif")         路径，或整个文件的内容
  dgsImageSetImage(图片, gif)                   能放图片的地方都能放：图片、按钮、富文本……
  dgsGIFPlay(gif)

省 CPU：每帧最多花 BUDGET 毫秒在后台解码，边放边解；没解完就停在最后解好的那一帧等。
        LZW 按"一段一段"拼像素，不是一个一个拼，Lua 里不用给每个像素建一项。
省显存：每一帧只存变了的那一块，放的时候画到同一张画布上（浏览器也是这样做的）。
        KEEP 毫秒没画过就把贴图全放掉，只留原文件，再露出来时重新解码。

和 DGS3 不同：透明的像素露出上一帧（DGS3 会挖成洞）；延时写 0 的按 100 毫秒放，和浏览器一样；
不循环的放完以后停下来，并触发 onDgsGIFStop。
]]

local byte, sub, char, rep, concat = string.byte, string.sub, string.char, string.rep, table.concat
local floor, min, max = math.floor, math.min, math.max
local getTickCount, isElement = getTickCount, isElement

local BUDGET = 4                    -- 所有动图加起来，每帧最多解码多少毫秒
local AHEAD = 3                     -- 提前解几帧
local KEEP = 10000                  -- 多久没画就放掉贴图
local MAX_PIXELS = 4096 * 4096      -- 再大就不解了
local CLEAR = "\0\0\0\0"
local POWER = {}
for i = 0, 40 do POWER[i] = 2 ^ i end

local deadline = 0

-- ==================== 读文件结构 ====================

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

-- 只记每一帧在文件里的位置，不复制数据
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
            -- 从哪一帧开始画就够了：盖满整张的，或者上一帧放完会整张擦掉的
            frame.key = (not last or frame.full and not transparent or last.full and last.disposal == 2) and #gif + 1 or last.key
            if frame.w * frame.h <= MAX_PIXELS then gif[#gif + 1] = frame end
            delay, transparent, disposal = 10, nil, 0
        else
            break                   -- 结束标记，或者文件断在这里：前面的照样能放
        end
    end
    if #gif == 0 then error("no frames", 0) end
    return gif
end

-- ==================== 解码 ====================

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
LZW。dict[编号] 是一段现成的像素（每个 4 字节），first[编号] 是它的第一个像素：
解出一个编号就接上一整段，循环次数是编号的个数，比像素少得多。
新编号 = base 里的一段 + last 里的一个像素，多数编号一次也用不到，所以等用到时才拼。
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
    local previous, head            -- 上一段，和它的第一个像素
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
    -- 先建空贴图再写像素，大小一点不差；直接用像素建会被放大到 2 的次方，画面发虚
    local texture = dxCreateTexture(frame.w, frame.h, "argb", "clamp")
    if texture then
        dxSetTexturePixels(texture, pixels .. char(frame.w % 256, floor(frame.w / 256), frame.h % 256, floor(frame.h / 256)))
    end
    frame.texture = texture
end

-- ==================== 每帧 ====================

local shown = {}            -- 最近画过的动图
local queue = {}            -- 要解码的，轮流来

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
    if cleared then for gif in pairs(shown) do gif.composed = nil end end       -- 画布内容没了，下一帧从头合成
end)

-- ==================== 动图 ====================

class "dgsGIF" { extends = { dgsElement },
    noLifeEvents = true,       -- 不在界面树里，和 DGS 3 一样不触发 onDgsCreate、onDgsDestroy；同时开着 DGS 3 时，它收到不认识的类型会报错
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
        self.starts = {}                    -- 每一帧从第几毫秒开始
        local at, direct = 0, true
        for i = 1, #frames do
            self.starts[i] = at
            at = at + frames[i].delay * 10
            direct = direct and frames[i].full and frames[i].key == i and frames[i].w == frames.w and frames[i].h == frames.h
        end
        self.length = at
        self.direct = direct                -- 每一帧都是完整的一张：不用画布，直接画那一帧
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

    -- ==================== 解码 ====================

    -- 解到第 count 帧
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

    -- ==================== 合成 ====================

    -- 让画布上是第 n 帧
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
            if last and last.disposal == 2 then             -- 上一帧放完要擦掉
                dxSetBlendMode("overwrite")
                dxDrawRectangle(last.x, last.y, last.w, last.h, 0)
            end
            local frame = frames[i]
            if frame.texture and (i == n or frame.disposal ~= 3) then      -- 3：放完恢复成放之前的样子，路过时就不画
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
            if dt.playing then self:setTime(self.starts[index + 1] - 1, now) end       -- 等解码，时间先停住
        elseif dt.playing then
            self:want(index + AHEAD)
        end
        self.current = index
        self:compose(index)
        if dt.playing and not dt.loop and self:getTime(now) >= self.length then self:stop() end
    end,

    -- 画图的地方每帧来问现在用哪张贴图（见 renderer.lua 的 dgsDrawProvider）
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

    -- ==================== 播放 ====================

    frameAt = function(self, time)
        local starts, i = self.starts, self.current
        if starts[i] > time then i = 1 end
        while starts[i + 1] and starts[i + 1] <= time do i = i + 1 end
        return i
    end,

    -- 放到第几毫秒了（按原来的速度算）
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
        if time >= self.length then time = 0 end            -- 上次放完了，从头来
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

    -- 每一帧完整的图。解码在后台进行，返回的表会慢慢填满；调用过以后贴图就一直留着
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

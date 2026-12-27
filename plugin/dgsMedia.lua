--[[
================================================================================
DGS4 Media Element - dgsMedia
================================================================================

Media player element using CEF browser for video/audio playback.
Supports play, pause, stop, seek, volume control, and looping.
Video is rendered to a texture for use in other DGS elements.

Inheritance chain: dgsElement -> dgsElement2D -> dgsMedia
]]

-- JavaScript command templates
local JSCommands = {
    clearElement = "clearMedia()",
    playElement = "playMedia()",
    pauseElement = "pauseMedia()",
    stopElement = "stopMedia()",
    setFullScreen = "setFullScreen(REP1)",
    setFilled = "setFilled(REP1)",
    setSize = "setSize(REP1,REP2)",
    setLooped = "setLooped(REP1)",
    setTime = "setCurrentTime(REP1)",
    setSpeed = "setSpeed(REP1)",
}

-- MTA Media type mapping
local DGSMediaType = {
    AUDIO = "audio",
    VIDEO = "video",
    IMAGE = "img",
    IMAGEDATA = "img",
}

-- @dgsLazy 首次调用 dgsMedia 才加载
class "dgsMedia" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsMedia = function(self, parent, x, y, w, h, transparent)
        dgsElement2D.dgsElement2D(self, "dgs-media")

        x = x or 0
        y = y or 0
        w = w or 640
        h = h or 360

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Media-specific properties
        self.dt.browser = nil            -- CEF browser element
        self.dt.started = false          -- browser document ready
        self.dt.sourcePath = nil         -- current media source path
        self.dt.mediaType = nil          -- "audio", "video", "image"
        self.dt.transparentBrowser = transparent or false

        -- Playback state
        self.dt.volume = 1.0
        self.dt.looped = false
        self.dt.speed = 1.0
        self.dt.duration = 0             -- media duration in seconds
        self.dt.currentPosition = 0      -- current playback position
        self.dt.isPlaying = false

        -- Display options
        self.dt.fullscreen = false
        self.dt.filled = true            -- fill container while maintaining aspect ratio

        -- Deferred command buffer (commands queued before browser is ready)
        self.dt.commandBuffer = {}

        -- Create browser
        self:createBrowser(w, h)

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        if isElement(self.dt.browser) then
            destroyElement(self.dt.browser)
        end
        self.dt.browser = nil
        self.dt.commandBuffer = nil

        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Browser Management
================================================================================
]]
    createBrowser = function(self, w, h)
        local browser = createBrowser(
            math.max(1, math.floor(w)),
            math.max(1, math.floor(h)),
            true,
            self.dt.transparentBrowser)
        if not isElement(browser) then return false end

        self.dt.browser = browser
        self.dt.started = false

        -- Browser created callback
        addEventHandler("onClientBrowserCreated", browser, function()
            local resName = getResourceName(resource) or "dgs4"
            loadBrowserURL(browser, "http://mta/" .. resName .. "/html/media.html")
        end, false)

        -- Browser ready callback
        addEventHandler("onClientBrowserDocumentReady", browser, function()
            self.dt.started = true
            -- Execute queued commands
            for _, cmd in ipairs(self.dt.commandBuffer) do
                local fn = cmd[1]
                if type(fn) == "function" then
                    fn(self, unpack(cmd, 2))
                end
            end
            self.dt.commandBuffer = {}
        end, false)

        -- Media events from CEF
        addEventHandler("onDgsMediaLoaded", browser, function(duration)
            if duration then
                self.dt.duration = tonumber(duration) or 0
            end
            self:triggerEvent("onDgsMediaLoaded", duration)
        end, false)

        addEventHandler("onDgsMediaPlay", browser, function()
            self.dt.isPlaying = true
            self:triggerEvent("onDgsMediaPlay")
        end, false)

        addEventHandler("onDgsMediaPause", browser, function()
            self.dt.isPlaying = false
            self:triggerEvent("onDgsMediaPause")
        end, false)

        addEventHandler("onDgsMediaStop", browser, function()
            self.dt.isPlaying = false
            self:triggerEvent("onDgsMediaStop")
        end, false)

        addEventHandler("onDgsMediaEnd", browser, function()
            self.dt.isPlaying = false
            self:triggerEvent("onDgsMediaEnd")
        end, false)

        addEventHandler("onDgsMediaTimeUpdate", browser, function(current)
            if current then
                self.dt.currentPosition = tonumber(current) or 0
            end
            self:triggerEvent("onDgsMediaTimeUpdate", current)
        end, false)

        return true
    end,

    getBrowser = function(self)
        return self.dt.browser
    end,

--[[
================================================================================
Load Media
================================================================================
]]
    loadMedia = function(self, path, mediaType)
        if not isElement(self.dt.browser) then return false end
        if type(path) ~= "string" then return false end

        mediaType = (mediaType or "video"):upper()
        if not DGSMediaType[mediaType] then
            return false
        end

        self.dt.sourcePath = path
        self.dt.mediaType = mediaType

        -- Defer if browser not ready
        if not self.dt.started then
            table.insert(self.dt.commandBuffer, {self.loadMedia, path, mediaType})
            return true
        end

        -- Clear current media
        self:clearMedia()

        local w, h = self:getSize()
        local filled = self.dt.filled
        local jsStr = ""

        if mediaType == "IMAGE" or mediaType == "IMAGEDATA" then
            -- Resolve path
            local resolvedPath = path
            if not resolvedPath:find(":") then
                if resolvedPath:sub(1, 1) == "/" then
                    resolvedPath = resolvedPath:sub(2)
                end
                local resName = getResourceName(resource) or "dgs4"
                resolvedPath = ":" .. resName .. "/" .. resolvedPath
            end

            if mediaType == "IMAGE" and not fileExists(resolvedPath) then
                return false
            end

            local srcStr
            if mediaType == "IMAGEDATA" then
                srcStr = self:getDataUrl(path)
            else
                srcStr = "http://mta/" .. resolvedPath:sub(2)
            end

            jsStr = string.format([[
                var element = document.createElement("img");
                element.id = "element";
                element.src = "%s";
                element.width = %d;
                element.height = %d;
                document.body.appendChild(element);
                createListener(element);
                mta.triggerEvent("onDgsMediaLoaded")
            ]], srcStr, math.floor(w), math.floor(h))
        else
            -- Audio or Video
            local resolvedPath = path
            if not resolvedPath:find(":") then
                if resolvedPath:sub(1, 1) == "/" then
                    resolvedPath = resolvedPath:sub(2)
                end
                local resName = getResourceName(resource) or "dgs4"
                resolvedPath = ":" .. resName .. "/" .. resolvedPath
            end

            if not fileExists(resolvedPath) then
                return false
            end

            jsStr = string.format([[
                var element = document.createElement("%s");
                element.id = "element";
                element.width = %d;
                element.height = %d;
                createListener(element);
                document.body.appendChild(element);
                var source = document.createElement("source");
                source.src = "http://mta/%s";
                element.appendChild(source);
                mta.triggerEvent("onDgsMediaLoaded")
            ]], DGSMediaType[mediaType], math.floor(w), math.floor(h), resolvedPath:sub(2))
        end

        local result = executeBrowserJavascript(self.dt.browser, jsStr)

        -- Apply current settings
        self:setFullScreen(self.dt.fullscreen)
        self:setFilled(self.dt.filled)
        self:setLooped(self.dt.looped)

        return result
    end,

    getMediaPath = function(self)
        return self.dt.sourcePath
    end,

    clearMedia = function(self)
        if not isElement(self.dt.browser) then return false end

        if not self.dt.started then
            table.insert(self.dt.commandBuffer, {self.clearMedia})
            return true
        end

        self.dt.sourcePath = nil
        self.dt.duration = 0
        self.dt.currentPosition = 0
        return executeBrowserJavascript(self.dt.browser, JSCommands.clearElement)
    end,

--[[
================================================================================
Playback Controls
================================================================================
]]
    play = function(self)
        if not isElement(self.dt.browser) then return false end
        if not self.dt.started then
            table.insert(self.dt.commandBuffer, {self.play})
            return true
        end
        self.dt.isPlaying = true
        return executeBrowserJavascript(self.dt.browser, JSCommands.playElement)
    end,

    pause = function(self)
        if not isElement(self.dt.browser) then return false end
        if not self.dt.started then
            table.insert(self.dt.commandBuffer, {self.pause})
            return true
        end
        self.dt.isPlaying = false
        return executeBrowserJavascript(self.dt.browser, JSCommands.pauseElement)
    end,

    stop = function(self)
        if not isElement(self.dt.browser) then return false end
        if not self.dt.started then
            table.insert(self.dt.commandBuffer, {self.stop})
            return true
        end
        self.dt.isPlaying = false
        self.dt.currentPosition = 0
        return executeBrowserJavascript(self.dt.browser, JSCommands.stopElement)
    end,

    isPlaying = function(self)
        return self.dt.isPlaying
    end,

--[[
================================================================================
Volume
================================================================================
]]
    setVolume = function(self, volume)
        self.dt.volume = math.clamp(volume or 1.0, 0, 1)
        if isElement(self.dt.browser) and self.dt.started then
            executeBrowserJavascript(self.dt.browser,
                "setVolume(" .. self.dt.volume .. ")")
        end
        return true
    end,

    getVolume = function(self)
        return self.dt.volume
    end,

--[[
================================================================================
Loop
================================================================================
]]
    setLooped = function(self, looped)
        self.dt.looped = looped and true or false
        if isElement(self.dt.browser) and self.dt.started then
            local js = JSCommands.setLooped:gsub("REP1", tostring(self.dt.looped))
            executeBrowserJavascript(self.dt.browser, js)
        end
        return true
    end,

    getLooped = function(self)
        return self.dt.looped
    end,

--[[
================================================================================
Duration and Position
================================================================================
]]
    getDuration = function(self)
        return self.dt.duration
    end,

    getPosition = function(self)
        return self.dt.currentPosition
    end,

    setPosition = function(self, position)
        if type(position) ~= "number" or position < 0 then return false end
        if not isElement(self.dt.browser) then return false end

        if not self.dt.started then
            table.insert(self.dt.commandBuffer, {self.setPosition, position})
            return true
        end

        local js = JSCommands.setTime:gsub("REP1", tostring(position))
        return executeBrowserJavascript(self.dt.browser, js)
    end,

--[[
================================================================================
Speed
================================================================================
]]
    setSpeed = function(self, speed)
        self.dt.speed = math.max(0.1, speed or 1.0)
        if isElement(self.dt.browser) and self.dt.started then
            local js = JSCommands.setSpeed:gsub("REP1", tostring(self.dt.speed))
            executeBrowserJavascript(self.dt.browser, js)
        end
        return true
    end,

    getSpeed = function(self)
        return self.dt.speed
    end,

--[[
================================================================================
Display Options
================================================================================
]]
    setFullScreen = function(self, state)
        self.dt.fullscreen = state and true or false
        if isElement(self.dt.browser) and self.dt.started then
            local js = JSCommands.setFullScreen:gsub("REP1", tostring(self.dt.fullscreen))
            executeBrowserJavascript(self.dt.browser, js)
        end
        return true
    end,

    getFullScreen = function(self)
        return self.dt.fullscreen
    end,

    setFilled = function(self, state)
        self.dt.filled = state and true or false
        if isElement(self.dt.browser) and self.dt.started then
            local js = JSCommands.setFilled:gsub("REP1", tostring(self.dt.filled))
            executeBrowserJavascript(self.dt.browser, js)
        end
        return true
    end,

    getFilled = function(self)
        return self.dt.filled
    end,

--[[
================================================================================
Helper: Convert pixel data to data URL
================================================================================
]]
    getDataUrl = function(self, pixelData)
        -- Convert pixel data to a data URL for browser display
        -- Expects pixel data in a format that can be base64 encoded
        local format = "png"
        if type(pixelData) == "string" then
            -- Try to get format
            local fmt = dgsGetPixelsFormat and dgsGetPixelsFormat(pixelData)
            if fmt then format = fmt end
        end
        if dgsToDataUrl then
            return dgsToDataUrl(pixelData, format)
        end
        return "data:image/" .. format .. ";base64," .. (pixelData or "")
    end,

--[[
================================================================================
Update
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        local cache = self.dt.cache
        local w = math.floor(cache.size.w)
        local h = math.floor(cache.size.h)

        -- Resize browser if element size changed
        if w > 0 and h > 0 and isElement(self.dt.browser) then
            local bw, bh = self:getBrowserSize()
            if w ~= bw or h ~= bh then
                resizeBrowser(self.dt.browser, w, h)
                if self.dt.started then
                    local js = JSCommands.setSize
                        :gsub("REP1", tostring(w))
                        :gsub("REP2", tostring(h))
                    executeBrowserJavascript(self.dt.browser, js)
                end
            end
        end
    end,

    getBrowserSize = function(self)
        if not isElement(self.dt.browser) then return 0, 0 end
        -- Estimate: browser size matches element size
        local cache = self.dt.cache
        return math.floor(cache.size.w or 0), math.floor(cache.size.h or 0)
    end,

--[[
================================================================================
Render
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        if not (x and y and w and h) then return end

        local browser = self.dt.browser
        if not isElement(browser) then return end

        -- Compute tint color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- Render browser content as image
        dxDrawImage(x, y, w, h,
            browser, 0, 0, 0, color, self.dt.postGUI)

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-media", { plugin = true })

--[[
================================================================================
DGS4 web browser
================================================================================

  local browser = dgsBrowser(parent, x, y, width, height, isLocalPage, transparentBackground)
  browser:navigate("http://mta/local/index.html")       recorded before it is created; opens as soon as it is created

The element itself is MTA's browser (webbrowser), so functions like loadBrowserURL and executeBrowserJavascript, and
events like onClientBrowserCreated and onClientBrowserDocumentReady, can be used directly on it.
When the player turned off "allow remote pages", createBrowser returns false for remote pages, and this errors; use pcall or create a local page first.

The page size follows the element (updated only after the size stops changing, to avoid relayout every frame of an animation); if a resolution is set it is fixed and scaled when drawn.
When invisible the page pauses drawing to save CPU; sounds in the page are unaffected. Set pauseWhenHidden = false to not pause.
]]

local max, floor = math.max, math.floor
local isElement, getTickCount = isElement, getTickCount
local SETTLE = 120          -- How many milliseconds the size must stay unchanged before changing the page size
local WHEEL = 40            -- One wheel step

class "dgsBrowser" { extends = { dgsElement2D },
    dgsBrowser = function(self, parent, x, y, w, h, isLocal, isTransparent, resX, resY)
        w, h = w or 800, h or 600
        local browser = createBrowser(resX or max(1, floor(w)), resY or max(1, floor(h)), isLocal and true or false, isTransparent and true or false)
        if not isElement(browser) then
            error(dgsGenAsrt(browser, "dgsCreateBrowser", nil, nil, nil, nil, "Failed to create browser (createBrowser returned false)"), 3)
        end
        dgsElement2D.dgsElement2D(self, "dgs-browser", browser)
        local dt = self.dt
        dt.isLocal, dt.isTransparent = isLocal and true or false, isTransparent and true or false
        dt.resolution = resX and resY and { resX, resY } or false
        dt.color, dt.pauseWhenHidden = 0xFFFFFFFF, true
        self.pageW, self.pageH = 0, 0
        addEventHandler("onClientBrowserCreated", browser, function() if dt.valid then self:onCreated() end end, false)
        self:setPosition(x or 0, y or 0)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    onCreated = function(self)
        self.created, self.paused = true, false
        self.pageW, self.pageH = 0, 0                   -- Changing size before creation may not take effect; do it again
        if self.dt.cache.exactW then self:fitPage() end
        self:updatePaused()
        if self.page then
            local page = self.page
            self.page = nil
            loadBrowserURL(self.dt.element, unpack(page, 1, 3))
        end
    end,

    destroy = function(self)
        if isBrowserFocused(self.dt.element) then focusBrowser() end
        return dgsElement2D.destroy(self)
    end,

    -- ==================== Size ====================

    getResolution = function(self)
        local resolution, cache = self.dt.resolution, self.dt.cache
        if resolution then return resolution[1], resolution[2] end
        return max(1, floor(cache.exactW or 1)), max(1, floor(cache.exactH or 1))
    end,
    setResolution = function(self, w, h)
        self.dt.resolution = w and { w, h or w } or false
        self:fitPage()
        return true
    end,

    fitPage = function(self)
        local w, h = self:getResolution()
        self.resizeAt = nil
        if w == self.pageW and h == self.pageH then return end
        self.pageW, self.pageH = w, h
        resizeBrowser(self.dt.element, w, h)
    end,

    update = function(self)
        dgsElement2D.update(self)
        local w, h = self:getResolution()
        if self.pageW == 0 then
            self:fitPage()
        elseif w ~= self.pageW or h ~= self.pageH then
            if w ~= self.nextW or h ~= self.nextH then
                self.nextW, self.nextH, self.resizeAt = w, h, getTickCount() + SETTLE
                dgsRequestFrame(self)
            end
        else
            self.resizeAt = nil
        end
        self:updatePaused()
    end,

    onFrame = function(self, now)
        if not self.resizeAt then return end
        if now >= self.resizeAt then self:fitPage() else dgsRequestFrame(self) end
    end,

    updatePaused = function(self)
        local visible = self.dt.cache.visible
        if not visible and self.created and isBrowserFocused(self.dt.element) then focusBrowser() end
        local pause = self.dt.pauseWhenHidden and not visible or false
        if not self.created or pause == self.paused then return end
        self.paused = pause
        setBrowserRenderingPaused(self.dt.element, pause)
    end,

    -- ==================== Mouse and keyboard ====================

    onMouseMove = function(self, x, y)
        local cache = self.dt.cache
        local w, h = self:getResolution()
        injectBrowserMouseMove(self.dt.element, floor((x - cache.position.x) / max(1, cache.size.w) * w), floor((y - cache.position.y) / max(1, cache.size.h) * h))
    end,
    onMouseLeave = function(self)
        if not self.holding then injectBrowserMouseMove(self.dt.element, -1, -1) end
    end,
    onDrag = function(self, x, y)           -- Keep selecting text even when dragged outside while held
        if gElementState.hovered ~= self then self:onMouseMove(x, y) end
    end,
    onMouseDown = function(self, button, x, y)
        self.holding = button
        focusBrowser(self.dt.element)
        self:onMouseMove(x, y)
        injectBrowserMouseDown(self.dt.element, button)
    end,
    onMouseUp = function(self, button)
        injectBrowserMouseUp(self.dt.element, button)
        if self.holding == button then self.holding = nil end
        if gElementState.hovered ~= self then self:onMouseLeave() end
    end,

    -- After clicking the page the wheel belongs to the page; if never clicked, outer scroll panes scroll too
    onScroll = function(self, down)
        injectBrowserMouseWheel(self.dt.element, down and -WHEEL or WHEEL, 0)
        return gElementState.focused == self
    end,
    onFocusChange = function(self, focused)
        if focused then
            focusBrowser(self.dt.element)
        elseif isBrowserFocused(self.dt.element) then
            focusBrowser()
        end
    end,

    -- ==================== Page ====================

    navigate = function(self, url, postData, urlEncoded)
        if type(url) ~= "string" then return false end
        if urlEncoded == nil then urlEncoded = true end
        if not self.created then
            self.page = { url, postData or "", urlEncoded }
            return true
        end
        return loadBrowserURL(self.dt.element, url, postData or "", urlEncoded)
    end,
    getURL = function(self) return self.page and self.page[1] or getBrowserURL(self.dt.element) end,
    getTitle = function(self) return getBrowserTitle(self.dt.element) end,
    isLoading = function(self) return isBrowserLoading(self.dt.element) end,
    canGoBack = function(self) return canBrowserNavigateBack(self.dt.element) end,
    canGoForward = function(self) return canBrowserNavigateForward(self.dt.element) end,
    goBack = function(self) return navigateBrowserBack(self.dt.element) end,
    goForward = function(self) return navigateBrowserForward(self.dt.element) end,
    reload = function(self, ignoreCache) return reloadBrowserPage(self.dt.element, ignoreCache and true or false) end,
    executeJS = function(self, code) return executeBrowserJavascript(self.dt.element, code) end,        -- Only local pages are allowed
    getVolume = function(self) return getBrowserVolume(self.dt.element) end,
    setVolume = function(self, volume) return setBrowserVolume(self.dt.element, volume) end,

    render = function(self)
        local dt, cache = self.dt, self.dt.cache
        dxDrawImage(cache.position.x, cache.position.y, cache.size.w, cache.size.h, dt.element, 0, 0, 0, applyColorAlpha(dt.color, cache.alpha), dt.postGUI)
    end,
}

dgsRegisterProperties("dgs-browser", {
    color = { plain = "paint" },
    isLocal = { readOnly = true },
    isTransparent = { readOnly = true },
    pauseWhenHidden = { plain = "none", changed = function(self) self:updatePaused() end },
    resolution = { dirty = false, onGet = function(self) return { self:getResolution() } end,
        onSet = function(self, w, h)
            if type(w) == "table" then w, h = w[1], w[2] end
            self:setResolution(w, h)
        end },
    browserSize = { readOnly = true, onGet = function(self) return { self:getResolution() } end },
    url = { dirty = false, onGet = function(self) return self:getURL() end, onSet = function(self, url) self:navigate(url) end },
    volume = { dirty = false, onGet = function(self) return self:getVolume() end, onSet = function(self, volume) self:setVolume(volume) end },
})

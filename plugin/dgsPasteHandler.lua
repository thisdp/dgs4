--[[
================================================================================
DGS4 Paste Handler Element - dgsPasteHandler
================================================================================

Global clipboard paste handler using a CEF browser element to capture
paste events (Ctrl+V). Dispatches pasted content to focused input elements.
Supports both text and image paste.

This is a singleton manager element -- typically only one instance exists.

Inheritance chain: dgsElement -> dgsElement2D -> dgsPasteHandler
]]

-- @dgsLazy 首次调用 dgsPasteHandler 才加载
class "dgsPasteHandler" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsPasteHandler = function(self)
        dgsElement2D.dgsElement2D(self, "dgs-pastehandler")

        -- PasteHandler-specific properties
        self.dt.browser = nil           -- CEF browser for paste capture
        self.dt.isEnabled = false
        self.dt.isReady = false
        self.dt.focusedElement = nil    -- currently focused input element
        self.dt.filterCallbacks = {}    -- registered filter functions

        -- Clipboard content cache
        self.dt.lastPasteText = ""
        self.dt.lastPasteType = ""      -- "text" or "image"

        -- Disable rendering for this invisible element
        self.dt.visible = false

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        -- Disable paste handler first (destroys browser)
        self:setEnabled(false)

        self.dt.filterCallbacks = nil
        self.dt.focusedElement = nil

        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Enable/Disable
================================================================================
]]
    setEnabled = function(self, state)
        if state and not self.dt.isEnabled then
            -- Create browser for paste capture
            local browser = createBrowser(1, 1, true, true)
            if not isElement(browser) then return false end

            self.dt.browser = browser
            self.dt.isEnabled = true
            self.dt.isReady = false

            -- Browser created callback
            addEventHandler("onClientBrowserCreated", browser, function()
                loadBrowserURL(browser, "http://mta/local/pasteHandler/pasteHandler.html")
            end, false)

            -- Browser ready callback
            addEventHandler("onClientBrowserDocumentReady", browser, function()
                self.dt.isReady = true
            end, false)

            -- Paste event handler from CEF
            addEventHandler("DGSI_Paste", browser, function(data, theType)
                if theType == "file" then
                    local result = decodeString("base64", split(data, ",")[2] or "")
                    self.dt.lastPasteText = result
                    self.dt.lastPasteType = "image"
                    self:triggerEvent("onDgsPaste", result, "image")
                elseif theType == "string" then
                    self.dt.lastPasteText = data
                    self.dt.lastPasteType = "text"
                    self:triggerEvent("onDgsPaste", data, "text")
                end

                -- Dispatch to focused element
                self:dispatchToFocusedElement(data, theType)
            end)

            -- Register key event for Ctrl+V detection
            self:registerPasteKeyHandler()

            return true

        elseif not state and self.dt.isEnabled then
            -- Destroy browser
            if isElement(self.dt.browser) then
                destroyElement(self.dt.browser)
            end
            self.dt.browser = nil
            self.dt.isEnabled = false
            self.dt.isReady = false

            -- Unregister key handler
            self:unregisterPasteKeyHandler()

            return true
        end

        return false
    end,

    isEnabled = function(self)
        return self.dt.isEnabled
    end,

    isReady = function(self)
        return self.dt.isReady
    end,

--[[
================================================================================
Focus Management
================================================================================
]]
    setFocused = function(self, state)
        if not self.dt.isEnabled then return false end
        if state then
            if isElement(self.dt.browser) then
                return focusBrowser(self.dt.browser)
            end
        else
            if isElement(self.dt.browser) and isBrowserFocused(self.dt.browser) then
                return focusBrowser()
            end
        end
        return false
    end,

    isFocused = function(self)
        return isElement(self.dt.browser) and isBrowserFocused(self.dt.browser)
    end,

--[[
================================================================================
Focused Element Dispatch
================================================================================
]]
    setFocusedElement = function(self, element)
        self.dt.focusedElement = element
    end,

    getFocusedElement = function(self)
        return self.dt.focusedElement
    end,

    -- Internal: dispatch paste content to focused input element
    dispatchToFocusedElement = function(self, data, dataType)
        local focused = self.dt.focusedElement
        if not focused or not focused:isValid() then return end

        -- Run filter callbacks
        for _, callback in ipairs(self.dt.filterCallbacks) do
            if type(callback) == "function" then
                local filteredData = callback(data, dataType)
                if filteredData == false then
                    return  -- filter rejected the paste
                elseif filteredData ~= nil then
                    data = filteredData
                end
            end
        end

        -- Dispatch based on element type
        if dataType == "text" or dataType == "string" then
            -- Text paste: insert into edit/memo elements
            if focused.insertText then
                focused:insertText(data)
            elseif focused.setText then
                focused:setText(data)
            end
        end
    end,

--[[
================================================================================
Filter Callbacks
================================================================================
]]
    addFilter = function(self, callback)
        if type(callback) ~= "function" then return false end
        table.insert(self.dt.filterCallbacks, callback)
        return #self.dt.filterCallbacks
    end,

    removeFilter = function(self, index)
        if not self.dt.filterCallbacks[index] then return false end
        table.remove(self.dt.filterCallbacks, index)
        return true
    end,

    clearFilters = function(self)
        self.dt.filterCallbacks = {}
        return true
    end,

--[[
================================================================================
Clipboard Content Access
================================================================================
]]
    getLastPasteText = function(self)
        return self.dt.lastPasteText
    end,

    getLastPasteType = function(self)
        return self.dt.lastPasteType
    end,

--[[
================================================================================
Key Event Handlers
================================================================================
]]
    registerPasteKeyHandler = function(self)
        -- Register global key handler for Ctrl+V
        -- The actual paste detection is handled by the CEF browser;
        -- this handler provides the focus switch to the browser.
        addEventHandler("onClientKey", root, function(button, press)
            if not press then return end
            if not self.dt.isEnabled then return end
            if not self.dt.isReady then return end

            -- Detect Ctrl+V
            if button == "v" and (getKeyState("lctrl") or getKeyState("rctrl")) then
                -- Focus the paste handler browser to capture the paste
                self:setFocused(true)
            end
        end)
    end,

    unregisterPasteKeyHandler = function(self)
        -- Handler is on root element; can't easily remove specific handler
        -- The handler checks self.dt.isEnabled, so it's effectively disabled
    end,

--[[
================================================================================
Update (no-op for manager type)
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)
        -- PasteHandler is a manager, no visual update needed
    end,

--[[
================================================================================
Render (no-op for manager type)
================================================================================
]]
    render = function(self)
        -- PasteHandler is a manager type, no rendering
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-pastehandler", { plugin = true })

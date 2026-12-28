--[[
================================================================================
DGS4 image paste
================================================================================

MTA itself can only paste text; images and files need an invisible browser to receive them.

Simplest use: let an input field accept image files
  dgsSetProperty(memo, "acceptFiles", true)
  addEventHandler("onDgsPaste", memo, function(data, kind, mime) … end)
      kind   "file": data is the file contents, mime is a type such as "image/png" or "image/gif"
             "tooLarge": the file is over 16 MB and was not read
  Text is pasted into the input field as usual and does not trigger this event.

DGS3 usage: control when to receive yourself; the event fires on DGS's root element and text is also delivered
  dgsPasteHandlerSetEnabled(true)
  dgsPasteHandlerSetFocused(true)
  addEventHandler("onDgsPaste", root, function(data, kind, mime) … end)

To catch Ctrl+V the browser must have the keyboard first. MTA gives keys to the browser before firing onClientKey, so waiting for V is too late:
hand the keyboard to the browser when Ctrl goes down and give it back on release. While a local page has the keyboard, input fields and scripts still receive key events.
]]

local handler               -- Only one for the whole game
local receiver              -- Input fields currently editing and willing to accept files
local manual = false        -- Script called dgsPasteHandlerSetFocused(true)

class "dgsPasteHandler" { extends = { dgsElement },
    dgsPasteHandler = function(self, browser)
        dgsElement.dgsElement(self, "dgs-pastehandler", browser)
        self.dt.asPlugin = "dgs-pastehandler"
        addEventHandler("onClientBrowserCreated", browser, function()
            loadBrowserURL(browser, "http://mta/local/pasteHandler/pasteHandler.html")
        end, false)
        addEventHandler("onClientBrowserDocumentReady", browser, function() self.dt.isReady = true end, false)
        addEventHandler("DGSI_Paste", browser, function(data, kind, mime)
            if kind == "file" then data = decodeString("base64", data:match(",(.*)$") or "") end
            if not data then return end
            if manual then
                dgsTriggerEvent("onDgsPaste", resourceRoot, data, kind, mime)
            elseif receiver and receiver.dt.valid and kind ~= "string" then
                dgsTriggerEvent("onDgsPaste", receiver, data, kind, mime)
            end
        end, false)
        return self
    end,
}

local function browser() return handler and handler.dt.valid and handler.dt.element end

local function give()
    if browser() then focusBrowser(browser()) end
end
local function takeBack()
    if browser() and not manual and isBrowserFocused(browser()) then focusBrowser() end
end

local function onKey(button, press)
    if button ~= "lctrl" and button ~= "rctrl" then return end
    if press then give() else takeBack() end
end

-- Called when an input field gains or loses focus
function dgsUsePasteHandler(element, focused)
    if focused then
        dgsPasteHandlerSetEnabled(true)
        if not receiver then addEventHandler("onClientKey", root, onKey) end
        receiver = element
        if getKeyState("lctrl") or getKeyState("rctrl") then give() end
    elseif receiver == element then
        receiver = nil
        removeEventHandler("onClientKey", root, onKey)
        takeBack()
    end
end

-- ==================== DGS3 functions ====================

function dgsPasteHandlerSetEnabled(state)
    if state and not browser() then
        local created = createBrowser(1, 1, true, true)
        if not created then return false end        -- The player turned off browser functionality
        handler = dgsPasteHandler(created)
    elseif not state and browser() then
        manual = false
        takeBack()
        handler:destroy()
        handler = nil
    end
    return true
end
function dgsPasteHandlerIsEnabled() return browser() and true or false end

function dgsPasteHandlerSetFocused(state)
    if not browser() then return false end
    if state then
        manual = true
        return focusBrowser(browser())
    end
    if not manual then return false end
    manual = false
    takeBack()
    return true
end
function dgsPasteHandlerIsFocused() return browser() and isBrowserFocused(browser()) or false end

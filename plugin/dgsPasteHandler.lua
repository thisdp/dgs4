--[[
================================================================================
DGS4 粘贴图片
================================================================================

MTA 自己只能粘贴文字，图片和文件要靠一个看不见的浏览器来接。

最简单的用法：让输入框收图片
  dgsSetProperty(memo, "acceptFiles", true)
  addEventHandler("onDgsPaste", memo, function(data, kind, mime) … end)
      kind   "file"：data 是文件内容，mime 是 "image/png"、"image/gif" 这样的类型
             "tooLarge"：文件超过 16 MB，没有读
  文字照常粘贴进输入框，不会触发这个事件。

DGS3 的用法：自己管什么时候接收，事件在 DGS 的根元素上触发，文字也会给
  dgsPasteHandlerSetEnabled(true)
  dgsPasteHandlerSetFocused(true)
  addEventHandler("onDgsPaste", root, function(data, kind, mime) … end)

要接到 Ctrl+V，浏览器得先拿到键盘。MTA 先把按键给浏览器，再触发 onClientKey，所以等到按下 V 就晚了：
按下 Ctrl 时把键盘交给浏览器，松开时还回来。本地网页拿着键盘时，输入框和脚本照样收得到按键。
]]

local handler               -- 整个游戏只要一个
local receiver              -- 正在输入、愿意收文件的输入框
local manual = false        -- 脚本调用过 dgsPasteHandlerSetFocused(true)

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

-- 输入框得到或失去焦点时调用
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

-- ==================== DGS3 的函数 ====================

function dgsPasteHandlerSetEnabled(state)
    if state and not browser() then
        local created = createBrowser(1, 1, true, true)
        if not created then return false end        -- 玩家关掉了浏览器功能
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

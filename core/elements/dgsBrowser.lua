--[[
================================================================================
DGS4 浏览器元素 - dgsBrowser
================================================================================

内置网页浏览器，使用 MTA CEF Browser 渲染网页内容。

继承链：dgsElement -> dgsElement2D -> dgsBrowser
类型名: "dgs-browser"

功能：
  - URL 导航: navigate(url)
  - 前进/后退: goBack() / goForward()
  - 刷新: refresh()
  - 加载状态检测: isLoading()
  - 网页渲染到纹理，通过 dxDrawImage 显示
  - 鼠标事件转发到 CEF browser
  - 键盘事件自动处理（focusBrowser 后 CEF 接管）
  - JavaScript 执行: executeJS(jsCode)
  - browser 大小自动匹配元素大小
  - 触发 onDgsBrowserNavigate 事件
]]

-- Localize MTA functions
local createBrowser = createBrowser
local loadBrowserURL = loadBrowserURL
local focusBrowser = focusBrowser
local resizeBrowser = resizeBrowser
local injectBrowserMouseMove = injectBrowserMouseMove
local injectBrowserMouseDown = injectBrowserMouseDown
local injectBrowserMouseUp = injectBrowserMouseUp
local injectBrowserMouseWheel = injectBrowserMouseWheel
local navigateBrowserBack = navigateBrowserBack
local navigateBrowserForward = navigateBrowserForward
local reloadBrowserPage = reloadBrowserPage
local executeBrowserJavascript = executeBrowserJavascript
local isBrowserLoading = isBrowserLoading
local getBrowserTitle = getBrowserTitle
local getBrowserURL = getBrowserURL
local getBrowserProperty = getBrowserProperty
local setBrowserProperty = setBrowserProperty
local isElement = isElement
local destroyElement = destroyElement

-- Localize dx functions
local dxDrawImage = dxDrawImage
local dxDrawRectangle = dxDrawRectangle

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsBrowser" { extends = {dgsElement2D},
--[[
================================================================================
构造函数
================================================================================
]]
    dgsBrowser = function(self, parent, x, y, w, h, isLocal, isTransparent)
        dgsElement2D.dgsElement2D(self, "dgs-browser")

        x = x or 0
        y = y or 0
        w = w or 800
        h = h or 600
        isLocal = isLocal or false
        isTransparent = isTransparent or false

        -- 浏览器配置
        self.dt.isLocal = isLocal
        self.dt.isTransparent = isTransparent
        self.dt.browserSize = {w = w, h = h}  -- CEF 内部渲染分辨率

        -- 导航状态
        self.dt.currentURL = ""
        self.dt.currentTitle = ""
        self.dt.loading = false
        self.dt.canGoBack = false
        self.dt.canGoForward = false
        self.dt.navigateHistory = {}    -- {url1, url2, ...}
        self.dt.navigateIndex = 0

        -- 鼠标状态
        self.dt._mouseX = 0
        self.dt._mouseY = 0

        -- 设置位置和大小
        self:setPosition(x, y)
        self:setSize(w, h)

        -- 创建 CEF Browser
        -- createBrowser 参数: width, height, isLocal, isTransparent
        local browser = createBrowser(w, h, isLocal, isTransparent)
        if not isElement(browser) then
            outputDebugString("[DGS4] dgsBrowser: createBrowser failed! CEF may not be initialized.", 2)
            self.dt.browser = nil
            return self
        end
        self.dt.browser = browser

        -- 初始化浏览器分辨率为元素大小
        resizeBrowser(browser, w, h)
        self.dt.browserSize.w = w
        self.dt.browserSize.h = h

        -- 注册 CEF 浏览器事件监听
        addEventHandler("onClientBrowserNavigate", browser,
            function(url, isMain)
                if self:isValid() then
                    self:_onBrowserNavigate(url, isMain)
                end
            end, false)

        addEventHandler("onClientBrowserDocumentReady", browser,
            function(url)
                if self:isValid() then
                    self.dt.loading = false
                    self.dt.currentURL = url
                    self:_updateNavState()
                    self:triggerEvent("onDgsBrowserDocumentReady", url)
                end
            end, false)

        addEventHandler("onClientBrowserLoadingStart", browser,
            function(url, isMain)
                if self:isValid() then
                    self.dt.loading = true
                    self:triggerEvent("onDgsBrowserLoadingStart", url)
                end
            end, false)

        addEventHandler("onClientBrowserCreated", browser,
            function()
                if self:isValid() then
                    self:triggerEvent("onDgsBrowserCreated")
                end
            end, false)

        -- 注册 DGS 鼠标事件转发
        self:addEventListener("onDgsMouseMove", function(mx, my)
            if not self:isValid() then return end
            self:_forwardMouseMove(mx, my)
        end)

        self:addEventListener("onDgsMouseClick", function(button, state, mx, my)
            if not self:isValid() then return end
            self:_forwardMouseClick(button, state)
        end)

        self:addEventListener("onDgsMouseWheel", function(delta)
            if not self:isValid() then return end
            self:_forwardMouseWheel(delta)
        end)

        self:addEventListener("onDgsFocus", function()
            if not self:isValid() then return end
            if isElement(self.dt.browser) then
                focusBrowser(self.dt.browser)
            end
        end)

        self:addEventListener("onDgsBlur", function()
            if not self:isValid() then return end
            focusBrowser(nil)
        end)

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
URL 导航
================================================================================
]]
    navigate = function(self, url)
        if not self:isValid() then return false end
        if not isElement(self.dt.browser) then return false end
        if type(url) ~= "string" then return false end

        -- 记录导航历史
        self.dt.navigateIndex = self.dt.navigateIndex + 1
        -- 清除当前位置之后的历史
        for i = self.dt.navigateIndex, #self.dt.navigateHistory do
            self.dt.navigateHistory[i] = nil
        end
        self.dt.navigateHistory[self.dt.navigateIndex] = url
        self.dt.currentURL = url
        self.dt.loading = true

        loadBrowserURL(self.dt.browser, url)
        self:_updateNavState()
        self:triggerEvent("onDgsBrowserNavigate", url)
        return true
    end,

    getURL = function(self)
        if not self:isValid() then return nil end
        if isElement(self.dt.browser) then
            return getBrowserURL(self.dt.browser) or self.dt.currentURL
        end
        return self.dt.currentURL
    end,

    getTitle = function(self)
        if not self:isValid() then return nil end
        if isElement(self.dt.browser) then
            return getBrowserTitle(self.dt.browser) or self.dt.currentTitle
        end
        return self.dt.currentTitle
    end,

--[[
================================================================================
导航控制：前进/后退/刷新
================================================================================
]]
    goBack = function(self)
        if not self:isValid() then return false end
        if not isElement(self.dt.browser) then return false end
        if not self.dt.canGoBack then return false end

        navigateBrowserBack(self.dt.browser)
        self.dt.navigateIndex = math.max(1, self.dt.navigateIndex - 1)
        self:_updateNavState()
        return true
    end,

    goForward = function(self)
        if not self:isValid() then return false end
        if not isElement(self.dt.browser) then return false end
        if not self.dt.canGoForward then return false end

        navigateBrowserForward(self.dt.browser)
        self.dt.navigateIndex = math.min(#self.dt.navigateHistory, self.dt.navigateIndex + 1)
        self:_updateNavState()
        return true
    end,

    refresh = function(self, ignoreCache)
        if not self:isValid() then return false end
        if not isElement(self.dt.browser) then return false end

        reloadBrowserPage(self.dt.browser, ignoreCache and true or false)
        return true
    end,

    canGoBack = function(self)
        return self.dt.canGoBack
    end,

    canGoForward = function(self)
        return self.dt.canGoForward
    end,

--[[
================================================================================
加载状态
================================================================================
]]
    isLoading = function(self)
        if not isElement(self.dt.browser) then return false end
        return isBrowserLoading(self.dt.browser)
    end,

--[[
================================================================================
JavaScript 执行
================================================================================
]]
    executeJS = function(self, jsCode)
        if not self:isValid() then return false end
        if not isElement(self.dt.browser) then return false end
        if type(jsCode) ~= "string" then return false end

        return executeBrowserJavascript(self.dt.browser, jsCode)
    end,

--[[
================================================================================
浏览器属性
================================================================================
]]
    setBrowserProperty = function(self, key, value)
        if not isElement(self.dt.browser) then return false end
        return setBrowserProperty(self.dt.browser, key, value)
    end,

    getBrowserProperty = function(self, key)
        if not isElement(self.dt.browser) then return nil end
        return getBrowserProperty(self.dt.browser, key)
    end,

--[[
================================================================================
内部方法：更新导航状态
================================================================================
]]
    _updateNavState = function(self)
        local idx = self.dt.navigateIndex
        local total = #self.dt.navigateHistory
        self.dt.canGoBack = idx > 1
        self.dt.canGoForward = idx < total
    end,

--[[
================================================================================
内部方法：浏览器导航事件处理
================================================================================
]]
    _onBrowserNavigate = function(self, url, isMain)
        if not isMain then return end
        -- 如果 URL 与当前记录不同，则添加
        if url ~= self.dt.currentURL then
            self.dt.currentURL = url
            self.dt.navigateIndex = self.dt.navigateIndex + 1
            for i = self.dt.navigateIndex, #self.dt.navigateHistory do
                self.dt.navigateHistory[i] = nil
            end
            self.dt.navigateHistory[self.dt.navigateIndex] = url
            self:_updateNavState()
        end
        self:triggerEvent("onDgsBrowserNavigate", url)
    end,

--[[
================================================================================
内部方法：鼠标事件转发
================================================================================
]]
    _forwardMouseMove = function(self, mouseX, mouseY)
        if not isElement(self.dt.browser) then return end

        self.dt._mouseX = mouseX
        self.dt._mouseY = mouseY

        local c = self.dt.cache
        if not c or not c.position or not c.size then return end

        -- 将屏幕坐标转换为浏览器内部坐标
        local localX = mouseX - c.position.x
        local localY = mouseY - c.position.y

        -- 缩放到浏览器内部分辨率
        local browserW = self.dt.browserSize.w
        local browserH = self.dt.browserSize.h
        local elementW = c.size.w
        local elementH = c.size.h

        if elementW > 0 and elementH > 0 then
            local browserX = (localX / elementW) * browserW
            local browserY = (localY / elementH) * browserH
            injectBrowserMouseMove(self.dt.browser, browserX, browserY)
        end
    end,

    _forwardMouseClick = function(self, button, state)
        if not isElement(self.dt.browser) then return end

        -- 点击时强制获取焦点
        focusBrowser(self.dt.browser)

        -- 转换按钮名称为 MTA 按钮代码
        local btn
        if button == "left" then
            btn = "left"
        elseif button == "right" then
            btn = "right"
        elseif button == "middle" then
            btn = "middle"
        else
            return
        end

        if state == "down" then
            injectBrowserMouseDown(self.dt.browser, btn)
        else
            injectBrowserMouseUp(self.dt.browser, btn)
        end
    end,

    _forwardMouseWheel = function(self, delta)
        if not isElement(self.dt.browser) then return end

        -- delta: 正数向上滚动，负数向下滚动
        -- MTA 的 injectBrowserMouseWheel 使用像素值
        local scrollAmount = (delta or 0) * 40
        injectBrowserMouseWheel(self.dt.browser, scrollAmount, 0)
    end,

--[[
================================================================================
命中测试：返回 true 以接收鼠标事件（browser 需要捕获鼠标）
================================================================================
]]
    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end

        local c = self.dt.cache
        if not c or not c.position or not c.size then return false end

        if mouseX >= c.position.x and mouseX <= c.position.x + c.size.w
           and mouseY >= c.position.y and mouseY <= c.position.y + c.size.h then
            return true
        end

        return false
    end,

--[[
================================================================================
更新：同步浏览器位置和大小
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        if not isElement(self.dt.browser) then return end

        local c = self.dt.cache
        local elementW = c.size.w
        local elementH = c.size.h

        -- 如果元素大小变化，调整浏览器内部分辨率
        -- 保持浏览器分辨率和元素大小的比例
        local browserW = self.dt.browserSize.w
        local browserH = self.dt.browserSize.h

        -- 检查缓存中的前一次大小
        local prevSize = self.dt._prevCacheSize
        if prevSize then
            if math.abs(prevSize.w - elementW) > 0.5 or math.abs(prevSize.h - elementH) > 0.5 then
                -- 元素大小变了，更新浏览器分辨率
                resizeBrowser(self.dt.browser, elementW, elementH)
                self.dt.browserSize.w = elementW
                self.dt.browserSize.h = elementH
            end
        else
            -- 第一次更新
            resizeBrowser(self.dt.browser, elementW, elementH)
            self.dt.browserSize.w = elementW
            self.dt.browserSize.h = elementH
        end
        self.dt._prevCacheSize = {w = elementW, h = elementH}
    end,

--[[
================================================================================
渲染：将浏览器纹理绘制到屏幕
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h

        if not (x and y and w and h) then return end
        if not isElement(self.dt.browser) then
            -- 浏览器创建失败或无 browser，绘制占位矩形
            local r = getR(self.dt.color)
            local g = getG(self.dt.color)
            local b = getB(self.dt.color)
            local a = math.floor(getA(self.dt.color) * self.dt.transparent)
            dxDrawRectangle(x, y, w, h, tocolor(r, g, b, a), self.dt.postGUI)
            gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
            return
        end

        -- 计算着色颜色
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- 将 CEF browser 作为纹理绘制
        -- browser 元素本身可以作为 dxDrawImage 的纹理参数（类似旧 DGS 的做法）
        dxDrawImage(x, y, w, h, self.dt.browser, 0, 0, 0, color, self.dt.postGUI)

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
销毁
================================================================================
]]
    destroy = function(self)
        -- 清除焦点
        focusBrowser(nil)

        -- 销毁 CEF Browser
        if isElement(self.dt.browser) then
            destroyElement(self.dt.browser)
        end
        self.dt.browser = nil

        -- 清理数据
        self.dt.navigateHistory = nil
        self.dt._prevCacheSize = nil

        dgsElement2D.destroy(self)
    end,
}

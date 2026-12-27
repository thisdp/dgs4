--[[
================================================================================
DGS4 Edit 元素 - dgsEdit
================================================================================

单行文本输入框。支持:
  - 文本输入和光标定位 (blink caret)
  - 文本选择 (鼠标拖拽)
  - 密码模式 (masked)
  - 只读模式 (readOnly)
  - 占位符文本 (placeHolder)
  - 对齐和内边距
  - 撤销/重做 (简化版)
  - 键盘快捷键 (Ctrl+A/C/V/X/Z/Y)
  - 打字音效

继承链: dgsElement -> dgsElement2D -> dgsEdit

事件:
  - onDgsTextChange (text)    : 文本内容改变时触发
  - onDgsEditAccepted (text)  : 按下回车时触发

键盘输入: 通过 main.lua 的 onClientKey/onClientChar 分发给焦点元素
  - onKeyDown(button)   : 按键事件
  - onCharacter(char)   : 字符输入事件
  - onFocus() / onBlur(): 焦点事件
]]

-- 本地引用 MTA 函数（性能优化）
local dxDrawText = dxDrawText
local dxDrawRectangle = dxDrawRectangle
local dxGetTextWidth = dxGetTextWidth
local dxGetFontHeight = dxGetFontHeight
local getTickCount = getTickCount
local tocolor = tocolor
local getClipboard = getClipboard
local setClipboard = setClipboard
local getKeyState = getKeyState
local playSound = playSound
local math_min = math.min
local math_max = math.max
local utf8Len = utf8 and utf8.len or function(s) return #s end
local utf8Sub = utf8 and utf8.sub or string.sub

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsEdit" { extends = {dgsElement2D},

--[[
================================================================================
构造函数
================================================================================
]]
    dgsEdit = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-edit")

        -- 默认尺寸
        x = x or 0; y = y or 0; w = w or 150; h = h or 30

        -- ---- 文本状态 ----
        self.dt.text = ""               -- 实际文本内容
        self.dt.caretPosition = 0       -- 光标位置 (0 = 文本开头, n = 第n个字符后)
        self.dt.selectFrom = nil        -- 选择起始位置 (nil = 无选择)

        -- ---- 外观 ----
        self.dt.font = "default"
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.textScaleX = 1.0
        self.dt.textScaleY = 1.0
        self.dt.bgColor = tocolor(40, 40, 40, 255)
        self.dt.bgColorBlur = tocolor(60, 60, 60, 255)
        self.dt.bgImage = nil           -- 获得焦点时的背景图
        self.dt.bgImageBlur = nil       -- 失去焦点时的背景图
        self.dt.shadow = nil            -- 阴影 {offsetX, offsetY, color, isOutline, font}

        -- ---- 占位符 ----
        self.dt.placeHolder = ""
        self.dt.placeHolderColor = tocolor(150, 150, 150, 255)
        self.dt.placeHolderVisibleWhenFocus = false

        -- ---- 密码模式 ----
        self.dt.masked = false
        self.dt.maskText = "*"

        -- ---- 行为 ----
        self.dt.readOnly = false
        self.dt.maxLength = 32767
        self.dt.textFilter = nil        -- function(char, text, position) -> bool

        -- ---- 光标渲染 ----
        self.dt.caretShow = true        -- 光标是否可见 (blink 控制)
        self.dt.caretLastBlink = 0      -- 上次 blink 切换时间
        self.dt.caretStyle = 0          -- 0=竖线, 1=下划线
        self.dt.caretColor = tocolor(255, 255, 255, 255)
        self.dt.caretThick = 2          -- 光标粗细 (像素)
        self.dt.caretHeight = 0.8       -- 光标高度 (相对于行高, 0-1)
        self.dt.caretOffset = 0         -- 光标垂直偏移 (相对于行高, -1 到 1)

        -- ---- 选择渲染 ----
        self.dt.selectColor = tocolor(51, 153, 255, 128)
        self.dt.selectColorBlur = tocolor(128, 128, 128, 128)

        -- ---- 对齐 ----
        self.dt.hAlign = "left"         -- "left", "center", "right"
        self.dt.vAlign = "center"       -- "top", "center", "bottom"

        -- ---- 内边距 ----
        self.dt.paddingLeft = 5
        self.dt.paddingTop = 2
        self.dt.paddingRight = 5
        self.dt.paddingBottom = 2

        -- ---- 撤销/重做 ----
        self.dt.undoHistory = {}
        self.dt.redoHistory = {}
        self.dt.undoEnabled = true
        self.dt.maxUndo = 50

        -- ---- 水平滚动 ----
        self.dt.scrollX = 0
        self.dt.scrollPosX = 0          -- 渲染用的插值滚动位置

        -- ---- 音效 ----
        self.dt.typingSound = nil       -- 音效资源路径 (字符串)

        -- ---- RTL ----
        self.dt.rtlAutoDetect = false

        -- ---- 自动完成 (TODO) ----
        self.dt.autoComplete = nil
        self.dt.autoCompleteList = nil

        -- 标记为可获取焦点
        self.dt.focusable = true

        -- 设置位置和大小
        self:setPosition(x, y)
        self:setSize(w, h)

        -- 绑定事件处理器
        self:_bindEvents()

        -- 设置父元素
        self:setParent(parent)

        return self
    end,

--[[
================================================================================
事件绑定 (内部方法)
================================================================================
]]
    _bindEvents = function(self)
        -- 键盘事件 (由 main.lua 分发给焦点元素)
        self:addEventListener("onDgsKeyDown", function(button)
            self:_handleKeyDown(button)
        end)
        self:addEventListener("onDgsCharacter", function(character)
            self:_handleCharacter(character)
        end)

        -- 焦点事件
        self:addEventListener("onDgsFocus", function()
            self:_handleFocus()
        end)
        self:addEventListener("onDgsBlur", function()
            self:_handleBlur()
        end)

        -- 鼠标事件
        self:addEventListener("onDgsMouseDown", function(button)
            self:_handleMouseDown(button)
        end)
        self:addEventListener("onDgsMouseUp", function(button)
            self:_handleMouseUp(button)
        end)
    end,

--[[
================================================================================
焦点事件处理 (内部)
================================================================================
]]
    _handleFocus = function(self)
        self.dt.isFocused = true
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _handleBlur = function(self)
        self.dt.isFocused = false
        self.dt.caretShow = false
        self.dt.selectFrom = nil
        self:markDirty()
    end,

--[[
================================================================================
鼠标事件处理 (内部)
================================================================================
]]
    _handleMouseDown = function(self, button)
        if button ~= "left" then return end
        if not self.dt.isFocused then return end

        -- 获取本地鼠标坐标
        local mx = gInputState.mousePos.x - self.dt.cache.position.x
        local my = gInputState.mousePos.y - self.dt.cache.position.y

        -- 计算内部文本区域
        local innerX = self.dt.paddingLeft
        local innerW = self.dt.cache.size.w - self.dt.paddingLeft - self.dt.paddingRight
        if innerW <= 0 then return end

        -- 获取显示文本
        local displayText = self:_getDisplayText()
        if #displayText == 0 then
            -- 没有文本，光标放开头
            self.dt.caretPosition = 0
            self.dt.selectFrom = nil
            self.dt.scrollX = 0
            self.dt.scrollPosX = 0
            self.dt.caretShow = true
            self.dt.caretLastBlink = getTickCount()
            self:markDirty()
            return
        end

        -- 通过鼠标X坐标找到对应的字符位置
        local charPos = self:_getCharIndexAtX(mx - innerX + self.dt.scrollX, displayText)
        self.dt.caretPosition = math_min(math_max(charPos, 0), #displayText)
        self.dt.selectFrom = nil  -- 单击开始新选择的前置重置
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _handleMouseUp = function(self, button)
        -- 鼠标释放，保持当前选择状态
    end,

--[[
================================================================================
键盘事件处理 (内部)
================================================================================
]]
    _handleKeyDown = function(self, button)
        if not self.dt.isFocused then return end

        local ctrl = getKeyState("lctrl") or getKeyState("rctrl")
        local shift = getKeyState("lshift") or getKeyState("rshift")

        if button == "arrow_l" then
            self:_navigateCaret(ctrl and "word_left" or "left", shift)
        elseif button == "arrow_r" then
            self:_navigateCaret(ctrl and "word_right" or "right", shift)
        elseif button == "home" then
            self:_navigateCaret("home", shift)
        elseif button == "end" then
            self:_navigateCaret("end", shift)
        elseif button == "backspace" then
            if self.dt.readOnly then return end
            self:_deleteAtCaret("back")
        elseif button == "delete" then
            if self.dt.readOnly then return end
            self:_deleteAtCaret("forward")
        elseif button == "enter" or button == "return" then
            self:triggerEvent("onDgsEditAccepted", self.dt.text)
        elseif ctrl and button == "a" then
            self:_selectAll()
        elseif ctrl and button == "c" then
            self:_copySelection()
        elseif ctrl and button == "v" then
            if self.dt.readOnly then return end
            self:_pasteFromClipboard()
        elseif ctrl and button == "x" then
            if self.dt.readOnly then return end
            self:_cutSelection()
        elseif ctrl and button == "z" then
            if self.dt.readOnly then return end
            self:_undo()
        elseif ctrl and button == "y" then
            if self.dt.readOnly then return end
            self:_redo()
        end
    end,

    _handleCharacter = function(self, character)
        if not self.dt.isFocused then return end
        if self.dt.readOnly then return end

        -- 过滤控制字符
        local byte = string.byte(character)
        if byte and byte < 32 and byte ~= 9 then  -- 允许 tab (9)
            return
        end

        -- 文本过滤器
        if self.dt.textFilter and type(self.dt.textFilter) == "function" then
            if not self.dt.textFilter(character, self.dt.text, self.dt.caretPosition) then
                return
            end
        end

        -- 检查最大长度
        if utf8Len(self.dt.text) >= self.dt.maxLength then
            return
        end

        -- 如果有选择，先删除选择内容
        if self.dt.selectFrom and self.dt.selectFrom ~= self.dt.caretPosition then
            self:_deleteSelection()
        end

        -- 插入字符
        self:_pushUndo()
        local caret = self.dt.caretPosition
        self.dt.text = utf8Sub(self.dt.text, 1, caret) .. character .. utf8Sub(self.dt.text, caret + 1, -1)
        self.dt.caretPosition = caret + utf8Len(character)
        self.dt.selectFrom = nil
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self.dt.redoHistory = {}

        -- 播放打字音效
        if self.dt.typingSound then
            playSound(self.dt.typingSound)
        end

        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

--[[
================================================================================
光标导航 (内部)
================================================================================
]]
    _navigateCaret = function(self, direction, extendSelection)
        local text = self:_getDisplayText()
        local len = #text

        if not extendSelection and self.dt.selectFrom then
            self.dt.selectFrom = nil
        end

        local newPos = self.dt.caretPosition

        if direction == "left" then
            newPos = math_max(0, newPos - 1)
        elseif direction == "right" then
            newPos = math_min(len, newPos + 1)
        elseif direction == "word_left" then
            newPos = self:_findPrevWord(text, newPos)
        elseif direction == "word_right" then
            newPos = self:_findNextWord(text, newPos)
        elseif direction == "home" then
            newPos = 0
        elseif direction == "end" then
            newPos = len
        end

        if extendSelection then
            if not self.dt.selectFrom then
                self.dt.selectFrom = self.dt.caretPosition
            end
        end

        self.dt.caretPosition = newPos
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _findPrevWord = function(self, text, pos)
        -- 向前跳过空格
        local i = pos
        while i > 0 and text:sub(i, i) == " " do
            i = i - 1
        end
        -- 继续向前到单词边界
        while i > 0 and text:sub(i, i) ~= " " do
            i = i - 1
        end
        return math_max(0, i)
    end,

    _findNextWord = function(self, text, pos)
        local len = #text
        -- 向后跳过非空格
        local i = pos + 1
        while i <= len and text:sub(i, i) ~= " " do
            i = i + 1
        end
        -- 再跳过空格到下一个单词开头
        while i <= len and text:sub(i, i) == " " do
            i = i + 1
        end
        return math_min(len, i - 1)
    end,

--[[
================================================================================
文本删除 (内部)
================================================================================
]]
    _deleteAtCaret = function(self, direction)
        -- 如果有活动选择，删除选择内容
        if self.dt.selectFrom and self.dt.selectFrom ~= self.dt.caretPosition then
            self:_deleteSelection()
            return
        end

        local text = self:_getDisplayText()
        if direction == "back" then
            if self.dt.caretPosition > 0 then
                self:_pushUndo()
                self.dt.text = utf8Sub(text, 1, self.dt.caretPosition - 1) .. utf8Sub(text, self.dt.caretPosition + 1, -1)
                self.dt.caretPosition = self.dt.caretPosition - 1
                self.dt.redoHistory = {}
                self.dt.caretShow = true
                self.dt.caretLastBlink = getTickCount()
                self:triggerEvent("onDgsTextChange", self.dt.text)
                self:markDirty()
            end
        elseif direction == "forward" then
            if self.dt.caretPosition < #text then
                self:_pushUndo()
                self.dt.text = utf8Sub(text, 1, self.dt.caretPosition) .. utf8Sub(text, self.dt.caretPosition + 2, -1)
                self.dt.redoHistory = {}
                self.dt.caretShow = true
                self.dt.caretLastBlink = getTickCount()
                self:triggerEvent("onDgsTextChange", self.dt.text)
                self:markDirty()
            end
        end
    end,

    _deleteSelection = function(self)
        local text = self:_getDisplayText()
        local selStart, selEnd = self:_getOrderedSelection()
        if selStart == selEnd then return end

        self:_pushUndo()
        self.dt.text = utf8Sub(text, 1, selStart) .. utf8Sub(text, selEnd + 1, -1)
        self.dt.caretPosition = selStart
        self.dt.selectFrom = nil
        self.dt.redoHistory = {}
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

--[[
================================================================================
撤销/重做 (内部)
================================================================================
]]
    _pushUndo = function(self)
        if not self.dt.undoEnabled then return end
        table.insert(self.dt.undoHistory, {
            text = self.dt.text,
            caret = self.dt.caretPosition,
        })
        -- 限制撤销历史大小
        while #self.dt.undoHistory > self.dt.maxUndo do
            table.remove(self.dt.undoHistory, 1)
        end
    end,

    _undo = function(self)
        if #self.dt.undoHistory == 0 then return end
        -- 保存当前状态到重做栈
        table.insert(self.dt.redoHistory, {
            text = self.dt.text,
            caret = self.dt.caretPosition,
        })
        local state = table.remove(self.dt.undoHistory)
        self.dt.text = state.text
        self.dt.caretPosition = state.caret
        self.dt.selectFrom = nil
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

    _redo = function(self)
        if #self.dt.redoHistory == 0 then return end
        -- 保存当前状态到撤销栈
        table.insert(self.dt.undoHistory, {
            text = self.dt.text,
            caret = self.dt.caretPosition,
        })
        local state = table.remove(self.dt.redoHistory)
        self.dt.text = state.text
        self.dt.caretPosition = state.caret
        self.dt.selectFrom = nil
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

--[[
================================================================================
剪贴板操作 (内部)
================================================================================
]]
    _copySelection = function(self)
        local text = self:_getSelectedText()
        if text and #text > 0 then
            setClipboard(text)
        end
    end,

    _cutSelection = function(self)
        local text = self:_getSelectedText()
        if text and #text > 0 then
            setClipboard(text)
            self:_deleteSelection()
        end
    end,

    _pasteFromClipboard = function(self)
        local clipText = getClipboard()
        if not clipText or type(clipText) ~= "string" or #clipText == 0 then
            return
        end

        -- 对粘贴的文本应用 maxLength 检查
        local currentLen = utf8Len(self:_getDisplayText())
        local pasteLen = utf8Len(clipText)
        if currentLen + pasteLen > self.dt.maxLength then
            clipText = utf8Sub(clipText, 1, self.dt.maxLength - currentLen)
            if #clipText == 0 then return end
        end

        -- 如果有选择，先删除
        if self.dt.selectFrom and self.dt.selectFrom ~= self.dt.caretPosition then
            self:_deleteSelection()
        end

        self:_pushUndo()
        local caret = self.dt.caretPosition
        local text = self:_getDisplayText()
        self.dt.text = utf8Sub(text, 1, caret) .. clipText .. utf8Sub(text, caret + 1, -1)
        self.dt.caretPosition = caret + #clipText
        self.dt.selectFrom = nil
        self.dt.redoHistory = {}
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

    _selectAll = function(self)
        local text = self:_getDisplayText()
        self.dt.selectFrom = 0
        self.dt.caretPosition = #text
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

--[[
================================================================================
选择辅助 (内部)
================================================================================
]]
    _getOrderedSelection = function(self)
        local a = self.dt.selectFrom or self.dt.caretPosition
        local b = self.dt.caretPosition
        if a > b then a, b = b, a end
        return a, b
    end,

    _getSelectedText = function(self)
        if not self.dt.selectFrom then return "" end
        local selStart, selEnd = self:_getOrderedSelection()
        if selStart == selEnd then return "" end
        return utf8Sub(self:_getDisplayText(), selStart + 1, selEnd)
    end,

--[[
================================================================================
获取显示文本 (考虑掩码/占位符)
================================================================================
]]
    _getDisplayText = function(self)
        if #self.dt.text > 0 then
            if self.dt.masked then
                return string.rep(self.dt.maskText, #self.dt.text)
            end
            return self.dt.text
        end

        -- 文本为空时考虑占位符
        if #self.dt.placeHolder > 0 then
            if self.dt.isFocused then
                if self.dt.placeHolderVisibleWhenFocus then
                    return self.dt.placeHolder
                end
            else
                return self.dt.placeHolder
            end
        end

        return ""
    end,

--[[
================================================================================
通过像素X坐标查找字符位置 (内部)
================================================================================
]]
    _getCharIndexAtX = function(self, localX, text)
        if not text or #text == 0 then return 0 end

        -- 处理RTL
        if self.dt.rtlAutoDetect and self:_isRTL(text) then
            localX = dxGetTextWidth(text, self.dt.textScaleX, self.dt.font) - localX
        end

        -- 二分查找字符边界
        local lo, hi = 0, #text
        while lo < hi do
            local mid = math.floor((lo + hi + 1) / 2)
            local w = dxGetTextWidth(utf8Sub(text, 1, mid), self.dt.textScaleX, self.dt.font)
            if w <= localX then
                lo = mid
            else
                hi = mid - 1
            end
        end

        -- 精确判断是在字符左侧还是右侧
        if lo < #text then
            local wUpToChar = dxGetTextWidth(utf8Sub(text, 1, lo), self.dt.textScaleX, self.dt.font)
            local charW = dxGetTextWidth(utf8Sub(text, lo + 1, lo + 1), self.dt.textScaleX, self.dt.font)
            if localX - wUpToChar > charW / 2 then
                lo = lo + 1
            end
        end

        return lo
    end,

--[[
================================================================================
获取指定字符位置的像素X坐标 (内部)
================================================================================
]]
    _getCaretX = function(self, text, charPos)
        if charPos <= 0 then return 0 end
        if charPos > #text then charPos = #text end
        return dxGetTextWidth(utf8Sub(text, 1, charPos), self.dt.textScaleX, self.dt.font)
    end,

--[[
================================================================================
RTL 检测 (内部)
================================================================================
]]
    _isRTL = function(self, text)
        if not text or #text == 0 then return false end
        local firstChar = utf8Sub(text, 1, 1)
        local byte = string.byte(firstChar)
        -- 检测阿拉伯语/希伯来语 Unicode 范围
        if byte and (
            (byte >= 0x0590 and byte <= 0x08FF) or
            (byte >= 0xFB1D and byte <= 0xFDFF) or
            (byte >= 0xFE70 and byte <= 0xFEFF)
        ) then
            return true
        end
        return false
    end,

--[[
================================================================================
更新逻辑
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        -- 更新光标闪烁 (500ms 周期)
        if self.dt.isFocused then
            local elapsed = getTickCount() - self.dt.caretLastBlink
            if elapsed >= 500 then
                self.dt.caretShow = not self.dt.caretShow
                self.dt.caretLastBlink = getTickCount()
            end
        end

        -- 更新滚动插值
        if self.dt.scrollPosX ~= self.dt.scrollX then
            self.dt.scrollPosX = self.dt.scrollPosX + (self.dt.scrollX - self.dt.scrollPosX) * 0.3
            if math.abs(self.dt.scrollPosX - self.dt.scrollX) < 0.5 then
                self.dt.scrollPosX = self.dt.scrollX
            end
        end
    end,

--[[
================================================================================
渲染逻辑
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        if not (x and y and w and h and w > 0 and h > 0) then return end

        -- 1. 绘制背景
        local bgColor = self.dt.isFocused and self.dt.bgColor or self.dt.bgColorBlur
        dxDrawRectangle(x, y, w, h, bgColor, self.dt.postGUI)

        -- 背景图
        local bgImage = self.dt.isFocused and self.dt.bgImage or self.dt.bgImageBlur
        if bgImage then
            dxDrawImage(x, y, w, h, bgImage, 0, 0, 0, tocolor(255, 255, 255, 255), self.dt.postGUI)
        end

        -- 2. 计算文本区域
        local padL = self.dt.paddingLeft
        local padT = self.dt.paddingTop
        local padR = self.dt.paddingRight
        local padB = self.dt.paddingBottom
        local textX = x + padL
        local textY = y + padT
        local textW = w - padL - padR
        local textH = h - padT - padB
        if textW <= 0 or textH <= 0 then return end

        -- 3. 获取显示文本
        local displayText = self:_getDisplayText()
        local isPlaceholder = (#self.dt.text == 0 and #self.dt.placeHolder > 0 and
            not (self.dt.isFocused and not self.dt.placeHolderVisibleWhenFocus))

        -- 4. 计算文本宽度和滚动偏移
        local fullTextW = #displayText > 0 and dxGetTextWidth(displayText, self.dt.textScaleX, self.dt.font) or 0

        -- 自动调整滚动使光标可见
        if self.dt.isFocused then
            local caretX = self:_getCaretX(displayText, self.dt.caretPosition)
            if caretX < self.dt.scrollX then
                self.dt.scrollX = caretX
            elseif caretX > self.dt.scrollX + textW then
                self.dt.scrollX = caretX - textW
            end
            self.dt.scrollX = math_max(0, math_min(self.dt.scrollX, math_max(0, fullTextW - textW)))
        end

        local scrollX = self.dt.scrollPosX

        -- 5. 设置裁剪区域
        -- 使用 dxDrawText 的左右边界实现裁剪
        local clipL = textX
        local clipR = textX + textW
        local clipT = textY
        local clipB = textY + textH

        -- 6. 计算文本对齐
        local textAlignX = self.dt.hAlign
        local textAlignY = self.dt.vAlign
        local lineHeight = dxGetFontHeight(self.dt.textScaleY, self.dt.font)

        -- 如果文本宽度小于可视区域宽度，使用指定的对齐方式
        -- 否则始终左对齐 (需要滚动)
        local useAlignX = (fullTextW <= textW) and textAlignX or "left"

        -- 文本绘制起始位置 (用 dxDrawText 的边界框控制)
        local drawTextL, drawTextR, drawTextT, drawTextB
        local textColor, textScaleX, textScaleY, textFont

        if isPlaceholder then
            -- 占位符使用占位符颜色
            textColor = self.dt.placeHolderColor
            textScaleX = self.dt.textScaleX
            textScaleY = self.dt.textScaleY
            textFont = self.dt.font

            drawTextL = clipL
            drawTextR = clipR
            drawTextT = clipT
            drawTextB = clipB
        else
            textColor = self.dt.textColor
            textScaleX = self.dt.textScaleX
            textScaleY = self.dt.textScaleY
            textFont = self.dt.font

            -- 带滚动的文本区域
            drawTextL = clipL - scrollX
            drawTextR = clipL - scrollX + fullTextW + textW  -- 足够宽
            drawTextT = clipT
            drawTextB = clipB
        end

        -- 应用全局透明度
        local r = getR(textColor)
        local g = getG(textColor)
        local b = getB(textColor)
        local a = math.floor(getA(textColor) * self.dt.transparent)
        textColor = tocolor(r, g, b, a)

        -- 7. 绘制文本选择高亮
        if self.dt.selectFrom and self.dt.selectFrom ~= self.dt.caretPosition then
            local selStart, selEnd = self:_getOrderedSelection()
            local selStartX = self:_getCaretX(displayText, selStart) - scrollX
            local selEndX = self:_getCaretX(displayText, selEnd) - scrollX
            local selColor = self.dt.isFocused and self.dt.selectColor or self.dt.selectColorBlur

            -- 裁剪选择高亮到可见区域
            local hlX = math_max(clipL, clipL + selStartX)
            local hlW = math_min(clipR, clipL + selEndX) - hlX
            if hlW > 0 then
                dxDrawRectangle(hlX, clipT, hlW, textH, selColor, self.dt.postGUI)
            end
        end

        -- 8. 绘制文本
        if #displayText > 0 then
            dxDrawText(
                displayText,
                drawTextL, drawTextT,
                drawTextR, drawTextB,
                textColor,
                textScaleX, textScaleY,
                textFont,
                useAlignX, textAlignY,
                true,           -- clip
                false,          -- wordBreak (单行不换行)
                false,          -- colorCoded
                false,          -- subPixelPositioning
                0, 0, 0,        -- rotation
                self.dt.postGUI,
                0               -- lineSpacing
            )
        end

        -- 9. 绘制光标
        if self.dt.isFocused and self.dt.caretShow and #displayText >= 0 and not isPlaceholder then
            local caretX = self:_getCaretX(displayText, self.dt.caretPosition) - scrollX
            local absCaretX = clipL + caretX

            if absCaretX >= clipL and absCaretX <= clipR then
                local caretColor = self.dt.caretColor
                local cr = getR(caretColor)
                local cg = getG(caretColor)
                local cb = getB(caretColor)
                local ca = math.floor(getA(caretColor) * self.dt.transparent)
                caretColor = tocolor(cr, cg, cb, ca)

                local caretH = lineHeight * self.dt.caretHeight
                local caretY = clipT + (textH - lineHeight) / 2 + lineHeight * self.dt.caretOffset

                if self.dt.caretStyle == 0 then
                    -- 竖线光标
                    dxDrawRectangle(absCaretX, caretY, self.dt.caretThick, caretH, caretColor, self.dt.postGUI)
                elseif self.dt.caretStyle == 1 then
                    -- 下划线光标
                    local underlineY = caretY + caretH - self.dt.caretThick
                    dxDrawRectangle(absCaretX, underlineY, dxGetTextWidth(displayText:sub(self.dt.caretPosition + 1, self.dt.caretPosition + 1) ~= "" and displayText:sub(self.dt.caretPosition + 1, self.dt.caretPosition + 1) or " ", self.dt.textScaleX, self.dt.font), self.dt.caretThick, caretColor, self.dt.postGUI)
                end
            end
        end

        -- 10. 更新渲染统计
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
公共 API - 文本操作
================================================================================
]]
    setText = function(self, text)
        if type(text) ~= "string" then return false end
        self:_pushUndo()
        self.dt.text = text
        self.dt.caretPosition = 0
        self.dt.selectFrom = nil
        self.dt.scrollX = 0
        self.dt.scrollPosX = 0
        self.dt.redoHistory = {}
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
        return true
    end,

    getText = function(self)
        return self.dt.text
    end,

    getDisplayText = function(self)
        return self:_getDisplayText()
    end,

--[[
================================================================================
公共 API - 光标
================================================================================
]]
    setCaretPosition = function(self, pos)
        local text = self:_getDisplayText()
        self.dt.caretPosition = math_min(math_max(pos or 0, 0), #text)
        self.dt.selectFrom = nil
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
        return true
    end,

    getCaretPosition = function(self)
        return self.dt.caretPosition
    end,

--[[
================================================================================
公共 API - 选择
================================================================================
]]
    getSelectedText = function(self)
        return self:_getSelectedText()
    end,

    getSelectionRange = function(self)
        if not self.dt.selectFrom then return nil end
        local a, b = self:_getOrderedSelection()
        if a == b then return nil end
        return a, b - 1  -- start, end (end 是最后一个选中字符的索引)
    end,

    clearSelection = function(self)
        self.dt.selectFrom = nil
        self:markDirty()
        return true
    end,

--[[
================================================================================
公共 API - 属性
================================================================================
]]
    setMasked = function(self, masked)
        self.dt.masked = masked and true or false
        self:markDirty()
        return true
    end,

    getMasked = function(self)
        return self.dt.masked
    end,

    setMaskText = function(self, char)
        if type(char) == "string" and #char == 1 then
            self.dt.maskText = char
            self:markDirty()
            return true
        end
        return false
    end,

    getMaskText = function(self)
        return self.dt.maskText
    end,

    setReadOnly = function(self, readOnly)
        self.dt.readOnly = readOnly and true or false
        return true
    end,

    getReadOnly = function(self)
        return self.dt.readOnly
    end,

    setMaxLength = function(self, maxLen)
        self.dt.maxLength = math_max(0, maxLen or 32767)
        return true
    end,

    getMaxLength = function(self)
        return self.dt.maxLength
    end,

    setPlaceHolder = function(self, text)
        self.dt.placeHolder = text or ""
        self:markDirty()
        return true
    end,

    getPlaceHolder = function(self)
        return self.dt.placeHolder
    end,

    setPlaceHolderColor = function(self, color)
        self.dt.placeHolderColor = color
        self:markDirty()
        return true
    end,

    getPlaceHolderColor = function(self)
        return self.dt.placeHolderColor
    end,

--[[
================================================================================
公共 API - 字体和颜色
================================================================================
]]
    setFont = function(self, font)
        self.dt.font = font or "default"
        self:markDirty()
        return true
    end,

    getFont = function(self)
        return self.dt.font
    end,

    setTextColor = function(self, color)
        self.dt.textColor = color
        self:markDirty()
        return true
    end,

    getTextColor = function(self)
        return self.dt.textColor
    end,

    setTextScale = function(self, scaleX, scaleY)
        self.dt.textScaleX = scaleX or 1.0
        self.dt.textScaleY = scaleY or scaleX or 1.0
        self:markDirty()
        return true
    end,

    getTextScale = function(self)
        return self.dt.textScaleX, self.dt.textScaleY
    end,

    setBGColor = function(self, color, blurColor)
        self.dt.bgColor = color
        if blurColor then self.dt.bgColorBlur = blurColor end
        self:markDirty()
        return true
    end,

    getBGColor = function(self)
        return self.dt.bgColor, self.dt.bgColorBlur
    end,

--[[
================================================================================
公共 API - 光标外观
================================================================================
]]
    setCaretStyle = function(self, style)
        self.dt.caretStyle = style or 0
        self:markDirty()
        return true
    end,

    getCaretStyle = function(self)
        return self.dt.caretStyle
    end,

    setCaretColor = function(self, color)
        self.dt.caretColor = color
        self:markDirty()
        return true
    end,

    getCaretColor = function(self)
        return self.dt.caretColor
    end,

    setCaretThickness = function(self, thick)
        self.dt.caretThick = math_max(1, thick or 2)
        self:markDirty()
        return true
    end,

    getCaretThickness = function(self)
        return self.dt.caretThick
    end,

    setCaretHeight = function(self, height, offset)
        self.dt.caretHeight = math_min(math_max(height or 0.8, 0), 1)
        self.dt.caretOffset = math_min(math_max(offset or 0, -1), 1)
        self:markDirty()
        return true
    end,

    getCaretHeight = function(self)
        return self.dt.caretHeight, self.dt.caretOffset
    end,

--[[
================================================================================
公共 API - 选择外观
================================================================================
]]
    setSelectColor = function(self, color, blurColor)
        self.dt.selectColor = color
        if blurColor then self.dt.selectColorBlur = blurColor end
        self:markDirty()
        return true
    end,

    getSelectColor = function(self)
        return self.dt.selectColor, self.dt.selectColorBlur
    end,

--[[
================================================================================
公共 API - 对齐和内边距
================================================================================
]]
    setAlignment = function(self, hAlign, vAlign)
        if hAlign then self.dt.hAlign = hAlign end
        if vAlign then self.dt.vAlign = vAlign end
        self:markDirty()
        return true
    end,

    getAlignment = function(self)
        return self.dt.hAlign, self.dt.vAlign
    end,

    setPadding = function(self, left, top, right, bottom)
        self.dt.paddingLeft = left or self.dt.paddingLeft
        self.dt.paddingTop = top or self.dt.paddingTop
        self.dt.paddingRight = right or self.dt.paddingRight
        self.dt.paddingBottom = bottom or self.dt.paddingBottom
        self:markDirty()
        return true
    end,

    getPadding = function(self)
        return self.dt.paddingLeft, self.dt.paddingTop, self.dt.paddingRight, self.dt.paddingBottom
    end,

--[[
================================================================================
公共 API - 撤销/重做
================================================================================
]]
    setUndoEnabled = function(self, enabled)
        self.dt.undoEnabled = enabled and true or false
        if not enabled then
            self.dt.undoHistory = {}
            self.dt.redoHistory = {}
        end
        return true
    end,

    getUndoEnabled = function(self)
        return self.dt.undoEnabled
    end,

    undo = function(self)
        self:_undo()
        return true
    end,

    redo = function(self)
        self:_redo()
        return true
    end,

--[[
================================================================================
公共 API - 音效和过滤
================================================================================
]]
    setTypingSound = function(self, soundPath)
        self.dt.typingSound = soundPath
        return true
    end,

    getTypingSound = function(self)
        return self.dt.typingSound
    end,

    setTextFilter = function(self, filterFunc)
        self.dt.textFilter = filterFunc
        return true
    end,

    getTextFilter = function(self)
        return self.dt.textFilter
    end,

--[[
================================================================================
公共 API - RTL
================================================================================
]]
    setRtlAutoDetect = function(self, enabled)
        self.dt.rtlAutoDetect = enabled and true or false
        self:markDirty()
        return true
    end,

    getRtlAutoDetect = function(self)
        return self.dt.rtlAutoDetect
    end,

--[[
================================================================================
公共 API - 背景图
================================================================================
]]
    setBGImage = function(self, image, blurImage)
        self.dt.bgImage = image
        self.dt.bgImageBlur = blurImage
        self:markDirty()
        return true
    end,

    getBGImage = function(self)
        return self.dt.bgImage, self.dt.bgImageBlur
    end,

--[[
================================================================================
公共 API - 阴影
================================================================================
]]
    setShadow = function(self, offsetX, offsetY, color, isOutline, font)
        self.dt.shadow = {
            offsetX = offsetX or 0,
            offsetY = offsetY or 0,
            color = color or tocolor(0, 0, 0, 128),
            isOutline = isOutline or false,
            font = font or self.dt.font,
        }
        self:markDirty()
        return true
    end,

    getShadow = function(self)
        return self.dt.shadow
    end,

--[[
================================================================================
公共 API - 自动完成 (TODO: 完整实现)
================================================================================
]]
    -- TODO: 实现自动完成功能，包括:
    --   - setAutoComplete(enabled)
    --   - setAutoCompleteList(list)
    --   - 在下拉列表中显示匹配建议
    --   - 键盘上下选择建议
    --   - 回车确认选择

    setAutoComplete = function(self, enabled)
        self.dt.autoComplete = enabled and true or false
        return true
    end,

    getAutoComplete = function(self)
        return self.dt.autoComplete
    end,

    setAutoCompleteList = function(self, list)
        self.dt.autoCompleteList = list
        return true
    end,

    getAutoCompleteList = function(self)
        return self.dt.autoCompleteList
    end,
}

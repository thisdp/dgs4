--[[
================================================================================
DGS4 Memo 元素 - dgsMemo
================================================================================

多行文本编辑框。支持:
  - 多行文本输入和显示
  - 文本按行组织 (textLines 数组)
  - 自动换行 (wordWrap: false / 1=按字符 / 2=按单词)
  - 光标定位: {lineIndex, charIndex}
  - 文本选择 (跨行)
  - 滚动查看 (scrollX / scrollY)
  - 只读模式、密码模式、占位符
  - 键盘输入 (上下左右、Home/End、PageUp/PageDown)
  - 行号显示 (可选)
  - 撤销/重做 (简化版)

继承链: dgsElement -> dgsElement2D -> dgsMemo

事件:
  - onDgsTextChange (text) : 文本内容改变时触发

TODO:
  - ScrollBar 子控件集成
  - 自动完成
  - 更完善的撤销/重做粒度

键盘输入: 通过 main.lua 的 onClientKey/onClientChar 分发给焦点元素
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
class "dgsMemo" { extends = {dgsElement2D},

--[[
================================================================================
构造函数
================================================================================
]]
    dgsMemo = function(self, parent, x, y, w, h)
        dgsElement2D.dgsElement2D(self, "dgs-memo")

        -- 默认尺寸
        x = x or 0; y = y or 0; w = w or 300; h = h or 150

        -- ---- 文本状态 ----
        self.dt.text = ""
        self.dt.textLines = {""}        -- 视觉行数组 (应用wordWrap后)
        self.dt.caretLine = 0            -- 光标所在行索引 (0-based)
        self.dt.caretChar = 0            -- 光标所在行内的字符位置 (0-based)
        self.dt.selectFromLine = nil     -- 选择起始行
        self.dt.selectFromChar = nil     -- 选择起始字符

        -- ---- 换行 ----
        self.dt.wordWrap = false         -- false=禁用, 1=按字符换行, 2=按单词换行
        self.dt.needsRebuildLines = false

        -- ---- 外观 ----
        self.dt.font = "default"
        self.dt.textColor = tocolor(255, 255, 255, 255)
        self.dt.textScaleX = 1.0
        self.dt.textScaleY = 1.0
        self.dt.bgColor = tocolor(40, 40, 40, 255)
        self.dt.bgColorBlur = tocolor(60, 60, 60, 255)
        self.dt.bgImage = nil
        self.dt.bgImageBlur = nil

        -- ---- 行号 ----
        self.dt.showLineNumbers = false
        self.dt.lineNumberColor = tocolor(128, 128, 128, 255)
        self.dt.lineNumberWidth = 35      -- 行号列宽度

        -- ---- 占位符 ----
        self.dt.placeHolder = ""
        self.dt.placeHolderColor = tocolor(150, 150, 150, 255)

        -- ---- 密码模式 ----
        self.dt.masked = false
        self.dt.maskText = "*"

        -- ---- 行为 ----
        self.dt.readOnly = false
        self.dt.maxLength = 1048576      -- 多行文本允许更长的内容

        -- ---- 光标渲染 ----
        self.dt.caretShow = true
        self.dt.caretLastBlink = 0
        self.dt.caretStyle = 0           -- 0=竖线
        self.dt.caretColor = tocolor(255, 255, 255, 255)
        self.dt.caretThick = 2

        -- ---- 选择渲染 ----
        self.dt.selectColor = tocolor(51, 153, 255, 128)
        self.dt.selectColorBlur = tocolor(128, 128, 128, 128)

        -- ---- 对齐 ----
        self.dt.hAlign = "left"
        self.dt.vAlign = "top"

        -- ---- 内边距 ----
        self.dt.paddingLeft = 5
        self.dt.paddingTop = 3
        self.dt.paddingRight = 5
        self.dt.paddingBottom = 3

        -- ---- 滚动 ----
        self.dt.scrollX = 0              -- 水平滚动偏移
        self.dt.scrollY = 0              -- 垂直滚动偏移
        self.dt.scrollPosX = 0           -- 插值后的水平滚动
        self.dt.scrollPosY = 0           -- 插值后的垂直滚动
        self.dt.maxScrollY = 0           -- 最大垂直滚动值
        self.dt.maxScrollX = 0           -- 最大水平滚动值

        -- ---- 行高 ----
        self.dt.lineHeight = 0           -- 缓存: 行高 (在update中计算)

        -- ---- 撤销/重做 ----
        self.dt.undoHistory = {}
        self.dt.redoHistory = {}
        self.dt.undoEnabled = true
        self.dt.maxUndo = 50

        -- ---- 音效 ----
        self.dt.typingSound = nil

        -- 标记为可获取焦点
        self.dt.focusable = true

        -- 设置位置和大小
        self:setPosition(x, y)
        self:setSize(w, h)

        -- 绑定事件处理器
        self:_bindEvents()

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
事件绑定 (内部)
================================================================================
]]
    _bindEvents = function(self)
        self:addEventListener("onDgsKeyDown", function(button)
            self:_handleKeyDown(button)
        end)
        self:addEventListener("onDgsCharacter", function(character)
            self:_handleCharacter(character)
        end)
        self:addEventListener("onDgsFocus", function()
            self:_handleFocus()
        end)
        self:addEventListener("onDgsBlur", function()
            self:_handleBlur()
        end)
        self:addEventListener("onDgsMouseDown", function(button)
            self:_handleMouseDown(button)
        end)
        self:addEventListener("onDgsMouseWheel", function(direction)
            self:_handleMouseWheel(direction)
        end)
    end,

--[[
================================================================================
焦点事件 (内部)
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
        self.dt.selectFromLine = nil
        self.dt.selectFromChar = nil
        self:markDirty()
    end,

--[[
================================================================================
鼠标事件 (内部)
================================================================================
]]
    _handleMouseDown = function(self, button)
        if button ~= "left" then return end
        if not self.dt.isFocused then return end

        local mx = gInputState.mousePos.x - self.dt.cache.position.x
        local my = gInputState.mousePos.y - self.dt.cache.position.y

        local textLeft = self:_getTextAreaLeft()
        local textTop, textW, textH = self:_getTextArea()
        if textW <= 0 or textH <= 0 then return end

        -- 计算点击位置对应的行
        local relY = my - textTop + self.dt.scrollY
        local lineHeight = self.dt.lineHeight
        if lineHeight <= 0 then return end

        local lineIdx = math.floor(relY / lineHeight)
        lineIdx = math_min(math_max(lineIdx, 0), #self.dt.textLines - 1)

        -- 计算点击位置对应的字符
        local line = self:_getDisplayLineText(lineIdx)
        local relX = mx - textLeft + self.dt.scrollX
        local charIdx = self:_getCharIndexAtX(relX, line)

        -- 设置光标和重置选择
        self.dt.caretLine = lineIdx
        self.dt.caretChar = charIdx
        self.dt.selectFromLine = nil
        self.dt.selectFromChar = nil
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _handleMouseWheel = function(self, direction)
        if not self.dt.isFocused then return end
        local lineHeight = self.dt.lineHeight
        if lineHeight <= 0 then
            lineHeight = dxGetFontHeight(self.dt.textScaleY, self.dt.font)
        end
        local scrollAmount = lineHeight * 3

        if direction == "up" then
            self.dt.scrollY = math_max(0, self.dt.scrollY - scrollAmount)
        elseif direction == "down" then
            self.dt.scrollY = math_min(self.dt.maxScrollY, self.dt.scrollY + scrollAmount)
        end
        self:markDirty()
    end,

--[[
================================================================================
键盘事件 (内部)
================================================================================
]]
    _handleKeyDown = function(self, button)
        if not self.dt.isFocused then return end

        local ctrl = getKeyState("lctrl") or getKeyState("rctrl")
        local shift = getKeyState("lshift") or getKeyState("rshift")

        -- 方向键
        if button == "arrow_l" then
            self:_moveCaretHorizontal(ctrl and "word_left" or "left", shift)
        elseif button == "arrow_r" then
            self:_moveCaretHorizontal(ctrl and "word_right" or "right", shift)
        elseif button == "arrow_u" then
            self:_moveCaretVertical("up", shift)
        elseif button == "arrow_d" then
            self:_moveCaretVertical("down", shift)
        elseif button == "home" then
            if ctrl then
                -- Ctrl+Home = 跳转到文件开头
                self:_jumpCaret(0, 0, shift)
            else
                -- Home = 跳转到行首
                self:_jumpCaret(self.dt.caretLine, 0, shift)
            end
        elseif button == "end" then
            if ctrl then
                -- Ctrl+End = 跳转到文件末尾
                local lastLine = #self.dt.textLines - 1
                local lastLineText = self:_getDisplayLineText(lastLine)
                self:_jumpCaret(lastLine, #lastLineText, shift)
            else
                -- End = 跳转到行尾
                local lineText = self:_getDisplayLineText(self.dt.caretLine)
                self:_jumpCaret(self.dt.caretLine, #lineText, shift)
            end
        elseif button == "pageup" then
            self:_scrollPage("up", shift)
        elseif button == "pagedown" then
            self:_scrollPage("down", shift)

        -- 删除键
        elseif button == "backspace" then
            if self.dt.readOnly then return end
            self:_deleteAtCaret("back")
        elseif button == "delete" then
            if self.dt.readOnly then return end
            self:_deleteAtCaret("forward")

        -- 回车 (换行)
        elseif button == "enter" or button == "return" then
            if self.dt.readOnly then return end
            self:_insertNewline()

        -- Tab
        elseif button == "tab" then
            if self.dt.readOnly then return end
            self:_insertText("\t")

        -- 剪贴板操作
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

        local byte = string.byte(character)
        if byte and byte < 32 and byte ~= 9 then -- 允许 tab
            return
        end

        -- 检查最大长度
        if utf8Len(self.dt.text) >= self.dt.maxLength then return end

        -- 有选择先删除
        if self:_hasSelection() then
            self:_deleteSelection()
        end

        -- 插入字符
        self:_pushUndo()
        self:_insertCharToLine(character)
        self:_rebuildLines()
        self:_clampCaret()
        self.dt.redoHistory = {}
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()

        if self.dt.typingSound then
            playSound(self.dt.typingSound)
        end

        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

--[[
================================================================================
光标移动 (内部)
================================================================================
]]
    _moveCaretHorizontal = function(self, direction, extendSelection)
        if not extendSelection then self:_clearSelection() end

        if extendSelection and not self:_hasSelection() then
            self:_startSelection()
        end

        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        if direction == "left" then
            if self.dt.caretChar > 0 then
                self.dt.caretChar = self.dt.caretChar - 1
            elseif self.dt.caretLine > 0 then
                -- 移到上一行末尾
                self.dt.caretLine = self.dt.caretLine - 1
                local prevLine = self:_getDisplayLineText(self.dt.caretLine)
                self.dt.caretChar = #prevLine
            end
        elseif direction == "right" then
            if self.dt.caretChar < #lineText then
                self.dt.caretChar = self.dt.caretChar + 1
            elseif self.dt.caretLine < #self.dt.textLines - 1 then
                -- 移到下一行开头
                self.dt.caretLine = self.dt.caretLine + 1
                self.dt.caretChar = 0
            end
        elseif direction == "word_left" then
            self.dt.caretChar = self:_findPrevWord(lineText, self.dt.caretChar)
        elseif direction == "word_right" then
            self.dt.caretChar = self:_findNextWord(lineText, self.dt.caretChar)
        end

        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _moveCaretVertical = function(self, direction, extendSelection)
        if not extendSelection then self:_clearSelection() end
        if extendSelection and not self:_hasSelection() then
            self:_startSelection()
        end

        if direction == "up" then
            if self.dt.caretLine > 0 then
                self.dt.caretLine = self.dt.caretLine - 1
            end
        elseif direction == "down" then
            if self.dt.caretLine < #self.dt.textLines - 1 then
                self.dt.caretLine = self.dt.caretLine + 1
            end
        end

        -- 保持水平位置(尽可能)
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        self.dt.caretChar = math_min(self.dt.caretChar, #lineText)

        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _jumpCaret = function(self, lineIdx, charIdx, extendSelection)
        if not extendSelection then self:_clearSelection() end
        if extendSelection and not self:_hasSelection() then
            self:_startSelection()
        end

        self.dt.caretLine = math_min(math_max(lineIdx, 0), #self.dt.textLines - 1)
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        self.dt.caretChar = math_min(math_max(charIdx, 0), #lineText)

        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _scrollPage = function(self, direction, extendSelection)
        local _, _, textH = self:_getTextArea()
        local lineHeight = self.dt.lineHeight
        if lineHeight <= 0 or textH <= 0 then return end

        local linesPerPage = math_max(1, math.floor(textH / lineHeight))
        if direction == "up" then
            self.dt.caretLine = math_max(0, self.dt.caretLine - linesPerPage)
            self.dt.scrollY = math_max(0, self.dt.scrollY - textH)
        elseif direction == "down" then
            self.dt.caretLine = math_min(#self.dt.textLines - 1, self.dt.caretLine + linesPerPage)
            self.dt.scrollY = math_min(self.dt.maxScrollY, self.dt.scrollY + textH)
        end

        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        self.dt.caretChar = math_min(self.dt.caretChar, #lineText)

        if not extendSelection then self:_clearSelection() end
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _clampCaret = function(self)
        self.dt.caretLine = math_min(math_max(self.dt.caretLine, 0), math_max(0, #self.dt.textLines - 1))
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        self.dt.caretChar = math_min(math_max(self.dt.caretChar, 0), math_max(0, #lineText))
    end,

--[[
================================================================================
文本操作 (内部)
================================================================================
]]
    _insertCharToLine = function(self, char)
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        local newLine = utf8Sub(lineText, 1, self.dt.caretChar) .. char .. utf8Sub(lineText, self.dt.caretChar + 1, -1)
        self:_setLineText(self.dt.caretLine, newLine)
        self.dt.caretChar = self.dt.caretChar + #char
    end,

    _insertNewline = function(self)
        -- 在有选择时先删除
        if self:_hasSelection() then
            self:_deleteSelection()
        end

        self:_pushUndo()

        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        local beforeCaret = utf8Sub(lineText, 1, self.dt.caretChar)
        local afterCaret = utf8Sub(lineText, self.dt.caretChar + 1, -1)

        -- 分割当前行
        self:_setLineText(self.dt.caretLine, beforeCaret)
        table.insert(self.dt.textLines, self.dt.caretLine + 1, afterCaret)

        self.dt.caretLine = self.dt.caretLine + 1
        self.dt.caretChar = 0
        self:_syncTextFromLines()
        self:_rebuildLines()
        self:_clampCaret()
        self.dt.redoHistory = {}

        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

    _insertText = function(self, text)
        -- 插入多字符文本
        if self:_hasSelection() then self:_deleteSelection() end
        self:_pushUndo()

        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        local newLine = utf8Sub(lineText, 1, self.dt.caretChar) .. text .. utf8Sub(lineText, self.dt.caretChar + 1, -1)
        self:_setLineText(self.dt.caretLine, newLine)
        self.dt.caretChar = self.dt.caretChar + #text
        self:_syncTextFromLines()
        self:_rebuildLines()
        self:_clampCaret()
        self.dt.redoHistory = {}

        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

    _deleteAtCaret = function(self, direction)
        -- 有选择则删除选择
        if self:_hasSelection() then
            self:_deleteSelection()
            return
        end

        if direction == "back" then
            if self.dt.caretChar > 0 then
                -- 删除光标前的字符
                self:_pushUndo()
                local lineText = self:_getDisplayLineText(self.dt.caretLine)
                local newLine = utf8Sub(lineText, 1, self.dt.caretChar - 1) .. utf8Sub(lineText, self.dt.caretChar + 1, -1)
                self:_setLineText(self.dt.caretLine, newLine)
                self.dt.caretChar = self.dt.caretChar - 1
            elseif self.dt.caretLine > 0 then
                -- 和上一行合并
                self:_pushUndo()
                local prevLine = self:_getDisplayLineText(self.dt.caretLine - 1)
                local curLine = self:_getDisplayLineText(self.dt.caretLine)
                local mergedLine = prevLine .. curLine
                self:_setLineText(self.dt.caretLine - 1, mergedLine)
                table.remove(self.dt.textLines, self.dt.caretLine + 1)  -- +1 because Lua 1-indexed
                self.dt.caretLine = self.dt.caretLine - 1
                self.dt.caretChar = #prevLine
            else
                return -- 已在文件开头，什么都不做
            end
        elseif direction == "forward" then
            local lineText = self:_getDisplayLineText(self.dt.caretLine)
            if self.dt.caretChar < #lineText then
                -- 删除光标后的字符
                self:_pushUndo()
                local newLine = utf8Sub(lineText, 1, self.dt.caretChar) .. utf8Sub(lineText, self.dt.caretChar + 2, -1)
                self:_setLineText(self.dt.caretLine, newLine)
            elseif self.dt.caretLine < #self.dt.textLines - 1 then
                -- 和下一行合并
                self:_pushUndo()
                local curLine = self:_getDisplayLineText(self.dt.caretLine)
                local nextLine = self:_getDisplayLineText(self.dt.caretLine + 1)
                local mergedLine = curLine .. nextLine
                self:_setLineText(self.dt.caretLine, mergedLine)
                table.remove(self.dt.textLines, self.dt.caretLine + 2)  -- +1 for Lua, +1 for next
            else
                return -- 已在文件末尾，什么都不做
            end
        end

        self:_syncTextFromLines()
        self:_rebuildLines()
        self:_clampCaret()
        self.dt.redoHistory = {}
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
    end,

    _deleteSelection = function(self)
        local sel = self:_getOrderedSelection()
        if not sel then return end

        self:_pushUndo()

        local startLine, startChar, endLine, endChar = sel.startLine, sel.startChar, sel.endLine, sel.endChar

        if startLine == endLine then
            -- 同一行内删除
            local lineText = self:_getDisplayLineText(startLine)
            local newLine = utf8Sub(lineText, 1, startChar) .. utf8Sub(lineText, endChar + 1, -1)
            self:_setLineText(startLine, newLine)
        else
            -- 跨行删除
            local firstLine = self:_getDisplayLineText(startLine)
            local lastLine = self:_getDisplayLineText(endLine)
            local merged = utf8Sub(firstLine, 1, startChar) .. utf8Sub(lastLine, endChar + 1, -1)
            self:_setLineText(startLine, merged)

            -- 删除中间的行 (从后往前删)
            for i = endLine, startLine + 1, -1 do
                table.remove(self.dt.textLines, i + 1) -- +1 for Lua 1-indexed
            end
        end

        -- 确保至少有一行
        if #self.dt.textLines == 0 then
            self.dt.textLines = {""}
        end

        self.dt.caretLine = startLine
        self.dt.caretChar = startChar
        self.dt.selectFromLine = nil
        self.dt.selectFromChar = nil
        self:_syncTextFromLines()
        self:_rebuildLines()
        self:_clampCaret()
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
            caretLine = self.dt.caretLine,
            caretChar = self.dt.caretChar,
        })
        while #self.dt.undoHistory > self.dt.maxUndo do
            table.remove(self.dt.undoHistory, 1)
        end
    end,

    _undo = function(self)
        if #self.dt.undoHistory == 0 then return end
        table.insert(self.dt.redoHistory, {
            text = self.dt.text,
            caretLine = self.dt.caretLine,
            caretChar = self.dt.caretChar,
        })
        local state = table.remove(self.dt.undoHistory)
        self.dt.text = state.text
        self.dt.caretLine = state.caretLine or 0
        self.dt.caretChar = state.caretChar or 0
        self:_clearSelection()
        self:setText(state.text)  -- 使用setText来正确重建所有状态
        self.dt.caretLine = state.caretLine or 0
        self.dt.caretChar = state.caretChar or 0
        self:_clampCaret()
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

    _redo = function(self)
        if #self.dt.redoHistory == 0 then return end
        table.insert(self.dt.undoHistory, {
            text = self.dt.text,
            caretLine = self.dt.caretLine,
            caretChar = self.dt.caretChar,
        })
        local state = table.remove(self.dt.redoHistory)
        self:setText(state.text)
        self.dt.caretLine = state.caretLine or 0
        self.dt.caretChar = state.caretChar or 0
        self:_clampCaret()
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

--[[
================================================================================
剪贴板 (内部)
================================================================================
]]
    _copySelection = function(self)
        local text = self:getSelectedText()
        if text and #text > 0 then
            setClipboard(text)
        end
    end,

    _cutSelection = function(self)
        local text = self:getSelectedText()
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

        if self:_hasSelection() then
            self:_deleteSelection()
        end

        -- 处理粘贴文本中的换行符
        local pasteLines = self:_splitIntoLines(clipText)
        if #pasteLines == 1 then
            self:_insertText(pasteLines[1])
        else
            self:_pushUndo()
            self:_insertMultiLineText(pasteLines)
            self:_syncTextFromLines()
            self:_rebuildLines()
            self:_clampCaret()
            self.dt.redoHistory = {}
            self.dt.caretShow = true
            self.dt.caretLastBlink = getTickCount()
            self:triggerEvent("onDgsTextChange", self.dt.text)
            self:markDirty()
        end
    end,

    _selectAll = function(self)
        self.dt.selectFromLine = 0
        self.dt.selectFromChar = 0
        local lastLine = math_max(0, #self.dt.textLines - 1)
        local lastLineText = self:_getDisplayLineText(lastLine)
        self.dt.caretLine = lastLine
        self.dt.caretChar = #lastLineText
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
    end,

--[[
================================================================================
多行文本插入 (内部)
================================================================================
]]
    _insertMultiLineText = function(self, lines)
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        local beforeCaret = utf8Sub(lineText, 1, self.dt.caretChar)
        local afterCaret = utf8Sub(lineText, self.dt.caretChar + 1, -1)

        -- 插入第一行的一部分 (在当前光标位置)
        self:_setLineText(self.dt.caretLine, beforeCaret .. lines[1])

        -- 插入中间行
        local insertIdx = self.dt.caretLine + 1
        for i = 2, #lines - 1 do
            table.insert(self.dt.textLines, insertIdx + 1, lines[i])
            insertIdx = insertIdx + 1
        end

        -- 插入最后一行 + 原行剩余部分
        if #lines > 1 then
            local lastPart = lines[#lines] .. afterCaret
            table.insert(self.dt.textLines, insertIdx + 1, lastPart)
            self.dt.caretLine = insertIdx
            self.dt.caretChar = #lines[#lines]
        else
            self.dt.caretChar = self.dt.caretChar + #lines[1]
        end
    end,

--[[
================================================================================
选择辅助 (内部)
================================================================================
]]
    _hasSelection = function(self)
        return self.dt.selectFromLine ~= nil and self.dt.selectFromChar ~= nil and
            not (self.dt.selectFromLine == self.dt.caretLine and self.dt.selectFromChar == self.dt.caretChar)
    end,

    _startSelection = function(self)
        self.dt.selectFromLine = self.dt.caretLine
        self.dt.selectFromChar = self.dt.caretChar
    end,

    _clearSelection = function(self)
        self.dt.selectFromLine = nil
        self.dt.selectFromChar = nil
    end,

    _getOrderedSelection = function(self)
        if not self:_hasSelection() then return nil end

        local sLine, sChar = self.dt.selectFromLine, self.dt.selectFromChar
        local eLine, eChar = self.dt.caretLine, self.dt.caretChar

        -- 确保 start <= end
        if sLine > eLine or (sLine == eLine and sChar > eChar) then
            sLine, eLine = eLine, sLine
            sChar, eChar = eChar, sChar
        end

        return {
            startLine = sLine,
            startChar = sChar,
            endLine = eLine,
            endChar = eChar,
        }
    end,

--[[
================================================================================
行文本访问 (内部 - 处理 masked 模式)
================================================================================
]]
    _getDisplayLineText = function(self, lineIdx)
        local lines = self.dt.textLines
        if not lines or lineIdx < 0 or lineIdx >= #lines then return "" end
        local line = lines[lineIdx + 1] or "" -- Lua 1-indexed

        if self.dt.masked then
            return string.rep(self.dt.maskText, #line)
        end
        return line
    end,

    _getRawLineText = function(self, lineIdx)
        local lines = self.dt.textLines
        if not lines or lineIdx < 0 or lineIdx >= #lines then return "" end
        return lines[lineIdx + 1] or "" -- Lua 1-indexed
    end,

    _setLineText = function(self, lineIdx, text)
        if lineIdx < 0 or lineIdx >= #self.dt.textLines then return end
        self.dt.textLines[lineIdx + 1] = text
    end,

--[[
================================================================================
文本同步：从 textLines 重建 text (内部)
================================================================================
]]
    _syncTextFromLines = function(self)
        -- 从 textLines 反推 text (用 \n 连接)
        local rawLines = {}
        for i = 1, #self.dt.textLines do
            rawLines[i] = self.dt.textLines[i]
        end
        self.dt.text = table.concat(rawLines, "\n")
    end,

    _splitIntoLines = function(self, text)
        if not text or text == "" then return {""} end
        local lines = {}
        for line in text:gmatch("[^\n]*") do
            table.insert(lines, line)
        end
        -- 处理空文本
        if #lines == 0 then lines = {""} end
        -- 处理末尾的 \n (gmatch 会生成空串)
        -- 如果原文以 \n 结尾，保留一个空行
        if text:sub(-1) == "\n" then
            table.insert(lines, "")
        end
        return lines
    end,

--[[
================================================================================
换行重建 (内部 - wordWrap 支持)
================================================================================
]]
    _rebuildLines = function(self)
        local rawLines = self:_splitIntoLines(self.dt.text)
        local innerW = self:_getInnerTextWidth()

        -- 如果没有 wordWrap 或宽度无效，直接使用原始行
        if not self.dt.wordWrap or innerW <= 0 then
            self.dt.textLines = rawLines
            return
        end

        local wrappedLines = {}
        for _, rawLine in ipairs(rawLines) do
            local lineW = #rawLine > 0 and dxGetTextWidth(rawLine, self.dt.textScaleX, self.dt.font) or 0
            if lineW <= innerW then
                table.insert(wrappedLines, rawLine)
            else
                -- 需要换行
                local subLines = self:_wrapLine(rawLine, innerW)
                for _, sl in ipairs(subLines) do
                    table.insert(wrappedLines, sl)
                end
            end
        end

        self.dt.textLines = wrappedLines
    end,

    _getInnerTextWidth = function(self)
        local c = self.dt.cache
        local w = c.size.w
        w = w - self.dt.paddingLeft - self.dt.paddingRight
        if self.dt.showLineNumbers then
            w = w - self.dt.lineNumberWidth
        end
        return math_max(0, w)
    end,

    _wrapLine = function(self, line, maxWidth)
        -- wordWrap == 1: 按字符换行
        if self.dt.wordWrap == 1 then
            return self:_charWrap(line, maxWidth)
        end

        -- wordWrap == 2: 按单词换行
        return self:_wordWrap(line, maxWidth)
    end,

    _charWrap = function(self, line, maxWidth)
        local result = {}
        local remaining = line

        while #remaining > 0 do
            -- 二分查找合适的截断点
            local lo, hi = 1, #remaining
            local best = 1
            while lo <= hi do
                local mid = math.floor((lo + hi) / 2)
                local w = dxGetTextWidth(utf8Sub(remaining, 1, mid), self.dt.textScaleX, self.dt.font)
                if w <= maxWidth then
                    best = mid
                    lo = mid + 1
                else
                    hi = mid - 1
                end
            end

            if best <= 0 then best = 1 end  -- 至少渲染一个字符
            table.insert(result, utf8Sub(remaining, 1, best))
            remaining = utf8Sub(remaining, best + 1, -1)
        end

        if #result == 0 then result = {""} end
        return result
    end,

    _wordWrap = function(self, line, maxWidth)
        local result = {}
        local words = {}
        for word in line:gmatch("%S+") do
            table.insert(words, word)
        end

        -- 提取空格位置信息
        local spacePositions = {}
        for i = 1, #line do
            if line:sub(i, i) == " " then
                table.insert(spacePositions, i)
            end
        end

        if #words == 0 then return {""} end

        local currentLine = ""
        for _, word in ipairs(words) do
            local testLine
            if #currentLine == 0 then
                testLine = word
            else
                testLine = currentLine .. " " .. word
            end

            local testW = dxGetTextWidth(testLine, self.dt.textScaleX, self.dt.font)
            if testW <= maxWidth then
                currentLine = testLine
            else
                -- 当前行已满，开始新行
                if #currentLine > 0 then
                    table.insert(result, currentLine)
                end

                -- 检查单个单词是否超出宽度
                local wordW = dxGetTextWidth(word, self.dt.textScaleX, self.dt.font)
                if wordW > maxWidth then
                    -- 强制按字符换行
                    local subLines = self:_charWrap(word, maxWidth)
                    for i = 1, #subLines - 1 do
                        table.insert(result, subLines[i])
                    end
                    currentLine = subLines[#subLines]
                else
                    currentLine = word
                end
            end
        end

        if #currentLine > 0 then
            table.insert(result, currentLine)
        end

        if #result == 0 then result = {""} end
        return result
    end,

--[[
================================================================================
字符位置计算 (内部)
================================================================================
]]
    _getCharIndexAtX = function(self, localX, text)
        if not text or #text == 0 then return 0 end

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

        -- 判断在字符左侧还是右侧
        if lo < #text then
            local wUpTo = dxGetTextWidth(utf8Sub(text, 1, lo), self.dt.textScaleX, self.dt.font)
            local charW = dxGetTextWidth(utf8Sub(text, lo + 1, lo + 1), self.dt.textScaleX, self.dt.font)
            if localX - wUpTo > charW / 2 then
                lo = lo + 1
            end
        end

        return lo
    end,

    _getCaretX = function(self, text, charPos)
        if charPos <= 0 then return 0 end
        if charPos > #text then charPos = #text end
        return dxGetTextWidth(utf8Sub(text, 1, charPos), self.dt.textScaleX, self.dt.font)
    end,

--[[
================================================================================
单词边界 (内部)
================================================================================
]]
    _findPrevWord = function(self, text, pos)
        local i = pos
        while i > 0 and text:sub(i, i) == " " do
            i = i - 1
        end
        while i > 0 and text:sub(i, i) ~= " " do
            i = i - 1
        end
        return math_max(0, i)
    end,

    _findNextWord = function(self, text, pos)
        local len = #text
        local i = pos + 1
        while i <= len and text:sub(i, i) ~= " " do
            i = i + 1
        end
        while i <= len and text:sub(i, i) == " " do
            i = i + 1
        end
        return math_min(len, i - 1)
    end,

--[[
================================================================================
坐标计算辅助 (内部)
================================================================================
]]
    _getTextAreaLeft = function(self)
        local left = self.dt.paddingLeft
        if self.dt.showLineNumbers then
            left = left + self.dt.lineNumberWidth
        end
        return left
    end,

    _getTextArea = function(self)
        local c = self.dt.cache
        local w = c.size.w
        local h = c.size.h
        local top = self.dt.paddingTop
        local left = self:_getTextAreaLeft()
        local textW = w - left - self.dt.paddingRight
        local textH = h - self.dt.paddingTop - self.dt.paddingBottom
        return top, math_max(0, textW), math_max(0, textH)
    end,

--[[
================================================================================
更新逻辑
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        -- 缓存行高
        self.dt.lineHeight = dxGetFontHeight(self.dt.textScaleY, self.dt.font)

        -- 光标闪烁
        if self.dt.isFocused then
            local elapsed = getTickCount() - self.dt.caretLastBlink
            if elapsed >= 500 then
                self.dt.caretShow = not self.dt.caretShow
                self.dt.caretLastBlink = getTickCount()
            end
        end

        -- 计算最大滚动值
        local lineHeight = self.dt.lineHeight
        local _, textW, textH = self:_getTextArea()
        local totalLinesH = #self.dt.textLines * lineHeight
        self.dt.maxScrollY = math_max(0, totalLinesH - textH)

        -- 如果wordWrap关闭，计算水平最大滚动
        if not self.dt.wordWrap then
            local maxLineWidth = 0
            for _, line in ipairs(self.dt.textLines) do
                local lw = #line > 0 and dxGetTextWidth(line, self.dt.textScaleX, self.dt.font) or 0
                if lw > maxLineWidth then maxLineWidth = lw end
            end
            self.dt.maxScrollX = math_max(0, maxLineWidth - textW)
        else
            self.dt.maxScrollX = 0
        end

        -- 限制滚动值在有效范围
        self.dt.scrollY = math_min(self.dt.maxScrollY, math_max(0, self.dt.scrollY))
        self.dt.scrollX = math_min(self.dt.maxScrollX, math_max(0, self.dt.scrollX))

        -- 滚动插值
        self.dt.scrollPosY = self.dt.scrollPosY + (self.dt.scrollY - self.dt.scrollPosY) * 0.3
        if math.abs(self.dt.scrollPosY - self.dt.scrollY) < 0.5 then
            self.dt.scrollPosY = self.dt.scrollY
        end
        self.dt.scrollPosX = self.dt.scrollPosX + (self.dt.scrollX - self.dt.scrollPosX) * 0.3
        if math.abs(self.dt.scrollPosX - self.dt.scrollX) < 0.5 then
            self.dt.scrollPosX = self.dt.scrollX
        end

        -- 自动滚动使光标可见
        if self.dt.isFocused and #self.dt.textLines > 0 then
            local caretY = self.dt.caretLine * lineHeight
            if caretY < self.dt.scrollY then
                self.dt.scrollY = caretY
            elseif caretY + lineHeight > self.dt.scrollY + textH then
                self.dt.scrollY = math_max(0, caretY + lineHeight - textH)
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

        if self.dt.isFocused and self.dt.bgImage then
            dxDrawImage(x, y, w, h, self.dt.bgImage, 0, 0, 0, tocolor(255, 255, 255, 255), self.dt.postGUI)
        elseif not self.dt.isFocused and self.dt.bgImageBlur then
            dxDrawImage(x, y, w, h, self.dt.bgImageBlur, 0, 0, 0, tocolor(255, 255, 255, 255), self.dt.postGUI)
        end

        -- 2. 获取文本区域
        local textTop, textW, textH = self:_getTextArea()
        if textW <= 0 or textH <= 0 then return end

        local textLeft = x + self:_getTextAreaLeft()
        local lineHeight = self.dt.lineHeight
        if lineHeight <= 0 then return end

        -- 3. 裁剪区域
        local clipL = textLeft
        local clipR = textLeft + textW
        local clipT = y + self.dt.paddingTop
        local clipB = clipT + textH

        -- 4. 应用全局透明度到文本颜色
        local textColor = self.dt.textColor
        local tr = getR(textColor)
        local tg = getG(textColor)
        local tb = getB(textColor)
        local ta = math.floor(getA(textColor) * self.dt.transparent)
        textColor = tocolor(tr, tg, tb, ta)

        -- 5. 占位符 (文本为空且占位符有内容)
        local isPlaceholder = false
        if #self.dt.text == 0 and #self.dt.placeHolder > 0 then
            isPlaceholder = true
        end

        if isPlaceholder then
            local phColor = self.dt.placeHolderColor
            local pr = getR(phColor); local pg = getG(phColor); local pb = getB(phColor)
            local pa = math.floor(getA(phColor) * self.dt.transparent)
            phColor = tocolor(pr, pg, pb, pa)

            dxDrawText(
                self.dt.placeHolder,
                clipL, clipT, clipR, clipB,
                phColor,
                self.dt.textScaleX, self.dt.textScaleY,
                self.dt.font,
                "left", "top",
                true, false, false, false,
                0, 0, 0, self.dt.postGUI
            )
        else
            -- 5. 计算可见行范围
            local scrollY = self.dt.scrollPosY
            local scrollX = self.dt.scrollPosX
            local firstVisibleLine = math.floor(scrollY / lineHeight)
            local visibleLines = math.ceil(textH / lineHeight) + 1
            local lastVisibleLine = math_min(firstVisibleLine + visibleLines, #self.dt.textLines - 1)
            firstVisibleLine = math_max(0, firstVisibleLine)
            lastVisibleLine = math_min(lastVisibleLine, #self.dt.textLines - 1)

            -- 6. 获取选择范围
            local sel = self:_getOrderedSelection()

            -- 7. 绘制行号背景 (如果启用)
            if self.dt.showLineNumbers then
                local lnBgColor = tocolor(30, 30, 30, 255)
                dxDrawRectangle(x + self.dt.paddingLeft, clipT, self.dt.lineNumberWidth - 2, textH, lnBgColor, self.dt.postGUI)
            end

            -- 8. 逐行渲染
            for lineIdx = firstVisibleLine, lastVisibleLine do
                local lineText = self:_getDisplayLineText(lineIdx)
                local lineY = clipT + lineIdx * lineHeight - scrollY

                -- 跳过完全不可见的行
                if lineY + lineHeight < clipT or lineY > clipB then
                    -- 不做任何事，继续下一行
                else
                    -- 8a. 绘制行号
                    if self.dt.showLineNumbers then
                        local lnText = tostring(lineIdx + 1)
                        local lnW = dxGetTextWidth(lnText, 0.8, self.dt.font)
                        local lnX = x + self.dt.paddingLeft + self.dt.lineNumberWidth - lnW - 5
                        local lnColor = self.dt.lineNumberColor
                        dxDrawText(
                            lnText,
                            lnX, lineY, lnX + lnW + 5, lineY + lineHeight,
                            lnColor,
                            0.8, 0.8,
                            self.dt.font,
                            "right", "top",
                            false, false, false, false,
                            0, 0, 0, self.dt.postGUI
                        )
                    end

                    -- 8b. 绘制选择高亮
                    if sel and lineIdx >= sel.startLine and lineIdx <= sel.endLine then
                        local selColor = self.dt.isFocused and self.dt.selectColor or self.dt.selectColorBlur
                        local selStartX, selEndX

                        if lineIdx == sel.startLine then
                            selStartX = self:_getCaretX(lineText, sel.startChar)
                        else
                            selStartX = 0
                        end

                        if lineIdx == sel.endLine then
                            selEndX = self:_getCaretX(lineText, sel.endChar)
                        else
                            selEndX = #lineText > 0 and dxGetTextWidth(lineText, self.dt.textScaleX, self.dt.font) or 0
                        end

                        local hlX = clipL + selStartX - scrollX
                        local hlW = (clipL + selEndX - scrollX) - hlX
                        hlX = math_max(clipL, hlX)
                        hlW = math_min(clipR - hlX, hlW)
                        if hlW > 0 then
                            dxDrawRectangle(hlX, lineY, hlW, lineHeight, selColor, self.dt.postGUI)
                        end
                    end

                    -- 8c. 绘制文本行
                    if #lineText > 0 then
                        local drawX = clipL - scrollX
                        dxDrawText(
                            lineText,
                            drawX, lineY,
                            drawX + 99999, lineY + lineHeight,
                            textColor,
                            self.dt.textScaleX, self.dt.textScaleY,
                            self.dt.font,
                            self.dt.hAlign, "top",
                            true, false, false, false,
                            0, 0, 0, self.dt.postGUI
                        )
                    end

                    -- 8d. 绘制光标
                    if self.dt.isFocused and self.dt.caretShow and lineIdx == self.dt.caretLine then
                        local caretX = self:_getCaretX(lineText, self.dt.caretChar) - scrollX
                        local absCaretX = clipL + caretX

                        if absCaretX >= clipL - 1 and absCaretX <= clipR + 1 then
                            local caretColor = self.dt.caretColor
                            local cr = getR(caretColor); local cg = getG(caretColor); local cb = getB(caretColor)
                            local ca = math.floor(getA(caretColor) * self.dt.transparent)
                            caretColor = tocolor(cr, cg, cb, ca)

                            local caretH = lineHeight * 0.9
                            local caretY = lineY + lineHeight * 0.05

                            dxDrawRectangle(
                                absCaretX, caretY,
                                self.dt.caretThick, caretH,
                                caretColor, self.dt.postGUI
                            )
                        end
                    end
                end
            end
        end

        -- 9. 滚动条指示器 (简化版 - 在右侧绘制滚动位置指示)
        if self.dt.maxScrollY > 0 then
            local scrollBarW = 4
            local scrollBarX = x + w - scrollBarW - 2
            local scrollRatio = self.dt.maxScrollY > 0 and (self.dt.scrollPosY / self.dt.maxScrollY) or 0
            local viewRatio = textH / (textH + self.dt.maxScrollY)
            local thumbH = math_max(20, textH * viewRatio)
            local thumbY = clipT + (textH - thumbH) * scrollRatio

            -- 滚动条轨道
            dxDrawRectangle(scrollBarX, clipT, scrollBarW, textH, tocolor(80, 80, 80, 100), self.dt.postGUI)
            -- 滚动条滑块
            dxDrawRectangle(scrollBarX, thumbY, scrollBarW, thumbH, tocolor(150, 150, 150, 180), self.dt.postGUI)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
公共 API - 文本操作
================================================================================
]]
    setText = function(self, text)
        if type(text) ~= "string" then return false end
        self.dt.text = text
        self.dt.textLines = self:_splitIntoLines(text)
        self:_rebuildLines()
        self.dt.caretLine = 0
        self.dt.caretChar = 0
        self:_clearSelection()
        self.dt.scrollY = 0
        self.dt.scrollX = 0
        self.dt.scrollPosY = 0
        self.dt.scrollPosX = 0
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
        return true
    end,

    getText = function(self)
        return self.dt.text
    end,

    getTextLines = function(self)
        return self.dt.textLines
    end,

    getLineCount = function(self)
        return #self.dt.textLines
    end,

--[[
================================================================================
公共 API - 光标
================================================================================
]]
    setCaretPosition = function(self, lineIndex, charIndex)
        self.dt.caretLine = math_min(math_max(lineIndex or 0, 0), math_max(0, #self.dt.textLines - 1))
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        self.dt.caretChar = math_min(math_max(charIndex or 0, 0), #lineText)
        self:_clearSelection()
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:markDirty()
        return true
    end,

    getCaretPosition = function(self)
        return self.dt.caretLine, self.dt.caretChar
    end,

--[[
================================================================================
公共 API - 选择
================================================================================
]]
    getSelectedText = function(self)
        local sel = self:_getOrderedSelection()
        if not sel then return "" end

        local parts = {}
        if sel.startLine == sel.endLine then
            local line = self:_getRawLineText(sel.startLine)
            return utf8Sub(line, sel.startChar + 1, sel.endChar)
        else
            -- 第一行 (从选择起始到行尾)
            local line = self:_getRawLineText(sel.startLine)
            table.insert(parts, utf8Sub(line, sel.startChar + 1, -1))

            -- 中间行
            for i = sel.startLine + 1, sel.endLine - 1 do
                table.insert(parts, "\n")
                table.insert(parts, self:_getRawLineText(i))
            end

            -- 最后一行
            table.insert(parts, "\n")
            line = self:_getRawLineText(sel.endLine)
            table.insert(parts, utf8Sub(line, 1, sel.endChar))
        end

        return table.concat(parts)
    end,

    clearSelection = function(self)
        self:_clearSelection()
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

    setReadOnly = function(self, readOnly)
        self.dt.readOnly = readOnly and true or false
        return true
    end,

    getReadOnly = function(self)
        return self.dt.readOnly
    end,

    setMaxLength = function(self, maxLen)
        self.dt.maxLength = math_max(0, maxLen or 1048576)
        return true
    end,

    getMaxLength = function(self)
        return self.dt.maxLength
    end,

    setWordWrap = function(self, mode)
        -- mode: false, 1 (char), 2 (word)
        self.dt.wordWrap = mode
        self:_rebuildLines()
        self:_clampCaret()
        self:markDirty()
        return true
    end,

    getWordWrap = function(self)
        return self.dt.wordWrap
    end,

    setPlaceHolder = function(self, text)
        self.dt.placeHolder = text or ""
        self:markDirty()
        return true
    end,

    getPlaceHolder = function(self)
        return self.dt.placeHolder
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
        self:_rebuildLines()
        self:markDirty()
        return true
    end,

    getTextScale = function(self)
        return self.dt.textScaleX, self.dt.textScaleY
    end,

--[[
================================================================================
公共 API - 行号
================================================================================
]]
    setShowLineNumbers = function(self, show)
        self.dt.showLineNumbers = show and true or false
        self:_rebuildLines()
        self:markDirty()
        return true
    end,

    getShowLineNumbers = function(self)
        return self.dt.showLineNumbers
    end,

    setLineNumberColor = function(self, color)
        self.dt.lineNumberColor = color
        self:markDirty()
        return true
    end,

    getLineNumberColor = function(self)
        return self.dt.lineNumberColor
    end,

--[[
================================================================================
公共 API - 滚动
================================================================================
]]
    setScrollPosition = function(self, scrollX, scrollY)
        if scrollX then
            self.dt.scrollX = math_max(0, scrollX)
        end
        if scrollY then
            self.dt.scrollY = math_max(0, scrollY)
        end
        self:markDirty()
        return true
    end,

    getScrollPosition = function(self)
        return self.dt.scrollX, self.dt.scrollY
    end,

    scrollToCaret = function(self)
        if #self.dt.textLines == 0 then return end
        local lineHeight = self.dt.lineHeight
        local _, _, textH = self:_getTextArea()
        local caretY = self.dt.caretLine * lineHeight

        -- 垂直滚动使光标可见
        if caretY < self.dt.scrollY then
            self.dt.scrollY = caretY
        elseif caretY + lineHeight > self.dt.scrollY + textH then
            self.dt.scrollY = math_max(0, caretY + lineHeight - textH)
        end

        -- 水平滚动使光标可见
        local lineText = self:_getDisplayLineText(self.dt.caretLine)
        local caretX = self:_getCaretX(lineText, self.dt.caretChar)
        local _, textW, _ = self:_getTextArea()
        if caretX < self.dt.scrollX then
            self.dt.scrollX = caretX
        elseif caretX > self.dt.scrollX + textW then
            self.dt.scrollX = caretX - textW
        end

        self:markDirty()
        return true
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
公共 API - 音效
================================================================================
]]
    setTypingSound = function(self, soundPath)
        self.dt.typingSound = soundPath
        return true
    end,

    getTypingSound = function(self)
        return self.dt.typingSound
    end,

--[[
================================================================================
公共 API - 背景
================================================================================
]]
    setBGColor = function(self, color, blurColor)
        self.dt.bgColor = color
        if blurColor then self.dt.bgColorBlur = blurColor end
        self:markDirty()
        return true
    end,

    getBGColor = function(self)
        return self.dt.bgColor, self.dt.bgColorBlur
    end,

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
        self:_rebuildLines()
        self:markDirty()
        return true
    end,

    getPadding = function(self)
        return self.dt.paddingLeft, self.dt.paddingTop, self.dt.paddingRight, self.dt.paddingBottom
    end,

--[[
================================================================================
公共 API - 行操作
================================================================================
]]
    getLineText = function(self, lineIndex)
        if lineIndex < 0 or lineIndex >= #self.dt.textLines then return "" end
        return self:_getRawLineText(lineIndex)
    end,

    -- 在当前光标位置插入文本
    insertText = function(self, text)
        if self.dt.readOnly then return false end
        if not text or type(text) ~= "string" then return false end
        if self:_hasSelection() then self:_deleteSelection() end
        self:_pushUndo()
        -- 处理带换行的文本
        local lines = self:_splitIntoLines(text)
        if #lines == 1 then
            self:_insertText(lines[1])
        else
            self:_insertMultiLineText(lines)
            self:_syncTextFromLines()
            self:_rebuildLines()
            self:_clampCaret()
        end
        self.dt.redoHistory = {}
        self.dt.caretShow = true
        self.dt.caretLastBlink = getTickCount()
        self:triggerEvent("onDgsTextChange", self.dt.text)
        self:markDirty()
        return true
    end,
}

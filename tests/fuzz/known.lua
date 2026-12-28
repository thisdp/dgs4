-- Only normalize a behavior explained in 事件属性对比.md. Unknown values stay visible.
local M = {
    dgs3GetterValues = {
        dgsScrollBarGetCursorLength = "DGS3 返回 multiplier，而非 SetCursorLength 写入的 cursorLength。",
    },
    dgs3Getters = {
        dgsGetSide = "3.523 的 meta 仍导出，Lua 实现已删；DGS4 按 3.519 做兼容。",
        dgsGetDxGUINoParent = "3.523 的 meta 残留导出，Lua 实现已删。",
        dgsScrollBarGetCursorWidth = "DGS3 getter 检查没有定义的 width。",
        dgsScrollBarGetTroughWidth = "DGS3 把二元数组当作 [0] 起、将数值当 relative 标志。",
        dgsScrollBarGetArrowSize = "DGS3 把二元数组当作 [0] 起、将数值当 relative 标志。",
        dgsScrollBarGetTroughClickAction = "DGS3 形参 scb，函数体读未定义的 scrollbar。",
    },
    cursor = "DGS4 在进入时当帧更新光标类型；DGS3 晚一帧（审查确认，事件顺序 6）。",
    gridOldColumn = "GridListSelect 第四参 DGS3 为旧选中集合，DGS4 为旧列号（审查确认）。",
    dropExtra = "Drop 的 x/y/来源是 DGS4 加在 data 后面的参数（审查确认）。",
    pasteExtra = "Paste 的 mime 是 DGS4 加在 data/kind 后面的参数（审查确认）。",
    windowCloseButton = "窗口拉边时 DGS4 会额外发内部关闭按钮的 PositionChange（审查确认）。",
    comboScrollbar = "属性审查 b813247 已接受 Combo 的额外滚动条，只归一已验证的内部生命周期序列。",
    dgs3LayerHole = "DGS3 先夹层索引再移除元素，插入空洞；渲染及滚动面板遍历空槽时报错。参见 cases/。",
    dgs3Visibility = "DGS3 dgsSetParent 不更新 visibleInherited；DGS4 按新父链立即计算可见性。",
    renderPhase = "DGS3 与 DGS4 在拖动中 Render 相对 PositionChange 的帧内位置不同；仍比较 Render 次数。",

    -- 只看公开元素：内部零件的层级、个数和事件不保证和 dgs3 一样
    skipGetters = {
        dgsGetCurrentLayerIndex = "dgs3 把滚动面板的内部滚动条也排进根层级，序号会多占。",
        dgsGetElementsInLayer = "同上。",
        dgsGetChild = "dgs3 的列表、文本框把内部滚动条算作子元素。",
        dgsGetChildren = "同上。",
    },
    skipGetter = {              -- 键是 类型:函数 或 函数
        dgsGetCustomCursorType = "dgs3 晚一帧。",
        dgsGetMouseLeaveGUI = "拖动时 dgs4 不换鼠标下的元素（审查确认）。",
        ["SwitchButton:dgsGetText"] = "dgs3 的开关没有 text，返回空；dgs4 返回打开时的文字。",
        ["ComboBox:dgsGetText"] = "dgs3 没有 text；dgs4 返回框里显示的文字。",
        ["Memo:dgsGetProperty {\"text\"}"] = "dgs3 给的是内部的行表。",
        ["SwitchButton:dgsGetProperty {\"text\"}"] = "同 dgsGetText。",
        ["ComboBox:dgsGetProperty {\"text\"}"] = "同 dgsGetText。",
        dgsMemoGetCaretStyle = "dgs3 没有默认值。",
        dgsMemoGetLineLength = "dgs3 返回的是像素宽度，不是字数。",
        dgsGridListGetColumnTextSize = "dgs3 没设过时返回空，dgs4 返回实际用的大小。",
        dgsGridListGetItemTextSize = "同上。",
        dgsGridListGetItemTextOffset = "同上。",
        dgsGridListGetPreselectedItem = "盖在表格上的控件挡不住 dgs3 的行高亮；场景 hidefocus 等单独对比。",
        dgsGridListGetEnterColumn = "同上。",
        dgsScrollPaneGetViewOffset = "dgs3 横竖用反了。",
    },
    nothing = { ["()"] = true, ["(nil)"] = true, ["(false)"] = true },      -- 没有返回值、nil、false 都算“没有”

    tabOrder = "按 Tab 时 EditPreSwitch/Focus/Switched 顺序有意不同；需要精确场景才能归一。",
    paneScrollbarFocus = "点滚动面板内置滚动条时，DGS3 焦点事件来自滚动条，DGS4 来自面板；按所属面板归一。",
    paneRestack = "滚动面板 changeOrder=false；DGS3 提升子控件时仍带动面板。计划显式只提升子控件。",
    idleScrollbar = "点独立滚动条滑块、位置没变，只有 DGS3 也发 Scroll；仍比真实的滚动。",
    negativeSize = "DGS3 反画负尺寸窗口和图片；5107 证明进度条也反画。计划不生成这些负尺寸。",
    shorterEdit = "5131：用短字替换输入框内容时，DGS3 保留旧负 showPos，DGS4 重新夹到可显示范围。仅记录画面原因，不跳过文本比较。",
    gridEase = "5185：同一滚动百分比的短期插值不同，停稳以后都选第 3 行；不屏蔽点选事件。",

    cancellation = "两版取消时的区别有意保留；生成器不安装取消处理函数。",
}
function M.combo(a, b, order, event)
    local x,y = a[event],b[event]
    if not x or not y or #x~=3 or #y~=4 then return end
    local matches
    if event=="onDgsCreate" then
        matches = x[1]:match("^dgs%-dxcombobox%-Box@ComboBox%(")
            and x[2]:match("^dgs%-dxscrollbar@ComboBox%(")
            and y[3]==x[1] and y[1]==x[2] and y[2]==x[2] and y[4]==x[3]
    else
        matches = x[2]=="dgs-dxcombobox-Box()" and x[3]=="dgs-dxscrollbar()"
            and y[1]==x[1] and y[2]==x[2] and y[3]==x[3] and y[4]==x[3]
    end
    if not matches then return end
    -- 不隐藏非连续的跨事件顺序差异。
    for i=1,#order-3 do
        if order[i]==event and order[i+1]==event and order[i+2]==event and order[i+3]==event then
            table.remove(order,i)
            b[event]=x
            return
        end
    end
end
-- 只有 dgs3 报错：它自己的错，后面的状态都不可信，这个种子就比到这里
function M.dgs3OnlyError(errors)
    return #errors > 0
end
-- 从这一步开始不同是已知的，而且会一直不同下去：返回要跟着停比的键（Lua 模式）。
-- 停过比的种子也不比画面。
local PANE = "^get:ScrollPane:dgsScrollPaneGet%a*ScrollPosition"
local LIST = "^get:GridList:dgsGridListGet%a*ScrollPosition"
function M.mute(key, action, left, right, reparented, dragged)
    -- dgs3 换上级时不重算“继承来的”可见和可用
    if reparented and key:match("^get:%a+:dgsGetVisible") or reparented and key:match("^get:%a+:dgsGetEnabled") then return { key } end
    -- dgs3 滚轮会穿过盖在上面、自己不能滚的控件（比如标签），滚到下面那个
    if action == "wheel" and right == "" and key:match("^event:") then
        return { "Scroll", "^event:onDgsSelectorSelect$", "^get:Selector:", "^event:onDgsComboBoxSelect$", "^get:ComboBox:", "dgsGetPosition {false, true}$" }
    end
    if action == "wheel" and key == "get:global:dgsGetFocusedGUI" then
        return { key, "^event:onDgsFocus$", "^event:onDgsBlur$", "^event:onDgsKey$" }
    end
    if action == "wheel" and key:match("ScrollPosition") then return { "Scroll", "dgsGetPosition {false, true}$" } end
    if key == "event:onDgsGridListItemDoubleClick" and right == "" then return { key } end      -- dgs3 双击空表格也发
    if key == "get:Memo:dgsMemoGetScrollPosition" or key == "get:Memo:dgsMemoGetHorizontalScrollPosition" then return { key } end
    if action == "drag" and key == "get:SwitchButton:dgsSwitchButtonGetState" then return { key, "^event:onDgsSwitchButtonStateChange$" } end
    if action == "drag" and key == "get:global:dgsGetMouseEnterGUI" then return { key } end
    -- 内容变长变短时 dgs4 停在原来看的地方，dgs3 保持百分比
    if key:match(PANE) and action ~= "wheel" and action ~= "click" and action ~= "drag" then return { PANE } end
    -- 没有滚动条的表格，dgs3 滚轮也会改看不见的滚动位置
    if action == "wheel" and (key:match(LIST) or key == "event:onDgsElementScroll") and (right == "" or right:match("^%(0")) then
        return { LIST, "^event:onDgsElementScroll$" }
    end
    -- 点表头或空白处：dgs3 选中第 -1 行，dgs4 点表头不改选中的行
    if (action == "click" or action == "drag") and (key:match("GridListGetSelected") or key == "event:onDgsGridListSelect")
        and ((left .. right):match("%-1") or key:match("Count$")) then
        return { "GridListGetSelected", "^event:onDgsGridListSelect$" }
    end
    -- 表格按 Home、End：dgs4 选第一行、最后一行，dgs3 没有
    if action == "press" and (key:match("GridList") or key == "event:onDgsElementScroll" and left == "") then
        return { "GridList", "^event:onDgsElementScroll$" }
    end
    -- 在第一行按上、最后一行按下：dgs4 到行首、行尾，dgs3 不动
    if action == "press" and key == "get:Memo:dgsMemoGetCaretPosition" then return { "^get:Memo:", "^event:onDgsTextChange$" } end
    -- 表格比表头窄时，dgs3 的列宽是负数
    if key:match("GetColumnWidth") and left:match("^%(%-") then return { key } end
    if key == "get:ScrollBar:dgsScrollBarGetScrollPosition" and action == "click" and right:match("^%(1%.") then return { key, "^event:onDgsElementScroll$" } end    -- 正好点在滑块边上
    if key == "event:onDgsComboBoxStateChange" and action == "call" and left == "" then return { key } end      -- 藏起来的下拉框：dgs4 会收起
    -- 选择器只在按下时换；拖出去再松手，dgs3 不算点了
    if action == "drag" and (key == "event:onDgsSelectorSelect" or key:match("^get:Selector:")) then return { "^event:onDgsSelectorSelect$", "^get:Selector:" } end
    -- 整段设文字：dgs4 光标和画面都留在原位，dgs3 放到最后（thisdp 定的）
    if action == "call" and key == "get:Memo:dgsMemoGetCaretPosition" then return { "^get:Memo:", "^event:onDgsElementScroll$" } end
    if action == "call" and key:match("^get:Memo:dgsMemoGet%a*ScrollPosition") then return { "^get:Memo:dgsMemoGet%a*ScrollPosition", "^event:onDgsElementScroll$" } end
    -- 从文本框拖出去选字：dgs3 出了框就不再跟
    if dragged and key:match("^get:Memo:") then return { "^get:Memo:", "^event:onDgsTextChange$" } end
    -- 点在文字下面的空白处：dgs3 把光标放到行首，dgs4 放到最后一行的末尾
    if (action == "click" or action == "drag") and key == "get:Memo:dgsMemoGetCaretPosition" then return { "^get:Memo:", "^event:onDgsTextChange$" } end
    -- 输入框：差一个字是点在两个字正中间时的取整；拖选时鼠标移出框外，dgs3 不再跟；
    -- 有选区时按左右键，dgs3 从光标走一格，dgs4 收到选区的一端
    if (key:match("^get:Edit:") or key == "event:onDgsTextChange") and (dragged or action == "press" or action == "click"
        and math.abs((tonumber(left:match("%d+")) or 99) - (tonumber(right:match("%d+")) or -99)) == 1) then
        return { "^get:Edit:", "^event:onDgsTextChange$" }
    end
end
function M.eventSource(name, src, pane, kind, args, context, version)
    if pane and (name == "onDgsFocus" or name == "onDgsBlur") then
        return pane
    end
    if name == "onDgsElementScroll" and kind == "ScrollBar" and version == 3
        and (context == "click" or context == "drag") and type(args[2]) == "number" and args[2] == args[3]
        and type(args[4]) == "number" and args[4] == args[5] then
        return nil
    end
    return src
end
function M.event(name, src, args, context, target)
    if name == "onDgsCursorTypeChange" then return false end
    -- 停留、移动的次数差一帧；场景 events_* 里有精确的对比
    if name == "onDgsMouseHover" or name == "onDgsMouseMove" or name == "onDgsMouseStay" then return false end
    -- 创建过程中 dgs3 会先发一遍位置、大小、文字变化
    if context == "create" and (name == "onDgsPositionChange" or name == "onDgsSizeChange" or name == "onDgsTextChange") then return false end
    -- dgs3 换上级时，按比例定的位置和大小即使没变也会发一遍
    if context == "parent" and (name == "onDgsPositionChange" or name == "onDgsSizeChange") then return false end
    if name == "onDgsPositionChange" or name == "onDgsSizeChange" then args.n = math.min(args.n, 2) end     -- 上级改过大小后，dgs3 的比例值是旧的
    -- 里面按比例定大小的子元素：dgs3 当场发，dgs4 下一帧排版时发
    if (name == "onDgsPositionChange" or name == "onDgsSizeChange") and not (context == "call" and src == target) then return false end
    -- 按 Tab：dgs3 先换焦点再发给新的输入框，dgs4 发给按键时有焦点的那个。改字时 dgs3 先发 TextChange 再发 Key，所以按键不比次序
    if context == "press" and name == "onDgsKey" and args[1] == "tab" then return false end
    if context == "wheel" and name == "onDgsKey" then return false end      -- 滚轮：dgs3 先换焦点再发
    if name == "onDgsGridListHover" then return false end      -- 见 dgsGridListGetPreselectedItem
    -- dgs3 滚轮会穿过盖在上面、自己不能滚的控件，滚到下面那个
    if name == "onDgsMouseWheel" then args.n = math.min(args.n, 1) end
    -- dgs3 用 dgsSetText 时，“旧文字”给的其实是新文字
    if name == "onDgsTextChange" and context == "call" then args.n = 0 end
    -- 拖动时 dgs4 不换鼠标下的元素，拖进开关里松手也不切换（审查确认）
    if context == "drag" and (name == "onDgsMouseEnter" or name == "onDgsMouseLeave" or name == "onDgsSwitchButtonStateChange") then return false end
    while args.n > 0 and not args[args.n] do args.n = args.n - 1 end        -- 末尾的 false 和 nil 一样
    if not src:match("^E%d") and src ~= "root" and src ~= "dgs-root" then return false end     -- 内部零件自己的事件
    if name == "onDgsPositionChange" and context == "drag" and src == "dgs-dxbutton@Window" then return false end
    if name == "onDgsGridListSelect" and (type(args[4]) == "table" or type(args[4]) == "number") then
        args[4] = "@old-column"; args.n = math.max(4,args.n)
    elseif name == "onDgsDrop" and args.n == 4 then
        args[2],args[3],args[4],args.n = nil,nil,nil,1
    elseif name == "onDgsPaste" and args.n == 3 then
        args[3],args.n = nil,2
    end
    return true
end
return M

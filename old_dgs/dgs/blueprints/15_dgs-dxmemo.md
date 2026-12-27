# dgs-dxmemo 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxmemo`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxmemo`
**中文描述**: DGS 多行文本编辑框（备忘录）元素。支持多行文本输入/显示，具备自动换行(WordWrap)、滚动条、文本选择、撤销/重做、占位符、只读模式、打字音效等功能。内部使用行表结构管理文本，支持强换行和弱换行两种文本组织模式。

文本数据结构：
- **正常模式**: 每行为一个 table `{[-1]=宽度, [0]=文本, [1]=wordWrapMap}`
- **WordWrap 模式**: 每行为一个 table `{[-1]=宽度, [0]=文本, [1]={mapTable}}`，MapTable 中为弱换行的行

---

## 2. 创建函数

### dgsCreateMemo

**语法**:
```lua
element dgsCreateMemo(number x, number y, number width, number height [, string text = "", bool relative = false, element parent = nil, number textColor, number scaleX, number scaleY, material bgImage, number bgColor])
```

或使用表参数：
```lua
element dgsCreateMemo(table {
    x, y, width/w, height/h, text/txt, relative/rlt, parent/p,
    textColor, scaleX, scaleY, bgImage, bgColor
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标 |
| y | number | 是 | - | Y 坐标 |
| width/w | number | 是 | - | 宽度 |
| height/h | number | 是 | - | 高度 |
| text/txt | string | 否 | "" | 初始文本 |
| relative/rlt | bool | 否 | false | 是否相对坐标 |
| parent/p | element | 否 | nil | 父元素 |
| textColor | number | 否 | 样式值 | 文本颜色 |
| scaleX | number | 否 | 样式值 | 文本宽度缩放 |
| scaleY | number | 否 | 样式值 | 文本高度缩放 |
| bgImage | material | 否 | 样式值 | 背景图 |
| bgColor | number | 否 | 样式值 | 背景色 |

**返回值**: `element` - 新创建的 dgs-dxmemo 元素

> 创建时自动创建两个子滚动条（水平/垂直），初始隐藏。

---

## 3. 属性 Getter/Setter 函数

### 3.1 光标操作

#### dgsMemoSetCaretPosition / dgsMemoGetCaretPosition
```lua
bool dgsMemoSetCaretPosition(element memo, number/nil pos, number/nil line, bool doSelect, bool noSeekPosition)
number, number dgsMemoGetCaretPosition(element memo, bool detail)
```
设置/获取光标位置（字符索引，行号）。pos 为 nil 时移到行末，line 为 nil 时保持当前行。

#### dgsMemoMoveCaret
```lua
bool dgsMemoMoveCaret(element memo, number indexOffset, number lineOffset, bool noselect, bool noMoveLine)
```
移动光标。indexOffset=字符偏移, lineOffset=行偏移。

#### dgsMemoSetCaretStyle / dgsMemoGetCaretStyle
设置/获取光标样式（0=竖线, 1=下划线）。

### 3.2 文本操作

#### dgsMemoInsertText
```lua
bool dgsMemoInsertText(element memo, number index, number line, string text, bool noAffectCaret)
```
在指定位置插入文本。

#### dgsMemoAppendText
```lua
bool dgsMemoAppendText(element memo, string text, bool noAffectCaret)
```
在文本末尾追加内容。

#### dgsMemoDeleteText
```lua
bool dgsMemoDeleteText(element memo, number fromIndex, number fromLine, number toIndex, number toLine, bool noAffectCaret)
```
删除指定范围的文本。

#### dgsMemoClearText
```lua
bool dgsMemoClearText(element memo)
```
清空全部文本。重置为 `{{[-1]=0, [0]=""}}`。

#### dgsMemoGetPartOfText
```lua
string dgsMemoGetPartOfText(element memo, number cindex, number cline, number tindex, number tline, bool isDelete)
```
获取指定范围的文本，可选同时删除。

### 3.3 选区操作

#### dgsMemoSetSelectedArea / dgsMemoGetSelectedArea
```lua
bool dgsMemoSetSelectedArea(element memo, number fromIndex, number fromLine, number toIndex/number range, number toLine)
number, number, number, number dgsMemoGetSelectedArea(element memo)
```
设置/获取选中区域。返回 fromIndex, fromLine, toIndex, toLine。

### 3.4 行操作

#### dgsMemoGetLineCount
```lua
number dgsMemoGetLineCount(element memo, bool strongLineOnly)
```
获取行数。strongLineOnly=true 时只统计强换行行数，否则在 WordWrap 模式下统计弱换行行数。

#### dgsMemoGetLineLength
```lua
number/bool dgsMemoGetLineLength(element memo, number line)
```
获取指定行的宽度。

#### dgsMemoGetTextBoundingBox
```lua
number, number dgsMemoGetTextBoundingBox(element memo, bool excludePadding)
```
获取文本边界框（宽度，高度）。

### 3.5 模式控制

#### dgsMemoSetReadOnly / dgsMemoGetReadOnly
设置/获取只读模式。

#### dgsMemoSetMaxLength / dgsMemoGetMaxLength
设置/获取最大字符数。

#### dgsMemoSetWordWrapState / dgsMemoGetWordWrapState
```lua
bool dgsMemoSetWordWrapState(element memo, bool/number state)
bool dgsMemoGetWordWrapState(element memo)
```
设置/获取自动换行模式。state 可为 false(禁用)、1(按字符换行)、2(按单词换行)。

### 3.6 滚动条相关

#### dgsMemoGetScrollBar
```lua
table dgsMemoGetScrollBar(element memo)
```
获取两个子滚动条元素 `{verticalScrollBar, horizontalScrollBar}`。

#### dgsMemoSetScrollPosition / dgsMemoGetScrollPosition
设置/获取滚动位置（0-100）。

#### dgsMemoSetVerticalScrollPosition / dgsMemoGetVerticalScrollPosition
垂直滚动位置操作。

#### dgsMemoSetHorizontalScrollPosition / dgsMemoGetHorizontalScrollPosition
水平滚动位置操作。

#### dgsMemoSetScrollBarState / dgsMemoGetScrollBarState
设置/获取滚动条强制显示状态。

### 3.7 音效

#### dgsMemoSetTypingSound / dgsMemoGetTypingSound
#### dgsMemoSetTypingSoundVolume / dgsMemoGetTypingSoundVolume

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| allowCopy | `PArg.Bool` | 是否允许复制 |
| bgColor | `PArg.Color` | 背景色 |
| bgColorBlur | `PArg.Color` | 失焦时背景色 |
| bgImage | `PArg.Material/nil` | 背景图 |
| bgImageBlur | `PArg.Material/nil` | 失焦时背景图 |
| caretColor | `PArg.Color` | 光标颜色 |
| caretHeight | `PArg.Number` | 光标高度 |
| caretOffset | `PArg.Number` | 光标垂直偏移 |
| caretPos | `{PArg.Number, PArg.Number}` | 光标位置 {字符索引, 行号} |
| caretStyle | `PArg.Number` | 光标样式 |
| caretThick | `PArg.Number` | 光标厚度 |
| font | `PArg.Font + PArg.String` | 字体 |
| maxLength | `PArg.Number` | 最大字符数 |
| padding | `{PArg.Number, PArg.Number}` | 内边距 |
| placeHolder | `PArg.String` | 占位符文本 |
| placeHolderColor | `PArg.Color` | 占位符颜色 |
| placeHolderColorCoded | `PArg.Bool` | 占位符颜色编码 |
| placeHolderFont | `PArg.Font` | 占位符字体 |
| placeHolderIgnoreRenderTarget | `PArg.Bool` | 占位符忽略RT |
| placeHolderOffset | `{PArg.Number, PArg.Number}` | 占位符偏移 |
| placeHolderVisibleWhenFocus | `PArg.Bool` | 聚焦时显示占位符 |
| readOnly | `PArg.Bool` | 是否只读 |
| readOnlyCaretShow | `PArg.Bool` | 只读时显示光标 |
| scrollBarState | `{PArg.Bool/nil, PArg.Bool/nil}` | 滚动条强制状态 {垂直, 水平} |
| scrollBarAlignment | `{PArg.String, PArg.String}` | 滚动条对齐 |
| scrollBarThick | `PArg.Number` | 滚动条厚度 |
| scrollBarLength | 复合类型 | 滚动条滑块长度 |
| scrollSize | `PArg.Number` | 滚动速度 |
| selectColor | `PArg.Color` | 选中区域颜色 |
| selectColorBlur | `PArg.Color` | 失焦时选中区域颜色 |
| selectVisible | `PArg.Bool` | 是否显示选中高亮 |
| shadow | 复合类型 或 nil | 文本阴影 |
| textColor | `PArg.Color` | 文本颜色 |
| textSize | `{PArg.Number, PArg.Number}` | 文本尺寸 |
| typingSound | `PArg.String` | 打字音效路径 |
| typingSoundVolume | `PArg.Number` | 打字音效音量 |
| wordWrap | `PArg.Bool + PArg.Number` | 自动换行模式 |

---

## 5. 事件

- `onDgsTextChange` - 文本内容变化
- `onDgsFocus` / `onDgsBlur` - 聚焦/失焦
- `onDgsMouseClick` / `onDgsMouseMultiClick` - 点击/多击（双击选词、三击选行）
- `onDgsElementScroll` - 滚动（通过子滚动条触发）
- `onDgsKey` - 键盘输入

---

## 6. 状态机

### 6.1 WordWrap 模式切换
```
                wordWrap = true
    正常模式(StrongLine Only) ------> WordWrap模式(WeakLine Map)
       ^                                  |
       |        wordWrap = false          |
       +----------------------------------+
```

### 6.2 文本结构转换
- **正常模式**: 以 `splitChar("\r\n"/"\n")` 分割为行，每行为强换行
- **WordWrap模式**: 每个强换行行通过 `dgsMemoWordSplit` 拆分为弱换行行，存储在 `wordWrapMapText` 中

### 6.3 光标位置坐标系
- `caretPos = {index, line}` - 字符索引和强换行行号
- `selectFrom = {index, line}` - 选区起始位置
- WordWrap 模式下内部通过 `dgsMemoTransformStrongLineToWeakLine` / `dgsMemoTransfromWeakLineToStrongLine` 在两种坐标间转换

### 6.4 滚动条自动显示
- 垂直滚动条: 当文本行数超出可视区域时自动显示
- 水平滚动条: 当最大行宽超出可视区域宽度时自动显示（仅在非 WordWrap 模式下）
- `scrollBarState` 可强制设置 {true=显示, false=隐藏, nil=自动}

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/memo.lua` 第 1686 行。

### 7.1 GlobalMemo 机制
类似 Edit，使用全局 GUI Memo (`GlobalMemo`) 接收输入：
- 聚焦时 `dgsElementData[GlobalMemo].linkedDxMemo` 指向当前 memo
- 文本变化通过 `onClientGUIChanged` 中继

### 7.2 渲染流程：
1. **配置检查**: 如果 `configNextFrame` 为 true，调用 `configMemo()` 更新滚动条
2. **RT 检查**: 如果 `retrieveRT` 为 true，重建 RenderTarget
3. **聚焦检测**: 检查控制台/主菜单/聊天框输入状态
4. **WordWrap 分支**:
   - **WordWrap 模式**: 遍历 `wordWrapMapText` 弱换行表，逐个字符串渲染
   - **正常模式**: 遍历 `text` 表，按行渲染
5. **选中高亮**: 根据 `selectFrom` 和 `caretPos` 计算选中区域，绘制矩形高亮
6. **RT 渲染**: 先在内部 `bgRT` 上绘制文本，再回绘到主 RT
7. **占位符**: 文本为空时绘制占位符
8. **光标绘制**: 根据 `caretStyle` 和当前位置绘制光标

---

## 8. 样式属性（style.memo）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| bgColor | number | 背景色 |
| bgColorBlur | number | 失焦背景色 |
| bgImage | material | 背景图 |
| bgImageBlur | material | 失焦背景图 |
| textColor | number | 文本颜色 |
| textSize | `{number, number}` | 文本尺寸 |
| font | string | 字体 |
| caretStyle | number | 光标样式 |
| caretThick | number | 光标厚度 |
| caretOffset | number | 光标偏移 |
| caretColor | number | 光标颜色 |
| caretHeight | number | 光标高度 |
| scrollBarThick | number | 滚动条厚度 |
| padding | `{number, number}` | 内边距 |
| placeHolder | string | 占位符 |
| placeHolderColor | number | 占位符颜色 |
| placeHolderOffset | `{number, number}` | 占位符偏移 |
| placeHolderTextSize | `{number, number}` | 占位符文本尺寸 |
| placeHolderColorCoded | bool | 占位符颜色编码 |
| placeHolderIgnoreRenderTarget | bool | 占位符忽略RT |
| selectColor | number | 选中颜色 |
| selectColorBlur | number | 失焦选中颜色 |
| selectVisible | bool | 是否显示选中 |
| typingSound | string | 打字音效 |
| typingSoundVolume | number | 打字音效音量 |

---

## 9. 附加说明

- **wordArea**: 定义了字母/数字字符的 Unicode 字节范围（48-57 数字, 65-90 大写, 97-122 小写），用于 WordWrap 模式 2（按单词换行）的边界识别
- **WordWrap 重建**: `dgsMemoRebuildWordWrapMapTable` 在滚动条可见性发生变化时重建弱换行表
- **滚动条同步**: `syncScrollBars` 函数将 memo 的显示位置同步回滚动条位置
- **鼠标滚轮**: `dgsOnMouseScrollAction` 将滚轮事件转发到垂直滚动条

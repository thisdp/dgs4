# dgs-dxedit 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxedit`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxedit`
**中文描述**: DGS 单行文本输入框元素。支持光标定位、文本选择、撤销/重做、自动完成、占位符、密码掩码、只读模式、Tab 键切换、RTL（从右到左）文本检测、打字音效等功能。

编辑框内部使用全局 GUI Edit 元素接收键盘输入，通过 RenderTarget 实现文本缓存渲染以优化性能。

---

## 2. 创建函数

### dgsCreateEdit

**语法**:
```lua
element dgsCreateEdit(number x, number y, number width, number height [, string text = "", bool relative = false, element parent = nil, number textColor, number scaleX, number scaleY, material bgImage, number bgColor])
```

或使用表参数：
```lua
element dgsCreateEdit(table {
    x, y, width/w, height/h, text/txt, relative/rlt, parent/p,
    textColor, scaleX, scaleY, bgImage, bgColor
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标（relative 为 true 时必须介于 0-1 之间） |
| y | number | 是 | - | Y 坐标 |
| width/w | number | 是 | - | 宽度 |
| height/h | number | 是 | - | 高度 |
| text/txt | string | 否 | "" | 初始文本 |
| relative/rlt | bool | 否 | false | 是否相对坐标 |
| parent/p | element | 否 | nil | 父元素 |
| textColor | number | 否 | 样式值 | 文本颜色 |
| scaleX | number | 否 | 样式值 | 文本宽度缩放 |
| scaleY | number | 否 | 样式值 | 文本高度缩放 |
| bgImage | material | 否 | 样式值 | 背景图（聚焦状态） |
| bgColor | number | 否 | 样式值 | 背景色（聚焦状态） |

**返回值**: `element` - 新创建的 dgs-dxedit 元素

---

## 3. 属性 Getter/Setter 函数

### 3.1 光标操作

#### dgsEditSetCaretPosition / dgsEditGetCaretPosition
```lua
bool dgsEditSetCaretPosition(element edit, number/nil pos, bool doSelect)
number dgsEditGetCaretPosition(element edit)
```
设置/获取光标位置（字符索引）。pos 为 nil 时光标移到文本末尾。doSelect=true 时不改变选区起点。

#### dgsEditMoveCaret
```lua
bool dgsEditMoveCaret(element edit, number offset, bool selectText)
```
按偏移量移动光标。offset > 0 右移，< 0 左移。

#### dgsEditSetCaretStyle / dgsEditGetCaretStyle
设置/获取光标样式（0=竖线光标, 1=下划线光标）。

### 3.2 文本操作

#### dgsEditInsertText
```lua
bool dgsEditInsertText(element edit, number index, string text)
```
在指定位置插入文本。

#### dgsEditReplaceText
```lua
bool dgsEditReplaceText(element edit, number fromIndex, number toIndex, string text, bool noAffectCaret, number historyRecState)
```
替换指定范围的文本。

#### dgsEditDeleteText
```lua
string dgsEditDeleteText(element edit, number fromIndex, number toIndex, bool noAffectCaret, number historyRecState)
```
删除指定范围的文本，返回被删除的文本。

#### dgsEditClearText
```lua
bool dgsEditClearText(element edit)
```
清空全部文本。

#### dgsEditGetPartOfText
```lua
string dgsEditGetPartOfText(element edit, number fromIndex, number toIndex, bool delete)
```
获取指定范围的文本，可选同时删除。

### 3.3 模式和属性控制

#### dgsEditSetMasked / dgsEditGetMasked
设置/获取密码掩码模式。

#### dgsEditSetReadOnly / dgsEditGetReadOnly
设置/获取只读模式。

#### dgsEditSetMaxLength / dgsEditGetMaxLength
设置/获取最大字符数限制。

#### dgsEditSetTextFilter
```lua
bool dgsEditSetTextFilter(element edit, string filter)
```
设置文本过滤器（正则模式），匹配的字符将被自动移除。

#### dgsEditSetUnderlined / dgsEditGetUnderlined
设置/获取是否显示下划线。

### 3.4 对齐

#### dgsEditSetHorizontalAlign / dgsEditGetHorizontalAlign
#### dgsEditSetVerticalAlign / dgsEditGetVerticalAlign
#### dgsEditSetAlignment / dgsEditGetAlignment

### 3.5 占位符

#### dgsEditSetPlaceHolder / dgsEditGetPlaceHolder
设置/获取占位符文本（编辑框为空时显示）。

### 3.6 打字音效

#### dgsEditSetTypingSound / dgsEditGetTypingSound
设置/获取打字声音文件路径。

#### dgsEditSetTypingSoundVolume / dgsEditGetTypingSoundVolume
设置/获取打字声音音量。

### 3.7 自动完成

#### dgsEditAddAutoComplete
```lua
bool dgsEditAddAutoComplete(element edit, string/table str, bool isSensitive, bool isAdvanced)
```
添加自动完成候选项。

#### dgsEditSetAutoComplete
```lua
bool dgsEditSetAutoComplete(element edit, table acTable)
```
设置整个自动完成表。

#### dgsEditDeleteAutoComplete / dgsEditGetAutoComplete
删除/获取自动完成配置。

#### dgsEditAutoCompleteAddParameterFunction / dgsEditAutoCompleteRemoveParameterFunction
添加/移除高级自动完成的参数函数。

### 3.8 撤销/重做

```lua
bool dgsEditDoOpposite(element edit, bool isUndo)
```
执行撤销（isUndo=true）或重做（isUndo=false）操作。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| alignment | `{PArg.String, PArg.String}` | 文本对齐 |
| allowCopy | `PArg.Bool` | 是否允许复制 |
| autoCompleteSkip | `PArg.Bool` | 是否跳过自动完成 |
| bgColor | `PArg.Color` | 聚焦时背景色 |
| bgColorBlur | `PArg.Color` | 失焦时背景色 |
| bgImage | `PArg.Material/nil` | 聚焦时背景图 |
| bgImageBlur | `PArg.Material/nil` | 失焦时背景图 |
| caretColor | `PArg.Color` | 光标颜色 |
| caretHeight | `PArg.Number` | 光标高度（0到1，相对于字体高度） |
| caretOffset | `PArg.Number` | 光标垂直偏移 |
| caretStyle | `PArg.Number` | 光标样式：0=竖线, 1=下划线 |
| caretThick | `PArg.Number` | 光标厚度 |
| caretWidth | `{PArg.Number, PArg.Number, PArg.Bool}` | 光标宽度（用于样式1） |
| clearSelection | `PArg.Bool` | 聚焦时是否清除选区 |
| enableTabSwitch | `PArg.Bool` | 是否启用Tab键切换 |
| font | `PArg.Font + PArg.String` | 字体 |
| masked | `PArg.Bool` | 是否密码模式 |
| maskText | `PArg.String` | 掩码字符（默认来自样式） |
| maxLength | `PArg.Number` | 最大字符数（默认 0x3FFFFFFF） |
| padding | `{PArg.Number, PArg.Number}` | 内边距 |
| placeHolder | `PArg.String` | 占位符文本 |
| placeHolderColor | `PArg.Color` | 占位符颜色 |
| placeHolderColorCoded | `PArg.Bool` | 占位符是否颜色编码 |
| placeHolderFont | `PArg.Font` | 占位符字体 |
| placeHolderIgnoreRenderTarget | `PArg.Bool` | 占位符是否忽略 RT（直接在主 RT 上渲染） |
| placeHolderOffset | `{PArg.Number, PArg.Number}` | 占位符偏移 |
| placeHolderVisibleWhenFocus | `PArg.Bool` | 聚焦时是否仍显示占位符 |
| readOnly | `PArg.Bool` | 是否只读 |
| readOnlyCaretShow | `PArg.Bool` | 只读时是否显示光标 |
| rtlAutoDetect | `PArg.Bool` | 是否自动检测 RTL 文本 |
| selectColorBlur | `PArg.Color` | 失焦时选中颜色 |
| selectColor | `PArg.Color` | 聚焦时选中颜色 |
| shadow | 复合类型 或 nil | 文本阴影 |
| text | `PArg.Text` | 文本内容 |
| textColor | `PArg.Color` | 文本颜色 |
| textSize | `{PArg.Number, PArg.Number}` | 文本尺寸 |
| typingSound | `PArg.String` | 打字音效路径 |
| typingSoundVolume | `PArg.Number` | 打字音效音量 |

---

## 5. 事件

### 编辑框特有事件
- `onDgsEditAccepted` - 用户按下回车键时触发
- `onDgsEditSwitched` - Tab 键切换到另一个编辑框时触发
- `onDgsEditPreSwitch` - Tab 键切换前触发（可取消）
- `onDgsTextChange` - 文本内容发生变化时触发（参数：旧文本）

### 通用事件
- `onDgsFocus` / `onDgsBlur` - 聚焦/失焦
- `onDgsMouseClick` / `onDgsMouseMultiClick` - 点击/多击（用于文本选择）
- `onDgsKey` - 键盘输入

---

## 6. 状态机

### 6.1 聚焦状态
```
                点击编辑框/Tab切换
    失焦 -----> 聚焦（激活 GlobalEdit）
       ^              |
       |   失焦/点击他处 |
       +--------------+
```
聚焦时：
- 调用 `guiFocus(GlobalEdit)` 激活全局编辑框接收输入
- 显示光标
- 使用 `bgColor`/`bgImage`（聚焦样式）
- 重置 EditMemoTimer

### 6.2 光标状态
```
caretPos: 光标当前位置（字符索引）
selectFrom: 选区起始位置
```
- `caretPos == selectFrom`: 无选区，仅显示光标
- `caretPos != selectFrom`: 有选区，高亮显示选中文本

### 6.3 RTL 检测状态
- `rtlAutoDetect = true` 时，文本变化会自动检测是否包含阿拉伯字符
- 包含阿拉伯字符时设置 `rtl = true`，水平对齐自动翻转

### 6.4 自动完成状态
- `autoCompleteShow.result`: 当前的自动完成建议文本
- `autoCompleteCount`: 候选项总数
- `autoCompleteSkip`: 是否跳过自动完成

### 6.5 撤销/重做历史记录结构
```
undoHistory / redoHistory:
{
  {1, DeleteMode, Index, text},          -- 删除操作
  {2, AddMode, Index, Length},           -- 添加操作
  {3, ReplaceMode, Index, Length, Text},  -- 替换操作
  ...
}
```
- historyRecState: 1=undo, 2=redo, 3=redo产生的undo
- 连续单字符输入/删除会被合并为一条记录

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/edit.lua` 第 1371 行。

### 7.1 GlobalEdit 机制
- 整个 DGS 只有一个全局 GUI Edit (`GlobalEdit`)，所有 `dgs-dxedit` 共享
- 聚焦时 `dgsElementData[GlobalEdit].linkedDxEdit` 指向当前编辑框
- 文本变化通过 `onClientGUIChanged` 事件中继到 DGS 编辑框

### 7.2 渲染流程：
1. **RenderTarget 管理**: 检查是否需要重建 `bgRT`
2. **聚焦检测**: 检查 `isConsoleActive()`/`isMainMenuActive()`/`isChatBoxInputActive()`，若活跃则强制失焦
3. **背景绘制**: 根据聚焦状态选择 `bgColor`/`bgImage` 或 `bgColorBlur`/`bgImageBlur`
4. **渲染到 RT**:
   - 绘制选中区域高亮（`selectColor`/`selectColorBlur`）
   - 绘制下划线（可选）
   - 绘制占位符（如果文本为空且不聚焦/或设置了 visibleWhenFocus）
   - 绘制自动完成建议文本（半透明）
   - 绘制主文本
5. **RT 回绘**: 将 `bgRT` 渲染到主渲染目标
6. **光标绘制**: 根据 `caretStyle` 绘制不同样式的光标
   - caretStyle 0: 竖线光标，从 `selStartY` 到 `selEndY`
   - caretStyle 1: 下划线光标，在文本底部

---

## 8. 样式属性（style.edit）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| bgColor | number | 聚焦时背景色 |
| bgColorBlur | number | 失焦时背景色 |
| bgImage | material | 聚焦时背景图 |
| bgImageBlur | material | 失焦时背景图 |
| textColor | number | 文本颜色 |
| textSize | `{number, number}` | 文本尺寸 |
| font | string | 字体 |
| caretStyle | number | 光标样式 |
| caretThick | number | 光标厚度 |
| caretOffset | number | 光标偏移 |
| caretColor | number | 光标颜色 |
| caretHeight | number | 光标高度 |
| padding | `{number, number}` | 内边距 |
| maskText | string | 密码掩码字符 |
| placeHolder | string | 占位符文本 |
| placeHolderColor | number | 占位符颜色 |
| placeHolderOffset | `{number, number}` | 占位符偏移 |
| placeHolderTextSize | `{number, number}` | 占位符文本尺寸 |
| placeHolderColorCoded | bool | 占位符颜色编码 |
| placeHolderIgnoreRenderTarget | bool | 占位符忽略RT |
| selectColor | number | 选中颜色 |
| selectColorBlur | number | 失焦选中颜色 |
| typingSound | string | 打字音效 |
| typingSoundVolume | number | 打字音效音量 |

---

## 9. 附加说明

- **Tab 键切换**: `dgsEditCheckPreSwitch` 根据 `editCounts` 编号在兄弟编辑框中循环切换
- **鼠标多点检测**: `dgsEditCheckMultiClick` 处理双击选词、三击选整行
- **文本搜索**: `searchEditMousePosition` 使用二分查找快速定位鼠标点击位置的字符索引
- **RTL 支持**: RTL 模式下水平对齐自动翻转（left<->right）
- **历史记录合并**: 连续的同类型操作（如连续输入）会被合并为一条历史记录，确保撤销操作的合理性

# dgs-dxwindow 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxwindow`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxwindow`
**中文描述**: DGS 窗口元素。提供标题栏、背景图、可拖动、可调整大小等功能的窗口容器。内置关闭按钮，支持失焦时标题栏颜色切换、最小尺寸限制、子元素裁剪等。

窗口作为容器元素，拥有标题区域（titleHeight）和内容区域：
- **标题栏**: 显示窗口标题、标题图片、关闭按钮
- **内容区**: 子元素放置区域

---

## 2. 创建函数

### dgsCreateWindow

**语法**:
```lua
element dgsCreateWindow(number x, number y, number width, number height, string text [, bool relative = false, number textColor, number titleHeight, material titleImage, number titleColor, material image, number color, number borderSize, bool noCloseButton])
```

或使用表参数：
```lua
element dgsCreateWindow(table {
    x, y, width/w, height/h, text/txt, relative/rlt,
    textColor, titleHeight, titleImage, titleColor,
    image/img, color, borderSize, noCloseButton
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标 |
| y | number | 是 | - | Y 坐标 |
| width/w | number | 是 | - | 宽度 |
| height/h | number | 是 | - | 高度 |
| text/txt | string/table | 否 | "" | 窗口标题文本 |
| relative/rlt | bool | 否 | false | 是否相对坐标 |
| textColor | number | 否 | 样式值 | 标题文本颜色 |
| titleHeight | number | 否 | 样式值 | 标题栏高度 |
| titleImage | material | 否 | 样式值 | 标题栏背景图 |
| titleColor | number | 否 | 样式值 | 聚焦时标题栏颜色 |
| image/img | material | 否 | 样式值 | 窗口主体背景图 |
| color | number | 否 | 样式值 | 窗口主体背景色 |
| borderSize | number | 否 | 样式值 | 边框大小 |
| noCloseButton | bool | 否 | 样式值 | 是否不创建关闭按钮（nil=根据样式） |

**返回值**: `element` - 新创建的 dgs-dxwindow 元素

---

## 3. 属性 Getter/Setter 函数

### 3.1 关闭按钮相关

#### dgsWindowSetCloseButtonEnabled
```lua
bool dgsWindowSetCloseButtonEnabled(element window, bool enabled)
```
设置关闭按钮是否启用。启用时动态创建按钮，禁用时销毁按钮。

#### dgsWindowGetCloseButtonEnabled
```lua
bool dgsWindowGetCloseButtonEnabled(element window)
```
获取关闭按钮是否启用。

#### dgsWindowGetCloseButton
```lua
element/bool dgsWindowGetCloseButton(element window)
```
获取关闭按钮元素本身，不存在时返回 false。

#### dgsWindowSetCloseButtonSize
```lua
bool dgsWindowSetCloseButtonSize(element window, number width, number height, bool relative)
```
设置关闭按钮的尺寸。

#### dgsWindowGetCloseButtonSize
```lua
number, number dgsWindowGetCloseButtonSize(element window, bool relative)
```
获取关闭按钮的宽度和高度。

### 3.2 窗口行为相关

#### dgsWindowSetMovable
```lua
bool dgsWindowSetMovable(element window, bool movable)
```
设置窗口是否可拖动。

#### dgsWindowGetMovable
```lua
bool dgsWindowGetMovable(element window)
```
获取窗口是否可拖动。

#### dgsWindowSetSizable
```lua
bool dgsWindowSetSizable(element window, bool sizable)
```
设置窗口是否可调整大小。

#### dgsWindowGetSizable
```lua
bool dgsWindowGetSizable(element window)
```
获取窗口是否可调整大小。

### 3.3 窗口关闭

#### dgsCloseWindow
```lua
bool dgsCloseWindow(element window)
```
关闭窗口。触发 `onDgsWindowClose` 事件，若事件未被取消则销毁元素。

### 3.4 对齐相关

#### dgsWindowSetHorizontalAlign / dgsWindowGetHorizontalAlign
设置/获取标题文本的水平对齐方式。

#### dgsWindowSetVerticalAlign / dgsWindowGetVerticalAlign
设置/获取标题文本的垂直对齐方式。

### 3.5 文本测量相关

#### dgsWindowGetTextExtent
```lua
number dgsWindowGetTextExtent(element window)
```
获取标题文本宽度。

#### dgsWindowGetFontHeight
```lua
number dgsWindowGetFontHeight(element window)
```
获取标题字体高度。

#### dgsWindowGetTextSize
```lua
number, number dgsWindowGetTextSize(element window)
```
获取标题文本完整尺寸。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| alignment | `{PArg.String, PArg.String}` | 标题文本对齐 {水平, 垂直} |
| borderSize | `PArg.Number` | 边框宽度 |
| clip | `PArg.Bool` | 是否裁剪子元素（默认 true） |
| color | `PArg.Color` | 窗口主体背景色 |
| colorCoded | `PArg.Bool` | 标题文本是否颜色编码 |
| font | `PArg.Font + PArg.String` | 标题字体 |
| ignoreTitle | `PArg.Bool` | 是否忽略标题栏区域（子元素可覆盖标题栏） |
| image | `PArg.Material/nil` | 窗口主体背景图 |
| minSize | `{PArg.Number, PArg.Number}` | 最小尺寸 {宽, 高}，默认 {60, 60} |
| movable | `PArg.Bool` | 是否可拖动（默认 true） |
| closeButtonEnabled | `PArg.Bool` | 关闭按钮是否启用 |
| sizable | `PArg.Bool` | 是否可调整大小（默认 true） |
| shadow | `{PArg.Number, PArg.Number, PArg.Color, PArg.Bool/nil}` 或 nil | 标题文本阴影 |
| text | `PArg.Text` | 窗口标题 |
| textOffset | `{PArg.Number, PArg.Number, PArg.Bool/nil}` 或 nil | 标题文本偏移 |
| textColor | `PArg.Color` | 标题文本颜色 |
| textSize | `{PArg.Number, PArg.Number}` | 标题文本缩放 |
| titleColor | `PArg.Color` | 聚焦时标题栏颜色 |
| titleColorBlur | `PArg.Color` | 失焦时标题栏颜色（默认使用 titleColor） |
| titleHeight | `PArg.Number` | 标题栏高度 |
| titleImage | `PArg.Material/nil` | 标题栏背景图 |
| wordBreak | `PArg.Bool` | 标题文本是否自动换行 |

---

## 5. 事件

- `onDgsWindowClose` - 窗口关闭时触发（dgsCloseWindow 调用），可被取消
- `onDgsMouseClick` - 鼠标点击
- `onDgsFocus` / `onDgsBlur` - 窗口聚焦/失焦
- `onDgsDrag` / `onDgsDragStop` - 窗口拖动（movable 为 true 时）
- `onDgsSize` - 窗口调整大小（sizable 为 true 时）

---

## 6. 状态机

### 6.1 聚焦状态
```
                鼠标点击窗口
    失焦(focus=false) ------> 聚焦(focus=true)
       ^                         |
       |   点击其他元素          |
       +------------------------+
```
- 聚焦时: 标题栏使用 `titleColor`
- 失焦时: 标题栏使用 `titleColorBlur`（未设置则回退到 `titleColor`）

### 6.2 拖动状态
- 当 `movable = true` 时，用户可在标题栏区域拖动窗口
- 拖动过程中实时更新窗口位置

### 6.3 大小调整状态
- 当 `sizable = true` 时，窗口边框区域可拖拽调整尺寸
- 受 `minSize` 属性限制

### 6.4 关闭状态
- `_DGSI_isClosing` 标志防止重复关闭
- 先触发 `onDgsWindowClose` 事件，若被取消则不关闭

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/window.lua` 第 361 行。

### 渲染流程：
1. **获取样式**: 从 `styleManager` 获取当前资源的窗口样式
2. **背景绘制**:
   - 内容区域：使用 `dxDrawImage` 从 `y + titleHeight` 开始绘制 `image`，颜色为 `color`
   - 标题区域：使用 `dxDrawImage` 绘制 `titleImage`，颜色根据聚焦状态选择 `titleColor` 或 `titleColorBlur`
3. **标题文本**: 使用 `dgsDrawText` 在标题栏区域内绘制标题文本，应用 `alignment`、`textOffset`、`shadow` 等属性
4. **标题偏移计算**: 如果 `ignoreTitle = false`，渲染器返回 `titleOffset`（= titleHeight），后续子元素渲染时会被偏移

### 窗口关闭按钮内部逻辑：
- 创建时自动生成一个子 `dgs-dxbutton` 元素作为关闭按钮
- 定位在窗口右上角（`dgsSetPositionAlignment(closeBtn, "right")`）
- 支持两种模式：图标模式（使用 `closeIconImage`）和文本模式（使用 `closeButtonText`）
- 点击时调用 `closeWindowWhenCloseButtonClicked` -> `dgsCloseWindow`

---

## 8. 样式属性（style.window）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| color | number | 窗口主体背景色 |
| image | material | 窗口主体背景图 |
| titleColor | number | 聚焦时标题栏颜色 |
| titleColorBlur | number | 失焦时标题栏颜色 |
| titleImage | material | 标题栏背景图 |
| titleHeight | number | 标题栏高度 |
| textColor | number | 标题文本颜色 |
| textSize | `{number, number}` | 标题文本缩放 |
| borderSize | number | 边框大小 |
| closeButton | bool | 是否默认创建关闭按钮 |
| closeButtonColor | `{number, number, number}` | 关闭按钮三态颜色 |
| closeButtonText | string | 关闭按钮文本 |
| closeIconImage | 样式表 | 关闭按钮图标样式定义 |
| alignment | `{string, string}` | 标题对齐 |
| font | string | 标题字体 |

---

## 9. 附加说明

- **关闭按钮生命周期**: 可以通过 `dgsWindowSetCloseButtonEnabled` 动态启用/禁用关闭按钮，每次切换会销毁/重建按钮元素
- **PropertyListener**: `closeButtonEnabled` 属性变化时自动调用 `dgsWindowSetCloseButtonEnabled`
- **子元素裁剪**: `clip` 属性默认 true，子元素超出窗口边界会被裁剪

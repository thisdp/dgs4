# dgs-dxbutton 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxbutton`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxbutton`
**中文描述**: DGS 按钮元素。支持三态显示（普通/悬停/点击），可包含文本、图标、背景图片和颜色渐变过渡。支持颜色编码文本（ColorCoded）和自动换行。具备表单提交功能。

按钮有三种视觉状态：
- **状态 1** - 普通状态 (normal)
- **状态 2** - 悬停状态 (hovering)，鼠标进入按钮区域时
- **状态 3** - 点击状态 (clicked)，鼠标按住时

---

## 2. 创建函数

### dgsCreateButton

**语法**:
```lua
element dgsCreateButton(number x, number y, number width, number height [, string text = "", bool relative = false, element parent = nil, number textColor, number scaleX, number scaleY, material normalImage, material hoveringImage, material clickedImage, number normalColor, number hoveringColor, number clickedColor])
```

或使用表参数：
```lua
element dgsCreateButton(table {
    x, y, width/w, height/h, text/txt, relative/rlt, parent/p,
    textColor, scaleX, scaleY,
    normalImage, hoveringImage, clickedImage,
    normalColor, hoveringColor, clickedColor
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | 按钮 X 坐标 |
| y | number | 是 | - | 按钮 Y 坐标 |
| width/w | number | 是 | - | 按钮宽度 |
| height/h | number | 是 | - | 按钮高度 |
| text/txt | string/table | 否 | "" | 按钮文本，table 用于多语言 |
| relative/rlt | bool | 否 | false | 位置和尺寸是否相对 |
| parent/p | element | 否 | nil | 父元素 |
| textColor | number | 否 | 样式默认值 | 文本颜色 |
| scaleX | number | 否 | 样式默认值 | 文本宽度缩放 |
| scaleY | number | 否 | 样式默认值 | 文本高度缩放 |
| normalImage | material | 否 | 样式默认值 | 普通状态下背景图片 |
| hoveringImage | material | 否 | 样式默认值 | 悬停状态下背景图片 |
| clickedImage | material | 否 | 样式默认值 | 点击状态下背景图片 |
| normalColor | number | 否 | 样式默认值 | 普通状态下背景色 |
| hoveringColor | number | 否 | 样式默认值 | 悬停状态下背景色 |
| clickedColor | number | 否 | 样式默认值 | 点击状态下背景色 |

**返回值**: `element` - 新创建的 dgs-dxbutton 元素

---

## 3. 属性 Getter/Setter 函数

### 3.1 文本测量相关

#### dgsButtonGetTextExtent
```lua
number dgsButtonGetTextExtent(element button)
```
获取按钮文本的像素宽度。返回 number。

#### dgsButtonGetFontHeight
```lua
number dgsButtonGetFontHeight(element button)
```
获取按钮字体的像素高度。返回 number。

#### dgsButtonGetTextSize
```lua
number, number dgsButtonGetTextSize(element button)
```
获取按钮文本的完整尺寸（宽度，高度）。返回两个 number。

### 3.2 表单功能

#### dgsButtonMakeForm
```lua
bool dgsButtonMakeForm(element button, table forms)
```
将按钮绑定为表单提交按钮。`forms` 是一个 key-value 表，value 必须是 `dgs-dxedit` 或 `dgs-dxmemo` 元素。绑定后，点击按钮时会触发 `onDgsFormSubmit` 事件。

#### dgsButtonRemoveForm
```lua
bool dgsButtonRemoveForm(element button)
```
移除按钮的表单绑定。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| alignment | `{PArg.String, PArg.String}` | 文本对齐 {水平, 垂直}，水平: left/center/right，垂直: top/center/bottom |
| clickOffset | `{PArg.Number, PArg.Number}` | 点击时的文本偏移量 {x, y} |
| clickType | `PArg.Number` | 点击类型 |
| clip | `PArg.Bool` | 是否裁剪超出边界的文本 |
| color | `{PArg.Color, PArg.Color, PArg.Color}` | 三态背景色 {普通, 悬停, 点击} |
| colorCoded | `PArg.Bool` | 文本是否支持颜色编码(#RRGGBBAA) |
| colorTransitionPeriod | `PArg.Number` | 颜色过渡动画时长（毫秒），0 表示无过渡 |
| font | `PArg.Font + PArg.String` | 文本字体 |
| iconColor | `PArg.Color` 或 `{PArg.Color, PArg.Color, PArg.Color}` | 图标颜色（支持三态） |
| iconImage | `material/nil` 或 `{material/nil, material/nil, material/nil}` | 图标图片（支持三态） |
| iconOffset | `{PArg.Number, PArg.Number, PArg.Bool/nil}` | 图标偏移量 {x, y, 是否相对} |
| iconRelative | `PArg.Bool` | 图标是否相对文本定位（true=相对文本, false=相对按钮） |
| iconAlignment | `{PArg.String/nil, PArg.String/nil}` | 图标对齐 {水平, 垂直} |
| iconSize | `{PArg.Number, PArg.Number, PArg.String/Bool}` | 图标尺寸 {宽度, 高度, 模式}。模式: "text"=相对文本大小, true=相对按钮大小, false=绝对像素 |
| image | `material/nil` 或 `{material/nil x3}` | 三态背景图片 {普通, 悬停, 点击} |
| shadow | `{PArg.Number, PArg.Number, PArg.Color, PArg.Number/Bool/nil, PArg.Font/nil}` 或 nil | 文本阴影 {offsetX, offsetY, color, 轮廓模式, 字体} |
| subPixelPositioning | `PArg.Bool` | 是否启用亚像素定位 |
| text | `PArg.Text` | 按钮文本内容 |
| textColor | `PArg.Color` 或 `{PArg.Color, PArg.Color, PArg.Color}` | 文本颜色（支持三态） |
| textOffset | `{PArg.Number, PArg.Number, PArg.Bool}` | 文本偏移量 {x, y, 是否相对} |
| textSize | `{PArg.Number, PArg.Number}` | 文本缩放 {scaleX, scaleY} |
| textPadding | `{PArg.Number, PArg.Number, PArg.Bool}` | 文本内边距 {x, y, 是否相对} |
| wordBreak | `PArg.Bool` | 是否自动换行 |

---

## 5. 事件

### 默认交互事件
- `onDgsMouseClickUp` - 鼠标在按钮上释放
- `onDgsMouseEnter` - 鼠标进入
- `onDgsMouseLeave` - 鼠标离开

### 表单相关事件（通过 dgsButtonMakeForm 绑定）
- `onDgsFormSubmit` - 绑定了表单的按钮被点击时触发，参数为 `source`（按钮）和 `texts`（表单数据表）

---

## 6. 状态机

按钮具有三态状态机，基于鼠标交互切换：

```
               鼠标进入
    状态1(普通) ------> 状态2(悬停)
       ^                    |
       |   鼠标离开         | 鼠标按下
       +------------------+ |
                          | v
                 鼠标释放  状态3(点击)
```

- **状态转换触发**: 渲染器中检测 `MouseData.entered == source`。当鼠标在按钮上时，进一步检查 `MouseData.click.left/right/middle == source` 来决定是悬停状态(2)还是点击状态(3)
- **状态记录**: `eleData.lastState` / `eleData.currentState`
- **颜色过渡**: 当 `colorTransitionPeriod > 0` 时，颜色在状态切换时通过 `interpolateColor` 函数平滑过渡。过渡在渲染器的每一帧中计算 `(getTickCount() - currentStateTick) / colorTransitionPeriod` 进度

---

## 7. 内部渲染逻辑概述

渲染器函数 `dgsRenderer["dgs-dxbutton"]` 位于 `Core/button.lua` 第 239 行。

### 渲染流程：
1. **状态判定**: 通过检查 `MouseData` 中的 `entered` 和 `click` 判断当前状态(1/2/3)
2. **状态变化处理**: 如果 `eleData.currentState != buttonState`，记录状态切换时间戳，保存起始颜色用于过渡
3. **背景绘制**: 使用 `dxDrawImage` 根据当前状态绘制对应的 `image` 和 `color`。如果禁用，应用 `disabledColor` 处理
4. **颜色过渡**: 若 `colorTransitionPeriod > 0`，在 `startColor` 和 `targetColor` 之间进行插值。Alpha 小于 1 时跳过绘制以优化性能
5. **图标绘制**（如果设置了 iconImage）:
   - 计算图标位置：基于 `iconRelative`（相对文本/相对按钮）和 `iconAlignment`
   - 考虑 `iconSize` 模式（"text"/true/false）计算实际像素大小
   - 支持图标阴影效果
   - 使用 `dxDrawImage` 绘制
6. **文本绘制**: 使用 `dgsDrawText` 绘制按钮文本，应用 `textOffset`、`textPadding`、`alignment`、`clip`、`wordBreak` 等属性
7. **点击偏移**: 状态 3 时，文本额外偏移 `clickOffset`

---

## 8. 样式属性（style.button）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| color | `{number, number, number}` | 三态背景色 |
| image | `{material, material, material}` | 三态背景图 |
| textColor | number | 文本颜色 |
| textSize | `{number, number}` | 文本尺寸 |
| font | string | 字体 |
| alignment | `{string, string}` | 对齐方式 |
| closeButtonColor | `{number, number, number}` | 关闭按钮颜色（被 window 引用） |

---

## 9. 附加说明

- **PropertyListener**: `color` 和 `textColor` 属性变化时，如果正在颜色过渡期间，会重新插值计算当前颜色
- **表单机制**: `dgsButtonMakeForm` 绑定后，会在内部事件处理器 `dgsButtonSubmitForm` 中收集所有表单元素的值，并触发 `onDgsFormSubmit` 事件
- **默认样式来源**: `styleManager.styles[resource].loaded[using].button`

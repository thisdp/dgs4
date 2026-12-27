# dgs-dxlabel 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxlabel`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxlabel`
**中文描述**: DGS 文本标签元素。用于显示单行或多行纯文本，支持对齐、旋转、阴影、颜色编码(ColorCoded)和自动换行。是一个轻量级的文本渲染元素。

---

## 2. 创建函数

### dgsCreateLabel

**语法**:
```lua
element dgsCreateLabel(number x, number y, number width, number height, string text [, bool relative = false, element parent = nil, number textColor, number scaleX, number scaleY, number shadowOffsetX, number shadowOffsetY, number shadowColor, string hAlign = "left", string vAlign = "top"])
```

或使用表参数：
```lua
element dgsCreateLabel(table {
    x, y, width/w, height/h, text/txt, relative/rlt, parent/p,
    textColor, scaleX, scaleY,
    shadowOffsetX, shadowOffsetY, shadowColor,
    hAlign/horizontalAlign, vAlign/verticalAlign
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标 |
| y | number | 是 | - | Y 坐标 |
| width/w | number | 是 | - | 宽度 |
| height/h | number | 是 | - | 高度 |
| text/txt | string/table | 否 | "" | 标签文本，table 用于多语言 |
| relative/rlt | bool | 否 | false | 是否相对坐标 |
| parent/p | element | 否 | nil | 父元素 |
| textColor | number | 否 | 样式值 | 文本颜色 |
| scaleX | number | 否 | 样式值 | 文本宽度缩放 |
| scaleY | number | 否 | 样式值 | 文本高度缩放 |
| shadowOffsetX | number | 否 | nil | 阴影 X 偏移 |
| shadowOffsetY | number | 否 | nil | 阴影 Y 偏移 |
| shadowColor | number | 否 | nil | 阴影颜色 |
| hAlign | string | 否 | "left" | 水平对齐 (left/center/right) |
| vAlign | string | 否 | "top" | 垂直对齐 (top/center/bottom) |

**返回值**: `element` - 新创建的 dgs-dxlabel 元素

---

## 3. 属性 Getter/Setter 函数

### 3.1 颜色相关

#### dgsLabelSetColor
```lua
bool dgsLabelSetColor(element label, number r, [number g, number b, number a])
```
设置标签文本颜色。如果第二个参数为 true，则第一个参数直接作为 tocolor 值。

#### dgsLabelGetColor
```lua
number/number,number,number,number dgsLabelGetColor(element label, bool notSplit)
```
获取标签颜色。notSplit=true 返回 tocolor 值，否则返回 r,g,b,a 四个分量。

### 3.2 对齐相关

#### dgsLabelSetHorizontalAlign / dgsLabelGetHorizontalAlign
设置/获取水平对齐方式，可选值为 "left"/"center"/"right"。

#### dgsLabelSetVerticalAlign / dgsLabelGetVerticalAlign
设置/获取垂直对齐方式，可选值为 "top"/"center"/"bottom"。

### 3.3 文本测量相关

#### dgsLabelGetTextExtent
```lua
number dgsLabelGetTextExtent(element label)
```
获取标签文本宽度。

#### dgsLabelGetFontHeight
```lua
number dgsLabelGetFontHeight(element label)
```
获取字体高度。

#### dgsLabelGetTextSize
```lua
number, number dgsLabelGetTextSize(element label)
```
获取文本完整尺寸（宽度，高度）。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| alignment | `{PArg.String, PArg.String}` | 文本对齐 {水平, 垂直} |
| clip | `PArg.Bool` | 是否裁剪超出边界的文本 |
| colorCoded | `PArg.Bool` | 是否启用颜色编码 |
| font | `PArg.Font + PArg.String` | 字体 |
| rotation | `PArg.Number` | 文本旋转角度（0-360） |
| rotationCenter | `{PArg.Number, PArg.Number}` | 旋转中心点 |
| shadow | `{PArg.Number, PArg.Number, PArg.Color, PArg.Number/Bool/nil, PArg.Font/nil}` 或 nil | 文本阴影 |
| subPixelPositioning | `PArg.Bool` | 是否启用亚像素定位 |
| text | `PArg.Text` | 文本内容 |
| textColor | `PArg.Color` | 文本颜色 |
| textOffset | `{PArg.Number, PArg.Number, PArg.Bool}` | 文本偏移 {x, y, 是否相对} |
| textSize | `{PArg.Number, PArg.Number}` | 文本缩放 |
| wordBreak | `PArg.Bool` | 是否自动换行 |

---

## 5. 事件

Label 本身不注册特定的事件，但作为 DGS 元素支持通用事件：
- `onDgsMouseClick` / `onDgsMouseClickUp`
- `onDgsMouseEnter` / `onDgsMouseLeave`
- `onDgsMouseMultiClick`
- 以及其他 DGS 通用事件

---

## 6. 状态机

Label 为静态文本元素，没有复杂状态机。主要通过属性切换控制：
- **文本变化**: 通过 `text` 属性直接改变显示内容
- **对齐切换**: 通过 `alignment` 属性动态改变文本在区域内的位置

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/label.lua` 第 186 行。

### 渲染流程：
1. **获取样式和字体**: 从 `styleManager` 获取字体等样式信息
2. **计算文本偏移**: 如果设置了 `textOffset`，根据其第三参数决定绝对/相对偏移
3. **准备阴影参数**: 如果设置了 `shadow`，提取偏移、颜色、轮廓模式等
4. **调用 dgsDrawText**: 一次性完成文本渲染，传入所有格式化参数：
   - 对齐、裁剪、换行
   - 颜色编码、亚像素定位
   - 旋转和旋转中心
   - 阴影参数

渲染器没有背景色或背景图，仅渲染纯文本，这使得 label 非常轻量高效。

---

## 8. 样式属性（style.label）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| textColor | number | 默认文本颜色 |
| textSize | `{number, number}` | 默认文本缩放 |
| font | string | 默认字体 |

---

## 9. 附加说明

- **无 PropertyListener**: label 没有注册 `dgsOnPropertyChange` 回调，所有属性变化通过通用属性系统直接处理
- **颜色函数兼容性**: `dgsLabelSetColor` 支持两种调用方式 - 单颜色值或 RGBA 分量
- **旋转渲染**: 支持旋转文本显示，通过 `rotation` 和 `rotationCenter` 控制

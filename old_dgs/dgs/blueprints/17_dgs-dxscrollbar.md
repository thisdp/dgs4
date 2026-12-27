# dgs-dxscrollbar 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxscrollbar`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxscrollbar`
**中文描述**: DGS 滚动条元素。支持水平和垂直方向，具备箭头、滑块(Cursor)、槽(Trough)三个交互区域。支持分级(Grades)、滚轮滚动、点击跳转/步进、图像旋转、滑块长度自适应等功能。

滚动条视觉结构：
```
[左/上箭头] [槽-前段] [滑块(Cursor)] [槽-后段] [右/下箭头]
```

交互区域索引（colorImageIndex）：
- 1: 左/上箭头区域
- 2: 槽-前段
- 3: 滑块
- 4: 槽-后段
- 5: 右/下箭头区域

---

## 2. 创建函数

### dgsCreateScrollBar

**语法**:
```lua
element dgsCreateScrollBar(number x, number y, number width, number height, bool isHorizontal [, bool relative = false, element parent = nil, material arrowImage, material troughImage, material cursorImage, number normalArrowColor, number hoveringArrowColor, number clickedArrowColor, number troughColor, number normalCursorColor, number hoveringCursorColor, number clickedCursorColor])
```

或使用表参数：
```lua
element dgsCreateScrollBar(table {
    x, y, w/width, h/height, isHorizontal/horizontal, rlt/relative, p/parent,
    arrowImage, troughImage, cursorImage,
    normalArrowColor/nColorA, hoveringArrowColor, clickedArrowColor,
    troughColor, normalCursorColor, hoveringCursorColor, clickedCursorColor
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标 |
| y | number | 是 | - | Y 坐标 |
| w/width | number | 是 | - | 宽度 |
| h/height | number | 是 | - | 高度 |
| isHorizontal/horizontal | bool | 是 | false | true=水平, false=垂直 |
| rlt/relative | bool | 否 | false | 是否相对坐标 |
| p/parent | element | 否 | nil | 父元素 |
| arrowImage | material | 否 | 样式值 | 箭头图片 |
| troughImage | material | 否 | 样式值 | 槽背景图（水平垂直可不同） |
| cursorImage | material | 否 | 样式值 | 滑块图片 |
| normalArrowColor | number | 否 | 样式值 | 箭头普通颜色 |
| hoveringArrowColor | number | 否 | 样式值 | 箭头悬停颜色 |
| clickedArrowColor | number | 否 | 样式值 | 箭头点击颜色 |
| troughColor | number | 否 | 样式值 | 槽颜色 |
| normalCursorColor | number | 否 | 样式值 | 滑块普通颜色 |
| hoveringCursorColor | number | 否 | 样式值 | 滑块悬停颜色 |
| clickedCursorColor | number | 否 | 样式值 | 滑块点击颜色 |

**返回值**: `element` - 新创建的 dgs-dxscrollbar 元素

---

## 3. 属性 Getter/Setter 函数

### 3.1 滚动位置

#### dgsScrollBarSetScrollPosition
```lua
bool dgsScrollBarSetScrollPosition(element scrollbar, number pos, bool isGrade, bool isAbsolute)
```
设置滚动位置。pos 范围 0-100（百分比）。isGrade=true 时 pos 为级别索引。isAbsolute=true 时使用 map 映射后的绝对值。

#### dgsScrollBarGetScrollPosition
```lua
number dgsScrollBarGetScrollPosition(element scrollbar, bool isGrade, bool isAbsolute)
```
获取滚动位置。

### 3.2 滑块控制

#### dgsScrollBarSetCursorLength / dgsScrollBarGetCursorLength
```lua
bool dgsScrollBarSetCursorLength(element scrollbar, number length, bool relative)
number dgsScrollBarGetCursorLength(element scrollbar, bool relative)
```
设置/获取滑块长度。relative=true 时相对于槽长度。

#### dgsScrollBarSetCursorWidth / dgsScrollBarGetCursorWidth
```lua
bool dgsScrollBarSetCursorWidth(element scrollbar, number width, bool relative)
number dgsScrollBarGetCursorWidth(element scrollbar, bool relative)
```
设置/获取滑块宽度（垂直于滚动方向的尺寸）。

### 3.3 箭头控制

#### dgsScrollBarSetArrowSize / dgsScrollBarGetArrowSize
设置/获取箭头尺寸。

### 3.4 槽控制

#### dgsScrollBarSetTroughWidth / dgsScrollBarGetTroughWidth
设置/获取槽宽度。

#### dgsScrollBarSetTroughClickAction / dgsScrollBarGetTroughClickAction
```lua
bool dgsScrollBarSetTroughClickAction(element scrollbar, string action)
string dgsScrollBarGetTroughClickAction(element scrollbar)
```
设置/获取点击槽的行为。可选值：
- `"none"` - 不响应
- `"step"` - 步进（默认）
- `"jump"` - 跳转到点击位置

### 3.5 分级

#### dgsScrollBarSetGrades / dgsScrollBarGetGrades
```lua
bool dgsScrollBarSetGrades(element scrollbar, number grades, bool remainMultipler)
number dgsScrollBarGetGrades(element scrollbar)
```
设置/获取滚动分级数。grades > 0 时滑块位置被量化为离散级别。remainMultipler=false 时自动调整 multiplier 为 1/grades。

### 3.6 锁定

#### dgsScrollBarSetLocked / dgsScrollBarGetLocked
设置/获取是否锁定滚动条。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| arrowWidth | `{PArg.Number, PArg.Bool}` | 箭头尺寸 {值, 是否相对} |
| arrowColor | `{PArg.Color, PArg.Color, PArg.Color}` | 三态箭头颜色 {普通, 悬停, 点击} |
| arrowImage | `PArg.Material/nil` | 箭头图片 |
| bgColor | `PArg.Color/nil` | 背景色 |
| bgImage | `PArg.Material/nil` | 背景图 |
| cursorColor | `{PArg.Color, PArg.Color, PArg.Color}` | 三态滑块颜色 |
| cursorImage | `PArg.Material/nil` | 滑块图片 |
| cursorWidth | `{PArg.Number, PArg.Bool}` | 滑块宽度 {值, 是否相对} |
| cursorLength | `{PArg.Number, PArg.Bool}` | 滑块长度 {值, 是否相对} |
| grades | `PArg.Number` | 分级数（-1=禁用分级） |
| imageRotation | `{{{PArg.Number, PArg.Number, PArg.Number}, {PArg.Number, PArg.Number,PArg.Number}}}` | 图像旋转角度（水平/垂直 x 箭头/滑块/槽） |
| locked | `PArg.Bool` | 是否锁定 |
| map | `{PArg.Number, PArg.Number}` | 滚动值映射 {最小值, 最大值}，默认 {0, 100} |
| multiplier | `{PArg.Number, PArg.Bool}` | 滚动倍率 {值, 是否相对} |
| scrollPosition | `PArg.Number` | 滚动位置 (0-100) |
| scrollArrow | `PArg.Bool` | 是否显示箭头 |
| troughClickAction | `PArg.String` | 槽点击行为 |
| troughColor | `{PArg.Color, PArg.Color}` | 槽两段颜色 |
| troughWidth | `{PArg.Number, PArg.Bool}` | 槽宽度 |
| troughImage | `nil/material` 或 `{nil/material, nil/material}` | 槽背景图（可为两段不同图片） |
| troughImageSectionMode | `PArg.Bool` | 槽图片是否使用 Section 模式（按比例裁剪） |
| wheelReversed | `PArg.Bool` | 是否反转滚轮方向 |
| isHorizontal | `PArg.Bool` | 是否为水平滚动条 |

---

## 5. 事件

- `onDgsElementScroll` - 滚动位置变化时触发，参数：source=scrollbar, newValue, oldValue, rawValue, rawOldValue
- `onDgsMouseClick` / `onDgsMouseClickUp` - 鼠标交互
- `onDgsMouseEnter` / `onDgsMouseLeave` - 鼠标进入/离开
- `onDgsMouseScroll` - 鼠标滚轮（通过 `dgsOnMouseScrollAction` 调用 `scrollScrollBar`）

---

## 6. 状态机

### 6.1 鼠标交互区域检测
渲染器每一帧检测鼠标在哪个交互区域内：
```
mx/my 在箭头区域 → preEnterData = 1 或 5
mx/my 在槽前段   → preEnterData = 2
mx/my 在滑块上   → preEnterData = 3
mx/my 在槽后段   → preEnterData = 4
```
对应的 `colorImageIndex[preEnterData]` 决定使用三态颜色中的哪个：
- 1 = 普通颜色
- 2 = 悬停颜色
- 3 = 点击颜色（当该区域正在被点击时）

### 6.2 拖动状态
- `MouseData.scbClickData = 3` 表示滑块正在被拖动
- 拖动时根据鼠标位置实时计算新的 `scrollPosition`
- `MouseData.MoveScroll` 记录拖动的初始偏移

### 6.3 分级状态
- grades > 0 时，`scrollPosition` 被量化为 `currentGrade / grades * 100`
- `currentGrade` 是当前的离散级别

### 6.4 滚动类型(moveType)
- `"fast"` - 直接跳转（如拖动滑块）
- `"slow"` - 平滑滚动（如滚轮）
- `"sync"` - 由外部同步（如 memo 自动更新滚动条位置）

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/scrollbar.lua` 第 401 行。

### 渲染流程：
1. **设置顶层可滚动元素**: 如果 hit 且有焦点，设为 `MouseData.topScrollable`
2. **颜色准备**: 预计算所有三态颜色与 parentAlpha 的混合值
3. **尺寸计算**:
   - 根据 `isHorizontal` 确定方向
   - 计算 `slotRange`（槽总长度 = 总长 - 箭头*2）
   - 计算 `cursorRange`（滑块实际长度）
   - 计算 `csRange`（滑块可移动范围 = slotRange - cursorRange）
4. **交互区域检测**: 检测鼠标在 5 个区域中的哪一个
5. **水平方向渲染**:
   - 背景图（可选）
   - 槽前段 + 槽后段（支持 `troughImageSectionMode` 按比例裁剪）
   - 左箭头（旋转 0°）+ 右箭头（旋转 180°）
   - 滑块（位于 `x + arrowWidth + pos * 0.01 * csRange`）
6. **垂直方向渲染**:
   - 类似水平，但坐标和尺寸交换

---

## 8. 样式属性（style.scrollbar）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| arrowColor | `{number, number, number}` | 箭头三态颜色 |
| arrowImage | material | 箭头图片 |
| arrowBgColor | number/bool | 箭头背景色 |
| arrowWidth | `{number, bool}` | 箭头尺寸 |
| cursorColor | `{number, number, number}` | 滑块三态颜色 |
| cursorImage | material | 滑块图片 |
| cursorWidth | `{number, bool}` | 滑块宽度 |
| troughColor | number | 槽颜色 |
| troughImage | material/table | 槽背景图（水平/垂直可不同） |
| troughWidth | `{number, bool}` | 槽宽度 |
| imageRotation | table | 图片旋转配置 |
| scrollArrow | bool | 是否显示箭头 |
| scrollBarThick | number | 滚动条默认厚度 |

---

## 9. 附加说明

- **PropertyListener - scrollPosition**: 位置变化时先检查 `locked`，未锁定时触发 `onDgsElementScroll` 事件。若启用 grades，先量化再触发
- **PropertyListener - grades**: 设置 grades 时自动计算当前级别 `currentGrade`
- **PropertyListener - cursorLength**: 确保滑块长度不小于 `minLength`
- **scrollScrollBar 内部函数**: 被 `dgsOnMouseScrollAction` 调用，处理滚轮事件。支持 grades 量化，最小步长为 `max(100/grades, offsetPos)`
- **troughImage 处理**: 创建时区分水平/垂直的槽图，可用不同的图片表

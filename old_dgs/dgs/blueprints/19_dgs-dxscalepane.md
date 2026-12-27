# dgs-dxscalepane 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxscalepane`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxscalepane`
**中文描述**: DGS 可缩放面板元素。在 ScrollPane 基础上增加了缩放(Scale)功能。拥有固定分辨率(resolution)，子元素在分辨率坐标系内定位，最终按 scale 比例渲染到面板区域。支持 Alt+滚轮缩放和平滑滚动。

核心机制：
- **分辨率**: `resolution = {resolX, resolY}`，定义内部绘制空间
- **缩放**: `scale = {scaleX, scaleY}`，将内部分辨率映射到实际像素
- **视图**: 通过 `dxDrawImageSection` 裁剪并缩放渲染内部 RT

---

## 2. 创建函数

### dgsCreateScalePane

**语法**:
```lua
element dgsCreateScalePane(number x, number y, number width, number height [, bool relative = false, element parent = nil, number resolutionX, number resolutionY])
```

或使用表参数：
```lua
element dgsCreateScalePane(table {
    x, y, width/w, height/h, relative/rlt, parent/p,
    resolutionX/resolX/resX, resolutionY/resolY/resY
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标 |
| y | number | 是 | - | Y 坐标 |
| width/w | number | 是 | - | 宽度 |
| height/h | number | 是 | - | 高度 |
| relative/rlt | bool | 否 | false | 是否相对坐标 |
| parent/p | element | 否 | nil | 父元素 |
| resolutionX/resolX/resX | number | 否 | width | 内部分辨率 X（默认等于面板宽度） |
| resolutionY/resolY/resY | number | 否 | height | 内部分辨率 Y（默认等于面板高度） |

**返回值**: `element` - 新创建的 dgs-dxscalepane 元素

> 创建时自动创建两个子滚动条（垂直/水平），初始隐藏。

---

## 3. 属性 Getter/Setter 函数

### 3.1 滚动条相关

#### dgsScalePaneGetScrollBar
```lua
table dgsScalePaneGetScrollBar(element scalepane)
```
获取 `{verticalScrollBar, horizontalScrollBar}`。

#### dgsScalePaneSetScrollPosition / dgsScalePaneGetScrollPosition
设置/获取滚动位置。

#### dgsScalePaneSetVerticalScrollPosition / dgsScalePaneGetVerticalScrollPosition
#### dgsScalePaneSetHorizontalScrollPosition / dgsScalePaneGetHorizontalScrollPosition

#### dgsScalePaneSetScrollBarState / dgsScalePaneGetScrollBarState
设置/获取滚动条强制显示状态。

### 3.2 缩放相关

缩放、最大/最小缩放、缩放倍率等通过直接属性设置：
- `scale` - `{number, number}` 当前缩放比例
- `maxScale` - `{number, number}` 最大缩放限制，默认 {32, 32}
- `minScale` - `{number, number}` 最小缩放限制，默认 {0.1, 0.1}
- `scaleMultipler` - number 每次滚轮缩放的倍率，默认 0.2
- `scalable` - bool 是否可缩放，默认 true

### 3.3 视图偏移

#### dgsScalePaneGetViewOffset
```lua
number, number dgsScalePaneGetViewOffset(element scalepane)
```
获取视图偏移量。

#### dgsScalePaneSetViewOffset
```lua
bool dgsScalePaneSetViewOffset(element scalepane, number x, number y)
```
设置视图偏移量。

---

## 4. 注册属性

ScalePane 的注册属性在 `dgsRegisterProperties` 中未见显式注册（从文件内容观察），但内部使用的属性包括：

| 属性名 | 类型 | 说明 |
|--------|------|------|
| scrollBarThick | `PArg.Number` | 滚动条厚度 |
| scrollBarAlignment | `{PArg.String, PArg.String}` | 滚动条对齐 |
| scrollBarState | `{PArg.Bool/String/nil, PArg.Bool/String/nil}` | 滚动条强制状态 |
| scrollBarLength | 复合类型 | 滚动条滑块长度 |
| scale | `{PArg.Number, PArg.Number}` | 缩放比例 |
| scalable | `PArg.Bool` | 是否可缩放 |
| scaleMultipler | `PArg.Number` | 缩放倍率 |
| maxScale | `{PArg.Number, PArg.Number}` | 最大缩放 |
| minScale | `{PArg.Number, PArg.Number}` | 最小缩放 |
| moveHardness | `{PArg.Number, PArg.Number}` | 滚动动画硬度 |
| bgColor | `PArg.Color` | 背景色 |
| bgImage | `PArg.Material/nil` | 背景图 |
| resolution | `{number, number}` | 内部渲染分辨率 |

---

## 5. 事件

- `onDgsElementScroll` - 滚动事件（通过子滚动条触发）
- `onDgsMouseClick` - 鼠标中键拖动检查（`dgsScalePaneCheckTopScrollableMove`）

---

## 6. 状态机

### 6.1 缩放状态
```
            Alt + 滚轮向上
    当前缩放 > 1 ← ────→ 当前缩放 < 1
            Alt + 滚轮向下
```
- Alt + 滚轮向上: 放大（scale + scaleMultipler * scale）
- Alt + 滚轮向下: 缩小（scale - scaleMultipler * scale）
- 受 `maxScale` 和 `minScale` 限制
- 穿过 scale=1 时被截断到 1（缩放方向切换）

### 6.2 滚动条自动显示
```
scaleBoundingX > sx → 水平滚动条显示
scaleBoundingY > sy → 垂直滚动条显示
scaleBoundingX/Y = resolution[1]/[2] * scale[1]/[2]
```

### 6.3 平滑滚动
类似 ScrollPane，使用 `mathLerp` 和 `moveHardness` 实现平滑过渡：
- `horizontalMoveOffsetTemp` / `verticalMoveOffsetTemp` 为插值中间量
- 同时更新 `horizontalMoveOffset` / `verticalMoveOffset` 为实际偏移

### 6.4 中键拖动
通过 `dgsScalePaneCheckMove` 启用：
- `MouseData.MoveScale` 记录拖动状态：
  - `[0]` = 是否激活
  - `[1]` = 鼠标 X 偏移
  - `[2]` = 鼠标 Y 偏移
  - `[3]` = 渲染偏移 X
  - `[4]` = 渲染偏移 Y

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/scalepane.lua` 第 441 行。

### 渲染流程：
1. **设置顶层可滚动元素**: hit 时设为 `MouseData.topScrollable`
2. **配置检查**: 若 `configNextFrame` 为 true，调用 `configScalePane()`
3. **RT 检查**: 若 `retrieveRT` 为 true，重建 mainRT
4. **滚动偏移插值**: 计算平滑过渡的 xScroll/yScroll
5. **构建渲染视图**:
   ```
   dxDrawImageSection(x, y, relSizX, relSizY,
       -OffsetX, -OffsetY,           -- UV 起始位置
       relSizX/scale[1], relSizY/scale[2],  -- UV 尺寸
       drawTarget)
   ```
   - `OffsetX/Y` = `-(resolution - relSiz/scale) * scrollPosition`
6. **鼠标坐标转换**: 当鼠标在面板上时，将 mx/my 从面板坐标转换为内部分辨率坐标
   ```
   mx = (mx - xNRT) / scale[1] - OffsetX + xNRT
   my = (my - yNRT) / scale[2] - OffsetY + yNRT
   ```
7. **渲染到 mainRT**: 切换渲染目标到 mainRT
   - 绘制背景色/图（在分辨率尺寸上）
8. **返回新渲染目标**: `rndtgt = mainRT`，使后续渲染（子元素等）发生在 mainRT 上

---

## 8. 样式属性（style.scalepane）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| scrollBarThick | number | 滚动条厚度 |
| scrollBarAlignment | `{string, string}` | 滚动条对齐 |
| scrollSize | number | 滚动速度 |

---

## 9. 附加说明

- **渲染关键差异**: 与 ScrollPane 不同，ScalePane 将自己设为子元素的渲染目标（mainRT），而非手动遍历子元素
- **协调系统转换**: 子元素在分辨率坐标系中定位（0 到 resolution），最终通过 `dxDrawImageSection` 缩放到面板区域
- **背景渲染顺序**: 背景在 mainRT 上以分辨率尺寸绘制，而非面板尺寸
- **中键拖动**: 仅中键触发（`button ~= "middle"` 时直接返回），适用于大型画布移动
- **mainRT 边缘**: 创建时设置 `dxSetTextureEdge(mainRT, "border", tocolor(0,0,0,0))` 使边缘透明

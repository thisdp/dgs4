# dgs-dxscrollpane 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxscrollpane`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxscrollpane`
**中文描述**: DGS 滚动面板元素。一个容器类型元素，允许子元素超出面板边界时通过滚动条滚动查看。自动根据子元素总尺寸计算滚动范围，支持平滑滚动动画（通过 moveHardness 控制）。

ScrollPane 渲染机制：
- 子元素渲染到内部 RenderTarget（mainRT）
- 主 RT 被裁剪/偏移后绘制到面板区域
- 支持 shader 滤镜（filter 属性）

---

## 2. 创建函数

### dgsCreateScrollPane

**语法**:
```lua
element dgsCreateScrollPane(number x, number y, number width, number height [, bool relative = false, element parent = nil])
```

或使用表参数：
```lua
element dgsCreateScrollPane(table {
    x, y, width/w, height/h, relative/rlt, parent/p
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

**返回值**: `element` - 新创建的 dgs-dxscrollpane 元素

> 创建时自动创建两个子滚动条（垂直/水平），初始隐藏。滚动条作为父元素的子元素创建（非 scrollpane 的子元素）。

---

## 3. 属性 Getter/Setter 函数

### 3.1 滚动条相关

#### dgsScrollPaneGetScrollBar
```lua
table dgsScrollPaneGetScrollBar(element scrollpane)
```
获取两个子滚动条 `{verticalScrollBar, horizontalScrollBar}`。

#### dgsScrollPaneSetScrollPosition / dgsScrollPaneGetScrollPosition
```lua
bool dgsScrollPaneSetScrollPosition(element scrollpane, number vertical, number horizontal)
number, number dgsScrollPaneGetScrollPosition(element scrollpane)
```
设置/获取滚动位置 (0-100)。

#### dgsScrollPaneSetVerticalScrollPosition / dgsScrollPaneGetVerticalScrollPosition
#### dgsScrollPaneSetHorizontalScrollPosition / dgsScrollPaneGetHorizontalScrollPosition

#### dgsScrollPaneSetScrollBarState / dgsScrollPaneGetScrollBarState
```lua
bool dgsScrollPaneSetScrollBarState(element scrollpane, bool/nil vertical, bool/nil horizontal)
bool, bool dgsScrollPaneGetScrollBarState(element scrollpane)
```
设置/获取滚动条强制显示状态。true=强制显示, false=强制隐藏, nil=自动。

### 3.2 视图偏移

#### dgsScrollPaneGetViewOffset
```lua
number, number dgsScrollPaneGetViewOffset(element scrollpane)
```
获取当前视图偏移量（X, Y），即内容被滚动了多少像素。

#### dgsScrollPaneSetViewOffset
```lua
bool dgsScrollPaneSetViewOffset(element scrollpane, number x, number y)
```
设置视图偏移量（内部转换为滚动位置百分比）。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| bgColor | `PArg.Color` | 背景色 |
| bgImage | `PArg.Material/nil` | 背景图 |
| moveHardness | `{PArg.Number, PArg.Number}` | 滚动动画硬度 {慢速(滚轮), 快速(拖动)}，默认 {0.1, 0.9} |
| basePointOffset | `{PArg.Number, PArg.Number, PArg.Bool}` | 基准点偏移 {x, y, 是否相对} |
| minViewSize | `{PArg.Number, PArg.Number, PArg.Bool}` | 最小视图尺寸 {宽, 高, 是否相对} |
| scrollBarThick | `PArg.Number` | 滚动条厚度 |
| scrollBarState | `{PArg.Bool/String/nil, PArg.Bool/String/nil}` | 滚动条状态 {垂直, 水平} |
| scrollBarLength | `{{{PArg.Number, PArg.Bool}, {PArg.Number, PArg.Bool}}, {nil, nil}}` | 滚动条滑块长度 |
| scrollBarAlignment | `{PArg.String, PArg.String}` | 滚动条对齐 {水平, 垂直}，默认 {"right", "bottom"} |

---

## 5. 事件

- `onDgsElementScroll` - 滚动事件（通过子滚动条触发，中继到 scrollpane）
- `onDgsCreate` - 子元素创建时自动调整子元素位置和面板大小
- `onDgsDestroy` - 子元素销毁时重新计算最大子元素尺寸

---

## 6. 状态机

### 6.1 滚动条自动显示逻辑
```
childBoundingW > sx → 水平滚动条显示
childBoundingW < sx - scbThick → 水平滚动条隐藏
childBoundingH > sy → 垂直滚动条显示
childBoundingH < sy - scbThick → 垂直滚动条隐藏
```
- 其中一个方向不确定(nil)时，取另一个方向的值
- `scrollBarState` 可强制覆盖

### 6.2 平滑滚动动画
滚动位置变化时使用 `mathLerp` 进行平滑插值：
```
_offsetX → offsetX (通过 moveHardness 插值)
_offsetY → offsetY (通过 moveHardness 插值)
```
- `moveType == "slow"`: 使用 `moveHardness[1]`（较小值，平滑滚动）
- `moveType == "fast"`: 使用 `moveHardness[2]`（较大值，快速滚动）
- `moveType == "sync"`: 无动画，直接同步
- 差值小于 0.5 像素时直接对齐到目标值

### 6.3 子元素边界追踪
```
maxChildSize: {最大X终点, 最大Y终点}
```
- 子元素创建/调整/销毁时更新
- `minViewSize` 确保最小视图尺寸

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/scrollpane.lua` 第 501 行。

### 渲染流程：
1. **设置顶层可滚动元素**: 如果 hit，设为 `MouseData.topScrollable`
2. **配置检查**: 若 `configNextFrame` 为 true，调用 `configScrollPane()`
3. **RT 检查**: 若 `retrieveRT` 为 true，重建 mainRT
4. **计算滚动偏移**:
   - 根据 `childBoundingW/H` 和滚动条位置计算目标偏移 `_offsetX/Y`
   - 通过 `mathLerp` 平滑插值到 `offsetX/Y`
   - 加上 `basePointOffset` 和 padding
5. **Shader 滤镜**: 如果设置了 `filter`（shader），配置 sourceTexture 参数
6. **渲染子元素**: 切换到 mainRT，遍历所有子元素
   - 执行视口裁剪检测（AABB 碰撞检测）
   - 可见子元素调用 `renderGUI` 渲染
7. **渲染背景**: 如果有 `bgColor`，绘制背景图/色到主 RT
8. **渲染 mainRT**: 将 mainRT（或经过 filter 处理的 drawTarget）渲染到主目标

---

## 8. 样式属性（style.scrollpane）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| scrollBarThick | number | 滚动条厚度 |
| scrollBarAlignment | `{string, string}` | 滚动条对齐 |
| scrollSize | number | 滚动速度（像素） |

---

## 9. 附加说明

- **子元素渲染**: `dgsChildRenderer["dgs-dxscrollpane"] = false`，禁用了默认的子元素渲染路径，改由渲染器自行遍历子元素列表
- **滚动条位置**: 滚动条创建在父元素下（非 scrollpane 自身），因此它们的渲染不受 ScrollPane 裁剪
- **子元素自动调整**: 通过监听 `onDgsCreate` 事件，子元素添加到 ScrollPane 时自动调用 `resizeScrollPane` 更新布局
- **可见性变化**: 当 ScrollPane 不可见时，`dgsOnVisibilityChange` 触发 RT 重建（延迟分配模式）
- **padding 支持**: 通过 `basePointOffset` 和内部 padding 实现内容区域边距

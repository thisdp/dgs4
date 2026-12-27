# dgs-dxline -- 2D 线条元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dxline` |
| 继承链 | `dgsBasic` -> `dgsType2D` |
| 源文件 | `Core/line.lua` |
| 功能描述 | 2D 线条绘制元素，支持多条线段组合，每条线段可独立设置位置、宽度、颜色和相对坐标模式 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dxline","dgsBasic","dgsType2D")
```

继承自 `dgsBasic`（基础通用属性：位置、大小、可见性、透明度等），属于 `dgsType2D` 类群（屏幕 2D 空间渲染）。

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `color` | `PArg.Color` | `0xFFFFFFFF` | 默认线条颜色（当线段未指定颜色时使用） |
| `lineWidth` | `PArg.Number` | `1` | 默认线条宽度（当线段未指定宽度时使用） |

---

## 创建函数

### dgsCreateLine

```lua
dgs-dxline dgsCreateLine(
    number x, number y, number w, number h,
    bool relative, element parent,
    number lineWidth, number color
)

-- 或使用 table 参数形式:
dgs-dxline dgsCreateLine({
    x = number, y = number, width = number, height = number,
    relative = bool, parent = element,
    lineWidth = number, color = number
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | -- | 线条区域 X 坐标 |
| y | number | 是 | -- | 线条区域 Y 坐标 |
| w/h | number | 是 | -- | 线条区域宽/高（相对坐标的参考基准） |
| relative | bool | 否 | false | 位置与尺寸是否使用相对坐标 |
| parent | element | 否 | nil | 父元素 |
| lineWidth | number | 否 | 1 | 默认线宽 |
| color | number | 否 | 0xFFFFFFFF | 默认颜色 |

**注意**: 区域尺寸 `w,h` 不只是视觉裁剪范围，更重要的是作为相对坐标 (`isRelative`) 的乘数基准。当线段使用相对坐标时，`startX/startY/endX/endY` 乘以对应的 `w/h`。

---

## 线段管理函数

### dgsLineAddItem

```lua
int dgsLineAddItem(
    dgs-dxline line,
    number sx, number sy,   -- 起点 (nil 则使用上一线段终点或区域中心)
    number ex, number ey,    -- 终点 (必填)
    number width,            -- 线宽 (nil 则使用默认 lineWidth)
    number color,            -- 颜色 (nil 则使用默认 color)
    bool isRelative          -- 是否相对坐标 (默认 false)
)
```

向线条元素添加一条线段，返回线段索引。若 `sx,sy` 为 nil 且非首条线段，则起点将自动连接到前一条线段的终点，实现连续折线。

### dgsLineRemoveItem

```lua
bool dgsLineRemoveItem(dgs-dxline line, int index)
```

删除指定索引的线段。

### dgsLineSetItemPosition

```lua
bool dgsLineSetItemPosition(
    dgs-dxline line, int index,
    number sx, number sy,   -- 起点 (nil 保持不变)
    number ex, number ey,    -- 终点 (必填)
    bool isRelative          -- 是否相对坐标
)
```

设置指定线段的位置。

### dgsLineGetItemPosition

```lua
number sx, number sy, number ex, number ey, bool isRelative
    dgsLineGetItemPosition(dgs-dxline line, int index)
```

获取指定线段的位置和相对模式。

### dgsLineSetItemWidth

```lua
bool dgsLineSetItemWidth(dgs-dxline line, int index, number/nil width)
```

设置指定线段的宽度。传入 nil 回退到元素默认 lineWidth。

### dgsLineGetItemWidth

```lua
number dgsLineGetItemWidth(dgs-dxline line, int index)
```

获取指定线段的宽度。

### dgsLineSetItemColor

```lua
bool dgsLineSetItemColor(dgs-dxline line, int index, number/nil color)
```

设置指定线段的颜色。传入 nil 回退到元素默认 color。

### dgsLineGetItemColor

```lua
number dgsLineGetItemColor(dgs-dxline line, int index)
```

获取指定线段的颜色。

---

## 线段数据结构

每条线段在内部存储为 table：

```lua
{ startX, startY, endX, endY, width, color, isRelative }
```

| 索引 | 字段 | 说明 |
|------|------|------|
| [1] | startX | 起点 X |
| [2] | startY | 起点 Y |
| [3] | endX | 终点 X |
| [4] | endY | 终点 Y |
| [5] | width | 线宽 |
| [6] | color | 颜色 (ARGB) |
| [7] | isRelative | 是否相对坐标 |

**相对坐标行为**:
- 当 `isRelative = true` 时，`endX = endX * w`, `endY = endY * h`
- 当 `startX,startY` 存在且 `isRelative = true` 时，`startX = startX * w`, `startY = startY * h`
- 若 `startX,startY` 为 nil 且非首条，则起点继承上一条线段的终点

---

## 内部渲染 (Renderer)

```lua
dgsRenderer["dgs-dxline"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
```

**渲染流程**:
1. 遍历 `eleData.lineData` 中的所有线段
2. 对每条线段，依次处理：
   - 确定起点：若有指定则用指定值，否则继承上一条终点（首条默认为 (0,0)）
   - 处理相对坐标：将起点/终点乘以区域宽/高
   - 应用父透明度：`applyColorAlpha(c, parentAlpha)`
3. 调用 `dxDrawLine(startX+x, startY+y, endX+x, endY+y, color, lineWidth, isPostGUI)` 绘制每条线段
4. 返回 `rndtgt, false, mx, my, 0, 0`（不拦截鼠标事件）

**重要特性**: 渲染器位于最后一行返回 `false` 表示该元素不参与鼠标命中检测。

---

## 使用示例

```lua
-- 创建基本线条
local line = dgsCreateLine(0, 0, 400, 300, false, nil, 2, 0xFFFF0000)

-- 添加线段（相对坐标）
dgsLineAddItem(line, 0, 0.5, 1, 0.5, 3, 0xFF00FF00, true)

-- 添加连接到前一条终点的线段
dgsLineAddItem(line, nil, nil, 1, 0, 2, 0xFF0000FF, true)
```

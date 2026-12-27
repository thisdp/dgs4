# DGS Chart 插件蓝图

## 基本信息

- **插件名称**: Chart (图表)
- **插件类型**: `dgs-dxchart`
- **文件位置**: `plugin/chart.lua`
- **分类**: 数据展示
- **依赖**: dgs-dxsvg (SVG 插件), dgs-dxcustomrenderer (自定义渲染器)

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                 dgsCreateChart(x, y, w, h, chartType)            │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │   dgsCreateImage (chartImage) + dgsCreateCustomRenderer   │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │         dgsCreateSVG(w, h) → svgDoc                │  │    │
│  │  │  ┌──────────────────────────────────────────────┐  │    │
│  │  │  │   defs                                        │  │    │
│  │  │  │   ├── grid (g)  ← gridHorizontal/Vertical[]  │  │    │
│  │  │  │   ├── line (g)  ← datasets[].polyline        │  │    │
│  │  │  │   └── axis (g)                                │  │    │
│  │  │  ├──────────────────────────────────────────────┤  │    │
│  │  │  │   uses: gridUse, lineUse, axisUse             │  │    │
│  │  │  │   axisLine (polyline)  ← 坐标轴线              │  │    │
│  │  │  └──────────────────────────────────────────────┘  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  │                                                          │    │
│  │  Custom Renderer Function:                               │    │
│  │  1. 检查 updateNextFrame → dgsChartUpdate                 │    │
│  │  2. dxDrawImage(svg) ← 渲染 SVG 图形                      │    │
│  │  3. dgsDrawText → 渲染 X/Y 轴标签和刻度                   │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │              chartProcessFunction["line"]                  │    │
│  │  ┌──────────────┬─────────────────────────────────────┐  │    │
│  │  │  .create()   │  .update()                          │  │    │
│  │  │  初始化所有    │  更新网格线/轴线/数据线               │  │    │
│  │  │  图表参数      │  动态增删网格线匹配数据量             │  │    │
│  │  └──────────────┴─────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxchart")
```

---

## 导出函数

### 创建函数

#### dgsCreateChart(x, y, w, h, chartType, relative, parent)

创建一个图表元素。

| 参数 | 类型 | 说明 |
|------|------|------|
| `x, y` | number | 位置 |
| `w, h` | number | 尺寸 |
| `chartType` | string | 图表类型 (目前仅支持 `"line"`) |
| `relative` | bool | 是否相对父元素 |
| `parent` | element | 父元素 |

**返回值**: `element` (dgs-dximage 元素, 类型标注为 `dgs-dxchart`)

**内部初始化**:
1. 创建 `dgsCreateCustomRenderer` (自定义渲染器)
2. 创建 `dgsCreateSVG(w, h)` 作为底层图形引擎
3. 创建 `dgsCreateImage` 承载自定义渲染器
4. SVG 和 CustomRenderer 通过 `dgsAttachToAutoDestroy` 绑定生命周期
5. 构建 SVG 结构: defs (grid/line/axis) + uses + axisLine
6. 设置 CustomRenderer 渲染函数 (见下文)

**触发事件**: `onDgsPluginCreate`

---

### 图表更新

#### dgsChartUpdate(chart)

执行图表数据更新，重绘所有图形元素。

**内部逻辑** (由 `chartProcessFunction["line"].update` 实现):

1. **更新轴线**: 调整 axisLine 的 points 属性
2. **计算数据范围**: 如果未设置 `axisYScaler`，遍历所有 dataset 找到 min/max
3. **动态网格线**: 根据 `axisYLines` 数量动态增减 `gridHorizontal` 中的 line 节点
4. **更新水平网格线**: 按比例均匀分布 Y 轴网格线
5. **更新垂直网格线**: 根据 labels 数量均匀分布 X 轴网格线
6. **更新数据线**: 遍历所有 datasets，计算每个数据点的 SVG 坐标位置

**坐标映射**:
```
svgX = bPosL + (i-1)/(labels-1) * (bPosR - bPosL)
svgY = bPosB - (dataValue - (-delta + minData)) / range * (bPosB - bPosT)
```

**延迟更新机制**: `updateNextFrame = true` → 下一次 CustomRenderer 渲染时调用 `dgsChartUpdate`

---

### 标签管理

#### dgsChartSetLabels(chart, name, labels)

设置图表的 X 轴标签。

| 参数 | 类型 | 说明 |
|------|------|------|
| `chart` | element | Chart 元素 |
| `name` | string | 标签名称 (存入 `labelName`) |
| `labels` | table | 标签数组 (字符串) |

---

### 数据集管理

#### dgsChartAddDataset(chart, name)

添加一个数据集 (一条数据线)。

| 参数 | 类型 | 说明 |
|------|------|------|
| `chart` | element | Chart 元素 |
| `name` | string | 数据集名称 |

**返回值**: `number` -- 数据集 ID (1-based)

**内部行为**: 在 SVG 中创建 polyline 节点，存入 `datasets[id] = {[0]=polyline, [1]={}, [2]=name}`

---

#### dgsChartRemoveDataset(chart, datasetID)

移除指定数据集。销毁对应的 SVG polyline 节点。

---

#### dgsChartDatasetSetLabel(chart, datasetID, name)

设置数据集的标签名称。

---

#### dgsChartDatasetSetStyle(chart, datasetID, style)

设置数据集的绘制样式。

| style 键 | 说明 | 映射属性 |
|----------|------|----------|
| `color` | 线条颜色 | SVG `stroke` |
| `width` | 线条宽度 | SVG `stroke-width` |

支持的其他键可通过 `dataSetStyle` 表映射：`{color=3, width=5}` (索引对应 datasets 内部存储位置)

---

#### dgsChartDatasetSetData(chart, datasetID, data)

设置数据集的完整数据。

| 参数 | 类型 | 说明 |
|------|------|------|
| `data` | table | 数据数组 (number[]) |

---

#### dgsChartDatasetAddData(chart, datasetID, data)

在数据集末尾追加一个数据点。

---

#### dgsChartDatasetRemoveData(chart, datasetID, index)

移除指定位置的数据点。`index` 为 nil 时移除最后一个。

---

#### dgsChartDatasetClearData(chart, datasetID)

清空数据集的所有数据。

---

## 自定义渲染器函数

```lua
dgsCustomRendererSetFunction(customRenderer, [[...]])
```

渲染函数执行以下操作：

**阶段 1 -- SVG 渲染**:
```lua
if eleData.updateNextFrame then dgsChartUpdate(chart) end
dxDrawImage(posX, posY, width, height, svg, rotation, ..., color, postGUI)
```

**阶段 2 -- X 轴标签渲染** (通过 `dgsDrawText`):
```lua
for i=1, #labels do
    local x = posX + bPosL + (i-1)/(#labels-1) * (bPosR - bPosL)
    local y = posY + bPosB + axisTextOffsetFromGrid
    dgsDrawText(labels[i], x, y, ..., "center", "top", ...)
end
```

**阶段 3 -- Y 轴刻度渲染**:
```lua
if renderBuffer.yScale then
    local yMin, yMax = renderBuffer.yScale[1], renderBuffer.yScale[2]
    for i=1, axisYLines+1 do
        local scaleText = (i-1)/axisYLines * range + yMin
        dgsDrawText(scaleText, x, y, ..., "right", "center", ...)
    end
end
```

---

## 内部数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxchart"` | 插件标识 |
| `chartType` | string | (参数) | 图表类型 |
| `svg` | element | - | SVG 元素引用 |
| `renderer` | element | - | CustomRenderer 元素引用 |
| `chartPadding` | table | `{5,20,20,5,false}` | 内边距 {top,bottom,left,right,relative} |
| `sampleType` | string | `"pointXY"` | 采样类型 |
| `labels` | table | `{}` | X 轴标签数组 |
| `datasets` | table | `{}` | 数据集数组 |
| `gridHorizontal` | table | `{}` | 水平网格线节点数组 |
| `gridVertical` | table | `{}` | 垂直网格线节点数组 |
| `enableGridHorizontal` | bool | `true` | 是否显示水平网格 |
| `enableGridVertical` | bool | `true` | 是否显示垂直网格 |
| `axisLineColor` | number | `white` | 轴线颜色 |
| `axisLineWidth` | number | `2` | 轴线宽度 |
| `axisTextColor` | number | `white` | 轴刻度文字颜色 |
| `axisTextSize` | table | `{1.5, 1.5}` | 轴刻度文字尺寸 |
| `axisTextFont` | element | systemFont | 轴刻度字体 |
| `axisTextOffsetFromGrid` | number | `10` | 刻度文字距网格偏移 |
| `axisYScaler` | table/nil | `nil` | 手动 Y 轴范围 `{min, max}`，nil=自动 |
| `axisYLines` | number | `10` | Y 轴网格线数量 |
| `gridLineColor` | number | `tocolor(200,200,200,255)` | 网格线颜色 |
| `gridLineWidth` | number | `1` | 网格线宽度 |
| `renderBuffer` | table | `{}` | 渲染缓冲区 (含 yScale) |
| `updateNextFrame` | bool | `true` | 下一帧需要更新 |
| `defs` | table | - | `{gridDef, lineDef, axisDef}` SVG defs 节点 |
| `uses` | table | - | `{gridUse, lineUse, axisUse}` SVG use 节点 |
| `axisLine` | xml-node | - | 坐标轴线的 polyline 节点 |

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | Chart 创建时 |

---

## 使用示例

```lua
-- 创建折线图
local chart = dgsCreateChart(100, 100, 600, 400, "line", false)

-- 设置 X 轴标签
dgsChartSetLabels(chart, "月份", {"1月", "2月", "3月", "4月", "5月", "6月"})

-- 添加数据集
local ds1 = dgsChartAddDataset(chart, "销售额")
local ds2 = dgsChartAddDataset(chart, "成本")

-- 设置数据
dgsChartDatasetSetData(chart, ds1, {100, 150, 200, 180, 250, 300})
dgsChartDatasetSetData(chart, ds2, {80, 90, 110, 100, 130, 150})

-- 设置数据集样式
dgsChartDatasetSetStyle(chart, ds1, {color = tocolor(0, 255, 0, 255), width = 3})
dgsChartDatasetSetStyle(chart, ds2, {color = tocolor(255, 0, 0, 255), width = 2})

-- 动态添加数据
dgsChartDatasetAddData(chart, ds1, 320)

-- 设置 Y 轴固定范围
dgsSetData(chart, "axisYScaler", {0, 500})

-- 设置轴样式
dgsSetData(chart, "axisLineColor", tocolor(255, 255, 255, 255))
dgsSetData(chart, "gridLineColor", tocolor(100, 100, 100, 255))
dgsSetData(chart, "axisYLines", 5)

-- 移除数据点
dgsChartDatasetRemoveData(chart, ds1, 3)
-- 或移除最后一个
dgsChartDatasetRemoveData(chart, ds2)

-- 清空数据集
dgsChartDatasetClearData(chart, ds1)

-- 删除整个数据集
dgsChartRemoveDataset(chart, ds2)
```

# dgs-dxgridlist 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dxgridlist`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxgridlist`
**中文描述**: DGS 网格列表元素。类似表格控件，支持列(Column)和行(Row)的二维数据展示。具备排序、多选、行/列/单元格选择模式、Section（分区标题行）、过滤、元素附加到单元格、滚动等功能。

数据结构索引定义：
```
glCol_text = 1, glCol_width = 2, glCol_widthSum = 3, glCol_textAlignment = 4,
glCol_textColor = 5, glCol_textColorCoded = 6, glCol_textScaleX = 7,
glCol_textScaleY = 8, glCol_textFont = 9

glRow_isSection = -5, glRow_identity = -4, glRow_bgImage = -3,
glRow_hoverable = -2, glRow_selectable = -1, glRow_bgColor = 0

glItem_text = 1, glItem_textColor = 2, glItem_textColorCoded = 3,
glItem_textScaleX = 4, glItem_textScaleY = 5, glItem_textFont = 6,
glItem_image = 7, glItem_hoverable = 8, glItem_selectable = 9,
glItem_attachedElement = 10, glItem_textAlignment = 11, glItem_textOffset = 12,
glItem_bgColor = 13, glItem_bgImage = 14, glItem_isSection = 15, glItem_columnOffset = 16
```

选择模式：
- 1: 行选择 (Row Selection)
- 2: 列选择 (Column Selection)
- 3: 单元格选择 (Cell Selection)

---

## 2. 创建函数

### dgsCreateGridList

**语法**:
```lua
element dgsCreateGridList(number x, number y, number width, number height [, bool relative = false, element parent = nil, number columnHeight, number bgColor, number columnTextColor, number columnColor, number normalRowColor, number hoveringRowColor, number selectedRowColor, material bgImage, material columnImage, material normalRowImage, material hoveringRowImage, material selectedRowImage])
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
| columnHeight | number | 否 | 样式值 | 列标题高度 |
| bgColor | number | 否 | 样式值 | 背景色 |
| columnTextColor | number | 否 | 样式值 | 列标题文本颜色 |
| columnColor | number | 否 | 样式值 | 列标题背景色 |
| normalRowColor | number | 否 | 样式值 | 普通行背景色 |
| hoveringRowColor | number | 否 | 样式值 | 悬停行背景色 |
| selectedRowColor | number | 否 | 样式值 | 选中行背景色 |
| bgImage | material | 否 | 样式值 | 背景图 |
| columnImage | material | 否 | 样式值 | 列标题背景图 |
| normalRowImage | material | 否 | 样式值 | 普通行背景图 |
| hoveringRowImage | material | 否 | 样式值 | 悬停行背景图 |
| selectedRowImage | material | 否 | 样式值 | 选中行背景图 |

**返回值**: `element` - 新创建的 dgs-dxgridlist 元素

---

## 3. 主要功能函数

### 3.1 列操作

| 函数 | 说明 |
|------|------|
| `dgsGridListAddColumn(gridlist, name, width, c, alignment)` | 添加列。c 可选指定位置，否则追加到最后 |
| `dgsGridListRemoveColumn(gridlist, c)` | 删除列 |
| `dgsGridListClearColumn(gridlist, notResetSelected, notResetScrollBar)` | 清空所有列 |
| `dgsGridListGetColumnCount(gridlist)` | 获取列数 |
| `dgsGridListSetColumnTitle(gridlist, c, name)` | 设置列标题 |
| `dgsGridListGetColumnTitle(gridlist, c)` | 获取列标题 |
| `dgsGridListSetColumnWidth(gridlist, c, width, relative)` | 设置列宽 |
| `dgsGridListGetColumnWidth(gridlist, c, relative)` | 获取列宽 |
| `dgsGridListGetColumnAllWidth(gridlist, c, relative, mode)` | 获取列累计宽度 |
| `dgsGridListAutoSizeColumn(gridlist, c, additionalLength, relative, isByItem)` | 自动调整列宽 |
| `dgsGridListSetColumnHeight(gridlist, height)` | 设置列标题高度 |
| `dgsGridListGetColumnHeight(gridlist)` | 获取列标题高度 |
| `dgsGridListSetColumnFont(gridlist, c, font, affectRow)` | 设置列字体 |
| `dgsGridListGetColumnFont(gridlist, c)` | 获取列字体 |
| `dgsGridListSetColumnAlignment(gridlist, c, align, affectRow)` | 设置列对齐 |
| `dgsGridListGetColumnAlignment(gridlist, c)` | 获取列对齐 |
| `dgsGridListSetColumnTextColor(gridlist, c, ...)` | 设置列文本颜色 |
| `dgsGridListGetColumnTextColor(gridlist, c, notSplit)` | 获取列文本颜色 |
| `dgsGridListSetColumnTextSize(gridlist, c, sx, sy)` | 设置列文本尺寸 |
| `dgsGridListGetColumnTextSize(gridlist, c)` | 获取列文本尺寸 |
| `dgsGridListSetColumnRelative(gridlist, relative, transform)` | 设置列宽是否为相对值 |
| `dgsGridListGetColumnRelative(gridlist)` | 获取列宽相对模式 |
| `dgsGridListGetEnterColumn(gridlist)` | 获取当前进入的列 |

### 3.2 行操作

| 函数 | 说明 |
|------|------|
| `dgsGridListAddRow(gridlist, r, ...)` | 添加行 |
| `dgsGridListInsertRowAfter(gridlist, r, ...)` | 在指定行后插入 |
| `dgsGridListAddRows(gridlist, r, table, isRawData)` | 批量添加行 |
| `dgsGridListRemoveRow(gridlist, r)` | 删除行 |
| `dgsGridListClearRow(gridlist, notResetSelected, notResetScrollBar)` | 清空所有行 |
| `dgsGridListGetRowCount(gridlist)` | 获取行数 |
| `dgsGridListSetRowID(gridlist, r, id)` | 设置行标识 |
| `dgsGridListGetRowID(gridlist, r)` | 获取行标识 |
| `dgsGridListFindRowByID(gridlist, id, position)` | 根据 ID 查找行 |
| `dgsGridListSetRowSelectable(gridlist, r, state)` | 设置行是否可选 |
| `dgsGridListGetRowSelectable(gridlist, r)` | 获取行是否可选 |
| `dgsGridListSetRowHoverable(gridlist, r, state)` | 设置行是否可悬停 |
| `dgsGridListGetRowHoverable(gridlist, r)` | 获取行是否可悬停 |
| `dgsGridListSetRowAsSection(gridlist, r, enabled, enableMouse)` | 设置行是否为分区标题 |
| `dgsGridListSetRowBackGroundColor(gridlist, r, nClr, sClr, cClr)` | 设置行三态背景色 |
| `dgsGridListGetRowBackGroundColor(gridlist, r)` | 获取行三态背景色 |
| `dgsGridListSetRowBackGroundImage(gridlist, r, nImg, sImg, cImg)` | 设置行三态背景图 |
| `dgsGridListGetRowBackGroundImage(gridlist, r)` | 获取行三态背景图 |

### 3.3 单元格操作

| 函数 | 说明 |
|------|------|
| `dgsGridListSetItemText(gridlist, r, c, text, isSection)` | 设置单元格文本 |
| `dgsGridListSetItemData(gridlist, r, c, data, ...)` | 设置单元格附加数据 |
| `dgsGridListGetItemData(gridlist, r, c, key)` | 获取单元格附加数据 |
| `dgsGridListSetItemFont(gridlist, r, c, font)` | 设置单元格字体 |
| `dgsGridListGetItemFont(gridlist, r, c)` | 获取单元格字体 |
| `dgsGridListSetItemTextSize(gridlist, r, c, sx, sy)` | 设置单元格文本尺寸 |
| `dgsGridListGetItemTextSize(gridlist, r, c)` | 获取单元格文本尺寸 |
| `dgsGridListSetItemAlignment(gridlist, r, c, align)` | 设置单元格对齐 |
| `dgsGridListGetItemAlignment(gridlist, r, c)` | 获取单元格对齐 |
| `dgsGridListSetItemSelectable(gridlist, r, c, state)` | 设置单元格是否可选 |
| `dgsGridListGetItemSelectable(gridlist, r, c)` | 获取单元格是否可选 |
| `dgsGridListSetItemHoverable(gridlist, r, c, state)` | 设置单元格是否可悬停 |
| `dgsGridListGetItemHoverable(gridlist, r, c)` | 获取单元格是否可悬停 |
| `dgsGridListSetItemImage(gridlist, r, c, image, ...)` | 设置单元格图片 |
| `dgsGridListRemoveItemImage(gridlist, r, c)` | 移除单元格图片 |
| `dgsGridListGetItemImage(gridlist, r, c)` | 获取单元格图片 |
| `dgsGridListSetItemAsSection(gridlist, r, c, enabled)` | 设置单元格为分区 |

### 3.4 排序功能

| 函数 | 说明 |
|------|------|
| `dgsGridListSetSortFunction(gridlist, str/func)` | 设置排序函数 |
| `dgsGridListSetSortEnabled(gridlist, state)` | 启用/禁用排序 |
| `dgsGridListGetSortEnabled(gridlist)` | 获取排序是否启用 |
| `dgsGridListSetSortColumn(gridlist, c)` | 设置排序列 |
| `dgsGridListGetSortColumn(gridlist)` | 获取排序列 |
| `dgsGridListSetAutoSortEnabled(gridlist, state)` | 启用/禁用自动排序 |
| `dgsGridListGetAutoSortEnabled(gridlist)` | 获取自动排序状态 |
| `dgsGridListSort(gridlist, sortColumn)` | 手动执行排序 |

内置排序函数：
- `greaterUpper` / `greaterLower` - 字符串升序/降序
- `numGreaterUpper` / `numGreaterLower` - 数字优先排序
- `numGreaterUpperNumFirst` / `numGreaterLowerNumFirst`
- `numGreaterUpperStrFirst` / `numGreaterLowerStrFirst`
- `longerUpper` / `longerLower` - 按字符串长度排序

### 3.5 选择功能

| 函数 | 说明 |
|------|------|
| `dgsGridListSetSelectionMode(gridlist, mode)` | 设置选择模式(1/2/3) |
| `dgsGridListGetSelectionMode(gridlist)` | 获取选择模式 |
| `dgsGridListSetMultiSelectionEnabled(gridlist, bool)` | 设置是否多选 |
| `dgsGridListGetMultiSelectionEnabled(gridlist)` | 获取是否多选 |
| `dgsGridListSetNavigationEnabled(gridlist, state)` | 设置键盘导航 |
| `dgsGridListGetNavigationEnabled(gridlist)` | 获取键盘导航状态 |

### 3.6 滚动相关

| 函数 | 说明 |
|------|------|
| `dgsGridListGetScrollBar(gridlist)` | 获取滚动条元素 |
| `dgsGridListSetScrollPosition(gridlist, vertical, horizontal)` | 设置滚动位置 |
| `dgsGridListGetScrollPosition(gridlist)` | 获取滚动位置 |
| `dgsGridListScrollTo(gridlist, r, c, smoothMove)` | 滚动到指定行列 |
| `dgsGridListResetScrollBarPosition(gridlist, vertical, horizontal)` | 重置滚动条位置 |
| `dgsGridListSetScrollBarState(gridlist, v, h)` | 设置滚动条强制状态 |

### 3.7 附加元素

| 函数 | 说明 |
|------|------|
| `dgsAttachToGridList(element, gridlist, r, c)` | 将元素附加到单元格 |
| `dgsGetAttachedGridList(element)` | 获取元素附加的网格列表信息 |
| `dgsDetachFromGridList(element)` | 从网格列表分离元素 |
| `dgsGridListClear(gridlist, clearRow, clearColumn)` | 清空行和/或列 |

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| autoSort | `PArg.Bool` | 数据变化时自动排序 |
| bgOffset | `PArg.Number` | 背景偏移 |
| bgColor | `PArg.Color` | 背景色 |
| bgImage | `PArg.Number` | 背景图 |
| clip | `PArg.Bool` | 裁剪子元素 |
| columnColor | `PArg.Color` | 列标题背景色 |
| columnHeight | `PArg.Number` | 列标题高度 |
| columnImage | `PArg.Material` | 列标题背景图 |
| columnOffset | `PArg.Number` | 列偏移 |
| columnRelative | `PArg.Bool` | 列宽是否相对 |
| columnShadow | 复合类型 | 列标题文本阴影 |
| columnTextColor | `PArg.Color` | 列标题文本颜色 |
| columnTextPosOffset | `{PArg.Number, PArg.Number}` | 列文本位置偏移 |
| columnTextSize | `{PArg.Number, PArg.Number}` | 列文本尺寸 |
| columnWordBreak | `PArg.Bool` | 列文本自动换行 |
| colorCoded | `PArg.Bool` | 是否颜色编码 |
| defaultColumnOffset | `PArg.Number` | 默认列偏移 |
| defaultSortFunctions | `{PArg.String, PArg.String}` | 默认排序函数名 |
| defaultSortIcons | `{PArg.String, PArg.String}` | 默认排序图标 |
| enableNavigation | `PArg.Bool` | 键盘导航 |
| font | `PArg.Font + PArg.String` | 字体 |
| leading | `PArg.Number` | 行间距 |
| multiSelection | `PArg.Bool` | 多选 |
| moveHardness | `{PArg.Number, PArg.Number}` | 滚动动画硬度 {慢, 快} |
| rowColorTemplate | `PArg.Table` | 行颜色模板 |
| rowColor | `{PArg.Color, PArg.Color, PArg.Color}` | 行三态背景色 |
| rowHeight | `PArg.Number` | 行高度 |
| rowImage | `{PArg.Material x3}` | 行三态背景图 |
| rowMoveOffset | `PArg.Number` | 行滚动偏移 |
| rowShadow | 复合类型 | 行文本阴影 |
| rowTextColor | `{PArg.Color x3}` 或 `PArg.Color` | 行文本颜色 |
| rowTextPosOffset | `{PArg.Number, PArg.Number}` | 行文本位置偏移 |
| rowTextSize | `{PArg.Number, PArg.Number}` | 行文本尺寸 |
| rowWordBreak | `PArg.Bool` | 行文本自动换行 |
| rowImageStyle | `PArg.Nil + PArg.Number` | 行图片样式 |
| scrollBarState | `{PArg.Bool/nil, PArg.Bool/nil}` | 滚动条强制状态 |
| scrollBarThick | `PArg.Number` | 滚动条厚度 |
| scrollBarLength | 复合类型 | 滚动条滑块长度 |
| scrollSize | `PArg.Number` | 滚动速度 |
| sectionColumnOffset | `PArg.Number` | 分区列偏移 |
| sectionFont | `PArg.Font + PArg.String` | 分区字体 |
| selectionMode | `PArg.Number` | 选择模式 (1/2/3) |
| selectedColumn | `PArg.Number` | 当前选中列 |
| sortColumn | `PArg.Number/nil` | 排序列 |
| sortEnabled | `PArg.Bool` | 排序开关 |

---

## 5. 事件

- `onDgsGridListSelect` - 选择发生变化（触发内部 `dgsGridListCheckSelect`）
- `onDgsElementScroll` - 滚动事件
- `onDgsMouseClick` / `onDgsMouseClickUp` - 鼠标交互
- `onDgsMouseEnter` / `onDgsMouseLeave` - 悬停/离开行

---

## 6. 状态机

### 6.1 选择模式
```
selectionMode:
  1: Row - 选中整行
  2: Column - 选中整列
  3: Cell - 选中单个单元格
```

### 6.2 行状态
```
  普通(Normal) --> 悬停(Hovering) --> 选中(Selected)
```
对应三态颜色/图片：
- 普通: `rowColor[1]` / `rowImage[1]`
- 悬停: `rowColor[2]` / `rowImage[2]`
- 选中: `rowColor[3]` / `rowImage[3]`

### 6.3 排序状态
- `autoSort = true`: 数据变化时自动排序
- `nextRenderSort = true`: 标记下一帧渲染前需要排序
- `sortColumn`: 指定排序列
- `sortFunction`: 自定义排序函数

### 6.4 过滤状态
- `filter`: 过滤条件
- `filterLogic`: "or" 或 "and"
- `rowData.isFiltered`: 是否启用过滤
- `rowData.filteredData`: 过滤后的数据

---

## 7. 内部渲染逻辑概述

GridList 渲染使用两个 RenderTarget：
1. **columnRT**: 列标题区域，大小 `{relSizX, columnHeight}`
2. **rowRT**: 行数据区域，大小 `{relSizX, rowShowRange}`

渲染流程：
1. 绘制列标题到 columnRT
2. 计算可见行范围（FromTo）
3. 遍历可见行：
   - 绘制行背景色/图（三态）
   - 绘制各列文本/图片
   - 绘制选中高亮
4. 将 RT 渲染到主目标

---

## 8. 样式属性（style.gridlist）

| 样式属性 | 类型 | 说明 |
|----------|------|------|
| columnHeight | number | 列标题高度 |
| bgColor | number | 背景色 |
| bgImage | material | 背景图 |
| bgOffset | number | 背景偏移 |
| columnColor | number | 列标题背景色 |
| columnTextColor | number | 列标题文本颜色 |
| columnTextSize | `{number, number}` | 列标题文本尺寸 |
| columnOffset | number | 列偏移 |
| columnImage | material | 列标题背景图 |
| defaultColumnOffset | number | 默认列偏移 |
| sectionColumnOffset | number | 分区列偏移 |
| rowColor | `{number, number, number}` | 行三态颜色 |
| rowImage | `{material, material, material}` | 行三态背景图 |
| rowHeight | number | 行高度 |
| rowTextSize | `{number, number}` | 行文本尺寸 |
| rowTextColor | number | 行文本颜色 |
| scrollBarThick | number | 滚动条厚度 |
| scrollBarAlignment | `{string, string}` | 滚动条对齐 |

---

## 9. 附加说明

- **列数据结构**: `columnData[c]` 包含 width（当前列宽）、widthSum（累计宽度，用于快速定位）
- **行数据结构**: `rowData[r]` 包含行级属性和每个单元格的数据
- **元素附加**: `dgsAttachToGridList` 允许将任意 DGS 元素（如按钮、图像）附加到单元格中，附加的元素位置会跟随网格列表滚动
- **分区行(Section)**: 通过 `dgsGridListSetRowAsSection` 设置，section 行默认不可选不可悬停，可使用 sectionFont 和 sectionColumnOffset
- **排序环境**: 排序函数运行在隔离的环境中，可访问 `self`（gridlist）、`dgsElementData` 和全局变量

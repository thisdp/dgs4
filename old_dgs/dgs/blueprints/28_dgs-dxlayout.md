# dgs-dxlayout 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxlayout` (布局容器)
- **源文件**: `Core/layout.lua` (263 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxlayout`
- **功能描述**: 自动布局容器。将子元素按水平或垂直方向自动排列，支持动态添加/移除子元素、排序优先级和自定义布局样式函数。

---

## 布局系统

Layout 的核心是内置布局样式函数，存储于 `builtinLayoutStyle` 表中。

### 内置布局样式

| 样式名 | 描述 |
|--------|------|
| `"horizontal"` | 水平布局：子元素从左到右排列，layout 高度自动适配最高子元素 |
| `"vertical"` | 垂直布局：子元素从上到下排列，layout 宽度自动适配最宽子元素 |

### 自定义布局样式

可通过 `dgsCreateLayout` 传入自定义字符串（Lua 函数代码），动态加载布局样式。

自定义样式需提供：
```lua
{
    onItemAdd = function(layout, item, id, updateOnly) ... end,
    onItemRemove = function(layout, item, id) ... end,
}
```

---

## 创建函数

### dgsCreateLayout(...)

**文件位置**: `Core/layout.lua:114`

**函数签名**:
```lua
element dgsCreateLayout(
    number x, number y, number w, number h,
    string/table layoutStyle,
    [bool relative, element parent]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | layoutStyle | string/table | 是 | 布局样式名("horizontal"/"vertical")或自定义函数代码字符串 |
| 6 | relative | bool | 否 | 是否相对 |
| 7 | parent | element | 否 | 父元素 |

**布局样式加载流程**:
1. 若 `builtinLayoutStyle[layoutStyle]` 存在，直接使用内置样式
2. 否则通过 `loadstring("return "..layoutStyle)` 动态加载
3. 加载的代码应返回 `{onItemAdd=func, onItemRemove=func}` 表
4. 设置 `childOutsideHit = true`
5. 注册 `onDgsCreate` 和 `onDgsDestroy` 事件处理子元素自动管理

---

## 函数 API

### 布局管理

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsLayoutUpdate(layout)` | 强制更新布局: 按 sortPriority 排序后重新排列所有子元素 | `:176` |
| `dgsLayoutAddItem(layout, item, sortPriority)` | 添加子元素到布局: sortPriority越大越靠前 | `:191` |
| `dgsLayoutRemoveItem(layout, item)` | 从布局中移除子元素 | `:234` |
| `dgsLayoutGetItemIndex(layout, item)` | 获取子元素在布局中的位置索引 | `:251` |
| `dgsLayoutSetItemSortPriority(item, sortPriority)` | 设置子元素的排序优先级 | `:215` |
| `dgsLayoutGetItemSortPriority(item)` | 获取子元素的排序优先级 | `:226` |

### 自动管理事件

#### dgsLayoutChildrenCreateHandler()

**位置**: `layout.lua:166`

当 layout 下创建了子元素时（`onDgsCreate` 事件），自动调用 `dgsLayoutAddItem` 将新子元素加入布局。

#### dgsLayoutChildrenDestroyHandler()

**位置**: `layout.lua:171`

当 layout 下子元素被销毁时（`onDgsDestroy` 事件），自动调用 `dgsLayoutRemoveItem` 将其移除。

---

## 内置布局算法详解

### horizontal.onItemAdd

```
伪代码:
    itemWidth = 0
    maxItemHeight = 0
    for i = 1 to id-1 do:
        itemWidth += layoutData[i].absSize[1] + spacing[1]
        maxItemHeight = max(maxItemHeight, layoutData[i].absSize[2])
    
    -- 放置当前元素
    dgsSetPosition(item, itemWidth, 0, false)
    
    -- 调整 layout 尺寸
    dgsSetSize(layout, itemWidth + item.absSize[1], maxItemHeight, false)
```

### horizontal.onItemRemove

```
伪代码:
    -- 重新排列所有剩余元素
    itemWidth = 0
    maxItemHeight = 0
    for i = 1 to id-1 do: (已移除的元素前的项不变)
        itemWidth += ...; maxItemHeight = max(...)
    for i = id+1 to #layoutData do: (重排移除元素后的所有项)
        dgsSetPosition(layoutData[i], itemWidth, 0, false)
        itemWidth += layoutData[i].absSize[1] + spacing[1]
        maxItemHeight = max(maxItemHeight, layoutData[i].absSize[2])
    
    dgsSetSize(layout, itemWidth - spacing[1], maxItemHeight, false)
```

### vertical.onItemAdd / vertical.onItemRemove

逻辑与 horizontal 相同，将 X 轴计算替换为 Y 轴：
- 位置: `dgsSetPosition(item, 0, itemHeight, false)`
- 尺寸: `dgsSetSize(layout, maxItemWidth, itemHeight + item.absSize[2], false)`

---

## 排序优先级系统

- 每个子元素可通过 `dgsLayoutSetItemSortPriority(item, priority)` 设置优先级
- 优先级数值越大，排列越靠前
- 默认未设置时优先级为 0
- `dgsLayoutUpdate` 执行时按优先级降序排列

---

## 内部渲染逻辑

### 渲染器 (`layout.lua:261`)

```lua
dgsRenderer["dgs-dxlayout"] = function(source, x, y, w, h, ...)
    return rndtgt, false, mx, my, 0, 0
end
```

Layout 本身**不绘制任何内容**，是一个纯布局容器。其子元素由正常的 DGS 渲染循环独立渲染。

---

## 注册属性

dgs-dxlayout 在代码中**没有调用 `dgsRegisterProperties`**，即没有注册任何专门属性。但内部数据包含：

| 数据字段 | 类型 | 默认值 | 说明 |
|----------|------|--------|------|
| onItemAdd | function | 布局样式提供 | 添加项时的回调 |
| onItemRemove | function | 布局样式提供 | 移除项时的回调 |
| spacing | `{Number, Number}` | `{5,5}` | 子元素间距: {水平, 垂直} |
| hideInvisible | `Bool` | false | 是否隐藏不可见元素 |
| layoutData | `Table` | `{}` | 子元素有序数组 |
| autoUpdate | `Bool` | true | 是否自动更新布局 |
| sortPriority | `Table` | `{}` | 排序优先级映射: {[item]=priority} |

---

## 事件

Layout 不触发任何专门事件，子元素的创建/销毁通过内置的 `onDgsCreate` / `onDgsDestroy` 事件自动管理。

---

## 样式属性

dgs-dxlayout 在 styleSettings.txt 中**没有专门的样式段**，因为它不绘制任何视觉内容。所有视觉属性依赖其父元素的渲染系统。

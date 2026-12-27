# dgs-dxselector 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxselector` (选择器)
- **源文件**: `Core/selector.lua` (573 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxselector`
- **功能描述**: 带左右箭头的数值/文本选择器。通过左右箭头按钮或鼠标滚轮切换选中项。支持水平和垂直两种布局方向，可自定义箭头图片、颜色和文本。

---

## 内部结构

```
   水平布局 (isHorizontal=true)
   ┌──────────────────────────────────────┐
   │  ◄ ←左箭头  │  当前项文本  │  右箭头► │
   │  selectorXX │  (居中显示)  │ selectorX│
   └──────────────────────────────────────┘

   垂直布局 (isHorizontal=false)
   ┌────────────┐
   │  ▲ 上箭头   │
   ├────────────┤
   │  当前项文本  │
   ├────────────┤
   │  ▼ 下箭头   │
   └────────────┘
```

- 左右/上下箭头各有独立的图片和颜色（三态：Normal/Hover/Click）
- 支持 `isReversed` 反转箭头方向

---

## 项数据结构

```lua
itemData[i] = {
    [Selector_itemText]       = 1,   -- 文本
    [Selector_itemAlignment]  = 2,   -- {horizAlign, vertAlign}
    [Selector_itemTextColor]  = 3,   -- 颜色
    [Selector_itemColorCoded] = 4,   -- 颜色代码
    [Selector_itemTextScaleX] = 5,   -- 文本尺寸X
    [Selector_itemTextScaleY] = 6,   -- 文本尺寸Y
    [Selector_itemFont]       = 7,   -- 字体
    [Selector_itemData]       = 8,   -- 关联数据表
    [Selector_itemImage]      = 9,   -- 项图片 {image,color,offx,offy,w,h,relative}
    _translation_text         = table, -- 多语言翻译原表
}
```

---

## 创建函数

### dgsCreateSelector(...)

**文件位置**: `Core/selector.lua:69`

**函数签名**:
```lua
element dgsCreateSelector(
    number x, number y, number w, number h,
    [bool relative, element parent, int textColor,
     number scaleX, number scaleY,
     number shadowOffsetX, number shadowOffsetY, int shadowColor]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | relative | bool | 否 | 是否相对 |
| 6 | parent | element | 否 | 父元素 |
| 7 | textColor | int | 否 | 项文本颜色 |
| 8 | scaleX | number | 否 | 文本水平缩放 |
| 9 | scaleY | number | 否 | 文本垂直缩放 |
| 10 | shadowOffsetX | number | 否 | 阴影X偏移 |
| 11 | shadowOffsetY | number | 否 | 阴影Y偏移 |
| 12 | shadowColor | int | 否 | 阴影颜色 |

---

## 函数 API

### 状态管理

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsSelectorSetSelectedItem(selector, i)` | 设置选中项，触发 onDgsSelectorSelect | `:189` |
| `dgsSelectorGetSelectedItem(selector)` | 获取选中项索引（-1表示无选中） | `:198` |

### 项管理

| 函数 | 描述 |
|------|------|
| `dgsSelectorAddItem(selector, text, pos)` | 添加项，返回位置索引 |
| `dgsSelectorRemoveItem(selector, i)` | 删除项（自动调整 select） |
| `dgsSelectorClear(selector)` | 清除所有项（select=-1） |

### 项属性管理

| 函数 | 描述 |
|------|------|
| `dgsSelectorGetItemText(selector, i, retTransOrig)` | 获取项文本 (retTransOrig返回多语言原表) |
| `dgsSelectorSetItemText(selector, i, text)` | 设置项文本 |
| `dgsSelectorSetItemData(selector, i, ...)` | 设置项关联数据 (key-value 或 单值) |
| `dgsSelectorGetItemData(selector, i, ...)` | 获取项关联数据 |
| `dgsSelectorSetItemColor(selector, i, color)` | 设置项文本颜色 |
| `dgsSelectorGetItemColor(selector, i)` | 获取项文本颜色 |
| `dgsSelectorSetItemFont(selector, i, font)` | 设置项字体 |
| `dgsSelectorGetItemFont(selector, i)` | 获取项字体 |
| `dgsSelectorSetItemTextSize(selector, i, sizeX, sizeY)` | 设置项文本尺寸 |
| `dgsSelectorGetItemTextSize(selector, i)` | 获取项文本尺寸 |
| `dgsSelectorSetItemAlignment(selector, i, alignX, alignY)` | 设置项文本对齐 |
| `dgsSelectorGetItemAlignment(selector, i)` | 获取项文本对齐 |
| `dgsSelectorSetItemImage(selector, i, image, color, offx, offy, w, h, relative)` | 设置项图片 |
| `dgsSelectorGetItemImage(selector, i)` | 获取项图片数据 |
| `dgsSelectorRemoveItemImage(selector, i)` | 移除项图片 |

---

## 注册属性 (dgsRegisterProperties)

| 属性名 | 参数格式 | 默认值 | 说明 |
|--------|----------|--------|------|
| alignment | `{String, String}` | `{"center","center"}` | 文本对齐 |
| clip | `Bool` | false | 裁剪 |
| colorCoded | `Bool` | false | 颜色代码 |
| enableScroll | `Bool` | true | 允许滚轮切换 |
| font | `Font+String` | nil | 字体 |
| isHorizontal | `Bool` | true | 水平/垂直布局 |
| isReversed | `Bool` | false | 反转箭头方向 |
| itemTextColor | `Color` | 样式定义 | 项文本颜色 |
| itemTextSize | `{Number, Number}` | `{1,1}` | 项文本尺寸 |
| placeHolder | `String` | `"-"` | 无选中时的占位文本 |
| select | `Number` | -1 | 选中项索引 |
| selectorImageColorLeft | `{Color,Color,Color}` | nil | 左箭头图片颜色 (Normal/Hover/Click) |
| selectorImageLeft | `{Material+Nil,Material+Nil,Material+Nil}` | nil | 左箭头图片 |
| selectorImageColorRight | `{Color,Color,Color}` | nil | 右箭头图片颜色 |
| selectorImageRight | `{Material+Nil,Material+Nil,Material+Nil}` | nil | 右箭头图片 |
| selectorSize | `{Number,Number,Bool}` | `{nil,1,true}` | 箭头大小: {尺寸, 备选, 是否相对} |
| selectorText | `{String, String}` | `{"<",">"}` | 箭头文本: {左, 右} |
| selectorTextColor | `{Color,Color,Color}` | 样式定义 | 箭头文本颜色 (Normal/Hover/Click) |
| selectorTextSize | `{Number, Number}` | `{1,1}` | 箭头文本尺寸 |
| shadow | `{Number,Number,Color,Bool+Nil}+Nil` | 创建参数 | 文本阴影 |
| subPixelPositioning | `Bool` | false | 子像素定位 |
| text | `Text` | - | (未在代码中直接使用) |
| textColor | `Color` | - | (未在代码中直接使用) |
| textSize | `{Number,Number}` | - | (未在代码中直接使用) |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsSelectorSelect` | 选中项变更时 | source, newIndex, prevIndex |

---

## 内部渲染逻辑

### 渲染器 (`selector.lua:425`)

1. **滚动注册**: 若 `enableScroll` 且 hit 为自己，设为 `topScrollable`
2. **尺寸计算**: 根据 `isHorizontal` 和 `selectorSize` 计算箭头区域尺寸
3. **交互判定**:
   - 鼠标位置在左箭头区域 -> `preEnterData=1` (或反转时=3)
   - 鼠标位置在右箭头区域 -> `preEnterData=3` (或反转时=1)
   - 鼠标位置在中间内容区 -> `preEnterData=2`
4. **点击状态叠加**: 若 `MouseData.selectorClickData` 存在，对应区域的 state=3
5. **Hover状态**: 非点击时，`selectorTextColors[preEnterData]=2`，其他区域=1
6. **当前项渲染**:
   - 若有选中项，渲染该项的图片和文本
   - 无选中项时，渲染 `placeHolder` 占位文本
7. **箭头渲染**:
   - 水平布局: 左箭头在左侧，右箭头在右侧
   - 垂直布局: 上箭头在顶部，下箭头在底部
   - 绘制箭头图片(若有) + 箭头文本

### 鼠标滚轮 (`selector.lua:407`)

- `isWheelDown=true` 时 `itemIndex=current+1`（isReversed时方向反向）
- 支持 `circularNavigation` 循环导航（超出范围时回绕）
- 否则 clamp 到有效范围

---

## 样式属性 (styleSettings.txt selector 段)

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| itemTextColor | `tocolor(255,255,255,255)` | 项文本颜色 |
| selectorText | `{"<",">"}` | 箭头文本 |
| selectorTextColor | `{white, blue, blue}` | 箭头文本三态颜色 |
| selectorImageLeft | `{nil,nil,nil}` | 左箭头三态图片 |
| selectorImageColorLeft | `{nil,nil,nil}` | 左箭头三态图片颜色 |
| selectorImageRight | `{nil,nil,nil}` | 右箭头三态图片 |
| selectorImageColorRight | `{nil,nil,nil}` | 右箭头三态图片颜色 |
| font | `false` | 使用系统字体 |
| selectorTextSize | `{1,1}` | 箭头文本尺寸 |
| itemTextSize | `{1,1}` | 项文本尺寸 |

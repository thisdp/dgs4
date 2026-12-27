# dgs-dxcombobox 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxcombobox` (组合框/下拉框)
- **子类型**: `dgs-dxcombobox-Box` (下拉框弹出层)
- **源文件**: `Core/combobox.lua` (1276 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxcombobox` / `dgs-dxcombobox-Box`
- **功能描述**: 下拉选择框控件。由主框体（显示当前选中项）和弹出盒子（显示所有可选项目）两部分组成。内部自动管理一个 ScrollBar 用于列表滚动，支持项排序、编辑模式、平滑滚动等高级特性。

---

## 内部结构

```
┌──────────────────────────────────────┐
│  dgs-dxcombobox                      │
│  ┌─────────────────────┬──────────┐  │
│  │  文本框/编辑框       │  箭头按钮 │  │
│  │  (textBox/edit)     │  (arrow) │  │
│  └─────────────────────┴──────────┘  │
│  ┌──────────────────────────────┐    │
│  │  dgs-dxcombobox-Box          │    │
│  │  ┌────────────────────┬───┐  │    │
│  │  │  项列表渲染区       │SB │  │    │
│  │  │  (render target)   │   │  │    │
│  │  └────────────────────┴───┘  │    │
│  └──────────────────────────────┘    │
│         ScrollBar (垂直)              │
└──────────────────────────────────────┘
```

---

## 项数据结构

```lua
itemData[i] = {
    [-8] = ComboBox_itemMultiData,    -- 多键数据表 {key=value, ...}
    [-7] = ComboBox_itemSingleData,   -- 单值数据
    [-6] = ComboBox_itemImage,        -- 内置图片: {image,color,offx,offy,w,h,relative}
    [-5] = ComboBox_itemColorCoded,   -- 颜色代码开关
    [-4] = ComboBox_itemFont,         -- 项字体
    [-3] = ComboBox_itemTextScale,    -- {scaleX, scaleY} 文本尺寸
    [-2] = ComboBox_itemTextColor,    -- 文本颜色
    [-1] = ComboBox_itemBackGroundImage, -- 背景图片 {def,hov,sel}
    [0]  = ComboBox_itemBackGroundColor,  -- 背景颜色 {def,hov,sel}
    [1]  = ComboBox_itemText,         -- 文本内容
}
```

---

## 创建函数

### dgsCreateComboBox(...)

**文件位置**: `Core/combobox.lua:97`

**函数签名**:
```lua
element dgsCreateComboBox(
    number x, number y, number w, number h,
    string/table caption,
    [bool relative, element parent, number itemHeight,
     int textColor, number scaleX, number scaleY,
     material nImage, material hImage, material cImage,
     int nColor, int hColor, int cColor]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | caption | string/table | 否 | 默认显示文本 |
| 6 | relative | bool | 否 | 是否相对（如果相对则限制坐标范围） |
| 7 | parent | element | 否 | 父元素 |
| 8 | itemHeight | number | 否 | 项高度 |
| 9 | textColor | int | 否 | 文本颜色 |
| 10 | scaleX | number | 否 | 文本水平缩放 |
| 11 | scaleY | number | 否 | 文本垂直缩放 |
| 12 | nImage | material | 否 | 按钮正常态图片 |
| 13 | hImage | material | 否 | 按钮悬停态图片 |
| 14 | cImage | material | 否 | 按钮点击态图片 |
| 15 | nColor | int | 否 | 按钮正常态颜色 |
| 16 | hColor | int | 否 | 按钮悬停态颜色 |
| 17 | cColor | int | 否 | 按钮点击态颜色 |

**创建时自动生成的子元素**:
- `dgs-dxcombobox-Box`: 弹出盒子（不可见）
- `dgs-dxscrollbar`: 垂直滚动条（隐藏在 Box 内部）

---

## 函数 API

### 状态管理

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsComboBoxSetState(combobox, state)` | 打开/关闭下拉列表 | `:627` |
| `dgsComboBoxGetState(combobox)` | 获取下拉列表展开状态 | `:632` |
| `dgsComboBoxSetSelectedItem(combobox, i)` | 设置选中项 (i=索引, -1=清除) | `:673` |
| `dgsComboBoxGetSelectedItem(combobox)` | 获取选中项索引 | `:687` |

### 项管理

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsComboBoxAddItem(combobox, text)` | 添加项，返回新项索引 | `:385` |
| `dgsComboBoxRemoveItem(combobox, i)` | 删除项 | `:637` |
| `dgsComboBoxClear(combobox)` | 清除所有项 | `:650` |
| `dgsComboBoxGetItemCount(combobox)` | 获取项数量 | `:479` |

### 项属性管理

| 函数 | 参数 | 描述 |
|------|------|------|
| `dgsComboBoxSetItemText(combobox, i, text)` | i, text | 设置项文本 |
| `dgsComboBoxGetItemText(combobox, i)` | i | 获取项文本 |
| `dgsComboBoxSetItemData(combobox, i, data, ...)` | i, data 或 i, key, value | 设置项关联数据 |
| `dgsComboBoxGetItemData(combobox, i, key)` | i, [key] | 获取项关联数据 |
| `dgsComboBoxSetItemColor(combobox, i, color)` | i, color | 设置项文本颜色 |
| `dgsComboBoxGetItemColor(combobox, i)` | i | 获取项文本颜色 |
| `dgsComboBoxSetItemFont(combobox, i, font)` | i, font | 设置项字体 |
| `dgsComboBoxGetItemFont(combobox, i)` | i | 获取项字体 |
| `dgsComboBoxSetItemImage(combobox, i, image, color, offx, offy, w, h, relative)` | ... | 设置项图标 |
| `dgsComboBoxGetItemImage(combobox, i)` | i | 获取项图标数据 |
| `dgsComboBoxRemoveItemImage(combobox, i)` | i | 移除项图标 |
| `dgsComboBoxSetItemBackGroundImage(combobox, i, def, hov, sel)` | ... | 设置项背景图片 |
| `dgsComboBoxGetItemBackGroundImage(combobox, i)` | i | 获取项背景图片 |
| `dgsComboBoxSetItemBackGroundColor(combobox, i, def, hov, sel)` | ... | 设置项背景颜色 |
| `dgsComboBoxGetItemBackGroundColor(combobox, i)` | i | 获取项背景颜色 |

### 文本/编辑管理

| 函数 | 描述 |
|------|------|
| `dgsComboBoxSetCaptionText(combobox, caption)` | 设置标题文本 |
| `dgsComboBoxGetCaptionText(combobox)` | 获取标题文本 |
| `dgsComboBoxGetText(combobox)` | 获取当前有效文本（优先选中项文本，其次编辑框内容，最后 caption） |
| `dgsComboBoxSetEditEnabled(combobox, enabled)` | 启用/禁用编辑模式 |
| `dgsComboBoxGetEditEnabled(combobox)` | 获取编辑模式状态 |

### 盒子管理

| 函数 | 描述 |
|------|------|
| `dgsComboBoxSetBoxHeight(combobox, height, relative)` | 设置下拉盒子高度 |
| `dgsComboBoxGetBoxHeight(combobox, relative)` | 获取下拉盒子高度 |
| `dgsComboBoxSetViewCount(combobox, count)` | 设置可见项数量（自动调整盒子高度） |
| `dgsComboBoxGetViewCount(combobox)` | 获取可见项数量设置 |

### 滚动管理

| 函数 | 描述 |
|------|------|
| `dgsComboBoxGetScrollBar(combobox)` | 获取内部滚动条元素 |
| `dgsComboBoxSetScrollPosition(combobox, vertical)` | 设置当前滚动位置 (0~100) |
| `dgsComboBoxGetScrollPosition(combobox)` | 获取当前滚动位置 |
| `dgsComboBoxSetScrollBarState(combobox, state)` | 强制设置滚动条可见状态 |
| `dgsComboBoxGetScrollBarState(combobox)` | 获取滚动条可见状态 |

### 排序管理

| 函数 | 描述 |
|------|------|
| `dgsComboBoxSetSortFunction(combobox, str)` | 设置排序函数（内置函数名或自定义函数/Lua代码字符串） |
| `dgsComboBoxSortSetAutoSortEnabled(combobox, state)` | 启用/禁用自动排序 |
| `dgsComboBoxSortGetAutoSortEnabled(combobox)` | 获取自动排序状态 |
| `dgsComboBoxSort(combobox)` | 手动触发排序 |

**内置排序函数名**:
- `"greaterUpper"` - 升序（A->Z）
- `"greaterLower"` - 降序（Z->A）
- `"numGreaterUpper"` - 数字优先升序
- `"numGreaterLower"` - 数字优先降序
- `"numGreaterUpperStrFirst"` - 字符串优先升序
- `"numGreaterLowerStrFirst"` - 字符串优先降序
- `"longerUpper"` - 按长度升序
- `"longerLower"` - 按长度降序

---

### 子元素: dgs-dxcombobox-Box

#### dgsComboBoxCreateBox(x, y, w, h, relative, parent)

**文件位置**: `combobox.lua:657`

创建下拉盒子。parent 必须为 dgs-dxcombobox。

---

## 注册属性 (dgsRegisterProperties)

### dgs-dxcombobox 属性

| 属性名 | 参数格式 | 默认值 | 说明 |
|--------|----------|--------|------|
| arrow | `Material` | 样式定义(.fx shader) | 箭头图标/着色器 |
| arrowSize | `{Number,Number,Number,Bool}` | `{1,1,true}` | 箭头尺寸: {w,h,是否相对} |
| arrowColor | `Number` | 样式定义 | 箭头颜色 |
| alignment | `{String, String}` | `{"left","center"}` | 文本对齐 |
| autoHideAfterSelected | `Bool` | true | 选择后自动隐藏列表 |
| autoSort | `Bool` | false | 是否自动排序 |
| clip | `Bool` | false | 裁剪文本 |
| caption | `Text` | `""` | 标题文本 |
| scrollBarThick | `Number` | 15 | 滚动条厚度 |
| scrollBarAlignment | `String` | `"right"` | 滚动条位置 |
| color | `{Color,Color,Color}` | 样式定义 | 按钮三态颜色 |
| bgColor | `Color` | 样式定义 | 文本框背景色 |
| bgImage | `Material` | 样式定义 | 文本框背景图 |
| image | `{Material,Material,Material}` | 样式定义 | 按钮三态图片 |
| colorCoded | `Bool` | false | 颜色代码 |
| font | `Font+String` | nil | 字体 |
| state | `Bool` | - | 展开状态 (listState 动画) |
| shadow | `{Number,Number,Color,Number+Bool+Nil,Font+Nil}+Nil` | nil | 项文本阴影 |
| textBoundingBoxIncludeArrow | `Bool` | false | 文本边界是否包含箭头区域 |
| textOffset | `{Number,Number,Bool}` | `{0,0,false}` | 文本偏移 |
| textColor | `Color` | 样式定义 | 文本颜色 |
| textPadding | `{Number,Number}` | `{5,5}` | 文本框内边距 |
| textSize | `{Number,Number}` | `{1,1}` | 文本尺寸 |
| textBox | `Bool` | true | 是否显示文本框 |
| wordBreak | `Bool` | false | 自动换行 |
| itemAlignment | `{Number,Number}` | `{"left","center"}` | 项文本对齐 |
| itemTextPadding | `{Number,Number}` | `{5,5}` | 项文本内边距 |
| itemColor | `{Color,Color,Color}` | 样式定义 | 项背景色 (正常/悬停/选中) |
| itemImage | `{Material,Material,Material}` | 样式定义 | 项背景图 |
| itemMoveOffset | `Number` | 0 | 项移动偏移 |
| itemTextColor | `Color` | 样式定义 | 项文本颜色 |
| itemTextSize | `{Number,Number}` | `{1,1}` | 项文本尺寸 |
| listState | `Number` | -1 | 列表状态 (-1=关闭, 1=打开) |
| moveHardness | `{Number,Number}` | `{0.1,0.9}` | 滚动惯性: {慢, 快} |
| select | `Number` | -1 | 选中项索引 |
| buttonLen | `{Number,Bool}` | `{1,true}` | 按钮长度: {长度, 是否相对} |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsComboBoxStateChange` | 下拉框展开/关闭时 | source, state (boolean) |
| `onDgsComboBoxSelect` | 选中项变更时 | source, selectedIndex, oldIndex |
| `onDgsElementScroll` | 列表滚动时 | source, scrollBar, new, old |

---

## 内部渲染逻辑

### dgs-dxcombobox 渲染器 (`combobox.lua:1022`)

1. **延迟配置**: 检查 `configNextFrame` 标志，触发 `configComboBox`
2. **渲染目标重建**: 检查 `retrieveRT` 标志，触发 `dgsComboBoxRecreateRenderTarget`
3. **交互状态判定**: Normal/Hover/Click 三态
4. **绘制箭头按钮**: 使用 `image[selectState]` 在右侧绘制
5. **绘制文本框背景**: `dxDrawImage(x, y, textBoxLen, h, bgImage, ..., bgColor)`
6. **绘制箭头**: 
   - 若为 shader 类型: 设置 shader 参数（宽度/高度/线宽/颜色）并绘制
   - 若为普通图片: 根据 `listStateAnim` 旋转绘制
7. **绘制文本**: 从已选中项或 caption 获取文本，绘制在文本框区域
8. **处理自动排序**: 若 `nextRenderSort` 标志为 true，执行 `dgsComboBoxSort`

### dgs-dxcombobox-Box 渲染器 (`combobox.lua:1139`)

1. **顶部滚动注册**: 将 hit 的 Box 设为 topScrollable
2. **平滑滚动计算**: 使用 `mathLerp` 插值动画处理 `itemMoveOffset`
3. **可见范围计算**: `FromTo = {startRow, endRow}` 确定渲染哪些项
4. **渲染目标 (Render Target)**: 所有项绘制到 bgRT 内部纹理
5. **项交互判定**: 根据鼠标位置计算 `preSelect`
6. **逐行绘制**: 背景图 -> 项图片(若有) -> 缓存文本数据
7. **批量文本绘制**: 循环 textRenderBuffer 批量调用 `dgsDrawText`
8. **最终合成**: `__dxDrawImage` 将 bgRT 合成到屏幕

### configComboBox 函数 (`combobox.lua:698`)

- 计算总高度和可见性
- 配置滚动条位置/大小/光标长度/倍数
- 重建渲染目标
- 更新编辑框尺寸

---

## 鼠标交互

### dgs-dxcombobox
- **点击**: 切换 `listState` (1 和 -1 互切)

### dgs-dxcombobox-Box
- **点击**: 将 `preSelect` 写入 `select`，触发 `onDgsComboBoxSelect`；若 `autoHideAfterSelected` 则关闭列表
- **滚轮**: 委托给 ScrollBar 的 `scrollScrollBar`

### dgs-dxcombobox-Box 碰撞器 (`combobox.lua:1264`)

自定义碰撞检测：h 为实际项总高度（最大不超过盒子高度），确保长列表时也能正确命中。

---

## 属性监听器

| 属性 | 行为 |
|------|------|
| scrollBarThick | 调用 configComboBox 重构 |
| scrollBarAlignment | 调用 configComboBox 重构 |
| listState | 触发 onDgsComboBoxStateChange |
| viewCount | 调用 dgsComboBoxSetViewCount |
| itemHeight | 若 viewCount 设置则重新计算盒子高度 |
| arrow | 若旧值为 styleResource 类型则销毁 |

---

## 翻译更新

`dgsOnTranslationUpdate["dgs-dxcombobox"]`: 遍历所有项，更新 _translation_text 和 _translation_font。

---

## 样式属性 (styleSettings.txt combobox 段)

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| bgColor | `false` | 文本框背景色 |
| textColor | `tocolor(255,255,255,255)` | 文本颜色 |
| color | `{dark, blue, blue}` | 箭头按钮三态颜色 |
| itemColor | `{dark, gray, blue}` | 项背景三态颜色 |
| itemTextColor | `tocolor(255,255,255,255)` | 项文本颜色 |
| arrowColor | `tocolor(255,255,255,255)` | 箭头颜色 |
| arrow | `.fx` shader | 箭头着色器 |
| image | `{{},{},{}}` | 按钮三态图片 |
| itemImage | `{{},{},{}}` | 项三态图片 |
| font | `false` | 使用系统字体 |
| textSize | `{1,1}` | 文本尺寸 |
| itemTextSize | `{1,1}` | 项文本尺寸 |
| itemHeight | `20` | 项高度 |
| arrowSettings | `{0.2,0.1,0.02}` | 箭头shader参数 (宽/高/线宽) |
| itemTextPadding | `{5,5}` | 项文本内边距 |
| textPadding | `{5,5}` | 文本框内边距 |
| scrollBarThick | `15` | 滚动条厚度 |
| autoHideAfterSelected | `true` | 选后自动隐藏 |

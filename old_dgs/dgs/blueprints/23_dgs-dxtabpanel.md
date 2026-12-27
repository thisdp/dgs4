# dgs-dxtabpanel 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxtabpanel` (标签页面板)
- **子类型**: `dgs-dxtab` (标签页)
- **源文件**: `Core/tabpanel.lua` (740 行)
- **继承链**: 
  - `dgs-dxtabpanel`: `dgsBasic` -> `dgsType2D` -> `dgs-dxtabpanel`
  - `dgs-dxtab`: `dgsBasic` -> `dgs-dxtab`
- **功能描述**: 标签页面板容器。包含多个 `dgs-dxtab` 子元素，每个 tab 是一个可点击的标签页。选中的 tab 的子元素会渲染在面板内容区。支持水平滚动、多种对齐方式。

---

## 内部结构

```
┌──────────────────────────────────────────────┐
│  dgs-dxtabpanel                              │
│  ┌──────────────┬──────────────────────────┐ │
│  │  Tab 渲染区    │                         │ │
│  │  (bgRT)       │                         │ │
│  │  ┌────┐┌────┐│  内容区域                 │ │
│  │  │Tab1││Tab2││  (选中Tab的子元素)         │ │
│  │  └────┘└────┘│                         │ │
│  ├──────────────┴──────────────────────────┤ │
│  │  背景区域 (bgImage + bgColor)            │ │
│  │  ┌────────────────────────────────────┐ │ │
│  │  │  选中 Tab 的子元素渲染区              │ │ │
│  │  │                                    │ │ │
│  │  └────────────────────────────────────┘ │ │
│  └──────────────────────────────────────────────┘
└──────────────────────────────────────────────┘
```

- Tab 渲染区使用独立的 Render Target (bgRT) 缓存
- 内容区域直接渲染选中 Tab 的子元素
- 支持鼠标滚轮水平滚动 Tab 列表

---

## 创建函数

### dgsCreateTabPanel(...)

**文件位置**: `Core/tabpanel.lua:72`

**函数签名**:
```lua
element dgsCreateTabPanel(
    number x, number y, number w, number h,
    [bool relative, element parent, number tabHeight,
     material bgImage, int bgColor]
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
| 7 | tabHeight | number | 否 | Tab 高度（无相对标志，直接为像素值） |
| 8 | bgImage | material | 否 | 内容区背景图片 |
| 9 | bgColor | int | 否 | 内容区背景颜色 |

---

### dgsCreateTab(...)

**文件位置**: `Core/tabpanel.lua:172`

**函数签名**:
```lua
element dgsCreateTab(
    string/table text,
    element tabpanel,
    [number scaleX, number scaleY,
     int textColor,
     material bgImage, int bgColor,
     material nImage, material hImage, material cImage,
     int nColor, int hColor, int cColor]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | text | string/table | 否 | Tab 文本 |
| 2 | tabpanel | element | 是 | 所属 dgs-dxtabpanel |
| 3 | scaleX | number | 否 | 文本水平缩放 |
| 4 | scaleY | number | 否 | 文本垂直缩放 |
| 5 | textColor | int | 否 | 文本颜色 |
| 6 | bgImage | material | 否 | Tab 背景图片 |
| 7 | bgColor | int | 否 | Tab 背景颜色 |
| 8 | nImage | material | 否 | 正常态图片 |
| 9 | hImage | material | 否 | 悬停态图片 |
| 10 | cImage | material | 否 | 选中态图片 |
| 11 | nColor | int | 否 | 正常态颜色 |
| 12 | hColor | int | 否 | 悬停态颜色 |
| 13 | cColor | int | 否 | 选中态颜色 |

---

## 函数 API

### TabPanel 管理

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsGetSelectedTab(tabpanel, useNumber)` | 获取选中Tab: useNumber=true返回ID, false返回元素 | `:365` |
| `dgsSetSelectedTab(tabpanel, id)` | 设置选中Tab: id可以是数字索引或dgs-dxtab元素 | `:376` |
| `dgsTabPanelGetTabFromID(tabpanel, id)` | 通过ID获取Tab元素 | `:292` |
| `dgsTabPanelGetTabID(tab)` | 获取Tab的ID | `:319` |
| `dgsTabPanelGetWidth(tabpanel, includeInvisible)` | 获取Tab面板的总Tab宽度(含padding/gap) | `:263` |
| `dgsTabPanelMoveTab(tabpanel, from, to)` | 移动Tab位置 | `:298` |
| `dgsDeleteTab(tab)` | 删除Tab及其所有子元素 | `:330` |

---

## 注册属性

### dgs-dxtabpanel 属性

| 属性名 | 参数格式 | 默认值 | 说明 |
|--------|----------|--------|------|
| bgColor | `Color` | 样式定义 | 内容区背景色 |
| bgImage | `Material+Nil` | 样式定义 | 内容区背景图 |
| colorCoded | `Bool` | nil | 颜色代码 |
| font | `Font+String` | nil | 字体 |
| scrollSpeed | `{Number, Bool}` | `{10,false}` | 滚动速度: {速度, 是否相对} |
| selected | `Number` | -1 | 选中的Tab ID |
| shadow | `{Number,Number,Color,Number+Bool+Nil,Font+Nil}+Nil` | nil | 文本阴影 |
| tabAlignment | `String` | `"left"` | Tab对齐: "left"/"center"/"right" |
| tabGapSize | `{Number, Bool}` | `{1,false}` | Tab间距: {间距, 是否相对} |
| tabHeight | `{Number, Bool}` | `{20,false}` | Tab高度: {高度, 是否相对} |
| tabMaxWidth | `{Number, Bool}` | `{10000,false}` | Tab最大宽度 |
| tabMinWidth | `{Number, Bool}` | `{10,false}` | Tab最小宽度 |
| tabOffset | `{Number, Bool}` | `{0,false}` | Tab起始偏移 |
| tabPadding | `{Number, Bool}` | `{4,false}` | Tab内边距 |
| wordBreak | `Bool` | nil | 自动换行 |
| clip | `Bool` | nil | 裁剪 |

### dgs-dxtab 属性

| 属性名 | 参数格式 | 默认值 | 说明 |
|--------|----------|--------|------|
| bgColor | `Color` | nil | Tab背景色 |
| bgImage | `Material+Nil` | nil | Tab背景图 |
| colorCoded | `Bool` | nil | 颜色代码 |
| font | `Font+String` | nil | 字体 (继承tabpanel) |
| id | `Number` | 自动分配 | Tab ID (只读) |
| shadow | `{Number,Number,Color,Number+Bool+Nil,Font+Nil}+Nil` | nil | 文本阴影 |
| tabColor | `{Color, Color, Color}` | 继承tabpanel | 三态颜色 (正常/悬停/选中) |
| tabImage | `{Material+Nil, Material+Nil, Material+Nil}` | 继承tabpanel | 三态图片 |
| text | `Text` | `""` | Tab文本 |
| textColor | `Number` | 继承tabpanel | 文本颜色 |
| textSize | `{Number, Number}` | `{1,1}` | 文本尺寸 |
| wordBreak | `Bool` | nil | 自动换行 |
| clip | `Bool` | nil | 裁剪 |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsTabPanelTabSelect` | TabPanel 的 selected 改变 | tabpanel, newID, oldID, newTab, oldTab |
| `onDgsTabSelect` | 单个 Tab 被选中（同时 TabPanel 事件也触发） | tab, newID, oldID, newTab, oldTab |
| `onDgsTextChange` | Tab 文本属性被修改时 | tab |

---

## 内部渲染逻辑

### dgs-dxtabpanel 渲染器 (`tabpanel.lua:547`)

1. **延迟配置**: 检查 `configNextFrame`，触发 `configTabPanel`
2. **渲染目标重建**: 检查 `retrieveRT` 标志
3. **无选中处理**: 若 `selected == -1`，仅绘制背景
4. **Tab 绘制循环**:
   - 计算 `tabX` 起始位置（考虑 tabAlignment 和 showPos 滚动偏移）
   - 遍历所有可见 Tab:
     - 确定交互状态 (Normal/Hover/Selected)
     - 确定使用的图片和颜色（优先 Tab 自身设置，其次 TabPanel 样式）
     - `dxDrawImage` 绘制 Tab 背景
     - 缓存文本数据到 `textRenderBuffer`
     - 比较鼠标位置，计算 `rndPreSelect` (hover判定)
5. **批量文本绘制**: 在 bgRT 上批量绘制所有 Tab 文本（支持阴影）
6. **合成**: `__dxDrawImage` 将 bgRT 合成到屏幕
7. **内容区绘制**: 绘制选中 Tab 的背景色/图，然后渲染选中 Tab 的子元素（偏移 tabHeight）

### dgs-dxtabpanel 子元素渲染器 (`tabpanel.lua:733`)

跳过 `dgs-dxtab` 类型的子元素（Tab 本身由面板渲染器处理），只渲染其他类型的子元素。

---

## 鼠标交互

### dgs-dxtabpanel
- **滚轮**: 若总宽度超过面板宽度且鼠标在 Tab 区域内，计算滚动偏移 `showPos`

### dgs-dxtab (点击)
- 点击时 `dgsBringToFront` 将面板置前
- 若 `preSelect != -1`，更新 `panel.selected = preSelect`

---

## 属性监听器

### dgs-dxtabpanel

| 属性 | 行为 |
|------|------|
| selected | 触发 onDgsTabPanelTabSelect；隐藏旧Tab子元素、显示新Tab子元素；为新Tab触发 onDgsTabSelect |
| tabPadding | 重新计算 tabLengthAll |
| tabGapSize | 重新计算 tabLengthAll |
| tabAlignment | 重置 showPos 为 0 |
| tabHeight | 设置 configNextFrame = true |

### dgs-dxtab

| 属性 | 行为 |
|------|------|
| text | 多语言翻译 -> 更新 text -> 调用 configTab 重算宽度 -> 触发 onDgsTextChange |
| textSize | 调用 configTab 重算宽度 |
| font | 多语言翻译字体 -> 调用 configTab 重算宽度 |
| width | 更新 tabpanel.tabLengthAll（delta = new - old） |

---

## 样式属性 (styleSettings.txt)

### tabpanel 段

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| bgColor | `tocolor(54,57,64,255)` | 内容区背景色 |
| textColor | `{white, white, white}` | 默认文本三态颜色 |
| tabColor | `{dark(50..), gray(80..), panel(54..)}` | 默认Tab三态颜色 |
| bgImage | `{}` | 内容区背景图 |
| tabImage | `{{},{},{}}` | 默认Tab三态图片 |
| font | `false` | 使用系统字体 |
| tabPadding | `{4,false}` | Tab内边距 |
| tabGapSize | `{1,false}` | Tab间距 |
| scrollSpeed | `{10,false}` | 滚动速度 |
| tabHeight | `20` | Tab高度 |

### tab 段

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| textColor | `tocolor(255,255,255,255)` | 文本颜色（默认使用TabPanel的） |
| font | `false` | 使用TabPanel字体 |
| textSize | `{1,1}` | 文本尺寸 |

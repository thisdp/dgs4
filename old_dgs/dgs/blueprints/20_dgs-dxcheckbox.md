# dgs-dxcheckbox 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxcheckbox` (复选框 / 勾选框)
- **源文件**: `Core/checkbox.lua` (436 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxcheckbox`
- **功能描述**: 具备三态（选中/未选中/不确定）的复选框控件。支持图文混合布局，可自由配置按钮图片和大小，以及文本相对于按钮的位置。

---

## 状态系统

CheckBox 支持三种状态：

| 状态值 | 含义 | 描述 |
|--------|------|------|
| `true` | 已选中 (checked) | 显示 checked 图片和颜色 |
| `false` | 未选中 (unchecked) | 显示 unchecked 图片和颜色 |
| `nil` | 不确定 (indeterminate) | 显示 indeterminate 图片和颜色 |

### 状态转换

```
                                        用户点击
      ┌──────────┐   用户点击     ┌──────────┐
      │  true    │◄──────────────►│  false   │
      │(checked) │                │(uncheck) │
      └──────────┘                └──────────┘
           │                          │
           │    dgsSetData("state")   │
           ▼                          ▼
      ┌──────────────────────────────────┐
      │            nil                   │
      │      (indeterminate)             │
      └──────────────────────────────────┘
```

- 用户点击时仅在 true 和 false 之间切换（通过 `dgsCheckBoxSetSelected` 设置 `not state`）
- `nil` 状态只能通过 `dgsSetData` 或属性直接设置
- 触发事件: `onDgsCheckBoxChange` (携带新旧状态值)

---

## 创建函数

### dgsCreateCheckBox(...)

**文件位置**: `Core/checkbox.lua:49`

**函数签名**:
```lua
element dgsCreateCheckBox(
    number x, number y, number w, number h,
    string/table text, boolean state,
    [bool relative, element parent, int textColor,
     number scaleX, number scaleY,
     material nImageF, material hImageF, material cImageF,
     int nColorF, int hColorF, int cColorF,
     material nImageT, material hImageT, material cImageT,
     int nColorT, int hColorT, int cColorT,
     material nImageN, material hImageN, material cImageN,
     int nColorN, int hColorN, int cColorN]
)
```

**或使用参数表形式**:
```lua
element dgsCreateCheckBox({
    x, y, width, height,
    text, state,
    relative, parent,
    textColor, scaleX, scaleY,
    normalUncheckedImage, hoveringUncheckedImage, clickedUnCheckedImage,
    normalUnCheckedColor, hoveringUnCheckedColor, clickedUnCheckedColor,
    normalCheckedImage, hoveringCheckedImage, clickedCheckedImage,
    normalCheckedColor, hoveringCheckedColor, clickedCheckedColor,
    normalIndeterminateImage, hoveringIndeterminateImage, clickedIndeterminateImage,
    normalIndeterminateColor, hoveringIndeterminateColor, clickedIndeterminateColor,
})
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | text | string/table | 否 | 文本内容（table 为多语言翻译表） |
| 6 | state | boolean | 是 | 初始状态 (true/false) |
| 7 | relative | bool | 否 | 是否使用相对坐标/大小 |
| 8 | parent | element | 否 | 父元素 |
| 9 | textColor | int | 否 | 文本颜色 (tocolor) |
| 10 | scaleX | number | 否 | 文本水平缩放 |
| 11 | scaleY | number | 否 | 文本垂直缩放 |
| 12 | nImageF | material | 否 | 未选中-正常态图片 |
| 13 | hImageF | material | 否 | 未选中-悬停态图片 |
| 14 | cImageF | material | 否 | 未选中-点击态图片 |
| 15 | nColorF | int | 否 | 未选中-正常态图片着色 |
| 16 | hColorF | int | 否 | 未选中-悬停态图片着色 |
| 17 | cColorF | int | 否 | 未选中-点击态图片着色 |
| 18 | nImageT | material | 否 | 已选中-正常态图片 |
| 19 | hImageT | material | 否 | 已选中-悬停态图片 |
| 20 | cImageT | material | 否 | 已选中-点击态图片 |
| 21 | nColorT | int | 否 | 已选中-正常态图片着色 |
| 22 | hColorT | int | 否 | 已选中-悬停态图片着色 |
| 23 | cColorT | int | 否 | 已选中-点击态图片着色 |
| 24 | nImageN | material | 否 | 不确定-正常态图片 |
| 25 | hImageN | material | 否 | 不确定-悬停态图片 |
| 26 | cImageN | material | 否 | 不确定-点击态图片 |
| 27 | nColorN | int | 否 | 不确定-正常态图片着色 |
| 28 | hColorN | int | 否 | 不确定-悬停态图片着色 |
| 29 | cColorN | int | 否 | 不确定-点击态图片着色 |

---

## 函数 API

### 状态管理

#### dgsCheckBoxGetSelected(cb)
- **描述**: 获取复选框当前状态
- **参数**: `cb` - dgs-dxcheckbox 元素
- **返回**: `boolean` - true(选中), false(未选中), nil(不确定)
- **位置**: `checkbox.lua:170`

#### dgsCheckBoxSetSelected(cb, state)
- **描述**: 设置复选框状态（在 true/false 间切换时触发 onDgsCheckBoxChange 事件）
- **参数**: `cb` - dgs-dxcheckbox 元素, `state` - boolean (新状态)
- **返回**: `boolean` - 总是返回 true
- **位置**: `checkbox.lua:175`

### 对齐管理

#### dgsCheckBoxSetHorizontalAlign(cb, align)
- **描述**: 设置文本水平对齐方式
- **参数**: `cb` - 元素, `align` - "left"/"center"/"right"
- **位置**: `checkbox.lua:185`

#### dgsCheckBoxGetHorizontalAlign(cb)
- **描述**: 获取文本水平对齐方式
- **返回**: `string` - "left"/"center"/"right"
- **位置**: `checkbox.lua:197`

#### dgsCheckBoxSetVerticalAlign(cb, align)
- **描述**: 设置文本垂直对齐方式
- **参数**: `cb` - 元素, `align` - "top"/"center"/"bottom"
- **位置**: `checkbox.lua:191`

#### dgsCheckBoxGetVerticalAlign(cb)
- **描述**: 获取文本垂直对齐方式
- **返回**: `string` - "top"/"center"/"bottom"
- **位置**: `checkbox.lua:201`

### 按钮布局管理

#### dgsCheckBoxSetButtonSide(cb, side)
- **描述**: 设置按钮相对于文本的位置
- **参数**: `cb` - 元素, `side` - "left"/"right"
- **位置**: `checkbox.lua:219`

#### dgsCheckBoxGetButtonSide(cb)
- **描述**: 获取按钮相对于文本的位置
- **返回**: `string` - "left"/"right"
- **位置**: `checkbox.lua:226`

#### dgsCheckBoxSetButtonAlign(cb, alignment)
- **描述**: 设置按钮在其所在侧的对齐方式
- **参数**: `cb` - 元素, `alignment` - "left"/"right"
- **位置**: `checkbox.lua:207`

#### dgsCheckBoxGetButtonAlign(cb)
- **描述**: 获取按钮在其所在侧的对齐方式
- **返回**: `string` - "left"/"right"
- **位置**: `checkbox.lua:214`

---

## 注册属性 (dgsRegisterProperties)

| 属性名 | 参数格式 | 类型说明 | 默认值 |
|--------|----------|----------|--------|
| alignment | `{String, String}` | 文本对齐: {水平, 垂直} | `{"left","center"}` |
| buttonSize | `{Number, Number+Nil, Bool}` | 按钮大小: {尺寸, 高度尺寸(nil=等宽), 是否相对} | `{16,false,false}` |
| buttonSide | `String` | 按钮所在侧: "left"/"right" | `"left"` |
| buttonAlignment | `String` | 按钮对齐: "left"/"right" | `"left"` |
| clip | `Bool` | 是否裁剪文本 | `nil` |
| colorChecked | `{Color, Color, Color}` | 选中态颜色: {正常, 悬停, 点击} | 样式定义 |
| colorCoded | `Bool` | 是否启用颜色代码 | `nil` |
| colorIndeterminate | `{Color, Color, Color}` | 不确定态颜色: {正常, 悬停, 点击} | 样式定义 |
| colorUnchecked | `{Color, Color, Color}` | 未选中态颜色: {正常, 悬停, 点击} | 样式定义 |
| font | `Font+String` | 字体 | nil (继承样式) |
| imageChecked | `{Nil+Material, Nil+Material, Nil+Material}` | 选中态图片: {正常, 悬停, 点击} | 样式定义 |
| imageIndeterminate | `{Nil+Material, Nil+Material, Nil+Material}` | 不确定态图片: {正常, 悬停, 点击} | 样式定义 |
| imageUnchecked | `{Nil+Material, Nil+Material, Nil+Material}` | 未选中态图片: {正常, 悬停, 点击} | 样式定义 |
| shadow | `{Number,Number,Color,Bool+Nil,Font+Nil} + Nil` | 文本阴影: {偏移X,偏移Y,颜色,是否描边,字体} 或 nil | `nil` |
| state | `Bool` | 当前状态: true/false/nil | 创建参数 |
| text | `Text` | 文本内容 | `""` |
| textColor | `Color` | 文本颜色 | 样式定义 |
| textPadding | `{Number, Bool}` | 文本与按钮间距: {间距, 是否相对} | `{2,false}` |
| textOffset | `Nil / {Number,Number,Bool} / {{...},{...},{...}}` | 文本偏移（支持三态分别设置） | `nil` |
| textSize | `{Number, Number}` | 文本尺寸: {scaleX, scaleY} | `{1,1}` |
| wordBreak | `Bool` | 是否自动换行 | `nil` |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsCheckBoxChange` | 复选框状态被改变时 | source, newState, oldState |
| `onDgsTextChange` | 文本属性被修改时 | source |

---

## 内部渲染逻辑

**渲染器函数位置**: `checkbox.lua:305` (`dgsRenderer["dgs-dxcheckbox"]`)

### 渲染流程

1. **状态判定**: 根据 `eleData.state` 决定使用哪组图片/颜色数据（checked / unchecked / indeterminate）
2. **交互状态判定**: 根据鼠标交互状态选择子索引：
   - `1` = Normal（默认）
   - `2` = Hover（鼠标悬停）
   - `3` = Click（鼠标按下）
3. **颜色处理**:
   - 禁用状态: 根据 `disabledColor` 计算灰色或使用自定义禁用色
   - 启用状态: 使用三态颜色，经过 `applyColorAlpha` 混合父透明度
4. **布局计算** (5 种组合):
   - 水平对齐 (`alignment[1]`) 分 "left" / "center" / "right"
   - 按钮侧 (`buttonSide`) 分 "left" / "right"
   - 按钮对齐 (`buttonAlignment`) 分 "left" / "right"
   - 共生成组合布局逻辑，确定 buttonX / textX / textEX
5. **按钮绘制**: `dxDrawImage(buttonX, y+h/2-btnSizeY/2, btnSizeX, btnSizeY, image[state], ..., finalcolor)`
6. **文本绘制**: `dgsDrawText(text, textX+offsetX, y+offsetY, textEX+offsetX, y+h+offsetY, textColor, ...)`

### 按钮尺寸计算

```
如果 buttonSize[2] (Y尺寸) 是数字:
    buttonSizeX = buttonSize[3] 为 true ? buttonSize[1]*w : buttonSize[1]
    buttonSizeY = buttonSize[3] 为 true ? buttonSize[2]*h : buttonSize[2]
否则 (Y尺寸为 nil, 按钮为正方形):
    buttonSizeX = buttonSize[2] 为 true ? buttonSize[1]*h : buttonSize[1]
    buttonSizeY = buttonSizeX
```

### 文本宽度更新 (`dgsCheckBoxUpdateTextWidth`)

在 text/font/textSize/wordBreak/colorCoded 属性变化时触发，使用 `dxGetTextSize` 动态重算文本实际宽度（用于布局计算）。

---

## 鼠标点击处理

**位置**: `checkbox.lua:256`

- 仅响应 "down" 状态
- 执行 `dgsCheckBoxSetSelected(dgsEle, not eleData.state)`
- 这会在 true 和 false 之间切换，不会自动切换到 nil

---

## 属性监听器

| 属性 | 监听行为 |
|------|----------|
| text | 多语言翻译检测 -> tostring 转换 -> 触发 onDgsTextChange -> 更新文本宽度 |
| textSize | 更新文本宽度 |
| font | 多语言翻译字体检测 -> 更新文本宽度 |
| wordBreak | 更新文本宽度 |
| colorCoded | 更新文本宽度 |

---

## 样式属性 (styleSettings.txt checkbox 段)

| 样式属性 | 类型 | 默认值 | 说明 |
|----------|------|--------|------|
| textColor | color | `tocolor(255,255,255,255)` | 文本颜色 |
| font | bool/font | `false` | 使用系统字体 |
| textSize | table | `{1,1}` | 文本尺寸缩放 |
| textPadding | table | `{2, false}` | 文本间距: {大小,是否相对} |
| buttonSize | table | `{16, false}` | 按钮大小: {大小,是否相对} |
| colorUnchecked | table | `{white, white, gray}` | 未选中三态颜色 (正常/悬停/点击) |
| colorIndeterminate | table | `{white, white, gray}` | 不确定三态颜色 |
| colorChecked | table | `{white, white, gray}` | 选中三态颜色 |
| imageUnchecked | table | cbUnchecked.png 系列 | 未选中三态图片 |
| imageIndeterminate | table | cbIndeterminate.png 系列 | 不确定三态图片 |
| imageChecked | table | cbChecked.png 系列 | 选中三态图片 |

---

## 数据存储结构 (dgsElementData[cb])

```lua
{
    imageIndeterminate = {nImageN, hImageN, cImageN},
    imageChecked       = {nImageT, hImageT, cImageT},
    imageUnchecked     = {nImageF, hImageF, cImageF},
    colorIndeterminate = {nColorN, hColorN, cColorN},
    colorChecked       = {nColorT, hColorT, cColorT},
    colorUnchecked     = {nColorF, hColorF, cColorF},
    cbParent           = parent element,
    textColor          = int,
    textSize           = {scaleX, scaleY},
    textPadding        = {num, bool},
    textOffset         = nil,
    buttonSize         = {num, nil/num, bool},
    shadow             = nil,
    clip               = nil,
    wordBreak          = nil,
    colorCoded         = nil,
    state              = boolean,
    buttonSide         = "left" | "right",
    buttonAlignment    = "left" | "right",
    alignment          = {"left"/"center"/"right", "top"/"center"/"bottom"},
    textWidth          = number,  -- 运行时计算
}
```

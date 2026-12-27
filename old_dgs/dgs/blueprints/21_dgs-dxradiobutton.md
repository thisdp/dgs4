# dgs-dxradiobutton 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxradiobutton` (单选按钮)
- **源文件**: `Core/radiobutton.lua` (420 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxradiobutton`
- **功能描述**: 单选按钮控件，同一父元素下的多个 radiobutton 之间自动互斥（通过父元素的 `RadioButton` 数据字段实现）。支持图文混合布局，可自由配置按钮图片和大小。

---

## 状态系统

RadioButton 的选中状态由**父元素**统一管理，而非存储在自身：

| 父元素数据 | 含义 |
|-----------|------|
| `parent.RadioButton == rb` | 该 rb 被选中 |
| `parent.RadioButton != rb` | 该 rb 未被选中 |

### 状态转换

```
        用户点击 rb1              用户点击 rb2
   ┌──────────────┐         ┌──────────────┐
   │  parent      │────────►│  parent      │
   │  RadioButton │         │  RadioButton │
   │  = rb1       │         │  = rb2       │
   └──────────────┘         └──────────────┘
         │                        │
         │  父元素 RadioButton    │
         │  数据被修改            │
         ▼                        ▼
   触发 onDgsRadioButtonChange(rb1, false)
   触发 onDgsRadioButtonChange(rb2, true)
```

- 用户点击某个 rb 时，总是设置为 `true` (不可取消选中)
- 选中新 rb 时，旧 rb 自动取消并触发 `onDgsRadioButtonChange(oldRb, false)`
- 然后新 rb 触发 `onDgsRadioButtonChange(newRb, true)`
- 可通过 `dgsRadioButtonSetSelected(rb, false)` 手动取消选中

---

## 创建函数

### dgsCreateRadioButton(...)

**文件位置**: `Core/radiobutton.lua:46`

**函数签名**:
```lua
element dgsCreateRadioButton(
    number x, number y, number w, number h,
    string/table text,
    [bool relative, element parent, int textColor,
     number scaleX, number scaleY,
     material nImageF, material hImageF, material cImageF,
     int nColorF, int hColorF, int cColorF,
     material nImageT, material hImageT, material cImageT,
     int nColorT, int hColorT, int cColorT]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | text | string/table | 否 | 文本内容 |
| 6 | relative | bool | 否 | 是否相对 |
| 7 | parent | element | 否 | 父元素 |
| 8 | textColor | int | 否 | 文本颜色 |
| 9 | scaleX | number | 否 | 文本水平缩放 |
| 10 | scaleY | number | 否 | 文本垂直缩放 |
| 11 | nImageF | material | 否 | 未选中-正常态图片 |
| 12 | hImageF | material | 否 | 未选中-悬停态图片 |
| 13 | cImageF | material | 否 | 未选中-点击态图片 |
| 14 | nColorF | int | 否 | 未选中-正常态颜色 |
| 15 | hColorF | int | 否 | 未选中-悬停态颜色 |
| 16 | cColorF | int | 否 | 未选中-点击态颜色 |
| 17 | nImageT | material | 否 | 已选中-正常态图片 |
| 18 | hImageT | material | 否 | 已选中-悬停态图片 |
| 19 | cImageT | material | 否 | 已选中-点击态图片 |
| 20 | nColorT | int | 否 | 已选中-正常态颜色 |
| 21 | hColorT | int | 否 | 已选中-悬停态颜色 |
| 22 | cColorT | int | 否 | 已选中-点击态颜色 |

---

## 函数 API

### 状态管理

#### dgsRadioButtonGetSelected(rb)
- **描述**: 判断该单选按钮是否被选中（查询父元素的 RadioButton 数据）
- **参数**: `rb` - dgs-dxradiobutton 元素
- **返回**: `boolean` - 该元素是否为父元素下的当前选中项
- **位置**: `radiobutton.lua:141`

#### dgsRadioButtonSetSelected(rb, state)
- **描述**: 设置单选按钮选中状态。选中时取消同父元素下其他 rb 的选中
- **参数**: `rb` - 元素, `state` - boolean
- **返回**: `boolean`
- **位置**: `radiobutton.lua:148`
- **内部逻辑**:
  - 若 state=true 且 rb 不等于当前选中项: 更新 `parent.RadioButton = rb`，触发旧项 onChange(false)，触发新项 onChange(true)
  - 若 state=false: 清除 `parent.RadioButton = false`，触发当前项 onChange(false)

### 对齐管理

| 函数 | 描述 | 参数 |
|------|------|------|
| `dgsRadioButtonSetHorizontalAlign(rb, align)` | 设置水平对齐 | `align` = "left"/"center"/"right" |
| `dgsRadioButtonGetHorizontalAlign(rb)` | 获取水平对齐 | 返回 string |
| `dgsRadioButtonSetVerticalAlign(rb, align)` | 设置垂直对齐 | `align` = "top"/"center"/"bottom" |
| `dgsRadioButtonGetVerticalAlign(rb)` | 获取垂直对齐 | 返回 string |
| `dgsRadioButtonSetButtonSide(rb, side)` | 设置按钮侧 | `side` = "left"/"right" |
| `dgsRadioButtonGetButtonSide(rb)` | 获取按钮侧 | 返回 string |
| `dgsRadioButtonSetButtonAlign(rb, alignment)` | 设置按钮对齐 | `alignment` = "left"/"right" |
| `dgsRadioButtonGetButtonAlign(rb)` | 获取按钮对齐 | 返回 string |

---

## 注册属性 (dgsRegisterProperties)

| 属性名 | 参数格式 | 类型说明 | 默认值 |
|--------|----------|----------|--------|
| alignment | `{String, String}` | 文本对齐: {水平, 垂直} | `{"left","center"}` |
| buttonSize | `{Number, Number+Nil, Bool}` | 按钮大小 | `{16,false,false}` |
| buttonSide | `String` | 按钮侧: "left"/"right" | `"left"` |
| buttonAlignment | `String` | 按钮对齐: "left"/"right" | `"left"` |
| clip | `Bool` | 是否裁剪 | `nil` |
| colorChecked | `{Color, Color, Color}` | 选中态颜色 | 样式定义 |
| colorCoded | `Bool` | 颜色代码 | `nil` |
| colorUnchecked | `{Color, Color, Color}` | 未选中态颜色 | 样式定义 |
| font | `Font+String` | 字体 | nil |
| imageChecked | `{Nil+Material, Nil+Material, Nil+Material}` | 选中态图片 | 样式定义 |
| imageUnchecked | `{Nil+Material, Nil+Material, Nil+Material}` | 未选中态图片 | 样式定义 |
| shadow | `{Number,Number,Color,Number+Bool+Nil,Font+Nil} + Nil` | 文本阴影 | `nil` |
| text | `Text` | 文本内容 | `""` |
| textColor | `Color` | 文本颜色 | 样式定义 |
| textPadding | `{Number, Bool}` | 文本间距 | `{2,false}` |
| textOffset | `Nil / {Number,Number,Bool} / {{...},{...},{...}}` | 文本偏移 | `nil` |
| textSize | `{Number, Number}` | 文本尺寸 | `{1,1}` |
| wordBreak | `Bool` | 自动换行 | `nil` |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsRadioButtonChange` | 单选按钮选中状态被改变时 | source, newState (boolean) |
| `onDgsTextChange` | 文本属性被修改时 | source |

---

## 内部渲染逻辑

**渲染器函数位置**: `radiobutton.lua:290` (`dgsRenderer["dgs-dxradiobutton"]`)

### 渲染流程

1. **状态判定**: 通过 `dgsElementData[rbParent].RadioButton == source` 判断是否选中
2. **交互状态判定**: 与 CheckBox 相同（Normal=1, Hover=2, Click=3）
3. **颜色处理**: 禁用状态支持 disabledColor 数字值或自动灰度计算
4. **布局计算**: 与 CheckBox 完全相同的 5 种组合布局逻辑
5. **按钮绘制**: `dxDrawImage(buttonX, y+h/2-btnSizeY/2, btnSizeX, btnSizeY, image[state], ..., finalcolor)`
6. **文本绘制**: `dgsDrawText(text, textX+offsetX, ..., textEX+offsetX, ..., textColor, ...)`

### 关键区别（与 CheckBox 对比）

- RadioButton **没有 indeterminate 状态**，只有两个图片/颜色组（checked / unchecked）
- 选中状态由**父元素**的 `RadioButton` 字段统一管理
- 无 `state` 属性注册；状态通过父元素数据判断
- 内部数据结构中多了 `renderBuffer` 和 `rbParent` 字段

---

## 鼠标点击处理

**位置**: `radiobutton.lua:243`

- 仅响应 "down" 状态
- 总是执行 `dgsRadioButtonSetSelected(dgsEle, true)` -- 点击单选按钮总是设为选中

---

## 属性监听器

与 CheckBox 相同：text / textSize / font / wordBreak / colorCoded 均触发 `dgsRadioButtonUpdateTextWidth` 重算文本宽度。

---

## 样式属性 (styleSettings.txt radiobutton 段)

| 样式属性 | 类型 | 默认值 | 说明 |
|----------|------|--------|------|
| textColor | color | `tocolor(255,255,255,255)` | 文本颜色 |
| font | bool/font | `false` | 使用系统字体 |
| textSize | table | `{1,1}` | 文本尺寸缩放 |
| textPadding | table | `{2, false}` | 文本间距 |
| buttonSize | table | `{16, false}` | 按钮大小 |
| colorUnchecked | table | `{white, white, gray}` | 未选中三态颜色 |
| colorChecked | table | `{white, white, gray}` | 选中三态颜色 |
| imageUnchecked | table | rbUnchecked.png 系列 | 未选中三态图片 |
| imageChecked | table | rbChecked.png 系列 | 选中三态图片 |

---

## 数据存储结构 (dgsElementData[rb])

```lua
{
    renderBuffer       = {},
    imageUnchecked     = {nImageF, hImageF, cImageF},
    colorUnchecked     = {nColorF, hColorF, cColorF},
    imageChecked       = {nImageT, hImageT, cImageT},
    colorChecked       = {nColorT, hColorT, cColorT},
    rbParent           = parent element,
    textColor          = int,
    textSize           = {scaleX, scaleY},
    textPadding        = {num, bool},
    buttonSize         = {num, nil/num, bool},
    shadow             = {},
    textOffset         = nil,
    clip               = nil,
    wordBreak          = nil,
    colorCoded         = nil,
    buttonSide         = "left" | "right",
    buttonAlignment    = "left" | "right",
    alignment          = {"left"/"center"/"right", "top"/"center"/"bottom"},
    textWidth          = number,  -- 运行时计算
}
```

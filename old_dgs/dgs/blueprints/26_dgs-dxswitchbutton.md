# dgs-dxswitchbutton 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxswitchbutton` (开关按钮)
- **源文件**: `Core/switchbutton.lua` (419 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxswitchbutton`
- **功能描述**: 开关按钮控件，支持四种视觉样式。由一个可滑动的光标和 On/Off 背景区域组成。适合用于布尔状态切换场景。

---

## 四种样式 (style 属性)

| 样式值 | 描述 | 渲染方式 |
|--------|------|----------|
| `1` | 经典开关：On/Off 两段式背景 + 可拖动光标 | 背景分段绘制 |
| `2` | 纹理开关：使用 On/Off 纹理的 UV 分段 | `dxDrawImageSection` |
| `3` | 渐变混色：On/Off 颜色混合过渡（支持动画） | 双绘 + alpha混合 |
| `4` | 渐变混色(全宽)：与 3 相同但文本全宽居中 | 双绘 + alpha混合 |

---

## 状态与动画

### 状态值

| state 值 | 含义 |
|----------|------|
| `true` | On (开启) |
| `false` | Off (关闭) |

### 动画系统

- `stateAnim`: 动画进度值 (1=On, -1=Off)，用于光滑过渡
- 每帧更新: `stateAnim += state * cursorMoveSpeed`，clamp 到 [-1, 1]
- `animProgress = (-stateAnim+1)*0.5`：转换为 0~1 (0=On, 1=Off)
- 光标X位置: `x + animProgress * (w - cursorLength)`

---

## 创建函数

### dgsCreateSwitchButton(...)

**文件位置**: `Core/switchbutton.lua:55`

**函数签名**:
```lua
element dgsCreateSwitchButton(
    number x, number y, number w, number h,
    string/table textOn, string/table textOff,
    boolean state,
    [bool relative, element parent,
     int textColorOn, int textColorOff,
     number scaleX, number scaleY]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | textOn | string/table | 否 | On状态文本 |
| 6 | textOff | string/table | 否 | Off状态文本 |
| 7 | state | boolean | 否 | 初始状态 |
| 8 | relative | bool | 否 | 是否相对 |
| 9 | parent | element | 否 | 父元素 |
| 10 | textColorOn | int | 否 | On文本颜色 |
| 11 | textColorOff | int | 否 | Off文本颜色 |
| 12 | scaleX | number | 否 | 文本水平缩放 |
| 13 | scaleY | number | 否 | 文本垂直缩放 |

---

## 函数 API

### 状态管理

#### dgsSwitchButtonGetState(switchbutton)
- **描述**: 获取当前开关状态
- **返回**: `boolean` - true=On, false=Off
- **位置**: `switchbutton.lua:146`

#### dgsSwitchButtonSetState(switchbutton, state)
- **描述**: 设置开关状态，触发 `onDgsSwitchButtonStateChange`
- **参数**: `switchbutton` - 元素, `state` - boolean
- **返回**: boolean
- **位置**: `switchbutton.lua:151`

### 文本管理

#### dgsSwitchButtonSetText(switchbutton, textOn, textOff)
- **描述**: 同时设置 On/Off 文本（支持多语言翻译表）
- **参数**: 省略的参数保持原值不变
- **位置**: `switchbutton.lua:156`

#### dgsSwitchButtonGetText(switchbutton)
- **描述**: 获取 On/Off 文本
- **返回**: `textOn, textOff`
- **位置**: `switchbutton.lua:176`

---

## 注册属性 (dgsRegisterProperties)

| 属性名 | 参数格式 | 默认值 | 说明 |
|--------|----------|--------|------|
| clickType | `Number` | nil | 点击类型 (未使用) |
| clip | `Bool` | false | 裁剪文本 |
| cursorColor | `{Color,Color,Color}` | 样式定义 | 光标三态颜色 |
| cursorImage | `{Material+Nil,Material+Nil,Material+Nil}` | 样式定义 | 光标三态图片 |
| cursorLength | `{Number, Bool}` | `{0.5,true}` | 光标长度: {长度, 是否相对} |
| cursorMoveSpeed | `Number` | 0.2 | 光标移动动画速度 |
| cursorWidth | `{Number, Bool}` | `{1,true}` | 光标宽度: {宽度, 是否相对} |
| colorCoded | `Number` | false | 颜色代码 |
| colorOff | `{Color,Color,Color}` | 样式定义 | Off背景三态颜色 |
| colorOn | `{Color,Color,Color}` | 样式定义 | On背景三态颜色 |
| font | `Font+String` | nil | 字体 |
| imageOff | `{Material+Nil,Material+Nil,Material+Nil}` | 样式定义 | Off背景三态图片 |
| imageOn | `{Material+Nil,Material+Nil,Material+Nil}` | 样式定义 | On背景三态图片 |
| shadow | `{Number,Number,Color,Number+Bool+Nil,Font+Nil}+Nil` | nil | 文本阴影 |
| state | `Bool` | false | 当前开关状态 |
| style | `Number` | 1 | 样式编号 (1-4) |
| textColorOff | `Color` | 样式定义 | Off文本颜色 |
| textColorOn | `Color` | 样式定义 | On文本颜色 |
| textOff | `Text` | `""` | Off文本 |
| textOffset | `{Number, Bool}` | `{0.25,true}` | 文本水平偏移 |
| textOn | `Text` | `""` | On文本 |
| textSize | `{Number, Number}` | `{1,1}` | 文本尺寸 |
| troughWidth | `{Number, Bool}` | `{1,true}` | 轨道宽度: {宽度, 是否相对} |
| wordBreak | `Bool` | false | 自动换行 |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsSwitchButtonStateChange` | 开关状态被设置时 | source, newState, oldState |

---

## 内部渲染逻辑

### 渲染器 (`switchbutton.lua:217`)

每个样式共用以下逻辑：

1. **当前状态文本/颜色选择**:
   - state != isReverse: 使用 textOn / textColorOn
   - state == isReverse: 使用 textOff / textColorOff
   - textX 偏移根据 isReverse 方向调整

2. **交互状态判定** (colorImgID):
   - 1 = Normal
   - 2 = Hover (鼠标在光标上)
   - 3 = Click (鼠标点击中)

3. **动画进度计算**: `animProgress = (-stateAnim+1)*0.5`

4. **光标位置**: `cursorX = x + animProgress * (w - cursorLength)`

5. **光标绘制**: `dxDrawImage(cursorX, cursorY, cursorW, cursorH, cursorImage, ..., cursorColor)`

### 样式 1 - 经典开关

- 前景/背景分别绘制 (xOn/yOn 和 xOff/yOff)
- 背景高度 = troughWidth
- 两者在光标中心线处分界

### 样式 2 - UV纹理分段

- 使用 `dxDrawImageSection` 按比例裁剪
- 无图片时退化为 `dxDrawRectangle`

### 样式 3 - 渐变混色 (动画过渡)

- 计算 `color = colorOn + (colorOff-colorOn)*animProgress`
- animProgress=0 (全On): 只绘制 On
- animProgress=1 (全Off): 只绘制 Off
- 中间状态: 分别绘制 On 和 Off 并混合 alpha

### 样式 4 - 渐变混色(全宽)

- 与样式 3 相同，但文本绘制区域为全宽 (`x, y, x+w, y+h`)
- 不使用 textX 偏移

### 动画更新

每帧渲染结束前更新动画：
```lua
if eleData.stateAnim ~= state then
    local stat = eleData.stateAnim + state * cursorMoveSpeed
    eleData.stateAnim = state == -1 and mathMax(stat, state) or mathMin(stat, state)
end
```

---

## 鼠标交互

**位置**: `switchbutton.lua:184`

- 点击时比较 `clickState`，若匹配则翻转 `state`
- `clickState` 由 `clickType` 属性控制（支持左键/右键/中键触发）

---

## 属性监听器

| 属性 | 行为 |
|------|------|
| state | 触发 `onDgsSwitchButtonStateChange` |

---

## 翻译更新

`dgsOnTranslationUpdate["dgs-dxswitchbutton"]`: 更新 On/Off 文本翻译和字体翻译。

---

## 样式属性 (styleSettings.txt switchbutton 段)

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| textColorOn | `tocolor(250,250,250,255)` | On文本颜色 |
| textColorOff | `tocolor(250,250,250,255)` | Off文本颜色 |
| colorOn | `{blue, blue, blue}` | On背景三态颜色 |
| colorOff | `{dark(60..), dark, dark}` | Off背景三态颜色 |
| cursorColor | `{light, lighter, gray}` | 光标三态颜色 |
| imageOn | `{nil,nil,nil}` | On背景三态图片 |
| imageOff | `{nil,nil,nil}` | Off背景三态图片 |
| cursorImage | `{nil,nil,nil}` | 光标三态图片 |
| font | `false` | 使用系统字体 |
| textSize | `{1,1}` | 文本尺寸 |
| textOffset | `{0.25,true}` | 文本偏移 |
| troughWidth | `{1,true}` | 轨道宽度 |
| cursorWidth | `{1,true}` | 光标宽度 |
| cursorLength | `{0.5,true}` | 光标长度 |

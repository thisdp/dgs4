# dgs-dxprogressbar 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxprogressbar` (进度条)
- **源文件**: `Core/progressbar.lua` (594 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxprogressbar`
- **功能描述**: 多种样式的进度条控件。支持四种渲染样式：普通水平、普通垂直、环形圆角、环形普通。支持指示器图片分段渲染和着色器特效。

---

## 样式系统

ProgressBar 有四种内置渲染样式，通过 `style` 属性切换：

| 样式名 | 描述 | 渲染方式 |
|--------|------|----------|
| `"normal-horizontal"` | 普通水平进度条 | 纯 DX 绘制 (图片/矩形) |
| `"normal-vertical"` | 普通垂直进度条 | 纯 DX 绘制 (图片/矩形) |
| `"ring-round"` | 环形圆角进度条 | 着色器 (ring-round.fx) |
| `"ring-plain"` | 环形普通进度条 | 着色器 (ring-plain.fx) |

### 环形样式专用属性 (__Special)

当 style 为 `"ring-round"` 或 `"ring-plain"` 时，额外支持：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| isClockwise | `Nil+Bool` | false | 是否顺时针 |
| antiAliased | `Number` | 0.005 | 抗锯齿系数 |
| rotation | `Number` | 0 | 旋转角度 |
| radius | `Number` | 0.2 | 半径 (相对值) |
| thickness | `Number` | 0.02 | 厚度 (相对值) |
| bgRotation | `Nil+Number` | nil | 背景旋转角度（使用 rotation） |
| bgRadius | `Nil+Number` | nil | 背景半径（使用 radius） |
| bgThickness | `Nil+Number` | nil | 背景厚度（使用 thickness） |
| bgProgress | `Nil+Number` | nil | 背景进度 (ring-round), 默认1 |

---

## 创建函数

### dgsCreateProgressBar(...)

**文件位置**: `Core/progressbar.lua:256`

**函数签名**:
```lua
element dgsCreateProgressBar(
    number x, number y, number w, number h,
    [bool relative, element parent,
     material bgImage, int bgColor,
     material indicatorImage, int/table indicatorColor,
     bool indicatorMode]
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
| 7 | bgImage | material | 否 | 背景图片 |
| 8 | bgColor | int | 否 | 背景颜色 |
| 9 | indicatorImage | material | 否 | 指示器图片 |
| 10 | indicatorColor | int/table | 否 | 指示器颜色 (可为 {color1,color2} 双色) |
| 11 | indicatorMode | bool | 否 | 指示器模式 (是否UV裁剪) |

---

## 函数 API

### 状态管理

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsProgressBarGetProgress(progressbar, isAbsolute)` | 获取进度: isAbsolute=true返回0~100, false返回映射值 | `:372` |
| `dgsProgressBarSetProgress(progressbar, progress, isAbsolute)` | 设置进度: isAbsolute=true输入0~100, false输入映射值 | `:382` |
| `dgsProgressBarGetMode(progressbar)` | 获取指示器模式 | `:403` |
| `dgsProgressBarSetMode(progressbar, mode)` | 设置指示器模式 | `:398` |
| `dgsProgressBarGetStyle(progressbar)` | 获取当前样式名 | `:367` |
| `dgsProgressBarSetStyle(progressbar, style, settingTable)` | 设置样式: 支持批量设置多个进度条 | `:318` |

### 进度映射 (map 属性)

进度值可通过 `map` 属性映射到自定义范围：
- `progress` 内部存储为 0~100
- 外部可通过 `isAbsolute=false` 使用映射值
- 例: `map = {10, 50}` 时，设置 progress=30 映射为实际 50%

---

## 注册属性 (dgsRegisterProperties)

| 属性名 | 参数格式 | 默认值 | 说明 |
|--------|----------|--------|------|
| bgColor | `Color` | 样式定义 | 背景颜色 |
| bgImage | `Material+Nil` | 样式定义 | 背景图片 |
| indicatorColor | `{Color,Color} + Color` | 样式定义 | 指示器颜色（可双色） |
| indicatorImage | `{Material+Nil,Material+Nil} + Material+Nil` | 样式定义 | 指示器图片（可双段） |
| indicatorMode | `Bool` | false | 指示器模式 (UV裁剪模式) |
| map | `{Number, Number}` | `{0,100}` | 进度映射范围 |
| padding | `{Number, Number}` | `{2,2}` | 内外边距 |
| progress | `Number` | 0 | 进度值 (0~100) |
| style | `String` | `"normal-horizontal"` | 样式名称 |
| progressReverse | `Bool` | false | 反转进度方向 |

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsProgressBarChange` | 进度值被设置且发生变化时 | source, newProgress, oldProgress |

---

## 指示器模式 (indicatorMode)

### mode=false (默认 - 两段式)
- 指示器分为两段：已完成段 + 未完成段
- 完成段和未完成段各使用独立的图片/颜色
- 适用于分段纹理

### mode=true (UV裁剪)
- 使用单张图片，通过 UV 坐标裁剪（`dxDrawImageSection`）
- 进度变化时 UV 裁剪比例动态调整
- 适用于连续纹理

---

## 内部渲染逻辑

### 渲染器 (`progressbar.lua:579`)

1. **颜色准备**: 对 bgColor、indicatorColor 应用 parentAlpha 透明度
2. **进度计算**: `percent = progressReverse ? 1-progress*0.01 : progress*0.01`
3. **样式分发**: 根据 `eleData.style` 调用对应的 `ProgressBarStyle[style]` 函数

### normal-horizontal 渲染 (`progressbar.lua:71`)

- 计算指示器区域: `iPosX = x+padding[1]`, `iSizXPercent = iSizX*percent`
- 绘制策略:
  - 双图片 + indicatorMode: UV 分段绘制
  - 双图片: 分别绘制完成段和未完成段
  - 单图片 + indicatorMode: UV 裁剪
  - 单颜色: `dxDrawRectangle`

### normal-vertical 渲染 (`progressbar.lua:133`)

- 与 horizontal 相同逻辑，方向改为垂直
- 指示器位置: `iPosY+rev`, `iSizYPercent`

### ring-round 渲染 (`progressbar.lua:195`)

- 使用着色器 `ProgressBarShaders["ring-round"]` 绘制圆环
- 设置 shader 参数: progress(起止范围), thickness, radius, antiAliased, indicatorColor
- 背景环和前景环分别绘制

### ring-plain 渲染 (`progressbar.lua:228`)

- 使用着色器 `ProgressBarShaders["ring-plain"]` 绘制圆环
- 额外设置 isClockwise 方向参数

---

## 着色器详情

### ring-round 着色器 (`progressbar.lua:409`)

- 技术名: `DrawCircle`
- 像素着色器: `ps_2_a` 级别
- 使用 SeparateAlphaBlend 解决混合问题
- 核心算法: 通过 atan2 判断像素角度是否在进度范围内，使用 borderSoft 抗锯齿

### ring-plain 着色器 (`progressbar.lua:476`)

- 技术名: `circleTechnique`
- 支持顺时针/逆时针方向
- 端点有圆角抗锯齿处理
- 使用距离场计算边缘柔化

---

## 属性监听器

| 属性 | 行为 |
|------|------|
| progress | 触发 `onDgsProgressBarChange` 事件 |

---

## 样式属性 (styleSettings.txt progressbar 段)

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| bgColor | `tocolor(5,10,20,200)` | 背景色 |
| indicatorColor | `tocolor(80,140,210,200)` | 指示器颜色 |
| bgImage | `{}` | 背景图片 |
| indicatorImage | `{}` | 指示器图片 |
| padding | `{2,2}` | 内外边距 |

---

## 数据存储结构

```lua
{
    renderBuffer    = {},
    bgColor         = int,
    bgImage         = material/nil,
    indicatorColor  = int or {int, int},
    indicatorImage  = material/nil or {material, material},
    indicatorMode   = bool,
    padding         = {num, num},
    style           = "normal-horizontal" | "normal-vertical" | "ring-round" | "ring-plain",
    progress        = number,  -- 0~100
    map             = {min, max},
    indicatorUVSize = {mx, my},
    
    -- 环形样式额外数据
    elements        = {circleShader=shader, circleShaderBG=shader},
    isClockwise     = bool,
    antiAliased     = number,
    rotation        = number,
    radius          = number,
    thickness       = number,
    bgRotation      = number/nil,
    bgRadius        = number/nil,
    bgThickness     = number/nil,
    bgProgress      = number/nil,
}
```

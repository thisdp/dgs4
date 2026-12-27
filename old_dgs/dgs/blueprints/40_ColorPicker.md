# DGS ColorPicker 插件蓝图

## 基本信息

- **插件名称**: ColorPicker (颜色选择器)
- **插件类型**: `dgs-dxcolorpicker` / `dgs-dxcomponentselector`
- **文件位置**: `plugin/ColorPicker/colorPicker.lua`
- **Shader 依赖**: 10 个 .fx 文件位于 `plugin/ColorPicker/`
- **分类**: 颜色工具

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────┐
│                      dgsCreateColorPicker                    │
│  ┌──────────────┬──────────────┬──────────────┬───────────┐  │
│  │   HSVRing    │  HSLSquare   │   HSDisk     │  HLDisk   │  │
│  │  (环型HSV)   │  (方型HSL)   │  (盘型HS)    │ (盘型HL)  │  │
│  └──────┬───────┴──────┬───────┴──────┬───────┴─────┬─────┘  │
│         │              │              │             │        │
│  ┌──────┴──────────────┴──────────────┴─────────────┴─────┐  │
│  │                  componentSelectors 绑定系统             │  │
│  │  ┌─────────────────────┬─────────────────────────────┐  │  │
│  │  │ ComponentSelector   │  ScrollBar / Edit / Label   │  │  │
│  │  │ (RGB/HSL/HSV/A 条)  │  (数值输入绑定)              │  │  │
│  │  └─────────────────────┴─────────────────────────────┘  │  │
│  └──────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxcolorpicker")
dgsRegisterPluginType("dgs-dxcomponentselector")
addEvent("onDgsColorPickerChange", true)
addEvent("onDgsColorPickerComponentSelectorChange", true)
```

---

## 导出函数

### 创建函数

#### dgsCreateColorPicker(style, x, y, w, h, relative, parent)

创建颜色选择器，支持四种显示模式。

| 参数 | 类型 | 说明 |
|------|------|------|
| `style` | string | 选择器样式: `"HSVRing"` / `"HSLSquare"` / `"HSDisk"` / `"HLDisk"` |
| `x, y` | number | 位置坐标 |
| `w, h` | number | 尺寸 |
| `relative` | bool | 是否相对于父元素 (可选) |
| `parent` | element | 父元素 (可选) |

**四种模式详解**:

| 模式 | 说明 | Shader 文件 | 内嵌子元素 |
|------|------|-------------|------------|
| `HSVRing` | 环形色相-饱和度-明度选择器 | `HSVRing.fx` + `HSVRingSel.fx` + `PickCircle.fx` | 3 层 Image (环/三角/指示器) |
| `HSLSquare` | 方形色相-饱和度-亮度选择器 | `HSLSquare.fx` + `PickCircle.fx` | 2 层 Image (方块/指示器) |
| `HSDisk` | 盘型色相-饱和度选择器 | `HSDisk.fx` + `PickCircle.fx` | 2 层 Image (盘/指示器) |
| `HLDisk` | 盘型色相-亮度选择器 | `HLDisk.fx` + `PickCircle.fx` | 2 层 Image (盘/指示器) |

**内部数据**:
- `cp_shaders`: 使用的 shader 列表
- `cp_images`: 使用的 image 子元素列表
- `componentSelectors`: 绑定的组件选择器表 (weak table)
- `style`: 选择器样式名
- `HSL`, `HSV`, `RGB`: 当前颜色值 (三个色彩空间的表)
- `A`: 当前透明度 (0-255)

**触发事件**: `onDgsPluginCreate`

---

#### dgsColorPickerCreateComponentSelector(x, y, w, h, voh, relative, parent, thickness, offset)

创建一个颜色分量选择器 (滑条)，用于绑定到 ColorPicker 上控制单个颜色分量。

| 参数 | 类型 | 说明 |
|------|------|------|
| `x, y` | number | 位置坐标 |
| `w, h` | number | 尺寸 |
| `voh` | bool | true=垂直, false=水平 |
| `relative` | bool | 是否相对于父元素 |
| `parent` | element | 父元素 |
| `thickness` | number | 游标厚度 (默认 2) |
| `offset` | number | 游标偏移 (默认 4) |

**内部数据**:
- `thickness`: 游标厚度
- `offset`: 游标偏移
- `voh`: 垂直/水平标志
- `cp_images`: {容器, 游标选择器}
- `value`: 当前值 (0-100)
- `isReversed`: 是否反转方向

---

### 颜色设置/获取

#### dgsColorPickerSetColor(cp, v1, v2, v3, alpha, colorType)

设置颜色选择器的当前颜色。

| 参数 | 类型 | 说明 |
|------|------|------|
| `cp` | element | ColorPicker 元素 |
| `v1, v2, v3` | number/nil | 颜色分量值 (nil=保持原值) |
| `alpha` | number/nil | 透明度 (0-255) |
| `colorType` | string | 色彩空间: `"RGB"` (默认) / `"HSL"` / `"HSV"` |

**行为**:
- 自动在 RGB/HSL/HSV 三个色彩空间之间转换
- 触发 `onDgsColorPickerChange` 事件
- 更新所有绑定的 componentSelectors
- 调用 `dgsColorPickerUpdate` 更新视觉指示器位置

**触发事件**: `onDgsColorPickerChange(cp, oldRGB, oldHSL, oldHSV, oldAlpha)`

---

#### dgsColorPickerGetColor(cp, mode)

获取颜色选择器的当前颜色。

| 参数 | 类型 | 说明 |
|------|------|------|
| `cp` | element | ColorPicker 元素 |
| `mode` | string | 色彩空间: `"RGB"` (默认) / `"HSL"` / `"HSV"` |

**返回值**: `v1, v2, v3, alpha` (整数)

---

#### dgsColorPickerUpdate(cp)

根据当前颜色值更新视觉指示器的位置。内部函数，在 `dgsColorPickerSetColor` 之后自动调用。

**内部逻辑**:
- HSVRing: 设置 Hue shader 值，通过 `dgsProjectHSVToXY` 计算三角形位置
- HSLSquare: 通过 `HSLToXY` 计算指示器位置
- HSDisk: 设置 Hue shader 值，通过 `HSToRR` 计算指示器位置
- HLDisk: 设置 Hue shader 值，通过 `HLToRR` 计算指示器位置

---

### 绑定系统

#### dgsBindToColorPicker(cs, colorPicker, colorType, colorAttribute, staticMode, isReversed)

将一个 UI 控件绑定到 ColorPicker，使其自动同步颜色分量。

| 参数 | 类型 | 说明 |
|------|------|------|
| `cs` | element | 要绑定的控件 |
| `colorPicker` | element | ColorPicker 元素 |
| `colorType` | string | 色彩空间: `"RGB"` / `"HSL"` / `"HSV"` / `"#RGBAHEX"` / `"RGBAHEX"` |
| `colorAttribute` | string | 颜色分量: `"R"/"G"/"B"/"H"/"S"/"L"/"V"/"A"` 或十六进制排列如 `"RGBA"` |
| `staticMode` | bool | 是否使用静态模式着色 (可选) |
| `isReversed` | bool | 是否反转方向 (可选) |

**支持的绑定目标类型**:
| 目标类型 | 同步机制 |
|----------|----------|
| `dgs-dxcomponentselector` | 创建对应分量 Shader (RGBComponent/HSLComponent/HSVComponent/ALPComponent)，监听 `onDgsColorPickerComponentSelectorChange` |
| `dgs-dxscrollbar` | 监听 `onDgsElementScroll` |
| `dgs-dxlabel` / `dgs-dxedit` | 监听 `onDgsTextChange` |

**分量 Shader 文件**:
- `RGBComponent.fx` - RGB 分量条渲染
- `HSLComponent.fx` - HSL 分量条渲染
- `HSVComponent.fx` - HSV 分量条渲染
- `ALPComponent.fx` - Alpha 透明度条渲染

---

#### dgsUnbindFromColorPicker(cs)

解绑控件与 ColorPicker 的关联。

| 参数 | 类型 | 说明 |
|------|------|------|
| `cs` | element | 要解绑的控件 |

**行为**: 移除事件监听器，销毁绑定时创建的 shader，清理 componentSelectors 表。

---

### ComponentSelector 专用函数

#### dgsColorPickerSetComponentSelectorValue(cs, value)

设置分量选择器的值 (0-100)，并移动游标位置。

#### dgsColorPickerGetComponentSelectorValue(cs)

获取分量选择器的当前值 (0-100)。

#### dgsComponentSelectorSetCursorThickness(cs, thickness)

设置分量选择器的游标厚度。

#### dgsComponentSelectorGetCursorThickness(cs)

获取分量选择器的游标厚度。

#### dgsColorPickerSetComponentSelectorMask(cs, maskTexture)

设置分量选择器的遮罩纹理。传入 `nil` 移除遮罩。

#### dgsColorPickerGetComponentSelectorMask(cs)

获取分量选择器的遮罩纹理，无遮罩返回 `false`。

---

### 颜色空间转换函数

以下工具函数可独立使用，不依赖 ColorPicker 元素：

| 函数 | 输入 | 输出 | 说明 |
|------|------|------|------|
| `dgsHSLToHSV(H, S, L, A)` | HSL + Alpha | HSV + Alpha | HSL 转 HSV |
| `dgsHSVToHSL(H, S, V, A)` | HSV + Alpha | HSL + Alpha | HSV 转 HSL |
| `dgsHSLToRGB(H, S, L, A)` | HSL + Alpha | RGB + Alpha | HSL 转 RGB |
| `dgsHSVToRGB(H, S, V, A)` | HSV + Alpha | RGB + Alpha | HSV 转 RGB |
| `dgsRGBToHSL(R, G, B, A)` | RGB + Alpha | HSL + Alpha | RGB 转 HSL |
| `dgsRGBToHSV(R, G, B, A)` | RGB + Alpha | HSV + Alpha | RGB 转 HSV |

---

## 数据结构

### AvailableColorType

```lua
AvailableColorType = {
    RGB = { R={1,255}, G={2,255}, B={3,255} },
    HSL = { H={1,360}, S={2,100}, L={3,100} },
    HSV = { H={1,360}, S={2,100}, V={3,100} },
}
```

每个分量记录其在内部数组中的索引和最大值。

### ColorAttributeOrder

```lua
ColorAttributeOrder = {
    RGB = {"R","G","B"},
    HSL = {"H","S","L"},
    HSV = {"H","S","V"},
}
```

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsColorPickerChange` | cp, oldRGB, oldHSL, oldHSV, oldAlpha | 颜色变化时 (SetColor) |
| `onDgsColorPickerComponentSelectorChange` | cs, newValue, oldValue | 分量选择器值变化时 |
| `onDgsPluginCreate` | element, sourceResource | 插件元素创建时 |

---

## Shader 依赖清单

| Shader 文件 | 用途 | 全局变量 |
|-------------|------|----------|
| `HSVRing.fx` | 环形 HSV 色彩空间渲染 | - |
| `HSVRingSel.fx` | HSVRing 三角形选区 | Hue |
| `HSLSquare.fx` | 方形 HSL 色彩空间渲染 | - |
| `HSDisk.fx` | 盘型 HS 色彩空间渲染 | - |
| `HLDisk.fx` | 盘型 HL 色彩空间渲染 | - |
| `PickCircle.fx` | 选择指示圆点 | Hue |
| `RGBComponent.fx` | RGB 分量滑条渲染 | RGB_Chg, vertical, isReversed, StaticMode |
| `HSLComponent.fx` | HSL 分量滑条渲染 | HSL_Chg, vertical, isReversed, StaticMode |
| `HSVComponent.fx` | HSV 分量滑条渲染 | HSV_Chg, vertical, isReversed, StaticMode |
| `ALPComponent.fx` | Alpha 分量滑条渲染 | vertical, isReversed |

---

## 内部架构详解

### 鼠标交互逻辑

每种模式都有对应的 Change 处理函数，通过 `onDgsMouseDrag` 和 `onDgsMouseClickDown` 事件触发：

| 模式 | 处理函数 | 算法 |
|------|----------|------|
| HSVRing | `HSVRingChange` | 通过 `dgsFindRotationByCenter` 获取旋转角+距中心距离；外环区(0.4-0.5)修改Hue，内三角区(<0.4)修改SV |
| HSLSquare | `HSLSquareChange` | 通过 `XYToHSL` 将鼠标位置映射到 HSL |
| HSDisk | `HSDiskChange` | 通过 `dgsFindRotationByCenter` 获取角度和距离；角度=Hue，距离=Saturation |
| HLDisk | `HLDiskChange` | 类似 HSDisk，距离映射为 Lightness (反向) |

### 数学辅助函数

| 函数 | 说明 |
|------|------|
| `HSLToXY(H, S)` | HSL 值转 HSLSquare 上的 XY 坐标 |
| `XYToHSL(X, Y)` | HSLSquare 上的 XY 坐标转 HSL 值 |
| `dgsProjectHSVToXY(H, S, V)` | HSV 值投影到 HSVRing 三角形中的 XY 坐标 |
| `dgsProjectHXYToSV(H, x, y)` | HSVRing 三角形中的 XY 坐标反算 SV 值 |
| `HSToRR(H, S)` | HS 值转 HSDisk 上的极坐标 (r/R) |
| `HLToRR(H, L)` | HL 值转 HLDisk 上的极坐标 (r/R) |

### setCool 防护机制

在 `dgsColorPickerSetColor` 触发组件更新时，会设置 `setCool = true` 标志，防止组件更新函数被递归触发。这是一个关键的防循环更新机制。

---

## 使用示例

```lua
-- 创建 HSVRing 颜色选择器
local colorPicker = dgsCreateColorPicker("HSVRing", 50, 50, 300, 300, false)

-- 获取当前 RGB 颜色
local r, g, b, a = dgsColorPickerGetColor(colorPicker, "RGB")

-- 设置颜色
dgsColorPickerSetColor(colorPicker, 255, 0, 0, 255, "RGB")

-- 创建分量选择器并绑定
local redBar = dgsColorPickerCreateComponentSelector(400, 50, 30, 300, true, false, nil, 3, 5)
dgsBindToColorPicker(redBar, colorPicker, "RGB", "R")

-- 创建透明度滑条
local alphaBar = dgsColorPickerCreateComponentSelector(450, 50, 30, 300, true, false, nil, 3, 5)
dgsBindToColorPicker(alphaBar, colorPicker, "RGB", "A")

-- 监听颜色变化
addEventHandler("onDgsColorPickerChange", colorPicker, function(cp, oldRGB, oldHSL, oldHSV, oldA)
    local r, g, b, a = dgsColorPickerGetColor(cp, "RGB")
    outputChatBox(string.format("Color changed: R=%d G=%d B=%d A=%d", r, g, b, a))
end)
```

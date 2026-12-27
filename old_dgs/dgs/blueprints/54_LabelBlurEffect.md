# 54 - LabelBlurEffect 插件蓝图

## 基本信息

- **插件名称**: LabelBlurEffect (Label 文本模糊效果)
- **插件类型**: 无独立插件类型（作为 Label 的附加效果）
- **源文件**: `plugin/labelBlurEffect.lua`
- **分类**: 特效 / 文本模糊
- **依赖插件**: BlurBox (dgs-dxblurbox), CustomRenderer (dgs-dxcustomrenderer)

---

## 功能概述

LabelBlurEffect 是一个为 DGS Label 元素添加文本模糊效果的辅助函数。它结合 CustomRenderer（用于将文本渲染到 RenderTarget）和 BlurBox（用于对 RenderTarget 进行高斯模糊），创建一种模糊文本效果，常见于背景文字的视觉增强。

---

## 创建函数

### dgsCreateBlurTextEffect

```lua
element dgsCreateBlurTextEffect(element label, float offsetx, float offsety, float level, float intensity, float brightness)
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| label | element | 是 | 目标 dgs-dxlabel 元素 |
| offsetx | number | 是 | 模糊文本 X 偏移量（当前未使用） |
| offsety | number | 是 | 模糊文本 Y 偏移量（当前未使用） |
| level | number | 是 | 模糊级别，传递给 BlurBox.SetLevel |
| intensity | number | 是 | 模糊强度，传递给 BlurBox.SetIntensity |
| brightness | number | 是 | 亮度系数，传递给 BlurBox.SetBrightness |

**返回值**: 创建的 BlurBox 元素。

**注意**: offsetx 和 offsety 参数目前仅在函数签名中声明接受，但在实际的 `dgsCreateCustomRenderer` 代码体和 `onDgsSizeChange` 回调中都将其硬编码为 0，偏移功能尚未实际实现。

---

## 内部架构

### 渲染管线

```
Label 文本
    ↓
CustomRenderer (渲染文本到 RenderTarget) → renderTarget
    ↓
BlurBox (对 renderTarget 进行高斯模糊)    → 模糊后的纹理
    ↓
Label 渲染 (叠加原始 + 模糊纹理)
```

### 第 1 步: CustomRenderer (文本捕获)

创建一个与 Label 同尺寸的 CustomRenderer，其渲染函数执行：
1. 从 Label 获取文本属性 (textSize, font, textColor, text, alignment, rotation, clip, wordBreak, colorCoded, subPixelPositioning, textOffset)
2. 设置 `dxSetRenderTarget` 为 CustomRenderer 的 RenderTarget
3. 使用 `dxDrawText` 在 RenderTarget 上绘制文本（使用 Label 的所有原始属性）
4. 恢复 RenderTarget

### 第 2 步: BlurBox (模糊处理)

创建一个 BlurBox，其输入端为 CustomRenderer 的 RenderTarget，使用参数:
- `blurBox` 尺寸与 Label 一致
- `level` 控制模糊迭代次数 (传递给 Shader 宏 `MACRO_Level`)
- `intensity` 控制模糊强度
- `brightness` 控制亮度

### 第 3 步: Label 渲染注入

通过 DGS 的 `functionRunBefore` 和 `functions` 机制，将自定义渲染代码注入 Label：

```lua
dgsSetProperty(label, "functionRunBefore", true)
dgsSetProperty(label, "functions", [[
    local cr = dgsElementData[self].blurEffect
    local bb = dgsElementData[self].blurBox
    dxDrawImage(x, y, w, h, cr)   -- 先画模糊文本
    dxDrawImage(x, y, w, h, bb)   -- 再画 BlurBox 结果
]])
```

### 尺寸同步

通过监听 `onDgsSizeChange` 事件，确保 CustomRenderer 和 BlurBox 的尺寸始终与 Label 保持同步：

```lua
addEventHandler("onDgsSizeChange", label, function()
    local w, h = dgsGetSize(source)
    dgsCustomRendererSetRenderTargetResolution(customRenderer, w, h)
    dgsBlurBoxSetResolution(blurbox, w, h)
end)
```

### 生命周期管理

- 使用 `dgsAttachToAutoDestroy` 将 CustomRenderer 和 BlurBox 绑定到 Label
- 当 Label 被销毁时，CustomRenderer 和 BlurBox 自动销毁

---

## 注册的属性 (通过 dgsSetProperty 设置于 Label)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `blurBox` | element | 关联的 BlurBox 元素 |
| `blurEffect` | element | 关联的 CustomRenderer 元素 |
| `functionRunBefore` | boolean | 设为 true 以启用前置渲染函数 |
| `functions` | string | 自定义渲染代码（注入渲染管线） |

**设于 CustomRenderer 的属性**:

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `parentLabel` | element | 指向源 Label |

---

## 事件

| 事件 | 触发时机 | 说明 |
|------|----------|------|
| `onDgsSizeChange` | Label 尺寸变化时 | 同步 CustomRenderer 和 BlurBox 的分辨率 |

---

## 依赖

- **BlurBox 插件** (`plugin/BlurBox/blurBox.lua` + `plugin/BlurBox/blurBox.fx`): 提供高斯模糊功能
- **CustomRenderer 核心** (`Core/customRenderer.lua`): 提供 RenderTarget 文本捕获
- **BlurBox Shader 宏**: `MACRO_IsHorizontal`, `MACRO_Level`
- **BlurBox Shader 参数**: `screenSource`, `intensity`, `brightness`

---

## 使用示例

```lua
-- 创建一个 Label
local label = dgsCreateLabel(50, 50, 300, 80, "模糊文本效果", false)

-- 添加模糊效果
local blurbox = dgsCreateBlurTextEffect(label, 0, 0, 5, 1.0, 1.5)
-- offsetx/offsety 暂时未实际使用
-- level=5 (中等模糊级别)
-- intensity=1.0 (默认强度)
-- brightness=1.5 (略亮)

-- 调整模糊参数
dgsBlurBoxSetLevel(blurbox, 10)       -- 更强的模糊
dgsBlurBoxSetIntensity(blurbox, 2.0)  -- 更大的模糊半径
dgsBlurBoxSetBrightness(blurbox, 0.8) -- 降低亮度
```

---

## 注意事项

1. **性能**: 该效果涉及 RenderTarget 创建和二次渲染，在高频更新的场景中会显著消耗 GPU 资源
2. **文本属性继承**: 当 Label 的文本属性（颜色、字体、对齐等）变更后，CustomRenderer 会自动反映变化，因为渲染函数每次渲染时都从 `dgsElementData` 读取最新值
3. **offsetx/offsety 暂未启用**: 函数签名中声明了这两个参数但目前实现中硬编码为 0。如果需要偏移效果，需要修改 CustomRenderer 内的 offset 计算
4. **无独立插件类型**: 该功能不注册插件类型，而是组合现有插件 (BlurBox + CustomRenderer)
5. **Label 专属**: 该效果仅适用于 `dgs-dxlabel` 类型元素

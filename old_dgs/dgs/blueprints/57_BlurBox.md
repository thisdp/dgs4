# 57 - BlurBox 插件蓝图

## 基本信息

- **插件名称**: BlurBox (高斯模糊盒)
- **插件类型**: `dgs-dxblurbox`
- **源文件**: `plugin/BlurBox/blurBox.lua`
- **Shader 文件**: `plugin/BlurBox/blurBox.fx`
- **分类**: 特效 / 模糊
- **实现方式**: CustomRenderer + 双 Pass 横向/纵向分离模糊 + RenderTarget 链

---

## 功能概述

BlurBox 实现了可配置强度的高斯模糊效果。它通过两遍 Shader Pass（水平模糊 + 垂直模糊）对源纹理或屏幕捕获进行模糊处理。支持模糊级别 (Level)、强度 (Intensity) 和亮度 (Brightness) 调节，可选择性叠加额外 Shader 滤镜，也可直接作为 DGS Image 的纹理源。

---

## 创建函数

### dgsCreateBlurBox

```lua
element dgsCreateBlurBox(number w, number h, element sourceTexture, number level)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| w | number | 是 | - | BlurBox 渲染目标宽度 |
| h | number | 是 | - | BlurBox 渲染目标高度 |
| sourceTexture | element | 否 | nil | 源纹理。为 nil 时使用全局屏幕捕获 |
| level | number | 否 | 5 | 模糊级别 (0-15)，控制 Shader 循环中的采样次数 |

**返回值**: `dgs-dxblurbox` 类型的 CustomRenderer 元素。

**内部流程**:
1. 创建 CustomRenderer 并绑定 `dgsBlurBoxDraw` 渲染函数
2. 若提供了 sourceTexture，存储引用，绑定 `blurBox` 数据到源纹理
3. 若未提供 sourceTexture，创建全局 `BlurBoxGlobalScreenSource`（尺寸为屏幕的 1/2）
4. 创建两个 Shader：水平模糊 `shaderH` (MACRO_IsHorizontal=1) 和垂直模糊 `shaderV`
5. 创建两个 RenderTarget：`bufferRTH` (水平模糊结果) 和 `bufferRTV` (垂直模糊结果)
6. 设置纹理边缘为 `"mirror"` 模式防止边界伪影
7. 绑定自动销毁链：shaderH(priority=-1), shaderV(-2), bufferRTH(-3), bufferRTV(-4)
8. 初始化 intensity=1, level=5, blendMode="blend"

---

## 渲染管线 (`dgsBlurBoxDraw`)

```
┌──────────────────────────────────────────┐
│ 1. 获取源                                    │
│    有 sourceTexture → 直接用                   │
│    无 sourceTexture → 使用 BlurBoxGlobalScreenSource │
│               ↓                              │
│ 2. Pass 1: 水平模糊 (shaderH)                  │
│    sourceTexture → dxSetRenderTarget(bufferRTH)│
│    用 shaderH 渲染到 bufferRTH                  │
│               ↓                              │
│ 3. Pass 2: 垂直模糊 (shaderV)                  │
│    bufferRTH → dxSetRenderTarget(bufferRTV)   │
│    用 shaderV 渲染到 bufferRTV                  │
│               ↓                              │
│ 4. 可选滤镜                                     │
│    若有 filter Shader，将 bufferRTV 作为其纹理输入│
│    bufferRTV = filter                          │
│               ↓                              │
│ 5. 最终绘制                                     │
│    dxSetBlendMode("blend")                     │
│    dxDrawImage 绘制 bufferRTV 到屏幕             │
└──────────────────────────────────────────┘
```

**关键细节**:
- 屏幕捕获模式下，先调用 `dxUpdateScreenSource(BlurBoxGlobalScreenSource, true)` 更新捕获
- 使用 `dxSetBlendMode("add")` 进行累加模糊
- 使用 `dxSetBlendMode("blend")` 进行最终绘制
- 最终绘制时保存并恢复原始混合模式
- 屏幕捕获分辨率是屏幕尺寸的 1/2 (`blurboxFactor = 1/2`)

---

## Setter / Getter 函数

### 分辨率

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsBlurBoxSetResolution(bb, w, h)` | w: number, h: number | boolean | 设置模糊分辨率，会销毁并重建两个 RenderTarget |
| `dgsBlurBoxGetResolution(bb)` | - | number, number | 获取当前模糊分辨率 |

### 模糊强度

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsBlurBoxSetIntensity(bb, intensity)` | intensity: number | boolean | 设置模糊强度，更新到两个 Shader 的 intensity 参数 |
| `dgsBlurBoxGetIntensity(bb)` | - | number | 获取当前模糊强度 |

Intensity 控制 `dd.x * intensity` 和 `dd.y * intensity` 的采样偏移量，值越大模糊半径越大。

### 模糊级别

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsBlurBoxSetLevel(bb, level)` | level: number (0-15 整数) | boolean | 设置模糊级别，需要重建两个 Shader（因为 MACRO_Level 是编译时宏） |
| `dgsBlurBoxGetLevel(bb)` | - | number | 获取当前模糊级别 |

Level 控制 Shader 循环中的采样点数量 (`-level` 到 `+level`)，值越大采样点越多。

### 亮度

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsBlurBoxSetBrightness(bb, brt)` | brt: number | boolean | 设置亮度系数，更新到两个 Shader |
| `dgsBlurBoxGetBrightness(bb)` | - | number | 获取当前亮度 |

### 滤镜

| 函数 | 参数 | 说明 |
|------|------|------|
| `dgsBlurBoxSetFilter(bb, shader)` | shader: element | 在模糊后叠加一个额外的 Shader 滤镜 |

### 源纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsBlurBoxSetTexture(bb, texture)` | texture: element | boolean | 设置源纹理（替代屏幕捕获） |
| `dgsBlurBoxGetTexture(bb)` | - | element/nil | 获取源纹理 |

---

## Shader 参数 (`blurBox.fx`)

| Shader 参数 | 类型 | 说明 |
|-------------|------|------|
| `screenSource` | texture | 输入纹理（屏幕捕获或源纹理） |
| `intensity` | float | 模糊强度，控制采样步长 (默认 1.0) |
| `brightness` | float | 亮度系数，权重乘数 (默认 1.0) |
| `MACRO_Level` | 编译宏 | 半采样范围 (shaderH/shaderV 编译时定义) |
| `MACRO_IsHorizontal` | 编译宏 | 水平模糊标记 (仅 shaderH 定义) |

### Shader 算法

```hlsl
for (float i = -MACRO_Level; i <= MACRO_Level; i++) {
#ifdef MACRO_IsHorizontal
    sampled = tex2D(Sampler0, tex + float2(i * intensity * dd.x, 0));
#else
    sampled = tex2D(Sampler0, tex + float2(0, i * intensity * dd.y));
#endif
    weight = (1.0 - abs(i / MACRO_Level)) / MACRO_Level * brightness * sampled.a;
    color.rgb += sampled.rgb * weight;
    color.a += weight;
}
color.rgb /= color.a;  // 加权平均
```

权重是三角窗函数 `1 - |i/N|`，最后归一化。

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxblurbox"` |
| `shaders` | table | `{shaderH, shaderV}` 两个 Shader 对象 |
| `bufferRTH` | element | 水平模糊 RenderTarget |
| `bufferRTV` | element | 垂直模糊 RenderTarget |
| `resolution` | table | `{w, h}` 渲染目标分辨率 |
| `intensity` | number | 模糊强度 (默认 1) |
| `level` | number | 模糊级别 (默认 5) |
| `brightness` | number/nil | 亮度 |
| `sourceTexture` | element/nil | 自定义源纹理 |
| `filter` | element/nil | 可选叠加滤镜 Shader |
| `blendMode` | string | 混合模式 (默认 "blend") |

---

## 全局状态

| 变量 | 说明 |
|------|------|
| `BlurBoxGlobalScreenSource` | 全局共享的屏幕捕获源 (dxCreateScreenSource)，尺寸为 屏幕 x `blurboxFactor` |
| `blurboxShaders` | 全局 BlurBox 实例计数器 |
| `blurboxFactor` | 屏幕捕获缩小因子 = 1/2 |

---

## dgsCustomTexture 集成

BlurBox 注册了 `dgsCustomTexture["dgs-dxblurbox"]`，使其可直接作为 Image 纹理：

```lua
dgsCustomTexture["dgs-dxblurbox"] = function(x, y, w, h, u, v, us, vs, image, ...)
    return dgsElementData[image].customRenderer(x, y, w, h, image, ...)
end
```

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | BlurBox 创建时 |

---

## 依赖

- **Shader 文件**: `plugin/BlurBox/blurBox.fx`
- **Shader 宏**: `MACRO_IsHorizontal`, `MACRO_Level`
- **CustomRenderer 核心**: 作为渲染容器
- 无 HTML 依赖

---

## 使用示例

```lua
-- 创建屏幕模糊效果
local bb = dgsCreateBlurBox(400, 200, nil, 8)  -- 屏幕捕获, level=8
dgsBlurBoxSetIntensity(bb, 1.5)                 -- 增强模糊
dgsBlurBoxSetBrightness(bb, 1.2)                -- 提高亮度

-- 使用 BlurBox 作为 Image 纹理
local img = dgsCreateImage(100, 100, 400, 200, bb, false)

-- 对特定纹理进行模糊
local tex = dxCreateTexture("background.png")
local bb2 = dgsCreateBlurBox(256, 128, tex, 5)
dgsBlurBoxSetIntensity(bb2, 2.0)

-- 在模糊后叠加颜色反转滤镜
local invertShader = dxCreateShader("plugin/mask/mask-ColorInverter.fx")
dgsBlurBoxSetFilter(bb2, invertShader)

-- 动态调整模糊
dgsBlurBoxSetLevel(bb, 12)      -- 更强模糊 (0-15)
dgsBlurBoxSetResolution(bb, 800, 400)
```

---

## 注意事项

1. **性能**: 每次渲染涉及两次 RenderTarget 切换和多次 DX 绘制调用，是相对昂贵的操作。`blurboxFactor = 1/2` 的缩小因子有助于减少屏幕捕获时的像素处理量
2. **Level 重建 Shader**: 修改 Level 需要销毁并重建两个 Shader 对象，因为它通过编译宏 `MACRO_Level` 控制。频繁修改 Level 会有性能开销
3. **自动缩放**: 屏幕捕获源为 1/2 分辨率，在绘制时使用 `dxDrawImageSection` 配合位置缩放系数
4. **全局共享**: 所有无自定义源纹理的 BlurBox 共享同一个 `BlurBoxGlobalScreenSource`，但在每次渲染前都会更新它
5. **混合模式**: 模糊 Pass 使用 "add" 混合模式进行累加，最终 Pass 恢复为 "blend" 或自定义 blendMode
6. **纹理边缘**: Mirror 模式防止边界采样时的伪影

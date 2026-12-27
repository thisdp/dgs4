# 55 - Gradient 插件蓝图

## 基本信息

- **插件名称**: Gradient (渐变着色器)
- **插件类型**: `dgs-dxgradient`
- **源文件**: `plugin/Gradient/gradient.lua`
- **Shader 文件**: `plugin/Gradient/gradient.fx`
- **分类**: 绘图 / 颜色渐变

---

## 功能概述

Gradient 插件创建带颜色渐变的 DX Shader。支持从一种颜色到另一种颜色的水平渐变，渐变角度可旋转。可选覆盖底层纹理颜色或与底层纹理混合，也支持叠加可选的纹理源。

---

## 创建函数

### dgsCreateGradient

```lua
shader dgsCreateGradient(int colorFrom, int colorTo, float rotation)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| colorFrom | number (tocolor) | 是 | - | 渐变起始颜色 |
| colorTo | number (tocolor) | 是 | - | 渐变结束颜色 |
| rotation | number | 否 | 0 | 渐变旋转角度（度数） |

**返回值**: `dgs-dxgradient` 类型的 Shader 元素，失败返回 false。

**内部流程**:
1. 创建 `dxCreateShader("plugin/Gradient/gradient.fx")`
2. 设置 `asPlugin = "dgs-dxgradient"`
3. 将 colorFrom、colorTo 转为 RGBA 向量通过 `dxSetShaderValue` 传入 Shader
4. 设置 rotation
5. 触发 `onDgsPluginCreate`

---

## Setter / Getter 函数

### 渐变颜色

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsGradientSetColor(gradShader, colorFrom, colorTo)` | colorFrom: number, colorTo: number | boolean | 同时设置起始和结束颜色 |
| `dgsGradientGetColor(gradShader)` | - | number, number | 返回 colorFrom, colorTo |

**注意**: `dgsGradientGetColor` 函数中存在一个 bug：第 33 行使用了未定义的变量 `gradientShader` 而不是参数 `gradShader`。

```lua
-- 有 bug 的代码:
return dgsElementData[gradientShader].colorFrom, dgsElementData[gradientShader].colorTo
-- 应该是:
return dgsElementData[gradShader].colorFrom, dgsElementData[gradShader].colorTo
```

### 旋转角度

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsGradientSetRotation(gradShader, rotation)` | rotation: number | boolean | 设置渐变角度（度数） |
| `dgsGradientGetRotation(gradShader)` | - | number | 获取当前角度 |

旋转角度为度数，0 度表示水平渐变（从左到右），90 度表示垂直渐变。

### 覆盖源纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsGradientSetTexture(gradShader, texture)` | texture: element/nil | boolean | 设置叠加的纹理源。传入 nil 清除纹理，恢复纯色渐变 |
| `dgsGradientGetTexture(gradShader)` | - | element/nil | 获取当前叠加的纹理源 |

当设置了 sourceTexture 后，渐变颜色会与纹理进行混合。

### 颜色覆盖模式

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsGradientSetColorOverwritten(gradShader, colorOverwritten)` | colorOverwritten: boolean | boolean | 设置颜色覆盖开关 |
| `dgsGradientGetColorOverwritten(gradShader)` | - | boolean | 获取颜色覆盖模式状态 |

---

## Shader 参数 (`gradient.fx`)

| Shader 参数 | 类型 | 说明 |
|-------------|------|------|
| `sourceTexture` | texture | 叠加的源纹理 |
| `colorFrom` | float4 | 渐变起始颜色 (RGBA) |
| `colorTo` | float4 | 渐变结束颜色 (RGBA) |
| `rotation` | float | 渐变旋转角度（度数） |
| `colorOverwritten` | bool | 是否覆盖颜色（true=忽略原始颜色使用渐变，false=与纹理混合） |
| `textureRotated` | bool | 纹理是否旋转（当前代码中未使用，硬编码为 false） |

### Shader 算法

```hlsl
// 核心渐变计算:
tex -= 0.5;
float2 kValue = rotate(tex, rotation) + 0.5;
float4 colorCalculated = colorFrom + (colorTo - colorFrom) * kValue.x;
// colorOverwritten 模式:
result.rgb = colorOverwritten ? colorCalculated.rgb : (colorCalculated.rgb * result.rgb);
```

使用 `kValue.x`（旋转后的水平坐标）作为 colorFrom 到 colorTo 的插值因子 (0→1)。

### Technique

```
technique Gradient {
    pass P0 {
        SeparateAlphaBlendEnable = true;
        SrcBlendAlpha = One;
        DestBlendAlpha = InvSrcAlpha;
        PixelShader = compile ps_2_0 gradientShader();
    }
}
```

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxgradient"` |
| `colorFrom` | number | 渐变起始颜色 (tocolor) |
| `colorTo` | number | 渐变结束颜色 (tocolor) |
| `rotation` | number | 旋转角度（度数） |
| `sourceTexture` | element/nil | 叠加纹理 |
| `colorOverwritten` | boolean | 颜色覆盖模式 |

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | Gradient 创建时 |

---

## 依赖

- **Shader 文件**: `plugin/Gradient/gradient.fx`
- 无 HTML 依赖

---

## 使用示例

```lua
-- 创建水平红到蓝渐变
local grad = dgsCreateGradient(tocolor(255, 0, 0, 255), tocolor(0, 0, 255, 255), 0)

-- 作为 Image 的纹理使用
local img = dgsCreateImage(100, 100, 300, 200, grad, false)

-- 修改渐变为垂直方向
dgsGradientSetRotation(grad, 90)

-- 修改颜色
dgsGradientSetColor(grad, tocolor(0, 255, 0, 255), tocolor(255, 255, 0, 255))

-- 叠加纹理
local tex = dxCreateTexture("myImage.png")
dgsGradientSetTexture(grad, tex)

-- 回到纯色渐变模式
dgsGradientSetColorOverwritten(grad, true)

-- 清除叠加纹理
dgsGradientSetTexture(grad, nil)
```

---

## 注意事项

1. **colorOverwritten 默认不设置**: 创建时未显式设置此值，Shader 默认值为 true（覆盖模式）。如果需要混合纹理和渐变颜色，应设为 false
2. **`dgsGradientGetColor` 存在 bug**: 函数内使用了未定义的变量 `gradientShader`，可能导致运行时错误。如果调用出错，可以直接从 `dgsElementData[grad]` 读取
3. **渐变方向**: rotation 为 0 时从左到右，90 时从下到上，增加角度逆时针旋转
4. **alpha 通道**: 渐变颜色的 alpha 参与混合计算 (`result.a *= colorCalculated.a`)
5. **纹理设置时自动切换**: 设置纹理源时，Shader 的 `textureLoad` 参数设为 true 以启用纹理采样

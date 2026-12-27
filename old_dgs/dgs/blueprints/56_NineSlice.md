# 56 - NineSlice 插件蓝图

## 基本信息

- **插件名称**: NineSlice (九宫格缩放)
- **插件类型**: `dgs-dxnineslice`
- **源文件**: `plugin/NineSlice/nineSlice.lua`
- **Shader 文件**: `plugin/NineSlice/nineSlice.fx`
- **分类**: 绘图 / UI 缩放
- **实现方式**: CustomRenderer + DX Shader

---

## 功能概述

NineSlice 是一个经典的 UI 缩放技术实现。它将一张纹理分为 9 个区域（四角 + 四边 + 中心），在缩放时四个角保持原始尺寸不变，四条边只在单一方向拉伸，只有中心区域在两个方向完全拉伸。这样就避免了简单缩放导致的边框和圆角失真问题。

---

## 九宫格区域划分

```
  ┌──────────┬──────────────────┬──────────┐
  │ 左上角    │      上边        │  右上角   │  ← 保持原始尺寸
  │ (不变)    │   (水平拉伸)     │  (不变)   │
  ├──────────┼──────────────────┼──────────┤
  │  左边     │     中心         │  右边     │  ← 中心双向拉伸
  │ (垂直拉伸) │  (双向拉伸)      │ (垂直拉伸) │
  ├──────────┼──────────────────┼──────────┤
  │ 左下角    │      下边        │  右下角   │  ← 保持原始尺寸
  │ (不变)    │   (水平拉伸)     │  (不变)   │
  └──────────┴──────────────────┴──────────┘
```

---

## 创建函数

### dgsCreateNineSlice

```lua
element dgsCreateNineSlice(element texture, float gridXLeft, float gridXRight, float gridYTop, float gridYBottom, bool relative)
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| texture | element (texture/svg) | 是 | 源纹理或 SVG |
| gridXLeft | number | 是 | 左侧水平分割线位置 |
| gridXRight | number | 是 | 右侧水平分割线位置 |
| gridYTop | number | 是 | 顶部垂直分割线位置 |
| gridYBottom | number | 是 | 底部垂直分割线位置 |
| relative | boolean | 否 (默认 false) | 分割线值为相对值 (0-1) 还是绝对像素值 |

**返回值**: `dgs-dxnineslice` 类型的 CustomRenderer 元素。

**内部流程**:
1. 创建 `dgsCreateCustomRenderer()` 作为容器
2. 创建 `dxCreateShader("plugin/NineSlice/nineSlice.fx")`
3. 获取纹理尺寸 `dxGetMaterialSize(texture)`
4. 将纹理尺寸 (tR)、当前显示尺寸 (rR) 传入 Shader
5. 若 `relative` 为 false，将分割线从像素值转为相对值 (gridX/matX)
6. 设置渲染函数 `nineSliceRender`
7. 注册 `onClientElementDestroy` 清理 Shader

---

## Setter / Getter 函数

### 九宫格分割线

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsNineSliceSetGrid(nineSlice, gridXLeft, gridXRight, gridYTop, gridYBottom, relative)` | 4 个坐标值 + relative 标记 | boolean | 设置分割线，未提供的参数保持不变 |
| `dgsNineSliceGetGrid(nineSlice, relative)` | relative: boolean | float, float, float, float | 获取 4 个分割线坐标 |

所有分割线存储为**相对值** (0-1)。Get 函数根据 `relative` 参数决定返回相对值还是绝对像素值。

### 纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsNineSliceSetTexture(nineSlice, texture)` | texture: texture/svg | boolean | 更换源纹理，自动更新纹理尺寸 |
| `dgsNineSliceGetTexture(nineSlice)` | - | element | 获取当前源纹理 |

**注意**: `dgsNineSliceSetTexture` 中存在一个 bug：第 76、79 行使用了未定义的变量 `shader` 而非 `dgsElementData[nineSlice].renderShader`。

---

## 渲染函数 (`nineSliceRender`)

该函数在每次 CustomRenderer 渲染时调用，负责将当前显示尺寸和分割线更新到 Shader：

```lua
function nineSliceRender(posX, posY, width, height, self, rotation, ...)
    dxSetShaderValue(shader, "rR", width, height)   -- 更新显示尺寸
    dxSetShaderValue(shader, "gdX", gridX)           -- 更新 X 分割线
    dxSetShaderValue(shader, "gdY", gridY)           -- 更新 Y 分割线
    dxDrawImage(posX, posY, width, height, shader, ...)
end
```

---

## Shader 参数 (`nineSlice.fx`)

| Shader 参数 | 类型 | 说明 |
|-------------|------|------|
| `sourceTexture` | texture | 源纹理 |
| `gdX` | float2 | X 轴分割线位置 {left, right}，范围为 0-1 |
| `gdY` | float2 | Y 轴分割线位置 {top, bottom}，范围为 0-1 |
| `tR` | float2 | 纹理的原始分辨率 (textureResolution) |
| `rR` | float2 | 渲染目标的当前尺寸 (renderResolution) |

### Shader 算法

```hlsl
float4 nineSlice(float2 tex:TEXCOORD0, float4 color:COLOR0):COLOR0{
    float2 P = 0;
    float2 t = tex * rR;  // 当前像素在渲染区域中的绝对坐标
    float horz = rR.x * (t.x > tR.x * gdX[0]);   // 判断是否在左分割线的右侧
    float vect = rR.y * (t.y > tR.y * gdY[0]);   // 判断是否在上分割线的下方

    if (在中间区域) {
        // 9 个区域分别计算纹理采样坐标 P
        // 核心: 将渲染坐标通过 map 函数映射回原始纹理坐标
        // 四个角: 直接映射对应角
        // 四条边: 该方向维持原始比例
        // 中心: 双向拉伸
    }
    color *= tex2D(Sampler, P);
    return color;
}
```

**Sampler 设置**: MinFilter=MagFilter=MipFilter=None, AddressU=AddressV=Wrap

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxnineslice"` |
| `renderImage` | element | 源纹理 |
| `textureResolution` | table | `{matX, matY}` 纹理原始尺寸 |
| `gridX` | table | `{gridXLeft, gridXRight}` 相对值 |
| `gridY` | table | `{gridYTop, gridYBottom}` 相对值 |
| `renderShader` | element | DX Shader 对象 |

---

## 生命周期

- **Shader 清理**: 监听 `onClientElementDestroy` 事件，在 NineSlice 销毁时自动销毁关联的 DX Shader
- **CustomRenderer**: 继承 CustomRenderer 的标准生命周期

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | NineSlice 创建时 |
| `onClientElementDestroy` | NineSlice 销毁时 (内部清理 Shader) |

---

## 依赖

- **Shader 文件**: `plugin/NineSlice/nineSlice.fx`
- **CustomRenderer 核心**: CustomRenderer 作为渲染容器
- 无 HTML 依赖

---

## 使用示例

```lua
-- 加载一张带边框的按钮纹理
local tex = dxCreateTexture("button_border.png")
local matX, matY = dxGetMaterialSize(tex)  -- 假设 128x64

-- 创建 NineSlice，边框 20px 不变形，中心 3x3 区域拉伸
local nineSlice = dgsCreateNineSlice(tex, 20, matX-20, 20, matY-20, false)
-- 使用绝对像素值分割

-- 显示为 DGS Image
local img = dgsCreateImage(100, 100, 400, 80, nineSlice, false)
-- 400x80 的按钮，边框和圆角不会失真

-- 用相对值模式设置分割线
dgsNineSliceSetGrid(nineSlice, 0.15, 0.85, 0.25, 0.75, true)

-- 更换纹理
local newTex = dxCreateTexture("button_green.png")
dgsNineSliceSetTexture(nineSlice, newTex)
```

---

## 注意事项

1. **`dgsNineSliceSetTexture` 存在 bug**: 函数内使用了未定义的变量 `shader`，需要修复为 `dgsElementData[nineSlice].renderShader`
2. **分割线存储为相对值**: 无论创建时传入何种单位，内部始终存储为 0-1 范围的相对值
3. **纹理类型**: 支持 MTA `texture` 和 DGS `svg` 两种类型
4. **CustomRenderer 特性**: 继承 CustomRenderer 的所有特性，包括旋转、颜色色调、旋转中心偏移等
5. **renderImage 不会自动更新**: 更换纹理后，renderImage 更新但 NineSlice 对象的引用也随之更新

# 58 - Mask 插件蓝图

## 基本信息

- **插件名称**: Mask (遮罩效果)
- **插件类型**: `dgs-dxmask`
- **源文件**: `plugin/mask/mask.lua`
- **Shader 文件**:
  - `plugin/mask/mask-Circle.fx` — 圆形遮罩
  - `plugin/mask/mask-BackGroundFilter.fx` — 背景滤镜
  - `plugin/mask/mask-ColorInverter.fx` — 颜色反转
  - `plugin/mask/maskTexture.fx` — 纹理遮罩
- **分类**: 特效 / 遮罩

---

## 功能概述

Mask 插件提供了多种遮罩效果，将源纹理通过不同方式进行处理：

1. **圆形遮罩** (mask-Circle): 将纹理裁剪为圆形
2. **背景滤镜** (mask-BackGroundFilter): 对纹理应用背景过滤
3. **颜色反转** (mask-ColorInverter): 反转纹理颜色
4. **纹理遮罩** (maskTexture): 使用另一张纹理的亮度作为 alpha 通道
5. **自定义 Shader**: 接受已有的 Shader 直接作为遮罩

---

## 创建函数

### dgsCreateMask

```lua
shader dgsCreateMask(element texture1, string/element texture2, table settings)
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| texture1 | element (texture) | 是 | 源纹理（被遮罩的纹理） |
| texture2 | string / element | 是 | 遮罩类型或遮罩纹理。支持: 内置名称字符串 / 纹理 / SVG / 已有 Shader |
| settings | table | 否 (默认 {}) | 额外的 Shader 参数设置 |

**参数 2 (texture2) 支持的类型**:
| texture2 类型 | 行为 | 使用的 Shader |
|---------------|------|---------------|
| `"circle"` | 圆形遮罩 | `plugin/mask/mask-Circle.fx` |
| `"backgroundFilter"` | 背景过滤 | `plugin/mask/mask-BackGroundFilter.fx` |
| `"colorInverter"` | 颜色反转 | `plugin/mask/mask-ColorInverter.fx` |
| texture / svg 元素 | 纹理亮度遮罩 | `plugin/mask/maskTexture.fx` |
| shader 元素 | 直接使用已有 Shader | 使用传入的 Shader |

**返回值**: `dgs-dxmask` 类型的 Shader 元素。

**内部流程**:
1. 验证 texture1 为纹理
2. 根据 texture2 类型选择内置 Shader 或使用传入的 Shader
3. 创建/设置 Shader 值: `sourceTexture`, 内置遮罩的参数 (settings), 或 maskTexture
4. 设置 `asPlugin = "dgs-dxmask"`
5. 触发 `onDgsPluginCreate`

---

## Setter / Getter 函数

### 源纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsMaskSetTexture(mask, texture)` | texture: element | boolean | 更换被遮罩的源纹理 |
| `dgsMaskGetTexture(mask)` | - | element | 获取当前源纹理 |

### 通用设置

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsMaskSetSetting(mask, settingName, value)` | settingName: string, value: any | boolean | 设置/更新任意 Shader 参数 (同时存储到 dgsElementData 和 Shader) |
| `dgsMaskGetSetting(mask, settingName)` | settingName: string | any | 获取 Shader 参数值 |

### 纹理位置/尺寸辅助函数

| 函数 | 参数 | 说明 |
|------|------|------|
| `dgsMaskCenterTexturePosition(mask, w, h)` | w: number, h: number | 根据显示尺寸计算纹理居中偏移，设置 `offset` 参数 |
| `dgsMaskAdaptTextureSize(mask, w, h)` | w: number, h: number | 根据显示尺寸计算纹理自适应缩放，设置 `scale` 参数 |

这两个函数计算逻辑相同：根据宽高比 `ratio = w/h`，计算缩放因子 `scaleW = max(ratio, 1)`, `scaleH = max(1/ratio, 1)`，然后设置遮罩的 offset/scale 以使纹理适应显示区域。

---

## 内置遮罩类型详情

### 1. 圆形遮罩 (`mask-Circle.fx`)

| Shader 参数 | 类型 | 默认值 | 说明 |
|-------------|------|--------|------|
| `sourceTexture` | texture | (必填) | 被遮罩的源纹理 |
| `borderSoft` | float | 0.02 | 边缘柔和度 |
| `radius` | float | 0.5 | 圆形半径（相对于显示区域） |
| `offset` | float3 | (0,0,1) | 纹理偏移 (xy=偏移量, z=是否相对偏移) |
| `scale` | float3 | (1,1,1) | 纹理缩放 (xy=缩放因子, z=是否相对缩放) |

算法：计算像素到中心的距离，超过 `radius + borderSoft` 的像素 alpha=0，在 radius 附近的像素使用 `saturate` 进行柔和过渡。

### 2. 纹理遮罩 (`maskTexture.fx`)

| Shader 参数 | 类型 | 说明 |
|-------------|------|------|
| `sourceTexture` | texture | 被遮罩的源纹理 |
| `maskTexture` | texture | 遮罩纹理（其亮度决定 alpha） |

算法: `sourceColor.a = (maskColor.r + maskColor.g + maskColor.b) / 3.0 * maskColor.a`，即使用遮罩纹理的亮度值（RGB 平均值）乘以 alpha 作为输出 alpha。

### 3. 颜色反转 (`mask-ColorInverter.fx`)

将纹理颜色取反（1 - color），用于反向遮罩效果。

### 4. 背景滤镜 (`mask-BackGroundFilter.fx`)

对纹理应用背景过滤效果。

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxmask"` |
| `sourceTexture` | element | 被遮罩的源纹理 |
| `maskTexture` | element | 遮罩纹理 (仅纹理遮罩模式) |
| `[settings keys]` | any | 通过 dgsMaskSetSetting 设置的任意参数 |

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | Mask 创建时 |

---

## 依赖

- **Shader 文件**:
  - `plugin/mask/mask-Circle.fx`
  - `plugin/mask/mask-BackGroundFilter.fx`
  - `plugin/mask/mask-ColorInverter.fx`
  - `plugin/mask/maskTexture.fx`
- 无 HTML 依赖

---

## 使用示例

```lua
-- 圆形遮罩: 将方形纹理裁剪为圆形
local tex = dxCreateTexture("avatar.png")
local circleMask = dgsCreateMask(tex, "circle", {radius = 0.45})
local img1 = dgsCreateImage(0, 0, 100, 100, circleMask, false)

-- 纹理遮罩: 使用渐变纹理作为 alpha 通道
local gradTex = dxCreateTexture("gradient_mask.png")
local texMask = dgsCreateMask(tex, gradTex)
local img2 = dgsCreateImage(200, 100, 200, 200, texMask, false)

-- 颜色反转
local invertMask = dgsCreateMask(tex, "colorInverter")
local img3 = dgsCreateImage(400, 100, 200, 200, invertMask, false)

-- 使用辅助函数居中纹理
local centeredMask = dgsCreateMask(tex, "circle")
dgsMaskCenterTexturePosition(centeredMask, 200, 200)
dgsMaskAdaptTextureSize(centeredMask, 200, 200)

-- 自由设置 Shader 参数
dgsMaskSetSetting(circleMask, "radius", 0.8)
dgsMaskSetSetting(circleMask, "borderSoft", 0.05)

-- 更换遮罩的源纹理
local newTex = dxCreateTexture("avatar2.png")
dgsMaskSetTexture(circleMask, newTex)
```

---

## 注意事项

1. **Shader 直接传入模式**: 当 texture2 是一个 Shader 元素时，Mask 不会创建新的 Shader，而是直接在该 Shader 上设置参数。这意味着会修改原始 Shader 的行为
2. **texture2 已注册 Shader 类型的复用**: 如果传入一个已存在的 `dgs-dxmask` 类型元素作为 texture2，其行为等同于 Shader 直接传入模式
3. **offset/scale 的第三个分量**: `offset.z` 和 `scale.z` 用于控制是使用相对值（1）还是绝对值（0）。辅助函数 `dgsMaskCenterTexturePosition` 和 `dgsMaskAdaptTextureSize` 始终设置 z=1（相对模式）
4. **纹理遮罩的亮度计算**: 三个通道的平均值作为 alpha，这意味着只有纹理的亮度信息被使用，颜色信息被忽略

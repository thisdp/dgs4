# 60 - BasicShape Circle 插件蓝图

## 基本信息

- **插件名称**: BasicShape Circle (圆形/环形/扇形)
- **插件类型**: `dgs-dxcircle`
- **源文件**: `plugin/BasicShape/circle.lua`
- **Shader 文件**: `plugin/BasicShape/circle.fx`
- **分类**: 绘图 / 基础图形

---

## 功能概述

Circle 插件通过 DX Shader 渲染一个可配置的圆形/环形/扇形。支持外半径、内半径（环形模式）、角度范围（扇区模式）、旋转方向、纹理贴图、纹理旋转以及颜色叠加。适用于环形进度条、扇形图表、圆形头像裁剪等场景。

---

## 几何属性

```
        角度范围 (angle, 0-360°)
          ↙
    ┌─────────────┐
   ╱   外侧半径     ╲
  │   (outsideRadius)  │
  │  ┌───────────┐  │
  │  │  内侧半径   │  │  ← insideRadius (设为 0 = 实心)
  │  └───────────┘  │
   ╲               ╱
    └─────────────┘
       旋转方向
  direction=true  → 逆时针
  direction=false → 顺时针
```

---

## 创建函数

### dgsCreateCircle

```lua
shader dgsCreateCircle(float outsideRadius, float insideRadius, float angle, int color, element texture)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| outsideRadius | number | 否 | 0.5 | 外半径 (0-1 相对值) |
| insideRadius | number | 否 | 0.2 | 内半径 (0-1 相对值)。设为 0 时为实心圆 |
| angle | number | 否 | 360 | 角度 (0-360 度) |
| color | number (tocolor) | 否 | tocolor(255,255,255,255) | 填充颜色 |
| texture | element | 否 | nil | 叠加纹理。为 nil 时使用 DGSBuiltInTex.white_1x1 |

**返回值**: `dgs-dxcircle` 类型的 Shader 元素。

**内部流程**:
1. 读取并编译 `plugin/BasicShape/circle.fx`（使用 `fileOpen` + `fileRead`）
2. 设置默认纹理为 `DGSBuiltInTex.white_1x1`
3. 设置 `colorOverwritten = true`
4. 调用各 Setter 设置初始值
5. 触发 `onDgsPluginCreate`

---

## Setter / Getter 函数

### 半径

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetRadius(circle, outsideRadius, insideRadius)` | outsideRadius: number, insideRadius: number | boolean | 设置外半径和内半径（0-1 相对值） |
| `dgsCircleGetRadius(circle)` | - | number, number | 获取外半径和内半径 |

- outsideRadius = 0.5 表示半径是显示区域宽度的一半
- insideRadius = 0 时为实心圆，> 0 时为环形
- 省略的参数保持当前值不变

### 角度

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetAngle(circle, angle)` | angle: number (0-360) | boolean | 设置扇形角度范围 |
| `dgsCircleGetAngle(circle)` | - | number | 获取当前角度 |

角度通过 `math.clamp(angle, 0, 360)` 限定在 0-360 范围内。angle=360 时为完整圆形/环形，< 360 时为扇形。

### 旋转

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetRotation(circle, rot)` | rot: number (度数) | boolean | 设置图形旋转角度 |
| `dgsCircleGetRotation(circle)` | - | number | 获取当前旋转角度 |

旋转是图形本身的旋转（绕中心），控制扇区的起始位置。

### 方向

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetDirection(circle, direction)` | direction: boolean | boolean | true=逆时针, false=顺时针 |
| `dgsCircleGetDirection(circle)` | - | boolean | 获取方向 |

### 颜色

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetColor(circle, color)` | color: number (tocolor) | boolean | 设置填充颜色 |
| `dgsCircleGetColor(circle)` | - | number | 获取当前颜色 |

### 颜色覆盖

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetColorOverwritten(circle, colorOverwritten)` | colorOverwritten: boolean | boolean | 设置颜色覆盖模式 |
| `dgsCircleGetColorOverwritten(circle)` | - | boolean | 获取颜色覆盖模式 |

true = 使用 circle 自己的颜色完全覆盖；false = 与调用处的颜色混合。

### 纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetTexture(circle, texture)` | texture: element/nil | boolean | 设置叠加纹理。nil 恢复为白色 |
| `dgsCircleGetTexture(circle)` | - | element/nil | 获取当前纹理 |

### 纹理旋转

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCircleSetTextureRotation(circle, rot, rotCenterX, rotCenterY)` | rot: number, rotCenterX: number, rotCenterY: number | boolean | 设置纹理旋转角度和旋转中心 |
| `dgsCircleGetTextureRotation(circle)` | - | number, number, number | 获取纹理旋转角度和旋转中心 (rot, cx, cy) |

纹理旋转是独立于图形旋转的额外旋转，可以用于纹理方向调整。旋转中心默认为 (0,0)。

---

## Shader 参数 (`circle.fx`)

| Shader 参数 | 类型 | 默认值 | 说明 |
|-------------|------|--------|------|
| `sourceTexture` | texture | white_1x1 | 叠层的纹理 |
| `outsideRadius` | float | 0.9 | 外半径 (Shader 内部用 1-radius 表示距离) |
| `insideRadius` | float | 0.2 | 内半径 |
| `angle` | float | 360 | 角度范围（度数） |
| `rotation` | float | 0 | 图形旋转（度数） |
| `textureRot` | float | 0 | 纹理旋转（度数） |
| `textureRotCenter` | float2 | (0.5, 0.5) | 纹理旋转中心 |
| `color` | float4 | (1,1,1,1) | 填充颜色 (RGBA) |
| `colorOverwritten` | bool | true | 颜色覆盖开关 |
| `direction` | bool | true | 方向 (true=逆时针) |
| `borderSoft` | float | 0.01 | 边缘柔和度 |
| `UV` | float4 | (0,0,1,1) | UV 坐标范围 |

### Shader 算法概要

1. **纹理坐标变换**: 应用 UV 范围 → 应用图形旋转 → 应用纹理旋转 → 采样纹理
2. **颜色计算**: colorOverwritten 模式使用固定 color，否则使用传入颜色
3. **角度判定**: 使用 atan2 计算像素角度，根据 direction 判断是否在扇形范围内
4. **边缘柔化**: 在扇形边缘和内外半径边缘使用 `saturate` 进行柔和过渡
5. **边框柔化**: 使用 `borderSoft` 和屏幕空间导数 `ddx/ddy` 计算像素级柔和度

### Technique

```
technique circleTechnique {
    pass p0 {
        SeparateAlphaBlendEnable = true;
        SrcBlendAlpha = One;
        DestBlendAlpha = InvSrcAlpha;
        PixelShader = compile ps_2_a circleShader();
    }
}
```

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxcircle"` | 插件类型 |
| `outsideRadius` | number | 0.5 | 外半径 |
| `insideRadius` | number | 0.2 | 内半径 |
| `angle` | number | 360 | 角度 |
| `rotation` | number | 0 | 图形旋转 |
| `direction` | number | 1 | 方向 (1=逆时针, 0=顺时针) |
| `color` | number | 0xFFFFFFFF | 填充颜色 |
| `colorOverwritten` | boolean | true | 颜色覆盖模式 |
| `sourceTexture` | element/nil | nil | 纹理源 |
| `textureRot` | number | 0 | 纹理旋转 |
| `textureRotCenter` | table | {0,0} | 纹理旋转中心 |

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | Circle 创建时 |

---

## 依赖

- **Shader 文件**: `plugin/BasicShape/circle.fx`
- **内置资源**: `DGSBuiltInTex.white_1x1` (1x1 白色纹理)
- 无 HTML 依赖

---

## 使用示例

```lua
-- 圆形头像裁剪
local avatarTex = dxCreateTexture("avatar.png")
local avatarCircle = dgsCreateCircle(0.5, 0, 360, tocolor(255,255,255,255), avatarTex)
local img = dgsCreateImage(0, 0, 128, 128, avatarCircle, false)

-- 环形进度条 (75% 进度)
local progressRing = dgsCreateCircle(0.45, 0.35, 270, tocolor(0, 200, 100, 255))
-- angle=270 表示 75% 的环

-- 调整旋转使缺口在顶部
dgsCircleSetRotation(progressRing, 135)  -- 旋转使起始位置在顶部

-- 实心扇形
local pieSlice = dgsCreateCircle(0.5, 0, 120, tocolor(255, 100, 0, 200))
-- angle=120, 1/3 扇形

-- 顺时针方向
dgsCircleSetDirection(pieSlice, false)

-- 获取当前半径
local outer, inner = dgsCircleGetRadius(progressRing)
```

---

## 注意事项

1. **半径是相对值**: 0-1 范围，相对于显示区域。半径为 0.5 时图形正好内切于显示区域的矩形
2. **angle 限制**: 通过 `math.clamp(angle, 0, 360)` 强制限定
3. **纹理旋转中心**: 默认 (0.5, 0.5) 在 Shader 中，但 Lua 端首次设置时默认 (0, 0)
4. **colorOverwritten**: 设为 false 时，颜色会与 dxDrawImage 等函数的 color 参数混合，可用于色调调整
5. **ps_2_a**: Shader 需要 Shader Model 2.0a (a 表示 alpha 测试支持)

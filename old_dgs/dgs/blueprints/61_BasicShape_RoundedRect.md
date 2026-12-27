# 61 - BasicShape RoundedRect 插件蓝图

## 基本信息

- **插件名称**: BasicShape Rounded Rectangle (圆角矩形)
- **插件类型**: `dgs-dxroundrectangle`
- **源文件**: `plugin/BasicShape/roundedRectangle.lua`
- **Shader 文件**: `plugin/BasicShape/roundedRectangle.fx`
- **分类**: 绘图 / 基础图形

---

## 功能概述

RoundedRect 插件通过 DX Shader 渲染可配置的圆角矩形。支持四个角独立设置圆角半径（绝对值或相对值）、填充颜色和边框颜色独立控制、边框厚度调整、纹理叠加以及颜色覆盖模式。常用于按钮背景、面板、进度条等 UI 元素。

---

## 几何属性

```
         borderThickness.horizontal
         ←→
    ┌───────────────┐
    │╭ radius[1] ╮  │  ↑
    ││           │  │  │ borderThickness.vertical
    ││  中心填充  │  │  │
    ││           │  │  ↓
    │╰ radius[3] ╯  │
    └───────────────┘

    radius 索引:
    [1] = 左上角  [2] = 右上角  [3] = 右下角  [4] = 左下角

    每个 radius[i] = {value, isRelative}
    - value: 半径值
    - isRelative: true=相对值(0-1), false=绝对像素值
```

---

## 创建函数

### dgsCreateRoundRect

**签名 1: 统一圆角** (radius 为 number)

```lua
shader dgsCreateRoundRect(number radius, bool relative, int color, element texture, bool colorOverwritten, bool borderOnly, float borderThicknessHorizontal, float borderThicknessVertical)
```

**签名 2: 分别圆角** (radius 为 table)

```lua
shader dgsCreateRoundRect(table radius, int color, element texture, bool colorOverwritten, bool borderOnly, float borderThicknessHorizontal, float borderThicknessVertical)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| radius | number / table | 是 | - | 圆角半径：数字为四角统一值；表为 `{{v1,rel1},{v2,rel2},{v3,rel3},{v4,rel4}}` |
| relative | bool | 签名1必填 | - | radius 值是否是相对值 (0-1) |
| color | number (tocolor) | 否 | tocolor(255,255,255,255) | 填充颜色 |
| texture | element | 否 | nil | 叠加纹理 |
| colorOverwritten | bool | 否 | true | 颜色覆盖模式 |
| borderOnlyOrColor | bool/number | 否 | nil | 为 number 时作为边框颜色，为 bool 时表示仅渲染边框 |
| borderThicknessHorizontal | number | 否 | 0.2 | 水平边框厚度 |
| borderThicknessVertical | number | 否 | 同水平值 | 垂直边框厚度 |

**返回值**: `dgs-dxroundrectangle` 类型的 Shader 元素。

**borderOnlyOrColor 参数行为**:
| 类型 | 行为 |
|------|------|
| number (color) | 有边框：边框颜色 = borderOnlyOrColor，填充颜色 = color（双色模式） |
| boolean true | 仅边框模式：边框颜色 = 填充颜色 = color，中心透明 |
| boolean false / nil | 实心模式：边框厚度 = 0，无边框 |

---

## Setter / Getter 函数

### 圆角半径

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsRoundRectSetRadius(rectShader, radius, relative)` | radius: number/table, relative: bool | boolean | 设置圆角半径 |
| `dgsRoundRectGetRadius(rectShader)` | - | table | 获取 `{{v1,rel1},{v2,rel2},{v3,rel3},{v4,rel4}}` |

### 颜色

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsRoundRectSetColor(rectShader, color, secondColor)` | color: number, secondColor: number/nil | boolean | 设置颜色 |
| `dgsRoundRectGetColor(rectShader)` | - | number, number | 返回填充颜色和边框颜色 |

**`dgsRoundRectSetColor` 行为**:
- borderOnly=true 时: 边框颜色 = color的RGB + color的alpha设为0，填充透明
- secondColor 不为 nil 时: 填充颜色 = color，边框颜色 = secondColor
- secondColor 为 nil 时: 填充颜色 = 边框颜色 = color

### 颜色覆盖

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsRoundRectSetColorOverwritten(rectShader, colorOverwritten)` | colorOverwritten: bool | boolean | 设置颜色覆盖模式 |
| `dgsRoundRectGetColorOverwritten(rectShader)` | - | bool | 获取颜色覆盖模式 |

### 边框厚度

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsRoundRectSetBorderThickness(rectShader, horizontal, vertical)` | horizontal: number, vertical: number/nil | boolean | 设置边框水平/垂直厚度 |
| `dgsRoundRectGetBorderThickness(rectShader)` | - | number, number | 获取水平/垂直边框厚度 |

### 仅边框模式

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsRoundRectGetBorderOnly(rectShader)` | - | bool | 获取是否仅边框模式 (只读) |

### 纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsRoundRectSetTexture(rectShader, texture)` | texture: element/nil | boolean | 设置叠加纹理 |
| `dgsRoundRectGetTexture(rectShader)` | - | element/nil | 获取当前纹理 |

---

## Shader 参数 (`roundedRectangle.fx`)

| Shader 参数 | 类型 | 默认值 | 说明 |
|-------------|------|--------|------|
| `sourceTexture` | texture | white_1x1 | 叠层纹理 |
| `color` | float4 | (1,1,1,1) | 填充颜色 |
| `borderColor` | float4 | (1,1,1,1) | 边框颜色 |
| `radius` | float4 | (0.2,0.2,0.2,0.2) | 四个角的半径值 {左上, 右上, 右下, 左下} |
| `isRelative` | float4 | (1,1,1,1) | 对应半径是否为相对值 (1=相对, 0=绝对像素) |
| `borderThickness` | float2 | (0.12, 0.12) | 边框水平/垂直厚度 |
| `colorOverwritten` | bool | true | 颜色覆盖开关 |
| `borderSoft` | float | 0.01 | 圆角边缘柔和度 |
| `UV` | float4 | (0,0,1,1) | UV 坐标范围 |
| `textureRotated` | bool | false | 纹理是否旋转 |
| `textureRot` | float | 0 | 纹理旋转角度 |
| `textureRotCenter` | float2 | (0.5, 0.5) | 纹理旋转中心 |
| `radiusMultipler` | float | 0.95 | 半径乘数（微调因子） |

### Shader 算法概要

1. **尺寸自适应**: 使用 `ddx/ddy` 检测屏幕空间导数，根据宽高比 `a = dd.x/dd.y` 对坐标系进行归一化
2. **相对/绝对转换**: isRelative=1 时 radius 作半值处理(`radius/2`)，isRelative=0 时乘以像素导数
3. **圆角判定**: 将空间分为 4 个角和 4 个边带共 9 个区域，每个角判定像素到角点的距离
4. **边框计算**: 当 borderThickness > 0 时，在原始判定基础上缩小半径并再次计算，两次结果的差异形成边框区域
5. **边缘柔化**: 使用 `borderSoft * 100` 作为柔化因子，在圆角边缘产生平滑过渡
6. **纹理**: textureRotated 为 true 时交换 UV 的 x/y

### Technique

```
technique rndRectTech {
    pass P0 {
        SeparateAlphaBlendEnable = true;
        SrcBlendAlpha = One;
        DestBlendAlpha = InvSrcAlpha;
        PixelShader = compile ps_2_a rndRect();
    }
}
```

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxroundrectangle"` | 插件类型 |
| `radius` | table | 每个角 `{value, isRelative}` | 四角圆角半径 |
| `color` | number | 0xFFFFFFFF | 填充颜色 |
| `borderColor` | number | 0xFFFFFFFF | 边框颜色 |
| `borderThickness` | table | `{h, v}` | 边框厚度 |
| `borderOnly` | bool | false | 仅边框模式 |
| `colorOverwritten` | bool | true | 颜色覆盖模式 |
| `sourceTexture` | element/nil | nil | 叠加纹理 |

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | RoundedRect 创建时 |

---

## 依赖

- **Shader 文件**: `plugin/BasicShape/roundedRectangle.fx`
- **内置资源**: `DGSBuiltInTex.white_1x1`
- 无 HTML 依赖

---

## 使用示例

```lua
-- 简单圆角矩形背景
local bg = dgsCreateRoundRect(15, false, tocolor(60, 60, 80, 255))
local img = dgsCreateImage(0, 0, 200, 100, bg, false)

-- 四个角不同圆角
local panel = dgsCreateRoundRect(
    {{10,false}, {30,false}, {10,false}, {10,false}},  -- 左上10, 右上30, 右下10, 左下10
    tocolor(40,40,60,255)
)

-- 仅边框（空心圆角矩形）
local border = dgsCreateRoundRect(10, false, tocolor(255,255,255,255), nil, true, true, 2, 2)

-- 彩色边框的填充矩形
local borderedFrame = dgsCreateRoundRect(8, false, tocolor(30,30,50,255), nil, true, tocolor(100,200,255,255), 3, 3)
-- 填充色=深灰, 边框色=浅蓝

-- 修改圆角半径
dgsRoundRectSetRadius(bg, 20, false)

-- 获取当前圆角配置
local radii = dgsRoundRectGetRadius(bg)
for i, r in ipairs(radii) do
    print(string.format("角 %d: 值=%f, 相对=%s", i, r[1], r[2] and "true" or "false"))
end

-- 修改边框厚度
dgsRoundRectSetBorderThickness(border, 5, 3)  -- 水平5, 垂直3

-- 获取边框厚度
local h, v = dgsRoundRectGetBorderThickness(border)
```

---

## 注意事项

1. **半径极值**: 当半径值过大（超过矩形半宽/半高）时，圆角会变形或出现异常，应保持合理范围
2. **相对/绝对模式**: 相对模式的 radius 值是显示区域的比例，会随矩形大小变化而变化。绝对模式适合固定像素大小的圆角
3. **颜色混合**: borderOnly=true 时，填充颜色的 alpha 通道被强制设为 0（中心透明），边框色使用 color 的 RGB
4. **ps_2_a**: Shader 需要 Shader Model 2.0a 支持，与 Circle 相同
5. **radiusMultipler**: Shader 内部有一个 0.95 的微调因子，确保圆角不会延伸到矩形包络线之外

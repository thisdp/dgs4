# 62 - BasicShape Quadrilateral 插件蓝图

## 基本信息

- **插件名称**: BasicShape Quadrilateral (任意四边形)
- **插件类型**: `dgs-dxquad`
- **源文件**: `plugin/BasicShape/quadrilateral.lua`
- **Shader 文件**: `plugin/BasicShape/quadrilateral.fx`
- **分类**: 绘图 / 基础图形

---

## 功能概述

Quadrilateral 插件通过 DX Shader 渲染一个任意凸/凹四边形。四个顶点可以自由定义位置（相对值或绝对像素值），由 Shader 自动判定像素是否在四边形内部。支持纹理映射、纹理旋转、颜色覆盖以及整体图形旋转。适用于倾斜面板、透视变形、不规则遮罩等场景。

---

## 几何属性

```
    vertices[1] ·──────────· vertices[2]
                ╲        ╱
                 ╲      ╱
                  ╲    ╱
                   ╲  ╱
                    ╲╱
                    ╱╲
                   ╱  ╲
                  ╱    ╲
                 ╱      ╲
    vertices[4] ·──────────· vertices[3]

    每个顶点: {x, y, isRelative}
    - x, y: 坐标值
    - isRelative: true=相对值(0-1), false=绝对像素值
```

顶点顺序: 1(左上) → 2(右上) → 3(右下) → 4(左下)，但实际可以任意位置。

---

## 创建函数

### dgsCreateQuad

```lua
shader dgsCreateQuad(table vertices, int color, element texture)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| vertices | table | 是 | - | 四个顶点: `{{x1,y1,rel1},{x2,y2,rel2},{x3,y3,rel3},{x4,y4,rel4}}` |
| color | number (tocolor) | 否 | tocolor(255,255,255,255) | 填充颜色 |
| texture | element | 否 | nil | 叠加纹理 |

**返回值**: `dgs-dxquad` 类型的 Shader 元素。

**内部流程**:
1. 读取并编译 `plugin/BasicShape/quadrilateral.fx`
2. 设置默认纹理为 `DGSBuiltInTex.white_1x1`
3. 设置 `colorOverwritten = true`
4. 调用 `dgsQuadSetVertices` 设置顶点坐标
5. 调用 `dgsQuadSetTexture` 设置纹理
6. 调用 `dgsQuadSetColor` 设置颜色
7. 调用 `dgsQuadSetRotation` 设置旋转
8. 触发 `onDgsPluginCreate`

---

## Setter / Getter 函数

### 顶点坐标

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsQuadSetVertices(quad, vertices)` | vertices: table | boolean | 设置四个顶点坐标 |
| `dgsQuadGetVertices(quad)` | - | table | 获取当前顶点配置 |

vertices 格式: `{{x1,y1,rel1}, {x2,y2,rel2}, {x3,y3,rel3}, {x4,y4,rel4}}`，可部分更新（省略的顶点保持当前值）。

内部将顶点传入 Shader 为 8 个 float 的一维数组 `{x1, y1, x2, y2, x3, y3, x4, y4}`，isRelative 也传入为 4 个 int 的数组。

### 颜色

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsQuadSetColor(quad, color)` | color: number | boolean | 设置填充颜色 |
| `dgsQuadGetColor(quad)` | - | number | 获取当前颜色 |

### 颜色覆盖

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsQuadSetColorOverwritten(quad, colorOverwritten)` | colorOverwritten: boolean | boolean | 设置颜色覆盖模式 |
| `dgsQuadGetColorOverwritten(quad)` | - | boolean | 获取颜色覆盖模式 |

### 旋转

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsQuadSetRotation(quad, rot)` | rot: number (度数) | boolean | 设置图形整体旋转 |
| `dgsQuadGetRotation(quad)` | - | number | 获取旋转角度 |

### 纹理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsQuadSetTexture(quad, texture)` | texture: element/nil | boolean | 设置叠加纹理。nil 恢复白色 |
| `dgsQuadGetTexture(quad)` | - | element/nil | 获取当前纹理 |

### 纹理旋转

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsQuadSetTextureRotation(quad, rot, rotCenterX, rotCenterY)` | rot: number, cx: number, cy: number | boolean | 设置纹理独立旋转 |
| `dgsQuadGetTextureRotation(quad)` | - | number, number, number | 获取纹理旋转 (rot, cx, cy) |

---

## Shader 参数 (`quadrilateral.fx`)

| Shader 参数 | 类型 | 默认值 | 说明 |
|-------------|------|--------|------|
| `vertices` | float4x2 (8个float) | 全0 | 四个顶点坐标 `{x1,y1,x2,y2,x3,y3,x4,y4}` |
| `isRelative` | float4 | 0 | 各顶点是否为相对坐标模式 |
| `sourceTexture` | texture | white_1x1 | 叠层纹理 |
| `color` | float4 | (1,1,1,1) | 填充颜色 |
| `borderSoft` | float | 0.01 | 边缘柔和度 |
| `UV` | float4 | (0,0,1,1) | UV 坐标范围 |
| `textureRot` | float | 0 | 纹理旋转 |
| `textureRotCenter` | float2 | (0.5,0.5) | 纹理旋转中心 |
| `rotation` | float | 0 | 图形旋转 |
| `colorOverwritten` | bool | true | 颜色覆盖开关 |

### Shader 算法概要

1. **坐标变换**: 应用 UV 范围 → 应用图形旋转 → 应用纹理旋转 → 采样纹理
2. **相对/绝对转换**: isRelative=1 时顶点坐标保持原值，isRelative=0 时顶点乘以 `dd` (屏幕空间导数)
3. **宽高比校正**: 当 `dd.x/dd.y != 1` 时对坐标进行归一化校正
4. **点在四边形内判定**: 使用点到直线的距离函数 `pToLine`，配合叉积 `cross2d` 判断方向
5. **四边判定**: 计算像素到四条边的有符号距离，使用 min/max 组合判定
   ```hlsl
   float4 s = {
       cross2d(d1,-d2) < 0 ? min(x1,x2) : max(x1,x2),
       cross2d(d2,-d3) < 0 ? min(x2,x3) : max(x2,x3),
       cross2d(d3,-d4) < 0 ? min(x3,x4) : max(x3,x4),
       cross2d(d4,-d1) < 0 ? min(x4,x1) : max(x4,x1),
   };
   result.a *= saturate(max(s.x*s.z, s.y*s.w));
   ```
6. **边缘柔化**: 使用 `borderSoft * 100` 搭配 `saturate` 实现柔和边缘

### Technique

```
technique quadTechnique {
    pass p0 {
        SeparateAlphaBlendEnable = true;
        SrcBlendAlpha = One;
        DestBlendAlpha = InvSrcAlpha;
        PixelShader = compile ps_2_a checkPointInQuad();
    }
}
```

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxquad"` | 插件类型 |
| `vertices` | table | 创建时设置 | 四个顶点 `{{x,y,rel}...}` |
| `color` | number | 0xFFFFFFFF | 填充颜色 |
| `colorOverwritten` | boolean | true | 颜色覆盖模式 |
| `rotation` | number | 0 | 图形旋转 |
| `sourceTexture` | element/nil | nil | 纹理源 |
| `textureRot` | number | 0 | 纹理旋转 |
| `textureRotCenter` | table | {0,0} | 纹理旋转中心 |

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | Quad 创建时 |

---

## 依赖

- **Shader 文件**: `plugin/BasicShape/quadrilateral.fx`
- **内置资源**: `DGSBuiltInTex.white_1x1`
- 无 HTML 依赖

---

## 使用示例

```lua
-- 梯形 (相对坐标)
local trapezoidVertices = {
    {0.1, 0, true},   -- 左上略微内收
    {0.9, 0, true},   -- 右上略微内收
    {1, 1, true},     -- 右下到边缘
    {0, 1, true},     -- 左下到边缘
}
local trapezoid = dgsCreateQuad(trapezoidVertices, tocolor(200, 100, 50, 255))
local img = dgsCreateImage(100, 100, 300, 200, trapezoid, false)

-- 菱形
local diamondVertices = {
    {0.5, 0, true},   -- 顶部中心
    {1, 0.5, true},   -- 右侧中心
    {0.5, 1, true},   -- 底部中心
    {0, 0.5, true},   -- 左侧中心
}
local diamond = dgsCreateQuad(diamondVertices, tocolor(100, 200, 255, 255))

-- 带纹理的透视变形
local tex = dxCreateTexture("panel.png")
local perspectiveVertices = {
    {0, 0.1, true},   -- 左上略下移
    {1, 0, true},     -- 右上正常
    {0.9, 0.9, true}, -- 右下略上移左移
    {0.1, 1, true},   -- 左下正常
}
local perspectiveQuad = dgsCreateQuad(perspectiveVertices, tocolor(255,255,255,255), tex)

-- 修改顶点（保留现有顶点，仅修改第 1 个）
dgsQuadSetVertices(trapezoidVertices, {{0.2, 0.05, true}})
-- 顶点 2-4 保持不变

-- 添加纹理旋转
dgsQuadSetTextureRotation(perspectiveQuad, 45, 0.5, 0.5)

-- 旋转整个四边形
dgsQuadSetRotation(diamond, 30)
```

---

## 注意事项

1. **顶点顺序**: 虽然是凸/凹四边形判定，但不推荐自交配置（蝴蝶形），Shaders 的行为在自交情况下可能不可预测
2. **相对/绝对坐标**: 相对坐标 (0-1) 是相对于 DGS 元素的渲染区域，绝对坐标则乘以像素导数
3. **纹理映射**: 纹理坐标是直接使用显示区域的比例坐标进行采样，并非基于顶点进行透视校正的纹理映射。因此纹理不会随四边形的透视变形而自然变形
4. **边缘柔化**: borderSoft 控制边缘的抗锯齿效果，值太大会导致边缘模糊，太小可能导致锯齿
5. **ps_2_a**: 需要 Shader Model 2.0a，与 Circle/RoundedRect 一致
6. **partial update**: `dgsQuadSetVertices` 支持部分更新，未提供的顶点位置会保持原值

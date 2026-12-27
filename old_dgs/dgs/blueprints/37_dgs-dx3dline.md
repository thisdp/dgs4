# dgs-dx3dline -- 3D 世界线条元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dx3dline` |
| 继承链 | `dgsBasic` -> `dgsType3D` -> `dgsTypeWorld3D` |
| 源文件 | `Core/3dline.lua` |
| 功能描述 | 3D 世界空间中的线条绘制元素。支持多条线段组合，每条线段独立设置 3D 端点、宽度和颜色。提供两种渲染模式：平面线段 (`plane`) 和圆柱体线段 (`cylinder`)，后者使用自定义 HLSL 着色器实现立体管状效果 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dx3dline","dgsBasic","dgsType3D","dgsTypeWorld3D")
```

与 `dgs-dx3dinterface` 同属 `dgsTypeWorld3D`，使用 `dgsWorld3DTable` 进行世界渲染排序和 `dgs3DRenderer` 渲染回调。

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `color` | `PArg.Color` | `0xFFFFFFFF` | 默认线条颜色（线段未指定时使用） |
| `dimension` | `PArg.Number` | `-1` | MTA 维度过滤 |
| `fadeDistance` | `PArg.Number` | `maxDistance` | 开始渐隐的距离 |
| `interior` | `PArg.Number` | `-1` | MTA 内部空间过滤 |
| `maxDistance` | `PArg.Number` | `80` | 最大可见距离（基于 element position 计算） |
| `position` | `{PArg.Number, PArg.Number, PArg.Number}` | 构造时传入 | 元素基准世界位置 |
| `rotation` | `{PArg.Number, PArg.Number, PArg.Number}` | `{0,0,0}` | 元素旋转（用于相对坐标变换） |
| `lineWidth` | `PArg.Number` | `1` | 默认线宽（线段未指定时使用） |

---

## 创建函数

### dgsCreate3DLine

```lua
dgs-dx3dline dgsCreate3DLine(
    number x, number y, number z,
    number rx, number ry, number rz,
    number lineWidth,
    number color,
    number maxDistance
)

-- 或使用 table 参数形式:
dgs-dx3dline dgsCreate3DLine({
    x = number, y = number, z = number,
    rx = number, ry = number, rz = number,
    lineWidth = number,
    color = number,
    maxDistance = number
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x, y, z | number | 是 | -- | 元素基准世界位置 |
| rx, ry, rz | number | 否 | 0 | 绕 X/Y/Z 轴旋转角度（用于相对坐标方向变换） |
| lineWidth | number | 否 | 1 | 默认线宽 |
| color | number | 否 | 0xFFFFFFFF | 默认颜色 |
| maxDistance | number | 否 | 80 | 最大可见距离 |

---

## 线段类型管理

### dgs3DLineSetLineType / dgs3DLineGetLineType

```lua
bool dgs3DLineSetLineType(dgs-dx3dline line, string mode)
string dgs3DLineGetLineType(dgs-dx3dline line)
```

| 模式 | 渲染方法 | 说明 |
|------|----------|------|
| `"plane"` | `dxDrawLine3D` | 使用 MTA 内置的 3D 线条函数，扁平线段 |
| `"cylinder"` | 自定义 HLSL 着色器 | 使用着色器渲染管状线条，有真正的 3D 厚度和光照 |

---

## 线段管理函数

### dgs3DLineAddItem

```lua
int dgs3DLineAddItem(
    dgs-dx3dline line,
    number sx, number sy, number sz,   -- 起点 (nil 则继承上一终点或元素原点)
    number ex, number ey, number ez,    -- 终点 (必填)
    number width,                        -- 线宽 (nil 使用默认)
    number color,                        -- 颜色 (nil 使用默认)
    bool isRelative                      -- 是否相对坐标
)
```

向 3D 线条元素添加一条线段，返回线段索引。连续添加且不指定起点时，线段自动首尾相接形成折线。

### dgs3DLineRemoveItem

```lua
bool dgs3DLineRemoveItem(dgs-dx3dline line, int index)
```

删除指定索引的线段。

### dgs3DLineSetItemPosition / dgs3DLineGetItemPosition

```lua
bool dgs3DLineSetItemPosition(
    dgs-dx3dline line, int index,
    number sx, number sy, number sz,  -- 起点 (nil 保持不变)
    number ex, number ey, number ez    -- 终点 (必填)
)
number sx,sy,sz,ex,ey,ez dgs3DLineGetItemPosition(dgs-dx3dline line, int index)
```

设置/获取指定线段的 3D 端点位置。注意 3D 版本不支持每个线段独立的 `isRelative` 标记 — 相对模式通过元素级旋转矩阵实现。

### dgs3DLineSetItemWidth / dgs3DLineGetItemWidth

```lua
bool dgs3DLineSetItemWidth(dgs-dx3dline line, int index, number/nil width)
number dgs3DLineGetItemWidth(dgs-dx3dline line, int index)
```

### dgs3DLineSetItemColor / dgs3DLineGetItemColor

```lua
bool dgs3DLineSetItemColor(dgs-dx3dline line, int index, number/nil color)
number dgs3DLineGetItemColor(dgs-dx3dline line, int index)
```

---

## 旋转管理

### dgs3DLineSetRotation / dgs3DLineGetRotation

```lua
bool dgs3DLineSetRotation(dgs-dx3dline line, number rx, number ry, number rz)
number rx, number ry, number rz dgs3DLineGetRotation(dgs-dx3dline line)
```

设置/获取元素级旋转。此旋转通过 `getRotationMatrix` 生成旋转矩阵 `(m11..m33)`，用于变换相对坐标线段。

---

## 附加到游戏元素

```lua
bool dgs3DLineAttachToElement(line, element, offX, offY, offZ, offRX, offRY, offRZ)
bool/table dgs3DLineIsAttached(line)
bool dgs3DLineDetachFromElement(line)
bool dgs3DLineSetAttachedOffsets(line, offX, offY, offZ, offRX, offRY, offRZ)
bool/numbers dgs3DLineGetAttachedOffsets(line)
```

**与 3DText/3DImage 的区别**: 3DLine 附加时支持额外的旋转偏移 (`offRX, offRY, offRZ`)，使线条跟随附加元素的旋转。

---

## 线段数据结构

```lua
{ startX, startY, startZ, endX, endY, endZ, width, color, isRelative }
```

| 索引 | 字段 | 说明 |
|------|------|------|
| [1]-[3] | startX/Y/Z | 起点世界坐标（可为 nil） |
| [4]-[6] | endX/Y/Z | 终点世界坐标 |
| [7] | width | 线宽 |
| [8] | color | 颜色 |
| [9] | isRelative | 是否相对坐标（相对于元素的 position+rotation） |

**继承规则**: 若 `startX/Y/Z` 为 nil 且非第一条线段，起点继承上一条线段的终点。

**相对坐标变换**（渲染时）:
```lua
-- 应用旋转矩阵 + 世界位置
startX = startX*m11 + startY*m21 + startZ*m31 + wx
startY = startX*m12 + startY*m22 + startZ*m32 + wy
startZ = startX*m13 + startY*m23 + startZ*m33 + wz
```

---

## 圆柱体着色器 (Cylinder Shader)

当 `lineType = "cylinder"` 时使用自定义 HLSL 着色器渲染。

### 着色器核心算法

**顶点着色器** (`VertexShaderFunction`):
1. 输入顶点位置 `VS.Position.xyz = (-0.5 + TexCoord.xy, 0)`
2. 圆柱体映射 `getCylinderPosition`:
   ```hlsl
   outPosition.z = cos(inPosition.y * 2*PI)
   outPosition.y = sin(inPosition.y * 2*PI)
   ```
3. 根据半径缩放径向分量: `resultPos.yz *= radius * 0.00665`
4. 根据线段长度缩放轴向分量: `resultPos.x *= length(endPos - startPos)`
5. 计算朝向旋转 `findRotation3D(startPos, endPos)`:
   ```
   rot = (atan2(dPos.z, length(dPos.xy)), 0, -atan2(dPos.x, dPos.y))
   ```
6. 构建世界矩阵 `createWorldMatrix((end+start)/2, rot)`
7. 输出: `mul(mul(mul(Pos, sWorld), gView), gProjection)`

**着色器配置**:
```lua
dxSetShaderTessellation(cylinderShader3DLine, 1, 16)
```
设置细分等级为 1x16，生成平滑的圆柱体表面。

**渲染状态** (technique `dxDrawImage4D_cylinder_ap`):
- Z 深度测试启用 (`ZEnable = true`)
- Alpha 混合启用
- 背面裁剪 = 3（不裁剪，圆柱体内外可见）
- Alpha 测试阈值为 1

### 绘制函数映射

```lua
local dgs3DLineDraw = {
    plane = dxDrawLine3D,
    cylinder = function(sx,sy,sz,ex,ey,ez,color,width)
        dxSetShaderValue(cylinderShader3DLine,"shapeConfig",sx,sy,sz,ex,ey,ez,width,0,0)
        dxDrawImage(0,0,sW,sH,cylinderShader3DLine,0,0,0,color)
    end,
}
```

**plane 模式**: 直接调用 MTA `dxDrawLine3D`
**cylinder 模式**: 设置着色器 uniform `shapeConfig`（包含起点、终点、半径），然后绘制全屏图像触发着色器渲染

---

## 元素数据 (elementData)

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `position` | {number,number,number} | 构造时传入 | 元素基准世界位置 |
| `rotation` | {number,number,number} | {0,0,0} | 元素旋转 |
| `color` | number | 0xFFFFFFFF | 默认颜色 |
| `maxDistance` | number | 80 | 最大可见距离 |
| `fadeDistance` | number | =maxDistance | 渐隐距离 |
| `dimension` | number | -1 | 维度 |
| `interior` | number | -1 | 内部空间 |
| `lineWidth` | number | 1 | 默认线宽 |
| `lineType` | string | "plane" | 线条类型 ("plane"/"cylinder") |
| `lineData` | table | {} | 线段数据列表 |
| `attachTo` | {element,...}/false | false | 附加目标(含旋转偏移) |

---

## 内部渲染 (3D Renderer)

```lua
dgs3DRenderer["dgs-dx3dline"] = function(source)
```

**注意**: `dgs-dx3dline` **只有 3D 渲染器**（`dgs3DRenderer`），没有 2D 渲染器（`dgsRenderer`），因为它仅在 3D 世界中存在。

**渲染流程**:

### 1. 附加处理
若有附加目标且已流式加载:
- 从元素偏移计算世界坐标
- 获取附加元素旋转，加上旋转偏移
- 更新 `position` 和 `rotation`

若附加目标未流式加载或已销毁: 跳过渲染或清除附加数据。

### 2. 距离过滤
```lua
distance = sqrt((camX-wx)^2 + (camY-wy)^2 + (camZ-wz)^2)
if distance > maxDistance or distance == 0 then return end
```

### 3. 渐隐
```lua
fadeMulti = 1
if maxDistance > fadeDistance and distance >= fadeDistance then
    fadeMulti = 1 - (distance - fadeDistance) / (maxDistance - fadeDistance)
end
```

### 4. 旋转矩阵计算
```lua
m11,m12,m13,m21,m22,m23,m31,m32,m33 = getRotationMatrix(wrx,wry,wrz)
```

### 5. 线段遍历与渲染
对于每条线段:
1. 确定起点（继承或指定）
2. 若为相对坐标，应用旋转矩阵变换: `end = end * rotationMatrix + worldPosition`
3. 应用颜色: `applyColorAlpha(color, fadeMulti)`
4. 调用对应的绘制函数（plane 用 `dxDrawLine3D`，cylinder 用着色器）

---

## 使用示例

```lua
-- 创建 3D 线条（平面模式）
local line3d = dgsCreate3DLine(0, 0, 0, 0, 0, 0, 2, 0xFFFF0000, 200)

-- 切换到圆柱体模式
dgs3DLineSetLineType(line3d, "cylinder")

-- 添加线段（绝对坐标）
dgs3DLineAddItem(line3d, 0, 0, 0, 5, 0, 0, 0.1, 0xFF00FF00)

-- 连接到前一条，形成折线
dgs3DLineAddItem(line3d, nil, nil, nil, 5, 3, 0, 0.05, 0xFF0000FF)

-- 使用相对坐标（受元素 rotation 影响）
dgs3DLineAddItem(line3d, 0, 0, 0, 1, 0, 0, 0.1, nil, true)

-- 旋转整个线条
dgs3DLineSetRotation(line3d, 0, 0, 45)

-- 附加到载具
dgs3DLineAttachToElement(line3d, vehicle, 0, 0, 0, 0, 0, 0)
```

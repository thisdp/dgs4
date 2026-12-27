# dgs-dx3dtext -- 3D 世界文字元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dx3dtext` |
| 继承链 | `dgsBasic` -> `dgsType3D` -> `dgsTypeScreen3D` |
| 源文件 | `Core/3dtext.lua` |
| 功能描述 | 3D 世界空间文字标签。世界坐标通过 `getScreenFromWorldPosition` 投影到 2D 屏幕，再调用 DGS 文字渲染函数绘制。支持视线遮挡检测、距离渐隐、附加到元素、文字阴影和描边效果 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dx3dtext","dgsBasic","dgsType3D","dgsTypeScreen3D")
```

- `dgsType3D`: 3D 空间元素标记
- `dgsTypeScreen3D`: 屏幕空间 3D 元素（世界坐标转屏幕坐标后，以屏幕空间方式渲染，使用 `dgsScreen3DTable` 管理）

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `alignment` | `{PArg.String, PArg.String}` | `{"center","center"}` | 水平/垂直对齐方式 |
| `canBeBlocked` | `PArg.Bool` + 子属性表 | `false` | 是否启用视线遮挡检测，以及各类型遮挡物开关 |
| `color` | `PArg.Color` | `0xFFFFFFFF` | 文字颜色 |
| `colorCoded` | `PArg.Bool` | `false` | 是否解析十六进制颜色代码 (`#RRGGBBAA`) |
| `dimension` | `PArg.Number` | `-1` | MTA 维度过滤 |
| `fadeDistance` | `PArg.Number` | `maxDistance` | 开始渐隐的距离 |
| `fixTextSize` | `PArg.Bool` | `false` | 固定文字屏幕尺寸（不受距离缩放影响） |
| `font` | `PArg.Font + PArg.String` | 样式默认字体 | 字体 |
| `interior` | `PArg.Number` | `-1` | MTA 内部空间过滤 |
| `isBlocked` | `PArg.Bool` (只读) | `false` | 当前帧是否被遮挡 |
| `isOnScreen` | `PArg.Bool` (只读) | `false` | 当前帧是否在屏幕内 |
| `maxDistance` | `PArg.Number` | `80` | 最大可见距离 |
| `position` | `{PArg.Number, PArg.Number, PArg.Number}` | 构造时传入 | 世界坐标位置 |
| `text` | `PArg.Text` | `""` | 显示文字（支持翻译表） |
| `textOffset` | `{PArg.Number, PArg.Number}` | `{0,0}` | 屏幕坐标像素偏移 |
| `textSize` | `{PArg.Number, PArg.Number}` | `{1,1}` | 文字缩放 (scaleX, scaleY) |
| `shadow` | `{PArg.Number, PArg.Number, PArg.Color, PArg.Number+PArg.Bool+PArg.Nil, PArg.Font+PArg.Nil}` / `PArg.Nil` | `nil` | 阴影参数 |

### canBeBlocked 子属性

| 子属性 | 类型 | 说明 |
|--------|------|------|
| `checkBuildings` | bool/nil | 检测建筑物遮挡 |
| `checkVehicles` | bool/nil | 检测载具遮挡 |
| `checkPeds` | bool/nil | 检测行人遮挡 |
| `checkObjects` | bool/nil | 检测物体遮挡 |
| `checkDummies` | bool/nil | 检测虚拟体遮挡 |
| `seeThroughStuff` | bool/nil | 穿透某些材质 |
| `ignoreSomeObjectsForCamera` | bool/nil | 忽略摄像机相关物体 |

设为 `true` 时使用全局默认遮挡配置 `g_canBeBlocked`；设为 `false` 时不检测遮挡。

---

## 创建函数

### dgsCreate3DText

```lua
dgs-dx3dtext dgsCreate3DText(
    number x, number y, number z,
    string/table text,
    number color,
    font/string font,
    number scaleX, number scaleY,
    number maxDistance,
    bool colorCoded
)

-- 或使用 table 参数形式:
dgs-dx3dtext dgsCreate3DText({
    x = number, y = number, z = number,
    text = string, color = number,
    font = font/string,
    scaleX = number, scaleY = number,
    maxDistance = number,
    colorCoded = bool
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x, y, z | number | 是 | -- | 世界坐标 |
| text | string/table | 否 | "" | 显示文字（table 形式用于翻译表） |
| color | number | 否 | 0xFFFFFFFF | 文字颜色 |
| font | font/string | 否 | 样式默认 | 字体 |
| scaleX, scaleY | number | 否 | 1 | 文字尺寸缩放 |
| maxDistance | number | 否 | 80 | 最大可见距离 |
| colorCoded | bool | 否 | false | 是否支持颜色代码 |

**翻译支持**: 若 `text` 为 table，将其存入 `_translation_text` 字段，通过 `dgsAttachToTranslation` 绑定翻译表。

---

## 附加到游戏元素

### dgs3DTextAttachToElement

```lua
bool dgs3DTextAttachToElement(
    dgs-dx3dtext text,
    element element,
    number offX, number offY, number offZ
)
```

将文字附加到游戏元素，每帧自动跟随位置。

### 其他附加函数

```lua
bool/table dgs3DTextIsAttached(text)
bool dgs3DTextDetachFromElement(text)
bool dgs3DTextSetAttachedOffsets(text, offX, offY, offZ)
bool/number... dgs3DTextGetAttachedOffsets(text)
```

---

## 文字描边效果 (Outline)

虽然未显式注册为属性，但通过 `eleData.outline` 支持描边：

```lua
outlineData = { side, sideSize, sideColor, left, right, top, bottom }
```

| 字段 | 说明 |
|------|------|
| `side` | 描边位置: `"in"`（内侧）、`"center"`（中心）、`"out"`（外侧） |
| `sideSize` | 描边宽度（世界单位，会随距离缩放） |
| `sideColor` | 描边颜色 |
| `left/right/top/bottom` | 各方向独立的开关（true/false） |

**描边渲染**:
- 使用 `dxDrawLine` 在文字边缘绘制四条边线
- 描边宽度随距离缩放: `sideSize = outlineData[2] * antiDistance * 25`
- 三种模式：`"in"`（内缩半线宽）、`"center"`（居中）、`"out"`（外扩）

---

## 元素数据 (elementData)

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `alignment` | {string,string} | {"center","center"} | 对齐方式 |
| `position` | {number,number,number} | 构造时传入 | 世界坐标（运行时动态更新） |
| `textSize` | {number,number} | {1,1} | 文字缩放 |
| `textOffset` | {number,number} | {0,0} | 屏幕偏移 |
| `fixTextSize` | bool | false | 固定尺寸 |
| `color` | number | 0xFFFFFFFF | 颜色 |
| `colorCoded` | bool | false | 颜色代码 |
| `maxDistance` | number | 80 | 最大距离 |
| `fadeDistance` | number | =maxDistance | 渐隐距离 |
| `dimension` | number | -1 | 维度 |
| `interior` | number | -1 | 内部空间 |
| `canBeBlocked` | bool/table | false | 遮挡检测配置 |
| `subPixelPositioning` | bool | true | 次像素定位 |
| `isBlocked` | bool | false | 每帧更新：是否被遮挡 |
| `isOnScreen` | bool | false | 每帧更新：是否在屏幕上 |
| `attachTo` | {element,number,number,number}/false | false | 附加目标 |
| `outline` | table/nil | nil | 描边数据 |
| `shadow` | table/nil | nil | 阴影数据 |

---

## 内部渲染 (Renderer)

```lua
dgsRenderer["dgs-dx3dtext"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
```

**渲染流程**:

### 1. 位置更新
若有附加目标，从元素偏移计算世界坐标并更新 `position`。

### 2. 距离计算
```lua
distance = math.sqrt((camX-wx)^2 + (camY-wy)^2 + (camZ-wz)^2)
```
若 `distance > maxDistance` 或 `distance == 0`，跳过渲染。

### 3. 视线遮挡检测
若 `canBeBlocked` 启用：
- 填充未指定的子属性（从 `g_canBeBlocked` 继承默认值）
- 调用 `isLineOfSightClear(wx, wy, wz, camX, camY, camZ, ...)`
- 更新 `eleData.isBlocked`

### 4. 渐隐计算
```lua
fadeMulti = 1
if maxDistance > fadeDistance and distance >= fadeDistance then
    fadeMulti = 1 - (distance - fadeDistance) / (maxDistance - fadeDistance)
end
```

### 5. 世界坐标转屏幕坐标
```lua
x, y = getScreenFromWorldPosition(wx, wy, wz, 0.5)
eleData.isOnScreen = x and y
```

### 6. 尺寸缩放
- 若 `fixTextSize` 启用：`distance = 50`（固定缩放）
- 否则：`sizeX = textSizeX^2 / distance * 50`, `sizeY = textSizeY^2 / distance * 50`

### 7. 阴影渲染
若 `eleData.shadow` 存在：
- `shadowOffsetX/Y` 也乘以 `antiDistance * 50` 进行距离缩放
- 调用 `dgsDrawText(..., shadowOffsetX, shadowOffsetY, shadowColor, shadowIsOutline, shadowFont)`

### 8. 主文字渲染
```lua
dgsDrawText(text, x, y, x, y, color, sizeX, sizeY, font,
    alignmentX, alignmentY, false, false, false, colorCoded,
    subPixelPositioning, 0,0,0,0,
    shadowOffsetX, shadowOffsetY, shadowColor, shadowIsOutline, shadowFont)
```

### 9. 描边渲染
若 `eleData.outline` 存在：
- 计算描边宽度: `sideSize * antiDistance * 25`
- 根据 `side` 模式（in/center/out）计算四条边的位置
- 使用 `dxDrawLine` 绘制

### 10. 返回
`return rndtgt, true, mx, my` — 第二个返回值为 `true` 表示该渲染器不参与 2D 命中检测（3D 文字不拦截鼠标）。

---

## 特殊行为

### 亚像素定位
`subPixelPositioning` 默认启用，调用 `dgsDrawText` 时传入 true，使文字渲染更精确。

### 距离缩放公式
```
screenSize = (scale^2 / distance) * 50
```
缩放值与 `scale` 的平方成正比，与距离成反比。固定因子 50 用于归一化。

### 翻译支持
通过 `dgsAttachToTranslation` 和 `_translation_text` 字段实现。当翻译表变化时，文字自动切换语言。

---

## 使用示例

```lua
-- 创建 3D 文字
local label = dgsCreate3DText(0, 0, 3, "Hello World!", 0xFFFF0000, "default", 1, 1, 100)

-- 启用遮挡检测
dgsSetProperty(label, "canBeBlocked", true)

-- 固定尺寸
dgsSetProperty(label, "fixTextSize", true)

-- 附加到玩家
dgs3DTextAttachToElement(label, player, 0, 0, 1)

-- 设置阴影
dgsSetProperty(label, "shadow", {2, 2, 0xFF000000, false, nil})
```

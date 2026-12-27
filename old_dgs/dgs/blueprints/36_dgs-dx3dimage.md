# dgs-dx3dimage -- 3D 世界图像元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dx3dimage` |
| 继承链 | `dgsBasic` -> `dgsType3D` -> `dgsTypeScreen3D` |
| 源文件 | `Core/3dimage.lua` |
| 功能描述 | 3D 世界空间中的二维图像。世界坐标通过 `getScreenFromWorldPosition` 投影到屏幕，再以屏幕空间渲染图像。支持旋转、UV 裁剪、距离缩放、视力遮挡检测和附加到游戏元素 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dx3dimage","dgsBasic","dgsType3D","dgsTypeScreen3D")
```

与 `dgs-dx3dtext` 同属 `dgsTypeScreen3D` 类群，核心区别在于它以 `dxDrawImage/dxDrawImageSection` 渲染图像而非文字。

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `canBeBlocked` | `PArg.Bool` + 子属性表 | `false` | 视线遮挡检测配置（同 dgs-dx3dtext） |
| `color` | `PArg.Color` | `0xFFFFFFFF` | 图像着色颜色 |
| `dimension` | `PArg.Number` | `-1` | MTA 维度过滤 |
| `fadeDistance` | `PArg.Number` | `maxDistance` | 开始渐隐的距离 |
| `fixImageSize` | `PArg.Bool` | `false` | 固定图像屏幕尺寸（不受距离缩放影响） |
| `imageSize` | `{PArg.Number, PArg.Number}` | `{1,1}` | 图像原始尺寸 |
| `interior` | `PArg.Number` | `-1` | MTA 内部空间过滤 |
| `maxDistance` | `PArg.Number` | `80` | 最大可见距离 |
| `position` | `{PArg.Number, PArg.Number, PArg.Number}` | 构造时传入 | 世界坐标位置 |
| `rotation` | `PArg.Number` | `0` | 旋转角度（度） |
| `rotationCenter` | `{PArg.Number, PArg.Number}` | `{0,0}` | 旋转中心偏移 |
| `subPixelPositioning` | `PArg.Bool` | `true` | 次像素定位 |
| `UVPos` | `{PArg.Number, PArg.Number}` | `{0,0,true}` | UV 起始位置（默认相对坐标） |
| `UVSize` | `{PArg.Number, PArg.Number}` | `{1,1,true}` | UV 区域尺寸（默认相对坐标） |

### canBeBlocked 子属性

与 `dgs-dx3dtext` 完全相同，支持 7 个子属性：`checkBuildings`, `checkVehicles`, `checkPeds`, `checkObjects`, `checkDummies`, `seeThroughStuff`, `ignoreSomeObjectsForCamera`。

---

## 创建函数

### dgsCreate3DImage

```lua
dgs-dx3dimage dgsCreate3DImage(
    number x, number y, number z,
    texture/string/shader img,
    number color,
    number width, number height,
    number maxDistance
)

-- 或使用 table 参数形式:
dgs-dx3dimage dgsCreate3DImage({
    x = number, y = number, z = number,
    image = texture/string/shader,
    color = number,
    width = number, height = number,
    maxDistance = number
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x, y, z | number | 是 | -- | 世界坐标 |
| img | texture/string/shader | 否 | nil | 图像（字符串路径自动创建纹理） |
| color | number | 否 | 0xFFFFFFFF | 着色颜色 |
| width, height | number | 否 | 1 | 图像原始尺寸 |
| maxDistance | number | 否 | 80 | 最大可见距离 |

**自动纹理创建**: 若 `img` 为字符串，调用 `dgsImageCreateTextureExternal(image3d, sRes, img)` 自动从路径加载纹理。

---

## 图像管理函数

### dgs3DImageGetImage / dgs3DImageSetImage

```lua
texture/shader dgs3DImageGetImage(dgs-dx3dimage image)
texture/shader dgs3DImageSetImage(dgs-dx3dimage image, texture/shader imgTex)
```

获取或设置 3D 图像的纹理源。

### dgs3DImageSetSize / dgs3DImageGetSize

```lua
bool dgs3DImageSetSize(dgs-dx3dimage image, number w, number h)
number w, number h dgs3DImageGetSize(dgs-dx3dimage image)
```

### dgs3DImageGetNativeSize

```lua
number mx, number my dgs3DImageGetNativeSize(dgs-dx3dimage image)
```

返回原始纹理的像素尺寸（通过 `dxGetMaterialSize`）。

---

## UV 坐标管理

### dgs3DImageSetUVPosition / dgs3DImageGetUVPosition

```lua
bool dgs3DImageSetUVPosition(dgs-dx3dimage image, number x, number y, bool relative)
number u, number v dgs3DImageGetUVPosition(dgs-dx3dimage image, bool relative)
```

**坐标模式**:
- `relative = true`（默认）: UV 坐标为比例值（0~1），如 `(0.5, 0.5)` 表示图像中心
- `relative = false`: UV 坐标为绝对像素值

Get 函数根据参数自动转换坐标系。

### dgs3DImageSetUVSize / dgs3DImageGetUVSize

```lua
bool dgs3DImageSetUVSize(dgs-dx3dimage image, number sx, number sy, bool relative)
number su, number sv dgs3DImageGetUVSize(dgs-dx3dimage image, bool relative)
```

设置/获取 UV 裁剪区域尺寸（即图像精灵表的一个子矩形）。

---

## 附加到游戏元素

```lua
bool dgs3DImageAttachToElement(image, element, offX, offY, offZ)
bool/table dgs3DImageIsAttached(image)
bool dgs3DImageDetachFromElement(image)
bool dgs3DImageSetAttachedOffsets(image, offX, offY, offZ)
bool/number... dgs3DImageGetAttachedOffsets(image)
```

与 `dgs-dx3dtext` 完全相同的附加 API。

---

## 元素数据 (elementData)

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `position` | {number,number,number} | 构造时传入 | 世界坐标 |
| `imageSize` | {number,number} | {1,1} | 图像原始尺寸 |
| `fixImageSize` | bool | false | 固定尺寸 |
| `color` | number | 0xFFFFFFFF | 着色颜色 |
| `maxDistance` | number | 80 | 最大距离 |
| `fadeDistance` | number | =maxDistance | 渐隐距离 |
| `dimension` | number | -1 | 维度 |
| `interior` | number | -1 | 内部空间 |
| `canBeBlocked` | bool/table | false | 遮挡检测 |
| `subPixelPositioning` | bool | true | 次像素定位 |
| `UVPos` | {number,number,bool} | {} | UV 位置 + 相对模式标记 |
| `UVSize` | {number,number,bool} | {} | UV 尺寸 + 相对模式标记 |
| `rotation` | number | 0 | 旋转角度 |
| `rotationCenter` | {number,number} | {0,0} | 旋转中心 |
| `isOnScreen` | bool | false | 是否在屏幕上 |
| `isBlocked` | bool | false | 是否被遮挡 |
| `materialInfo` | table | {} | 材质信息缓存 `{texture, width, height}` |
| `attachTo` | {element,...}/false | false | 附加目标 |
| `image` | texture/shader/nil | nil | 图像纹理 |

---

## 内部渲染 (Renderer)

```lua
dgsRenderer["dgs-dx3dimage"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
```

**渲染流程**:

### 1. 位置更新与附加处理
- 若附加目标存在且已流式加载 (`isElementStreamedIn`): 从偏移计算世界坐标
- 若附加目标未流式加载: 跳过渲染
- 若附加目标已销毁: 清除附加数据

### 2. 距离计算与过滤
```lua
distance = sqrt((camX-wx)^2 + (camY-wy)^2 + (camZ-wz)^2)
if distance > maxDistance or distance == 0 then return end
```

### 3. 视线遮挡检测
与 `dgs-dx3dtext` 完全相同：
- 填充默认遮挡配置
- 调用 `isLineOfSightClear`
- 更新 `eleData.isBlocked`

### 4. 渐隐系数
```lua
fadeMulti = 1
if maxDistance > fadeDistance and distance >= fadeDistance then
    fadeMulti = 1 - (distance - fadeDistance) / (maxDistance - fadeDistance)
end
```

### 5. 屏幕投影
```lua
x, y = getScreenFromWorldPosition(wx, wy, wz, 0.5)
eleData.isOnScreen = x and y
x, y = x - x%1, y - y%1  -- 截断为整数像素
```

### 6. 尺寸缩放
```lua
if fixImageSize then distance = 50 end
antiDistance = 1 / distance
w = imageSizeX / distance * 50
h = imageSizeY / distance * 50
x, y = x - w*0.5, y - h*0.5  -- 居中
```

### 7. 材质信息缓存
```lua
if materialInfo[0] ~= image then  -- 图像变化时更新缓存
    materialInfo[0] = image
    materialInfo[1], materialInfo[2] = dxGetMaterialSize(image)
end
```

### 8. UV 坐标计算
从 `eleData.UVPos` 和 `eleData.UVSize` 读取，根据相对模式标记转换为像素坐标。

### 9. 图像绘制
- **有 UV 数据**: `dxDrawImageSection(x,y,w,h, uvPx,uvPy, uvSx,uvSy, image, rot, rotOffX,rotOffY, color, isPostGUI, rndtgt)`
- **无 UV 数据**: `dxDrawImage(x,y,w,h, image, rot, rotOffX,rotOffY, color, isPostGUI, rndtgt)`
- **无图像**: 回退到 `dxDrawRectangle(x,y,w,h, color, isPostGUI)` 绘制纯色矩形

### 10. 阴影支持
若 `shadowoffx, shadowoffy, shadowc` 存在:
- 绘制偏移阴影图像
- 若 `shadowIsOutline` 为 true: 额外绘制四个方向（上下左右）的偏移图像，形成轮廓阴影

### 11. 描边渲染
与 `dgs-dx3dtext` 完全相同的描边逻辑（in/center/out 三种模式，四条边线）。

### 12. 返回
`return rndtgt, true, mx, my, 0, 0` — 不参与 2D 命中检测。

---

## 特殊行为

### 材质信息缓存
`materialInfo` 字段缓存了当前纹理的引用和像素尺寸，避免每帧调用 `dxGetMaterialSize`。仅当 `image` 引用变化时才更新。

### UV 坐标自适应
Get 函数根据参数 `relative` 自动在相对坐标和绝对像素坐标之间转换，透明地处理不同坐标系。

### 添加式混合模式
虽然不是注册属性，但代码中支持 `blendMode` 设置，渲染前会调用 `dxSetBlendMode(eleData.blendMode or "blend")`。

---

## 使用示例

```lua
-- 创建 3D 图像
local img3d = dgsCreate3DImage(0, 0, 5, "image.png", 0xFFFFFFFF, 2, 1, 150)

-- 设置旋转
dgsSetProperty(img3d, "rotation", 45)
dgsSetProperty(img3d, "rotationCenter", {0.5, 0.5})

-- UV 裁剪（精灵表）
dgs3DImageSetUVPosition(img3d, 0.25, 0, true)
dgs3DImageSetUVSize(img3d, 0.25, 1, true)

-- 固定尺寸
dgsSetProperty(img3d, "fixImageSize", true)

-- 附加到物体
dgs3DImageAttachToElement(img3d, object, 0, 0, 1)
```

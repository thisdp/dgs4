# dgs-dximage 蓝图文档

## 1. 元素概述

**类型名称**: `dgs-dximage`
**继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dximage`
**中文描述**: DGS 图像元素。用于渲染材质（texture/shader/svg），支持 UV 裁剪区域、旋转、颜色着色和阴影效果。当图像元素为 texture 或 svg 时，自动获取材质原生尺寸。

---

## 2. 创建函数

### dgsCreateImage

**语法**:
```lua
element dgsCreateImage(number x, number y, number width, number height, material/string image [, bool relative = false, element parent = nil, number color = 0xFFFFFFFF])
```

或使用表参数：
```lua
element dgsCreateImage(table {
    x, y, width/w, height/h, image/img, relative/rlt, parent/p, color
})
```

**参数说明**:

| 参数 | 类型 | 必需 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 是 | - | X 坐标 |
| y | number | 是 | - | Y 坐标 |
| width/w | number | 是 | - | 宽度 |
| height/h | number | 是 | - | 高度 |
| image/img | material/string | 否 | nil | 图片材质或文件路径（字符串会自动通过 dxCreateTexture 加载） |
| relative/rlt | bool | 否 | false | 是否相对坐标 |
| parent/p | element | 否 | nil | 父元素 |
| color | number | 否 | 0xFFFFFFFF | 图片着色（白色=不染色） |

**返回值**: `element` - 新创建的 dgs-dximage 元素

---

## 3. 属性 Getter/Setter 函数

### 3.1 图像相关

#### dgsImageGetImage
```lua
material dgsImageGetImage(element image)
```
获取当前图像的材质。

#### dgsImageSetImage
```lua
bool dgsImageSetImage(element image, material/string img)
```
设置新图像。如果是字符串路径，自动通过 dxCreateTexture 加载。会同时更新 `materialInfo` 中的原生尺寸。

#### dgsImageCreateTextureExternal
```lua
material, bool dgsImageCreateTextureExternal(element image, string res, string img)
```
内部函数，根据资源路径创建外部纹理。返回纹理和是否已存在的标志。

#### dgsImageGetNativeSize
```lua
number, number dgsImageGetNativeSize(element image)
```
获取纹理原生尺寸（宽度，高度）。仅对 texture 和 svg 类型有效。

### 3.2 UV 坐标相关

#### dgsImageSetUVSize / dgsImageGetUVSize
```lua
bool dgsImageSetUVSize(element image, number sizeX, number sizeY, bool relative)
number, number dgsImageGetUVSize(element image, bool relative)
```
设置/获取 UV 裁剪尺寸。relative=true 时值为相对于材质原生尺寸的比例。

#### dgsImageSetUVPosition / dgsImageGetUVPosition
```lua
bool dgsImageSetUVPosition(element image, number x, number y, bool relative)
number, number dgsImageGetUVPosition(element image, bool relative)
```
设置/获取 UV 起始位置。relative=true 时值为比例。

---

## 4. 注册属性 (dgsRegisterProperties)

| 属性名 | 类型签名 | 说明 |
|--------|----------|------|
| image | `PArg.Material + PArg.String + PArg.Nil` | 图像材质或文件路径 |
| color | `PArg.Color` | 图像着色 |
| rotationCenter | `{PArg.Number, PArg.Number, PArg.Bool}` | 旋转中心 {x, y, 是否相对} |
| rotation | `PArg.Number` | 旋转角度（0-360） |
| shadow | `{PArg.Number, PArg.Number, PArg.Color, PArg.Bool/nil}` 或 nil | 图像阴影 {offX, offY, color, 轮廓模式} |
| UVSize | `{PArg.Number, PArg.Number, PArg.Bool}` | UV 裁剪尺寸 {sx, sy, 是否相对} |
| UVPos | `{PArg.Number, PArg.Number, PArg.Bool}` | UV 起始位置 {px, py, 是否相对} |

---

## 5. 事件

Image 本身不注册特定的唯一事件，作为 DGS 元素支持所有通用事件。

---

## 6. 状态机

Image 是静态渲染元素，无复杂状态机。主要的行为变化：
- **材质更换**: 通过 `dgsImageSetImage` 更换纹理时，旧纹理会被销毁
- **materialInfo 缓存**: 内部维护 `materialInfo` 表用于缓存材质引用和原生尺寸，当检测到材质变化时自动更新

---

## 7. 内部渲染逻辑概述

渲染器函数位于 `Core/image.lua` 第 176 行。

### 渲染流程：
1. **颜色处理**: 将 `color` 与 `parentAlpha` 混合
2. **材质验证**: 检查 `materialInfo[0]` 是否与当前 image 一致，不一致则更新材质引用和原生尺寸
3. **Shader 处理**: 当材质为 "shader" 类型时，将 `materialInfo` 尺寸设为目标绘制尺寸
4. **UV 坐标计算**: 根据 `UVPos` 和 `UVSize` 属性计算 UV 裁剪参数
5. **阴影绘制**: 若设置了 shadow，先绘制 4 个方向的阴影图像（offx, offy, -offx, -offy 组合）
6. **主图像绘制**: 根据是否有 UV 裁剪，调用 `dxDrawImageSection`（有裁剪）或 `dxDrawImage`（无裁剪）
7. **无材质回退**: 当 image 不是 element 时，使用 `dxDrawRectangle` 绘制纯色矩形

---

## 8. 样式属性（style.image）

Image 元素样式定义较少，主要依赖创建时的参数。样式表中 image 配置通常包含默认尺寸、颜色等信息。

---

## 9. 附加说明

- **材质生命周期**: 通过字符串路径创建的纹理会附加到图像元素（`dgsAttachToAutoDestroy`），随元素销毁自动清理
- **materialInfo 结构**: `{[0] = 材质引用, [1] = 原生宽度, [2] = 原生高度}`
- **UV 裁剪模式**: 当同时设置了 UVPos 和 UVSize 时，使用 `dxDrawImageSection` 进行九宫格/裁剪渲染；否则使用 `dxDrawImage` 完整渲染
- **阴影轮廓模式**: `shadowIsOutline` 为 true 时，会在四个方向（正负 X、正负 Y 组合）各绘制一次阴影，实现轮廓效果

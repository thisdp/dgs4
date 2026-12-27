# dgs-dx3dinterface -- 3D 世界交互界面元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dx3dinterface` |
| 继承链 | `dgsBasic` -> `dgsType3D` -> `dgsTypeWorld3D` |
| 源文件 | `Core/3dinterface.lua` |
| 功能描述 | 3D 世界空间中的交互式 GUI 面板。将 DGS 子元素渲染到离屏 RenderTarget，再将纹理投影到 3D 世界中，支持面朝摄像机、翻滚旋转、距离渐隐、附加到游戏元素和精确的射线-平面交集鼠标命中检测 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dx3dinterface","dgsBasic","dgsType3D","dgsTypeWorld3D")
```

- `dgsType3D`: 3D 空间元素标记
- `dgsTypeWorld3D`: 世界空间 3D 元素（使用 `dgsWorld3DTable` 进行世界渲染排序）

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `blendMode` | `PArg.String` | `"blend"` | 混合模式 (blend/add/modulate_add/overwrite) |
| `color` | `PArg.Color` | `0xFFFFFFFF` | 整体着色颜色 |
| `dimension` | `PArg.Number` | `-1` | MTA 维度过滤 (-1 = 所有维度) |
| `faceTo` | `{PArg.Number, PArg.Number, PArg.Number}` | `{nil,nil,nil}` | 面板朝向向量（nil 为自动面朝摄像机） |
| `faceRelativeTo` | `PArg.String` | `"self"` | 面朝参考系："self"（自身位置）或 "world"（世界原点） |
| `fadeDistance` | `PArg.Number` | `distance-20` | 开始渐隐的距离 |
| `interior` | `PArg.Number` | `-1` | MTA 内部空间过滤 (-1 = 所有) |
| `maxDistance` | `PArg.Number` | `200` | 最大可见距离 |
| `position` | `{PArg.Number, PArg.Number, PArg.Number}` | 构造时传入 | 世界坐标位置 |
| `resolution` | `{PArg.Number, PArg.Number}` | 构造时传入 | RenderTarget 内部分辨率 |
| `roll` | `PArg.Number` | `0` | 面板翻滚角度（弧度） |
| `size` | `{PArg.Number, PArg.Number}` | 构造时传入 | 面板的世界尺寸（宽/高） |

---

## 创建函数

### dgsCreate3DInterface

```lua
dgs-dx3dinterface dgsCreate3DInterface(
    number x, number y, number z,
    number w, number h,
    number resX, number resY,
    number color,
    number faceX, number faceY, number faceZ,
    number distance,       -- maxDistance
    number roll            -- 翻滚角度（弧度）
)

-- 或使用 table 参数形式:
dgs-dx3dinterface dgsCreate3DInterface({
    x = number, y = number, z = number,
    width = number, height = number,
    resolutionX = number, resolutionY = number,
    color = number,
    faceX = number, faceY = number, faceZ = number,
    distance = number,
    roll = number
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x, y, z | number | 是 | -- | 世界坐标位置 |
| w, h | number | 是 | -- | 面板世界尺寸 |
| resX, resY | number | 是 | -- | 内部渲染分辨率（控制清晰度） |
| color | number | 否 | 0xFFFFFFFF | 着色颜色 |
| faceX, faceY, faceZ | number | 否 | nil | 朝向向量（nil 为自动面向摄像机） |
| distance | number | 否 | 200 | 最大可见距离 |
| roll | number | 否 | 0 | 翻滚角度（弧度） |

**创建时行为**:
- 创建着色器 `RendererShader3DInterface`（颜色滤镜去除 shader）
- 将元素插入 `dgsWorld3DTable`
- 创建离屏 RenderTarget，纹理边缘模式设为 `"mirror"`
- 将 RT 绑定到着色器的 `sourceTexture` 采样器

---

## 属性管理函数

### FaceTo 朝向

```lua
-- 设置朝向
bool dgs3DInterfaceSetFaceTo(
    dgs-dx3dinterface interface,
    number/nil fx, number/nil fy, number/nil fz,
    string/nil relativeTo  -- "self" 或 "world"
)

-- 获取朝向
number fx, number fy, number fz, string faceRelativeTo
    dgs3DInterfaceGetFaceTo(dgs-dx3dinterface interface)
```

**朝向模式**:
- `relativeTo = "self"`（默认）: `faceTo` 向量表示面板法线方向，从元素自身位置出发
- `relativeTo = "world"`: `faceTo` 向量表示世界空间中的目标点，面板面朝该方向
- 三者均为 nil: 自动面向摄像机（每帧计算摄像机方向）

### 尺寸与分辨率

```lua
bool dgs3DInterfaceSetSize(interface, number w, number h)
number w, number h dgs3DInterfaceGetSize(interface)

bool dgs3DInterfaceSetResolution(interface, number resw, number resh)
number resw, number resh dgs3DInterfaceGetResolution(interface)
```

修改分辨率会触发 `dgs3DInterfaceRecreateRenderTarget` 重建 RT。

### 其他属性

```lua
bool dgs3DInterfaceSetRoll(interface, number roll)    -- 设置翻滚角
number dgs3DInterfaceGetRoll(interface)

bool dgs3DInterfaceSetBlendMode(interface, string blend) -- blend/add/modulate_add/overwrite
string dgs3DInterfaceGetBlendMode(interface)

bool dgs3DInterfaceSetDoublesided(interface, bool isDoublesided)
bool dgs3DInterfaceGetDoublesided(interface)
```

双面渲染通过设置着色器 uniform `doublesided` 实现。

---

## 附加到游戏元素

### dgs3DInterfaceAttachToElement

```lua
bool dgs3DInterfaceAttachToElement(
    dgs-dx3dinterface interface,
    element element,
    number offX, number offY, number offZ,        -- 位置偏移
    number offFaceX, number offFaceY, number offFaceZ  -- 前向向量偏移
)
```

将面板附加到游戏物体（载具、玩家、物体等）。每帧自动跟随元素位置和朝向。

### 其他附加函数

```lua
bool/table dgs3DInterfaceIsAttached(interface)
bool dgs3DInterfaceDetachFromElement(interface)
bool dgs3DInterfaceSetAttachedOffsets(interface, offX, offY, offZ, offFaceX, offFaceY, offFaceZ)
bool/number... dgs3DInterfaceGetAttachedOffsets(interface)
```

---

## 射线-平面交集计算

### dgsCalculate3DInterfaceMouse (内部核心)

```lua
bool isHit, number hitU, number hitV, number hitX, number hitY, number hitZ
    dgsCalculate3DInterfaceMouse(
        number x,y,z,     -- 面板世界位置
        number vx,vy,vz,  -- 面板法线方向
        number w,h,       -- 面板尺寸
        number roll,      -- 翻滚角
        number lnVP1...lnVP6  -- 视线方向向量 + 摄像机位置（可选）
    )
```

**算法**:
1. 计算面板朝向角 `offFaceX`（俯仰）、`offFaceZ`（偏航）
2. 构建面板局部坐标系的三个基向量（前、上、左）
3. 若传入视线参数（lnVP）:
   - 计算射线与面板平面的交点 (`dgsGetIntersection`)
   - 将交点投影到面板局部坐标系
   - 返回归一化 UV 坐标 `[0,1]`
4. 判断交点是否在面板矩形范围内
5. 若 lnVP 未传入，返回 nil

### dgsGetIntersection (内部工具)

```lua
number px, number py, number pz
    dgsGetIntersection(
        lnVP1,lnVP2,lnVP3,lnVP4,lnVP5,lnVP6,  -- 线方程: 方向向量 + 线上一点
        pnVP1,pnVP2,pnVP3,pnVP4,pnVP5,pnVP6   -- 平面方程: 法线向量 + 平面上一点
    )
```

标准线-面交点求解。

### dgs3DInterfaceProcessLineOfSight

```lua
bool isHit, number hitX, number hitY, number hitZ, number hitU, number hitV
    dgs3DInterfaceProcessLineOfSight(
        dgs-dx3dinterface interface,
        number sx, sy, sz,  -- 射线起点
        number ex, ey, ez   -- 射线终点
    )
```

使用指定的射线而非鼠标视线进行命中检测。适用于自定义射线（如武器瞄准线）。

### dgs3DInterfaceCalculateMousePosition (已弃用)

```lua
number hitX, number hitY, number hx, number hy, number hz, bool isHit
    dgs3DInterfaceCalculateMousePosition(dgs-dx3dinterface interface)
```

基于 `MouseData.cursorPos3D` 计算鼠标在面板上的 UV 坐标。标记为 "to delete"。

---

## 3D 绘制工具函数

### dgsDrawMaterialLine3D

```lua
dgsDrawMaterialLine3D(
    number x,y,z,    -- 面板中心位置
    number vx,vy,vz, -- 法线方向
    material,         -- 纹理/着色器
    number w,h,      -- 尺寸
    number color,    -- 颜色
    number roll      -- 翻滚角
)
```

使用 dxDrawMaterialLine3D 绘制 3D 面板（线两端各为面板上下缘中点）。

### dgsDrawMaterialLine3DPrimitive

```lua
dgsDrawMaterialLine3DPrimitive(x,y,z,vx,vy,vz,material,w,h,color,roll)
```

使用 dxDrawMaterialPrimitive3D("trianglestrip") 绘制 3D 面板（四个顶点构成的三角带）。

---

## 着色器详情 (RendererShader3DInterface)

```hlsl
float3 colorFilter = float3(1,1,1);
texture sourceTexture;

sampler2D SamplerTex = sampler_state{
    Texture = sourceTexture;
    MipFilter = Linear;
    MinFilter = Linear;
    MagFilter = Linear;
    AddressU = Mirror;
    AddressV = Mirror;
};

float4 colorFilterRemover(float4 color:COLOR0, float2 UV:TEXCOORD0) : COLOR0{
    color *= tex2D(SamplerTex, UV);
    color.rgb /= colorFilter;
    return color;
}
```

**功能**: 去除 DGS 纹理中的颜色滤镜。DGS 内部使用颜色编码储存额外信息，此着色器还原真实颜色。

---

## 内部渲染 (2D Renderer)

```lua
dgsRenderer["dgs-dx3dinterface"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI)
```

**功能**: 处理 3D 界面的 2D 渲染端（即 RenderTarget 内的子元素渲染）和鼠标命中检测。

**流程**:
1. 重建 RT（若 `retrieveRT` 标记存在）
2. 鼠标命中检测:
   - 若 `cameraDistance <= maxDistance` 且 `cursorPos3D` 可用
   - 构建摄像机视线方程（方向向量 + 摄像机位置）
   - 调用 `dgsCalculate3DInterfaceMouse` 计算交点
   - 将交点 UV 映射为 RT 分辨率坐标
3. 设置命中数据 `eleData.hit[1..6]` 和 `MouseData.hitData3D`
4. 选择最近的 3D 界面（距离比较）或锁定特定界面
5. 设置 RT 并准备子元素渲染上下文

## 内部渲染 (3D Renderer)

```lua
dgs3DRenderer["dgs-dx3dinterface"] = function(source)
```

**功能**: 在 3D 世界中实际绘制面板。

**流程**:
1. 检查可见性和维度过滤
2. 处理附加到元素 — 更新位置和朝向
3. 计算与摄像机的距离
4. 距离裁剪和渐隐:
   - `distance > maxDistance`: 不渲染
   - `distance > fadeDistance`: 计算渐隐系数 `1 - (d - fadeDist) / (maxDist - fadeDist)`
5. 面朝计算: 若未指定朝向向量，自动面向摄像机
6. 绘制:
   - 若 `enableColorFilter`: 直接使用`mainRT`（无着色器）
   - 否则: 使用`renderer`着色器（colorFilter 去除），调用 `dgsDrawMaterialLine3D`
7. 应用 `color * alpha * fadeAlpha`

---

## 可见性管理

```lua
dgsOnVisibilityChange["dgs-dx3dinterface"] = function(dgsElement,selfVisibility,inheritVisibility)
    if not selfVisibility or not inheritVisibility then
        dgs3DInterfaceRecreateRenderTarget(dgsElement,true)
    end
end
```

与 EffectView 相同的行为：不可见时延迟销毁 RT，可见时重建。

---

## 使用示例

```lua
-- 创建 3D 交互面板
local panel = dgsCreate3DInterface(0, 0, 3, 2, 1, 512, 256)

-- 添加 2D 子元素（渲染到 3D 面板上）
local btn = dgsCreateButton(0.1, 0.1, 0.8, 0.3, "Click Me", true, panel)

-- 面朝特定方向
dgs3DInterfaceSetFaceTo(panel, 0, 1, 0) -- 面朝正北

-- 附加到车辆
dgs3DInterfaceAttachToElement(panel, vehicle, 0, 0, 2, 0, 1, 0)

-- 自定义射线检测
local hit, hx, hy, hz, u, v = dgs3DInterfaceProcessLineOfSight(panel, sx, sy, sz, ex, ey, ez)
```

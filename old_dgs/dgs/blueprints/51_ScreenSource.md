# DGS ScreenSource 插件蓝图

## 基本信息

- **插件名称**: ScreenSource (屏幕截图/屏幕区域)
- **插件类型**: `dgs-dxscreensource`
- **文件位置**: `plugin/screenSource.lua`
- **分类**: 渲染
- **依赖**: MTA `dxCreateScreenSource`, `dxDrawImageSection`

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                 dgsCreateScreenSource(uPos, vPos, uSize, vSize)  │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │              全局共享 ScreenSource                        │    │
│  │  GlobalScreenSource = dxCreateScreenSource(               │    │
│  │      sW * GlobalScreenSourceWidthFactor,                  │    │
│  │      sH * GlobalScreenSourceHeightFactor                  │    │
│  │  )                                                        │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │           整个屏幕的截图纹理 (单例)                  │  │    │
│  │  │     GlobalScreenSourceWidthFactor  = 1 (默认)       │  │    │
│  │  │     GlobalScreenSourceHeightFactor = 1 (默认)       │  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │            ScreenSource 元素 (dgs-dxscreensource)         │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │  uvPos  = {uPos, vPos, relative}  -- UV 起始位置   │  │    │
│  │  │  uvSize = {uSize, vSize, relative} -- UV 尺寸      │  │    │
│  │  │  screenSourceTexture = GlobalScreenSource          │  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │          Custom Texture Renderer                          │    │
│  │  dgsCustomTexture["dgs-dxscreensource"]                   │    │
│  │                                                          │    │
│  │  如果有 uvPos/uvSize:                                    │    │
│  │    dxDrawImageSection(pos, size, uPos, vPos, uSize, vSize, GlobalScreenSource) │
│  │  否则:                                                   │    │
│  │    dxDrawImageSection(pos, size, pos*Factor, pos*Factor, w*Factor, h*Factor, GlobalScreenSource) │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxscreensource")
DGSI_RegisterMaterialType("dgs-dxscreensource", "texture")
```

---

## 全局变量

```lua
GlobalScreenSource = false  -- 全局屏幕截图纹理 (单例)
GlobalScreenSourceWidthFactor  = 1  -- 宽度缩放因子
GlobalScreenSourceHeightFactor = 1  -- 高度缩放因子
```

**设计说明**:
所有 ScreenSource 元素共享同一个 `GlobalScreenSource` 纹理。这是为了避免为每个 ScreenSource 创建独立的 `dxCreateScreenSource`（该操作开销较大）。通过 UV 坐标裁剪来选择屏幕的不同区域。

---

## 导出函数

### 创建函数

#### dgsCreateScreenSource(uPos, vPos, uSize, vSize, relative)

创建一个屏幕源元素。

| 参数 | 类型 | 说明 |
|------|------|------|
| `uPos` | number/nil | UV 起始 X 坐标 (可选) |
| `vPos` | number/nil | UV 起始 Y 坐标 (可选) |
| `uSize` | number/nil | UV 宽度 (可选) |
| `vSize` | number/nil | UV 高度 (可选) |
| `relative` | bool | 坐标是否为相对值 (0-1) |

**返回值**: `element` (类型 `dgs-dxscreensource`)

**行为**:
1. 创建虚拟元素 (`createElement("dgs-dxscreensource")`)
2. 设置 `asPlugin = "dgs-dxscreensource"`
3. 根据参数设置 UV 坐标和尺寸：
   - 如果未提供 UV 参数 → `uvPos = {nil, nil, false}`, `uvSize = {nil, nil, false}` (模式下由实际渲染位置决定)
   - 如果提供 → 存储为 `{value, value, relative_boolean}`
4. 懒初始化 `GlobalScreenSource` (如果尚不存在):
   ```lua
   GlobalScreenSource = dxCreateScreenSource(
       sW * GlobalScreenSourceWidthFactor,
       sH * GlobalScreenSourceHeightFactor
   )
   ```
5. 将 `screenSourceTexture` 指向全局纹理

**触发事件**: `onDgsPluginCreate`

**注意**: ScreenSource 元素是虚拟元素，不直接渲染。需要将其作为材质挂载到 `dgs-dximage` 来显示屏幕截图。

---

### UV 坐标操作

#### dgsScreenSourceSetUVPosition(ss, uPos, vPos, relative)

设置 ScreenSource 的 UV 起始位置。

| 参数 | 类型 | 说明 |
|------|------|------|
| `ss` | element | ScreenSource 元素 |
| `uPos` | number | UV 起始 X |
| `vPos` | number | UV 起始 Y |
| `relative` | bool | 是否相对坐标 (可选, 默认 false) |

---

#### dgsScreenSourceGetUVPosition(ss, relative)

获取 UV 起始位置，支持坐标系统转换。

| 参数 | 类型 | 说明 |
|------|------|------|
| `ss` | element | ScreenSource 元素 |
| `relative` | bool | 返回值是否使用相对坐标 (可选, 默认 false) |

**返回值**: `uPos, vPos` (或 `false, false` 如果未设置)

**坐标转换逻辑**:

| 存储方式 | 请求方式 | 转换 |
|----------|----------|------|
| absolute | absolute | 直接返回 |
| relative | relative | 直接返回 |
| absolute | relative | `value / (sW * widthFactor)` |
| relative | absolute | `value * sW * widthFactor` |

---

#### dgsScreenSourceSetUVSize(ss, uSize, vSize, relative)

设置 ScreenSource 的 UV 区域尺寸。

**注意**: 代码中的类型检查有 Bug -- 检查的是 `"dgs-dxblurbox"` 而非 `"dgs-dxscreensource"`，这是复制粘贴错误。

---

#### dgsScreenSourceGetUVSize(ss, relative)

获取 UV 区域尺寸，支持坐标系统转换。

**返回值**: `uSize, vSize` (或 `false, false` 如果未设置)

---

### Custom Texture Renderer

```lua
dgsCustomTexture["dgs-dxscreensource"] = function(posX, posY, width, height, u, v, usize, vsize, image, rotation, rotationX, rotationY, color, postGUI)
```

**渲染逻辑**:

**情况 1 -- 有明确 UV 设置** (uvPos 和 uvSize 均不为 nil):
```lua
local uPos = uvPos[3] and uvPos[1] * Factor or uvPos[1]  -- relative换算
local vPos = uvPos[3] and uvPos[2] * Factor or uvPos[2]
local uSize = uvSize[3] and uvSize[1] * Factor or uvSize[1]
local vSize = uvSize[3] and uvSize[2] * Factor or uvSize[2]
__dxDrawImageSection(posX, posY, width, height, uPos, vPos, uSize, vSize, GlobalScreenSource, ...)
```

**情况 2 -- 无 UV 设置** (uvPos/uvSize 为 nil):
```lua
-- 使用渲染时的位置和尺寸自动计算 UV
__dxDrawImageSection(posX, posY, width, height,
    posX  * widthFactor,  posY  * heightFactor,
    width * widthFactor,  height * heightFactor,
    GlobalScreenSource, ...)
```

这种情况下，屏幕源会自动截取 Image 元素所在位置的屏幕内容。这是实现实时屏幕截图/区域放大镜效果的关键。

---

## 内部数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxscreensource"` | 插件标识 |
| `uvPos` | table | `{uPos, vPos, relative}` 或 `{nil, nil, false}` | UV 起始位置 |
| `uvSize` | table | `{uSize, vSize, relative}` 或 `{nil, nil, false}` | UV 区域尺寸 |
| `screenSourceTexture` | element | `GlobalScreenSource` | 共享的全局屏幕截图纹理引用 |

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | ScreenSource 创建时 |

---

## 使用示例

```lua
-- 方式 1: 固定 UV 区域截图
-- 截取屏幕左上角 200x200 区域
local ss1 = dgsCreateScreenSource(0, 0, 200, 200, false)
local img1 = dgsCreateImage(100, 100, 200, 200, ss1, false)

-- 方式 2: 相对 UV 区域截图
-- 截取屏幕中心 50% 区域
local ss2 = dgsCreateScreenSource(0.25, 0.25, 0.5, 0.5, true)
local img2 = dgsCreateImage(350, 100, 400, 300, ss2, false)

-- 方式 3: 自动区域截图 (无 UV 参数)
-- 根据 Image 元素的位置自动截取对应屏幕区域
local ss3 = dgsCreateScreenSource()  -- 无参数
local img3 = dgsCreateImage(100, 100, 300, 300, ss3, false)
-- img3 将显示屏幕 100,100 到 400,400 区域的内容

-- 方式 4: 屏幕放大镜效果
-- 截取较小区域，渲染到较大 Image
local ssMag = dgsCreateScreenSource()  -- 自动模式
local magImg = dgsCreateImage(500, 400, 256, 256, ssMag, false)
-- 显示鼠标附近区域

-- 动态调整 UV 位置 (跟踪鼠标)
addEventHandler("onClientRender", root, function()
    local cx, cy = getCursorPosition()
    dgsScreenSourceSetUVPosition(ssMag, cx - 128, cy - 128, false)
end)

-- 查询 UV 设置
local u, v = dgsScreenSourceGetUVPosition(ss1, false)
local uw, uh = dgsScreenSourceGetUVSize(ss1, false)

-- 修改全局缩放因子 (降低 ScreenSource 纹理分辨率以节省性能)
GlobalScreenSourceWidthFactor = 0.5
GlobalScreenSourceHeightFactor = 0.5
-- 注意: 修改后需要重新创建 ScreenSource 元素才能生效
-- (GlobalScreenSource 在首次创建 ScreenSource 元素时懒初始化)

-- 屏幕区域监控 (固定区域截图)
local ssMonitor = dgsCreateScreenSource(100, 200, 400, 300, false)
local monitorImg = dgsCreateImage(10, 10, 400, 300, ssMonitor, false)
```

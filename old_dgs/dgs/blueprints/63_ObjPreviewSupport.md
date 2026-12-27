# 63 - ObjectPreviewSupport 插件蓝图

## 基本信息

- **插件名称**: ObjectPreviewSupport (3D 物体预览支持)
- **插件类型**: `dgs-dxobjectpreviewhandle`
- **源文件**: `plugin/objPrevSupport.lua`
- **分类**: 3D / 外部资源集成
- **依赖资源**: [Object Preview](https://community.multitheftauto.com/index.php?p=resources&s=details&id=11836) (第三方 MTA 资源)

---

## 功能概述

ObjectPreviewSupport 是 DGS 与第三方 MTA 资源 `Object Preview` 之间的桥接插件。它允许开发者在 DGS 的 Image 元素中显示 3D 物体（如车辆、角色模型、建筑等）的实时预览。ObjectPreviewSupport 负责管理 Object Preview 资源的生命周期、创建/销毁预览句柄、将预览的 RenderTarget 绑定到 DGS Image 并同步投影参数。

---

## 全局状态管理

| 变量 | 类型 | 说明 |
|------|------|------|
| `objPrevResourceName` | string | Object Preview 资源名称（初始为空） |
| `objPrevResStatus` | table | `{name="", res=false, valid=false}` 资源状态跟踪 |
| `objPrevHandles` | table | `{[elementID] = element}` 所有活跃的预览句柄索引 |

---

## Object Preview 资源生命周期

### 资源启动检测 (`onObjPrevStart`)

监听 `onClientResourceStart` 事件，当指定的 Object Preview 资源启动时自动更新状态：

```lua
function onObjPrevStart(res)
    if getResourceName(res) == objPrevResStatus.name then
        objPrevResStatus.res = res
        objPrevResStatus.valid = true
        addEventHandler("onClientResourceStop", root, onObjPrevStop)
    end
end
```

### 资源停止处理 (`onObjPrevStop`)

监听 `onClientResourceStop` 事件，当 Object Preview 资源停止时标记无效：

```lua
function onObjPrevStop()
    objPrevResStatus.valid = false
    objPrevResStatus.res = false
    removeEventHandler("onClientResourceStop", root, onObjPrevStop)
end
```

---

## Setter / Getter 函数

### 资源定位

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsLocateObjectPreviewResource(name)` | name: string | nil | 指定 Object Preview 资源名称并验证其可用性 |

**验证条件**:
1. 资源必须存在 (`getResourceFromName`)
2. 资源必须正在运行 (`getResourceState == "running"`)
3. 失败时抛出错误

### 创建预览句柄

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsCreateObjectPreviewHandle(objEle, rX, rY, rZ)` | objEle: element, rX: number, rY: number, rZ: number | element | 为目标 MTA 物体/车辆/角色创建预览句柄 |

**参数说明**:
| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| objEle | element | 是 | 要预览的 MTA 元素 (Object/Vehicle/Ped 等) |
| rX | number | 是 | 预览的 X 轴旋转 |
| rY | number | 是 | 预览的 Y 轴旋转 |
| rZ | number | 是 | 预览的 Z 轴旋转 |

**内部流程**:
1. 验证 Object Preview 资源已定位
2. 调用 `exports[name]:createObjectPreview(objEle, rX, rY, rZ, 0, 0, 100, 100, false, false, true)`
   - 最后参数 `true` 表示使用自定义渲染（不直接绘制到屏幕）
3. 调用 `OP:setAlpha(objPrevEle, 0)` 隐藏默认渲染
4. 设置 `asPlugin = "dgs-dxobjectpreviewhandle"`
5. 建立双向引用: `objEle.SOVelement = objPrevEle`, `objPrevEle.renderElement = objEle`
6. 索引句柄: `objPrevHandles[elementID] = objPrevEle`
7. 注册互销毁事件处理器

### 查询句柄

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsObjectPreviewGetHandleByID(id)` | id: string (elementID) | element/false | 按元素 ID 查找预览句柄 |

---

## Image 绑定函数

### dgsAttachObjectPreviewToImage

```lua
boolean dgsAttachObjectPreviewToImage(element objPrev, element dgsImage)
```

将 Object Preview 的渲染目标绑定到一个 DGS Image 元素。

**内部流程**:
1. 验证 objPrev 类型为 `dgs-dxobjectpreviewhandle`，dgsImage 类型为 `dgs-dximage`
2. 设置 `dgsImage.SOVelement = objPrev`
3. 调用 `OP:setAlpha(objPrev, 254)`（几乎不透明，但 < 255 表示由 DGS 控制渲染）

4. 设置 Image 的 `functionRunBefore = true` 和注入渲染代码:
   ```lua
   dgsSetProperty(dgsImage, "functions", [[
       if objPrevResStatus.valid then
           local objPrevEle = dgsElementData[self].SOVelement
           if dgsElementData[objPrevEle] then
               dgsImageSetUVPosition(self, x, y, false)
               dgsImageSetUVSize(self, w, h, false)
               exports[name]:setProjection(objPrevEle, x, y, w, h)
           end
       elseif dgsElementData[self].image then
           dgsImageSetImage(self, nil)
       end
   ]])
   ```
5. 设置 Image 的纹理为 `OP:getRenderTarget()` → Image 显示的是 Object Preview 渲染的内容
6. 注册 `onDgsDestroy` 自动解绑

### dgsRemoveObjectPreviewFromImage

```lua
boolean dgsRemoveObjectPreviewFromImage(element dgsImage)
```

从 DGS Image 上移除 Object Preview 预览。

**内部流程**:
1. 查找关联的 Object Preview 句柄
2. 调用 `OP:setAlpha(0)` 隐藏
3. 重置 Image 的 `functionRunBefore` 和 `functions`
4. 清除 Image 纹理和 UV 设置
5. 清除 `SOVelement` 引用

---

## 销毁系统

### destroyObjectPreviewWhenTargetElementDestroy

当源 MTA 元素（被预览的物体）被销毁时：
1. 调用 `OP:destroyObjectPreview(objPrevEle)` 销毁 Object Preview 中的渲染
2. 从 `objPrevHandles` 中移除
3. 清除 `dgsElementData`

### destroyObjectPreviewWhenOPElementDestroy

当 Object Preview 句柄元素被销毁时：
1. 验证 Object Preview 资源仍在运行
2. 调用 `OP:destroyObjectPreview(source)` 清理
3. 从 `objPrevHandles` 中移除
4. 清除双向引用的事件处理器和数据

---

## 配置函数

### dgsConfigureObjectPreview

```lua
string dgsConfigureObjectPreview()
```

生成一段 Lua 代码字符串，用于注入到 Object Preview 资源的 `objectPreview.drawRenderTarget` 方法中。

**目的**: 劫持 Object Preview 的渲染函数，使其在 DGS 管理的预览句柄存在时不自行绘制到屏幕，而是交由 DGS 的 Image 渲染管线处理。

生成的代码:
```lua
objectPreview._drawRenderTarget = objectPreview.drawRenderTarget
function objectPreview.drawRenderTarget(self)
    local dgsRes = getResourceFromName("当前DGS资源名")
    if dgsRes and getResourceState(dgsRes) == "running" then
        local objPrevEle = exports[dgsRes]:dgsObjectPreviewGetHandleByID(self.renID)
        if objPrevEle then
            return false  -- 阻止 Object Preview 自行绘制
        end
    end
    -- 正常绘制
end
```

---

## 数据流架构

```
┌─────────────┐     ┌──────────────────────┐     ┌──────────────┐
│ MTA Element  │     │ Object Preview 资源   │     │ DGS Image    │
│ (车辆/建筑等) │────→│ (createObjectPreview) │────→│ (渲染纹理)    │
└─────────────┘     └──────────────────────┘     └──────────────┘
       ↓                        ↓                        ↓
  objEle             objPrevEle (handle)          dgsImage
       │                        │                        │
       └──────── 双向引用 ──────┘                        │
                                                        │
                    ┌───────────────────────────────────┘
                    │  setImage(RenderTarget)
                    │  setProjection(x, y, w, h)
                    │  每帧渲染时同步
```

---

## 注册的属性 (dgsElementData)

### Object Preview Handle 的属性

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxobjectpreviewhandle"` |
| `renderElement` | element | 指向源 MTA 物体元素 |

### 源 MTA 元素上的属性

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `SOVelement` | element | 指向 Object Preview 句柄 |

### DGS Image 上的属性

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `SOVelement` | element | 指向 Object Preview 句柄 |
| `functionRunBefore` | boolean | 设为 true 启用前置渲染 |
| `functions` | string | 自定义渲染代码字符串 |

---

## 事件

| 事件 | 触发时机 | 说明 |
|------|----------|------|
| `onDgsPluginCreate` | ObjectPreview Handle 创建时 | 通知 DGS 系统 |
| `onClientResourceStart` | 任何资源启动时 | 检测 Object Preview 资源启动 (内部) |
| `onClientResourceStop` | Object Preview 资源停止时 | 标记资源无效 (内部) |
| `onClientElementDestroy` | 源物体销毁时 | 级联销毁预览 (内部) |
| `onClientElementDestroy` | 预览句柄销毁时 | 清理 Image 关联 (内部) |
| `onDgsDestroy` | DGS Image 销毁时 | 自动解绑预览 |

---

## 依赖

- **外部 MTA 资源**: [Object Preview](https://community.multitheftauto.com/index.php?p=resources&s=details&id=11836) (必须单独安装和运行)
- 无 .fx Shader 依赖
- 无 HTML 依赖

---

## 使用示例

```lua
-- 1. 定位 Object Preview 资源
dgsLocateObjectPreviewResource("objectpreview")  -- 或实际的资源名

-- 2. 创建一个 3D 物体
local vehicle = createVehicle(411, 0, 0, 5)  -- Infernus
setElementAlpha(vehicle, 0)                     -- 隐藏实体车辆

-- 3. 创建预览句柄 (旋转角度: X=0, Y=0, Z=30)
local previewHandle = dgsCreateObjectPreviewHandle(vehicle, 0, 0, 30)

-- 4. 将预览绑定到 DGS Image
local image = dgsCreateImage(100, 100, 400, 300, nil, false)
dgsAttachObjectPreviewToImage(previewHandle, image)
-- 现在 Image 中会显示 3D 车辆的实时预览

-- 5. 移除预览
dgsRemoveObjectPreviewFromImage(image)

-- 6. 销毁句柄
destroyElement(previewHandle)
-- 或直接销毁源物体 (会级联销毁)
destroyElement(vehicle)

-- 7. 在 Object Preview 资源中配置 DGS 集成
-- (通常在 Object Preview 资源启动后执行一次)
local configCode = dgsConfigureObjectPreview()
-- 在 Object Preview 资源端执行 configCode
```

---

## 注意事项

1. **Object Preview 资源必须先运行**: 必须在调用任何其他 ObjectPreviewSupport 函数之前先调用 `dgsLocateObjectPreviewResource` 定位并确保资源运行中
2. **资源名称**: `dgsLocateObjectPreviewResource` 传入的是 MTA 资源名（通常是 `"objectpreview"`），不是文件名
3. **渲染劫持**: `dgsConfigureObjectPreview` 生成的代码需要注入到 Object Preview 资源中执行，以劫持其渲染函数。这通常需要通过 `exports` 或 `call` 在 Object Preview 资源侧执行
4. **alpha 值**: Object Preview 的 alpha 被设为 0（默认隐藏 Object Preview 的自身渲染）或 254（< 255，表示由 DGS 控制渲染）。255 表示 Object Preview 完全自行渲染
5. **投影同步**: 每帧渲染时通过 `setProjection` 将 Image 的位置和尺寸同步到 Object Preview，确保预览与 Image 元素的显示区域匹配
6. **性能**: Object Preview 是一个完整的 3D 渲染管线，在高频更新或多个预览同时运行时会有显著的性能开销
7. **已注册 `dgs-dxobjectpreviewhandle` 插件类型**: 通过 `dgsRegisterPluginType` 注册，可通过 `dgsGetPluginType` 验证

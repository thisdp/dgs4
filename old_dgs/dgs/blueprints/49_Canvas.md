# DGS Canvas 插件蓝图

## 基本信息

- **插件名称**: Canvas (画布/渲染目标)
- **插件类型**: `dgs-dxcanvas`
- **文件位置**: `plugin/canvas.lua`
- **分类**: 绘图/渲染
- **依赖**: MTA `dxCreateRenderTarget`, `dxSetRenderTarget`, `dxDrawImage`, `dxGetBlendMode`, DGS BackEnd Renderer 系统

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│               dgsCreateCanvas(renderSource, w, h)                │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │            dgsCreateRenderTarget(w, h, true)              │    │
│  │                   (主渲染目标纹理)                         │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │              elementData                           │  │    │
│  │  │  blendMode = "blend"                               │  │    │
│  │  │  renderSource = (material/customRenderer)          │  │    │
│  │  │  resolution = {w, h}                               │  │    │
│  │  │  canvasBackEnd = (function/nil)                     │  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │               dgsCanvasRender(canvas)                     │    │
│  │  dxSetRenderTarget(canvas, true)                          │    │
│  │  dxDrawImage(0, 0, w, h, renderSource)                    │    │
│  │  dxSetRenderTarget()                                      │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │          Custom Texture Renderer                          │    │
│  │  dgsCustomTexture["dgs-dxcanvas"] → dgsCanvasRender       │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │          BackEnd Renderer                                 │    │
│  │  dgsBackEndRenderer → 可选的 canvasBackEnd 函数            │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxcanvas")
```

---

## 导出函数

### 创建函数

#### dgsCreateCanvas(renderSource, w, h)

创建一个画布元素 (Render Target 包装)。

| 参数 | 类型 | 说明 |
|------|------|------|
| `renderSource` | material/customrenderer | 渲染源 (材质 或 `dgs-dxcustomrenderer` 元素) |
| `w` | number | 画布宽度 (像素) |
| `h` | number | 画布高度 (像素) |

**返回值**: `element` (render target, 类型标注为 `dgs-dxcanvas`)

**内部行为**:
1. 创建 Render Target: `dgsCreateRenderTarget(w, h, true)`
2. 设置元素类型为 `dgs-dxcanvas`
3. 存储渲染源和分辨率信息
4. `disableCustomTexture = false`

**触发事件**: `onDgsPluginCreate`

---

### 后端渲染函数

#### dgsCanvasSetBackEndFunction(canvas, fncStr)

为画布设置后端渲染回调函数。

| 参数 | 类型 | 说明 |
|------|------|------|
| `canvas` | element | Canvas 元素 |
| `fncStr` | string/function | 后端渲染函数 (字符串形式的 Lua 代码或函数引用) |

**字符串模式**: 传入的字符串会在 `self = ...` 之后拼接，通过 `loadstring` 编译为函数。这允许在函数体中使用 `self` 访问 canvas 元素。

**函数模式**: 直接传入 Lua 函数引用。

**返回值**: 成功返回 true

---

### 渲染函数

#### dgsCanvasRender(canvas)

执行画布的渲染操作。

**流程**:
1. 保存当前 blend mode
2. 设置渲染目标为 canvas
3. 在渲染目标上绘制 renderSource (全尺寸 `dxDrawImage`)
4. 恢复渲染目标
5. (注释掉的) 恢复 blend mode

**注意**: 此函数目前不恢复 blend mode (相关代码被注释)。

---

## 双重渲染管线

Canvas 同时接入两个 DGS 渲染管线：

### 1. Custom Texture Renderer (正向渲染)

```lua
dgsCustomTexture["dgs-dxcanvas"] = function(posX, posY, width, height, u, v, usize, vsize, image)
    return dgsCanvasRender(image)
end
```

将 canvas 作为材质(source)挂载到 `dgs-dximage` 时，每次 Image 渲染都会触发 `dgsCanvasRender`，刷新画布内容。

### 2. BackEnd Renderer (后端渲染)

```lua
dgsBackEndRenderer:register("dgs-dxcanvas", function(image)
    if dgsElementData[image].canvasBackEnd then
        return dgsElementData[image].canvasBackEnd(image)
    end
end)
```

如果通过 `dgsCanvasSetBackEndFunction` 设置了后端渲染函数，DGS 的后端渲染器会在渲染流程中调用它。这允许在画布上执行额外的绘制操作。

---

## 内部数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxcanvas"` | 插件标识 |
| `blendMode` | string | `"blend"` | 混合模式 |
| `renderSource` | material/customrenderer | (参数) | 渲染源材质 |
| `resolution` | table | `{w, h}` | 画布分辨率 |
| `canvasBackEnd` | function/nil | nil | 后端渲染回调函数 |
| `disableCustomTexture` | bool | `false` | 是否禁用自定义纹理渲染 |

---

## 全局变量

```lua
g_DGSCanvasIndex = 0  -- 全局画布计数器 (当前未在代码中使用)
```

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | Canvas 创建时 |

---

## 使用示例

```lua
-- 创建渲染源 (如 SVG, Image, Custom Renderer 等)
local sourceImg = dgsCreateImage(0, 0, 256, 256, someTexture, false)

-- 创建 Canvas 包装渲染源
local canvas = dgsCreateCanvas(sourceImg, 256, 256)

-- 在另一个 Image 中显示 Canvas (每次渲染自动刷新)
local displayImg = dgsCreateImage(100, 100, 256, 256, canvas, false)

-- 设置后端渲染函数 (在 canvas 上额外绘制)
dgsCanvasSetBackEndFunction(canvas, [[
    -- self 指向 canvas 元素
    dxDrawText("Canvas Overlay", 0, 0, 256, 256, tocolor(255,255,255,255), 1, 1, "default", "center", "center")
]])

-- 手动触发渲染
dgsCanvasRender(canvas)

-- 使用 Custom Renderer 作为渲染源
local cr = dgsCreateCustomRenderer()
dgsCustomRendererSetFunction(cr, [[
    dxDrawRectangle(0, 0, width, height, tocolor(255, 0, 0, 255))
    dxDrawText("Custom Render", 0, 0, width, height, tocolor(255,255,255,255), 1.5, 1.5, "default", "center", "center")
]])
local canvas2 = dgsCreateCanvas(cr, 512, 512)
```

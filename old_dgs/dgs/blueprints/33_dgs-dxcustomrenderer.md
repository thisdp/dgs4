# dgs-dxcustomrenderer -- 自定义渲染器元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dxcustomrenderer` |
| 继承链 | `dgsBasic`（无 2D/3D 分类） |
| 源文件 | `Core/customRenderer.lua` |
| 功能描述 | 插件专用自定义渲染元素。本身不具有视觉输出，不作为子元素或父元素的渲染节点。通过注册自定义渲染函数供插件系统使用，也可作为材质被其他元素引用 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dxcustomrenderer")
```

**重要**: 该类型**不继承** `dgsType2D` 或 `dgsType3D`，不参与正常的 DGS 渲染流程。它是一个纯粹的"渲染函数容器"。

---

## 设计说明

> This is a special dgs element that won't be rendered itself.
> This dgs element is usually used for plugins.
> Note: There will be nothing if you use this dgs element as a child element or a parent element.

该元素不直接渲染任何内容。它的作用是：
1. **承载自定义渲染函数** — 插件可注册自定义的 dxDraw 逻辑
2. **作为材质纹理源** — 通过 `dgsCustomTexture` 回调被引用
3. **后端渲染支持** — 通过 `dgsBackEndRenderer` 注册后端渲染

---

## 创建函数

### dgsCreateCustomRenderer

```lua
dgs-dxcustomrenderer dgsCreateCustomRenderer(
    function/string/nil customFnc,  -- 自定义渲染函数
    number width,                    -- RT 宽度（仅 useRT=true 时有意义）
    number height,                   -- RT 高度（仅 useRT=true 时有意义）
    bool useRT                       -- 是否创建离屏 RenderTarget
)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| customFnc | function/string/nil | 否 | nil | 自定义渲染函数或 Lua 代码字符串 |
| width | number | 否 | 0 | RenderTarget 宽度 |
| height | number | 否 | 0 | RenderTarget 高度 |
| useRT | bool | 否 | false | 是否创建内部 RenderTarget |

**创建时行为**:
- 触发 `onDgsCreate` 事件
- 若 `useRT = true` 且宽高有效，创建内部 RenderTarget 并注册自毁 (`dgsAttachToAutoDestroy`)
- 若 `customFnc` 传入，立即调用 `dgsCustomRendererSetFunction` 设置

---

## 渲染函数管理

### dgsCustomRendererSetFunction

```lua
bool dgsCustomRendererSetFunction(
    dgs-dxcustomrenderer cr,
    string/function fncStr
)
```

设置前端渲染函数。支持两种形式：

**1. Lua 函数**:
```lua
dgsCustomRendererSetFunction(cr, function(posX,posY,width,height,self,rotation,rotationCenterOffsetX,rotationCenterOffsetY,color,postGUI)
    -- 自定义 dxDraw 调用
end)
```

**2. Lua 代码字符串**:
```lua
dgsCustomRendererSetFunction(cr, [[
    dxDrawRectangle(posX, posY, width, height, color, postGUI)
]])
```
编译时自动注入参数解构前缀：
```lua
posX,posY,width,height,self,rotation,rotationCenterOffsetX,rotationCenterOffsetY,color,postGUI = ...
```

### dgsCustomRendererSetBackEndFunction

```lua
bool dgsCustomRendererSetBackEndFunction(
    dgs-dxcustomrenderer cr,
    string/function fncStr
)
```

设置后端渲染函数（在每帧末尾调用，后于常规渲染）。参数为 `self`：

```lua
-- 自动注入前缀:
self = ...

-- 示例:
dgsCustomRendererSetBackEndFunction(cr, [[
    dxDrawText("FPS: "..getFPS(), 10, 10)
]])
```

---

## RenderTarget 管理

### dgsCustomRendererSetRenderTargetResolution

```lua
bool dgsCustomRendererSetRenderTargetResolution(
    dgs-dxcustomrenderer cr,
    number width,   -- nil 或 0 表示销毁 RT
    number height   -- nil 或 0 表示销毁 RT
)
```

调整内部 RenderTarget 分辨率。注意：**必须**先通过 `useRT = true` 启用 RT。

**行为**:
- 若分辨率为 nil/0：销毁现有 RT
- 若分辨率变化：重建 RT 并注册自毁

### dgsCustomRendererGetRenderTargetResolution

```lua
number width, number height
    dgsCustomRendererGetRenderTargetResolution(dgs-dxcustomrenderer cr)
```

### dgsCustomRendererGetRenderTarget

```lua
renderTarget/nil dgsCustomRendererGetRenderTarget(dgs-dxcustomrenderer cr)
```

获取内部 RenderTarget 句柄。无 RT 配置时返回 nil。

---

## 材质系统集成

### dgsCustomTexture 回调

```lua
dgsCustomTexture["dgs-dxcustomrenderer"] = function(
    posX, posY, width, height, u, v, usize, vsize, image,
    rotation, rotationX, rotationY, color, postGUI
)
    return dgsElementData[image].customRenderer(
        posX, posY, width, height, image,
        rotation, rotationX, rotationY, color, postGUI
    )
end
```

当自定义渲染器被作为材质（如 `dgsImageSetImage` 引用）时，DGS 通过此回调委托渲染。

### dgsBackEndRenderer 注册

```lua
dgsBackEndRenderer:register("dgs-dxcustomrenderer", function(image)
    if dgsElementData[image].customRendererBackEnd then
        return dgsElementData[image].customRendererBackEnd(image)
    end
end)
```

每帧在后端渲染阶段调用已注册的后端渲染函数。

---

## 元素数据 (elementData)

| 字段 | 类型 | 说明 |
|------|------|------|
| `customRenderer` | function | 前端自定义渲染函数 |
| `customRendererBackEnd` | function/nil | 后端自定义渲染函数 |
| `useRenderTarget` | bool | 是否使用离屏 RenderTarget |
| `renderTarget` | renderTarget/nil | 内部 RenderTarget 句柄 |
| `renderTargetResolution` | {number,number} | RT 分辨率 |

---

## 使用示例

```lua
-- 创建基础自定义渲染器
local cr = dgsCreateCustomRenderer(function(posX,posY,w,h,self,rot,rcx,rcy,color,postGUI)
    dxDrawCircle(posX + w/2, posY + h/2, math.min(w,h)/2, color, postGUI)
end)

-- 创建带 RT 的自定义渲染器
local crRT = dgsCreateCustomRenderer(nil, 512, 512, true)
dgsCustomRendererSetFunction(crRT, [[
    dxDrawRectangle(0, 0, width, height, tocolor(255,0,0,128), postGUI)
    dxDrawText("Hello Plugin!", 0, 0, width, height, white, 1, "default", "center", "center")
]])

-- 设置后端渲染（每帧最后执行）
dgsCustomRendererSetBackEndFunction(cr, function(self)
    dxDrawText("Plugin Active", 10, screenH - 30, screenW, 30, white, 1, "default", "center")
end)
```

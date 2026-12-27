# dgs-dxeffectview -- 着色器特效视图元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dxeffectview` |
| 继承链 | `dgsBasic` -> `dgsType2D` |
| 源文件 | `Core/effectview.lua` |
| 功能描述 | 离屏渲染容器。将子元素渲染到内部 RenderTarget，再通过可选的着色器（shader）特效处理后输出到屏幕。子元素渲染使用叠加混合，适合实现发光、模糊等后处理特效 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dxeffectview","dgsBasic","dgsType2D")
```

**注册属性为空表** `{}` — 该元素无类型级别注册属性，所有数据均在 elementData 中管理。

---

## 创建函数

### dgsCreateEffectView

```lua
dgs-dxeffectview dgsCreateEffectView(
    number x, number y, number w, number h,
    bool relative, element parent
)

-- 或使用 table 参数形式:
dgs-dxeffectview dgsCreateEffectView({
    x = number, y = number, width = number, height = number,
    relative = bool, parent = element
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x, y, w, h | number | 是 | -- | 视图位置和尺寸 |
| relative | bool | 否 | false | 相对坐标模式 |
| parent | element | 否 | nil | 父元素 |

---

## 着色器特效函数

### dgsEffectViewSetEffectShader

```lua
bool dgsEffectViewSetEffectShader(
    dgs-dxeffectview effectview,
    shader/nil effect
)
```

设置或移除着色器特效。

**两种着色器模式**:

1. **简单着色器** (`effect` 为 shader):
   ```lua
   dgsEffectViewSetEffectShader(ev, myShader)
   ```
   自动设置 `sourceTexture` 和 `textureLoad` uniform 值。

2. **变换着色器** (`effect` 为 `{shader, ...transformParams}`):
   ```lua
   dgsEffectViewSetEffectShader(ev, {myShader, u, v, angle, x, y, sx, sy, ox, oy})
   ```
   自动设置 `sourceTexture` 并通过 `dxSetShaderTransform` 应用变换参数。

传入 `nil` 移除着色器，子元素将以原始形态渲染。

### dgsEffectViewRecreateRenderTarget

```lua
void dgsEffectViewRecreateRenderTarget(
    dgs-dxeffectview effectview,
    bool lateAlloc  -- 延迟分配标记
)
```

销毁并重建内部 RenderTarget。当元素尺寸变化或变为不可见时触发。若 `lateAlloc = true`，则标记为延迟分配（在下一帧渲染前完成）。

### configEffectView (内部)

```lua
function configEffectView(effectview)
```

内部函数，在 `configNextFrame = true` 时由渲染器调用，重建 RenderTarget。

---

## 可见性管理

```lua
dgsOnVisibilityChange["dgs-dxeffectview"] = function(dgsElement,selfVisibility,inheritVisibility)
    if not selfVisibility or not inheritVisibility then
        dgsEffectViewRecreateRenderTarget(dgsElement,true)
    end
end
```

**行为**: 当元素不可见（自身隐藏或父级隐藏）时，延迟销毁 RenderTarget 以释放 GPU 资源。再次可见时重建。

---

## 子元素渲染器

```lua
dgsChildRenderer["dgs-dxeffectview"] = false
```

子元素**不**通过独立的 ChildRenderer 渲染，而是由主渲染器内部控制子元素遍历和绘制。这确保子元素被渲染到离屏 RenderTarget 而非直接输出到屏幕。

---

## 元素数据 (elementData)

| 字段 | 类型 | 说明 |
|------|------|------|
| `color` | number | 整体着色颜色（默认 white 0xFFFFFFFF） |
| `mainRT` | renderTarget/nil | 当前离屏 RenderTarget |
| `effect` | shader/{shader,table}/nil | 着色器特效，nil 为无特效 |
| `sourceTexture` | renderTarget/false | 记录的源纹理（避免重复设置 shader uniform） |
| `retrieveRT` | bool/nil | 延迟重建标记 |
| `configNextFrame` | bool/nil | 下一帧重建标记 |
| `resource` | string | 资源标识 |
| `children` | table | 子元素列表 |
| `childOutsideHit` | bool | 子元素是否可超出父级命中 |

---

## 内部渲染 (Renderer)

```lua
dgsRenderer["dgs-dxeffectview"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
```

**渲染流程**:

1. **延迟重建**: 若 `configNextFrame` 为 true，调用 `configEffectView(source)` 重建 RT
2. **命中检测控制**: 若 `childOutsideHit` 为 false（默认），则当鼠标未命中此元素时，禁用子元素渲染 (`enabledInherited = false`)
3. **子元素渲染** (`dxSetRenderTarget(newRndTgt,true)`):
   - 设置 RenderTarget 为 `mainRT`
   - 设置混合模式为 `"add"`（叠加混合，子元素叠加在一起）
   - 遍历子元素列表，递归调用 `renderGUI(child, ...)`
4. **特效应用**:
   - 若有着色器：设置 `sourceTexture` 为 `mainRT`，配置变换
   - 若无着色器：直接使用 `mainRT`
5. **最终绘制** (`dxSetRenderTarget(rndtgt)`):
   - 恢复原 RenderTarget
   - 若 `drawTarget` 存在，调用 `dxDrawImage(x,y,w,h,drawTarget,...)` 将处理后的纹理绘制到屏幕
   - 恢复混合模式为 `"modulate_add"`（若在 RT 内）或 `"blend"`

**叠加混合原因**: 子元素在 "add" 混合模式下渲染，意味着它们的颜色互相叠加。这适合实现光晕、发光等效果。

---

## 使用示例

```lua
-- 创建效果视图
local ev = dgsCreateEffectView(100, 100, 400, 300)

-- 添加子元素（将以叠加混合渲染）
local img = dgsCreateImage(0, 0, 1, 1, texture, true, ev)

-- 应用着色器特效
dgsEffectViewSetEffectShader(ev, glowShader)

-- 应用变换着色器
dgsEffectViewSetEffectShader(ev, {transformShader, 0, 0, 45, 0.5, 0.5, 1, 1, 0, 0})

-- 移除特效
dgsEffectViewSetEffectShader(ev, nil)
```

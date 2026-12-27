# 52 - Effect3D 插件蓝图

## 基本信息

- **插件名称**: Effect3D (3D 旋转视角效果)
- **插件类型**: `dgs-dxeffect3d`
- **源文件**: `plugin/effect3D.lua`
- **分类**: 特效 / 视角变换
- **实现方式**: 内联 DX Shader (无外部 .fx 文件)

---

## 功能概述

Effect3D 是一个视觉效果插件，它通过 DX Shader 为附着到 ScrollPane 上的元素提供基于鼠标位置的 3D 透视旋转效果。当鼠标在 ScrollPane 区域内移动时，会动态计算偏移量并通过 Shader 的滤镜通道改变元素的视觉倾斜角度。

---

## 创建函数

### dgsCreateEffect3D

```lua
dgsEffect3D dgsCreateEffect3D(float rotFactor)
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| rotFactor | number | 否 | 2 | 旋转因子，控制鼠标移动对 3D 旋转的敏感度 |

**返回值**: `dgs-dxeffect3d` 类型的插件元素 (DX Shader)，失败返回 false。

**内部流程**:
1. 调用 `dxCreateShader(effect3DShader)` 创建内联 Shader
2. 设置 `asPlugin = "dgs-dxeffect3d"`
3. 存储 `rotFactor`、`alwaysEnable`、`applyToScrollPane`
4. 触发 `onDgsPluginCreate` 事件

---

## Setter / Getter 函数

### 旋转因子

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsEffect3DSetRotationFactor(effect3d, rotFactor)` | rotFactor: number | boolean | 设置旋转敏感度因子，值越大鼠标移动时倾斜幅度越大 |
| `dgsEffect3DGetRotationFactor(effect3d)` | - | number | 获取当前旋转因子 |

### 始终启用

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsEffect3DSetAlwaysEnabled(effect3d, state)` | state: boolean | boolean | 设为 true 时即使鼠标不在 ScrollPane 内也持续计算旋转；默认 false |
| `dgsEffect3DGetAlwaysEnabled(effect3d)` | - | boolean | 获取是否始终启用 |

---

## ScrollPane 绑定函数

### dgsEffect3DApplyToScrollPane

```lua
boolean dgsEffect3DApplyToScrollPane(effect3d, scrollpane)
```

将 Effect3D 效果应用到指定的 ScrollPane 上。调用后将效果 Shader 注入 ScrollPane 的 `filter` 表（占据 filter[1] 位置），并为 ScrollPane 启用 `onDgsElementRender` 事件处理。

**副作用**:
- 设置 scrollpane 的 `filter` 为 `{effect3d, 0, 0, 0, 0, 0}`（后 5 个元素用于动画/混合参数）
- 设置 scrollpane 的 `enableFullEnterLeaveCheck` 为 true
- 设置 scrollpane 的 `renderEventCall` 为 true
- 注册 `onDgsElementRender` 事件处理器
- 自动从之前的 ScrollPane 解除绑定（先调用 `dgsEffect3DRemoveFromScrollPane`）

### dgsEffect3DRemoveFromScrollPane

```lua
boolean dgsEffect3DRemoveFromScrollPane(element)
```

从 ScrollPane 上移除 Effect3D 效果。可接受两种参数：
- 传入 Effect3D 插件 → 查找关联的 ScrollPane 并解除
- 传入 ScrollPane → 从其 filter 中查找并解除 Effect3D

**副作用**:
- 移除 `onDgsElementRender` 事件处理器
- 清除 filter 和 applyToScrollPane 数据
- 关闭 `enableFullEnterLeaveCheck`

---

## 内部架构

### 鼠标移动计算 (`dgsEffect3DMouseMoveCheck`)

该函数注册在 ScrollPane 的 `onDgsElementRender` 事件上，每次渲染前执行：

1. 检查 filter[1] 中的 Effect3D 元素是否仍然有效
2. 若 `alwaysEnable` 为 false 且鼠标不可见，跳过计算
3. 若 `alwaysEnable` 为 false 且鼠标不在 GUI 内，跳过计算
4. 计算鼠标位置相对于 ScrollPane 中心的偏移量：
   ```
   dx = -(mouseX - centerX) / width * rotFactor
   dy = (mouseY - centerY) / height * rotFactor
   ```
5. 将 dx、dy 存入 filter[2]、filter[3]，供 Shader 使用

### Shader 结构

Effect3D 使用极简内联 HLSL Shader：

```hlsl
texture sourceTexture;
technique effect3D {
    pass p0 {
        Texture[0] = sourceTexture;
    }
}
```

Shader 本身不做任何处理——3D 旋转效果实际上是通过 filter 数组中的 dx/dy 值由 DGS 渲染管线在绘制 ScrollPane 内容时对纹理坐标进行偏移来间接实现的。

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxeffect3d"` |
| `rotFactor` | number | 旋转敏感度因子 (默认 2) |
| `alwaysEnable` | boolean | 是否始终启用旋转计算 (默认 false) |
| `applyToScrollPane` | element/nil | 关联的 ScrollPane 元素 |

---

## 事件

| 事件 | 触发时机 | 说明 |
|------|----------|------|
| `onDgsPluginCreate` | 创建 Effect3D 时 | 通知 DGS 插件系统新插件已创建 |
| `onDgsElementRender` | 附着 ScrollPane 每次渲染前 | 计算鼠标偏移量（内部事件） |

---

## 依赖

- 无外部 .fx Shader 文件 (Shader 代码内联在 Lua 中)
- 无 HTML 依赖

---

## 使用示例

```lua
-- 创建一个 Effect3D 并应用到 ScrollPane
local effect3d = dgsCreateEffect3D(3)  -- rotFactor = 3, 较明显的旋转效果
local sp = dgsCreateScrollPane(0, 0, 400, 300, false)
dgsEffect3DApplyToScrollPane(effect3d, sp)

-- 调整旋转敏感度
dgsEffect3DSetRotationFactor(effect3d, 1.5)

-- 使效果始终启用（即使鼠标离开区域）
dgsEffect3DSetAlwaysEnabled(effect3d, true)

-- 解除绑定
dgsEffect3DRemoveFromScrollPane(effect3d)
-- 或: dgsEffect3DRemoveFromScrollPane(sp)
```

---

## 注意事项

1. Effect3D 必须附着到 `dgs-dxscrollpane` 类型元素才能生效
2. 每个 Effect3D 一次只能附着到一个 ScrollPane（先解绑旧再绑新）
3. `rotFactor` 为 0 时无效果，负值会反转旋转方向
4. filter 数组的后 5 个位置 (filter[2]-filter[6]) 由框架渲染管线使用，用户不应直接修改
5. 当鼠标隐藏 (`not isCursorShowing()`) 且 `alwaysEnable` 为 false 时，效果暂停

# dgs-dxdetectarea -- 自定义命中检测区域元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dxdetectarea` |
| 继承链 | `dgsBasic` -> `dgsType2D` |
| 源文件 | `Core/detectarea.lua` |
| 功能描述 | 自定义鼠标命中检测区域。允许开发者通过 Lua 函数字符串或图像像素数据定义任意形状的鼠标热区，支持调试可视化 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dxdetectarea","dgsBasic","dgsType2D")
```

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `checkFunctionImage` | `PArg.Material` | `nil` | 用于像素检测的图像/纹理 |
| `debugMode` | `PArg.Bool` | `false` | 是否启用调试可视化 |

---

## 创建函数

### dgsCreateDetectArea

```lua
-- 标准形式（指定位置和尺寸）
dgs-dxdetectarea dgsCreateDetectArea(
    number x, number y, number w, number h,
    bool relative, element parent
)

-- 无参数形式（不指定位置/尺寸，创建默认）
dgs-dxdetectarea dgsCreateDetectArea()

-- 或使用 table 参数形式:
dgs-dxdetectarea dgsCreateDetectArea({
    x = number, y = number, width = number, height = number,
    relative = bool, parent = element
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x | number | 否* | -- | 区域 X 坐标 |
| y | number | 否* | -- | 区域 Y 坐标 |
| w/h | number | 否* | -- | 区域宽/高 |
| relative | bool | 否 | false | 相对坐标模式 |
| parent | element | 否 | nil | 父元素 |

*注：当不传入任何参数时，创建一个无定位的检测区域，可用于全局检测场景。

---

## 检测函数系统

### 内置检测函数

| 名称 | 代码 | 说明 |
|------|------|------|
| `"default"` | `return true` | 矩形区域内全部通过 |
| `"circle"` | `return math.sqrt((mxRlt-0.5)^2+(myRlt-0.5)^2)<0.5` | 内切圆形区域检测 |

### 检测函数可用变量

通过 `detectAreaPreDefine` 前缀自动注入以下变量：

```lua
local mxRlt, myRlt, mx, my, x, y, w, h  -- 传入的参数
```

| 变量 | 说明 |
|------|------|
| `mxRlt` | 鼠标相对 X 坐标（0~1，区域内归一化） |
| `myRlt` | 鼠标相对 Y 坐标（0~1，区域内归一化） |
| `mx` | 鼠标绝对 X 坐标 |
| `my` | 鼠标绝对 Y 坐标 |
| `x` | 区域左上角 X |
| `y` | 区域左上角 Y |
| `w` | 区域宽度 |
| `h` | 区域高度 |

### dgsDetectAreaSetFunction

```lua
bool dgsDetectAreaSetFunction(dgs-dxdetectarea detectarea, string/shader/texture/svg fncStr)
```

设置检测函数。支持三种模式：

1. **Lua 代码字符串**: 编译为函数，返回 `true`/`false` 表示鼠标是否在区域内
2. **内置名称字符串**: `"default"` 或 `"circle"`
3. **图像/纹理/SVG**: 使用像素灰度值检测，灰度 >= 128 为命中

### dgsDetectAreaDefaultFunction

```lua
bool dgsDetectAreaDefaultFunction(
    number mxRlt, number myRlt,    -- 归一化坐标 (0~1)
    number mxAbs, number myAbs      -- 绝对坐标
)
```

默认检测函数，始终返回 `true`。

---

## 调试可视化

### dgsDetectAreaSetDebugModeEnabled

```lua
bool dgsDetectAreaSetDebugModeEnabled(
    dgs-dxdetectarea detectarea,
    bool state,
    number alpha  -- 可选，透明度 (0~255)
)
```

启用/禁用调试模式。启用后会根据检测函数生成可视化纹理：
- 函数模式：逐像素调用函数，命中点为白色，未命中为透明
- 图像模式：直接使用图像像素数据

### dgsDetectAreaGetDebugModeEnabled

```lua
bool dgsDetectAreaGetDebugModeEnabled(dgs-dxdetectarea detectarea)
```

### dgsDetectAreaUpdateDebugView

```lua
bool dgsDetectAreaUpdateDebugView(dgs-dxdetectarea detectarea)
```

手动更新调试视图纹理。在检测函数变化时自动调用。

**内部实现**:
- 创建或重建 `debugTexture`（尺寸匹配绝对大小或 `debugTextureSize`）
- 函数模式：双层循环遍历每像素，调用检测函数，设置纹理像素
- 图像模式：直接 `dxSetTexturePixels` 复制像素数据

---

## 元素数据 (elementData)

| 字段 | 类型 | 说明 |
|------|------|------|
| `checkFunction` | function/string | 已编译的检测函数或像素数据字符串 |
| `checkFunctionImage` | element/nil | 像素检测源图像 |
| `debugMode` | bool | 调试模式开关 |
| `debugModeAlpha` | number | 调试透明度 |
| `debugTexture` | texture/nil | 调试可视化纹理 |
| `debugTextureSize` | {number,number} | 调试纹理尺寸 |

---

## 内部渲染 (Renderer)

```lua
dgsRenderer["dgs-dxdetectarea"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
```

**渲染流程**:

1. **边界检查**: 仅当 `mx,my` 在 [x, x+w] x [y, y+h] 范围内时继续
2. **函数检测模式**: 调用 `checkFnc(mxRlt, myRlt, mx, my, x, y, w, h)`，返回 true 则设置 `MouseData.hit = source`
3. **图像检测模式**: 将鼠标归一化坐标映射到图像像素坐标，读取像素灰度值，灰度 >= 128 即为命中
4. **调试绘制**: 若 `debugMode` 启用且纹理存在，调用 `dxDrawImage` 绘制调试纹理

**关键机制**: 渲染器直接修改全局 `MouseData.hit`，实现 DGS 的命中检测链 — 命中最上层检测区域后，其下的元素不再接收鼠标事件。

---

## 使用示例

```lua
-- 自定义检测函数（菱形区域）
local da = dgsCreateDetectArea(100, 100, 200, 200)
dgsDetectAreaSetFunction(da, [[
    return math.abs(mxRlt - 0.5) + math.abs(myRlt - 0.5) < 0.5
]])

-- 使用像素图像进行精确检测
dgsDetectAreaSetFunction(da, myTexture)

-- 圆形检测
dgsDetectAreaSetFunction(da, "circle")

-- 开启调试
dgsDetectAreaSetDebugModeEnabled(da, true, 128)
```

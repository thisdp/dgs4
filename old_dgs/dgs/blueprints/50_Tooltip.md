# DGS Tooltip 插件蓝图

## 基本信息

- **插件名称**: Tooltip (工具提示)
- **插件类型**: `dgs-dxtooltip`
- **文件位置**: `plugin/tooltip.lua`
- **分类**: 交互
- **依赖**: DGS 快速事件系统 (FastEventHandler), DGS 翻译系统

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                   dgsCreateToolTip(textColor, bgColor, bgImage)  │
│                          (模板创建)                               │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │              dgsTooltipApplyTo(tooltip, element, text)     │    │
│  │                     (绑定到目标元素)                        │    │
│  └──────────────────────┬───────────────────────────────────┘    │
│                         │                                        │
│  ┌──────────────────────┴───────────────────────────────────┐    │
│  │           事件驱动 (FastEventHandler)                      │    │
│  │                                                          │    │
│  │  onDgsMouseStay → DGSToolTipShow                         │    │
│  │       │                                                  │    │
│  │       ├── 检查 appliedTooltip                            │    │
│  │       ├── 设置 stayPosition = {x, y}                     │    │
│  │       ├── 同步翻译表                                      │    │
│  │       ├── 设置当前 text/font/maxWidth                     │    │
│  │       └── dgsRegisterFastEventHandler("onDgsRender", "DGSTooltipRender") │
│  │                                                          │    │
│  │  onDgsMouseLeave → DGSMouseLeaveForToolTip               │    │
│  │       │                                                  │    │
│  │       └── dgsRemoveFastEventHandler("onDgsRender", "DGSTooltipRender")  │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │               DGSTooltipRender (每帧渲染)                  │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │  1. 计算文本尺寸 (dxGetTextSize)                    │  │    │
│  │  │  2. 计算背景尺寸 (文本+padding)                      │  │    │
│  │  │  3. 计算绘制位置 (边界检测，避免超出屏幕)             │  │    │
│  │  │  4. dxDrawImage(bgImage, bgColor) ← 背景            │  │    │
│  │  │  5. dgsDrawText(text, ...) ← 文本 (含阴影支持)       │  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxtooltip")
```

---

## 导出函数

### 创建函数

#### dgsCreateToolTip(textColor, bgColor, bgImage)

创建一个 Tooltip 模板。

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `textColor` | number | `tocolor(255,255,255,255)` | 文本颜色 |
| `bgColor` | number | `tocolor(0,0,0,128)` | 背景颜色 (半透明黑) |
| `bgImage` | element/nil | `nil` | 背景图片 (可选) |

**返回值**: `element` (虚拟元素, 类型 `dgs-dxtooltip`)

**触发事件**: `onDgsPluginCreate`

**注意**: Tooltip 模板是一个"虚拟元素" (`createElement("dgs-dxtooltip")`)，不是可见的 GUI 元素。它只存储样式配置，实际的渲染通过 FastEventHandler 完成。

---

### 绑定与解绑

#### dgsTooltipApplyTo(tooltip, ele, text, font, maxWidth)

将 Tooltip 模板应用到一个 DGS 元素上。

| 参数 | 类型 | 说明 |
|------|------|------|
| `tooltip` | element | Tooltip 模板元素 |
| `ele` | element | 目标 DGS 元素 |
| `text` | string | 提示文本 (默认为空) |
| `font` | string/element | 字体 (可选, 覆盖模板字体) |
| `maxWidth` | number | 最大宽度 (可选, 默认屏幕宽度) |

**行为**: 将绑定数据存入目标元素的 `appliedTooltip` 字段：
```lua
dgsSetData(ele, "appliedTooltip", {tooltip, text, font, maxWidth})
```

---

#### dgsTooltipRemoveFrom(ele)

从目标元素移除 Tooltip 绑定。

| 参数 | 类型 | 说明 |
|------|------|------|
| `ele` | element | 目标 DGS 元素 |

---

### 事件处理

#### DGSToolTipShow(enterElement, x, y)

鼠标悬停时触发显示 Tooltip (通过 `onDgsMouseStay` 快速事件)。

**处理流程**:
1. 检查目标元素的 `appliedTooltip` 字段
2. 验证 tooltip 模板元素是否有效
3. 设置全局变量 `showingToolTip = tooltip`
4. 更新 `stayPosition` 为当前鼠标位置
5. 同步翻译表 (如果目标元素的翻译表与 tooltip 不同，调用 `dgsAttachToTranslation`)
6. 设置 tooltip 的当前 `text`, `font`, `maxWidth`
7. 注册 `onDgsRender` 快速事件 → `DGSTooltipRender`

---

#### DGSMouseLeaveForToolTip(leaveElement)

鼠标离开时触发隐藏 Tooltip (通过 `onDgsMouseLeave` 快速事件)。

**处理流程**:
1. 检查离开的元素是否是当前显示 tooltip 的元素
2. 如果是 → 移除 `onDgsRender` 快速事件 (停止渲染)

---

#### DGSTooltipRender()

Tooltip 的每帧渲染函数。

**绘制流程**:

1. **文本尺寸计算**:
```lua
local textWidth, textHeight = dxGetTextSize(text, maxWidth - padding[1]*2, textSize[1], textSize[2], font, true)
```

2. **背景尺寸计算**:
```lua
local bgWidth  = textWidth  + padding[1] * 2
local bgHeight = textHeight + padding[2] * 2
```

3. **位置边界检测**:
```
if stayX + bgWidth/2  > sW then  drawX = sW - bgWidth
elseif stayX - bgWidth/2 < 0 then  drawX = 0
else drawX = stayX - bgWidth/2  (居中于鼠标)

if stayY + bgHeight + 18 > sH then  drawY = sH - bgHeight
else drawY = stayY + 18  (鼠标下方 18px)
```

4. **绘制背景**:
```lua
dxDrawImage(drawX, drawY, bgWidth, bgHeight, bgImage, 0, 0, 0, bgColor, true)
```

5. **绘制文本** (含阴影支持):
```lua
dgsDrawText(text, drawX+padding[1], drawY+padding[2], drawX+bgWidth-padding[1], drawY+bgHeight-padding[2],
    textColor, textSize[1], textSize[2], font, alignment[1], alignment[2], false, true, true, false, false, ...)
```

---

### 快速事件注册

Tooltip 使用了 DGS 快速事件系统 (FastEventHandler)，在初始化时即注册：

```lua
dgsRegisterFastEventHandler("onDgsMouseStay", "DGSToolTipShow")
dgsRegisterFastEventHandler("onDgsMouseLeave", "DGSMouseLeaveForToolTip")
```

**快速事件系统特点**:
- 不使用标准的 MTA `addEventHandler`
- 由 DGS 内部事件循环直接调用，性能更高
- 渲染函数 `DGSTooltipRender` 在鼠标悬停时动态注册/注销

---

## 内部数据

### Tooltip 模板数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxtooltip"` | 插件标识 |
| `textColor` | number | `white` | 文本颜色 |
| `textSize` | table | `{1, 1}` | 文本缩放比例 |
| `font` | string/element | `"default"` | 字体 |
| `shadow` | table/nil | `nil` | 文字阴影 {offsetX, offsetY, color, isOutline, font} |
| `alignment` | table | `{"left", "top"}` | 文本对齐 {水平, 垂直} |
| `maxWidth` | number | `sW` | 最大宽度 (屏幕宽度) |
| `minSize` | table | `{10, 10}` | 最小尺寸 |
| `padding` | table | `{10, 10, false}` | 内边距 {水平, 垂直, relative} |
| `bgColor` | number | `tocolor(0,0,0,128)` | 背景颜色 |
| `bgImage` | element/nil | `nil` | 背景图片 |
| `stayPosition` | table | `{0, 0}` | 渲染位置 (运行时更新) |
| `text` | string | `""` | 当前显示文本 (运行时更新) |

### 目标元素绑定数据

| 数据键 | 类型 | 说明 |
|--------|------|------|
| `appliedTooltip` | table | `{tooltip模板, text, font, maxWidth}` |

### 全局状态

```lua
showingToolTip = false  -- 当前正在显示的 Tooltip 模板元素
```

---

## 使用示例

```lua
-- 创建 Tooltip 模板
local tooltip = dgsCreateToolTip(
    tocolor(255, 255, 255, 255),  -- textColor: 白色
    tocolor(0, 0, 0, 200),        -- bgColor: 半透明黑色
    nil                            -- bgImage: 无
)

-- 设置 Tooltip 样式
dgsSetData(tooltip, "textSize", {1.2, 1.2})
dgsSetData(tooltip, "font", "default-bold")
dgsSetData(tooltip, "padding", {12, 8, false})  -- 水平12px, 垂直8px
dgsSetData(tooltip, "maxWidth", 300)  -- 最大宽度 300px

-- 绑定到按钮
local btn = dgsCreateButton(100, 100, 200, 40, "保存", false)
dgsTooltipApplyTo(tooltip, btn, "点击保存当前设置", "default", 250)

-- 绑定到图片
local img = dgsCreateImage(350, 100, 64, 64, iconTex, false)
dgsTooltipApplyTo(tooltip, img, "用户头像\n点击更换", "default", 200)

-- 移除绑定
dgsTooltipRemoveFrom(btn)

-- 创建带背景图的 Tooltip
local richTooltip = dgsCreateToolTip(
    tocolor(255, 255, 255, 255),
    tocolor(0, 0, 0, 180),
    bgTexture  -- 背景纹理
)
dgsTooltipApplyTo(richTooltip, someElement, "高级提示信息")

-- 设置文本阴影
dgsSetData(tooltip, "shadow", {2, 2, tocolor(0, 0, 0, 200), false, "default"})

-- 实现方式说明：
-- Tooltip 通过 DGS 快速事件系统自动工作
-- 鼠标悬停在绑定元素上 → 自动显示
-- 鼠标离开 → 自动隐藏
-- 无需手动控制显示/隐藏
```

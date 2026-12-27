# dgs-dxbrowser -- CEF 浏览器元素蓝图

## 基本信息

| 属性 | 值 |
|------|-----|
| 类型名称 | `dgs-dxbrowser` |
| 继承链 | `dgsBasic` -> `dgsType2D` |
| 源文件 | `Core/browser.lua` |
| 功能描述 | 嵌入式 CEF (Chromium Embedded Framework) 浏览器元素，可在 GUI 中嵌入网页内容，支持鼠标交互、滚动、键盘焦点和透明背景 |

---

## 类型注册

```lua
dgsRegisterType("dgs-dxbrowser","dgsBasic","dgsType2D")
```

同时向 DGS 材质系统注册为 `"texture"` 类型：

```lua
DGSI_RegisterMaterialType("dgs-dxbrowser","texture")
```

这使得浏览器元素本身可以作为纹理（material）被 `dgs-dximage` 等图像元素引用和绘制。

---

## 注册属性 (Registered Properties)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `color` | `PArg.Color` | `white` | 浏览器整体着色/透明度 |
| `isTransparent` | `PArg.Bool` | `false` | 浏览器背景是否透明（穿透到 MTA 世界） |
| `isLocal` | `PArg.Bool` | `false` | 是否加载本地 HTML 文件（而非远程 URL） |

---

## 创建函数

### dgsCreateBrowser

```lua
dgs-dxbrowser dgsCreateBrowser(
    number x, number y, number w, number h,
    bool relative, element parent,
    bool isLocal, bool isTransparent,
    number resX, number resY,
    number color
)

-- 或使用 table 参数形式:
dgs-dxbrowser dgsCreateBrowser({
    x = number, y = number, width = number, height = number,
    relative = bool, parent = element,
    isLocal = bool, isTransparent = bool,
    resolutionX = number, resolutionY = number,
    color = number
})
```

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| x, y, w, h | number | 是 | -- | 浏览器位置和尺寸 |
| relative | bool | 否 | false | 相对坐标模式 |
| parent | element | 否 | nil | 父元素 |
| isLocal | bool | 否 | false | 是否访问本地文件 |
| isTransparent | bool | 否 | false | 是否启用透明背景 |
| resX, resY | number | 否 | 区域尺寸 | 浏览器内部渲染分辨率（影响清晰度与性能） |
| color | number | 否 | white | 着色颜色 |

**注意**: 如果 `createBrowser` 返回 `false`（如 CEF 初始化失败），此函数将抛出错误。

---

## 内部事件处理

创建时自动注册以下事件处理，实现浏览器与 DGS 鼠标/键盘系统的桥接：

### 鼠标移动

```lua
onDgsMouseMove -> injectBrowserMouseMove(source, normalizedX, normalizedY)
```

将 DGS 坐标映射到浏览器内部坐标：`(mouseX - browserX) / browserW * resolutionX`

### 鼠标滚轮

```lua
onDgsMouseWheel -> injectBrowserMouseWheel(source, upOrDown * 40, 0)
```

固定步长 40 像素。

### 焦点管理

```lua
onDgsFocus   -> focusBrowser(source)   -- 获得焦点时激活浏览器
onDgsBlur    -> focusBrowser()         -- 失去焦点时停用
```

### 鼠标点击

```lua
onDgsMouseClick ->
    focusBrowser(source)               -- 点击时强制获取焦点
    injectBrowserMouseDown(source, button)  -- down 状态
    injectBrowserMouseUp(source, button)    -- up 状态
```

---

## 元素数据 (elementData)

| 字段 | 类型 | 说明 |
|------|------|------|
| `renderBuffer` | table | 渲染缓冲区 |
| `color` | number | 着色颜色 |
| `isTransparent` | bool | 透明模式 |
| `isLocal` | bool | 本地模式 |
| `requestCommand` | table | 命令队列 |
| `browserSize` | {number,number} | 浏览器内部分辨率 |

---

## 内部渲染 (Renderer)

```lua
dgsRenderer["dgs-dxbrowser"] = function(source,x,y,w,h,mx,my,cx,cy,enabledInherited,enabledSelf,eleData,parentAlpha,isPostGUI,rndtgt)
```

**渲染流程**:
1. 命中检测：若浏览器被命中且获得焦点，设置 `MouseData.topScrollable`
2. 应用父透明度着色
3. 调用 `dxDrawImage(x,y,w,h,source,0,0,0,color,isPostGUI)` 将浏览器作为纹理绘制
   - `source` 是浏览器元素本身（已在材质系统注册为 texture 类型）
4. 返回 `rndtgt, false, mx, my, 0, 0`（不拦截鼠标，由事件处理桥接）

---

## 特殊行为

### 材质引用

浏览器可以作为材质被其他 DGS 图像元素使用（如 `dgsImageSetImage`），因为它注册了 `"texture"` 材质类型。

### 分辨率独立

浏览器内部渲染分辨率 (`resX, resY`) 独立于显示尺寸，允许超采样或降采样。创建时默认等于元素绝对尺寸。

### 滚动传播

当浏览器被命中且获得焦点时，它被标记为 `MouseData.topScrollable`，意味着滚轮事件优先传递给浏览器。

---

## 使用示例

```lua
-- 创建本地浏览器
local browser = dgsCreateBrowser(100, 100, 800, 600, false, nil, false, false, 1600, 1200)

-- 加载网页
loadBrowserURL(browser, "https://example.com")

-- 加载本地文件
local localBrowser = dgsCreateBrowser(0, 0, 1, 1, true, nil, true, true)
loadBrowserURL(localBrowser, "http://mta/local/interface.html")
```

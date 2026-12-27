# DGS SVG 插件蓝图

## 基本信息

- **插件名称**: SVG (可缩放矢量图形)
- **插件类型**: `dgs-dxsvg`
- **文件位置**: `plugin/svg.lua`
- **分类**: 图形
- **依赖**: MTA `svgCreate`, `svgGetDocumentXML`, `svgSetDocumentXML`, `svgGetSize`, `svgSetSize`, XML 节点 API

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                       dgsCreateSVG(w, h, [pathOrRaw])            │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                   SVG 元素 (MTA svg)                       │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │             XML Document (svgDocument)              │  │    │
│  │  │  ┌──────┬──────┬──────┬──────┬──────┬──────────┐  │    │
│  │  │  │ rect │circle│ellipse│line │polygon│polyline │  │    │
│  │  │  │      │      │       │     │ path │ text    │  │    │
│  │  │  ├──────┴──────┴──────┴──────┼──────┴──────────┤  │    │
│  │  │  │    defs → g → use         │  tspan          │  │    │
│  │  │  └───────────────────────────┴─────────────────┘  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  │                                                          │    │
│  │  延迟更新机制: svgDocumentUpdate = true → 下次渲染时应用  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │              属性处理层 (SVGElementAttribute)              │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │  svg.viewBox  │  default.fill/stroke/stroke-width  │  │    │
│  │  │  default.xlink:href  │  polygon.points             │  │    │
│  │  │  polyline.points     │  path.d                    │  │    │
│  │  │  ──────────────────────────────────────────────   │  │    │
│  │  │  每个属性有 get/set 转换函数                        │  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                Custom Texture Renderer                    │    │
│  │   先应用文档更新 → dxDrawImage/dxDrawImageSection         │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxsvg")
```

---

## 导出函数

### 创建函数

#### dgsCreateSVG(...)

创建一个 SVG 元素。支持两种调用方式：

**方式 1 (从文件/字符串创建)**:
```lua
dgsCreateSVG(w, h, pathOrRaw)
```

**方式 2 (空白创建)**:
```lua
dgsCreateSVG(w, h)
```

| 参数 | 类型 | 说明 |
|------|------|------|
| `w` | number | SVG 宽度 |
| `h` | number | SVG 高度 |
| `pathOrRaw` | string | 文件路径或 SVG 原始字符串 (可选) |

**返回值**: `element` (MTA svg 元素, 类型标注为 `dgs-dxsvg`)

**内部行为**:
1. 调用 `svgCreate(w, h, pathOrRaw)` 或 `svgCreate(w, h)` 创建 MTA svg
2. 获取 XML Document: `svgGetDocumentXML(svg)`
3. 建立弱引用映射 `dgsSVGXMLRef[svgDocument] = svg` (用于 MarkUpdate 追溯)
4. `svgDocumentUpdate = false` (延迟更新标志)

**触发事件**: `onDgsPluginCreate`

---

### 文档操作

#### dgsSVGGetDocument(svg)

获取 SVG 的 XML Document 节点。

#### dgsSVGMarkUpdate(ele)

标记 SVG 需要更新。从任意 XML 节点向上追溯找到根 svg 节点，设置 `svgDocumentUpdate = true`。

| 参数 | 类型 | 说明 |
|------|------|------|
| `ele` | xml-node | SVG XML 树中的任意节点 |

**限制**: 最多向上追溯 50 层。

**返回值**: `bool`

---

### 尺寸操作

#### dgsSVGGetSize(svg)

获取 SVG 尺寸。

#### dgsSVGSetSize(svg, w, h)

设置 SVG 尺寸。

---

### 节点创建

#### dgsSVGCreateNode(svgDoc, eleType, ...)

在 SVG XML Document 中创建各种 SVG 图形节点。

| eleType | 创建的元素 | 参数 | 说明 |
|---------|-----------|------|------|
| `"rect"` | `<rect>` | `(w, h)` 或 `(x, y, w, h)` | 矩形 |
| `"circle"` | `<circle>` | `(cx, cy, r)` | 圆形 |
| `"ellipse"` | `<ellipse>` | `(rx, ry)` 或 `(cx, cy, rx, ry)` | 椭圆 |
| `"line"` | `<line>` | `(x1, y1, x2, y2)` | 线段 |
| `"polygon"` | `<polygon>` | `(points...)` 经过 `svgSetPoints` | 多边形 (闭合) |
| `"polyline"` | `<polyline>` | `(points...)` 经过 `svgSetPoints` | 折线 (不闭合) |
| `"path"` | `<path>` | `(pathData...)` 经过 `svgSetPath` | 路径 |
| `"text"` | `<text>` | `(text)` 或 `(text, x, y)` | 文本 |
| `"tspan"` | `<tspan>` | `(text)` 或 `(text, dx, dy)` | 文本子段 |
| `"defs"` | `<defs>` | 无参数 | 定义容器 |
| `"g"` | `<g>` | `(id)` | 编组 |
| `"use"` | `<use>` | `(useID, x, y)` | 引用实例 |

每个创建函数在创建后自动调用 `dgsSVGMarkUpdate(svgDocument)`。

---

### 节点属性

#### dgsSVGNodeSetAttribute(svgEle, attr, value)

设置单个节点的单个属性，自动应用属性转换。

#### dgsSVGNodeSetAttributes(svgEle, attributeWithData)

批量设置节点属性。支持两种调用：
- 单个节点: `dgsSVGNodeSetAttributes(node, {attr1=val1, attr2=val2})`
- 节点数组: `dgsSVGNodeSetAttributes({node1, node2}, {attr1=val1})`

#### dgsSVGNodeGetAttribute(svgEle, attr, ...)

获取单个属性，自动应用反向转换。

#### dgsSVGNodeGetAttributes(svgEle, attributes)

批量获取属性。`attributes` 为 `nil` 时获取所有属性。

---

### 节点样式

#### dgsSVGNodeGetElementStyle(element)

获取节点的 `style` 属性，解析为 Lua 表。

**输入**: `"fill:red;stroke:blue;"`  
**输出**: `{fill="red", stroke="blue"}`

#### dgsSVGNodeSetElementStyle(element, styleTable)

设置节点的 style 属性 (Lua 表 → 字符串)。

---

### 节点操作

#### dgsSVGCopyNodeContent(svgNode, xmlNode)

深度复制 SVG 节点的内容和属性到另一个 XML 节点。

#### dgsSVGGetRawDocument(svgDoc)

导出 SVG 的原始 XML 字符串。支持从 `xml-node` 或 `svg` 元素获取。

---

#### dgsSVGDestroyNode

销毁 SVG XML 节点。直接引用 `xmlDestroyNode`。

---

### Custom Texture Renderer

```lua
dgsCustomTexture["dgs-dxsvg"] = function(posX, posY, width, height, u, v, usize, vsize, image, rotation, rotationX, rotationY, color, postGUI)
```

**渲染流程**:
1. 如果 `svgDocumentUpdate = true` → 调用 `svgSetDocumentXML(image, svgDocument)` 应用到实际 SVG 元素 → 重置标志
2. 如果有 UV 裁剪参数 → `dxDrawImageSection`
3. 否则 → 简单的 `dxDrawImage`

---

## 属性转换系统 (SVGElementAttribute)

为常用 SVG 属性提供 Lua 友好的 get/set 转换：

```lua
SVGElementAttribute = {
    svg = {
        viewBox = { get = fn, set = fn }  -- "x y w h" ↔ {x, y, w, h}
    },
    default = {
        fill = { get = svgGetColor, set = svgSetColor },
        stroke = { get = svgGetColor, set = svgSetColor },
        ["stroke-width"] = { get = svgGetCoordinate },
        ["xlink:href"] = { get = svgGetHRef, set = svgSetHRef },
    },
    polygon = {
        points = { get = svgGetPoints, set = svgSetPoints }
    },
    polyline = {
        points = { get = svgGetPoints, set = svgSetPoints }
    },
    path = {
        d = { get = svgGetPath, set = svgSetPath }
    },
}
```

属性值转换方向：
- **Set 方向**: Lua 原生值 → SVG 字符串 (如 `{255,0,0}` → `"#ff0000"`)
- **Get 方向**: SVG 字符串 → Lua 原生值 (如 `"#ff0000"` → `{255,0,0}`)

---

## SVG 工具函数

### 颜色工具

| 函数 | 说明 |
|------|------|
| `svgGetColor(value, retType)` | 解析颜色: `"raw"` / `"rgb"` / `"number"` |
| `svgSetColor(...)` | 设置颜色: 数字 → `#RRGGBB`, 三参数 → `#RRGGBB` |

### 坐标工具

| 函数 | 说明 |
|------|------|
| `svgGetCoordinate(value, retType)` | 从坐标字符串提取数字 |
| `svgSetPoints(...)` | 点集格式化: 坐标对 → `"x1,y1 x2,y2 ..."` |
| `svgGetPoints(value, retType)` | 点集解析: 字符串 → `{x1, y1, x2, y2, ...}` |

### 路径工具

| 函数 | 说明 |
|------|------|
| `svgSetPath(path)` | 路径格式化: path 表 → SVG 路径字符串 |
| `svgGetPath(value, retType)` | 路径解析: SVG 路径字符串 → 结构化表 `{ {cmd, params...}, ... }` |

支持的路径命令: `m/l/h/v/c/s/q/t/a/z` (大小写均支持)

### 引用工具

| 函数 | 说明 |
|------|------|
| `svgSetHRef(ref)` | 确保以 `#` 开头 |
| `svgGetHRef(value, retType)` | 去除 `#` 前缀 |

### 样式工具

| 函数 | 说明 |
|------|------|
| `svgToStyle(t)` | Lua 表 → `"key:value;key:value;..."` |
| `svgFromStyle(s)` | CSS 字符串 → Lua 表 |

---

## 内部数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxsvg"` | 插件标识 |
| `svgDocument` | xml-node | (创建时获取) | SVG 的 XML Document |
| `svgDocumentUpdate` | bool | `false` | 是否有待应用的文档更新 |

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | SVG 元素创建时 |

---

## 使用示例

```lua
-- 创建 SVG
local svg = dgsCreateSVG(400, 300, "images/icon.svg")

-- 在 Image 中显示
local img = dgsCreateImage(100, 100, 400, 300, svg, false)

-- 获取 SVG 文档
local doc = dgsSVGGetDocument(svg)

-- 创建图形元素
local rect = dgsSVGCreateNode(doc, "rect", 10, 10, 100, 50)
local circle = dgsSVGCreateNode(doc, "circle", 200, 150, 40)
local line = dgsSVGCreateNode(doc, "line", 50, 50, 350, 250)
local pathNode = dgsSVGCreateNode(doc, "path", "M 10 10 L 100 100 L 200 50 Z")
local text = dgsSVGCreateNode(doc, "text", "Hello SVG", 150, 200)

-- 设置属性 (使用转换系统)
dgsSVGNodeSetAttribute(rect, "fill", 0xFF0000)  -- 数字色值 → "#ff0000"
dgsSVGNodeSetAttribute(rect, "stroke", 0x00FF00)
dgsSVGNodeSetAttribute(rect, "stroke-width", 2)

-- 批量设置
dgsSVGNodeSetAttributes(circle, {
    fill = {255, 0, 0},    -- RGB 表 → "#ff0000"
    stroke = "#0000ff",
    ["stroke-width"] = 3,
})

-- 设置样式
dgsSVGNodeSetElementStyle(rect, {fill = "blue", opacity = "0.5"})
local style = dgsSVGNodeGetElementStyle(rect)  -- {fill="blue", opacity="0.5"}

-- 创建编组和使用
local defs = dgsSVGCreateNode(doc, "defs")
local g = dgsSVGCreateNode(defs, "g", "myGroup")
dgsSVGCreateNode(g, "circle", 0, 0, 20)
local use1 = dgsSVGCreateNode(doc, "use", "myGroup", 100, 100)

-- 创建多边形
local polygon = dgsSVGCreateNode(doc, "polygon", 100, 50, 150, 150, 50, 150)

-- 获取原始 XML
local rawXML = dgsSVGGetRawDocument(svg)

-- 修改尺寸
dgsSVGSetSize(svg, 800, 600)

-- 删除节点
dgsSVGDestroyNode(rect)

-- 复制节点
dgsSVGCopyNodeContent(circle, xmlCreateChild(doc, "g"))
```

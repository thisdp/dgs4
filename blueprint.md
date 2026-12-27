基础提示开始[[
"使用中文，并且在后续修改GEMINI.md的时候不要删除基础提示的任何内容。我正在Multi Theft Auto San Andreas重新编写DGS，以下是这是DGS4的设计蓝图及提示，在构建的过程中，请及时总结并更新GEMINI.md文件，以便长期记忆，防止遗忘我们的初心和目标。"。请不要简化上一次蓝图的细节，我更希望细节能够不断增加，除非对蓝图进行重构。
基础提示结束]]

# DGS4 核心架构与设计蓝图 (阶段性快照)

**核心理念：追求极致的性能、控制力与架构纯粹性。**

DGS4将构建在一个完全独立的、三位一体的系统之上。渲染、更新和事件处理将共享同一套核心数据结构和遍历逻辑，并辅以一个可选的、强大的分层缓存系统来优化显存，彻底脱离MTA原生的Element和Event系统，以实现最大化的性能和灵活性。

---

### 1. 核心架构：GUI树 (`gRenderTree`)

所有DGS元素都以树形结构进行组织，这是整个系统的基石。

*   **数据结构**:
    *   `gRenderRoots`: 一个存放所有顶级元素（窗口等）的有序数组，决定了顶层窗口的渲染顺序。
    *   每个元素节点包含 `parent` 引用和 `children` 有序数组，`children` 的顺序定义了兄弟节点间的渲染和事件优先级。
    *   每个元素拥有 `dt.rotation` (默认为0) 和 `dt.rotationCenter` (旋转和缩放中心，默认为0.5, 0.5，相对值) 属性。

---

### 2. 渲染系统：深度优先遍历

*   **遍历方式**: 渲染器从 `gRenderRoots` 开始，对GUI树进行深度优先遍历。
*   **渲染顺序**: 采用 **父节点 -> 子节点** 的顺序。父元素（如背景）先被绘制，然后递归绘制其子元素。
*   **实现**: 在 `dgsRender` 函数中，一个递归的 `drawRecursive(element)` 函数将负责执行此遍历和调用每个元素的 `:render()` 方法，该方法会使用 `dt.rotation` 属性。

---

### 3. 更新系统：级联“脏”标记 (CPU性能核心)

*   **目标**: 最小化CPU计算，实现“无操作，无开销”。
*   **机制**:
    *   **数据结构**: 每个元素拥有 `dt.isDirty` 标志和 `dt.cache` 表。
    *   **级联标记**: 当一个元素的属性改变时，它自身及其所有子孙节点都会被递归地标记为“脏”。
    *   **`gDirtyList`**: 所有“脏”元素被添加到一个独立的 `gDirtyList` 中，以便在更新阶段进行高效处理。
    *   **更新阶段**: 在渲染前，系统只遍历 `gDirtyList`，调用元素的 `:update()` 方法来重新计算缓存（如绝对坐标、旋转后的矩阵等）。

---

### 4. 事件系统：纯净的坐标分发机制

DGS将实现一套完全独立的事件系统，其核心是强大且可扩展的命中测试机制。

*   **核心数据结构**: `gHoveredElement`, `gFocusedElement`, `gClickCandidates`, `gMultiClickState`, `element.dt.eventListeners`。
*   **事件分发器 (`dgsProcessEvents`)**: 采用与渲染器同步的 **正向遍历、持续覆盖** 方案，调用每个元素的 `:isHit(mouseX, mouseY)` 方法来确定 `gHoveredElement`。
*   **后续处理**: 根据 `gHoveredElement` 的变化和按键状态，精确分发各类鼠标和键盘事件。

#### 4.1 命中测试 (`isHit`) 核心逻辑

`isHit` 是连接屏幕输入和GUI元素的桥梁，其设计必须同时支持旋转和自定义形状。

1.  **坐标系转换 (Screen to Local Space)**:
    *   `isHit(mouseX, mouseY)` 函数的第一步，永远是执行坐标转换，将屏幕坐标 `(mouseX, mouseY)` 转换为该元素的 **局部坐标 `(localX, localY)`**。
    *   此转换通过平移和逆向旋转实现，从而完全抵消元素 `dt.rotation` 属性在命中测试阶段的影响。

2.  **统一的命中模式**:
    *   在获得局部坐标后，系统通过检查 `dt.hitFunction` 的存在来决定测试逻辑：
        *   **如果 `dt.hitFunction` 为 `nil` (默认情况)**: 系统执行标准的 **矩形** 检测。 `(-width/2 <= localX <= width/2)`
        *   **如果 `dt.hitFunction` 是一个函数**: 系统调用 `dt.hitFunction(element, localX, localY)`，并使用其返回的布尔值 (`true`/`false`) 作为命中结果。这为开发者实现任意自定义形状（圆形、多边形等）提供了最直接和强大的接口。

---

### 5. 显存优化策略：分层RenderTarget缓存 (GPU性能与显存核心)

这是一个在核心系统之上的高级优化层，旨在解决高频绘制（如文本）的性能开销和显存占用问题。

#### 第二层：独立RenderTarget缓存

*   **目标**: 将渲染开销大的静态内容（如文本、复杂矢量图形）的GPU负载降至最低。
*   **机制**:
    1.  **识别**: 识别内容不经常变化的“静态”元素。
    2.  **烘焙**: 为其创建独立的 `dxCreateRenderTarget`，将视觉内容一次性“烘焙”到这个纹理上。
    3.  **渲染切换**: 后续渲染从此转为低开销的 `dxDrawImage`，极大提升GPU性能。
    4.  **缓存失效**: 当元素内容变化时，销毁并重建RenderTarget。

#### 第三层：共享RenderTarget图集缓存

*   **目标**: 解决第二层缓存可能导致的显存占用过高的问题，尤其是在大量静态元素存在的场景。
*   **机制**:
    1.  **图集创建**: 系统预先创建少量大尺寸的共享RenderTarget，作为"纹理图集"(Texture Atlas)。
    2.  **缓存合并**: 当一个"第二层"的独立RenderTarget长时间未发生变化，系统会将其内容绘制到共享图集的一个空闲区域中。
    3.  **资源回收**: 成功合并后，原有的独立小RenderTarget被销毁，释放其占用的显存。元素的数据结构中会记录它在图集中的UV坐标。
    4.  **图集渲染**: 之后渲染该元素时，系统使用 `dxDrawImageSection` 从共享图集中精确地切出它的图像进行绘制。
*   **效果**: 在保持GPU性能优势的同时，用少量的大纹理替换海量的小纹理，大幅减少总显存占用和GPU的纹理切换开销。

---

### 6. 样式系统：CSS-like 样式引擎

DGS4 将引入一套强大的样式系统，灵感来源于 CSS，旨在实现样式与结构的分离，提供灵活的样式复用和级联能力。

#### 6.1 核心设计理念

*   **关注点分离**: 样式定义与元素结构分离，便于维护和复用。
*   **级联与继承**: 支持样式继承，子元素可继承父元素的样式属性。
*   **选择器系统**: 提供灵活的元素匹配机制。
*   **动态样式**: 支持伪类（如 `:hover`, `:focus`, `:active`）和媒体查询。

#### 6.2 样式属性定义

每个 DGS 元素将支持以下类别的样式属性：

##### 6.2.1 盒模型 (Box Model)
```lua
-- 尺寸
width = number | "auto" | "100%"          -- 宽度
height = number | "auto" | "100%"         -- 高度
minWidth = number                          -- 最小宽度
maxWidth = number                          -- 最大宽度
minHeight = number                         -- 最小高度
maxHeight = number                         -- 最大高度

-- 边距
margin = number | {top, right, bottom, left}  -- 外边距
padding = number | {top, right, bottom, left} -- 内边距

-- 边框
borderWidth = number                       -- 边框宽度
borderColor = color                        -- 边框颜色
borderRadius = number | {tl, tr, br, bl}  -- 圆角半径
borderStyle = "solid" | "dashed" | "none" -- 边框样式
```

##### 6.2.2 布局 (Layout)
```lua
-- 定位
position = "static" | "relative" | "absolute" | "fixed"
top = number | "auto"
right = number | "auto"
bottom = number | "auto"
left = number | "auto"

-- 弹性布局 (Flexbox)
display = "block" | "flex" | "inline" | "none"
flexDirection = "row" | "column" | "row-reverse" | "column-reverse"
flexWrap = "nowrap" | "wrap" | "wrap-reverse"
justifyContent = "flex-start" | "flex-end" | "center" | "space-between" | "space-around"
alignItems = "flex-start" | "flex-end" | "center" | "stretch" | "baseline"
alignContent = "flex-start" | "flex-end" | "center" | "stretch"
flexGrow = number
flexShrink = number
flexBasis = number | "auto"
order = number

-- 层级
zIndex = number
```

##### 6.2.3 外观 (Appearance)
```lua
-- 背景
backgroundColor = color | "transparent"
backgroundImage = texture | "none"
backgroundSize = "auto" | "cover" | "contain" | {width, height}
backgroundPosition = "center" | {x, y}
backgroundRepeat = "repeat" | "no-repeat" | "repeat-x" | "repeat-y"
backgroundGradient = {type, colors, angle}  -- 渐变背景

-- 阴影
boxShadow = {offsetX, offsetY, blurRadius, spreadRadius, color}
textShadow = {offsetX, offsetY, blurRadius, color}

-- 透明度
opacity = number (0.0 - 1.0)
```

##### 6.2.4 文本 (Typography)
```lua
-- 字体
fontFamily = string | {"font1", "font2", "fallback"}
fontSize = number
fontWeight = "normal" | "bold" | number (100-900)
fontStyle = "normal" | "italic"

-- 文本
color = color
textAlign = "left" | "center" | "right" | "justify"
textDecoration = "none" | "underline" | "line-through"
textTransform = "none" | "uppercase" | "lowercase" | "capitalize"
lineHeight = number | "normal"
letterSpacing = number
wordSpacing = number
wordBreak = "normal" | "break-all" | "break-word"

-- 文本溢出
textOverflow = "clip" | "ellipsis"
whiteSpace = "normal" | "nowrap" | "pre" | "pre-wrap"
```

##### 6.2.5 变换 (Transform)
```lua
-- 变换
transform = {
    translate = {x, y},
    rotate = number,           -- 角度
    scale = {x, y} | number,   -- 缩放
    skew = {x, y}              -- 倾斜
}
transformOrigin = {x, y}       -- 变换原点 (相对值 0-1)
```

##### 6.2.6 过渡与动画 (Transition & Animation)
```lua
-- 过渡
transition = {
    property = "all" | string,
    duration = number,         -- 毫秒
    timingFunction = "linear" | "ease" | "ease-in" | "ease-out" | "ease-in-out" | bezier,
    delay = number             -- 毫秒
}

-- 动画
animation = {
    name = string,
    duration = number,
    timingFunction = string,
    delay = number,
    iterationCount = number | "infinite",
    direction = "normal" | "reverse" | "alternate" | "alternate-reverse",
    fillMode = "none" | "forwards" | "backwards" | "both",
    playState = "running" | "paused"
}

-- 关键帧定义
keyframes = {
    ["0%"] = {opacity = 0},
    ["100%"] = {opacity = 1}
}
```

#### 6.3 选择器系统

##### 6.3.1 基础选择器
```lua
-- 类型选择器 (元素类型)
["dgs-button"] = { ... }

-- 类选择器 (自定义类名)
[".primary"] = { ... }
[".button-large"] = { ... }

-- ID选择器 (元素唯一ID)
["#main-menu"] = { ... }

-- 属性选择器
["[disabled]"] = { ... }
["[data-type='menu']"] = { ... }
```

##### 6.3.2 组合选择器
```lua
-- 后代选择器 (空格)
["dgs-window dgs-button"] = { ... }

-- 子选择器 (>)
["dgs-window > dgs-button"] = { ... }

-- 相邻兄弟选择器 (+)
["dgs-button + dgs-button"] = { ... }

-- 通用兄弟选择器 (~)
["dgs-button ~ dgs-button"] = { ... }

-- 分组选择器 (,)
["dgs-button, dgs-checkbox"] = { ... }
```

##### 6.3.3 伪类选择器
```lua
-- 交互状态
[":hover"] = { ... }           -- 鼠标悬停
[":active"] = { ... }          -- 鼠标按下
[":focus"] = { ... }           -- 获得焦点
[":focus-within"] = { ... }    -- 子元素获得焦点

-- 结构伪类
[":first-child"] = { ... }
[":last-child"] = { ... }
[":nth-child(n)"] = { ... }
[":nth-of-type(n)"] = { ... }

-- 状态伪类
[":disabled"] = { ... }
[":enabled"] = { ... }
[":checked"] = { ... }
[":empty"] = { ... }
```

#### 6.4 样式定义方式

##### 6.4.1 全局样式表
```lua
-- 定义全局样式表
dgs.stylesheet = {
    ["dgs-button"] = {
        backgroundColor = tocolor(60, 60, 60),
        color = tocolor(255, 255, 255),
        padding = {10, 20, 10, 20},
        borderRadius = 5,
        transition = {property = "backgroundColor", duration = 200}
    },
    ["dgs-button:hover"] = {
        backgroundColor = tocolor(80, 80, 80)
    },
    ["dgs-button:active"] = {
        backgroundColor = tocolor(40, 40, 40)
    },
    [".primary"] = {
        backgroundColor = tocolor(0, 120, 215)
    },
    [".primary:hover"] = {
        backgroundColor = tocolor(0, 140, 240)
    }
}
```

##### 6.4.2 内联样式
```lua
-- 直接在元素上设置样式
local button = dgsCreateButton(100, 100, 200, 40, "Click Me")
button:setStyle({
    backgroundColor = tocolor(0, 120, 215),
    color = tocolor(255, 255, 255),
    borderRadius = 8
})
```

##### 6.4.3 样式类
```lua
-- 为元素添加/移除样式类
button:addClass("primary")
button:removeClass("primary")
button:toggleClass("active")
button:hasClass("primary")  -- returns true/false
```

#### 6.5 样式计算与级联

##### 6.5.1 样式优先级 (从低到高)
1. **浏览器默认样式** → DGS 默认样式
2. **继承的样式** → 从父元素继承的可继承属性
3. **全局样式表** → 按选择器特异性排序
4. **内联样式** → 直接设置在元素上的样式
5. **!important** → 强制优先 (可选实现)

##### 6.5.2 选择器特异性计算
```
特异性 = (内联样式, ID选择器数量, 类/属性/伪类选择器数量, 类型选择器数量)

示例:
"dgs-button"                    → (0, 0, 0, 1) = 0,0,0,1
".primary"                      → (0, 0, 1, 0) = 0,0,1,0
"#main-menu"                    → (0, 1, 0, 0) = 0,1,0,0
"dgs-window .button.primary"    → (0, 0, 2, 1) = 0,0,2,1
内联样式                         → (1, 0, 0, 0) = 1,0,0,0
```

##### 6.5.3 样式继承
```lua
-- 可继承属性列表
inheritableProperties = {
    "color", "fontFamily", "fontSize", "fontWeight", "fontStyle",
    "lineHeight", "letterSpacing", "wordSpacing", "textAlign",
    "textTransform", "visibility", "opacity", "cursor"
}

-- 继承计算
function calculateComputedStyles(element)
    local computed = {}
    
    -- 1. 从父元素继承可继承属性
    if element.parent then
        local parentStyles = element.parent.dt.computedStyles
        for _, prop in ipairs(inheritableProperties) do
            computed[prop] = parentStyles[prop]
        end
    end
    
    -- 2. 应用全局样式表 (按特异性排序)
    local matchingRules = findMatchingRules(element)
    table.sort(matchingRules, compareSpecificity)
    for _, rule in ipairs(matchingRules) do
        mergeStyles(computed, rule.styles)
    end
    
    -- 3. 应用内联样式
    if element.dt.inlineStyles then
        mergeStyles(computed, element.dt.inlineStyles)
    end
    
    element.dt.computedStyles = computed
end
```

#### 6.6 样式系统数据结构

##### 6.6.1 元素样式数据
```lua
element.dt = {
    -- 样式相关
    styleClass = {"button", "primary"},    -- 样式类列表
    inlineStyles = {...},                   -- 内联样式
    computedStyles = {...},                 -- 计算后的最终样式
    pseudoStates = {                        -- 伪类状态
        hover = false,
        active = false,
        focus = false,
        disabled = false
    },
    
    -- 样式缓存
    styleCacheValid = false,                -- 样式缓存是否有效
    styleCache = {...}                      -- 样式计算缓存
}
```

##### 6.6.2 全局样式管理器
```lua
gStyleManager = {
    stylesheets = {},                       -- 样式表列表
    rules = {},                             -- 解析后的规则
    keyframes = {},                         -- 关键帧动画定义
    
    -- 方法
    addStylesheet = function(self, stylesheet) end,
    removeStylesheet = function(self, id) end,
    findMatchingRules = function(self, element) end,
    calculateSpecificity = function(self, selector) end,
    invalidateCache = function(self, element) end
}
```

#### 6.7 样式更新机制

*   **样式失效**: 当元素状态变化（如 hover）、样式类变化、或父元素样式变化时，标记样式缓存失效。
*   **惰性计算**: 样式在需要时（渲染前）才进行计算，避免不必要的计算开销。
*   **批量更新**: 对于多个元素的样式变化，进行批量处理，减少重绘次数。

#### 6.8 与现有系统的集成

*   **渲染系统**: 渲染器使用 `computedStyles` 进行绘制。
*   **更新系统**: 样式变化触发 `isDirty` 标记，纳入脏列表更新流程。
*   **事件系统**: 事件处理器更新伪类状态（hover, active, focus）。
*   **动画系统**: 过渡和动画作为样式系统的一部分，由专门的动画管理器驱动。

---

### 7. 旧版DGS分析与兼容层设计

#### 7.1 旧版DGS架构分析

##### 7.1.1 核心渲染系统 (client.lua)

旧版DGS采用基于MTA Element系统的渲染架构：

*   **渲染入口**: `dgsCoreRender()` 作为主渲染函数，绑定到 `onClientRender` 事件
*   **渲染分层**: 使用三个层级表管理元素
    *   `BottomRootTable` - 底层元素
    *   `CenterRootTable` - 中层元素（默认）
    *   `TopRootTable` - 顶层元素
*   **3D元素支持**: `dgsWorld3DTable` 和 `dgsScreen3DTable` 用于3D界面元素
*   **后端渲染**: `BackEndTable` 用于需要特殊处理的插件元素

##### 7.1.2 元素数据结构

```lua
dgsElementData[element] = {
    -- 基础属性
    visible = true,
    visibleInherited = true,
    enabled = true,
    enabledInherited = true,
    alpha = 1,
    
    -- 位置与尺寸
    absPos = {x, y},      -- 绝对位置
    absSize = {w, h},     -- 绝对尺寸
    rltPos = {x, y},      -- 相对位置
    rltSize = {w, h},     -- 相对尺寸
    relative = {bool, bool}, -- 位置/尺寸是否相对
    
    -- 层级关系
    parent = element,
    children = {},
    
    -- 渲染属性
    postGUI = bool,
    blendMode = string,
    PixelInt = bool,      -- 像素对齐
    
    -- 样式相关
    disabledColor = color,
    disabledColorPercent = number,
    
    -- 调试
    debugData = {},
    debugTrace = {file, line}
}
```

##### 7.1.3 事件系统

旧版DGS实现了完整的事件冒泡机制：

*   **鼠标事件**: `onDgsMouseClick`, `onDgsMouseEnter`, `onDgsMouseLeave`, `onDgsMouseMove`, `onDgsMouseWheel`, `onDgsMouseDoubleClick`
*   **键盘事件**: `onDgsKey`, `onDgsCharacter`
*   **焦点事件**: `onDgsFocus`, `onDgsBlur`
*   **拖拽事件**: `onDgsDrag`, `onDgsDrop`
*   **元素事件**: `onDgsCreate`, `onDgsDestroy`, `onDgsRender`

##### 7.1.4 鼠标状态管理

```lua
MouseData = {
    focused = element,        -- 当前焦点元素
    entered = element,        -- 鼠标悬停元素
    hit = element,            -- 命中元素
    click = {
        left = element,
        right = element,
        middle = element
    },
    cursorPos = {[0]=bool, x, y},
    cursorPosScr = {[0]=bool, x, y},
    cursorPosWld = {[0]=bool, x, y},
    cursorPos3D = {[0]=bool, x, y, z}
}
```

##### 7.1.5 属性注册系统

旧版DGS使用属性注册机制定义元素行为：

```lua
dgsRegisterType("dgs-dxbutton", "dgsBasic", "dgsType2D")
dgsRegisterProperties("dgs-dxbutton", {
    alignment = {{PArg.String, PArg.String}},
    color = {{PArg.Color, PArg.Color, PArg.Color}},
    textColor = {PArg.Color, {PArg.Color, PArg.Color, PArg.Color}},
    -- ... 更多属性
})
```

#### 7.2 旧版元素类型清单

##### 7.2.1 基础控件
| 元素类型 | 描述 | 创建函数 |
|---------|------|---------|
| `dgs-dxbutton` | 按钮 | `dgsCreateButton()` |
| `dgs-dxlabel` | 文本标签 | `dgsCreateLabel()` |
| `dgs-dximage` | 图像 | `dgsCreateImage()` |
| `dgs-dxedit` | 单行输入框 | `dgsCreateEdit()` |
| `dgs-dxmemo` | 多行文本框 | `dgsCreateMemo()` |
| `dgs-dxcheckbox` | 复选框 | `dgsCreateCheckBox()` |
| `dgs-dxradiobutton` | 单选按钮 | `dgsCreateRadioButton()` |
| `dgs-dxprogressbar` | 进度条 | `dgsCreateProgressBar()` |

##### 7.2.2 容器控件
| 元素类型 | 描述 | 创建函数 |
|---------|------|---------|
| `dgs-dxwindow` | 窗口 | `dgsCreateWindow()` |
| `dgs-dxscrollpane` | 滚动面板 | `dgsCreateScrollPane()` |
| `dgs-dxtabpanel` | 选项卡面板 | `dgsCreateTabPanel()` |
| `dgs-dxtab` | 选项卡 | `dgsCreateTab()` |

##### 7.2.3 复杂控件
| 元素类型 | 描述 | 创建函数 |
|---------|------|---------|
| `dgs-dxgridlist` | 网格列表 | `dgsCreateGridList()` |
| `dgs-dxcombobox` | 下拉框 | `dgsCreateComboBox()` |
| `dgs-dxscrollbar` | 滚动条 | `dgsCreateScrollBar()` |
| `dgs-dxmenu` | 菜单 | `dgsCreateMenu()` |
| `dgs-dxselector` | 选择器 | `dgsCreateSelector()` |
| `dgs-dxswitchbutton` | 开关按钮 | `dgsCreateSwitchButton()` |

##### 7.2.4 3D元素
| 元素类型 | 描述 | 创建函数 |
|---------|------|---------|
| `dgs-dx3dimage` | 3D图像 | `dgsCreate3DImage()` |
| `dgs-dx3dtext` | 3D文本 | `dgsCreate3DText()` |
| `dgs-dx3dinterface` | 3D界面 | `dgsCreate3DInterface()` |
| `dgs-dx3dline` | 3D线条 | `dgsCreate3DLine()` |

##### 7.2.5 特殊元素
| 元素类型 | 描述 | 创建函数 |
|---------|------|---------|
| `dgs-dxbrowser` | 浏览器 | `dgsCreateBrowser()` |
| `dgs-dxdetectarea` | 检测区域 | `dgsCreateDetectArea()` |
| `dgs-dxline` | 线条 | `dgsCreateLine()` |
| `dgs-dxeffectview` | 特效视图 | `dgsCreateEffectView()` |
| `dgs-dxscalepane` | 缩放面板 | `dgsCreateScalePane()` |

#### 7.3 兼容层设计

##### 7.3.1 设计目标

1. **API兼容**: 保持与旧版DGS API的完全兼容
2. **渐进迁移**: 允许逐步迁移到新架构
3. **性能优化**: 在兼容层下仍能享受新架构的性能优势
4. **向后兼容**: 支持旧版资源无需修改即可运行

##### 7.3.2 兼容层架构

```
┌─────────────────────────────────────────────────────────────┐
│                    旧版 DGS API 层                           │
│  dgsCreateButton, dgsSetText, dgsSetProperty, etc.          │
├─────────────────────────────────────────────────────────────┤
│                    适配器层 (Adapter)                        │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐            │
│  │ API适配器   │ │ 属性映射器  │ │ 事件转换器  │            │
│  └─────────────┘ └─────────────┘ └─────────────┘            │
├─────────────────────────────────────────────────────────────┤
│                    DGS4 核心层                               │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐            │
│  │ 渲染系统    │ │ 事件系统    │ │ 样式系统    │            │
│  └─────────────┘ └─────────────┘ └─────────────┘            │
└─────────────────────────────────────────────────────────────┘
```

##### 7.3.3 API适配器实现

```lua
-- 兼容层命名空间
local DGSCompat = {}

-- 元素类型映射
DGSCompat.typeMapping = {
    ["dgs-dxbutton"] = "DGSButton",
    ["dgs-dxlabel"] = "DGSLabel",
    ["dgs-dxwindow"] = "DGSWindow",
    ["dgs-dxedit"] = "DGSEdit",
    -- ... 更多映射
}

-- 属性名映射
DGSCompat.propertyMapping = {
    absPos = "position",
    absSize = "size",
    textColor = "color",
    -- ... 更多映射
}

-- 创建函数适配
function dgsCreateButton(x, y, w, h, text, relative, parent, ...)
    -- 转换为DGS4 API
    local button = DGSButton:new({
        x = x,
        y = y,
        width = w,
        height = h,
        text = text,
        parent = parent
    })
    
    -- 存储兼容层数据
    DGSCompat.wrapElement(button, "dgs-dxbutton")
    
    return button
end

-- 属性设置适配
function dgsSetProperty(element, property, value)
    local compat = DGSCompat.getCompatData(element)
    if compat then
        -- 转换属性名
        local newProperty = DGSCompat.propertyMapping[property] or property
        -- 调用新API
        element:setProperty(newProperty, value)
    end
end
```

##### 7.3.4 事件转换器

```lua
-- 事件名映射
DGSCompat.eventMapping = {
    ["onDgsMouseClick"] = "onClick",
    ["onDgsMouseEnter"] = "onMouseEnter",
    ["onDgsMouseLeave"] = "onMouseLeave",
    ["onDgsFocus"] = "onFocus",
    ["onDgsBlur"] = "onBlur",
    -- ... 更多映射
}

-- 事件处理适配
function dgsAddEventHandler(event, element, handler, ...)
    local newEvent = DGSCompat.eventMapping[event] or event
    -- 转换为DGS4事件系统
    element:addEventListener(newEvent, handler, ...)
end
```

##### 7.3.5 GUI兼容层 (G2D)

旧版DGS提供了GUI到DGS的兼容层，新版需要保持支持：

```lua
-- GUI函数映射到DGS4
local guiToDGS4Mapping = {
    guiCreateButton = dgsCreateButton,
    guiCreateWindow = dgsCreateWindow,
    guiCreateEdit = dgsCreateEdit,
    guiSetText = dgsSetText,
    guiGetText = dgsGetText,
    -- ... 更多映射
}

-- 索引偏移修正 (GUI从0开始，DGS从1开始)
function DGSCompat.adjustGridListIndex(index, isGUI)
    if isGUI then
        return index + 1  -- GUI -> DGS
    else
        return index - 1  -- DGS -> GUI
    end
end
```

#### 7.4 迁移策略

##### 7.4.1 阶段一：核心兼容层

1. 实现基础元素适配器 (Button, Label, Window, Edit)
2. 实现属性系统映射
3. 实现基础事件转换
4. 测试旧版资源运行

##### 7.4.2 阶段二：完整兼容层

1. 实现所有元素类型适配器
2. 实现完整属性映射
3. 实现所有事件转换
4. 实现GUI兼容层

##### 7.4.3 阶段三：优化与增强

1. 性能优化：减少适配层开销
2. 功能增强：支持新特性
3. 文档完善：迁移指南
4. 弃用警告：提示使用新API

#### 7.5 兼容层数据结构

```lua
-- 元素兼容数据
DGSCompat.elementData = {
    [element] = {
        legacyType = "dgs-dxbutton",    -- 旧版类型名
        legacyProperties = {},           -- 旧版属性缓存
        legacyEventHandlers = {},        -- 旧版事件处理器
        isCompatElement = true,          -- 标记为兼容元素
        resource = resourceRoot          -- 所属资源
    }
}

-- 全局兼容状态
DGSCompat.state = {
    enabled = true,                      -- 兼容层是否启用
    warnDeprecated = true,               -- 是否警告弃用API
    performanceMode = "balanced"         -- 性能模式: balanced/compat/optimized
}
```

---

### 9. 元素系统架构决策：MTA Element vs 纯Lua对象

#### 9.1 问题背景

在DGS4的设计过程中，一个核心架构决策是：**是否使用MTA原生的Element系统？**

这个问题涉及：
- 性能（创建/销毁速度）
- 内存占用
- 事件系统设计
- 与MTA生态的兼容性
- 开发者体验

#### 9.2 两种方案对比

##### 9.2.1 MTA Element系统

**优点**：
- 原生支持，与MTA生态完美兼容
- 自动生命周期管理（资源卸载时自动销毁）
- 支持MTA原生事件系统
- 可使用MTA调试工具（`/showlight`等）
- 跨资源通信简单

**缺点**：
- 创建/销毁速度较慢（涉及C++层调用）
- 内存占用较高
- 每个Element都有固定的开销
- 大量创建时性能下降明显

##### 9.2.2 纯Lua对象系统

**优点**：
- 创建/销毁速度极快（纯Lua表操作）
- 内存占用低
- 完全可控的数据结构
- 可针对GUI场景优化

**缺点**：
- 需要自己实现事件系统
- 需要手动管理生命周期
- 跨资源通信需要额外处理
- 无法使用MTA原生调试工具

#### 9.3 JavaScript DOM的启示

JavaScript的DOM系统与MTA Element系统类似：

```
传统DOM操作（慢）          React/Vue方案（快）
─────────────────         ──────────────────
每次操作真实DOM     vs     虚拟DOM + 按需更新
直接操作Element     vs     纯JS对象 + 差异更新
```

**关键洞察**：React/Vue通过使用纯JS对象（虚拟DOM）来避免直接操作真实DOM，只在必要时才更新真实DOM。这证明了"延迟创建"策略的有效性。

#### 9.4 DGS4的解决方案：统一MTA Element架构

经过权衡，DGS4决定**每个元素都创建MTA Element**，而不是按需创建。

```
┌─────────────────────────────────────────────────────────────┐
│                    DGS4 统一元素架构                         │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────────────────────────────────────────────┐       │
│  │              dgsInstance (Lua对象)               │       │
│  │                                                  │       │
│  │  ┌────────────────┐    ┌────────────────┐       │       │
│  │  │  Lua数据层     │    │  MTA Element   │       │       │
│  │  │  (dt, cache)   │◄──►│  (gElement)    │       │       │
│  │  │                │    │                │       │       │
│  │  │  - 属性数据    │    │  - 事件系统    │       │       │
│  │  │  - 渲染缓存    │    │  - 跨资源引用  │       │       │
│  │  │  - 状态管理    │    │  - 调试工具    │       │       │
│  │  └────────────────┘    └────────────────┘       │       │
│  │                                                  │       │
│  │  创建时：同时创建Lua对象和MTA Element            │       │
│  │  销毁时：同时销毁两者                            │       │
│  └──────────────────────────────────────────────────┘       │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

#### 9.5 为什么选择统一创建而非按需创建

##### 9.5.1 按需创建的问题

虽然按需创建理论上可以节省资源，但实际实现中会带来以下问题：

1. **管理代码复杂化**：
   ```lua
   -- 按需创建需要大量判断逻辑
   function someFunction(element)
       if not isElement(element[gElement]) then
           element:requestMTAElement()
       end
       -- 每个需要Element的地方都要检查
   end
   ```

2. **状态不一致风险**：
   - 某些功能假设Element存在，某些不假设
   - 容易产生"Element不存在"的bug
   - 调试困难，问题难以复现

3. **事件系统复杂化**：
   - 需要双轨事件系统
   - 事件分发逻辑变得复杂
   - 开发者需要理解两套机制

4. **代码臃肿**：
   - 大量的`if isElement(...)`检查
   - `requestMTAElement()`调用散布各处
   - 测试用例翻倍

##### 9.5.2 统一创建的优势

1. **代码简洁**：
   ```lua
   -- 统一创建，逻辑清晰
   function dgsInstance:dgsInstance(instanceType)
       self[gElement] = createElement(self[gType])  -- 直接创建
   end
   ```

2. **行为一致**：
   - 所有元素行为一致
   - 不存在"有Element"和"无Element"两种状态
   - 减少边界条件bug

3. **利用MTA原生能力**：
   - 自动生命周期管理（资源卸载自动销毁）
   - 原生事件系统
   - 调试工具支持
   - 跨资源引用

4. **开发效率**：
   - 减少条件判断代码
   - 减少测试用例
   - 降低心智负担

##### 9.5.3 性能考量

虽然MTA Element创建比纯Lua对象慢，但：

1. **GUI元素数量有限**：实际应用中，同时存在的GUI元素通常不超过几百个
2. **创建不是高频操作**：元素创建通常在界面初始化时，不是每帧操作
3. **可接受的代价**：100个元素的创建时间差异约1-2ms，对用户体验无影响

```lua
-- 实际场景测试
-- 创建100个按钮（典型UI规模）
local start = getTickCount()
for i = 1, 100 do
    local btn = dgsCreateButton(...)
end
local time = getTickCount() - start
-- 统一创建：约2-5ms
-- 按需创建（首次）：约2-5ms（差异可忽略）
```

#### 9.6 统一创建的实现

```lua
-- dgsElement.lua 核心实现
class "dgsInstance" {
    -- 初始化时直接创建MTA Element
    dgsInstance = function(self, instanceType)
        self[gUID] = gDGSInstanceIndexCounter
        gDGSInstanceIndexCounter = (gDGSInstanceIndexCounter + 1) % dgsMaxDoubleInteger
        self[gType] = instanceType or "dgs-instance"
        self[gValid] = true
        
        -- 直接创建MTA Element
        self[gElement] = createElement(self[gType])
        
        -- 其他初始化...
    end,
    
    -- 获取MTA Element（始终存在）
    getMTAElement = function(self)
        return self[gElement]
    end,
    
    -- 销毁
    destroy = function(self)
        if not self[gValid] then return false end
        self[gValid] = false
        
        -- 清理逻辑...
        
        -- 销毁MTA Element
        if isElement(self[gElement]) then
            destroyElement(self[gElement])
        end
        
        return true
    end
}
```

#### 9.7 事件系统集成

统一使用MTA事件系统，简化实现：

```lua
-- 事件注册（直接使用MTA事件）
function dgsInstance:addEventListener(eventName, handler, priority)
    if isElement(self[gElement]) then
        addEventHandler(eventName, self[gElement], handler, priority or "normal")
    end
end

-- 事件触发
function dgsInstance:triggerEvent(eventName, ...)
    if isElement(self[gElement]) then
        triggerEvent(eventName, self[gElement], ...)
    end
end

-- 事件移除
function dgsInstance:removeEventListener(eventName, handler)
    if isElement(self[gElement]) then
        removeEventHandler(eventName, self[gElement], handler)
    end
end
```

#### 9.8 架构决策总结

| 决策点 | 选择 | 理由 |
|--------|------|------|
| 元素创建策略 | 统一创建 | 代码简洁，行为一致 |
| MTA Element | 每个元素都创建 | 利用原生能力，减少管理代码 |
| 事件系统 | MTA原生事件 | 无需双轨制，直接使用 |
| 生命周期 | MTA自动管理 | 资源卸载自动销毁 |
| 性能优化 | 在渲染层优化 | 创建开销可接受，优化重点在渲染 |

**核心原则**：
1. **简洁优先**：减少条件判断和管理代码
2. **利用原生能力**：充分利用MTA Element系统
3. **行为一致**：所有元素行为统一，减少bug
4. **优化重点正确**：性能瓶颈在渲染，不在创建

### 8. Shader系统：模块化Shader组合器

#### 8.1 旧版DGS Shader系统的问题分析

##### 8.1.1 架构问题

旧版DGS的shader系统采用"一个效果一个Shader"的模式，存在以下问题：

1. **Shader实例泛滥**：
   - 圆角矩形：`dgsCreateRoundRect()` 创建一个shader
   - 模糊效果：`dgsCreateBlurBox()` 创建2个shader + 2个RenderTarget + 1个ScreenSource
   - 圆形：`dgsCreateCircle()` 创建一个shader
   - 渐变：`dgsCreateGradient()` 创建一个shader

2. **效果叠加困难**：
   ```lua
   -- 旧版：要实现"圆角+模糊"效果，需要复杂的嵌套
   local blurBox = dgsCreateBlurBox(w, h)
   local roundedRect = dgsCreateRoundRect(radius, true, color)
   dgsBlurBoxSetFilter(blurBox, roundedRect)  -- 将圆角shader作为模糊的filter
   ```
   - 每增加一个效果，就增加一次完整的渲染pass
   - 多次RenderTarget切换，GPU开销巨大
   - 效果顺序固定，难以灵活调整

3. **资源管理复杂**：
   - 每个shader效果都是独立的MTA Element
   - 需要手动管理生命周期和父子关系
   - 自动销毁机制复杂且容易出错

4. **性能问题**：
   - 多次draw call：每个shader至少一次draw
   - 多次RenderTarget切换：BlurBox需要4次RT切换
   - 显存占用高：每个效果可能需要独立的RenderTarget

##### 8.1.2 BlurBox的特殊问题

BlurBox是旧版DGS中最复杂的shader效果：

```lua
-- BlurBox的渲染流程
function dgsBlurBoxDraw(...)
    -- 1. 获取屏幕源（如果需要）
    dxUpdateScreenSource(BlurBoxGlobalScreenSource, true)
    
    -- 2. 水平模糊pass
    dxSetRenderTarget(bufferRTH, true)
    dxDrawImageSection(..., shaderH)  -- 水平模糊shader
    
    -- 3. 垂直模糊pass
    dxSetRenderTarget(bufferRTV, true)
    dxDrawImage(..., shaderV)  -- 垂直模糊shader
    
    -- 4. 应用filter（如果有）
    if filter then
        dxSetShaderValue(filter, "sourceTexture", bufferRTV)
        -- filter可能是圆角shader等
    end
    
    -- 5. 最终绘制到屏幕
    dxDrawImage(x, y, w, h, finalTexture)
end
```

问题：
- 每帧都需要完整的渲染流程
- 无法与其他效果合并
- ScreenSource更新开销大

#### 8.2 DGS4 Shader组合器架构

##### 8.2.1 核心设计理念

**"一次Pass，多种效果"** - 将多个shader效果合并到单个shader中执行。

```
┌─────────────────────────────────────────────────────────────┐
│                    DGS4 Shader Pipeline                      │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────┐    ┌──────────────┐    ┌──────────────┐       │
│  │ 效果栈   │ => │ Shader生成器 │ => │ 单一Shader   │       │
│  │          │    │              │    │              │       │
│  │ - 圆角   │    │ 组合HLSL代码 │    │ 一次Pass执行 │       │
│  │ - 模糊   │    │              │    │              │       │
│  │ - 渐变   │    │              │    │              │       │
│  │ - 阴影   │    │              │    │              │       │
│  └──────────┘    └──────────────┘    └──────────────┘       │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

##### 8.2.2 模块化Shader效果

每个shader效果被设计为独立的模块，可以动态组合：

```lua
-- 效果模块定义
DGS4ShaderEffects = {
    -- 圆角效果
    roundedRect = {
        name = "roundedRect",
        priority = 10,  -- 执行优先级
        parameters = {
            cornerRadius = {type = "float4", default = float4(0.1, 0.1, 0.1, 0.1)},
            borderSoft = {type = "float", default = 0.02}
        },
        -- HLSL代码片段
        code = [[
            float sdRoundedBox(float2 p, float2 b, float4 r) {
                // ... SDF函数
            }
        ]],
        -- 在像素着色器中应用
        apply = "alpha *= roundedRectAlpha(tex);"
    },
    
    -- 模糊效果（需要特殊处理）
    blur = {
        name = "blur",
        priority = 5,  -- 先执行模糊
        requiresRT = true,  -- 需要RenderTarget
        parameters = {
            blurRadius = {type = "float", default = 5.0},
            blurQuality = {type = "int", default = 5}
        },
        --

```lua
-- dgsImportFunction() 返回的代码字符串
-- 需要确保所有导出函数在新架构下可用

-- 导出函数列表 (部分)
local exportedFunctions = {
    -- 创建函数
    "dgsCreateButton", "dgsCreateWindow", "dgsCreateLabel",
    "dgsCreateEdit", "dgsCreateMemo", "dgsCreateCheckBox",
    "dgsCreateRadioButton", "dgsCreateProgressBar", "dgsCreateGridList",
    "dgsCreateComboBox", "dgsCreateScrollBar", "dgsCreateScrollPane",
    "dgsCreateTabPanel", "dgsCreateTab", "dgsCreateImage",
    "dgsCreateBrowser", "dgsCreate3DImage", "dgsCreate3DText",
    
    -- 属性函数
    "dgsSetProperty", "dgsGetProperty", "dgsSetData",
    "dgsSetText", "dgsGetText", "dgsSetVisible", "dgsGetVisible",
    "dgsSetEnabled", "dgsGetEnabled", "dgsSetPosition", "dgsGetPosition",
    "dgsSetSize", "dgsGetSize", "dgsSetAlpha", "dgsGetAlpha",
    
    -- 父子关系
    "dgsSetParent", "dgsGetParent", "dgsGetChildren",
    
    -- 焦点管理
    "dgsFocus", "dgsBlur", "dgsGetFocused",
    
    -- 层级管理
    "dgsBringToFront", "dgsMoveToBack",
    
    -- 事件系统
    "dgsAddEventHandler", "dgsRemoveEventHandler",
    
    -- 样式系统
    "dgsSetFont", "dgsGetFont", "dgsSetStyle",
    
    -- 工具函数
    "dgsGetMousePosition", "dgsGetScreenSize",
    "dgsGetType", "dgsIsType", "dgsGetPluginType"
}
```

##### 8.2.3 Shader组合器实现

```lua
-- shaderComposer.lua
local ShaderComposer = {}

-- 效果模块注册表
ShaderComposer.effects = {}

-- 已编译shader缓存
ShaderComposer.shaderCache = {}

-- 注册效果模块
function ShaderComposer.registerEffect(effectDef)
    ShaderComposer.effects[effectDef.name] = effectDef
end

-- 生成组合Shader
function ShaderComposer.compose(effectStack)
    -- 1. 按优先级排序效果
    table.sort(effectStack, function(a, b)
        local pa = ShaderComposer.effects[a.name].priority
        local pb = ShaderComposer.effects[b.name].priority
        return pa < pb
    end)
    
    -- 2. 检查缓存
    local cacheKey = generateCacheKey(effectStack)
    if ShaderComposer.shaderCache[cacheKey] then
        return ShaderComposer.shaderCache[cacheKey]
    end
    
    -- 3. 生成HLSL代码
    local hlsl = ShaderComposer.generateHLSL(effectStack)
    
    -- 4. 编译Shader
    local shader = dxCreateShader(hlsl)
    ShaderComposer.shaderCache[cacheKey] = shader
    
    -- 5. 设置参数
    for _, effect in ipairs(effectStack) do
        for param, value in pairs(effect.params or {}) do
            dxSetShaderValue(shader, param, value)
        end
    end
    
    return shader
end

-- 生成HLSL代码
function ShaderComposer.generateHLSL(effectStack)
    local code = {[[
        // DGS4 Auto-generated Shader
        float4 gColor = float4(1, 1, 1, 1);
        float2 gSize = float2(1, 1);
        texture gTexture;
        sampler2D gSampler = sampler_state {
            Texture = <gTexture>;
        };
    ]]}
    
    -- 添加各效果的参数和函数
    for _, effect in ipairs(effectStack) do
        local def = ShaderComposer.effects[effect.name]
        -- 参数声明
        for paramName, paramDef in pairs(def.parameters or {}) do
            table.insert(code, string.format("%s %s = %s;", 
                paramDef.type, paramName, formatDefault(paramDef.default)))
        end
        -- 函数代码
        table.insert(code, def.code)
    end
    
    -- 主像素着色器
    local pixelShader = {[[
        float4 mainPS(float2 tex : TEXCOORD0) : COLOR0 {
            float4 result = gColor;
            float alpha = 1.0;
    ]]}
    
    -- 按顺序应用效果
    for _, effect in ipairs(effectStack) do
        local def = ShaderComposer.effects[effect.name]
        if def.apply then
            table.insert(pixelShader, "    " .. def.apply)
        end
    end
    
    table.insert(pixelShader, [[
            result.a *= alpha;
            return result;
        }
    ]])
    
    table.insert(code, table.concat(pixelShader))
    table.insert(code, [[
        technique DGS4Tech {
            pass P0 {
                PixelShader = compile ps_2_a mainPS();
            }
        }
    ]])
    
    return table.concat(code, "\n")
end
```

##### 8.2.4 内置效果模块

```lua
-- 圆角矩形效果
ShaderComposer.registerEffect({
    name = "roundedRect",
    priority = 100,  -- 后执行（形状裁剪）
    parameters = {
        cornerRadius = {type = "float4", default = {0.1, 0.1, 0.1, 0.1}},
        borderSoft = {type = "float", default = 0.02}
    },
    code = [[
        float sdRoundedBox(float2 p, float2 b, float4 r) {
            r.xy = (p.x > 0.0) ? r.xy : r.zw;
            r.x = (p.y > 0.0) ? r.x : r.y;
            float2 q = abs(p) - b + r.x;
            return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
        }
        
        float getRoundedRectAlpha(float2 tex) {
            float2 p = tex - float2(0.5, 0.5);
            float d = sdRoundedBox(p, float2(0.5, 0.5), cornerRadius);
            return 1.0 - smoothstep(-borderSoft, borderSoft, d);
        }
    ]],
    apply = "alpha *= getRoundedRectAlpha(tex);"
})

-- 渐变效果
ShaderComposer.registerEffect({
    name = "gradient",
    priority = 50,  -- 中等优先级
    parameters = {
        gradientColors = {type = "float4", default = {{1,1,1,1}, {1,1,1,1}, {1,1,1,1}, {1,1,1,1}}},
        gradientType = {type = "int", default = 0},  -- 0: linear, 1: radial
        gradientAngle = {type = "float", default = 0}
    },
    code = [[
        float4 getGradientColor(float2 tex) {
            if (gradientType == 0) {
                // Linear gradient
                float2 dir = float2(cos(gradientAngle), sin(gradientAngle));
                float t = dot(tex - float2(0.5, 0.5), dir) + 0.5;
                return lerp(gradientColors[0], gradientColors[1], saturate(t));
            } else {
                // Radial gradient
                float dist = length(tex - float2(0.5, 0.5)) * 2.0;
                return lerp(gradientColors[0], gradientColors[1], saturate(dist));
            }
        }
    ]],
    apply = "result = getGradientColor(tex);"
})

-- 圆形效果
ShaderComposer.registerEffect({
    name = "circle",
    priority = 100,  -- 形状裁剪
    parameters = {
        outerRadius = {type = "float", default = 0.5},
        innerRadius = {type = "float", default = 0.2},
        circleAngle = {type = "float", default = 360},
        circleRotation = {type = "float", default = 0}
    },
    code = [[
        float getCircleAlpha(float2 tex) {
            float2 p = tex - float2(0.5, 0.5);
            float dist = length(p);
            float angle = atan2(p.y, p.x) + circleRotation;
            float angleRatio = (angle + 3.14159) / 6.28318;
            float angleMask = step(angleRatio, circleAngle / 360.0);
            
            float outerMask = 1.0 - smoothstep(outerRadius - 0.01, outerRadius, dist);
            float innerMask = smoothstep(innerRadius - 0.01, innerRadius, dist);
            
            return outerMask * innerMask * angleMask;
        }
    ]],
    apply = "alpha *= getCircleAlpha(tex);"
})
```

#### 8.3 多Pass效果处理

某些效果（如模糊）需要多个渲染Pass，需要特殊处理：

##### 8.3.1 效果分类

```lua
-- 效果类型
EffectType = {
    SinglePass = 1,    -- 单Pass效果（圆角、渐变等）
    MultiPass = 2,     -- 多Pass效果（模糊等）
    PostProcess = 3    -- 后处理效果（需要ScreenSource）
}
```

##### 8.3.2 模糊效果的特殊实现

```lua
-- 模糊效果（需要多Pass）
ShaderComposer.registerEffect({
    name = "blur",
    priority = 10,  -- 最先执行
    effectType = EffectType.MultiPass,
    requiresRT = true,
    parameters = {
        blurRadius = {type = "float", default = 5.0},
        blurQuality = {type = "int", default = 5}
    },
    
    -- 多Pass渲染函数
    render = function(self, inputTexture, width, height)
        -- 创建临时RenderTarget（或使用缓存的）
        local rtH = getTempRenderTarget(width, height)
        local rtV = getTempRenderTarget(width, height)
        
        -- 水平模糊Pass
        dxSetRenderTarget(rtH, true)
        dxDrawImage(0, 0, width, height, self.shaderH)
        
        -- 垂直模糊Pass
        dxSetRenderTarget(rtV, true)
        dxSetShaderValue(self.shaderV, "sourceTexture", rtH)
        dxDrawImage(0, 0, width, height, self.shaderV)
        
        dxSetRenderTarget()
        return rtV
    end
})
```

##### 8.3.3 效果栈渲染流程

```lua
function renderEffectStack(element, effectStack)
    local currentTexture = element.dt.sourceTexture
    local w, h = element.dt.size[1], element.dt.size[2]
    
    -- 分离单Pass和多Pass效果
    local singlePassEffects = {}
    local multiPassEffects = {}
    
    for _, effect in ipairs(effectStack) do
        local def = ShaderComposer.effects[effect.name]
        if def.effectType == EffectType.SinglePass then
            table.insert(singlePassEffects, effect)
        else
            table.insert(multiPassEffects, effect)
        end
    end
    
    -- 先执行多Pass效果
    for _, effect in ipairs(multiPassEffects) do
        local def = ShaderComposer.effects[effect.name]
        currentTexture = def:render(currentTexture, w, h)
    end
    
    -- 合并单Pass效果并执行
    if #singlePassEffects > 0 then
        local combinedShader = ShaderComposer.compose(singlePassEffects)
        dxSetShaderValue(combinedShader, "gTexture", currentTexture)
        dxDrawImage(x, y, w, h, combinedShader)
    else
        dxDrawImage(x, y, w, h, currentTexture)
    end
end
```

#### 8.4 Shader缓存与复用

##### 8.4.1 Shader缓存策略

```lua
ShaderCache = {
    -- 按效果组合缓存shader
    shaderByCombo = {},
    
    -- 按使用频率排序的LRU缓存
    lruList = {},
    maxCacheSize = 50,  -- 最大缓存shader数量
    
    -- 获取或创建shader
    getOrCreate = function(self, effectStack)
        local key = self:generateKey(effectStack)
        
        if not self.shaderByCombo[key] then
            -- 创建新shader
            local shader = ShaderComposer.compose(effectStack)
            self.shaderByCombo[key] = {
                shader = shader,
                lastUsed = getTickCount()
            }
            self:updateLRU(key)
        else
            -- 更新使用时间
            self.shaderByCombo[key].lastUsed = getTickCount()
            self:updateLRU(key)
        end
        
        -- 检查缓存大小
        self:checkCacheSize()
        
        return self.shaderByCombo[key].shader
    end,
    
    -- 生成缓存键
    generateKey = function(self, effectStack)
        local parts = {}
        for _, effect in ipairs(effectStack) do
            table.insert(parts, effect.name)
            for k, v in pairs(effect.params or {}) do
                table.insert(parts, string.format("%s=%s", k, tostring(v)))
            end
        end
        return table.concat(parts, "|")
    end
}
```

##### 8.4.2 RenderTarget池

```lua
RenderTargetPool = {
    pools = {},  -- 按尺寸分组的RT池
    
    -- 获取临时RT
    acquire = function(self, width, height)
        local key = string.format("%dx%d", width, height)
        if not self.pools[key] then
            self.pools[key] = {}
        end
        
        if #self.pools[key] > 0 then
            return table.remove(self.pools[key])
        else
            return dxCreateRenderTarget(width, height, true)
        end
    end,
    
    -- 释放RT回池
    release = function(self, rt, width, height)
        local key = string.format("%dx%d", width, height)
        if not self.pools[key] then
            self.pools[key] = {}
        end
        table.insert(self.pools[key], rt)
    end
}
```

#### 8.5 与样式系统的集成

##### 8.5.1 样式属性映射

```lua
-- 样式属性到shader效果的映射
StyleToShaderMapping = {
    borderRadius = {
        effect = "roundedRect",
        param = "cornerRadius",
        converter = function(value)
            if type(value) == "number" then
                return {value, value, value, value}
            else
                return {value[1], value[2], value[3], value[4]}
            end
        end
    },
    
    boxShadow = {
        effect = "shadow",
        params = {"offsetX", "offsetY", "blurRadius", "color"}
    },
    
    backgroundGradient = {
        effect = "gradient",
        params = {"gradientType", "gradientColors", "gradientAngle"}
    }
}
```

##### 8.5.2 元素效果栈

```lua
-- 元素的shader效果栈
element.dt.shaderEffects = {
    {
        name = "roundedRect",
        params = {
            cornerRadius = {10, 10, 10, 10},
            borderSoft = 0.02
        }
    },
    {
        name = "gradient",
        params = {
            gradientType = 0,
            gradientColors = {{1,0,0,1}, {0,0,1,1}},
            gradientAngle = 0
        }
    }
}

-- 样式变化时更新效果栈
function updateShaderEffects(element)
    local computed = element.dt.computedStyles
    local effects = {}
    
    -- 根据样式属性添加效果
    if computed.borderRadius then
        table.insert(effects, {
            name = "roundedRect",
            params = {
                cornerRadius = StyleToShaderMapping.borderRadius.converter(computed.borderRadius)
            }
        })
    end
    
    if computed.backgroundGradient then
        table.insert(effects, {
            name = "gradient",
            params = computed.backgroundGradient
        })
    end
    
    element.dt.shaderEffects = effects
    element.dt.shaderDirty = true
end
```

#### 8.6 性能优化

##### 8.6.1 批量渲染

```lua
-- 相同效果栈的元素批量渲染
function batchRenderElements(elements)
    -- 按效果栈分组
    local groups = {}
    for _, element in ipairs(elements) do
        local key = getEffectStackKey(element.dt.shaderEffects)
        if not groups[key] then
            groups[key] = {}
        end
        table.insert(groups[key], element)
    end
    
    -- 每组使用同一个shader渲染
    for key, group in pairs(groups) do
        local shader = ShaderCache:getOrCreate(group[1].dt.shaderEffects)
        for _, element in ipairs(group) do
            renderElementWithShader(element, shader)
        end
    end
end
```

##### 8.6.2 预编译常用效果组合

```lua
-- 预编译常用效果组合
local commonCombinations = {
    {"roundedRect"},
    {"roundedRect", "gradient"},
    {"circle"},
    {"blur", "roundedRect"}
}

function precompileCommonShaders()
    for _, combo in ipairs(commonCombinations) do
        local effectStack = {}
        for _, name in ipairs(combo) do
            table.insert(effectStack, {name = name, params = {}})
        end
        ShaderCache:getOrCreate(effectStack)
    end
end
```

#### 8.7 调试与工具

##### 8.7.1 Shader调试模式

```lua
-- 调试模式：显示效果边界
ShaderComposer.debugMode = false

function ShaderComposer.setDebugMode(enabled)
    ShaderComposer.debugMode = enabled
    -- 重新生成所有shader，添加调试代码
end
```

##### 8.7.2 效果预览工具

```lua
-- 效果预览窗口
function createEffectPreviewer()
    local window = dgsCreateWindow(100, 100, 400, 300, "Shader Effect Previewer")
    local preview = dgsCreateImage(10, 30, 380, 200, nil, false, window)
    
    -- 效果选择器
    local effectList = dgsCreateGridList(10, 240, 180, 50, false, window)
    -- 参数调节器
    local paramPanel = dgsCreateScrollPane(200, 240, 190, 50, false, window)
    
    -- 实时预览
    function updatePreview()
        local effects = getSelectedEffects()
        local shader = ShaderComposer.compose(effects)
        dgsImageSetImage(preview, shader)
    end
end
```

#### 8.8 自适应Pass拆分机制

##### 8.8.1 问题背景

Shader存在硬件和软件限制：
- **PS_2_0**: 96条算术指令，32条纹理指令
- **PS_2_a**: 256条算术指令，32条纹理指令  
- **PS_3_0**: 512条算术指令，无纹理指令限制

复杂效果组合（如"模糊+圆角+渐变+阴影"）可能超出指令限制，导致编译失败。

##### 8.8.2 复杂度评估系统

```lua
-- 效果复杂度定义
EffectComplexity = {
    -- 低复杂度效果（< 20条指令）
    roundedRect = {
        instructions = 15,  -- SDF计算约15条指令
        textureSamples = 0
    },
    
    -- 中等复杂度效果（20-50条指令）
    gradient = {
        instructions = 25,  -- lerp + 三角函数
        textureSamples = 0
    },
    
    circle = {
        instructions = 30,  -- atan2 + length
        textureSamples = 0
    },
    
    -- 高复杂度效果（> 50条指令）
    blur = {
        instructions = 0,  -- 需要特殊处理
        textureSamples = 10,  -- 每级模糊约10次采样
        isMultiPass = true
    },
    
    shadow = {
        instructions = 40,
        textureSamples = 5
    }
}

-- Shader限制配置
ShaderLimits = {
    ["ps_2_0"] = { maxArithmetic = 96, maxTexture = 32 },
    ["ps_2_a"] = { maxArithmetic = 256, maxTexture = 32 },
    ["ps_3_0"] = { maxArithmetic = 512, maxTexture = 512 }
}

-- 当前使用的shader模型
local currentShaderModel = "ps_2_a"

-- 计算效果栈的总复杂度
function ShaderComposer.calculateComplexity(effectStack)
    local totalArithmetic = 0
    local totalTexture = 0
    local hasMultiPass = false
    
    for _, effect in ipairs(effectStack) do
        local complexity = EffectComplexity[effect.name]
        if complexity then
            totalArithmetic = totalArithmetic + complexity.instructions
            totalTexture = totalTexture + complexity.textureSamples
            if complexity.isMultiPass then
                hasMultiPass = true
            end
        end
    end
    
    return {
        arithmetic = totalArithmetic,
        texture = totalTexture,
        hasMultiPass = hasMultiPass
    }
end

-- 检查是否需要拆分
function ShaderComposer.needsSplit(effectStack)
    local complexity = ShaderComposer.calculateComplexity(effectStack)
    local limits = ShaderLimits[currentShaderModel]
    
    -- 预留20%的安全余量
    local safetyMargin = 0.8
    
    return complexity.arithmetic > limits.maxArithmetic * safetyMargin or
           complexity.texture > limits.maxTexture * safetyMargin or
           complexity.hasMultiPass
end
```

##### 8.8.3 自适应拆分策略

```lua
-- 拆分策略
SplitStrategy = {
    -- 策略1：按效果边界拆分
    ByEffect = 1,
    
    -- 策略2：按复杂度均衡拆分
    ByComplexity = 2,
    
    -- 策略3：智能拆分（考虑效果语义）
    Smart = 3
}

-- 将效果栈拆分成多个可编译的Pass
function ShaderComposer.splitEffectStack(effectStack, strategy)
    strategy = strategy or SplitStrategy.Smart
    
    local passes = {}
    local currentPass = {}
    local currentComplexity = {arithmetic = 0, texture = 0}
    local limits = ShaderLimits[currentShaderModel]
    local safetyMargin = 0.8
    
    for _, effect in ipairs(effectStack) do
        local complexity = EffectComplexity[effect.name]
        
        -- 多Pass效果单独处理
        if complexity and complexity.isMultiPass then
            -- 先保存当前Pass
            if #currentPass > 0 then
                table.insert(passes, {
                    effects = currentPass,
                    needsRT = true
                })
                currentPass = {}
                currentComplexity = {arithmetic = 0, texture = 0}
            end
            
            -- 多Pass效果单独成为一个Pass组
            table.insert(passes, {
                effects = {effect},
                needsRT = true,
                isMultiPass = true
            })
        else
            -- 检查添加此效果后是否会超限
            local newArithmetic = currentComplexity.arithmetic + (complexity and complexity.instructions or 0)
            local newTexture = currentComplexity.texture + (complexity and complexity.textureSamples or 0)
            
            if newArithmetic > limits.maxArithmetic * safetyMargin or
               newTexture > limits.maxTexture * safetyMargin then
                -- 需要拆分：保存当前Pass，开始新Pass
                if #currentPass > 0 then
                    table.insert(passes, {
                        effects = currentPass,
                        needsRT = true
                    })
                end
                currentPass = {effect}
                currentComplexity = {
                    arithmetic = complexity and complexity.instructions or 0,
                    texture = complexity and complexity.textureSamples or 0
                }
            else
                -- 可以添加到当前Pass
                table.insert(currentPass, effect)
                currentComplexity.arithmetic = newArithmetic
                currentComplexity.texture = newTexture
            end
        end
    end
    
    -- 保存最后一个Pass
    if #currentPass > 0 then
        table.insert(passes, {
            effects = currentPass,
            needsRT = #passes > 0  -- 如果不是第一个Pass，需要RT
        })
    end
    
    return passes
end
```

##### 8.8.4 渲染Pass执行器

```lua
-- Pass执行器
function ShaderComposer.executePasses(element, passes)
    local w, h = element.dt.size[1], element.dt.size[2]
    local currentTexture = element.dt.sourceTexture
    
    for i, pass in ipairs(passes) do
        if pass.isMultiPass then
            -- 多Pass效果（如模糊）
            local effect = pass.effects[1]
            local def = ShaderComposer.effects[effect.name]
            currentTexture = def:render(currentTexture, w, h)
        elseif pass.needsRT then
            -- 需要RenderTarget的中转Pass
            local rt = RenderTargetPool:acquire(w, h)
            local shader = ShaderComposer.compose(pass.effects)
            
            dxSetRenderTarget(rt, true)
            dxSetShaderValue(shader, "gTexture", currentTexture)
            dxDrawImage(0, 0, w, h, shader)
            dxSetRenderTarget()
            
            -- 释放之前的临时纹理
            if i > 1 and isTempTexture(currentTexture) then
                RenderTargetPool:release(currentTexture, w, h)
            end
            
            currentTexture = rt
        else
            -- 第一个Pass，直接渲染
            local shader = ShaderComposer.compose(pass.effects)
            dxSetShaderValue(shader, "gTexture", currentTexture)
            dxDrawImage(element.dt.position[1], element.dt.position[2], w, h, shader)
        end
    end
    
    -- 清理临时资源
    if isTempTexture(currentTexture) then
        RenderTargetPool:release(currentTexture, w, h)
    end
end
```

##### 8.8.5 智能渲染路径选择

```lua
-- 主渲染入口：自动选择最优渲染路径
function ShaderComposer.render(element)
    local effectStack = element.dt.shaderEffects
    
    if not effectStack or #effectStack == 0 then
        -- 无效果，直接渲染
        renderWithoutEffects(element)
        return
    end
    
    -- 检查是否需要拆分
    if ShaderComposer.needsSplit(effectStack) then
        -- 需要拆分：使用多Pass渲染
        local passes = ShaderComposer.splitEffectStack(effectStack)
        ShaderComposer.executePasses(element, passes)
    else
        -- 可以合并：单Pass渲染
        local shader = ShaderCache:getOrCreate(effectStack)
        applyShaderToElement(element, shader)
    end
end
```

##### 8.8.6 编译失败回退机制

```lua
-- 带回退的Shader编译
function ShaderComposer.safeCompose(effectStack)
    -- 尝试编译
    local success, shader = pcall(function()
        return ShaderComposer.compose(effectStack)
    end)
    
    if success and shader then
        return shader, false  -- 成功，无需拆分
    end
    
    -- 编译失败，尝试拆分
    outputDebugString("DGS4: Shader compilation failed, splitting passes...")
    
    local passes = ShaderComposer.splitEffectStack(effectStack)
    if #passes > 1 then
        return passes, true  -- 返回拆分后的Pass列表
    end
    
    -- 拆分后仍然失败，使用简化版本
    outputDebugString("DGS4: Shader still too complex, using simplified version")
    return ShaderComposer.getSimplifiedShader(effectStack), false
end

-- 获取简化版Shader（移除部分效果）
function ShaderComposer.getSimplifiedShader(effectStack)
    local simplified = {}
    
    -- 只保留核心效果（按优先级）
    for _, effect in ipairs(effectStack) do
        local def = ShaderComposer.effects[effect.name]
        if def and def.priority >= 50 then  -- 只保留高优先级效果
            table.insert(simplified, effect)
        end
    end
    
    if #simplified > 0 then
        return ShaderComposer.compose(simplified)
    end
    
    -- 返回最基础的shader
    return ShaderComposer.getBasicShader()
end
```

##### 8.8.7 效果分组优化

```lua
-- 效果分组：将语义相关的效果放在一起
EffectGroups = {
    -- 形状效果组（通常可以合并）
    shape = {
        "roundedRect", "circle", "quadrilateral"
    },
    
    -- 颜色效果组（通常可以合并）
    color = {
        "gradient", "colorOverlay", "hueRotate"
    },
    
    -- 后处理效果组（通常需要独立Pass）
    postProcess = {
        "blur", "glow", "shadow"
    }
}

-- 按效果组优化拆分
function ShaderComposer.optimizeSplit(effectStack)
    local groups = {
        shape = {},
        color = {},
        postProcess = {}
    }
    
    -- 分组
    for _, effect in ipairs(effectStack) do
        for groupName, effectNames in pairs(EffectGroups) do
            if table.find(effectNames, effect.name) then
                table.insert(groups[groupName], effect)
                break
            end
        end
    end
    
    -- 构建优化的Pass列表
    local passes = {}
    
    -- 1. 后处理效果（最先执行）
    if #groups.postProcess > 0 then
        for _, effect in ipairs(groups.postProcess) do
            table.insert(passes, {
                effects = {effect},
                needsRT = true,
                isMultiPass = EffectComplexity[effect.name].isMultiPass
            })
        end
    end
    
    -- 2. 形状+颜色效果（尝试合并）
    local combinedEffects = {}
    for _, effect in ipairs(groups.shape) do
        table.insert(combinedEffects, effect)
    end
    for _, effect in ipairs(groups.color) do
        table.insert(combinedEffects, effect)
    end
    
    if #combinedEffects > 0 then
        -- 检查是否需要进一步拆分
        if ShaderComposer.needsSplit(combinedEffects) then
            local subPasses = ShaderComposer.splitEffectStack(combinedEffects)
            for _, pass in ipairs(subPasses) do
                table.insert(passes, pass)
            end
        else
            table.insert(passes, {
                effects = combinedEffects,
                needsRT = #passes > 0
            })
        end
    end
    
    return passes
end
```

##### 8.8.8 性能监控与自适应调整

```lua
-- 性能监控
ShaderPerformanceMonitor = {
    compileErrors = {},      -- 编译错误记录
    passCounts = {},         -- 各元素的Pass数量
    renderTimes = {},        -- 渲染时间统计
    
    -- 记录编译错误
    logCompileError = function(self, effectStack, error)
        local key = getEffectStackKey(effectStack)
        self.compileErrors[key] = {
            error = error,
            time = getTickCount()
        }
    end,
    
    -- 获取推荐的渲染策略
    getRecommendedStrategy = function(self, effectStack)
        local key = getEffectStackKey(effectStack)
        
        -- 如果之前编译失败过，直接使用拆分策略
        if self.compileErrors[key] then
            return SplitStrategy.Smart
        end
        
        -- 根据复杂度选择
        local complexity = ShaderComposer.calculateComplexity(effectStack)
        local limits = ShaderLimits[currentShaderModel]
        
        if complexity.arithmetic > limits.maxArithmetic * 0.5 then
            return SplitStrategy.Smart
        else
            return nil  -- 不需要拆分
        end
    end
}
```
```

---

## 11. 文本系统：富文本优先 + 纯文本零成本

> 本轮实现。目标：`text` 的默认表示是富文本，但纯文本在内存和 CPU 上
> **不比旧实现差**（旧实现每个分段一个 MTA Element）。

### 11.1 两种形态（`utils/dgsTextUtils.lua` 的 `dgsText`）

| 形态 | 存什么 | 何时产生 |
|------|--------|----------|
| `plain` | 一个 string | `setText("Hello")`、单段且无样式 |
| `rich` | `runs` 数组（普通 Lua table） | 字符串含 `#RRGGBB`（**立即解析成 run**）、多字体/多字号/逐段背景/内联图片 |

关键约定：

1. run 只存**显式设置**的样式；`color = nil` 表示"用渲染器默认色"。
   因此 `setTextColor()` 改默认色不需要重新解析文本。
2. 相邻同样式 run 自动合并 —— 颜色码展开、翻译拼接产生的边界不会变成多次绘制。
3. run 不是元素：不再 `createElement`，也不进 `gElements`。
4. **颜色码不在绘制端处理**：`#RRGGBB` 在 `set()` 时立即解析成 run。
   原因是 MTA 的 `dxDrawText(colorCoded=true)` 限制太多（见 11.2），
   自己解析虽然可能多几次绘制，但 clip/wordBreak/alpha/bidi 全部可控。

### 11.2 三条绘制路径（`core/elements/text.lua` 的 `dgsTextRenderer`）

| 路径 | 条件 | 代价 |
|------|------|------|
| `plain` | 单字体单色纯文本 | **1 次** `dxDrawText`，换行/裁剪/对齐/双向排序全交给 GDI |
| `single` | 解析后只剩一个 run（如 `"#FF0000abc"`、单段带样式） | **1 次** `dxDrawText`，使用该 run 的颜色/字体/缩放 |
| `flow` | 多个 run（多颜色/多字体/逐段背景/内联图片） | 自排版：断行 → bidi 分段 → 定序 → 逐段绘制 |

**不使用 `colorCoded` 的理由**（来自 MTA 文档与实际限制）：

* `colorCoded` 会**强制关闭** `clip` 与 `wordBreak`；
* 不支持逐段 alpha（`#RRGGBBAA` 不生效）；
* 不同字体/渲染路径下颜色码的表现不一致，且文本里出现字面 `#` 时无法转义。

因此 DGS 一律先把颜色码解析成 run，再按 `single` / `flow` 绘制。
`dgsText:toColorCodedString()` 只保留为**导出/调试**工具，渲染路径不再调用它。

`flow` 模式的两点设计：

* **空格折叠成 gap**：空格不单独绘制，而是变成相邻 atom 之间的间距，
  少一次 `dxDrawText`（RTL 分组反转时空格跟着一起反转，位置仍然正确）。
* **可见性剔除**：完全落在裁剪框外的 atom 直接跳过（`dxDrawText` 的
  clip 只能裁自己的矩形，裁不到父框 —— 这是 MTA 的能力边界）。

### 11.3 阿拉伯文

**基准事实（gold）**：一次 `dxDrawText` 画整句阿拉伯文，GDI/Uniscribe
自己会做连写与双向排序 —— `example_richtext.lua` 里 [1] 就是这条基准。
所以 DGS 不应该把文本转成 Presentation Forms 再反转（旧方案），那会破坏
GDI 自己的 shaping。

DGS 只需要在**必须拆成多次绘制**时补两件事：

1. **连写**：词内因样式被切开时，在边界两侧补 `ZWJ`（`dgsArabicCanJoin`）。
   判定用连接类型（D/R/U/C/T），而不是字节猜测：
   `("ال","رحمن")` → 连写；`("بسم ","الله")` → 空格边界不连写。
   ZWJ 只加在**绘制串**上，模型里的文本保持干净（`getText()` 不会被污染）。
2. **定序**（bidi-lite）：把一行拆成方向连续的段，RTL 段内逆序、RTL 段落
   整体逆序。数字/空格跟随前一个强方向 —— 这样 `price 123 بسم USD`
   得到与 UAX#9 一致的视觉顺序。

已知边界（明确写下来，避免以后误判为 bug）：

* 段内混排（`"بسم 123 الله"` 一段）交给 GDI 处理，是精确的；
* 跨段混排是**近似** UAX#9（只做 level 0/1 两级），极端嵌套（RTL 里套 LTR
  再套数字）不保证和 Uniscribe 完全一致；
* 内联图片/嵌入元素所在的行**不做 bidi 重排**（保持逻辑顺序）；
* 选择/光标只对 `flow` 行提供近似定位（`plain` 单次绘制不提供命中定位）。

### 11.4 内存与性能对照

| 场景 | 旧实现 | 现在 |
|------|--------|------|
| 纯文本 label | 元素 + renderer Element + segment Element（3 个 MTA 元素） | 元素 + 1 个 `dgsText` 表（0 个额外元素） |
| 10 段富文本 label | 12 个 MTA 元素 | 1 个元素 + 10 个 run 表 |
| 每帧纯文本 | updateLayout + 逐段绘制 | 1 次 `dxDrawText`，布局不重建 |
| 颜色码文本 | 解析成段 + 逐段绘制 | 模型层解析成 run：单色仍 1 次，多色逐段（不用 colorCoded） |

实测（`tests/test.lua`）：创建 20 个纯文本 label 只增加 20 个元素
（旧实现是 60），且 `dgsText` 不产生任何 run。

### 11.5 API 兼容

* `setText(string)` / `setText(segments)` / `setText(htmlLoader.parse(...))` 都可用；
* `getText()` 返回**你传进去的形态**（string 仍是 string），
  需要富文本对象时用 `getTextData()`；
* 旧字段 `renderer.shaping` 保留（现在始终开启，写入无副作用）；
* `needsDraw()` / `setBackgroundColor()` / `getBackgroundColor()` 等旧方法补齐。

---

## 12. OOP vs POP：实测数据与结论

测试环境：仓库自带 `tools/lua51/lua5.1.exe`（PUC Lua 5.1，与 MTA 脚本 VM 同族），
`tests/test.lua bench`，3,000,000 次调用 / 100,000 个对象。

### 12.1 调用与字段访问

| 写法 | ns/op |
|------|-------|
| `obj:update()`（元表 `__index`） | 61.7 |
| `obj.update(obj)` | 61.3 |
| `local m = obj.update; m(obj)` | 52.7 |
| 实例自身字段 `obj.update(obj)` | 55.0 |
| 自由函数 `popUpdate(obj)` | 56.7 |
| `obj.dt` / `obj.update` / `obj.dt.w` | 17.7 / 20.3 / 22.3 |

### 12.2 内存

| 对象 | B/obj |
|------|-------|
| 纯 table | 509 |
| classlib 实例（共享元表，已改） | 509 |
| classlib 实例（每实例新建元表，旧写法） | 613 |
| 多带一张 `customRenderers` 空表 | 773 |

### 12.3 每帧循环（1000 元素 × 500 帧，update+render+hitTest）

| 写法 | ms/frame | ns/element |
|------|----------|------------|
| OOP 方法调用 | 0.12 | 118 |
| POP 自由函数 | 0.10 | 96 |
| 每帧给每个元素建临时表（反例） | 0.17 | — |

### 12.4 结论（DGS4 的内部约定）

1. **派发方式的差距是 ~5ns/次（约 10%）**，1000 元素 × 3 方法/帧 ≈ 0.02ms/帧。
   相对于 `dxDrawText`/`dxDrawImage` 的实际绘制开销可以忽略。
   **不要为了"性能"把 API 改成全局函数**：可读性和扩展性更值钱。
2. **真正拉开差距的是分配**：每实例元表（+104B）、空 `customRenderers`
   表（+264B）、每帧临时表。这三项已经处理：
   * `classlib` 改为每个类共享一张实例元表；
   * `customRenderers` 改为首次使用时才创建；
   * 渲染/布局内部只复用表，不在每帧新建。
3. **热路径的写法**：元素方法负责 API 与状态；每帧循环里把方法/字段取到局部
   （`local update = element.update`），避免在循环里做重复的 `__index` 查找。
4. **类层次保持扁平**：classlib 在定义类时把父类方法**拷贝**进子类表，
   实例只有一层 `__index`，不存在深继承链的查找成本。
5. 如果未来上 LuaJIT（MTA 1.6 客户端/服务端已提供 LuaJIT 运行时），
   单态方法调用会被 trace 编译内联，差距进一步缩小；但**分配**和
   **megamorphic 调用点**（同一处调用多种类）仍然是主要成本。

---

## 13. 面向 HTML/CSS 的 DGS3 功能对齐路线

原则：**对齐的是能力，不是 API 形状**。DGS3 的 60+ 个蓝图（`old_dgs/dgs/blueprints`）
按 CSS 概念重新归位，DGS4 用更少、更通用的原语实现。

### 13.1 能力分层与现状

| 层 | CSS 对应 | DGS3 能力 | DGS4 现状 |
|----|----------|-----------|-----------|
| 元素树 | DOM | 45 个元素类型 + 插件 | 已迁移核心/表单/导航/数据/3D + 25 个插件骨架 |
| 盒模型/布局 | box model / flex | 手工坐标、layout 插件 | 坐标系统已支持 px/%/auto/fr/vw/vh/em/rem；**flex/grid 未实现** |
| 样式 | CSS cascade | styleManager + 内联属性 | 属性 schema + 继承链已就绪；**选择器/伪类未实现** |
| 文本 | text/typography | 分段文本、颜色码 | 本轮完成（富文本默认 + 阿拉伯文） |
| 绘制 | background/border/shadow | 圆角/渐变/模糊/遮罩 shader | 形状/渐变/模糊/遮罩插件已有；**统一 shadow 未实现** |
| 交互 | events/focus | 事件系统、拖放、光标 | 事件分发/焦点已有；**冒泡与键盘导航待补** |
| 动画 | transition/animation | animation.lua | 未实现（第四阶段） |

### 13.2 优先级

* **P0（下一步）**：布局引擎（flex 主轴/交叉轴 + gap + padding）、
  `box-shadow`/`text-shadow`、样式选择器（类型/类/伪类）、过渡动画。
* **P1**：控件虚拟化（gridlist/table 只画可见行）、编辑类控件富文本化、
  拖放与焦点链、滚动性能。
* **P2**：高级插件（GIF/SVG/Chart/ColorPicker）的渲染路径统一到 RT 缓存，
  3D 元素的批处理。

### 13.3 验收方式

沿用本轮的"无头断言 + 游戏内自检"双轨：
`tests/spec_*.lua` 管纯逻辑（布局/文本/样式计算），
`/dgs*check` 命令管需要真实 dx 的路径（元素创建、渲染调用次数）。

---

## 14. 元素 shadow（box-shadow）实现方案

### 14.1 语义

CSS `box-shadow: offsetX offsetY blur spread color [inset]`。
文本阴影是另一条路径（`text-shadow`），见 14.3。

### 14.2 模糊后端：mip 链优先，shader 作可选高质量档

模糊不能用"多次 dxDraw 偏移"实现（那只是重影，不是模糊），必须：
**内容 → RT → 模糊 → 合成**。

MTA/DX9 的 RT 只有一级、不能采样任意 mip，所以"真正的 mipmap 模糊"不可用。
但 mipmap 的**思路**可以显式实现 —— 降采样链：

| 后端 | 做法 | 填充量（相对全尺寸） | 依赖 |
|------|------|----------------------|------|
| `mip`（默认） | 内容 → 1/2 → 1/4 → 1/8，再逐级放大回原尺寸 | ≈ 0.5× | 无 shader |
| `gaussian`（可选） | 两 pass 可分离 9-tap（横/竖） | 2×（全尺寸） | `shader/blur.fx` |
| `none` | 不模糊 | 0 | — |

启用方式：`dgsBlur.mode = "mip" | "gaussian" | "none"`。
`gaussian` 编译失败会自动回退 `mip`；`mip` 的每一级只是一次带线性过滤的
`dxDrawImage`，比两次全尺寸 9-tap 便宜一个数量级，UI 阴影足够。

半径 → 级数：`radius <= 1` 1 级（≈1px）、`<= 3` 2 级（≈3px）、更大 3 级（≈7px）。

### 14.3 文本 shadow（CSS text-shadow）：强制 RT 缓存

语法与 CSS 一致，支持逗号分隔多条：

```lua
label:setShadow("1px 1px 2px #000, 0 0 6px rgba(255,0,0,.5)")
label:setShadow({ x = 1, y = 1, blur = 2, color = tocolor(0,0,0,180) })
```

* text-shadow 的参数顺序是 `offset-x offset-y blur color`，**没有 spread / inset**；
* 绘制的是**文字剪影**（`_shadowPass` 用 `dxDrawText` 画文字、跳过背景），
  再对剪影做模糊 —— 模糊的是字形，不是盒子；
* 多条阴影按 CSS 顺序合成：**先声明的在上层**（倒序合成）；
* 文本一旦带 shadow，渲染器**强制**走 `dgsTextCache`：
  模糊要"剪影 → RT → 模糊 → 合成"，不缓存等于每帧重做；即使 `blur == 0`，
  阴影也是 2 倍绘制，缓存后每帧只贴一张图。
* 逐 run 也支持：run 自带 `shadow` 就覆盖渲染器级（CSS 继承语义），
  剪影只画该 run 的字形，再走同样的模糊；没有声明的 run 继承渲染器级。
  内联图片/元素不参与 text-shadow（与 CSS 一致）。
* 绘制顺序与 CSS 对齐：**背景 → text-shadow → 正文**；元素透明度在贴图时乘，
  所以改 `setTransparent()` 不会重建缓存。

### 14.4 元素 box-shadow（CSS 语义）

语法同样与 CSS 一致：

```lua
dgsSetProperty(el, "boxShadow", "0 4px 12px 2px rgba(0,0,0,.4)")
dgsSetProperty(el, "boxShadow", "0 0 0 2px #fff, inset 0 0 4px 2px #000")
```

| 档位 | 条件 | 做法 | 代价 |
|------|------|------|------|
| S0 无模糊 | `blur == 0` | 画偏移/内缩的圆角矩形 | 1 次绘制 |
| S1 模糊 | `blur > 0` | 形状 → 临时 RT → `dgsBlur.blur()` → 合成 | 缓存后每帧 1 次贴图 |
| inset | `inset` 关键字 | 整块白 → 用 `none` 混合抠洞 → 模糊 → 裁在盒子内 | 同上 |

* 参数顺序：`[inset] offset-x offset-y blur [spread] color`，逗号分隔多条；
* 多条阴影同样"先声明的在上层"（倒序绘制）；
* `inset` 的偏移会移动"洞"的位置，所以缓存键包含 offset；外阴影的键不含颜色/位置
  （颜色与透明度在贴图时乘，移动元素只平移贴图）。

### 14.5 缓存

* 文本：`core/functions/textCache.lua`（后端可切 `rt` / `atlas` / `texture`）；
* 元素 shadow：按 `形状尺寸 + 圆角 + blur + spread + inset` 做键，复用同一套 RT 池；
* 静态元素只重建一次；元素移动时平移缓存的贴图，不重画；
* 上限 LRU（文本 64 / 元素阴影 48），超出释放最久未用的。

### 14.6 降级与失败处理

* `dgsBlur` shader 编译失败 → 自动回退 mip 链（不依赖 shader 也能模糊）；
* RT 创建失败 / 显存不足 → 退化为 S0（外阴影实心偏移，内阴影实心内缩）；
* 文本/元素多阴影共用同一套缓存与降级路径。

### 14.7 与样式系统的衔接

`boxShadow` 作为属性进入 schema，样式变更时只标记 shadow 缓存脏，
不触发整个元素重建（与 `borderRadius` → shader 重编译的路径一致）。

---

## 15. dgsLayout 的 CSS flex 语义

`dgsLayout` 原本已有 `horizontal / vertical / grid / absolute` 四种手工布局；
本轮补上 CSS 的 flex 子集，让它可以直接按 HTML/CSS 的心智模型使用。

### 15.1 API

| CSS | DGS4 | 说明 |
|-----|------|------|
| `display:flex; flex-direction` | `layout:setFlexDirection("row" \| "row-reverse" \| "column" \| "column-reverse")` | 同时把 layoutType 切到 `flex` |
| `justify-content` | `layout:setJustifyContent(...)` | `flex-start` / `center` / `flex-end` / `space-between` / `space-around` / `space-evenly` |
| `align-items` | `layout:setAlignItems(...)` | `flex-start` / `center` / `flex-end` / `stretch` |
| `gap` | `layout:setGap(n)` | 主轴子元素间距 |
| `flex-grow` | `layout:setChildWeight(child, w)` | 按权重分配主轴剩余空间 |

`setLayoutType("row"/"column"/…)` 也可直接切 flex；旧名字
`"horizontal"` / `"vertical"` 保持不变，避免破坏既有代码。

### 15.2 语义细节

* **主轴/交叉轴**：`row*` 主轴为 X，`column*` 主轴为 Y；交叉轴自动取另一条。
* **reverse**：只反转放置顺序，起点边不变（与 CSS `row-reverse` 一致）。
* **justify 的 space-\***：把剩余空间转成额外间距；
  `space-around` 首尾各半份，`space-evenly` 含首尾等分。
* **align: stretch**：把子元素交叉轴尺寸拉满内容区。
* **flex-grow**：先扣掉固定尺寸子元素与 gap，再把剩余主轴空间按权重分给
  有权重的子元素（与现有 `childWeights` 兼容）。
* 子元素尺寸仍走 `resolveValue`，因此 `"50%"`、`"auto"`、函数等写法继续可用。

### 15.3 尚未覆盖（后续）

`flex-wrap`、`flex-shrink`、`order`、`align-self`、`flex-basis` 的独立语义。
需要换行时目前仍建议用 `grid`，或在容器外再套一层 `dgsLayout`。

### 15.4 验收

`tests/test.lua`：8 条断言覆盖 row/column、start/center/space-*、
reverse、stretch、flex-grow 与旧 API 兼容。



---

## 16. Lua 性能约定（热路径必须遵守）

1. **函数调用很慢**：单行逻辑内联，不为一次乘法/一次比较单独建函数。
   典型：`_alphaColor(color, alpha)` 在逐层阴影循环里改为直接算
   `(bg % 0x1000000) + a * 0x1000000`。
2. **表访问有开销**：循环内把 `self.renderX`、`layer.textures`、`#layers`
   等缓存到局部变量，避免每轮重复索引。
3. **upvalue 快于全局**：模块顶部统一
   `local dxDrawImage = dxDrawImage`，热路径只走 upvalue；
   新增 API（如 `dxSetRenderTarget` / `dxSetBlendMode` / `isElement`）同样如此。

冷路径（缓存重建、布局、解析）可以适度保留可读性；渲染循环与逐帧绘制
必须按上面三条写。

4. **热路径的纯算术用宏**：`define "textAlpha(@c)" "..."` 在预处理阶段展开，
   比函数调用少一次 call 和两次全局查找；公共 API 仍保留函数版本。

---

## 17. 按需加载（wake）约定

- `dgsComponents.xml` 中 `<script ... wake="函数名" />` 的条目不在启动时执行；
  bootloader 的 `dgsGenWakeUp` 先放一个占位函数，首次调用时加载文件、再用真实函数重放参数。
- 哪些文件该按需：在文件里 `class "dgsXxx"`（或 `function dgsCreateXxx`）上方写一行
  `-- @dgsLazy`，然后运行：

  ```
  python tools/scan_lazy.py
  ```

  扫描器会按注解自动写入/更新/移除对应 `<script>` 的 `wake` 属性，避免手工维护。
- 启动日志会打印：`[DGS4 Boot] immediate X ms, N lazy, M eager`，用于量化改动收益。
- 父类/基础模块（dgsElement、dgsElement2D、text、label 等）保持 eager，只有叶子控件、
  插件按需加载。


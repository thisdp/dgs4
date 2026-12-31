# DGS 4

[English](README.md) | **简体中文** | [العربية](README.ar.md) | [Русский](README.ru.md)

[Multi Theft Auto: San Andreas](https://multitheftauto.com/) 的 dxGUI 库，作者 thisdp。它是 [DGS 3](https://github.com/thisdp/dgs) 的下一代：给 DGS 3 写的脚本照常能用，底层的绘制、布局和文字排版是重新写的。

![窗口、富文本、阴影和布局](docs/example.png)

*这张图由 `tests/sim` 里的离线模拟器按下面的示例画出，游戏里的字体会略有不同。*

## 特点

- **控件**：窗口、按钮、标签、图片、单行框、多行框、表格、下拉框、标签页、菜单、滚动面板、缩放面板、复选框、单选框、开关、进度条、选择器、网页，以及 3D 世界里的图片、线条、文字和整块界面。
- **只重画变化的部分**：每个元素会记下自己的绘制调用，内容不变就直接重复使用。
- **CSS 写法**：位置和大小可以用 `%`、`vw`、`vh`、`em`、`rem`、`fr`；颜色可以写 `"#73E2C9"`、`"rgba(...)"`、`"gold"`；阴影用 `text-shadow` 和 `box-shadow` 的语法；布局支持 flex 和 grid。
- **样式表**：用 CSS 规则写样式，支持类、`:hover`、变量和过渡；所有控件都能设圆角、边框和渐变。
- **富文本**：一段文字里可以混用颜色、字体、大小、底色、阴影、图片和可点击的链接。
- **阿拉伯文和双向文字**：连写和左右顺序由 DGS 处理，文字按正常顺序传入即可。
- **用到才加载**：脚本第一次用到某个组件时，才执行它的代码。

## 安装

1. 下载本仓库，放进服务器的 `resources` 目录，文件夹命名为 `dgs`。请保留这个名字，其他脚本按它查找。
2. 依次执行 `refresh` 和 `start dgs`。
3. 需要更新功能时再执行：`aclrequest allow dgs function.fetchRemote`

需要 MTA:SA 1.6.0（build 21938）或更新的版本。

## 快速上手

写在你自己资源的客户端脚本里：

```lua
loadstring(exports.dgs:dgsImportFunction())()
showCursor(true)

local window = dgsCreateWindow(40, 40, 320, 210, "Hello DGS", false)
local button = dgsCreateButton(0.25, 0.6, 0.5, 0.2, "Click me", true, window)
addEventHandler("onDgsMouseClickUp", button, function(mouse)
    if mouse == "left" then dgsSetText(button, "Clicked!") end
end, false)
```

函数名和参数与 DGS 3 相同，可以直接查 [DGS wiki](https://wiki.mtasa.com/wiki/ZH-CN/Resource:DGS)。

### 富文本

```lua
local title = dgsCreateLabel(400, 40, 320, 40, "", false)
dgsSetText(title, {
    { text = "Rich ", color = "#73E2C9" },
    { text = "text", bold = true, background = "rgba(255, 255, 255, .15)" },
    { text = "  مرحبا بالعالم", color = "gold" },
})
dgsSetProperty(title, "shadow", "0 2px 6px rgba(0, 0, 0, .8)")
```

#### 链接

```lua
local help = dgsCreateLabel(400, 80, 320, 24, "", false)
dgsSetText(help, {
    { text = "打开" },
    { text = "手册", link = "manual:start" },
    { text = " 或 " },
    { text = "按这里", link = "manual:keys" },
})
dgsSetProperty(help, "linkColor", "#73E2C9")    -- 也可以在样式表里写 link-color
addEventHandler("onDgsTextLinkClick", help, function(target, mouseButton)
    if mouseButton == "left" then dgsSetText(help, "点击了 " .. target) end
end, false)
```

带 `link = "目标"` 的一段文字就是链接。鼠标移到上面时光标变成手形并显示下划线；点击会在该元素上触发 `onDgsTextLinkClick(target, mouseButton)`（`mouseButton` 是 `"left"`、`"right"` 或 `"middle"`）。自动换行后每一行的链接部分都能点，滚动面板里只有露出来的部分能点，阿拉伯语等从右到左的文字按和绘制相同的排版计算位置。链接自己设了 `color` 就用它，否则用元素的 `linkColor`（样式表写 `link-color`），再否则用普通文字颜色。`:link` 不是选择器——样式表设置的是元素的属性，请用 `link-color`（或在链接那段上设 `color`）。

### 颜色、阴影和单位

```lua
local card = dgsCreateButton(400, 100, 320, 60, "Shadow", false)
dgsSetProperty(card, "color", { "#2B303D", "#3A4152", "#1E222B" })     -- 平常、悬停、按下
dgsSetProperty(card, "boxShadow", "0 8px 22px 2px rgba(0, 0, 0, .6)")
dgsSetPosition(card, 400, "35%", false)
```

### 布局

```lua
local box = dgsCreateLayout(400, 200, 320, 50, "row", false)
dgsSetProperty(box, "gap", 8)
for i, size in ipairs({ "1fr", 60, "2fr" }) do
    local item = dgsCreateButton(0, 0, 50, 50, tostring(size), false, box)
    dgsSetSize(item, size, 50, false)
end
```

`"row"` 和 `"column"` 按 CSS flex 排列，`"grid"` 按 CSS grid 排列。`"horizontal"` 和 `"vertical"` 与 DGS 3 一样。

### 样式表

```lua
dgsAddStyleSheet([[
    :root             { --accent: #73E2C9; --panel: #1B2030; color: #D8DEE9 }
    .card             { background-color: var(--panel); border: 1px solid #3A4152; border-radius: 14px;
                        padding: 14px; gap: 10px; box-shadow: 0 8px 22px rgba(0, 0, 0, .6) }
    .card label       { font-size: 1.4em; height: 28px }
    .card button      { height: 36px; border-radius: 8px; background-color: #2B303D;
                        transition: background-color 150ms }
    .card button:hover    { background-color: #3A4152 }
    .card button.primary  { background: linear-gradient(90deg, #73E2C9, #3BA7FF); color: #10131A }
    button:disabled   { opacity: .4 }
]])

local card = dgsCreateLayout(40, 40, 260, 200, "column", false)
dgsAddClass(card, "card")
dgsCreateLabel(0, 0, 0, 0, "Join the race?", false, card)
local join = dgsCreateButton(0, 0, 0, 0, "Join", false, card)
dgsAddClass(join, "primary")
dgsCreateButton(0, 0, 0, 0, "Spectate", false, card)
dgsSetEnabled(dgsCreateButton(0, 0, 0, 0, "Leave", false, card), false)
dgsSetCSS(dgsCreateButton(340, 60, 200, 40, "one element", false), "border: 2px solid gold; border-radius: 20px 4px")
```

![用 CSS 设置样式的卡片](docs/css.png)

选择器可以用类型、`.类名`、`#编号`（`id` 属性）、`[名字=值]`、`>`、`+`、`~`、`:hover`、`:active`、`:focus`、`:checked`、`:disabled`、`:nth-child()` 和 `:not()`。每条声明设置同名的 DGS 属性，连字符改成驼峰写法，例如 `row-height` 就是 `rowHeight`；规则不再适用时，属性恢复成原来的值。属性选择器还可以用 `^=`、`$=`、`*=`、`~=`、`|=`。长度可以写 `px`、`%`、`em`、`rem`、`vw`、`vh`、`calc()`、`min()`、`max()`、`clamp()`；`margin`、`padding`、`gap` 不支持百分比。`font-weight: bold` 和富文本的 `bold = true` 对所有字体都有效：`dgsCreateFont` 创建的字体会用同一个文件再加载一份粗体，DGS 不知道文件的字体则错开画几遍。

`dgsAddStyleSheet` 也可以传 `.css` 文件的路径。它只管你的资源创建的控件，第二个参数传 `true` 时管所有资源的控件。`borderRadius`、`border`、`backgroundColor`、`backgroundImage` 也可以直接用 `dgsSetProperty` 设置。

## 从 DGS 3 换过来

替换 `dgs` 文件夹并重启即可。有几处是有意改的：

- 整段替换多行框的文字后，光标和滚动位置留在原处。
- 控件被停用或隐藏时会交出键盘焦点。
- 滚动面板的内容放得下时，滚动条会收起来。
- 没有 `/dgscmd` 控制台窗口。

## 更新

DGS 每两小时到 GitHub 查一次新版本，有新版本就在服务器日志里写一行。只有管理员输入 `/updatedgs` 才会安装，装完请重启 DGS。每个文件都会核对哈希，全部下载完才写入。

更新会保留 `meta.xml` 里的设置值、`styleManager/styleMapper.lua`，以及写在 `meta.xml` 两行 `Add Your Styles Here` 之间的文件。相关设置在管理面板的 `Updater` 组里。`/dgsver` 显示当前版本。

发布新版本时，把 `update.cfg` 里的数字调大。

## 调试

`/debugdgs 1` 显示内存、每帧用时和元素数量。`/debugdgs 2` 再加上鼠标下的元素：位置、大小和上级。`/debugdgs 3` 还能选中停用的元素，并写出元素由哪个文件的哪一行创建。`/debugdgs 0` 关闭。

## 目录结构

| 路径 | 内容 |
|---|---|
| `core/elements/` | 控件，每个一个文件 |
| `core/functions/` | 属性、绘制、文字排版、动画、样式、拖放 |
| `compat/` | DGS 3 的函数和插件 |
| `plugin/` | 新增的插件，例如粘贴图片 |
| `utils/` | 阿拉伯文和双向文字、CSS 数值、二维码 |
| `styleManager/` | 样式 |
| `dgsComponents.xml` | 执行哪些文件、按什么顺序 |
| `meta.xml` | 下载哪些文件 |
| `tests/` | 模拟器、测试和示例场景 |

新文件要同时写进 `dgsComponents.xml` 和 `meta.xml`。加上 `wake="函数名"` 后，第一次用到这个函数时才加载。

## 测试

模拟器不需要游戏就能运行 DGS，要求 Lua 5.1 和 Python 3：

```sh
lua5.1 tests/test.lua                                       # 单元测试
lua5.1 tests/sim/run.lua tests/scenes/readme.lua dgs4 out   # 运行一个场景
python3 tests/sim/render.py out                             # 画成 PNG 图片
```

## 性能

与 DGS 3 比较的 Lua 耗时，在离线模拟器里测得。其中不含显卡的部分，所以不等于帧数。

| 场景 | 比 DGS 3 少用的 Lua 时间 |
|---|---|
| 按钮 | 52.9% |
| 表格，静止 | 67.4% |
| 表格，滚动 | 16.0% |
| 聊天框 | 19.6% |
| 隐藏的元素 | 6.4% |
| 创建元素 | 39.4% |

聊天框和创建元素分配的内存比 DGS 3 多。

## 链接

[DGS wiki](https://wiki.mtasa.com/wiki/ZH-CN/Resource:DGS) · [Discord](https://discord.gg/QEs8q6W) · [DGS 3](https://github.com/thisdp/dgs)

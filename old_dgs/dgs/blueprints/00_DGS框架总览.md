# DGS v3.524 框架总览蓝图

## 基本信息

- **全称**: thisdp's Dx Graphical User Interface System
- **版本**: 3.524
- **类型**: MTA:SA 客户端-服务端资源
- **更新源**: github.com/thisdp/dgs
- **导出函数**: 190+
- **事件类型**: 50+
- **命令**: 6
- **Lua 文件**: 60+

---

## 架构层次

```
┌─────────────────────────────────────────────────────┐
│                    应用层 (Resources)                 │
├─────────────────────────────────────────────────────┤
│  插件系统 (24 plugins)    │   样式系统 (styleManager)  │
├─────────────────────────────────────────────────────┤
│              核心 GUI 元素 (28 types)                 │
├─────────────────────────────────────────────────────┤
│  动画系统  │  事件系统  │  输入系统  │  拖放系统      │
├─────────────────────────────────────────────────────┤
│  工具库 (utility)  │  类库 (classlib)  │  渲染引擎    │
├─────────────────────────────────────────────────────┤
│              MTA DX Engine (dxDraw*)                 │
└─────────────────────────────────────────────────────┘
```

---

## 目录结构

```
dgs/
├── Core/                    # 28 种核心 GUI 元素
├── plugin/                  # 24 个插件系统
│   ├── BasicShape/          # 基础图形 (Circle, RoundedRect, Quad)
│   ├── BlurBox/             # 高斯模糊
│   ├── ColorPicker/         # 颜色选择器 (+10 .fx shaders)
│   ├── Gradient/            # 渐变
│   ├── NineSlice/           # 九宫格缩放
│   ├── mask/                # 遮罩效果
│   └── pasteHandler/        # 剪贴板粘贴
├── styleManager/            # 样式/主题引擎
│   ├── Default/             # 默认主题
│   │   └── Images/          # 主题图片资源 (16 images + 1 shader)
│   └── styleSettings.txt    # 样式定义
├── html/                    # HTML 资源 (插件使用)
├── client.lua               # 客户端入口 (2175 lines)
├── server.lua               # 服务端入口
├── dgsExportedFunction.lua  # 导出函数定义
├── functions.lua            # 核心函数
├── manager.lua              # 元素管理器
├── animation.lua            # 动画引擎
├── utility.lua              # 工具库
├── classlib.lua             # OOP 类库
├── lua.lua                  # Lua 工具
├── update.lua               # 自动更新
├── G2DManager_s.lua         # GUI→DGS 转换器
├── fzht.ttf                 # 中文字体
└── meta.xml                 # 资源清单
```

---

## 核心系统一览

| 系统 | 文件 | 说明 |
|------|------|------|
| 元素管理 | `manager.lua` | 元素创建/销毁/查找/层级/父子关系 |
| 动画引擎 | `animation.lua` | 属性动画 (位置/大小/透明度/自定义) |
| 事件系统 | `utility.lua` + `client.lua` | 50+ 事件，快速事件通道 |
| 输入系统 | `functions.lua` | 鼠标/键盘/滚轮输入分发 |
| 渲染系统 | `client.lua` | DX 渲染循环，层级排序 |
| 样式系统 | `styleManager/` | 样式加载/应用/切换 |
| 翻译系统 | `functions.lua` | 多语言翻译表 |
| 拖放系统 | `functions.lua` | 拖放数据传递 |
| 光标系统 | `customCursor.lua` | 自定义光标图片/尺寸/颜色 |
| 更新系统 | `update.lua` | GitHub 自动更新 |
| G2D 转换 | `G2DManager_s.lua` | GUI→DGS 代码转换 |

---

## 核心 GUI 元素 (28 种)

| # | 类型 | 文件 | 分类 |
|---|------|------|------|
| 1 | dgs-dxbutton | button.lua | 基础控件 |
| 2 | dgs-dxwindow | window.lua | 容器 |
| 3 | dgs-dxlabel | label.lua | 基础控件 |
| 4 | dgs-dximage | image.lua | 基础控件 |
| 5 | dgs-dxedit | edit.lua + edit_new.lua | 输入控件 |
| 6 | dgs-dxmemo | memo.lua | 输入控件 |
| 7 | dgs-dxgridlist | gridlist.lua | 数据展示 |
| 8 | dgs-dxscrollbar | scrollbar.lua | 导航控件 |
| 9 | dgs-dxscrollpane | scrollpane.lua | 容器 |
| 10 | dgs-dxscalepane | scalepane.lua | 容器 |
| 11 | dgs-dxcheckbox | checkbox.lua | 选择控件 |
| 12 | dgs-dxradiobutton | radiobutton.lua | 选择控件 |
| 13 | dgs-dxcombobox | combobox.lua | 选择控件 |
| 14 | dgs-dxtabpanel | tabpanel.lua | 容器 |
| 15 | dgs-dxtab | tabpanel.lua | 容器页 |
| 16 | dgs-dxprogressbar | progressbar.lua | 数据展示 |
| 17 | dgs-dxselector | selector.lua | 选择控件 |
| 18 | dgs-dxswitchbutton | switchbutton.lua | 选择控件 |
| 19 | dgs-dxmenu | menu.lua | 弹出层 |
| 20 | dgs-dxlayout | layout.lua | 容器 |
| 21 | dgs-dxline | line.lua | 绘图 |
| 22 | dgs-dxbrowser | browser.lua | 特殊 |
| 23 | dgs-dxdetectarea | detectarea.lua | 交互 |
| 24 | dgs-dxeffectview | effectview.lua | 特效 |
| 25 | dgs-dxcustomrenderer | customRenderer.lua | 渲染 |
| 26 | dgs-dx3dinterface | 3dinterface.lua | 3D |
| 27 | dgs-dx3dtext | 3dtext.lua | 3D |
| 28 | dgs-dx3dimage | 3dimage.lua | 3D |
| 29 | dgs-dx3dline | 3dline.lua | 3D |

---

## 插件系统 (24 个)

| # | 插件 | 文件 | 分类 |
|---|------|------|------|
| 1 | ColorPicker | plugin/ColorPicker/ | 颜色工具 |
| 2 | GIF | plugin/gif.lua | 媒体 |
| 3 | QRCode | plugin/QRCode.lua | 工具 |
| 4 | RemoteImage | plugin/remoteImage.lua | 网络 |
| 5 | Media | plugin/media.lua | 媒体 |
| 6 | CMD Console | plugin/cmd.lua | 开发工具 |
| 7 | SmartFont | plugin/smartFont.lua | 渲染优化 |
| 8 | SVG | plugin/svg.lua | 图形 |
| 9 | Chart | plugin/chart.lua | 数据展示 |
| 10 | Canvas | plugin/canvas.lua | 绘图 |
| 11 | Tooltip | plugin/tooltip.lua | 交互 |
| 12 | ScreenSource | plugin/screenSource.lua | 渲染 |
| 13 | Effect3D | plugin/effect3D.lua | 特效 |
| 14 | DynamicShader | plugin/dynamicShader.lua | 渲染 |
| 15 | LabelBlurEffect | plugin/labelBlurEffect.lua | 特效 |
| 16 | Gradient | plugin/Gradient/ | 绘图 |
| 17 | NineSlice | plugin/NineSlice/ | 绘图 |
| 18 | BlurBox | plugin/BlurBox/ | 特效 |
| 19 | Mask | plugin/mask/ | 特效 |
| 20 | PasteHandler | plugin/pasteHandler/ | 输入 |
| 21 | Circle | plugin/BasicShape/circle.lua | 绘图 |
| 22 | RoundedRect | plugin/BasicShape/roundedRectangle.lua | 绘图 |
| 23 | Quadrilateral | plugin/BasicShape/quadrilateral.lua | 绘图 |
| 24 | ObjPreviewSupport | plugin/objPrevSupport.lua | 3D |

---

## 导出函数类别

| 类别 | 数量 | 示例 |
|------|------|------|
| 元素管理 | 20+ | dgsGetPosition, dgsSetSize, dgsGetType, dgsSetProperty |
| 动画系统 | 12 | dgsMoveTo, dgsAlphaTo, dgsAnimTo, dgsStopAniming |
| 输入系统 | 12 | dgsSetInputMode, dgsGetCursorPosition, dgsSetMultiClickInterval |
| 拖放系统 | 6 | dgsSendDragNDropData, dgsAddDragHandler |
| 光标系统 | 10 | dgsSetCustomCursorImage, dgsSetCustomCursorEnabled |
| 翻译系统 | 8 | dgsSetTranslationTable, dgsTranslateText |
| 样式系统 | 8 | dgsAddStyle, dgsLoadStyle, dgsSetStyle |
| 缓动函数 | 3 | dgsAddEasingFunction, dgsEasingFunctionExists |
| 颜色转换 | 6 | dgsRGBToHSV, dgsHSLToRGB |
| 3D 元素 | 30+ | dgsCreate3DInterface, dgs3DInterfaceProcessLineOfSight |
| 控件专用 | 80+ | dgsCreateButton, dgsGridListAddColumn, dgsMemoSetCaretPosition |
| 插件专用 | 40+ | dgsCreateColorPicker, dgsCreateBlurBox, dgsCreateChart |

---

## 事件系统 (50+)

| 分类 | 事件 |
|------|------|
| 鼠标 | onDgsMouseEnter/Leave/Move/Hover/Stay/Click/ClickDown/ClickUp/PreClick/Down/Up/DoubleClick/DoubleClickDown/DoubleClickUp/MultiClick/Drag/Wheel |
| 焦点键盘 | onDgsFocus/Blur/Key |
| 生命周期 | onDgsCreate/Destroy/PositionChange/SizeChange/TextChange/PropertyChange |
| 渲染 | onDgsRender/PreRender/ElementRender/ElementMove/ElementSize/ElementScroll/ElementEnter/ElementLeave |
| 控件 | onDgsWindowClose/TabSelect/RadioButtonChange/CheckBoxChange/ComboBoxSelect/ComboBoxStateChange/EditAccepted/SwitchButtonStateChange/SelectorSelect/GridListSelect/GridListHover/GridListItemDoubleClick/MenuSelect/MenuHover/ProgressBarChange/FormSubmit |
| 动画 | onDgsStopMoving/StopSizing/StopAlphaing/StopAniming |
| 拖放 | onDgsDrag/Drop |
| 系统 | onDgsStart/CursorTypeChange/CursorStateChange/TranslationTableChange |
| 插件 | onDgsRemoteImageLoad/QRCodeLoad/Paste |

---

## 命令

| 命令 | 权限 | 说明 |
|------|------|------|
| `/debugdgs [1\|2\|3\|c]` | 任意 | 调试覆盖层 |
| `/updatedgs` | 管理员 | 触发更新 |
| `/dgsver` | 任意 | 显示版本 |
| `/g2d` | 管理员 | G2D 转换器 |
| `/dgscmd` | 任意 | 命令控制台 |
| `/aboutdgs` | 任意 | 关于信息 |

---

## G2D 转换系统

将 MTA 原生 GUI 自动转换为 DGS：

- **Convertor 模式**: 解析 .lua 文件，替换 71 个 gui* 函数 → dgs* 等价函数，17 个事件映射
- **Hooker 模式**: 注入 DGS 兼容钩子到资源脚本
- **Wiki Crawler**: 爬取 wiki 生成 IDE 自动完成文件

---

## 服务端功能

- 配置文件加载 (config.txt / MTA settings)
- QRCode API 代理 (api.qrserver.com)
- IP 地址获取
- 安全: 阻止未授权的 DGS 元素数据修改

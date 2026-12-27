# DGS CMD 控制台插件蓝图

## 基本信息

- **插件名称**: CMD Console (命令控制台)
- **插件类型**: `dgs-dxcmd`
- **文件位置**: `plugin/cmd.lua`
- **分类**: 开发工具
- **依赖**: dgs-dxmemo (作为输出区域), dgs-dxedit (作为输入区域)

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                    dgsCreateCmd(x, y, w, h)                      │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │   cmdMemo (dgs-dxmemo) -- 只读，显示输出                    │    │
│  │   ┌────────────────────────────────────────────────────┐  │    │
│  │   │  bgColor=0,0,0,180  textColor=white  caretColor=white │  │
│  │   │  font=arial  leading=20  readOnly=true               │  │
│  │   │  wordWrap=true  textSize={1.3, 1.3}                 │  │
│  │   └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │   cmdEdit (dgs-dxedit) -- 底部输入栏                       │    │
│  │   ┌────────────────────────────────────────────────────┐  │    │
│  │   │  textSize={1.3,1.3}  font=arial                    │  │    │
│  │   │  监听 onDgsEditAccepted → receiveCmdEditInput       │  │    │
│  │   │  监听 onDgsTextChange  → 历史索引重置                │  │    │
│  │   │  alignment="bottom"  cursorStyle=1  cursorThick=1.2 │  │    │
│  │   └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │              命令处理系统                                  │    │
│  │  ┌─────────────────┬────────────────────────────────┐    │    │
│  │  │ commandHandlers │ 全局命令处理器表                 │    │    │
│  │  │ cmdBaseWhiteList│ 全局白名单                       │    │    │
│  │  │ cmdHistory      │ 历史命令列表 {[0]=""}            │    │    │
│  │  └─────────────────┴────────────────────────────────┘    │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxcmd")
```

---

## 导出函数

### 创建函数

#### dgsCreateCmd(x, y, w, h, relative, parent)

创建一个命令行控制台。

| 参数 | 类型 | 说明 |
|------|------|------|
| `x, y` | number | 位置 |
| `w, h` | number | 尺寸 |
| `relative` | bool | 是否相对父元素 |
| `parent` | element | 父元素 |

**返回值**: `element` (cmdMemo, 类型标注为 `dgs-dxcmd`)

**内部结构**:
1. 创建 `dgs-dxmemo` 作为输出区域 (只读)
2. 创建 `dgs-dxedit` 作为底部输入栏 (高度 20px, 对齐到底部)
3. Edit 的 `mycmd` 字段指向 cmdMemo
4. cmdMemo 的 `cmdEdit` 字段指向 Edit
5. `childOutsideHit = true` 允许点击穿透到子元素

**触发事件**: `onDgsPluginCreate`

---

### 命令处理

#### dgsCmdAddCommandHandler(...)

注册命令处理器。支持两种调用方式：

**方式 1 (全局注册)**:
```lua
dgsCmdAddCommandHandler(commandName, handlerFunction)
```
注册到 `commandHandlers[commandName]` 全局表中，后续创建的 CMD 可通过 `dgsCmdApplyDefaultCommands` 自动应用。

**方式 2 (特定 CMD 注册)**:
```lua
dgsCmdAddCommandHandler(cmd, commandName, handlerFunction)
```
注册到特定 CMD 的 `commandHandlers` 中，同时调用 `dgsEditAddAutoComplete` 注册自动完成。

| 参数 | 类型 | 说明 |
|------|------|------|
| `cmd` | element/nil | CMD 元素 (方式2) |
| `commandName` | string | 命令名 |
| `handlerFunction` | function | 处理函数 `function(cmd, arg1, arg2, ...)` |

---

#### dgsCmdRemoveCommandHandler(...)

移除命令处理器。同样支持全局和局部两种方式。

**方式 1 (全局移除)**:
```lua
dgsCmdRemoveCommandHandler(commandName, handlerFunction)
```

**方式 2 (特定 CMD 移除)**:
```lua
dgsCmdRemoveCommandHandler(cmd, commandName, handlerFunction)
```

---

#### dgsCmdApplyDefaultCommands(cmd)

将全局注册的所有命令处理器 (`commandHandlers`) 应用到指定 CMD。

---

### 文本输出

#### outputCmdMessage(cmd, str)

向 CMD 输出一条消息。

**行为**: 调用 `dgsMemoAppendText(cmd, str.."\n", true)` 追加文本，然后移动光标到文本末尾。

---

#### dgsCmdClearText(cmd)

清空 CMD 控制台的所有文本。

---

### 白名单系统

#### dgsCmdIsInWhiteList(cmd, rule)

检查命令/规则是否在白名单中。

| 参数 | 类型 | 说明 |
|------|------|------|
| `cmd` | element/`"all"` | CMD 元素或全局检查 |
| `rule` | string | 要检查的规则名 |

**返回值**: `bool`

**白名单层级**:
1. `preinstallWhiteList` -- 预设白名单 (始终允许)
2. `cmdBaseWhiteList` -- 全局基础白名单
3. 特定 CMD 的 `whitelist` -- 元素级别白名单

---

### 查询函数

#### dgsCmdGetEdit(cmd)

获取 CMD 的输入 Edit 元素。

**返回值**: `element` or `false`

---

#### receiveCmdEditInput(cmd, str)

处理从 Edit 接收的命令输入 (内部函数)。

**行为**:
1. 将命令保存到历史记录 (去重)
2. 解析命令和参数: `split(str, " ")`
3. 调用 `executeCmdCommand`

---

#### executeCmdCommand(cmd, commandName, arg1, arg2, ...)

执行命令。

**行为**:
1. 可选输出 "Execute: commandName" (取决于 `enableCommandInfo`)
2. 查找 `cmd.commandHandlers[commandName]` 中的处理器
3. 调用第一个匹配的处理器
4. 如果未找到处理器，输出 "Couldn't Find Command"

---

## 内置命令

通过 `dgsCmdAddCommandHandler` 注册的全局内置命令：

| 命令 | 处理函数 | 功能 |
|------|----------|------|
| `version` | 输出版本号 | 显示 DGS 版本 (`getElementData(resourceRoot, "Version")`) |
| `serial` | 输出序列号 | 显示玩家序列号 (`getPlayerSerial()`) |
| `mtaversion` | 输出版本详情 | 显示 MTA 客户端版本各项信息 |
| `dxstatus` | 打开/关闭 DX 状态窗口 | 创建/关闭 Dx Status Monitor 窗口 |
| `performancebrowser` | 打开/关闭性能浏览器 | 创建/关闭 Performance Browser 窗口 |
| `netstatus` | 打开/关闭网络状态窗口 | 创建/关闭 Network Status Monitor 窗口 |

---

## 内置系统窗口

### dgsBuildInCMD(command)

通过 MTA 命令 `/dgscmd` 触发，打开 DGS 内置命令控制台窗口。

**动画流程**:
1. 创建 40x25 的小窗口 → 移动到屏幕中央
2. 窗口扩大到 `sW*0.5 x 25`
3. 再次移动到 `sW*0.25, sH*0.25`，扩大到 `sW*0.5 x sH*0.6`
4. 创建 CMD 元素 `sW*0.5 x (sH*0.6-45)`
5. 应用默认命令，显示版本信息

**关闭动画**: 窗格缩小为标题栏 → 销毁

### dgsCreateAnimationWindow(...)

通用动画窗口创建函数。窗口从中心小尺寸弹入到目标位置/尺寸。

**参数**: 与 `dgsCreateWindow` 相同，额外支持第6个参数 `relative` (bool)。

**动画序列**: 60x25 (OutQuad, 200ms) → 目标尺寸 (InQuad, 200ms) → 回调 `onAnimationWindowCreate`

---

## onAnimationWindowCreate 回调

根据 `window` 参数执行不同初始化：

### Network Status 窗口 (netSystem)
- 创建上传/下载/丢包率标签和折线图
- 渲染函数通过 `onDgsElementRender` 实时更新网络图表

### DX Status 窗口 (dxStatus)
- 创建 GridList 显示 `dxGetStatus()` 数据
- 通过 `onClientRender` 每帧更新

### Performance Browser 窗口 (performanceBrowser)
- 左侧类别列表 (GridList)，右侧详情面板
- 支持切换查看不同性能类别: Lua memory, Lib memory, Lua timing, Packet usage
- 通过 `getPerformanceStats` 获取数据

### About DGS 窗口
- 通过 `createAboutDGS` 函数 (`/aboutdgs` 命令触发)
- 从 GitHub README.md 加载内容到 Memo 显示

---

## 游标管理系统

```lua
dgsShowCursor(bool, code)
```

管理多个系统对鼠标游标的竞争：

- 通过 `cursorManager[code] = bool` 追踪每个系统的状态
- 只要有任何系统需要显示游标 (`bool=true`)，游标就显示
- 所有系统都不需要时，隐藏游标

**使用 code 示例**: `"cmd"`, `"net"`, `"dx"`, `"performance"`

---

## 元素销毁清理

```lua
addEventHandler("onDgsDestroy", resourceRoot, function()
    if source == cmdSystem["window"] then
        dgsShowCursor(false, "cmd")
    elseif source == netSystem["window"] then
        dgsShowCursor(false, "net")
    -- ... 各类窗口对应的 cursor 清理
    end
end)
```

---

## 内部数据 (CMD 元素)

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxcmd"` | 插件标识 |
| `readOnlyCaretShow` | bool | `true` | 只读模式显示光标 |
| `textSize` | table | `{1.3, 1.3}` | 文本缩放 |
| `bgColor` | number | `tocolor(0,0,0,180)` | 半透明黑色背景 |
| `textColor` | number | `tocolor(255,255,255,255)` | 白色文字 |
| `caretColor` | number | `tocolor(255,255,255,255)` | 白色光标 |
| `leading` | number | `20` | 行间距 |
| `preName` | string | `""` | 前缀名 |
| `commandHandlers` | table | `{}` | 命令处理器表 |
| `whitelist` | table | `cmdBaseWhiteList` | 白名单 |
| `cmdHistory` | table | `{[0]=""}` | 命令历史 |
| `cmdCurrentHistory` | number | `0` | 当前历史索引 |
| `enableCommandInfo` | bool | `true` | 是否显示命令执行信息 |
| `cmdEdit` | element | Edit元素 | 输入栏引用 |
| `childOutsideHit` | bool | `true` | 允许点击穿透 |

---

## 使用示例

```lua
-- 创建 CMD 控制台
local cmd = dgsCreateCmd(0, 0, 400, 300, false)

-- 注册自定义命令
dgsCmdAddCommandHandler(cmd, "hello", function(cmd, ...)
    outputCmdMessage(cmd, "Hello, World!")
end)

dgsCmdAddCommandHandler(cmd, "setcolor", function(cmd, r, g, b)
    outputCmdMessage(cmd, string.format("Setting color to R=%s G=%s B=%s", r, g, b))
end)

-- 全局注册 (可被后续创建的 CMD 自动应用)
dgsCmdAddCommandHandler("globalcmd", function(cmd)
    outputCmdMessage(cmd, "This is a global command")
end)

-- 应用所有全局命令到 CMD
dgsCmdApplyDefaultCommands(cmd)

-- 输出消息
outputCmdMessage(cmd, "Welcome to DGS CMD Console!")

-- 获取输入框元素
local edit = dgsCmdGetEdit(cmd)

-- 移除命令
dgsCmdRemoveCommandHandler(cmd, "hello", handlerFunc)

-- 打开内置 DGS CMD 窗口
executeCommandHandler("dgscmd")  -- 或聊天输入 /dgscmd
```

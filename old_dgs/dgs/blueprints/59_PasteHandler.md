# 59 - PasteHandler 插件蓝图

## 基本信息

- **插件名称**: PasteHandler (剪贴板粘贴处理器)
- **插件类型**: `dgs-dxpastehandler`
- **源文件**: `plugin/pasteHandler/pasteHandler.lua`
- **HTML 文件**: `plugin/pasteHandler/pasteHandler.html`
- **分类**: 输入 / 系统剪贴板

---

## 功能概述

PasteHandler 提供了在 MTA 中访问系统剪贴板的能力。它通过创建一个隐藏的 CEF (Chromium Embedded Framework) 浏览器元素，利用 HTML 的 `paste` 事件捕获剪贴板内容，然后通过触发自定义的 `DGSI_Paste` 事件将数据传回 Lua 端。支持粘贴文本字符串和文件（Base64 编码的二进制数据）。

---

## Setter / Getter 函数

### 启用/禁用

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsPasteHandlerSetEnabled(state)` | state: boolean | boolean | 启用或禁用粘贴处理器 |
| `dgsPasteHandlerIsEnabled()` | - | boolean | 检查粘贴处理器是否已启用 |

**启用时的内部流程**:
1. 创建隐藏的 CEF 浏览器 (1x1 px, 透明, 无焦点)
2. 设置 `asPlugin = "dgs-dxpastehandler"`
3. 设置 `isReady = false`
4. 在 `onClientBrowserCreated` 时加载 `http://mta/local/plugin/pasteHandler/pasteHandler.html`
5. 在 `onClientBrowserDocumentReady` 时设置 `isReady = true`
6. 注册 `DGSI_Paste` 事件处理器
7. 触发 `onDgsPluginCreate`

### 焦点控制

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsPasteHandlerSetFocused(state)` | state: boolean | boolean | 聚焦/失焦粘贴处理器的浏览器 |
| `dgsPasteHandlerIsFocused()` | - | boolean | 检查粘贴处理器的浏览器是否获得焦点 |

**注意**: `dgsPasteHandlerSetFocused(true)` 需要浏览器已存在且文档就绪才能正常工作。

---

## 事件处理

### DGSI_Paste (内部事件)

从 CEF 浏览器触发，由 HTML 页面中的 JavaScript 调用：

```lua
addEventHandler("DGSI_Paste", GlobalPasteHandler, function(data, theType)
    if theType == "file" then
        local result = decodeString("base64", split(data, ",")[2])
        return dgsTriggerEvent("onDgsPaste", resourceRoot, result, theType)
    elseif theType == "string" then
        return dgsTriggerEvent("onDgsPaste", resourceRoot, data, theType)
    end
end)
```

| theType 值 | data 格式 | 处理方式 |
|-----------|-----------|----------|
| `"string"` | 纯文本 | 直接转发到 `onDgsPaste` |
| `"file"` | Base64 Data URL (`data:...;base64,...`) | 解码 Base64 后转发到 `onDgsPaste` |

### onDgsPaste (公开事件)

```lua
dgsTriggerEvent("onDgsPaste", resourceRoot, result, theType)
```

| 参数 | 类型 | 说明 |
|------|------|------|
| result | string/binary | 粘贴的数据内容 |
| theType | string | `"string"` 或 `"file"` |

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxpastehandler"` |
| `isReady` | boolean | 浏览器文档是否加载就绪 |

---

## 内部架构

```
用户按 Ctrl+V
    ↓
CEF 浏览器接收 paste 事件 → pasteHandler.html (JS)
    ↓                       处理 clipboardData: 文本 / 文件
    ↓                       调用 MTA 函数 DGSI_Paste(data, type)
    ↓
Lua: DGSI_Paste 事件处理器
    ↓
解析数据:
  - "string" → 直接转发
  - "file"   → Base64 解码 (去掉 "data:...;base64," 前缀)
    ↓
dgsTriggerEvent("onDgsPaste", ...)
    ↓
用户资源中的事件处理器接收
```

---

## 事件

| 事件 | 触发时机 | 参数 |
|------|----------|------|
| `onDgsPluginCreate` | 粘贴处理器创建时 | element, sourceResource |
| `DGSI_Paste` | CEF 浏览器接收到粘贴事件 (内部) | data, theType |
| `onDgsPaste` | 粘贴数据已处理，转发给用户 (公开) | resourceRoot, result, theType |
| `onClientBrowserCreated` | CEF 浏览器创建完成 (内部) | - |
| `onClientBrowserDocumentReady` | HTML 页面加载完成 (内部) | - |

---

## 依赖

- **HTML 文件**: `plugin/pasteHandler/pasteHandler.html`
- 依赖 MTA CEF 浏览器功能 (`createBrowser`, `focusBrowser`, `loadBrowserURL` 等)
- 依赖 `http://mta/local/` 本地 HTTP 服务器（MTA 内置）
- 工具函数: `split`, `decodeString`

---

## 使用示例

```lua
-- 启用粘贴处理器
dgsPasteHandlerSetEnabled(true)

-- 监听粘贴事件
addEventHandler("onDgsPaste", root, function(data, dataType)
    if dataType == "string" then
        outputChatBox("粘贴的文本: " .. data)
        -- 将文本插入到当前焦点编辑框
        local focusedEdit = dgsGetFocusedEdit()
        if focusedEdit then
            dgsSetText(focusedEdit, data)
        end
    elseif dataType == "file" then
        outputChatBox("粘贴的文件数据，大小: " .. #data .. " bytes")
        -- 可以将二进制数据保存为文件等
    end
end)

-- 需要粘贴时聚焦到处理器
dgsPasteHandlerSetFocused(true)

-- 检查状态
if dgsPasteHandlerIsEnabled() then
    print("粘贴处理器已启用")
end

-- 之后检查是否获得焦点
if dgsPasteHandlerIsFocused() then
    print("处理器获得焦点，可以接收粘贴")
end

-- 禁用
dgsPasteHandlerSetEnabled(false)
```

---

## 注意事项

1. **全局单例**: PasteHandler 是全局单例 (`GlobalPasteHandler`)，只能存在一个实例
2. **焦点机制**: 浏览器必须获得焦点才能接收 Ctrl+V 事件。调用 `dgsPasteHandlerSetFocused(true)` 会将焦点转移到隐藏浏览器，这可能会影响用户正在交互的界面元素
3. **浏览器加载时序**: CEF 浏览器创建和文档加载是异步的，`isReady` 标记在 `onClientBrowserDocumentReady` 后才为 true
4. **局限性**: PasteHandler 依赖于 CEF 浏览器接收剪贴板事件，这仅在 MTA 客户端支持 CEF 且浏览器获得焦点时才有效
5. **文件数据格式**: 文件粘贴数据以 Data URL 格式 (`data:[mime];base64,[data]`) 传输，解析时提取 Base64 部分进行解码
6. **`isReady` 使用**: 虽然设置了 `isReady` 标志，但当前代码中没有任何公开 API 查询这个状态，用户资源需要自己管理粘贴时序

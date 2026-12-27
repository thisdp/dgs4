# DGS QRCode 插件蓝图

## 基本信息

- **插件名称**: QRCode (二维码生成)
- **插件类型**: `dgs-dxqrcode`
- **文件位置**: `plugin/QRCode.lua`
- **分类**: 工具
- **依赖**: 服务端 `DGSI_RequestQRCode` / `DGSI_ReceiveQRCode` 网络事件，api.qrserver.com 外部 API

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────┐
│                      客户端 (QRCode.lua)                      │
│                                                              │
│  dgsRequestQRCode(str, w, h)                                │
│       │                                                      │
│       ├── urlEncode(str)                                     │
│       ├── dxCreateTexture(w, h) → 占位纹理                   │
│       ├── 加入 QRCodeQueue[index]                            │
│       └── triggerServerEvent("DGSI_RequestQRCode", ...)     │
│                                                              │
│  ┌────────────────────┼───────────────────────────────────┐  │
│  │           服务端 (server.lua)                           │  │
│  │                                                        │  │
│  │  fetchRemote("https://api.qrserver.com/v1/create-qr-code/") │
│  │       │                                                │  │
│  │       └── triggerClientEvent("DGSI_ReceiveQRCode",...) │  │
│  └────────────────────┼───────────────────────────────────┘  │
│                       │                                      │
│  addEventHandler("DGSI_ReceiveQRCode", ...)                  │
│       │                                                      │
│       ├── dxCreateTexture(data) → 临时纹理                   │
│       ├── dxGetTexturePixels(tmp)                            │
│       ├── dxSetTexturePixels(QRCode, pixels)                 │
│       ├── destroyElement(tmp)                                │
│       └── dgsSetData(QRCode, "loaded", true)                │
│                                                              │
│  dgsTriggerEvent("onDgsQRCodeLoad", QRCode, isSuccess)       │
└──────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxqrcode")
```

---

## 导出函数

### dgsRequestQRCode(str, w, h)

向服务端请求生成二维码。

| 参数 | 类型 | 说明 |
|------|------|------|
| `str` | string | 要编码的文本/URL |
| `w` | number | 二维码宽度 (默认 128) |
| `h` | number | 二维码高度 (默认 128) |

**返回值**: `element` -- 二维码纹理元素 (初始为空白占位)

**内部流程**:
1. 对字符串进行 URL 编码 (`urlEncode`)
2. 创建占位纹理 (`dxCreateTexture`)
3. 设置插件数据: `asPlugin = "dgs-dxqrcode"`, `data = {原始字符串, 编码后字符串}`, `loaded = false`
4. 将纹理放入全局队列 `QRCodeQueue`，分配一个空位索引
5. 触发服务端事件 `DGSI_RequestQRCode`，传递编码字符串、宽高和队列索引
6. 触发 `onDgsPluginCreate` 事件

---

### dgsGetQRCodeLoaded(QRCode)

检查二维码是否已加载完成。

| 参数 | 类型 | 说明 |
|------|------|------|
| `QRCode` | element | 二维码纹理元素 |

**返回值**: `bool` -- true 表示已加载完成

---

## 数据结构

### QRCodeQueue (全局)

```lua
QRCodeQueue = {}
-- 稀疏数组，索引与 triggerServerEvent 传递的 index 对应
-- 用于服务端响应时通过索引找回对应的客户端纹理元素
```

### 纹理元素内部数据

| 数据键 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxqrcode"` |
| `data` | table | `{originalStr, encodedStr}` -- 原始字符串和编码后字符串 |
| `loaded` | bool | 是否已加载完成 |

---

## 网络通信

### 客户端 → 服务端

```
triggerServerEvent("DGSI_RequestQRCode", localPlayer, encodedStr, w, h, index)
```

### 服务端处理 (server.lua 中)

服务端收到请求后，调用 `fetchRemote` 访问外部 API：
```
https://api.qrserver.com/v1/create-qr-code/?size={w}x{h}&data={encodedStr}
```
获取到图片数据后，服务端回传。

### 服务端 → 客户端

```
triggerClientEvent(player, "DGSI_ReceiveQRCode", player, data, isSuccess, index)
```

### 客户端接收处理

```lua
addEventHandler("DGSI_ReceiveQRCode", localPlayer, function(data, isSuccess, index)
    local QRCode = QRCodeQueue[index]
    QRCodeQueue[index] = nil
    if isSuccess and isElement(QRCode) then
        local tmp = dxCreateTexture(data)
        local pixels = dxGetTexturePixels(tmp)
        destroyElement(tmp)
        dxSetTexturePixels(QRCode, pixels)
        dgsSetData(QRCode, "loaded", true)
    end
    dgsTriggerEvent("onDgsQRCodeLoad", QRCode, isSuccess)
end)
```

纹理像素通过临时纹理中转：`data → dxCreateTexture → dxGetTexturePixels → dxSetTexturePixels(目标)`。

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | QRCode 纹理创建时 |
| `onDgsQRCodeLoad` | QRCode, isSuccess | 服务端返回数据后 (成功或失败) |

---

## 外部依赖

| 依赖 | 类型 | 说明 |
|------|------|------|
| api.qrserver.com | 外部 HTTP API | 二维码生成服务 (https://api.qrserver.com/v1/create-qr-code/) |
| fetchRemote | MTA 函数 | 服务端 HTTP 请求 |
| triggerServerEvent / triggerClientEvent | MTA 联网 | 客户端-服务端通信 |

---

## 使用示例

```lua
-- 请求生成二维码
local qr = dgsRequestQRCode("https://github.com/thisdp/dgs", 256, 256)

-- 在 Image 中显示
local img = dgsCreateImage(100, 100, 256, 256, qr, false)

-- 监听加载完成
addEventHandler("onDgsQRCodeLoad", qr, function(qrCode, isSuccess)
    if isSuccess then
        outputChatBox("QRCode loaded successfully!")
    else
        outputChatBox("QRCode failed to load")
    end
end)

-- 检查加载状态
if dgsGetQRCodeLoaded(qr) then
    print("QRCode is ready")
end
```

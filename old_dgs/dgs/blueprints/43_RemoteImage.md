# DGS RemoteImage 插件蓝图

## 基本信息

- **插件名称**: RemoteImage (远程图片加载)
- **插件类型**: `dgs-dxremoteimage`
- **文件位置**: `plugin/remoteImage.lua`
- **分类**: 网络
- **依赖**: MTA `fetchRemote`, 浏览器域名白名单系统, 内置 Shader

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────┐
│                    dgsCreateRemoteImage(website)              │
│                                                              │
│  ┌─────────────────────────────────────────────────────┐     │
│  │           loadState 状态机 (4 种状态)                │     │
│  │                                                     │     │
│  │  0: unloaded ──► 1: loading ──► 2: loaded          │     │
│  │       ▲               │              │              │     │
│  │       │               ▼              │ (onClientElementDestroy) │
│  │       └──── 3: failed  ◄─────────────┘              │     │
│  │                                                     │     │
│  └─────────────────────────────────────────────────────┘     │
│                                                              │
│  ┌─────────────────────────────────────────────────────┐     │
│  │             Shader 占位渲染系统                      │     │
│  │  textureRef → remoteImagePlaceHolder (fx)           │     │
│  │  ┌──────────────┬──────────────┬────────────────┐   │     │
│  │  │ unloadedTex  │ loadingTex   │  failedTex     │   │     │
│  │  │ (transparent)│ (transparent)│ (transparent)  │   │     │
│  │  └──────────────┴──────────────┴────────────────┘   │     │
│  └─────────────────────────────────────────────────────┘     │
│                                                              │
│  ┌─────────────────────────────────────────────────────┐     │
│  │              域名安全白名单检查                      │     │
│  │  parseHostFromURL → isBrowserDomainBlocked           │     │
│  │       └── 如果被阻止 → requestBrowserDomains(弹窗)   │     │
│  └─────────────────────────────────────────────────────┘     │
└──────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxremoteimage")
```

---

## 导出函数

### 创建函数

#### dgsCreateRemoteImage(website)

创建一个远程图片加载器 (Shader 元素)。

| 参数 | 类型 | 说明 |
|------|------|------|
| `website` | string/nil | 要加载的图片 URL (可选，可后续请求) |

**返回值**: `element` (shader 元素)

**初始化行为**:
- 创建 shader (`remoteImagePlaceHolder`)
- 注册 `onClientElementDestroy` 清理逻辑
- 复制默认图片表到 `defaultImages`
- 初始 `loadState = 0` (unloaded)
- 初始 `textureRef = unloadedTex`
- 如果传入了 `website`，自动调用 `dgsRemoteImageRequest`

**触发事件**: `onDgsPluginCreate`

---

### 请求与加载

#### dgsRemoteImageRequest(remoteImage, website, forceReload)

发起远程图片下载请求。

| 参数 | 类型 | 说明 |
|------|------|------|
| `remoteImage` | element | RemoteImage 元素 |
| `website` | string | 图片 URL |
| `forceReload` | bool | 如果正在加载中，是否强制重新加载 (默认 false) |

**流程**:
1. 检查 `loadState`：如果为 1 (loading)，且非 forceReload，返回 false
2. 如果 forceReload 且正在加载，先调用 `dgsRemoteImageAbort`
3. 解析 URL 主机名 (`parseHostFromURL`)
4. 检查域名是否在黑名单 (`isBrowserDomainBlocked`)
5. 如果被阻止：弹窗请求用户授权 (`requestBrowserDomains`)
   - 用户同意 → 继续请求
   - 用户拒绝 → loadState=3 (failed)，更新 shader 显示 failed 纹理
6. 如果允许：调用 `dgsRemoteImageDoRequest`

---

#### dgsRemoteImageDoRequest(remoteImage, website)

执行实际的 fetchRemote 请求。

| 参数 | 类型 | 说明 |
|------|------|------|
| `remoteImage` | element | RemoteImage 元素 |
| `website` | string | 图片 URL |

**实现细节**:
- 使用 `fetchRemote(website, {queueName = tostring(remoteImage)}, callback)`
- 每个 RemoteImage 使用独立的下载队列 (`tostring(remoteImage)` 作为队列名)
- 保存 `fetchRemoteHandler` 用于后续可能的中止操作

---

#### dgsRemoteImageAbort(remoteImage)

中止正在进行的远程图片请求。

| 参数 | 类型 | 说明 |
|------|------|------|
| `remoteImage` | element | RemoteImage 元素 |

**行为**:
- 获取 `fetchRemoteHandler`
- 通过 `getRemoteRequests()` 查找请求索引
- 调用 `abortRemoteRequest` 中止

---

#### dgsOnRemoteImageReceive(remoteImage, data, response)

接收远程图片数据的内部回调。

| 参数 | 类型 | 说明 |
|------|------|------|
| `remoteImage` | element | RemoteImage 元素 |
| `data` | string | 图片二进制数据 |
| `response` | table | fetchRemote 响应对象 (含 `.success` 字段) |

**处理流程**:

**成功时 (`response.success`)**:
1. 销毁旧的 `textureRef` (如果不是默认纹理)
2. 通过 `dxCreateTexture(data)` 创建新纹理
3. 设置纹理的 `DGSContainer = remoteImage` 元数据
4. 注册 `onClientElementDestroy` 监听：当纹理被意外销毁时，自动将 loadState 重置为 0，shader 切回 unloadedTex
5. `loadState = 2` (loaded)
6. 更新 shader 的 `textureRef` 指向新纹理

**失败时**:
1. `loadState = 0` (注意: 代码中设置为 0 而非 3)
2. Shader 切回 `unloadedTex`

**触发事件**: `onDgsRemoteImageLoad(remoteImage, response)`

---

### 查询函数

#### dgsGetRemoteImageLoadState(remoteImage)

获取加载状态。

| 返回值 | 含义 |
|--------|------|
| 0 | unloaded -- 未加载 |
| 1 | loading -- 加载中 |
| 2 | loaded -- 加载成功 |
| 3 | failed -- 加载失败 |

---

#### dgsRemoteImageGetTexture(remoteImage)

获取当前显示的纹理元素。

**返回值**: `element` (纹理元素) -- 注意可能是默认占位纹理

---

## 数据结构

### remoteImageDefaultImages (全局配置)

```lua
remoteImageDefaultImages = {
    unloadedTex = DGSBuiltInTex.transParent_1x1,  -- 未加载占位图
    loadingTex  = DGSBuiltInTex.transParent_1x1,  -- 加载中占位图
    failedTex   = DGSBuiltInTex.transParent_1x1,  -- 失败占位图
}
```

可以通过修改此全局表来更换默认占位图。

### 元素内部数据

| 数据键 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxremoteimage"` |
| `defaultImages` | table | 默认图片表的副本 (独立于全局配置) |
| `loadState` | number | 0=unloaded, 1=loading, 2=loaded, 3=failed |
| `textureRef` | element | 当前使用的纹理元素 |
| `fetchRemoteHandler` | userdata/nil | fetchRemote 的请求句柄 |

---

## 内部 Shader

RemoteImage 元素本身是一个 dxShader，使用简单占位 Shader 代码：

```hlsl
texture textureRef;
technique remoteImage {
    Pass P0 {
        Texture[0] = textureRef;
    }
}
```

Shader 内部变量 `textureRef` 在状态变化时通过 `dxSetShaderValue` 动态切换，指向当前状态的纹理。

---

## 销毁清理

```lua
addEventHandler("onClientElementDestroy", remoteImage, function()
    dgsRemoteImageAbort(remoteImage)
    local textureRef = dgsElementData[source].textureRef
    if isElement(textureRef) then
        if textureRef 不是默认占位纹理 then
            destroyElement(textureRef)
        end
    end
end)
```

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | RemoteImage 创建时 |
| `onDgsRemoteImageLoad` | remoteImage, response | 远程图片加载完成时 (成功或失败) |

`response` 对象包含 `.success` (bool) 和 `.statusCode` 等字段。

---

## 使用示例

```lua
-- 创建远程图片加载器
local remoteImg = dgsCreateRemoteImage()

-- 发起加载请求
dgsRemoteImageRequest(remoteImg, "https://example.com/image.png")

-- 在 Image 中显示
local img = dgsCreateImage(100, 100, 512, 512, remoteImg, false)

-- 查询加载状态
local state = dgsGetRemoteImageLoadState(remoteImg)
-- 0=unloaded, 1=loading, 2=loaded, 3=failed

-- 获取实际纹理
local tex = dgsRemoteImageGetTexture(remoteImg)

-- 监听加载完成
addEventHandler("onDgsRemoteImageLoad", remoteImg, function(ri, response)
    if response.success then
        outputChatBox("Image loaded!")
    else
        outputChatBox("Failed: " .. (response.statusCode or "unknown"))
    end
end)

-- 强制重新加载
dgsRemoteImageRequest(remoteImg, "https://example.com/new_image.png", true)

-- 中止加载
dgsRemoteImageAbort(remoteImg)

-- 修改默认占位图
remoteImageDefaultImages.failedTex = myCustomErrorTexture
```

# DGS Media 插件蓝图

## 基本信息

- **插件名称**: Media (媒体播放器)
- **插件类型**: `dgs-dxmedia`
- **文件位置**: `plugin/media.lua`
- **分类**: 媒体
- **依赖**: MTA CEF (Chromium Embedded Framework) Browser, `html/media.html`

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                     dgsCreateMediaBrowser(w, h, transparent)     │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │               CEF Browser (MTA createBrowser)             │    │
│  │  ┌────────────────────────────────────────────────────┐  │    │
│  │  │           html/media.html (JS控制层)                │  │    │
│  │  │  ┌──────────────────────────────────────────────┐  │  │    │
│  │  │  │  HTML5 <video> / <audio> / <img> Element     │  │  │    │
│  │  │  │  - setCurrentTime / setSpeed / setLooped    │  │  │    │
│  │  │  │  - setFullScreen / setFilled / setSize      │  │  │    │
│  │  │  │  - createListener (MTA事件回传)              │  │  │    │
│  │  │  └──────────────────────────────────────────────┘  │  │    │
│  │  └────────────────────────────────────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                 functionBuffer (延迟执行队列)              │    │
│  │  浏览器未就绪时的操作会缓存在此，就绪后批量执行             │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

**注意**: Media 元素不会被 DGS 渲染器直接绘制，需要将其设置到其他 DGS 元素(如 `dgs-dximage`)中来显示。

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxmedia")
DGSI_RegisterMaterialType("dgs-dxmedia", "texture")

addEvent("onDgsMediaPlay", true)
addEvent("onDgsMediaPause", true)
addEvent("onDgsMediaStop", true)
addEvent("onDgsMediaLoaded", true)
addEvent("onDgsMediaTimeUpdate", true)
addEvent("onDgsMediaBrowserReturn", true)
```

---

## 导出函数

### 创建函数

#### dgsCreateMediaBrowser(w, h, transparent)

创建一个媒体浏览器 (CEF Browser 包装)。

| 参数 | 类型 | 说明 |
|------|------|------|
| `w` | number | 浏览器宽度 (像素) |
| `h` | number | 浏览器高度 (像素) |
| `transparent` | bool | 是否透明背景 (可选) |

**返回值**: `element` (browser 元素，类型标记为 `dgs-dxmedia`)

**初始化行为**:
1. 通过 `createBrowser(w, h, true, transparent)` 创建 MTA CEF 浏览器
2. 设置元素类型为 `dgs-dxmedia`
3. 存储初始状态: `size`, `sourcePath=false`, `fullscreen=false`, `filled=true`, `looped=false`, `speed=1`
4. `duration=false`, `current=false`
5. 注册 `onClientBrowserCreated`: 加载 `html/media.html`
6. 注册 `onClientBrowserDocumentReady`: 设置 `started=true`，执行 `functionBuffer` 队列中的所有待执行操作

---

### 媒体加载

#### dgsMediaLoadMedia(media, pathOrData, theType, sourceRes)

加载媒体源到 Media 元素。

| 参数 | 类型 | 说明 |
|------|------|------|
| `media` | element | Media 元素 |
| `pathOrData` | string | 文件路径 (相对于资源) 或图片像素数据 |
| `theType` | string | 媒体类型: `"AUDIO"` / `"VIDEO"` / `"IMAGE"` / `"IMAGEDATA"` |
| `sourceRes` | resource | 源资源 (可选，默认为当前资源) |

**DGSMediaType 映射**:
| 参数值 | HTML 标签 | 说明 |
|--------|-----------|------|
| `AUDIO` | `<audio>` | 音频文件 |
| `VIDEO` | `<video>` | 视频文件 |
| `IMAGE` | `<img>` | 图片文件 |
| `IMAGEDATA` | `<img>` | 图片像素数据 (通过 Data URL) |

**加载流程**:
1. 如果浏览器未就绪 (`started=false`)，将操作缓存到 `functionBuffer`，返回
2. 调用 `dgsMediaClearMedia` 清理当前媒体
3. 根据 theType 构造不同的 JavaScript 代码注入浏览器：

| theType | 注入的 JS 逻辑 |
|---------|---------------|
| `IMAGE` | 创建 `<img>`, src=http://mta/路径, 设置宽高 |
| `IMAGEDATA` | 创建 `<img>`, src=Data URL (通过 `dgsToDataUrl`), 设置宽高 |
| `AUDIO/VIDEO` | 创建 `<audio>/<video>`, 创建 `<source>` 子元素, 设置宽高 |

4. 恢复已设置的属性: fullscreen, filled, looped
5. 触发 `onDgsMediaLoaded` 事件

---

#### dgsMediaClearMedia(media)

清除当前加载的媒体内容。

#### dgsMediaGetMediaPath(media)

获取当前加载的媒体路径。

---

### 播放控制

#### dgsMediaPlay(media)

开始播放。

#### dgsMediaPause(media)

暂停播放。

#### dgsMediaStop(media)

停止播放。

**注意**: 这些函数在未加载媒体源时调用会报错 (检查 `sourcePath`)。

---

### 播放设置

#### dgsMediaSetSpeed(media, speed)

设置播放速度倍率。

#### dgsMediaGetSpeed(media)

获取播放速度倍率。

---

#### dgsMediaSetLooped(media, state)

设置是否循环播放。

#### dgsMediaGetLooped(media)

获取是否循环播放。

---

#### dgsMediaSetFullScreen(media, state)

设置是否全屏显示。

#### dgsMediaGetFullScreen(media)

获取是否全屏显示。

---

#### dgsMediaSetFilled(media, state)

设置是否填充模式 (铺满区域)。

#### dgsMediaGetFilled(media)

获取是否填充模式。

---

#### dgsMediaSetSize(media, w, h)

设置媒体浏览器的尺寸。同时会调用 `resizeBrowser` 调整 CEF 浏览器大小。

---

### 时间查询/设置

#### dgsMediaGetDuration(media)

获取媒体总时长。

**返回值**: `number` (秒) 或 `false` (未加载)

---

#### dgsMediaGetCurrentPosition(media)

获取当前播放位置。

**返回值**: `number` (秒) 或 `false`

---

#### dgsMediaSetCurrentPosition(media, position)

设置当前播放位置 (跳转)。

**注意**: 注释中提到此功能可能因 CEF 未加载视频缓冲区而失败。

---

## JavaScript 指令集

Lua 侧与浏览器 JS 侧的通信通过 `executeBrowserJavascript` 进行，使用预定义的 JS 指令模板：

```lua
local JS = {
    clearelement = "clearMedia()",
    playelement = "playMedia()",
    pauseelement = "pauseMedia()",
    stopelement = "stopMedia()",
    setFullScreen = "setFullScreen(REP1)",
    setFilled = "setFilled(REP1)",
    setSize = "setSize(REP1,REP2)",
    setLooped = "setLooped(REP1)",
    setTime = "setCurrentTime(REP1)",
    setSpeed = "setSpeed(REP1)",
}
```

`REP1` / `REP2` 在执行前通过 `string.gsub` 替换为实际参数值。

---

## functionBuffer 延迟执行机制

由于 CEF 浏览器的创建和页面加载是异步的，在浏览器 `onClientBrowserDocumentReady` 之前调用任何操作函数，都会被缓存到 `functionBuffer` 数组：

```lua
-- 典型的缓存格式
table.insert(buffer, {[0] = 函数引用, 参数1, 参数2, ...})

-- 浏览器就绪后批量执行
for k, v in ipairs(dgsElementData[source].functionBuffer) do
    v[0](unpack(v))
end
```

---

## 内部数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxmedia"` | 插件类型标识 |
| `size` | table | `{w, h}` | 浏览器尺寸 |
| `sourcePath` | string/false | `false` | 加载的媒体路径 |
| `fullscreen` | bool | `false` | 全屏状态 |
| `filled` | bool | `true` | 填充模式 |
| `looped` | bool | `false` | 循环播放 |
| `speed` | number | `1` | 播放速度 |
| `functionBuffer` | table | `{}` | 未就绪时的操作队列 |
| `started` | bool | `nil→true` | 浏览器是否已就绪 |
| `duration` | number/false | `false` | 媒体总时长 (来自 JS 的 onDgsMediaLoaded) |
| `current` | number/false | `false` | 当前播放位置 (来自 JS 的 onDgsMediaTimeUpdate) |

---

## HTML 依赖

`html/media.html` -- 媒体控制页面，提供以下 JS 函数：
- `clearMedia()` -- 清除当前媒体元素
- `playMedia()` / `pauseMedia()` / `stopMedia()` -- 播放控制
- `setFullScreen(state)` / `setFilled(state)` / `setSize(w, h)` -- 显示设置
- `setLooped(state)` / `setCurrentTime(pos)` / `setSpeed(speed)` -- 播放参数
- `createListener(element)` -- 为媒体元素创建 MTA 事件监听器

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | Media 元素创建时 |
| `onDgsMediaPlay` | media | 开始播放时 |
| `onDgsMediaPause` | media | 暂停时 |
| `onDgsMediaStop` | media | 停止时 |
| `onDgsMediaLoaded` | media, duration | 媒体加载完成时 (由 JS 触发) |
| `onDgsMediaTimeUpdate` | media, currentTime | 播放时间更新时 (由 JS 触发) |
| `onDgsMediaBrowserReturn` | media | 浏览器返回时 |

---

## 使用示例

```lua
-- 创建媒体浏览器
local media = dgsCreateMediaBrowser(640, 480, false)

-- 加载视频文件
dgsMediaLoadMedia(media, "videos/intro.mp4", "VIDEO")

-- 在 Image 中显示 (Media 需要挂载到其他元素才能渲染)
local img = dgsCreateImage(100, 100, 640, 480, media, false)

-- 播放控制
dgsMediaPlay(media)
dgsMediaSetSpeed(media, 1.5)
dgsMediaSetLooped(media, true)

-- 查询信息
local duration = dgsMediaGetDuration(media)
local pos = dgsMediaGetCurrentPosition(media)

-- 加载音频
dgsMediaLoadMedia(media, "music/bgm.mp3", "AUDIO")

-- 加载网络图片
dgsMediaLoadMedia(media, "images/logo.png", "IMAGE")

-- 监听事件
addEventHandler("onDgsMediaLoaded", media, function()
    outputChatBox("Media loaded, duration: " .. dgsMediaGetDuration(source))
end)

addEventHandler("onDgsMediaTimeUpdate", media, function(current)
    -- current 为当前播放秒数
end)
```

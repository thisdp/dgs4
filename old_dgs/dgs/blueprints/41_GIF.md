# DGS GIF 插件蓝图

## 基本信息

- **插件名称**: GIF (动图解码与播放)
- **插件类型**: `dgs-dxgif`
- **文件位置**: `plugin/gif.lua`
- **分类**: 媒体
- **依赖**: MTA dxCreateTexture, dxCreateFont 等渲染 API

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                        dgsCreateGIF(path)                        │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                   dgsGIFDecode (解析)                     │    │
│  │  ┌──────────────┬──────────────┬──────────────────────┐  │    │
│  │  │  文件读取     │  GIF 解析器  │  帧元数据提取        │  │    │
│  │  │  (fileRead)  │  (纯Lua实现) │  (framesMeta/delays) │  │    │
│  │  └──────────────┴──────────────┴──────────────────────┘  │    │
│  └──────────────────────────────────────────────────────────┘    │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                  Background Decode Queue (协程)           │    │
│  │  ┌──────────┬──────────┬──────────┬────────────────────┐ │    │
│  │  │  LZW解码  │  去隔行  │ 像素写入  │  纹理生成 (DDS)    │ │    │
│  │  │ (yield)  │ (yield)  │ (yield)  │  dxCreateTexture   │ │    │
│  │  └──────────┴──────────┴──────────┴────────────────────┘ │    │
│  └──────────────────────────────────────────────────────────┘    │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                 Custom Texture Renderer                   │    │
│  │   每帧渲染时 → 计算当前帧ID → 取纹理 → dxDrawImage       │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxgif")
addEvent("onDgsGIFPlay", true)
addEvent("onDgsGIFStop", true)
```

---

## 导出函数

### 创建与解码

#### dgsCreateGIF(pathOrData, lazyLoad)

创建 GIF 元素，自动解析 GIF 文件/二进制数据为帧元数据。

| 参数 | 类型 | 说明 |
|------|------|------|
| `pathOrData` | string | GIF 文件路径 (相对于当前资源) 或 GIF 二进制字符串 |
| `lazyLoad` | bool | 是否延迟解码 (默认 true=协程逐帧解码, false=立即全部解码) |

**内部数据**:
| 数据键 | 说明 |
|--------|------|
| `frames` | 帧纹理数组 (初始每个元素为 nil，解码后替换为 texture) |
| `framesMeta` | 帧元数据 ({left, top, iw, ih, palette, gce, ...}) |
| `delays` | 每帧延迟时间 (ms) |
| `size` | {width, height} |
| `imageCount` | 总帧数 |
| `decodedUpTo` | 已解码到的帧编号 |
| `prevCanvas` | 前一帧画布 (解码过程中使用) |
| `currentFrame` | 当前播放帧 |
| `playing` | 播放状态 |
| `loop` | 循环播放 (默认 true) |
| `lazyLoad` | 延迟加载标志 |
| `speed` | 播放速度倍率 (默认 1) |

**触发事件**: `onDgsPluginCreate`

---

#### dgsGIFDecode(input, maxFrames)

纯 Lua 实现的 GIF 解析器。支持 GIF87a 和 GIF89a 格式。

| 参数 | 类型 | 说明 |
|------|------|------|
| `input` | string | 文件路径或 GIF 二进制数据 |
| `maxFrames` | number | 最大解码帧数 (默认无限制 `math.huge`) |

**返回值**: `framesMeta, delays, width, height, prevCanvas, globalPalette, bgIndex`

**解析特性**:
- 支持全局/局部调色板 (GCT/LCT)
- 支持 LZW 压缩解码
- 支持隔行扫描 (interlaced) 的去隔行处理
- 支持透明色 (GCE transparent)
- 支持四种处置方法 (disposal: 0/1/2/3)
- 每 4000 次迭代检查协程 yield (可中断)

---

### 播放控制

#### dgsGIFPlay(gif, speed, frame)

开始播放 GIF 动画。

| 参数 | 类型 | 说明 |
|------|------|------|
| `gif` | element | GIF 元素 |
| `speed` | number | 播放速度倍率 (可选, 默认当前设置的 speed) |
| `frame` | number | 起始帧编号 (可选, 默认当前帧) |

**触发事件**: `onDgsGIFPlay`

---

#### dgsGIFStop(gif)

停止播放 GIF 动画，保存当前已播放进度。

| 参数 | 类型 | 说明 |
|------|------|------|
| `gif` | element | GIF 元素 |

**触发事件**: `onDgsGIFStop`

---

#### dgsGIFSetSpeed(gif, speed)

设置播放速度倍率。

#### dgsGIFGetSpeed(gif)

获取播放速度倍率。

---

#### dgsGIFSetLooped(gif, looped)

设置是否循环播放。

#### dgsGIFGetLooped(gif)

获取是否循环播放。

---

#### dgsGIFSetFrameID(gif, frame)

跳转到指定帧。

| 参数 | 类型 | 说明 |
|------|------|------|
| `gif` | element | GIF 元素 |
| `frame` | number | 目标帧编号 (1-based, 自动 clamp) |

**行为**: 重新计算 `startTick` 和 `pausedElapsed`，使得时间线对齐到目标帧。

---

#### dgsGIFGetFrameID(gif)

获取当前帧编号。播放中时调用 `dgsGIFCalculateCurrentFrameID` 动态计算；暂停时返回 `currentFrame`。

---

### 信息查询

#### dgsGIFGetSize(gif)

获取 GIF 原始尺寸。

**返回值**: `width, height`

---

#### dgsGIFGetImageCount(gif)

获取 GIF 总帧数。

**返回值**: `number`

---

#### dgsGIFGetImages(gif)

获取所有帧纹理表。会触发解码确保所有帧已就绪。

**返回值**: `table` (texture 数组, 未解码的帧为 nil)

---

#### dgsGIFGetPlaying(gif)

获取当前播放状态。

**返回值**: `bool`

---

#### dgsGIFCalculateCurrentFrameID(gif)

根据时间流逝计算当前应该显示的帧编号。此函数处理：
- 时间偏移 (`startTick` + `pausedElapsed`)
- 循环模式 vs 单次播放模式
- 按 speed 倍率缩放延迟时间
- 最小延迟 10ms 限制

---

## 内部解码架构

### Background Decode Queue (协程系统)

解码在后台通过协程完成，每帧渲染时分配最多 8ms 预算 (`DECODE_BUDGET_MS`)。

```
                         onClientRender (每帧)
                               │
                               v
                      processDecodeQueue()
                         │         │
                    ┌────┘         └────┐
                    v                    v
           gifDecodeWorker (co1)   gifDecodeWorker (co2)  ...
                    │                    │
                    v                    v
            decodeSingleFrame     decodeSingleFrame
                    │
        ┌───────────┼───────────┬───────────┐
        v           v           v           v
      LZW解码    去隔行扫描   像素写入    纹理创建
     (yield)    (yield)     (yield)    (yield)
```

**关键函数**:

| 函数 | 说明 |
|------|------|
| `scheduleEnsureDecodedUpTo(gif, target)` | 将解码任务加入队列，如果队列为空则注册 `onClientRender` 处理器 |
| `processDecodeQueue()` | 每帧遍历队列，恢复协程执行，控制在 8ms 内 |
| `gifDecodeWorker(gif)` | 单个 GIF 的协程工作函数，逐帧解码 |
| `decodeSingleFrame(gif, i)` | 解码单帧：LZW -> 去隔行 -> 像素 -> DDS -> 纹理 |

### lazyLoad 模式差异

| 模式 | lazyLoad=true (默认) | lazyLoad=false |
|------|---------------------|----------------|
| 协程内部 yield | 在 `lzwDecode` 和像素写入中精细 yield | 只在每帧完成后 yield |
| 适用场景 | 大 GIF，希望逐帧渐进加载 | 小 GIF，希望尽快全部解码 |
| 用户感知 | 流畅渐进 | 可能短暂卡顿但完成快 |

---

### LZW 解码器

纯 Lua 实现，位于 `lzwDecode(minCodeSize, data, expectedSize)`：
- 使用 `decodeStack` 和 `stackTop` 全局变量避免频繁创建表
- 支持 clear code / end code
- 支持 12-bit 最大码长
- 每 4000 次迭代调用 `tryYield()`

### DDS 纹理构建

通过 `buildDDS(w, h, canvas)` 将 BGRA 字符串画布构建为 DDS 格式：

```
DDS Header (124 bytes)
  ├── DDSD_CAPS | DDSD_HEIGHT | DDSD_WIDTH | DDSD_PIXELFORMAT | DDSD_PITCH
  ├── DDPF_ALPHAPIXELS | DDPF_RGB (32-bit ARGB)
  ├── 位掩码: R=0x00FF0000 G=0x0000FF00 B=0x000000FF A=0xFF000000
  └── DDSCAPS_TEXTURE
+ Pixel Data (w * h * 4 bytes BGRA)
```

---

### Custom Texture Renderer

```lua
dgsCustomTexture["dgs-dxgif"] = function(posX, posY, width, height, u, v, usize, vsize, image, rotation, rotationX, rotationY, color, postGUI, isInRndTgt)
```

渲染流程：
1. 获取当前帧编号 (播放中=计算, 否则=当前帧)
2. 调度解码接下来的 3 帧 (`scheduleEnsureDecodedUpTo(idx + 3)`)
3. 取帧纹理，如未就绪则回退到已解码的最新帧
4. 调用 `__dxDrawImage` 渲染纹理

---

### 画布与处置方法 (Disposal)

解码时维护 `prevCanvas` 画布表，每帧根据 GCE 的 `disposal` 字段处理：

| disposal | 名称 | 行为 |
|----------|------|------|
| 0 | 未指定 | 不做特殊处理 |
| 1 | 不处置 | 保留画布 |
| 2 | 恢复背景色 | 将帧区域还原为背景色 |
| 3 | 恢复前一帧 | 使用 `backupRegion/restoreRegion` 还原帧区域 |

---

## 事件

| 事件 | 参数 | 触发时机 |
|------|------|----------|
| `onDgsPluginCreate` | element, sourceResource | GIF 元素创建时 |
| `onDgsGIFPlay` | gif | 开始播放时 |
| `onDgsGIFStop` | gif | 停止播放时 |

---

## 使用示例

```lua
-- 从文件加载 GIF
local gif = dgsCreateGIF("animations/loading.gif", true)

-- 获取尺寸
local w, h = dgsGIFGetSize(gif)
print("GIF size:", w, h, "frames:", dgsGIFGetImageCount(gif))

-- 在 Image 中显示
local img = dgsCreateImage(200, 200, 300, 300, gif, false)

-- 播放控制
dgsGIFSetSpeed(gif, 2.0)   -- 2倍速
dgsGIFPlay(gif)
dgsGIFStop(gif)
dgsGIFSetLooped(gif, false) -- 只播放一次

-- 跳转到第 10 帧
dgsGIFSetFrameID(gif, 10)

-- 监听播放事件
addEventHandler("onDgsGIFPlay", gif, function()
    outputChatBox("GIF started playing")
end)
```

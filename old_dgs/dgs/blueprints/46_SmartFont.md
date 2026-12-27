# DGS SmartFont 插件蓝图

## 基本信息

- **插件名称**: SmartFont (智能字体缓存)
- **插件类型**: `dgs-dxsmartfont`
- **文件位置**: `plugin/smartFont.lua`
- **分类**: 渲染优化
- **依赖**: MTA `dxCreateFont`, `destroyElement`, `isElement`, `isTimer`, `killTimer`, `setTimer`

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────────┐
│                 dgsCreateSmartFont(fontPath, isBold, quality, cacheMethod) │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │                    fontCache (缓存表)                      │    │
│  │  ┌──────────┬──────────┬──────────┬──────────────────┐   │    │
│  │  │ cacheKey │ {font,   │ cacheKey │ {font,           │   │    │
│  │  │  (分段)   │  lastUsed}│  (分段)  │  lastUsed}       │   │    │
│  │  │ → font1  │          │ → font2  │                  │   │    │
│  │  └──────────┴──────────┴──────────┴──────────────────┘   │    │
│  │                                                          │    │
│  │  cacheMethod 决定分组策略:                                │    │
│  │  - "default": ceil(x*5)       (10个分段)                  │    │
│  │  - "square" : ceil(sqrt(x))                               │    │
│  │  - "log"    : ceil(log(x)*10+1)                           │    │
│  │  - number   : ceil(fontSize * number)                     │    │
│  └──────────────────────────────────────────────────────────┘    │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐    │
│  │               缓存清理机制                                │    │
│  │  ┌──────────────────────┬────────────────────────────┐   │    │
│  │  │ 定时清理 (每60秒)     │  强制清理 (超限时)          │   │    │
│  │  │ 清理5分钟未使用的字体  │  当 cacheCount >= maxCount │   │    │
│  │  └──────────────────────┴────────────────────────────┘   │    │
│  │  maxCacheCount 默认: 50                                   │    │
│  └──────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 注册信息

```lua
dgsRegisterPluginType("dgs-dxsmartfont")
```

---

## 设计理念

SmartFont 解决的核心问题：在同一字体族中，不同字号需要创建不同的 `dxFont` 对象。如果每个字号都单独创建一个字体对象，将导致大量字体资源占用。

SmartFont 通过**字号分段缓存**策略，将相近的字号归为一组，共用同一个 dxFont 对象。例如，使用 `"default"` 策略 (每5个字号一组)：
- 字号 1-5 使用同一个字体 (实际创建为 `ceil(3*12) = 36` 号)
- 字号 6-10 使用第二个字体
- 以此类推...

---

## 导出函数

### 创建函数

#### dgsCreateSmartFont(fontPath, isBold, quality, cacheMethod)

创建一个智能字体缓存管理器。

| 参数 | 类型 | 说明 |
|------|------|------|
| `fontPath` | string | 字体文件路径 (相对于当前资源) |
| `isBold` | bool | 是否粗体 |
| `quality` | string | 渲染质量: `"proof"` (默认) / `"draft"` / `"default"` / `"cleartype"` / `"cleartype_natural"` |
| `cacheMethod` | string/number | 缓存分组策略 (默认 5) |

**返回值**: `element` (类型 `dgs-dxsmartfont`)

**cacheMethod 详解**:

| cacheMethod 值 | 算法 | 说明 |
|----------------|------|------|
| `"default"` | `ceil(x * 5)` | 每 5 个字号一组 (10 个分段覆盖 0-50) |
| `"square"` | `ceil(sqrt(x))` | 按平方根分组 (大字号更密集) |
| `"log"` | `ceil(log(x) * 10 + 1)` | 按对数分组 (小字号更密集) |
| `number` (如 `0.5`) | `ceil(size * number)` | 自定义比例因子 |

**初始化行为**:
1. 创建虚拟元素 (`createElement("dgs-dxsmartfont")`)
2. 存储字体参数: `isBold`, `quality`, `fontPath`, `cacheMethod`
3. 初始化空缓存表 `fontCache = {}`
4. `cacheCount = 0`, `maxCacheCount = 50`
5. 启动定时清理器 (每 60 秒调用 `dgsSmartFontClearUnusedCache`)
6. 注册 `onClientElementDestroy` → 销毁定时器 + 清空缓存

**触发事件**: `onDgsPluginCreate`

---

### 字体请求

#### dgsSmartFontRequestSize(smartfont, fontSize)

根据请求的字号，返回对应的缓存字体。

| 参数 | 类型 | 说明 |
|------|------|------|
| `smartfont` | element | SmartFont 元素 |
| `fontSize` | number | 请求的字号 (实际像素: `fontSize * 12`) |

**返回值**: `element` (dxFont 对象)

**处理流程**:
1. 根据 `cacheMethod` 计算 `cacheKey`
2. 如果缓存命中: 更新 `lastUsed` 时间戳为当前 tick，直接返回字体
3. 如果缓存未命中:
   - 检查是否超过 `maxCacheCount` → 触发强制清理
   - 创建新字体: `dxCreateFont(fontPath, ceil(fontSize)*12, isBold, quality)`
   - 存入缓存: `fontCache[cacheKey] = {font, getTickCount()}`
   - `cacheCount += 1`

---

### 缓存管理

#### dgsSmartFontSetMaxCache(smartfont, maxCount)

设置最大缓存字体数量。

| 参数 | 类型 | 说明 |
|------|------|------|
| `maxCount` | number | 最大缓存数 (必须 >= 0) |

---

#### dgsSmartFontClearUnusedCache(smartfont, timeout)

清理长时间未使用的字体缓存。

| 参数 | 类型 | 说明 |
|------|------|------|
| `smartfont` | element | SmartFont 元素 |
| `timeout` | number | 超时时间 (ms, 默认 300000 = 5分钟) |

**返回值**: `number` -- 清理的字体数量

**行为**: 遍历 `fontCache`，销毁所有 `currentTime - lastUsed > timeout` 的字体对象。

---

#### dgsSmartFontClearCache(smartfont)

清空所有字体缓存。

**行为**: 销毁所有已创建的 dxFont 对象，重置 `cacheCount = 0`。

---

#### onDGSSmartFontDestroy(smartfont)

销毁 SmartFont 元素时的清理函数。调用 `dgsSmartFontClearCache` + 终止定时器。

---

## 内部数据

| 数据键 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| `asPlugin` | string | `"dgs-dxsmartfont"` | 插件标识 |
| `isBold` | bool | (参数) | 粗体标志 |
| `quality` | string | `"proof"` | 渲染质量 |
| `fontPath` | string | (参数) | 字体文件完整路径 |
| `fontCache` | table | `{}` | 缓存表 `{ [cacheKey] = {font, lastTick} }` |
| `cacheCount` | number | `0` | 当前缓存的字体数量 |
| `maxCacheCount` | number | `50` | 最大缓存数量 |
| `cacheMethod` | string/number | 参数 | 分组策略 |
| `cleanupTimer` | timer | - | 定时清理器句柄 |

---

## BuiltInSegment (内置分段策略)

```lua
BuiltInSegment = {
    ["default"] = function(x) return math.ceil(x * 5) end,
    ["square"]  = function(x) return math.ceil(math.sqrt(x)) end,
    ["log"]     = function(x) return math.ceil(math.log(x) * 10 + 1) end
}
```

| 策略 | fontSize=5 时 cacheKey | fontSize=10 | fontSize=20 | 特点 |
|------|----------------------|-------------|-------------|------|
| default | 25 | 50 | 100 | 线性分组，每组5字号 |
| square | 3 | 4 | 5 | 小字号分组细，大字号分组粗 |
| log | 18 | 24 | 31 | 小字号分组更细 |
| number=0.5 | 3 | 5 | 10 | 自定义比例 |

---

## 使用示例

```lua
-- 创建智能字体管理器
local smartFont = dgsCreateSmartFont("fonts/myfont.ttf", false, "proof", "default")

-- 请求不同字号的字体 (自动缓存)
local font10 = dgsSmartFontRequestSize(smartFont, 10)
local font12 = dgsSmartFontRequestSize(smartFont, 12)
local font14 = dgsSmartFontRequestSize(smartFont, 14)
-- 10, 12, 14 使用 "default" 策略: cacheKey 分别为 50, 60, 70
-- 因此会创建 3 个不同的 dxFont 对象

-- 设置最大缓存数
dgsSmartFontSetMaxCache(smartFont, 100)

-- 手动清理未使用的缓存 (10分钟超时)
local cleared = dgsSmartFontClearUnusedCache(smartFont, 600000)
print("Cleared " .. cleared .. " fonts")

-- 完全清空缓存
dgsSmartFontClearCache(smartFont)

-- 使用不同分组策略
local logFont = dgsCreateSmartFont("fonts/myfont.ttf", true, "cleartype", "log")
-- "log" 策略对小字号更友好

-- 自定义分组策略 (每 3 个字号一组)
local customFont = dgsCreateSmartFont("fonts/myfont.ttf", false, "proof", 3)
```

---

## 生命周期

```
创建 SmartFont ──► 启动 60s 定时清理器
      │
      ├── 请求字体 (dgsSmartFontRequestSize)
      │   ├── 命中缓存 → 更新 lastUsed 时间戳 → 返回
      │   └── 未命中   → 创建 dxFont → 存入缓存 → 返回
      │
      ├── 定时清理 (每 60s)
      │   └── 销毁超过 5 分钟未使用的字体
      │
      └── 销毁时 (onClientElementDestroy)
          ├── killTimer(cleanupTimer)
          └── dgsSmartFontClearCache → 销毁所有 dxFont
```

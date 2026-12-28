--[[
================================================================================
DGS4 核心工具库 - 基础数据结构和全局管理器
================================================================================
]]

-- ==================== 常数定义 ====================
--Maximum integer that can be stored in a double which can tell apart X ~= X+1.
dgsMaxDoubleInteger = 2^52

-- ==================== ID生成器 ====================
function dgsIDGenerator(index)
    local selfID = setmetatable({index or 0},{
		__call = function(self)
			self[1] = self[1] + 1
			return self[1]
		end,
		__index = {
			getID = function(self)
				return self[1]
			end
		}
	})
    return selfID
end

-- ==================== 全局状态管理 ====================
-- 这些是DGS4核心系统的全局状态表

-- GUI树根节点列表（决定顶层窗口的渲染顺序）
gRenderRoots = {}

-- 全局渲染设置（旧版 dgsGetRenderSetting / dgsSetRenderSetting 读写同一张表）
gDGSRenderSettings = {
    renderPriority = "normal",
    postGUI = false,
}

-- 脏元素列表（需要更新的元素）
gDirtyList = {}

-- MTA Element -> DGS 实例 的反查表
-- 旧版 API 大量以 MTA Element 作为句柄传入（onDgs* 事件回调里的 source 也是它），
-- 有了这张表才能从 MTA Element 找回对应的 DGS 实例。
-- 由 dgsElement.lua 在创建/销毁时维护。
gElementsByMTAElement = {}

-- ==================== 元素状态管理 ====================
-- 使用统一的表来管理焦点、悬停等元素状态（参考old_dgs的MouseData设计）
gElementState = {
    hovered = nil,              -- 当前鼠标悬停的元素
    focused = nil,              -- 当前获得焦点的元素
    focusChain = {},            -- 焦点链（从窗口到具体控件）
    clickCandidates = {},       -- 被点击的元素（支持多按键）
    multiClickState = {},       -- 多击状态追踪（用于双击检测）
}

-- ==================== 输入状态管理 ====================
-- 统一的输入状态管理（鼠标、键盘等）
gInputState = {
    -- 鼠标位置
    mousePos = {x = 0, y = 0, screenX = 0, screenY = 0},
    lastMousePos = {x = 0, y = 0},
    
    -- 按键状态
    keyDown = {},               -- 当前按下的键
    
    -- 输入焦点
    textInputFocus = nil,       -- 获得文本输入焦点的元素
}

-- 兼容接口（为了不破坏现有代码）
function getHoveredElement()
    return gElementState.hovered
end

function setHoveredElement(element)
    gElementState.hovered = element
end

function getFocusedElement()
    return gElementState.focused
end

function setFocusedElement(element)
    gElementState.focused = element
end


-- 每帧的统计，调试层（/debugdgs）显示它
gRenderStats = {
    frameCount = 0,             -- 第几帧
    elementsUpdated = 0,        -- 这一帧重新排版的元素
    elementsPainted = 0,        -- 这一帧重新画的元素
}

-- ==================== 全局Lua宏定义 ====================

--lua 5.1 颜色宏
--[[
MTA 的颜色是 0xAARRGGBB（见 DGS3 的 white = 0xFFFFFFFF / red = 0xFFFF0000），
通道提取必须按 2 的幂移位：R 在 bit16-23、G bit8-15、B bit0-7、A bit24-31。

这里曾经写成 `(@color / 0xFFFF) % 0xFF` / `(@color / 0xFF) % 0xFF`，
而 0xFFFF = 65535（不是 65536）、0xFF = 255（不是 256）。不是"差一点"：
white (0xFFFFFFFF) 会被拆成 R=2、A=1，于是所有用 getA() 乘透明度的元素
实际 alpha ≈ 1/255 —— 整块 UI 接近不可见，颜色也串到相邻通道。
]]
--[[
通道提取全部用"先取余再整除"的整数写法，且【不嵌套 FLR】。
原因：预处理器替换宏参数用的是 string.gsub，参数里的 '%' 会被当成转义符吃掉
（例如把 getR(x) 写成 FLR((x / 0x10000) % 0x100) 会展开成 ((x / 0x10000)  0x100)）。
所以这里只用不产生小数、也不需要 floor 的表达式。
]]
define "getR(@color)" "(((@color % 0x1000000) - (@color % 0x10000)) / 0x10000)"
define "getG(@color)" "(((@color % 0x10000) - (@color % 0x100)) / 0x100)"
define "getB(@color)" "(@color % 0x100)"
define "getA(@color)" "((@color - (@color % 0x1000000)) / 0x1000000)"

-- 由通道构造颜色 / 替换 alpha（保留 RGB）。FLR 保证结果落在整数通道上。
define "dgsColor(@r,@g,@b,@a)" "(FLR(@b) + FLR(@g) * 0x100 + FLR(@r) * 0x10000 + FLR(@a) * 0x1000000)"
define "dgsAlphaColor(@rgb,@a)" "((@rgb - @rgb % 0x1000000) + FLR(@a) * 0x1000000)"
define "FLR(@x)" "(@x-@x%1)"

-- 对外的类型名沿用 DGS 3 的：dgs-button → dgs-dxbutton
local legacyNames = {}
function dgsLegacyTypeName(typeName)
	local name = legacyNames[typeName]
	if not name then
		name = typeName:gsub("^dgs%-", "dgs-dx", 1)
		legacyNames[typeName] = name
	end
	return name
end

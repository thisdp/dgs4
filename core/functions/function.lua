--[[
================================================================================
DGS4 类型识别与参数断言（通用底层 L1）
================================================================================

本文件提供两样东西：

  1. 类型识别：dgsIsInstanceType / dgsTypeOf / dgsIsDGSHandle
     把"DGS 实例 / MTA Element / 已销毁残留 / 普通 Lua 值"统一成可判断的类型串。

  2. 参数断言宏：dgsAsrt / dgsArgTypeAsrt / dgsArgRangeAsrt / dgsWarn
     由宏预处理器展开，在调用点内联成 error/outputDebugString，无函数调用开销。

注意：本文件经 bootloader 的宏预处理器加载，因此可以使用 define 出来的宏。
      写在 define 里的参数名有前缀包含关系（@arg 是 @argIndex 的前缀），
      宏替换按声明顺序进行，所以 @arg 必须放最后 —— 不要调整参数顺序。
]]

-- ==================== 类型识别 ====================

-- 是否为 DGS 实例（纯 Lua table + dt 数据表）
function dgsIsInstanceType(mixedInstance)
	if type(mixedInstance) ~= "table" then return false end
	local dt = mixedInstance.dt
	return type(dt) == "table" and dt.valid ~= nil
end

-- 是否为"DGS 句柄"：既接受 DGS 实例，也接受 MTA Element
function dgsIsDGSHandle(mixed)
	return dgsIsInstanceType(mixed) or isElement(mixed)
end

-- 统一类型串
function dgsTypeOf(mixed)
	if dgsIsInstanceType(mixed) then
		-- DGS 实例：类型存在 dt.type（旧架构是 mixed.dgsType，已废弃）
		return mixed.dt.type or "dgs-element"
	elseif isElement(mixed) then
		-- MTA Element：用引擎自己的类型串
		return getElementType(mixed)
	elseif type(mixed) == "userdata" then
		-- 已销毁的 element 会退化成普通 userdata 残留
		return "garbage"
	end
	return type(mixed)
end

-- 更严格的判断：这个句柄是不是一个"仍然有效"的 DGS 元素
function dgsIsElement(mixed)
	if dgsIsInstanceType(mixed) then
		return mixed.dt.valid == true
	end
	return isElement(mixed)
end

--[[
严格句柄解析：只认"这个句柄自己就是 DGS 实例"，**不沿父链上溯**。

与 utils/events.lua 的 dgsResolveInstance 的差别在这里是本质的，不是风格问题：
  · 事件语义是"冒泡" —— 子元素上的事件沿父链找到处理器，上溯是对的。
  · 属性/绘制语义是"它自己是什么" —— 沿父链会让一个恰好被 setElementParent
    挂到 DGS 元素下的原生 shader / 原生元素被误判成 DGS 实例，
    于是本该走原生分支的走成了 DGS 分支，表现为"画错/属性读错"，极难定位。

所以两个解析器都要保留，调用点必须选对语义。
]]
function dgsResolveInstanceStrict(handle)
	if type(handle) == "table" then
		-- 已经是 DGS 实例（带 dt 表）
		return handle.dt and handle or nil
	elseif isElement(handle) then
		-- MTA Element：查反查表，查不到就是 nil（不上溯）
		return gElementsByMTAElement[handle]
	end
	return nil
end

-- ==================== 参数断言宏 ====================

-- 无条件断言：条件为假则抛错
define "dgsAsrt(@fncName,@info)" "error('[DGS]Bad argument @'..tostring(@fncName)..', '@info)"

-- 类型断言：实参类型不符则抛错
define "dgsArgTypeAsrt(@fncName,@argIndex,@argExpectedType,@arg)" "error('[DGS]Bad argument @'..tostring(@fncName)..', at argument @argIndex, expected @argExpectedType, got '..tostring(dgsTypeOf(@arg)))"

-- 范围断言：实参超出范围则抛错
define "dgsArgRangeAsrt(@fncName,@argIndex,@argExpectedType,@argExpectedRange,@arg)" "error('[DGS]Bad argument @'..tostring(@fncName)..', at argument @argIndex, expected @argExpectedType @argExpectedRange, got '..tostring(dgsTypeOf(@arg))..' ('..tostring(@arg)..')')"

-- 类型警告：不抛错，只输出调试信息（用于宽松兼容场景）
define "dgsWarn(@fncName,@argIndex,@argExpectedType,@arg)" "outputDebugString('[DGS]Bad argument @'..tostring(@fncName)..', at argument @argIndex, expected @argExpectedType, got '..tostring(dgsTypeOf(@arg)),2)"

-- ==================== 常用校验工具（函数形式，供非宏场景使用）====================

-- 把参数强制转成数字，失败时返回默认值
function dgsToNumber(value, default)
	local n = tonumber(value)
	if n == nil then return default end
	return n
end

-- 把参数强制转成布尔
function dgsToBoolean(value, default)
	if value == nil then return default end
	return value and true or false
end

-- 把参数强制转成字符串
function dgsToString(value, default)
	if value == nil then return default end
	return tostring(value)
end

-- 别的资源传来的相对路径是相对那个资源的
function dgsGetCallerPath(path)
	if path:find(":", 1, true) then return path end
	return ":" .. getResourceName(sourceResource or resource) .. "/" .. path:gsub("^/", "")
end

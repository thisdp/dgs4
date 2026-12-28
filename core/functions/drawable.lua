--[[
================================================================================
DGS4 可绘制对象层（通用底层 L1）
================================================================================

职责：统一回答两个问题——
  1. "这个句柄是什么？"（是 DGS 实例？原生 MTA 资源？还是插件对象？）
  2. "该用什么函数把它画出来？"

DGS 里能被画到屏幕上的东西分四类：

  1. DGS 实例          —— 有自己的 render() 方法，由渲染树直接调用
  2. 原生 MTA 资源      —— shader / texture / material / renderTarget / screenSource
                          dxDrawImage / dxDrawImageSection 可直接吃
  3. 图集切片表         —— {texture, u, v, w, h}，由 dxDrawImageSection 处理
  4. 插件对象          —— 第三方注册的自定义可绘制类型，需要查注册表

第 4 类需要一张"插件名 -> 绘制函数"的注册表。老版本这张表叫 dgsCustomTexture，
元素数据叫 dgsElementData（以 MTA element 为键的全局表）。老设计有两个毛病：

  a) dgsElementData 与元素自身数据重复存储，元素销毁时容易漏清，长跑必泄漏；
  b) 类型名和字段名散落在各处、没有单一真相源 —— 本次修复的
     "dgs-dxcustomrenderer" 就是对不上新类型名 "dgs-customrenderer" 的后果，
     而且它失败得静默：dgsDrawImage 直接对 nil 取索引，只在真正画图时才炸。

新设计：
  - 元素数据一律走 instance.dt（唯一真相源），不再有第二张表
  - 插件注册表为 gDGSCustomTexture，只能用 dgsRegisterCustomTexture 写
  - 元素用 dt.asPlugin 声明自己的插件名
  - 解析走 dgsResolveDrawableInstance（严格版，见下）
]]

-- ==================== 插件注册表 ====================

-- 插件名 -> 绘制函数
-- 绘制函数签名（与老版本 dgsCustomTexture 保持一致，便于旧插件迁移）：
--   function(posX, posY, width, height, _, _, _, _, drawable,
--            rotation, rotationX, rotationY, color, postGUI, isInRndTgt)
gDGSCustomTexture = {}

-- 注册一个自定义可绘制类型。
-- pluginName: 唯一名字，元素通过 dt.asPlugin = pluginName 使用它
-- drawFunction: 见上方签名
function dgsRegisterCustomTexture(pluginName, drawFunction)
	if type(pluginName) ~= "string" then return false end
	if type(drawFunction) ~= "function" then return false end
	gDGSCustomTexture[pluginName] = drawFunction
	return true
end

function dgsUnregisterCustomTexture(pluginName)
	if type(pluginName) ~= "string" then return false end
	if gDGSCustomTexture[pluginName] == nil then return false end
	gDGSCustomTexture[pluginName] = nil
	return true
end

-- 取插件绘制函数；未注册返回 nil（调用方据此回退到原生绘制）
function dgsGetCustomTextureDrawer(pluginName)
	if type(pluginName) ~= "string" then return nil end
	return gDGSCustomTexture[pluginName]
end

-- ==================== 句柄解析 ====================

-- 严格解析：只认"这个句柄自己就是 DGS 实例"，不沿父链上溯。
--
-- 与 dgsResolveInstance 的差别在这里是本质的，不是风格问题：
-- 绘制时若沿父链上溯，一个恰好被 setElementParent 挂到 DGS 元素下的
-- 原生 shader 会被误判成那个 DGS 实例，于是本该走 dxDrawImage 的
-- 走成了自定义绘制 —— 表现为"图像画错/画不出来"，且极难定位。
-- 事件的语义是"冒泡"，父链上溯是对的；绘制的语义是"它自己是什么"，不对。
--
-- 实现放在 function.lua 的 dgsResolveInstanceStrict：属性系统需要同一语义，
-- 两处各写一份迟早会漂移。这里保留这个名字作为【调用点标记】——
-- 看到 dgsResolveDrawableInstance 就知道此处必须严格解析，不能换成上溯版。
dgsResolveDrawableInstance = dgsResolveInstanceStrict

-- 取句柄的插件类型名。
-- 与老版本 dgsGetPluginType 语义一致：元素声明了 asPlugin 就用它，
-- 否则退回 dgsTypeOf（原生资源会得到 "shader"/"texture"/... 等）。
function dgsGetPluginType(mixed)
	local instance = dgsResolveDrawableInstance(mixed)
	if instance and instance.dt.asPlugin then
		return instance.dt.asPlugin
	end
	return dgsTypeOf(mixed)
end

-- 该可绘制对象是否禁用了自定义绘制（禁用后回退到 dxDrawImage）
function dgsIsCustomTextureDisabled(mixed)
	local instance = dgsResolveDrawableInstance(mixed)
	return (instance and instance.dt.disableCustomTexture) and true or false
end

-- ==================== 自检 ====================

-- 把某个可绘制句柄的解析结果摊平成一条可读信息，供 /dgsdebugdraw 之类的命令使用。
-- 这类"解析结果可见"的工具是刻意提供的：本轮多个 bug 都属于
-- "解析失败但无人察觉"，让解析过程随时可打印，比事后加日志便宜得多。
function dgsDescribeDrawable(mixed)
	local instance = dgsResolveDrawableInstance(mixed)
	local pluginType = dgsGetPluginType(mixed)
	local drawer = dgsGetCustomTextureDrawer(pluginType)
	return string.format(
		"type=%s plugin=%s drawer=%s disabled=%s isInstance=%s",
		tostring(dgsTypeOf(mixed)),
		tostring(pluginType),
		drawer and "yes" or "no",
		dgsIsCustomTextureDisabled(mixed) and "yes" or "no",
		instance and "yes" or "no")
end

-- 这个东西要用注册的画法吗？普通贴图返回 nil。每次画图都会问，所以先挡掉最常见的情况。
-- 别处（兼容层）还有自己的一套登记时，放进 gDrawerFinders。
gDrawerFinders = {}
function dgsFindDrawer(image)
	local instance = type(image) == "table" and image or gElementsByMTAElement[image]
	if instance then
		if instance.dt.disableCustomTexture then return nil end
		return gDGSCustomTexture[instance.dt.asPlugin or instance.dt.type]
	end
	for i = 1, #gDrawerFinders do
		local drawer = gDrawerFinders[i](image)
		if drawer then return drawer end
	end
	return next(gDGSCustomTexture) and isElement(image) and gDGSCustomTexture[getElementType(image)] or nil
end

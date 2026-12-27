--[[
================================================================================
DGS4 ObjectPreviewSupport — 第三方 "Object Preview" 资源的桥接层
================================================================================

把 MTA 3D 物体（车辆/角色/建筑）的实时预览显示到 dgsImage 里。**强依赖第三方
资源 Object Preview**（需单独安装：community.multitheftauto.com id=11836），本文件
只是桥接，不在 DGS 内实现 3D 渲染。

相对老版 plugin/objPrevSupport.lua 的改动：
  1. 【数据存储】老版 dgsSetData/dgsElementData 作用在 MTA element 上；新版 dt 只服务
     DGS class 实例。这里改用两个模块级弱表（sovMap / renderMap）存双向引用，
     element 销毁后自动清理，避免老版 dgsElementData 的手动清空与潜在泄漏。
  2. 【渲染注入】老版 functionRunBefore/functions 字符串 → 新版 setCustomPreRender。
  3. 【类型校验】预览句柄是 MTA element（无 dt.asPlugin），dgsGetPluginType 对它不适用；
     改用 renderMap[objPrev] 是否非 nil 判断。dgsImage 用 dt.type == "dgs-image"。
  4. 【修老版两处 bug】onObjPrevStop 里误用未定义全局 `res`；destroyObjectPreviewWhenOPElementDestroy
     里误用 objPrevResourceName（恒空）导致资源停止时不清理，均改用 objPrevResStatus 修正。

⚠️ 无法本地验证：Object Preview 是外部资源，exports[res]:createObjectPreview 等
   调用在无该资源时必失败。本文件只保证结构正确、加载不报错，运行验证需安装资源。
================================================================================
]]

-- ==================== 模块级状态 ====================

local objPrevResStatus = {
	name = "",
	res = false,
	valid = false,
}
local objPrevHandles = {}  -- elementID -> 预览句柄（老版 objPrevHandles 保留）
-- 源 MTA 物体 <-> 预览句柄 双向弱引用映射（element 销毁后自动失效）
local sovMap = setmetatable({}, { __mode = "k" })     -- 源物体   -> 预览句柄
local renderMap = setmetatable({}, { __mode = "k" })  -- 预览句柄 -> 源物体

-- ==================== Object Preview 资源生命周期 ====================

function onObjPrevStop()
	outputDebugString("[DGS]Object Preview has been stopped, DGS Object Preview Support has been shutdown.", 2)
	local res = objPrevResStatus.res
	objPrevResStatus.valid = false
	objPrevResStatus.res = false
	if res and isElement(getResourceRootElement(res)) then
		removeEventHandler("onClientResourceStop", getResourceRootElement(res), onObjPrevStop)
	end
end

function onObjPrevStart(res)
	if objPrevResStatus.name == "" then return end
	if getResourceName(res) == objPrevResStatus.name then
		objPrevResStatus.res = res
		objPrevResStatus.valid = true
		outputDebugString("[DGS]Object Preview has been started.", 3)
		addEventHandler("onClientResourceStop", getResourceRootElement(res), onObjPrevStop)
	end
end
addEventHandler("onClientResourceStart", root, onObjPrevStart)

-- ==================== 资源定位 ====================

function dgsLocateObjectPreviewResource(name)
	if type(name) ~= "string" then
		error(dgsGenAsrt(name, "dgsLocateObjectPreviewResource", 1, "string"), 2)
	end
	local res = getResourceFromName(name)
	if not res then
		error("[DGS]dgsLocateObjectPreviewResource: resource '" .. name .. "' is not running or doesn't exist", 2)
	end
	if getResourceState(res) ~= "running" then
		error("[DGS]dgsLocateObjectPreviewResource: resource '" .. name .. "' is not running, please start it", 2)
	end
	objPrevResStatus.res = res
	objPrevResStatus.name = name
	objPrevResStatus.valid = true
	removeEventHandler("onClientResourceStop", getResourceRootElement(res), onObjPrevStop)
	addEventHandler("onClientResourceStop", getResourceRootElement(res), onObjPrevStop)
end

-- ==================== 预览句柄创建 / 销毁 ====================

-- @dgsLazy 首次调用 dgsCreateObjectPreviewHandle 才加载
function dgsCreateObjectPreviewHandle(objEle, rX, rY, rZ)
	if objPrevResStatus.name == "" then
		error("[DGS]dgsCreateObjectPreviewHandle: couldn't find Object Preview resource, please locate it", 2)
	end
	if not isElement(objEle) then
		error(dgsGenAsrt(objEle, "dgsCreateObjectPreviewHandle", 1, "element"), 2)
	end
	local OP = exports[objPrevResStatus.name]
	local objPrevEle = OP:createObjectPreview(objEle, rX, rY, rZ, 0, 0, 100, 100, false, false, true)
	OP:setAlpha(objPrevEle, 0)
	sovMap[objEle] = objPrevEle
	renderMap[objPrevEle] = objEle
	objPrevHandles[getElementID(objPrevEle)] = objPrevEle
	addEventHandler("onClientElementDestroy", objEle, destroyObjectPreviewWhenTargetElementDestroy, false)
	addEventHandler("onClientElementDestroy", objPrevEle, destroyObjectPreviewWhenOPElementDestroy, false)
	dgsTriggerEvent("onDgsPluginCreate", objPrevEle, sourceResource)
	return objPrevEle
end

-- 源物体（被预览的 MTA element）销毁时：级联销毁预览句柄
function destroyObjectPreviewWhenTargetElementDestroy()
	local OP = exports[objPrevResStatus.name]
	local objPrevEle = sovMap[source]
	if not objPrevEle then return end
	objPrevHandles[getElementID(objPrevEle)] = nil
	if OP then OP:destroyObjectPreview(objPrevEle) end
	renderMap[objPrevEle] = nil
	sovMap[source] = nil
end

-- 预览句柄销毁时：清理反向引用与源物体上的监听
function destroyObjectPreviewWhenOPElementDestroy()
	local objectPreview = getResourceFromName(objPrevResStatus.name)
	if objectPreview and getResourceState(objectPreview) == "running" then
		local OP = exports[objPrevResStatus.name]
		OP:destroyObjectPreview(source)
	end
	objPrevHandles[getElementID(source)] = nil
	local objEle = renderMap[source]
	if objEle then
		removeEventHandler("onClientElementDestroy", objEle, destroyObjectPreviewWhenTargetElementDestroy)
		sovMap[objEle] = nil
	end
	renderMap[source] = nil
end

function dgsObjectPreviewGetHandleByID(id)
	return objPrevHandles[id] or false
end

-- ==================== 绑定 / 解绑 DGS Image ====================

function dgsAttachObjectPreviewToImage(objPrev, dgsImage)
	if not renderMap[objPrev] then
		error(dgsGenAsrt(objPrev, "dgsAttachObjectPreviewToImage", 1, "dgs-dxobjectpreviewhandle"), 2)
	end
	if not (type(dgsImage) == "table" and dgsImage.dt and dgsImage.dt.type == "dgs-image") then
		error(dgsGenAsrt(dgsImage, "dgsAttachObjectPreviewToImage", 2, "dgs-dximage"), 2)
	end

	dgsImage.dt.SOVelement = objPrev
	local OP = exports[objPrevResStatus.name]
	OP:setAlpha(objPrev, 254)  -- <255：由 DGS 控制渲染
	dgsImage:setImage(OP:getRenderTarget())

	-- 每帧：同步 Image 显示区域到 Object Preview 的投影
	dgsImage:setCustomPreRender(function(x, y, w, h, el)
		if objPrevResStatus.valid then
			local objPrevEle = el.dt.SOVelement
			if objPrevEle and renderMap[objPrevEle] then
				el:setUVPosition(x, y, false)
				el:setUVSize(w, h, false)
				exports[objPrevResStatus.name]:setProjection(objPrevEle, x, y, w, h)
			end
		elseif el.dt.image then
			el:setImage(nil)
		end
	end)

	addEventHandler("onClientElementDestroy", dgsImage:getMTAElement(), function()
		dgsRemoveObjectPreviewFromImage(dgsImage)
	end, false)
end

function dgsRemoveObjectPreviewFromImage(dgsImage)
	if not (type(dgsImage) == "table" and dgsImage.dt and dgsImage.dt.type == "dgs-image") then
		error(dgsGenAsrt(dgsImage, "dgsRemoveObjectPreviewFromImage", 1, "dgs-dximage"), 2)
	end
	local objPrev = dgsImage.dt.SOVelement
	local OP = exports[objPrevResStatus.name]
	if isElement(objPrev) and OP then OP:setAlpha(objPrev, 0) end
	dgsImage:setCustomPreRender(nil)
	dgsImage:setImage(nil)
	dgsImage:setUVPosition()  -- 重置 {0,0,true}
	dgsImage:setUVSize()      -- 重置 {1,1,true}
	dgsImage.dt.SOVelement = nil
end

-- ==================== Object Preview 渲染劫持代码 ====================

-- 生成一段 Lua 代码，注入到 Object Preview 资源侧执行，使其对 DGS 管理的预览
-- 句柄不再自行绘制到屏幕（交由 dgsImage 渲染）。
function dgsConfigureObjectPreview()
	return [[
	objectPreview._drawRenderTarget = objectPreview.drawRenderTarget
	function objectPreview.drawRenderTarget(self)
		local resName = "]] .. getResourceName(resource) .. [["
		local dgsRes = getResourceFromName(resName)
		if dgsRes then
			if getResourceState(dgsRes) == "running" then
				local objPrevEle = exports[resName]:dgsObjectPreviewGetHandleByID(self.renID)
				if objPrevEle then
					return false
				end
			end
		end
	end]]
end

-- 预览句柄是 MTA element、非 DGS class 实例，无法走 classlib 工厂注册；
-- 这里仅登记类型名（与老版 dgsRegisterPluginType("dgs-dxobjectpreviewhandle") 等价），
-- 供 dgsIsPluginType 这类查询保持语义（插件类型标记）。
dgsRegisterType("dgs-dxobjectpreviewhandle", { plugin = true })

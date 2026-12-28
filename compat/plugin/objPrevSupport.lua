--[[
================================================================================
兼容 DGS 3：Object Preview Support
================================================================================

把 MTA 3D 物体（车辆/角色/建筑）的实时预览显示到 dgsImage 里。强依赖第三方
资源 Object Preview（community.multitheftauto.com id=11836），本文件只是桥接。

旧版行为保留：
  - dgsCreateObjectPreviewHandle 返回预览句柄（MTA element），
    dgsGetPluginType(句柄) == "dgs-dxobjectpreviewhandle"；
  - dgsElementData[物体].SOVelement / dgsElementData[句柄].renderElement
    这两个旧数据键仍然写入；
  - 6 个导出函数、错误信息、dgsConfigureObjectPreview 生成的注入代码不变。

相对旧版的改动：
  1. 【修 bug】onObjPrevStop 里的未定义全局 res；destroyObjectPreviewWhenOPElementDestroy
     里误用的 objPrevResourceName（恒空）。
  2. 【渲染注入】旧版 functionRunBefore + functions 字符串 → DGS 4 的 setCustomPreRender。
  3. 【图片句柄】接受 MTA element 或 DGS 实例（dgsCreateImage 返回的是 element）。
  4. 【事件】dgsAddEventHandler → addEventHandler；在 DGS 4 上仍用旧版 onDgsDestroy
     做图片销毁时的自动解绑。

⚠️ Object Preview 是外部资源，模拟器里没有它；只能验证导出、类型、配置代码和
   “找不到资源”的错误分支。
================================================================================
]]

dgsRegisterPluginType("dgs-dxobjectpreviewhandle")
dgsRegisterType("dgs-dxobjectpreviewhandle", { plugin = true })

local objPrevResStatus = {
	name = "",
	res = false,
	valid = false,
}
local objPrevHandles = {}
-- 两个弱引用映射只服务本文件的清理；旧脚本读的是上面写入的 dgsElementData 键。
local sovMap = setmetatable({}, { __mode = "k" })
local renderMap = setmetatable({}, { __mode = "k" })

-- ==================== 资源生命周期 ====================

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
		error(dgsGenAsrt(name, "dgsLocateObjectPreviewResource", 1, _, _, _, "resource " .. name .. " is not running or doesn't exist"), 2)
	end
	if getResourceState(res) ~= "running" then
		error(dgsGenAsrt(name, "dgsLocateObjectPreviewResource", 1, _, _, _, "resource " .. name .. " is not running, please start it"), 2)
	end
	objPrevResStatus.res = res
	objPrevResStatus.name = name
	objPrevResStatus.valid = true
	local resRoot = getResourceRootElement(res)
	removeEventHandler("onClientResourceStop", resRoot, onObjPrevStop)
	addEventHandler("onClientResourceStop", resRoot, onObjPrevStop)
end

-- ==================== 预览句柄创建 / 销毁 ====================

function dgsCreateObjectPreviewHandle(objEle, rX, rY, rZ)
	if objPrevResStatus.name == "" then
		error(dgsGenAsrt(objEle, "dgsCreateObjectPreviewHandle", _, _, _, _, "couldn't find Object Preview resource, please locate it"), 2)
	end
	if not isElement(objEle) then
		error(dgsGenAsrt(objEle, "dgsCreateObjectPreviewHandle", 1, "element"), 2)
	end
	local OP = exports[objPrevResStatus.name]
	local objPrevEle = OP:createObjectPreview(objEle, rX, rY, rZ, 0, 0, 100, 100, false, false, true)
	OP:setAlpha(objPrevEle, 0)
	dgsSetData(objPrevEle, "asPlugin", "dgs-dxobjectpreviewhandle")
	dgsSetData(objEle, "SOVelement", objPrevEle)
	dgsSetData(objPrevEle, "renderElement", objEle)
	sovMap[objEle] = objPrevEle
	renderMap[objPrevEle] = objEle
	objPrevHandles[getElementID(objPrevEle)] = objPrevEle
	addEventHandler("onClientElementDestroy", objEle, destroyObjectPreviewWhenTargetElementDestroy, false)
	addEventHandler("onClientElementDestroy", objPrevEle, destroyObjectPreviewWhenOPElementDestroy, false)
	dgsTriggerEvent("onDgsPluginCreate", objPrevEle, sourceResource)
	return objPrevEle
end

function destroyObjectPreviewWhenTargetElementDestroy()
	local OP = exports[objPrevResStatus.name]
	local objPrevEle = sovMap[source] or dgsGetData(source, "SOVelement")
	if not isElement(objPrevEle) then return end
	objPrevHandles[getElementID(objPrevEle)] = nil
	if OP then OP:destroyObjectPreview(objPrevEle) end
	renderMap[objPrevEle] = nil
	sovMap[source] = nil
	dgsSetData(objPrevEle, "renderElement", nil)
	dgsSetData(source, "SOVelement", nil)
end

function destroyObjectPreviewWhenOPElementDestroy()
	local objectPreview = getResourceFromName(objPrevResStatus.name)
	if objectPreview and getResourceState(objectPreview) == "running" then
		local OP = exports[objPrevResStatus.name]
		OP:destroyObjectPreview(source)
	end
	objPrevHandles[getElementID(source)] = nil
	local objEle = renderMap[source] or dgsGetData(source, "renderElement")
	if isElement(objEle) then
		removeEventHandler("onClientElementDestroy", objEle, destroyObjectPreviewWhenTargetElementDestroy)
		sovMap[objEle] = nil
		dgsSetData(objEle, "SOVelement", nil)
	end
	renderMap[source] = nil
	dgsSetData(source, "renderElement", nil)
end

function dgsObjectPreviewGetHandleByID(id)
	return objPrevHandles[id] or false
end

-- ==================== 绑定 / 解绑 DGS Image ====================

function dgsAttachObjectPreviewToImage(objPrev, dgsImage)
	if not (dgsGetPluginType(objPrev) == "dgs-dxobjectpreviewhandle") then
		error(dgsGenAsrt(objPrev, "dgsAttachObjectPreviewToImage", 1, "dgs-dxobjectpreviewhandle"), 2)
	end
	if not (dgsGetType(dgsImage) == "dgs-dximage") then
		error(dgsGenAsrt(dgsImage, "dgsAttachObjectPreviewToImage", 2, "dgs-dximage"), 2)
	end
	local image = dgsResolveInstanceStrict(dgsImage)
	dgsSetData(dgsImage, "SOVelement", objPrev)
	local OP = exports[objPrevResStatus.name]
	OP:setAlpha(objPrev, 254)  -- <255：由 DGS 控制渲染
	image:setImage(OP:getRenderTarget())

	-- 每帧：同步 Image 显示区域到 Object Preview 的投影
	image:setCustomPreRender(function(x, y, w, h, el)
		if objPrevResStatus.valid then
			local objPrevEle = dgsGetData(el, "SOVelement")
			if isElement(objPrevEle) and renderMap[objPrevEle] then
				el:setUVPosition(x, y, false)
				el:setUVSize(w, h, false)
				exports[objPrevResStatus.name]:setProjection(objPrevEle, x, y, w, h)
			end
		elseif el.dt.image then
			el:setImage(nil)
		end
	end)

	addEventHandler("onDgsDestroy", image:getMTAElement(), function()
		dgsRemoveObjectPreviewFromImage(image)
	end, false)
end

function dgsRemoveObjectPreviewFromImage(dgsImage)
	if not (dgsGetType(dgsImage) == "dgs-dximage") then
		error(dgsGenAsrt(dgsImage, "dgsRemoveObjectPreviewFromImage", 1, "dgs-dximage"), 2)
	end
	local image = dgsResolveInstanceStrict(dgsImage)
	local objPrev = dgsGetData(dgsImage, "SOVelement")
	local OP = exports[objPrevResStatus.name]
	if isElement(objPrev) and OP then OP:setAlpha(objPrev, 0) end
	image:setCustomPreRender(nil)
	image:setImage(nil)
	image:setUVPosition()
	image:setUVSize()
	dgsSetData(dgsImage, "SOVelement", nil)
end

-- ==================== Object Preview 渲染劫持代码 ====================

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

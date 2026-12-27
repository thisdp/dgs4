--[[
================================================================================
DGS4 CustomRenderer — 自定义渲染器元素
================================================================================

功能：允许用户完全控制元素的渲染管线。提供三个渲染阶段
      (preRender / render / postRender)，每个阶段可设置自定义回调函数。
      适合用于插件的自定义渲染需求。

继承链：dgsElement → dgsElement2D → dgsCustomRenderer
类型名："dgs-customrenderer"
================================================================================
]]

local loadstring = loadstring
local dxDrawRectangle = dxDrawRectangle
local dxSetRenderTarget = dxSetRenderTarget

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsCustomRenderer" { extends = {dgsElement2D},
    dgsCustomRenderer = function(self, x, y, w, h, parent)
        dgsElement2D.dgsElement2D(self, "dgs-customrenderer")

        -- 声明插件名：这样 dgsDrawImage(image=本实例) 时会走注册表里的绘制函数，
        -- 而不是把实例当纹理交给 dxDrawImage（那必然失败）。
        -- 名字必须与文件末尾 dgsRegisterCustomTexture 的注册名一致。
        self.dt.asPlugin = "dgs-customrenderer"

        -- 2D position and size
        self.dt.position = {x = x or 0, y = y or 0}
        self.dt.size = {w = w or 100, h = h or 100}

        -- CustomRenderer specific properties
        self.dt.preRenderFunc = nil   -- function(x, y, w, h, element)
        self.dt.renderFunc = nil      -- function(x, y, w, h, element)
        self.dt.postRenderFunc = nil  -- function(x, y, w, h, element)
        self.dt.backEndFunc = nil     -- function(element) — called after main render

        -- Optional RenderTarget support
        self.dt.useRenderTarget = false
        self.dt.renderTarget = nil
        self.dt.renderTargetResolution = {w = 0, h = 0}

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    --[[
    ============================================================================
    渲染阶段函数管理
    ============================================================================
    ]]

    -- 设置预渲染回调（在主渲染之前调用）
    -- callback: function(x, y, w, h, element) 或 nil 清除
    setPreRenderFunction = function(self, callback)
        if callback and type(callback) ~= "function" then
            -- 支持字符串代码
            if type(callback) == "string" then
                local codeStr = [[x, y, w, h, self = ...
                ]] .. callback
                local fn, err = loadstring(codeStr)
                if not fn then return false, err end
                callback = fn
            else
                return false
            end
        end
        self.dt.preRenderFunc = callback
        self:markDirty()
        return true
    end,

    getPreRenderFunction = function(self)
        return self.dt.preRenderFunc
    end,

    -- 设置主渲染回调
    -- callback: function(x, y, w, h, element) 或 nil 使用默认渲染
    setRenderFunction = function(self, callback)
        if callback and type(callback) ~= "function" then
            if type(callback) == "string" then
                local codeStr = [[x, y, w, h, self = ...
                ]] .. callback
                local fn, err = loadstring(codeStr)
                if not fn then return false, err end
                callback = fn
            else
                return false
            end
        end
        self.dt.renderFunc = callback
        self:markDirty()
        return true
    end,

    getRenderFunction = function(self)
        return self.dt.renderFunc
    end,

    -- 设置后渲染回调（在主渲染之后调用）
    -- callback: function(x, y, w, h, element) 或 nil 清除
    setPostRenderFunction = function(self, callback)
        if callback and type(callback) ~= "function" then
            if type(callback) == "string" then
                local codeStr = [[x, y, w, h, self = ...
                ]] .. callback
                local fn, err = loadstring(codeStr)
                if not fn then return false, err end
                callback = fn
            else
                return false
            end
        end
        self.dt.postRenderFunc = callback
        self:markDirty()
        return true
    end,

    getPostRenderFunction = function(self)
        return self.dt.postRenderFunc
    end,

    -- 设置后端渲染回调（在每帧主渲染之后调用）
    -- callback: function(element) 或 nil 清除
    setBackEndFunction = function(self, callback)
        if callback and type(callback) ~= "function" then
            if type(callback) == "string" then
                local codeStr = [[self = ...
                ]] .. callback
                local fn, err = loadstring(codeStr)
                if not fn then return false, err end
                callback = fn
            else
                return false
            end
        end
        self.dt.backEndFunc = callback
        return true
    end,

    getBackEndFunction = function(self)
        return self.dt.backEndFunc
    end,

    --[[
    ============================================================================
    RenderTarget 支持（可选）
    ============================================================================
    ]]

    -- 启用/设置 RenderTarget
    setUseRenderTarget = function(self, enabled, width, height)
        self.dt.useRenderTarget = enabled and true or false
        if enabled and width and height and width > 0 and height > 0 then
            self.dt.renderTargetResolution = {w = width, h = height}
            self:rebuildRenderTarget()
        else
            self:destroyRenderTarget()
            self.dt.renderTargetResolution = {w = 0, h = 0}
        end
    end,

    isUsingRenderTarget = function(self)
        return self.dt.useRenderTarget
    end,

    setRenderTargetResolution = function(self, width, height)
        if not self.dt.useRenderTarget then return false end
        local res = self.dt.renderTargetResolution
        if res.w ~= width or res.h ~= height then
            res.w = width
            res.h = height
            self:rebuildRenderTarget()
        end
        return true
    end,

    getRenderTargetResolution = function(self)
        local res = self.dt.renderTargetResolution
        return res.w, res.h
    end,

    getCustomRenderTarget = function(self)
        return self.dt.renderTarget
    end,

    rebuildRenderTarget = function(self)
        self:destroyRenderTarget()
        local res = self.dt.renderTargetResolution
        if res.w > 0 and res.h > 0 then
            local rt = dxCreateRenderTarget(res.w, res.h, true)
            if rt then
                self.dt.renderTarget = rt
                self:addToDestructionList(rt)
            end
        end
    end,

    destroyRenderTarget = function(self)
        if isElement(self.dt.renderTarget) then
            destroyElement(self.dt.renderTarget)
            self.dt.renderTarget = nil
        end
    end,

    -- 获取渲染目标（供外部使用）
    getRenderTarget = function(self)
        return self.dt.renderTarget
    end,

    --[[
    ============================================================================
    更新逻辑
    ============================================================================
    ]]

    update = function(self)
        dgsElement2D.update(self)
    end,

    --[[
    ============================================================================
    渲染逻辑 — 三阶段渲染
    ============================================================================
    ]]

    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        if not (x and y and w and h) then return end

        local rt = self.dt.renderTarget

        -- 若有 RT，先绑定
        if self.dt.useRenderTarget and rt and isElement(rt) then
            dxSetRenderTarget(rt, true)
        end

        -- Phase 1: PreRender
        if self.dt.preRenderFunc then
            local ok, err = pcall(self.dt.preRenderFunc, x, y, w, h, self)
            if not ok then
                outputDebugString("DGS4 CustomRenderer preRender error: " .. tostring(err), 2)
            end
        end

        -- Phase 2: Main Render
        if self.dt.renderFunc then
            local ok, err = pcall(self.dt.renderFunc, x, y, w, h, self)
            if not ok then
                outputDebugString("DGS4 CustomRenderer render error: " .. tostring(err), 2)
            end
        else
            -- 默认渲染：简单矩形
            local color = self.dt.color
            dxDrawRectangle(x, y, w, h, color, self.dt.postGUI)
        end

        -- Phase 3: PostRender
        if self.dt.postRenderFunc then
            local ok, err = pcall(self.dt.postRenderFunc, x, y, w, h, self)
            if not ok then
                outputDebugString("DGS4 CustomRenderer postRender error: " .. tostring(err), 2)
            end
        end

        -- 还原 RenderTarget
        if self.dt.useRenderTarget and rt and isElement(rt) then
            dxSetRenderTarget()
        end

        -- Phase 4: BackEnd (deferred — called externally by framework)
        -- backEndFunc is called separately by the framework after all elements are rendered

        -- 更新统计
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

    -- 后端渲染入口（由框架在每帧主渲染后调用）
    renderBackEnd = function(self)
        if self.dt.backEndFunc then
            local ok, err = pcall(self.dt.backEndFunc, self)
            if not ok then
                outputDebugString("DGS4 CustomRenderer backEnd error: " .. tostring(err), 2)
            end
        end
    end,

    --[[
    ============================================================================
    清理
    ============================================================================
    ]]

    destroy = function(self)
        -- 释放 RenderTarget
        self:destroyRenderTarget()

        -- 清除回调引用
        self.dt.preRenderFunc = nil
        self.dt.renderFunc = nil
        self.dt.postRenderFunc = nil
        self.dt.backEndFunc = nil

        dgsElement2D.destroy(self)
    end,
}

--[[
================================================================================
注册为可绘制插件
================================================================================

效果：任何地方调用 dgsDrawImage(..., image = 某个 dgsCustomRenderer 实例, ...) 时，
会走这里而不是把实例当纹理交给 dxDrawImage（后者必然画不出来）。

签名与 gDGSCustomTexture 的约定一致（见 core/functions/drawable.lua）：
  (posX, posY, width, height, _, _, _, _, drawable, rotation, rotationX, rotationY,
   color, postGUI, isInRndTgt)

即：把插件当作"能在指定矩形内画出自己的东西"，这样它就能被当作图像源
塞进 dgsImage / dgsNineSlice / 任何接受 image 参数的控件。
]]
dgsRegisterCustomTexture("dgs-customrenderer", function(posX,posY,width,height,_,_,_,_,drawable,rotation,rotationX,rotationY,color,postGUI,isInRndTgt)
	local instance = dgsResolveDrawableInstance(drawable)
	if not instance then return end

	-- 用户回调失败时不能连累整帧渲染，与 render() 的 pcall 策略一致
	local fn = instance.dt.renderFunc
	if fn then
		local ok, err = pcall(fn, posX, posY, width, height, instance)
		if not ok then
			outputDebugString("DGS4 CustomRenderer plugin draw error: " .. tostring(err), 2)
		end
	else
		-- 未设置回调时退化为纯色矩形，与 render() 的默认行为一致
		dxDrawRectangle(posX, posY, width, height, color or instance.dt.color, postGUI)
	end
end)

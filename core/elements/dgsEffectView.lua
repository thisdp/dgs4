--[[
================================================================================
DGS4 EffectView — 着色器特效视图元素
================================================================================

功能：将子元素渲染到内部 RenderTarget，再通过可选的着色器(shader)特效
      处理后输出到屏幕。适用于模糊、发光、色彩调整等后处理效果。

继承链：dgsElement → dgsElement2D → dgsEffectView
类型名："dgs-effectview"
================================================================================
]]

local dxDrawImage = dxDrawImage
local dxSetRenderTarget = dxSetRenderTarget
local dxSetBlendMode = dxSetBlendMode
local dxSetShaderValue = dxSetShaderValue
local dxSetShaderTransform = dxSetShaderTransform

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsEffectView" { extends = {dgsElement2D},
    dgsEffectView = function(self, x, y, w, h, parent)
        dgsElement2D.dgsElement2D(self, "dgs-effectview")

        -- 2D position and size (overwrite defaults)
        self.dt.position = {x = x or 0, y = y or 0}
        self.dt.size = {w = w or 100, h = h or 100}

        -- EffectView specific properties
        self.dt.mainRT = nil            -- Internal RenderTarget
        self.dt.effect = nil            -- Shader effect (shader or {shader, transformParams...})
        self.dt.sourceTexture = false   -- Cached source texture for shader
        self.dt.rtNeedsRebuild = true   -- Flag: RT needs recreation
        self.dt.childOutsideHit = false -- Whether children can be hit outside bounds
        self.dt.color = tocolor(255, 255, 255, 255)  -- Overall tint color

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setParent(parent)
        return self
    end,

    --[[
    ============================================================================
    RenderTarget 管理
    ============================================================================
    ]]

    -- 设置是否子元素可超出父级命中检测
    setChildOutsideHit = function(self, enabled)
        self.dt.childOutsideHit = enabled and true or false
    end,

    getChildOutsideHit = function(self)
        return self.dt.childOutsideHit
    end,

    -- 重建内部 RenderTarget（当尺寸变化或可见性恢复时调用）
    rebuildRenderTarget = function(self)
        if isElement(self.dt.mainRT) then
            destroyElement(self.dt.mainRT)
        end
        self.dt.mainRT = nil
        self.dt.sourceTexture = false

        local w, h = self.dt.cache.size.w, self.dt.cache.size.h
        if w > 0 and h > 0 then
            local rt = dxCreateRenderTarget(w, h, true)
            if rt then
                self.dt.mainRT = rt
                self:addToDestructionList(rt)
            end
        end
        self.dt.rtNeedsRebuild = false
    end,

    -- 获取内部 RenderTarget
    getRenderTarget = function(self)
        return self.dt.mainRT
    end,

    --[[
    ============================================================================
    着色器特效管理
    ============================================================================
    ]]

    -- 设置着色器特效
    -- effect: shader element, or {shader, u, v, angle, x, y, sx, sy, ox, oy}
    --         传入 nil 移除特效
    setEffect = function(self, effect)
        if effect then
            if type(effect) == "table" then
                -- Transform shader mode: {shader, u, v, angle, x, y, sx, sy, ox, oy}
                if not isElement(effect[1]) or getElementType(effect[1]) ~= "shader" then
                    return false
                end
            elseif not isElement(effect) or getElementType(effect) ~= "shader" then
                return false
            end
        end
        self.dt.effect = effect
        self.dt.sourceTexture = false
        self:markDirty()
        return true
    end,

    getEffect = function(self)
        return self.dt.effect
    end,

    -- 设置要渲染的源元素（替代子元素渲染，将指定元素渲染到 RT）
    setSourceElement = function(self, element)
        self.dt.sourceElement = element
        self:markDirty()
    end,

    getSourceElement = function(self)
        return self.dt.sourceElement
    end,

    --[[
    ============================================================================
    更新逻辑
    ============================================================================
    ]]

    update = function(self)
        dgsElement2D.update(self)

        -- 检查 RT 是否需要重建（尺寸变化或标记重建）
        if self.dt.rtNeedsRebuild then
            self:rebuildRenderTarget()
        end

        -- 检查可见性变化导致的 RT 管理
        local cacheSize = self.dt.cache.size
        local rt = self.dt.mainRT
        if rt and isElement(rt) then
            -- 检查 RT 尺寸是否与当前缓存尺寸匹配
            -- 若不匹配则标记需要重建
        end

        if not self:isVisible() then
            -- 不可见时释放 RT 资源
            if isElement(self.dt.mainRT) then
                destroyElement(self.dt.mainRT)
                self.dt.mainRT = nil
                self.dt.sourceTexture = false
                self.dt.rtNeedsRebuild = true
            end
        elseif not self.dt.mainRT and self.dt.cache.size.w > 0 and self.dt.cache.size.h > 0 then
            self:rebuildRenderTarget()
        end
    end,

    --[[
    ============================================================================
    渲染逻辑
    ============================================================================
    ]]

    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        if not (x and y and w and h and w > 0 and h > 0) then return end

        local mainRT = self.dt.mainRT

        -- Step 1: 若有 RT，设置渲染目标并渲染子元素
        if mainRT and isElement(mainRT) then
            -- 如果 delayed rebuild was requested, do it now
            if self.dt.rtNeedsRebuild then
                self:rebuildRenderTarget()
                mainRT = self.dt.mainRT
            end
        end

        if mainRT and isElement(mainRT) then
            -- 绑定 RenderTarget 并清空
            dxSetRenderTarget(mainRT, true)
            dxSetBlendMode("add")

            -- 渲染子元素到 RT
            local children = self:getChildren()
            for i = 1, #children do
                local child = children[i]
                if child and child:isValid() and child.render then
                    child:update()
                    child:render()
                end
            end

            -- 恢复原渲染目标
            dxSetRenderTarget()

            -- Step 2: 对 RT 纹理应用 shader 并绘制到屏幕
            local drawTarget = mainRT
            local effect = self.dt.effect

            if effect then
                if type(effect) == "table" and isElement(effect[1]) then
                    -- Transform shader mode
                    if self.dt.sourceTexture ~= mainRT then
                        dxSetShaderValue(effect[1], "sourceTexture", mainRT)
                        self.dt.sourceTexture = mainRT
                    end
                    dxSetShaderTransform(effect[1],
                        effect[2], effect[3], effect[4], effect[5],
                        effect[6], effect[7], effect[8], effect[9],
                        effect[10], effect[11])
                    drawTarget = effect[1]
                elseif isElement(effect) then
                    -- Simple shader mode
                    if self.dt.sourceTexture ~= mainRT then
                        dxSetShaderValue(effect, "sourceTexture", mainRT)
                        dxSetShaderValue(effect, "textureLoad", true)
                        self.dt.sourceTexture = mainRT
                    end
                    drawTarget = effect
                end
            else
                self.dt.sourceTexture = false
            end

            -- 绘制处理后的纹理
            if drawTarget then
                dxDrawImage(x, y, w, h, drawTarget, 0, 0, 0, self.dt.color, self.dt.postGUI)
            end

            dxSetBlendMode("blend")
        else
            -- 无 RT 时的后备渲染：直接渲染子元素到屏幕
            local children = self:getChildren()
            for i = 1, #children do
                local child = children[i]
                if child and child:isValid() and child.render then
                    child:update()
                    child:render()
                end
            end
        end

        -- 更新统计
        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

    --[[
    ============================================================================
    清理
    ============================================================================
    ]]

    destroy = function(self)
        -- 释放 RenderTarget
        if isElement(self.dt.mainRT) then
            destroyElement(self.dt.mainRT)
            self.dt.mainRT = nil
        end
        self.dt.effect = nil
        self.dt.sourceTexture = false

        dgsElement2D.destroy(self)
    end,
}

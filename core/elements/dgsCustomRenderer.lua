--[[
================================================================================
DGS4 CustomRenderer — custom renderer element
================================================================================

Purpose: lets users fully control the element's render pipeline. Provides three render stages
      (preRender / render / postRender), each of which can have a custom callback.
      Suitable for custom rendering needs of plugins.

Inheritance chain: dgsElement → dgsElement2D → dgsCustomRenderer
Type name: "dgs-customrenderer"
================================================================================
]]

local loadstring = loadstring
local dxDrawRectangle = dxDrawRectangle
local dxSetRenderTarget = dxSetRenderTarget

-- @dgsLazy this file is loaded only on first call (tools/scan_lazy.py scans to generate wake)
class "dgsCustomRenderer" { extends = {dgsElement2D},
    dgsCustomRenderer = function(self, x, y, w, h, parent)
        dgsElement2D.dgsElement2D(self, "dgs-customrenderer")

        -- Declare the plugin name: so dgsDrawImage(image=this instance) goes through the draw function in the registry,
        -- instead of passing the instance as a texture to dxDrawImage (which would surely fail).
        -- The name must match the registration name in dgsRegisterCustomTexture at the end of the file.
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
    Render stage function management
    ============================================================================
    ]]

    -- Set the pre-render callback (called before the main render)
    -- callback: function(x, y, w, h, element) or nil to clear
    setPreRenderFunction = function(self, callback)
        if callback and type(callback) ~= "function" then
            -- Also accepts a string of code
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

    -- Set the main render callback
    -- callback: function(x, y, w, h, element) or nil for the default render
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

    -- Set the post-render callback (called after the main render)
    -- callback: function(x, y, w, h, element) or nil to clear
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

    -- Set the back-end render callback (called after each frame's main render)
    -- callback: function(element) or nil to clear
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
    RenderTarget support (optional)
    ============================================================================
    ]]

    -- Enable/set RenderTarget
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

    -- Get the render target (for external use)
    getRenderTarget = function(self)
        return self.dt.renderTarget
    end,

    --[[
    ============================================================================
    Update logic
    ============================================================================
    ]]

    update = function(self)
        dgsElement2D.update(self)
    end,

    --[[
    ============================================================================
    Render logic — three-stage rendering
    ============================================================================
    ]]

    render = function(self)
        if not self:isVisible() then return end

        local c = self.dt.cache
        local x, y = c.position.x, c.position.y
        local w, h = c.size.w, c.size.h
        if not (x and y and w and h) then return end

        local rt = self.dt.renderTarget

        -- If there is an RT, bind it first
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
            -- Default render: a simple rectangle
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

        -- Restore the RenderTarget
        if self.dt.useRenderTarget and rt and isElement(rt) then
            dxSetRenderTarget()
        end

        -- Phase 4: BackEnd (deferred — called externally by framework)
        -- backEndFunc is called separately by the framework after all elements are rendered

        -- Update stats
    end,

    -- Back-end render entry (called by the framework after each frame's main render)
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
    Cleanup
    ============================================================================
    ]]

    destroy = function(self)
        -- Release the RenderTarget
        self:destroyRenderTarget()

        -- Clear callback references
        self.dt.preRenderFunc = nil
        self.dt.renderFunc = nil
        self.dt.postRenderFunc = nil
        self.dt.backEndFunc = nil

        dgsElement2D.destroy(self)
    end,
}

--[[
================================================================================
Register as a drawable plugin
================================================================================

Effect: anywhere dgsDrawImage(..., image = some dgsCustomRenderer instance, ...) is called,
it goes here instead of passing the instance as a texture to dxDrawImage (the latter would surely fail to draw).

The signature matches the gDGSCustomTexture convention (see core/functions/drawable.lua):
  (posX, posY, width, height, _, _, _, _, drawable, rotation, rotationX, rotationY,
   color, postGUI, isInRndTgt)

That is: treat the plugin as "something that can draw itself inside a given rectangle", so it can be used as an image source
inside dgsImage / dgsNineSlice / any control accepting an image argument.
]]
dgsRegisterCustomTexture("dgs-customrenderer", function(posX,posY,width,height,_,_,_,_,drawable,rotation,rotationX,rotationY,color,postGUI,isInRndTgt)
	local instance = dgsResolveDrawableInstance(drawable)
	if not instance then return end

	-- User callback failures must not take down the whole frame render; consistent with render()'s pcall policy
	local fn = instance.dt.renderFunc
	if fn then
		local ok, err = pcall(fn, posX, posY, width, height, instance)
		if not ok then
			outputDebugString("DGS4 CustomRenderer plugin draw error: " .. tostring(err), 2)
		end
	else
		-- Without a callback it degrades to a solid rectangle, consistent with render()'s default behavior
		dxDrawRectangle(posX, posY, width, height, color or instance.dt.color, postGUI)
	end
end)

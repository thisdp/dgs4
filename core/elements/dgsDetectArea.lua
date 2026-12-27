--[[
================================================================================
DGS4 Detect Area Element - dgsDetectArea
================================================================================

An invisible hit-detection area. It does not render any visual content but
intercepts mouse events. Supports custom hit-test functions for defining
arbitrary detection shapes (circle, diamond, pixel-perfect, etc.).

Built-in shape presets: "default" (full rectangle), "circle".

Inheritance chain: dgsElement -> dgsElement2D -> dgsDetectArea
]]

-- Built-in hit function presets (Lua code strings evaluated at call time)
local builtInFunctions = {
    default = [[
        return true
    ]],
    circle = [[
        return math.sqrt((mxRlt - 0.5)^2 + (myRlt - 0.5)^2) < 0.5
    ]],
}

-- Prefix injected before user's Lua code to unpack arguments into named locals.
-- The compiled function receives (...), unpacks into scope, then executes the body.
local detectAreaPreDefine = [[
    local args = {...}
    local mxRlt, myRlt, mxAbs, myAbs, x, y, w, h = args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8]
]]

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsDetectArea" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsDetectArea = function(self, parent, x, y, w, h)
        -- Initialize dgsElement2D base
        dgsElement2D.dgsElement2D(self, "dgs-detectarea")

        x = x or 0
        y = y or 0
        w = w or 100
        h = h or 100

        self:setPosition(x, y)
        self:setSize(w, h)

        -- DetectArea-specific properties
        self.dt.checkFunction = nil   -- Compiled hit function or nil (uses rectangle default)

        -- Set default hit function: rectangle detection
        self:setHitFunction("default")

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Hit Function Management
================================================================================

The hit function receives 8 arguments:
    mxRlt  - mouse X relative to the area (0..1)
    myRlt  - mouse Y relative to the area (0..1)
    mxAbs  - absolute mouse X (screen pixel)
    myAbs  - absolute mouse Y (screen pixel)
    x      - area top-left X (screen pixel)
    y      - area top-left Y (screen pixel)
    w      - area width (screen pixel)
    h      - area height (screen pixel)

It must return true (hit) or false (miss).

Three modes are supported:
    1. String (Lua code)   - compiled at call time with the predefine wrapper
    2. String (preset name) - "default", "circle"
    3. Function             - used directly; must accept the 8 arguments above
    4. nil                  - clears the function, falls back to rectangle default
================================================================================
]]
    setHitFunction = function(self, func)
        if func == nil then
            self.dt.checkFunction = nil
        elseif type(func) == "function" then
            -- Direct function reference
            self.dt.checkFunction = func
        elseif type(func) == "string" then
            -- Resolve built-in preset
            local code = builtInFunctions[func] or func
            -- Compile with argument-unpacking prefix
            local fn, err = loadstring(detectAreaPreDefine .. code)
            if not fn then
                -- Compilation failed; fall back to default
                self.dt.checkFunction = nil
                return false, err
            end
            self.dt.checkFunction = fn
        else
            return false
        end
        self:markDirty()
        return true
    end,

    getHitFunction = function(self)
        return self.dt.checkFunction
    end,

--[[
================================================================================
Hit Detection Override

Overrides dgsElement2D:isHit() to use the custom check function.
Performs bounding-box rejection first, then delegates to the custom function.
================================================================================
]]
    isHit = function(self, mouseX, mouseY)
        -- Visibility check
        if not self:isVisible() then
            return false
        end

        local cache = self.dt.cache
        local pos = cache.position
        local size = cache.size

        if not pos or not size then
            return false
        end

        local x, y = pos.x, pos.y
        local w, h = size.w, size.h

        if not (x and y and w and h) then
            return false
        end

        -- Bounding-box pre-check
        if mouseX < x or mouseX > x + w or mouseY < y or mouseY > y + h then
            return false
        end

        -- Calculate normalized coordinates (0-1 within the area)
        local mxRlt = (mouseX - x) / w
        local myRlt = (mouseY - y) / h

        -- Delegate to the custom check function if one is set
        local checkFn = self.dt.checkFunction
        if type(checkFn) == "function" then
            return checkFn(mxRlt, myRlt, mouseX, mouseY, x, y, w, h) and true or false
        end

        -- Default: full rectangle hit
        return true
    end,

--[[
================================================================================
Render (no-op)

DetectArea does not render any visual content. It is purely a hit-detection
element. The render method is intentionally empty.
================================================================================
]]
    render = function(self)
        -- DetectArea is invisible; no rendering needed.
        -- Debug visualization can be added in the future via a debug mode flag.
    end,

--[[
================================================================================
Default Hit Function

Static utility that can be used as a reference/default check function.
Always returns true (full area hit).
================================================================================
]]
    defaultHitFunction = function(self, mxRlt, myRlt, mxAbs, myAbs)
        return true
    end,
}

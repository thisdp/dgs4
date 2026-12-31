--[[
================================================================================
DGS4 2D element base class
================================================================================

Design ideas:
  - Lightweight extension: add 2D-specific features on top of dgsElement
  - CSS-like coordinate system: supports 8 units px/%/auto/fr/vw/vh/em/rem + function
  - Colors and alpha: supports color and alpha values
  - Post-processing support: supports postGUI (MTA's after-render)

Inheritance chain: dgsElement → dgsElement2D → concrete element types (Button, Label, etc.)

Coordinate/size formats (CSS-like):
  number    100       fixed pixels
  "50%"     "50%"     percentage of the parent's size
  "auto"    "auto"    computed from content (calls getNaturalSize)
  "1fr"     "1fr"     in dgsLayout: share remaining space proportionally
  "50vw"    "50vw"    percentage of screen width (viewport width)
  "30vh"    "30vh"    percentage of screen height (viewport height)
  "1.5em"   "1.5em"   multiple of the element's own font size height
  "2rem"    "2rem"    multiple of the root font size height (gRootFontSize)
  function  fn(...)   dynamic computation function

setPosition(x, y, relative) / setSize(w, h, relative):
  nil = keep the current value unchanged
  relative=true = convert a 0~1 number to a percentage (old API compatibility)
]]

-- Root font size (used by rem units; can be overridden by the global style system)
gRootFontSize = dxGetFontHeight(1, "default")

-- Solid-color Shader — replaces dxDrawRectangle to support rotation
-- dxDrawImage natively supports the rotation argument; with this shader it can draw a rotated solid rectangle
-- Equivalent to drawing a rectangle with a GPU primitive (triangle strip); vertices can be transformed for rotation/scaling
local gSolidRectShader
local SOLID_RECT_SHADER = [[
float4 rectColor : register(c0);
float4 main(float2 tex : TEXCOORD0) : COLOR0 {
    return rectColor;
}
technique SolidRect {
    pass P0 { PixelShader = compile ps_2_a main(); }
}
]]

local function _getSolidRectShader()
    if not isElement(gSolidRectShader) then
        gSolidRectShader = dxCreateShader(SOLID_RECT_SHADER, 0, 0, false, "all")
    end
    return gSolidRectShader
end

local screenW, screenH = guiGetScreenSize()

-- Numbers and percentages are computed directly; other units return nil
function dgsPlainLength(value, whole)
    if type(value) == "number" then return value end
    if type(value) == "table" and value.u == 2 and whole then return value.v / 100 * whole end
end

-- "50%" as a size limit -> its parsed form, false when it cannot be read
local limitUnits = setmetatable({}, { __index = function(known, text)
    local unit = dgsCSSParseUnit(text)
    known[text] = type(unit) == "table" and unit.u ~= 1 and unit.u ~= 4 and unit or false
    return known[text]
end })

class "dgsElement2D" { extends = {dgsElement},
    dgsElement2D = function(self, elementType, element)
        dgsElement.dgsElement(self, elementType or "dgs-element2d", element)

        -- 2D-specific properties: position and size (support CSS-like formats)
        self.dt.position = {x = 0, y = 0}
        self.dt.size = {w = 100, h = 100}

        -- 2D-specific properties: rotation
        self.dt.rotation = 0
        self.dt.rotationCenter = {x = 0.5, y = 0.5}

        -- 2D-specific properties: hit testing
        self.dt.hitFunction = nil
        self.dt.focusable = false

        -- 2D-specific properties: color and alpha
        self.dt.color = tocolor(255, 255, 255, 255)
        self.dt.transparent = 1.0
        self.dt.blendMode = "blend"
        self.dt.postGUI = gDGSRenderSettings.postGUI
        self.dt.postGUIFollow = true       -- When postGUI is not set on the element: follow the global setting

        -- Visual style: corner radius and shadow (CSS borderRadius / boxShadow)
        self.dt.borderRadius = 0
        self.dt.boxShadow = nil

        -- 2D-specific properties: cached position and size
        self.dt.cache.position = {x = 0, y = 0}
        self.dt.cache.size = {w = 100, h = 100}
        self.dt.cache.absSize = {w = 100, h = 100}

        -- Min/max size constraints (bounds for auto/fr modes)
        self.dt.minSize = nil   -- {w, h}
        self.dt.maxSize = nil   -- {w, h}

        return self
    end,

    -- Get the style for this component and remember which resource it belongs to (fonts looked up on each draw)
    useStyle = function(self, section)
        local caller = sourceResource
        local owner = caller and caller ~= resource and caller or "global"
        local style = dgsStyleOf(owner)
        local dt = self.dt
        dt.styleOwner, dt.styleSection = owner, section
        dt.disabledColor, dt.disabledColorPercent = style.disabledColor, style.disabledColorPercent
        dt.changeOrder = style.changeOrder
        return style[section], owner
    end,

--[[
================================================================================
Color and alpha management
================================================================================
]]

    setColor = function(self, r, g, b, a)
        if type(r) == "string" then r = dgsReadColor(r) end
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            a = a or 255
            self.dt.color = tocolor(r, g, b, a)
            self:markPaint()
        elseif type(r) == "number" and g == nil then
            self.dt.color = r
            self:markPaint()
        end
    end,

    getColor = function(self)
        return self.dt.color
    end,

    setTransparent = function(self, transparent)
        transparent = math.clamp(transparent or 1, 0, 1)
        if self.dt.transparent == transparent then return end
        self.dt.transparent = transparent
        self:markDirty()
    end,

    getTransparent = function(self)
        return self.dt.transparent
    end,

--[[
================================================================================
Render options
================================================================================
]]

    setBlendMode = function(self, mode)
        if mode == "blend" or mode == "add" or mode == "modulate" or mode == "none" then
            self.dt.blendMode = mode
            self:markDirty()
        end
    end,

    getBlendMode = function(self)
        return self.dt.blendMode
    end,

    setPostGUI = function(self, postGUI)
        if postGUI == nil then
            self.dt.postGUIFollow, self.dt.postGUI = true, gDGSRenderSettings.postGUI
        else
            self.dt.postGUIFollow, self.dt.postGUI = false, postGUI and true or false
        end
        self:markDirty()
    end,

    isPostGUI = function(self)
        return self.dt.postGUI
    end,

--[[
================================================================================
Internal: parse unit strings → structured cache

Called in setPosition/setSize; parses strings into {u=unitCode, v=number},
avoiding regex matching on the resolveValue hot path.

unitCode:
  0 = raw number (stored in the value itself, not a table)
  1 = auto
  2 = %   (percentage of parent)
  3 = px  (explicit pixels)
  4 = fr  (fraction of remaining space)
  5 = vw  (percentage of screen width)
  6 = vh  (percentage of screen height)
  7 = em  (multiple of own font size)
  8 = rem (multiple of root font size)
  9 = fn  (dynamic function, stored in the value itself)
  10 = calc() / min() / max() / clamp()
================================================================================
]]

    -- Unit parsing is centralized in utils/cssUtils.lua
    _parseUnit = function(self, value)
        return dgsCSSParseUnit(value)
    end,

--[[
================================================================================
Position and size management

setPosition(x, y [, relative])
setSize(w, h [, relative])

Argument formats:
  number      100        fixed pixels
  "100px"     "100px"    explicit pixels
  "50%"       "50%"      percentage of parent
  "auto"      "auto"     fit content (w/h only)
  "1fr"       "1fr"      fraction of remaining space
  "50vw"      "50vw"     percentage of screen width
  "30vh"      "30vh"     percentage of screen height
  "1.5em"     "1.5em"    multiple of own font size
  "2rem"      "2rem"     multiple of root font size
  "calc(100% - 20px)"    also min(), max() and clamp()
  function    fn(...)    dynamic computation
  nil         nil        keep the current value

  relative=true: turn a number value ×100 into % (old API compatibility)
================================================================================
]]

    setPosition = function(self, x, y, relative)
        local place = self.dt.position
        local changedX = x ~= nil and self:_store(place, "x", "_rawX", x, relative)
        local changedY = y ~= nil and self:_store(place, "y", "_rawY", y, relative)
        if changedX or changedY then self:markDirty() end
        return true
    end,

    getPosition = function(self)
        return self.dt.position._rawX, self.dt.position._rawY
    end,

    setSize = function(self, w, h, relative)
        local size = self.dt.size
        local changedW = w ~= nil and self:_store(size, "w", "_rawW", w, relative)
        local changedH = h ~= nil and self:_store(size, "h", "_rawH", h, relative)
        if changedW or changedH then self:markDirty() end
        return true
    end,

    getSize = function(self)
        return self.dt.size.w, self.dt.size.h
    end,

    -- Store a position or size; return whether it changed
    _store = function(self, box, key, rawKey, value, relative)
        if type(value) == "number" then
            local old = box[key]
            if relative == true then
                if type(old) == "table" and old.u == 2 and old.v == value * 100 then return false end
                value = { u = 2, v = value * 100 }
                box[key], box[rawKey] = value, value
                return true
            end
            box[rawKey] = value
            if old == value then return false end
            box[key] = value
            return true
        end
        if box[rawKey] == value then return false end
        box[key], box[rawKey] = self:_parseUnit(value), value
        return true
    end,

    -- ==================== Pixel values you can query anytime (without waiting for the next layout) ====================

    -- Children's percentages are computed against this. Containers with a title bar or tab header override it
    getInnerSize = function(self) return self:getPixelSize() end,
    getParentSize = function(self)
        if self.parent and self.parent.getInnerSize then return self.parent:getInnerSize() end
        return screenW, screenH
    end,

    getPixelSize = function(self)
        local place = self:getPlace()
        if place then return place[3], place[4] end
        local w, h = self.dt.size.w, self.dt.size.h
        local limited = self.dt.minSize or self.dt.maxSize
        if not limited and type(w) == "number" and type(h) == "number" then return w, h end
        local pw, ph
        if limited or type(w) == "table" and w.u == 2 or type(h) == "table" and h.u == 2 then pw, ph = self:getParentSize() end
        w, h = dgsPlainLength(w, pw), dgsPlainLength(h, ph)
        if w and h then
            if limited then return self:clampSize(w, h, pw, ph) end
            return w, h
        end
        dgsUpdateDirtyElements()                    -- auto, fr and the like are only known after the real layout pass
        return self.dt.cache.exactW or 0, self.dt.cache.exactH or 0
    end,

    -- Position relative to the parent, as set in (alignment not applied)
    getLocalPosition = function(self)
        local place = self:getPlace()
        if place then return place[1], place[2] end
        local x, y = self.dt.position.x, self.dt.position.y
        if type(x) == "number" and type(y) == "number" then return x, y end
        local pw, ph = self:getParentSize()
        return self:resolveValue(x, pw, "x"), self:resolveValue(y, ph, "y")
    end,

    -- The { x, y, width, height } assigned by a layout container (dgsLayout), relative to the parent. nil when not in a layout
    getPlace = function(self)
        local parent = self.parent
        if not (parent and parent.placeItems) then return end
        dgsUpdateDirtyElements()                    -- Just added and not laid out yet
        return self.dt.place
    end,

    -- setPosition / setSize plus onDgsPositionChange / onDgsSizeChange(old pixel value, old ratio).
    -- Like DGS3, setting the same value fires too; after firing, layout does not fire again.
    moveTo = function(self, x, y, relative)
        local pos = self.dt.position
        local rawX, rawY = pos._rawX, pos._rawY
        local ox, oy = self:getLocalPosition()
        self:setPosition(x, y, relative)
        if rawX ~= pos._rawX or rawY ~= pos._rawY then self.dt._explicitPos = true end
        self:notifyGeometry("onDgsPositionChange", ox, oy)
    end,
    resizeTo = function(self, w, h, relative)
        local size = self.dt.size
        local rawW, rawH = size._rawW, size._rawH
        local ow, oh = self:getPixelSize()
        self:setSize(w, h, relative)
        if rawW ~= size._rawW or rawH ~= size._rawH then self.dt._explicitSize = true end
        self:notifyGeometry("onDgsSizeChange", ow, oh)
    end,
    notifyGeometry = function(self, event, x, y)
        local pw, ph = self:getParentSize()
        dgsTriggerEvent(event, self, x, y, pw ~= 0 and x / pw or 0, ph ~= 0 and y / ph or 0)
    end,

    -- Position by screen coordinates (for dragging). If it was a percentage, keep storing a percentage so it keeps following parent resizes
    setScreenPosition = function(self, x, y)
        local dt, cache = self.dt, self.dt.cache
        local parent = self.parent
        local pc = parent and parent.dt.cache
        local dx, dy = x - (cache.exactX or 0), y - (cache.exactY or 0)
        local align = dt.positionAlignment
        if align and align[1] == "right" then dx = -dx end
        if align and align[2] == "bottom" then dy = -dy end
        local function move(value, delta, whole, axis)
            if type(value) == "table" and value.u == 2 then return { u = 2, v = value.v + delta / whole * 100 } end
            return self:resolveValue(value, whole, axis) + delta
        end
        self:moveTo(move(dt.position.x, dx, pc and pc.exactW or screenW, "x"), move(dt.position.y, dy, pc and pc.exactH or screenH, "y"))
    end,

    -- Resize to this many pixels; if it was a percentage, keep storing a percentage
    setSizeKeepUnit = function(self, w, h)
        local size = self.dt.size
        local pc = self.parent and self.parent.dt.cache
        local pw, ph = pc and pc.exactW or screenW, pc and pc.exactH or screenH
        self:resizeTo(type(size.w) == "table" and size.w.u == 2 and { u = 2, v = w / pw * 100 } or w,
            type(size.h) == "table" and size.h.u == 2 and { u = 2, v = h / ph * 100 } or h)
    end,

    setMinSize = function(self, w, h)
        self.dt.minSize = {w, h}
        self:markDirty()
    end,

    setMaxSize = function(self, w, h)
        self.dt.maxSize = {w, h}
        self:markDirty()
    end,

    getAbsPosition = function(self)
        local cache = self.dt.cache
        return cache.position.x, cache.position.y
    end,

    getAbsSize = function(self)
        local cache = self.dt.cache
        return cache.size.w, cache.size.h
    end,

--[[
================================================================================
Rotation and transforms
================================================================================
]]

    setRotation = function(self, angle)
        if not self:isValid() then return false end
        if not angle then return false end
        if (self.dt.rotation or 0) ~= angle then
            self.dt.rotation = angle
            self:markPaint()
        end
        return true
    end,

    getRotation = function(self)
        return self.dt.rotation or 0
    end,

    setRotationCenter = function(self, x, y)
        if not self:isValid() then return false end
        if type(x) == "table" then
            self.dt.rotationCenter = x
            self:markPaint()
            return true
        end
        x = x or 0.5; y = y or 0.5
        -- Always use the {x=, y=} shape: the constructor and isHit both read .x/.y.
        -- The old code wrote [1]/[2] here; calling it made isHit's rotation branch error on nil arithmetic.
        local rc = self.dt.rotationCenter
        if not rc or not rc.x then
            rc = {x = 0.5, y = 0.5}
            self.dt.rotationCenter = rc
        end
        rc.x = x
        rc.y = y
        self:markDirty()
        return true
    end,

    -- Offset of the rotation center from the element's center (pixels); this is what dxDrawImage expects.
    -- { x = 0.5, y = 0.5 } are ratios of width/height; the old { offsetX, offsetY, isRelative } was relative to the center anyway
    getRotationOffset = function(self, w, h)
        local rc = self.dt.rotationCenter
        if not rc then return 0, 0 end
        if rc.x then return (rc.x - 0.5) * w, ((rc.y or 0.5) - 0.5) * h end
        if rc[3] then return (rc[1] or 0) * w, (rc[2] or 0) * h end
        return rc[1] or 0, rc[2] or 0
    end,

    getRotationCenter = function(self)
        local rc = self.dt.rotationCenter
        if not rc then return 0.5, 0.5 end
        return rc.x or 0.5, rc.y or 0.5
    end,

--[[
================================================================================
Natural size (Virtual Method) — used in "auto" size mode

Subclasses may override this method to report a content-based size.
By default it inspects common fields like dt.text / dt.image to compute it.
If it cannot be computed, returns the minimum default value.
================================================================================
]]
    getNaturalSize = function(self)
        local nw, nh

        if self.dt.text then
            local width = self.dt.size.w
            nw, nh = dgsMeasureElementText(self, type(width) == "number" and width or nil)
            nw, nh = nw + 8, nh + 8
        end

        if type(self.dt.size.w) == "number" then nw = self.dt.size.w end
        if type(self.dt.size.h) == "number" then nh = self.dt.size.h end

        return nw or 20, nh or 20
    end,

    -- How big it is inside a parent of this size (already clamped by min/max size)
    wantedSize = function(self, parentW, parentH)
        local dt = self.dt
        return self:clampSize(self:resolveValue(dt.size.w, parentW, "w"), self:resolveValue(dt.size.h, parentH, "h"), parentW, parentH)
    end,
    clampSize = function(self, w, h, parentW, parentH)
        local dt = self.dt
        if dt.maxSize then
            w, h = math.min(w, self:getLimit(dt.maxSize, 1, parentW) or w), math.min(h, self:getLimit(dt.maxSize, 2, parentH) or h)
        end
        if dt.minSize then
            w, h = math.max(w, self:getLimit(dt.minSize, 1, parentW) or 0), math.max(h, self:getLimit(dt.minSize, 2, parentH) or 0)
        end
        return w, h
    end,

    -- dt.minSize / dt.maxSize = { width, height }: pixels, or a string such as "50%" or "calc(100% - 20px)".
    -- side: 1 width, 2 height. nil when there is no limit, or a percentage of a parent whose size is not known yet
    getLimit = function(self, limits, side, parentSize)
        local value = limits and limits[side]
        if not value or type(value) == "number" then return value or nil end
        local unit = limitUnits[value]
        if not unit or not parentSize and (unit.u == 2 or unit.relative) then return nil end
        return self:resolveValue(unit, parentSize, side == 1 and "w" or "h")
    end,

--[[
================================================================================
Update logic: compute absolute position and size
================================================================================
]]
    --[[
    Only computes itself, not children. Returns "whether something affecting children changed".

    Fields in the cache:
      position / size      used for drawing and hit testing, rounded (rounding controlled by dt.PixelInt)
      exactX / exactY / exactW / exactH   unrounded values; children compute from these so error does not accumulate
      alpha / enabled / visible           already merged with all parent elements
    ]]
    layout = function(self)
        local dt = self.dt
        local cache = dt.cache
        local parent = self.parent
        local pc = parent and parent.dt.cache

        -- Own position at the last layout (relative to the parent's content area) and the parent's content area size.
        -- When the parent's size changes, relative-size/relative-position/anchored children compute different values here.
        local oldLocalX, oldLocalY = cache.localX, cache.localY
        local oldParentW, oldParentH = cache.parentW, cache.parentH
        local oldW, oldH = cache.exactW, cache.exactH
        -- Events already fired synchronously by moveTo/resizeTo must not be fired again in this layout
        local explicitPos, explicitSize = dt._explicitPos, dt._explicitSize
        dt._explicitPos, dt._explicitSize = nil, nil

        local baseX, baseY, parentW, parentH = 0, 0, screenW, screenH
        local alpha, enabled, visible = dt.transparent, dt.enabled, dt.visible
        if pc and pc.inner and not dt.ignoreContentOffset then pc = pc.inner end       -- The parent has its own canvas: compute from the canvas top-left
        if pc then
            baseX, baseY = pc.exactX or 0, pc.exactY or 0
            parentW, parentH = pc.exactW, pc.exactH
            alpha, enabled, visible = alpha * pc.alpha, enabled and pc.enabled, visible and pc.visible
            -- Offset the container adds to content (scrolling, window title bar); parts like scrollbars do not move
            if not (dt.ignoreContentOffset or dt.ignoreParentTitle and parent.dt.titleHeight) then
                baseX, baseY = baseX + (pc.contentX or 0), baseY + (pc.contentY or 0)
            end
            -- The cell the parent assigned to it (table)
            local slot = dt.slot
            if slot then baseX, baseY, visible = baseX + slot[1], baseY + slot[2], visible and not slot.hidden end
        end

        local x, y, w, h
        local place = dt.place
        if place then                       -- Both position and size are decided by the layout container
            x, y, w, h = place[1], place[2], place[3], place[4]
        else
            w, h = self:wantedSize(parentW, parentH)
            x = self:resolveValue(dt.position.x, parentW, "x")
            y = self:resolveValue(dt.position.y, parentH, "y")
            -- Align to the parent's right, bottom, or center; if not set, use the parent's child alignment
            local align, parentAlign = dt.positionAlignment, parent and parent.dt.contentPositionAlignment
            local alignX = align and align[1] or parentAlign and parentAlign[1]
            local alignY = align and align[2] or parentAlign and parentAlign[2]
            if alignX == "right" then x = (parentW or 0) - x - w elseif alignX == "center" then x = x + ((parentW or 0) - w) / 2 end
            if alignY == "bottom" then y = (parentH or 0) - y - h elseif alignY == "center" then y = y + ((parentH or 0) - h) / 2 end
        end
        x, y = x + baseX, y + baseY
        -- Own position (not counting parent position, scroll offset, or parent-assigned slot); parent moves/scrolling do not count as a change
        local localX, localY = x - baseX, y - baseY

        local moved = cache.exactX ~= x or cache.exactY ~= y
        local sized = cache.exactW ~= w or cache.exactH ~= h
        local faded = cache.alpha ~= alpha or cache.enabled ~= enabled
        local shown = cache.visible ~= visible
        cache.exactX, cache.exactY, cache.exactW, cache.exactH = x, y, w, h
        cache.alpha, cache.enabled, cache.visible = alpha, enabled, visible
        if dt.attachedBy and (moved or sized) then dgsFollowAttached(self) end
        if dt.PixelInt ~= false then x, y, w, h = x - x % 1, y - y % 1, w - w % 1, h - h % 1 end
        cache.position.x, cache.position.y = x, y
        cache.size.w, cache.size.h = w, h
        cache.localX, cache.localY = localX, localY
        cache.parentW, cache.parentH = parentW, parentH
        dt.isDirty = false

        if moved or sized then gLayoutChanged = true end
        if shown then gTreeChanged = true end
        -- Move only: commands can still be used (replay adds an offset), unless there is non-translatable content inside
        if sized or faded or shown or moved and (not self.ops or self.ops.fixed) then dgsMarkElementPaint(self) end
        if (moved or sized) and parent and parent.onChildLayout and not dt.internalPart then parent:onChildLayout(self) end

        -- Only when the parent's content area really grows or shrinks do we check "parent change causes child change".
        -- Parent moves, scrolling, or layout caused by the child's own setPosition do not come here;
        -- the first layout only establishes the cache and does not count as a change. Recorded here and fired after all layout:
        -- handlers may delete elements or read positions, which mid-layout would corrupt elements not laid out yet.
        local parentResized = oldParentW ~= nil and (oldParentW ~= parentW or oldParentH ~= parentH)
        if parentResized and oldLocalX ~= nil then
            if not explicitPos and not dt.quietMove and (oldLocalX ~= localX or oldLocalY ~= localY) then
                dgsQueueLayoutEvent("onDgsPositionChange", self, oldLocalX, oldLocalY,
                    oldParentW and oldParentW ~= 0 and oldLocalX / oldParentW or 0,
                    oldParentH and oldParentH ~= 0 and oldLocalY / oldParentH or 0)
            end
            if not explicitSize and sized and oldW ~= nil then
                dgsQueueLayoutEvent("onDgsSizeChange", self, oldW, oldH,
                    oldParentW and oldParentW ~= 0 and oldW / oldParentW or 0,
                    oldParentH and oldParentH ~= 0 and oldH / oldParentH or 0)
            end
        end
        return moved or sized or faded or shown, moved and not (sized or faded or shown)
    end,

    -- Translate everything inside as a whole without recomputing layout. Scrolling and dragging go here
    moveChildren = function(self, dx, dy, onlyContent, onlyParts)
        local children = self.children
        if not children then return end
        gLayoutChanged = true
        for i = 1, #children do
            local child = children[i]
            local dt = child.dt
            local cache = dt.cache
            if cache.exactX and not (onlyContent and dt.ignoreContentOffset) and not (onlyParts and not dt.ignoreContentOffset) then
                local x, y = cache.exactX + dx, cache.exactY + dy
                cache.exactX, cache.exactY = x, y
                if dt.PixelInt ~= false then x, y = x - x % 1, y - y % 1 end
                cache.position.x, cache.position.y = x, y
                local clip = cache.clip
                if clip then
                    clip[1], clip[2], clip[3], clip[4] = clip[1] + dx, clip[2] + dy, clip[3] + dx, clip[4] + dy
                end
                if child.ops and child.ops.fixed then dgsMarkElementPaint(child) end
                if child.children then child:moveChildren(dx, dy) end
            end
        end
    end,

    updateChildren = function(self, changed)
        local children = self.children
        if not children then return end
        for i = 1, #children do
            local child = children[i]
            if changed or child.dt.isDirty then
                child:update()
                gDirtyList[child] = nil      -- Already updated; no need to process again
            end
        end
    end,

    update = function(self)
        dgsMarkElementPaint(self)            -- markDirty may be because appearance changed
        local cache = self.dt.cache
        local x, y = cache.exactX, cache.exactY
        local changed, onlyMoved = self:layout()
        if onlyMoved and x then
            self:moveChildren(cache.exactX - x, cache.exactY - y)
            changed = false
        end
        self:updateChildren(changed)
    end,

--[[
Resolve a value — hot-path optimized version

Values were already pre-parsed by _parseUnit in setPosition/setSize into a structured format:
  number           → returned directly (raw px)
  function         → call and return
  {u=1}            → auto
  {u=2, v=N}       → parent percentage N%
  {u=3, v=N}       → explicit pixels Npx
  {u=4, v=N}       → fraction of remaining space Nfr
  {u=5, v=N}       → percentage of screen width Nvw
  {u=6, v=N}       → percentage of screen height Nvh
  {u=7, v=N}       → multiple of own font size Nem
  {u=8, v=N}       → multiple of root font size Nrem
  {u=10, …}        → calc() and the like, see dgsCSSCompute

No regex or string operations — pure integer comparisons + simple arithmetic.
Safe to call thousands of times per frame.
]]
    resolveValue = function(self, value, parentValue, axis, remainingSpace)
        -- Number: returned directly (raw px, hottest path)
        if type(value) == "number" then return value end

        -- Function: call
        if type(value) == "function" then
            return value(self, parentValue, axis, remainingSpace) or 0
        end

        -- Structured cache: {u = unitCode, v = numericValue}
        if type(value) == "table" then
            local unit = value.u

            if unit == 1 then  -- auto
                if axis == "w" or axis == "h" then
                    local nw, nh = self:getNaturalSize()
                    return axis == "w" and nw or nh
                end
                return 0

            elseif unit == 2 then  -- %
                return (parentValue or 0) * value.v / 100

            elseif unit == 3 then  -- px
                return value.v

            elseif unit == 4 then  -- fr
                if remainingSpace and remainingSpace > 0 then
                    return remainingSpace * value.v
                end
                if parentValue then
                    return parentValue * value.v / (value.v + 1)
                end
                return 100

            elseif unit == 5 then  -- vw
                return (guiGetScreenSize()) * value.v / 100

            elseif unit == 6 then  -- vh
                local _, sh = guiGetScreenSize()
                return sh * value.v / 100

            elseif unit == 7 then  -- em
                local sy = (type(self.dt.textSize) == "table" and self.dt.textSize[2]) or 1
                return dxGetFontHeight(sy, self.dt.font or "default") * value.v

            elseif unit == 8 then  -- rem
                return (gRootFontSize or 15) * value.v

            elseif unit == 10 then  -- calc
                local result = dgsCSSCompute(value, function(one) return self:resolveValue(one, parentValue, axis) end)
                return (axis == "w" or axis == "h") and result < 0 and 0 or result
            end
        end

        return 0
    end,

--[[
================================================================================
Hit testing
================================================================================
]]
    -- Screen coordinates → element-local coordinates.
    -- Convention: local coordinates have the element's [top-left] as origin, with rotation already undone (back inside the unrotated box).
    -- Returning nil, nil means the cache has not been computed yet (the element has not been update'd).
    -- Note: this function does not decide hit or miss, only transforms coordinates — onDgsMouseMove needs immediate
    --        local coordinates, which must have a value even if the pointer has already left the element.
    screenToLocal = function(self, mouseX, mouseY)
        local cache = self.dt.cache
        local pos, size = cache.position, cache.size
        if not pos or not size then return nil, nil end
        local ax, ay = pos.x, pos.y
        local sw, sh = size.w, size.h
        if not (ax and ay and sw and sh) then return nil, nil end

        local rot = self.dt.rotation
        if not rot or rot == 0 then
            return mouseX - ax, mouseY - ay
        end

        local rad = math.rad(rot)
        local s, c = math.sin(rad), math.cos(rad)
        local ox, oy = self:getRotationOffset(sw, sh)
        local rcx, rcy = 0.5 + ox / sw, 0.5 + oy / sh
        local cx = ax + sw * rcx
        local cy = ay + sh * rcy
        local tx = mouseX - cx
        local ty = mouseY - cy
        return tx * c + ty * s + sw * rcx,
               -tx * s + ty * c + sh * rcy
    end,

    isHit = function(self, mouseX, mouseY)
        if not self:isVisible() then return false end

        local lx, ly = self:screenToLocal(mouseX, mouseY)
        if not lx then return false end

        -- Custom hit shape: the element decides whether local coordinates fall inside the shape
        if type(self.dt.hitFunction) == "function" then
            return self.dt.hitFunction(self, lx, ly)
        end

        local size = self.dt.cache.size
        return lx >= 0 and lx <= size.w and ly >= 0 and ly <= size.h
    end,

--[[
================================================================================
Basic rendering (rectangle)
================================================================================
]]
    render = function(self)
        local cache = self.dt.cache
        if not cache or not cache.position or not cache.size then return end
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h
        if not (x and y and w and h) then return end

        local r, g, b = getR(self.dt.color), getG(self.dt.color), getB(self.dt.color)
        local a = getA(self.dt.color) * self.dt.cache.alpha
        a = mathFloor(a)
        local rot = self.dt.rotation or 0

        if rot ~= 0 then
            -- Rotated path: dxDrawImage + solid shader = GPU primitive rendering
            -- dxDrawImage internally uses a triangle strip + vertex transforms, supporting rotation
            local shader = _getSolidRectShader()
            if shader then
                local rcX, rcY = self:getRotationOffset(w, h)
                dxSetShaderValue(shader, "rectColor", {r/255, g/255, b/255, a/255})
                dxDrawImage(x, y, w, h, shader, rot, rcX, rcY,
                    tocolor(255, 255, 255, 255), self.dt.postGUI)
            else
                -- Fallback when the Shader is unavailable
                dxDrawRectangle(x, y, w, h, tocolor(r, g, b, a), self.dt.postGUI)
            end
        else
            -- Fast path: no rotation → dxDrawRectangle (1 draw call, zero shader cost)
            dxDrawRectangle(x, y, w, h, tocolor(r, g, b, a), self.dt.postGUI)
        end

    end,
}

--[[
================================================================================
Type schema: dgs-element2d

position / size onGet project the internal structure into its external shape — this is the key to "eliminating inline fallbacks in components":
dt.position is actually {_rawX, x = {u=, v=}, …} (pre-parsed unit structure),
but its external meaning is "the two values the user set". Previously each component handled this difference itself;
now the schema declares it once.

Note that dgsGetProperty is `return entry.onGet(...)`; Lua forwards all return values,
so `local x, y = dgsGetProperty(el, "position")` gets both at once.
================================================================================
]]
local function geometry(getter, setter, relative)
    return {
        dirty = false,
        onSet = function(instance, value, second)
            if type(value) == "table" then value, second = value[1], value[2] end
            instance[setter](instance, value, second, relative)
        end,
        onGet = function(instance)
            local x, y = instance[getter](instance)
            if relative then
                local pw, ph = instance:getParentSize()
                x, y = pw ~= 0 and x / pw or 0, ph ~= 0 and y / ph or 0
            end
            return { x, y }
        end,
    }
end

dgsRegisterProperties("dgs-element2d", {
    position = {
        onSet = function(instance, x, y) instance:setPosition(x, y) end,
        onGet = function(instance)
            local p = instance.dt.position
            return p._rawX, p._rawY
        end,
    },

    size = {
        onSet = function(instance, w, h) instance:setSize(w, h) end,
        onGet = function(instance)
            local s = instance.dt.size
            return s._rawW, s._rawH
        end,
    },

    -- Like DGS 3: { X, Y }, relative to the parent; keys starting with rlt are ratios of the parent
    absPos = geometry("getLocalPosition", "moveTo", false),
    absSize = geometry("getPixelSize", "resizeTo", false),
    rltPos = geometry("getLocalPosition", "moveTo", true),
    rltSize = geometry("getPixelSize", "resizeTo", true),
    relative = {
        onGet = function(instance)
            local x, w = instance.dt.position.x, instance.dt.size.w
            return { type(x) == "table" and x.u == 2, type(w) == "table" and w.u == 2 }
        end,
        -- In DGS3, relative = { whether position is a parent ratio, whether size is a parent ratio }. DGS4 puts
        -- ratios in the position/size units; here they are converted from the current pixel values to keep screen position/size unchanged.
        onSet = function(instance, value)
            local rx = type(value) == "table" and value[1] and true or false
            local rs = type(value) == "table" and value[2] and true or false
            local pos, size = instance.dt.position, instance.dt.size
            local posRelative = type(pos.x) == "table" and pos.x.u == 2
            local sizeRelative = type(size.w) == "table" and size.w.u == 2
            local pw, ph = instance:getParentSize()
            if posRelative ~= rx then
                local x, y = instance:getLocalPosition()
                if rx then instance:setPosition(pw ~= 0 and x / pw or 0, ph ~= 0 and y / ph or 0, true)
                else instance:setPosition(x, y) end
            end
            if sizeRelative ~= rs then
                local w, h = instance:getPixelSize()
                if rs then instance:setSize(pw ~= 0 and w / pw or 0, ph ~= 0 and h / ph or 0, true)
                else instance:setSize(w, h) end
            end
            return true
        end,
    },
    alpha = {
        type = "number", default = 1, dirty = false,
        onSet = function(instance, value) instance:setTransparent(value) end,
        onGet = function(instance) return instance.dt.transparent end,
    },
    visible = {
        dirty = false,
        onSet = function(instance, value) instance:setVisible(value and true or false) end,
        onGet = function(instance) return instance.dt.visible end,
    },
    enabled = {
        dirty = false,
        onSet = function(instance, value) instance:setEnabled(value) end,
        onGet = function(instance) return instance.dt.enabled end,
    },
    -- DGS3's dgsApplyGeneralProperties defaults PixelInt to true for all elements
    PixelInt = { plain = "layout", default = true },
    minSize = { plain = "layout" }, maxSize = { plain = "layout" },
    ignoreParentTitle = { plain = "layout" },       -- When placed in a window, do not leave room for the title bar
    -- DGS3 defaults to an empty table ({nil,nil}); DGS4 uses nil internally for unset and substitutes an empty table when reading
    positionAlignment = { plain = "layout", default = function() return {} end },
    contentPositionAlignment = { plain = "layout", default = function() return {} end },
    disabledColor = { plain = "paint", default = true }, disabledColorPercent = { plain = "paint", default = 0.8 },
    childOutsideHit = { plain = "none" }, changeOrder = { plain = "none", default = true }, mouseButtons = { plain = "none" },
    clickCoolDown = { plain = "none" }, clickingSound = { plain = "none" }, clickingSoundVolume = { plain = "none" },
    attachedToGridList = { readOnly = true, onGet = function(instance)      -- { table, row, column }
        if not instance.dt.cell then return false end
        return { instance.parent.dt.element, instance.parent:getAttachedCell(instance) }
    end },
    moveHandlerData = { plain = "none" }, sizeHandlerData = { plain = "none" }, dragHandler = { plain = "none" },
    dgsCollider = { plain = "paint", changed = function() gHoverStale = true end }, passDrag = { plain = "none" },
    posPivot = { plain = "none" }, sizePivot = { plain = "none" },
    -- After drawing it each frame, fire onDgsElementRender (see item kind 6 in renderer.lua)
    renderEventCall = { plain = "none", changed = function() gTreeChanged = true end },
    -- Only elements that turn it on track onDgsElementEnter/Leave (like DGS3)
    enableFullEnterLeaveCheck = { plain = "none", default = false, changed = function(self, value)
        if dgsTrackFullEnterLeave then dgsTrackFullEnterLeave(self, value) end
    end },

    rotation = {
        type = "number", default = 0, dirty = false,
        onSet = function(instance, angle) instance:setRotation(angle) end,
    },

    rotationCenter = {
        onSet = function(instance, x, y) instance:setRotationCenter(x, y) end,
        onGet = function(instance) return instance.dt.rotationCenter end,
    },

    -- setColor accepts both (color) and (r,g,b,a); onSet can forward as is
    color = {
        type = "color",
        default = 0xFFFFFFFF, dirty = false,
        onSet = function(instance, r, g, b, a) instance:setColor(r, g, b, a) end,
    },

    transparent = {
        type = "number", default = 1,
        onSet = function(instance, value) instance:setTransparent(value) end, dirty = false,
    },

    blendMode = {
        type = { "blend", "add", "modulate", "none" },
        default = "blend",
        onSet = function(instance, mode) instance:setBlendMode(mode) end,
    },

    postGUI = {
        type = "boolean", default = false,
        onSet = function(instance, value) instance:setPostGUI(value) end,
    },

    focusable = { type = "boolean", default = false },

    -- Style sheets, see core/functions/styleSheet.lua
    class = { dirty = false, onSet = function(self, names) dgsRemoveClass(self, dgsGetClass(self)) if names then dgsAddClass(self, names) end end,
        onGet = function(self) return dgsGetClass(self) end },
    css = { dirty = false, onSet = function(self, css) dgsSetCSS(self, css) end },

    -- Rounded corners, border and background, see core/functions/boxStyle.lua
    borderRadius = { onSet = function(self, value) dgsBoxStyle.setRadius(self, value) end, onGet = function(self) return self.dt.borderRadius end, dirty = false },
    borderWidth = { onSet = function(self, value) dgsBoxStyle.setBorderWidth(self, value) end, onGet = function(self) return self.dt.borderWidth or 0 end, dirty = false },
    borderColor = { onSet = function(self, value) dgsBoxStyle.setBorderColor(self, value) end, onGet = function(self) return self.dt.borderColor end, dirty = false },
    border = { onSet = function(self, value) dgsBoxStyle.setBorder(self, value) end, dirty = false,
        onGet = function(self) return self.dt.borderWidth and self.dt.borderWidth > 0 and { self.dt.borderWidth, self.dt.borderColor } or "none" end },
    backgroundColor = { onSet = function(self, value) dgsBoxStyle.setBackgroundColor(self, value) end, onGet = function(self) return dgsBoxStyle.getBackgroundColor(self) end, dirty = false },
    backgroundImage = { onSet = function(self, value) dgsBoxStyle.setBackgroundImage(self, value) end, onGet = function(self) return self.dt.backgroundImage end, dirty = false },

    -- box-shadow: {x, y, blur, color, spread} or {x=,…}; nil disables
    boxShadow = {
        type = "any",
        onSet = function(instance, value)
            instance.dt.boxShadow = value
            instance:markDirty()
        end,
        onGet = function(instance) return instance.dt.boxShadow end,
    },

    -- Custom hit shape. Value nil (dgsSetProperty(el,"hitFunction",nil)) means clear,
    -- returning to the default rectangular hit test — this path bypasses validation, see the nil branch in dgsSetProperty.
    hitFunction = { type = "function" },

    dragHandler = { plain = "none" },           -- Drag and drop, see dragDrop.lua
})

-- Global postGUI changes: elements that never set it follow; all elements repaint (tab headers
-- and similar parts read the parent's postGUI, so merely marking affected elements is not enough).
function dgsApplyGlobalPostGUI(value)
    for _, element in pairs(gElements) do
        local dt = element.dt
        if dt.postGUIFollow then dt.postGUI = value end
        if dt.postGUI ~= nil then element:markPaint() end
    end
end

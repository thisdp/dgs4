--[[
================================================================================
DGS4 scrollbar (also usable as a slider)
================================================================================

scrollPosition is always 0~100; map = { min, max } decides the number shown externally; when grades > 0 it only stops on that many steps.
  multiplier          how far one step moves: { pixels, false } or { ratio of trough, true }
  troughClickAction   clicking the trough: "step" moves two steps that way, "jump" jumps directly, "none" does nothing
  cursorLength        thumb length: { pixels or ratio, is ratio }
Segment ids: 1 up/left arrow, 2 trough before the thumb, 3 thumb, 4 trough after the thumb, 5 down/right arrow.
onDgsElementScroll(scrollbar, new value, old value, new position, old position)
A bar inside a combo box, grid list or pane fires it twice, as in DGS 3: first on that element (scrollbar, new value, old value), then on the bar itself.
]]

local floor = math.floor

class "dgsScrollBar" { extends = { dgsElement2D },
    dgsScrollBar = function(self, parent, x, y, w, h, isHorizontal)
        dgsElement2D.dgsElement2D(self, "dgs-scrollbar")
        local style, owner = self:useStyle("scrollbar")
        local dt = self.dt
        dt.isHorizontal = isHorizontal and true or false
        dt.arrowImage = dgsCreateTextureFromStyle(nil, owner, style.arrowImage)
        dt.cursorImage = dgsCreateTextureFromStyle(nil, owner, style.cursorImage)
        local trough = dt.isHorizontal and style.troughImageHorizontal or style.troughImage
        if type(trough) == "table" and type(trough[1]) == "table" then
            dt.troughImage = { dgsCreateTextureFromStyle(nil, owner, trough[1]), dgsCreateTextureFromStyle(nil, owner, trough[2]) }
        else
            dt.troughImage = dgsCreateTextureFromStyle(nil, owner, trough)
        end
        dt.arrowBgColor = style.arrowBgColor or false
        dt.arrowColor = style.arrowColor or 0xFFFFFFFF
        dt.cursorColor = style.cursorColor or 0xFFFFFFFF
        dt.troughColor = style.troughColor or 0xFF1E1E1E
        dt.cursorWidth = style.cursorWidth or { 1, true }
        dt.arrowWidth = style.arrowWidth or dt.cursorWidth
        dt.troughWidth = style.troughWidth or dt.cursorWidth
        dt.imageRotation = style.imageRotation or { { 270, 270, 0 }, { 0, 0, 0 } }
        dt.scrollArrow = style.scrollArrow
        dt.cursorLength, dt.minLength = { 30, false }, 5
        dt.scrollPosition, dt.map = 0, { 0, 100 }
        dt.grades, dt.currentGrade = -1, 0
        dt.multiplier = { 1, false }
        dt.troughClickAction = "step"
        dt.locked, dt.wheelReversed, dt.troughImageSectionMode = false, false, false
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 15, h or 100)
        self:setParent(parent)
        return self
    end,

    -- ==================== Size ====================

    -- Trough length, thumb length, how far the thumb can travel, arrow length, total thickness
    getMetrics = function(self)
        local dt = self.dt
        local size = dt.cache.size
        local long, thick = size.h, size.w
        if dt.isHorizontal then long, thick = size.w, size.h end
        local arrow = dt.scrollArrow and dgsResolveLength(dt.arrowWidth, thick) or 0
        local slot = long - arrow * 2
        local length = dt.cursorLength
        local cursor = length[2] and length[1] * slot or length[1]
        if cursor < dt.minLength then cursor = dt.minLength end
        if cursor > slot then cursor = length[2] and slot or 0 end
        return slot, cursor, slot - cursor, arrow, thick, long
    end,

    -- Which segment a screen coordinate falls on
    getSection = function(self, mx, my)
        local dt = self.dt
        local position = dt.cache.position
        local slot, cursor, range, arrow, thick, long = self:getMetrics()
        local along, across = my - position.y, mx - position.x
        if dt.isHorizontal then along, across = across, along end
        if across < 0 or across > thick or along < 0 or along > long then return nil end
        local start = arrow + dt.scrollPosition / 100 * range
        if arrow > 0 and along <= arrow then return 1, along end
        if arrow > 0 and along >= long - arrow then return 5, along end
        if along < start then return 2, along end
        if along <= start + cursor then return 3, along end
        return 4, along
    end,

    -- ==================== Position ====================

    -- The only place that changes position: rounding to grades, locking, firing events all happen here
    _moveTo = function(self, position, how)
        local dt = self.dt
        if dt.locked then return false end
        position = position < 0 and 0 or position > 100 and 100 or position
        local grades = dt.grades
        if grades and grades > 0 then
            local grade = floor(position / 100 * grades + 0.5)
            dt.currentGrade = grade
            position = grade / grades * 100
        end
        local old = dt.scrollPosition
        if old == position then return true end
        dt.scrollPosition = position
        dt.moveType = how or "fast"
        self:markPaint()
        local map = dt.map
        local scale = (map[2] - map[1]) / 100
        if dt.ownerPane and dt.ownerPane.onBarMoved then dt.ownerPane:onBarMoved(self, old * scale + map[1]) end
        if dt.valid then dgsTriggerEvent("onDgsElementScroll", self, dt.element, position * scale + map[1], old * scale + map[1], position, old) end
        return true
    end,

    setScrollPosition = function(self, position, isGrade, isAbsolute)
        local dt = self.dt
        if isGrade and dt.grades and dt.grades > 0 then position = position / dt.grades * 100 end
        if not isAbsolute then position = (position - dt.map[1]) / (dt.map[2] - dt.map[1]) * 100 end
        return self:_moveTo(position, "fast")
    end,

    getScrollPosition = function(self, isGrade, isAbsolute)
        local dt = self.dt
        local position = dt.scrollPosition
        if not isAbsolute then position = position / 100 * (dt.map[2] - dt.map[1]) + dt.map[1] end
        if isGrade and dt.grades and dt.grades > 0 then position = floor(position / 100 * dt.grades + 0.5) end
        return position
    end,

    -- Move count steps (wheel = 1 step)
    step = function(self, down, count, how)
        local dt = self.dt
        local slot = self:getMetrics()
        if slot <= 0 then return end
        local amount = dt.multiplier[2] and dt.multiplier[1] * 100 or dt.multiplier[1] / slot * 100
        amount = amount * (count or 1)
        if dt.grades and dt.grades > 0 then amount = math.max(100 / dt.grades, amount) end
        if dt.wheelReversed then down = not down end
        self:_moveTo(dt.scrollPosition + (down and amount or -amount), how or "slow")
    end,

    setGrades = function(self, grades, keepMultiplier)
        local dt = self.dt
        if grades and grades > 0 and not keepMultiplier then dt.multiplier = { 1 / grades, true } end
        dt.grades = grades
        dt.currentGrade = grades and grades > 0 and floor(dt.scrollPosition / 100 * grades + 0.5) or false
        self:markPaint()
        return true
    end,

    -- ==================== Input ====================

    onScroll = function(self, down)
        self:step(down, 1, "slow")
        return true
    end,

    onMouseDown = function(self, button, mx, my)
        if not dgsIsButtonAllowed(self, button) then return end
        local section, along = self:getSection(mx, my)
        local dt = self.dt
        dt.pressed = section
        if section == 3 then
            local _, _, range = self:getMetrics()
            dt.grab = along - dt.scrollPosition / 100 * range
        end
    end,

    onMouseUp = function(self) self.dt.pressed = nil end,

    onDrag = function(self, mx, my)
        local dt = self.dt
        if dt.pressed ~= 3 then return end
        local _, _, range = self:getMetrics()
        if range <= 0 then return end
        local position = dt.cache.position
        local along = dt.isHorizontal and mx - position.x or my - position.y
        self:_moveTo((along - dt.grab) / range * 100, "fast")
    end,

    onHold = function(self)
        local dt = self.dt
        local mouse = gInputState.mousePos
        local section, along = self:getSection(mouse.x, mouse.y)
        if section ~= dt.pressed then return end        -- The thumb is already under the mouse; stop
        if section == 1 or section == 5 then
            self:step(section == 5, 0.5, "slow")
        elseif section == 2 or section == 4 then
            if dt.troughClickAction == "step" then
                self:step(section == 4, 2, "fast")
            elseif dt.troughClickAction == "jump" then
                local _, cursor, range, arrow = self:getMetrics()
                if range > 0 then self:_moveTo((along - arrow - cursor / 2) / range * 100, "fast") end
                dt.pressed, dt.grab = 3, arrow + cursor / 2      -- After jumping it can keep dragging
            end
        end
    end,

    onMouseMove = function(self, mx, my)
        local section = self:getSection(mx, my)
        if section ~= self.dt.hoverSection then
            self.dt.hoverSection = section
            self:markPaint()
        end
    end,
    onMouseLeave = function(self) self.dt.hoverSection = nil end,

    -- ==================== Drawing ====================

    insideBox = dgsBoxStyle.inside,         -- keeps to the rounded corners of the list or pane it belongs to

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h, alpha, postGUI = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha, dt.postGUI
        local slot, cursor, range, arrow, thick, long = self:getMetrics()
        local horizontal = dt.isHorizontal
        local rotation = dt.imageRotation[horizontal and 1 or 2]
        local pressed, hovered = dt.pressed, gElementState.hovered == self and dt.hoverSection or nil
        local function stateOf(section) return pressed == section and 3 or not pressed and hovered == section and 2 or 1 end

        -- Draw a segment along the scrollbar: start from the beginning, thickness centered
        local function piece(image, start, length, width, color, rot)
            if length <= 0 or not color then return end
            color = applyColorAlpha(dgsDisabledColor(self, color), alpha)
            if not image then rot = 0 end           -- Solid color does not need rotation
            local gap = (thick - width) / 2
            if horizontal then
                -- Images are made for vertical use; rotate them when used horizontally
                if rot % 180 ~= 0 then
                    dgsDrawFill(image, x + start + (length - width) / 2, y + gap + (width - length) / 2, width, length, color, postGUI, rot)
                else
                    dgsDrawFill(image, x + start, y + gap, length, width, color, postGUI, rot)
                end
            else
                dgsDrawFill(image, x + gap, y + start, width, length, color, postGUI, rot)
            end
        end

        if dt.bgColor then dgsDrawFill(dt.bgImage, x, y, w, h, applyColorAlpha(dt.bgColor, alpha), postGUI) end

        local troughWidth = dgsResolveLength(dt.troughWidth, thick)
        local troughImage, troughColor = dt.troughImage, dt.troughColor
        local image1, image2, color1, color2 = troughImage, troughImage, troughColor, troughColor
        if type(troughImage) == "table" and type(troughImage[2]) ~= "number" then image1, image2 = troughImage[1], troughImage[2] end
        if type(troughColor) == "table" then color1, color2 = troughColor[1], troughColor[2] end
        local middle = dt.scrollPosition / 100 * range + cursor / 2
        if dt.troughImageSectionMode and isElement(image1) and getElementType(image1) ~= "shader" then
            -- Images are not scaled; the two segments each show their own part
            local mw, mh = dxGetMaterialSize(image1)
            local part, gap = middle / slot, (thick - troughWidth) / 2
            local tint1 = applyColorAlpha(dgsDisabledColor(self, color1), alpha)
            local tint2 = applyColorAlpha(dgsDisabledColor(self, color2), alpha)
            if horizontal then
                dxDrawImageSection(x + arrow, y + gap, middle, troughWidth, 0, 0, mw * part, mh, image1, 0, 0, 0, tint1, postGUI)
                dxDrawImageSection(x + arrow + middle, y + gap, slot - middle, troughWidth, mw * part, 0, mw * (1 - part), mh, image2, 0, 0, 0, tint2, postGUI)
            else
                dxDrawImageSection(x + gap, y + arrow, troughWidth, middle, 0, 0, mw, mh * part, image1, 0, 0, 0, tint1, postGUI)
                dxDrawImageSection(x + gap, y + arrow + middle, troughWidth, slot - middle, 0, mh * part, mw, mh * (1 - part), image2, 0, 0, 0, tint2, postGUI)
            end
        elseif image1 == image2 and color1 == color2 and not image1 then
            piece(nil, arrow, slot, troughWidth, color1, 0)
        else
            piece(image1, arrow, middle, troughWidth, color1, rotation[3])
            piece(image2, arrow + middle, slot - middle, troughWidth, color2, rotation[3])
        end

        if arrow > 0 then
            if dt.arrowBgColor then
                piece(nil, 0, arrow, arrow, dgsPickState(dt.arrowBgColor, stateOf(1)), 0)
                piece(nil, long - arrow, arrow, arrow, dgsPickState(dt.arrowBgColor, stateOf(5)), 0)
            end
            piece(dt.arrowImage, 0, arrow, arrow, dgsPickState(dt.arrowColor, stateOf(1)), rotation[1])
            piece(dt.arrowImage, long - arrow, arrow, arrow, dgsPickState(dt.arrowColor, stateOf(5)), rotation[1] + 180)
        end
        piece(dt.cursorImage, arrow + dt.scrollPosition / 100 * range, cursor, dgsResolveLength(dt.cursorWidth, thick),
            dgsPickState(dt.cursorColor, stateOf(3)), rotation[2])
    end,
}

dgsThreeStateMethods(dgsScrollBar, "arrowColor", "cursorColor", "arrowBgColor")
dgsPlainMethods(dgsScrollBar, "paint", "locked", "scrollArrow", "wheelReversed", "troughClickAction", "troughColor", "grades")

-- Length-type properties: { value, is ratio }. When getting, specify pixels or ratio
for _, property in ipairs({ "cursorLength", "cursorWidth", "troughWidth", "arrowWidth", "multiplier" }) do
    local name = property:sub(1, 1):upper() .. property:sub(2)
    dgsScrollBar["set" .. name] = function(self, value, relative)
        return dgsSetProperty(self, property, { value, relative and true or false })
    end
    dgsScrollBar["get" .. name] = function(self, relative)
        local slot, _, _, _, thick = self:getMetrics()
        local whole = (property == "cursorLength" or property == "multiplier") and slot or thick
        local pixels = dgsResolveLength(self.dt[property], whole)
        return relative and pixels / whole or pixels
    end
end
dgsScrollBar.setArrowSize, dgsScrollBar.getArrowSize = dgsScrollBar.setArrowWidth, dgsScrollBar.getArrowWidth

dgsRegisterProperties("dgs-scrollbar", dgsMergeProperties(
    dgsPlainProperties("paint", "arrowBgColor", "arrowColor", "arrowImage", "arrowWidth", "bgColor", "bgImage", "cursorColor",
        "cursorImage", "cursorLength", "cursorWidth", "imageRotation", "isHorizontal", "map", "minLength", "scrollArrow",
        "troughColor", "troughImage", "troughImageSectionMode", "troughWidth"),
    dgsPlainProperties("none", "locked", "multiplier", "troughClickAction", "wheelReversed", "moveType", "currentGrade"), {
        scrollPosition = { type = "number", onSet = function(instance, value) instance:_moveTo(value, instance.dt.moveType) end,
            onGet = function(instance) return instance.dt.scrollPosition end, dirty = false },
        grades = { onSet = function(instance, value) instance:setGrades(value, true) end,
            onGet = function(instance) return instance.dt.grades end, dirty = false },
        -- { arrow, thumb, trough } three images at once
        image = { onSet = function(instance, value)
            instance.dt.arrowImage, instance.dt.cursorImage, instance.dt.troughImage = value[1], value[2], value[3]
            instance:markPaint()
        end, dirty = false },
    }))

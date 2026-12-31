--[[
================================================================================
DGS4 switch button
================================================================================

style:
  1  draw two blocks on each side of the knob (on color, off color)
  2  same as 1, but images are cut by position and not squashed
  3  one full background image, color blends between the two states, text changes with state
  4  one full background image, two images crossfade, no knob
isReverse swaps left and right for on and off. cursorMoveSpeed is knob movement speed (fraction moved per 1/60 second, full travel counts as 2).
]]

class "dgsSwitchButton" { extends = { dgsElement2D },
    dgsSwitchButton = function(self, parent, x, y, w, h, state, textOn, textOff)
        dgsElement2D.dgsElement2D(self, "dgs-switchbutton")
        local style, owner = self:useStyle("switchbutton")
        local dt = self.dt
        dt.colorOn, dt.colorOff, dt.cursorColor = style.colorOn, style.colorOff, style.cursorColor
        dt.imageOn, dt.imageOff = dgsStyleImages(style, owner, "imageOn"), dgsStyleImages(style, owner, "imageOff")
        dt.cursorImage = dgsStyleImages(style, owner, "cursorImage")
        dt.textColorOn, dt.textColorOff = style.textColorOn, style.textColorOff
        dt.textSize = { style.textSize[1], style.textSize[2] }
        dt.textOffset = { 0.25, true }
        dt.cursorLength = style.cursorLength or { 0.5, true }
        dt.cursorWidth = style.cursorWidth or { 1, true }
        dt.troughWidth = style.troughWidth or { 1, true }
        dt.cursorMoveSpeed, dt.clickState = 0.2, "up"
        dt.style, dt.isReverse = 1, false
        dt.state = state and true or false
        dt.stateAnim = dt.state and 1 or -1
        dt.textOn, dt.textOff = "", ""
        self:setPosition(x or 0, y or 0)
        self:setSize(w or 60, h or 24)
        self:setParent(parent)
        dgsAttachToResourceTranslation(self)
        self:setText(textOn or "", textOff or "")
        return self
    end,

    getState = function(self) return self.dt.state end,
    setState = function(self, state)
        state = state and true or false
        local old = self.dt.state
        if old == state then return true end
        self.dt.state = state
        self.dt.animTick = getTickCount()
        self:markPaint()
        if gStyleHook then gStyleHook("checked", self) end
        dgsTriggerEvent("onDgsSwitchButtonStateChange", self, state, old)
        return true
    end,

    setText = function(self, textOn, textOff)
        local dt = self.dt
        local function translated(value, key)
            if type(value) ~= "table" then
                dt[key] = nil
                return tostring(value)
            end
            dt[key] = value
            return dgsTranslate(self, value, sourceResource) or ""
        end
        if textOn ~= nil then dt.textOn = translated(textOn, "_translation_textOn") end
        if textOff ~= nil then dt.textOff = translated(textOff, "_translation_textOff") end
        self:markPaint()
        return true
    end,
    getText = function(self) return self.dt.textOn, self.dt.textOff end,

    onMouseDown = function(self, button)
        if self.dt.clickState == "down" and dgsIsButtonAllowed(self, button) then self:setState(not self.dt.state) end
    end,
    onClick = function(self)
        if self.dt.clickState ~= "down" then self:setState(not self.dt.state) end
    end,
    -- Color differs when the mouse is on the knob vs not
    onMouseMove = function(self) self:markPaint() end,

    -- Move the knob one step toward the target; returns its position (0 is leftmost)
    slide = function(self)
        local dt = self.dt
        local goal = dt.state and 1 or -1
        if dt.stateAnim ~= goal then
            local now = getTickCount()
            local step = dt.cursorMoveSpeed * (now - (dt.animTick or now)) * 0.06
            dt.animTick = now
            dt.stateAnim = goal > 0 and math.min(1, dt.stateAnim + step) or math.max(-1, dt.stateAnim - step)
            if dt.stateAnim ~= goal then dgsRequestFrame(self) end
        end
        return (1 - dt.stateAnim) / 2
    end,

    drawText = function(self, text, color, x, y, w, h, alpha)
        if text == "" then return end
        local dt = self.dt
        local shadow, size = dt.shadow, dt.textSize
        dgsDrawText(text, x, y, x + w, y + h, applyColorAlpha(color, alpha), size[1], size[2] or size[1], dgsGetElementFont(self),
            "center", "center", dt.clip or false, dt.wordBreak or false, dt.postGUI, dt.colorCoded or false, false, 0, 0, 0, 0,
            shadow and shadow[1], shadow and shadow[2], shadow and applyColorAlpha(shadow[3] or 0xFF000000, alpha), shadow and shadow[4], shadow and shadow[5])
    end,

    render = function(self)
        local dt = self.dt
        local c = dt.cache
        local x, y, w, h, alpha, postGUI = c.position.x, c.position.y, c.size.w, c.size.h, c.alpha, dt.postGUI
        local length = dgsResolveLength(dt.cursorLength, w)
        local thick = dgsResolveLength(dt.cursorWidth, h)
        local trough = dgsResolveLength(dt.troughWidth, h)
        local progress = self:slide()
        local cx, cy = x + progress * (w - length), y + (h - thick) / 2
        local ty = y + (h - trough) / 2

        local state = dgsGetElementState(self)
        if state > 1 then
            local mx = gInputState.mousePos.x
            if mx < cx or mx > cx + length then state = 1 end
        end
        local function pick(value) return dgsPickState(value, state) end
        local function tint(color) return applyColorAlpha(dgsDisabledColor(self, color), alpha) end
        local on, off = pick(dt.colorOn), pick(dt.colorOff)
        local imageOn, imageOff = pick(dt.imageOn), pick(dt.imageOff)

        local shown = dt.state ~= dt.isReverse
        local text, textColor = shown and dt.textOn or dt.textOff, shown and dt.textColorOn or dt.textColorOff
        local shift = dgsResolveLength(dt.textOffset, w)
        if shown == dt.isReverse then shift = -shift end

        if dt.style <= 2 then
            local split = cx + length / 2
            local leftImage, leftColor, rightImage, rightColor = imageOff, off, imageOn, on
            if dt.isReverse then leftImage, leftColor, rightImage, rightColor = imageOn, on, imageOff, off end
            local function side(image, color, sx, sw)
                if dt.style == 2 and isElement(image) and getElementType(image) ~= "shader" then
                    local mw, mh = dxGetMaterialSize(image)
                    dxDrawImageSection(sx, ty, sw, trough, (sx - x) / w * mw, 0, sw / w * mw, mh, image, 0, 0, 0, tint(color), postGUI)
                else
                    dgsDrawFill(image, sx, ty, sw, trough, tint(color), postGUI)
                end
            end
            side(rightImage, rightColor, split, x + w - split)
            side(leftImage, leftColor, x, split - x)
        elseif progress == 0 then
            dgsDrawFill(imageOn, x, ty, w, trough, tint(on), postGUI)
        elseif progress == 1 then
            dgsDrawFill(imageOff, x, ty, w, trough, tint(off), postGUI)
        elseif dt.style == 3 and imageOn == imageOff then
            dgsDrawFill(imageOn, x, ty, w, trough, tint(interpolateColor(on, off, progress)), postGUI)
        else
            dgsDrawFill(imageOn, x, ty, w, trough, applyColorAlpha(tint(on), 1 - progress), postGUI)
            dgsDrawFill(imageOff, x, ty, w, trough, applyColorAlpha(tint(off), progress), postGUI)
        end

        if dt.style == 4 then return self:drawText(text, textColor, x, y, w, h, alpha) end
        self:drawText(text, textColor, x + w / 2 + shift - length, y, length * 2, h, alpha)
        dgsDrawFill(pick(dt.cursorImage), cx, cy, length, thick, tint(pick(dt.cursorColor)), postGUI)
    end,
}
dgsThreeStateMethods(dgsSwitchButton, "colorOn", "colorOff", "cursorColor", "imageOn", "imageOff", "cursorImage")
dgsPlainMethods(dgsSwitchButton, "paint", "textColorOn", "textColorOff", "style", "cursorMoveSpeed", "isReverse")
for _, property in ipairs({ "cursorLength", "cursorWidth", "troughWidth", "textOffset" }) do
    local name = property:sub(1, 1):upper() .. property:sub(2)
    dgsSwitchButton["set" .. name] = function(self, value, relative) return dgsSetProperty(self, property, { value, relative and true or false }) end
    dgsSwitchButton["get" .. name] = function(self) return self.dt[property][1], self.dt[property][2] end
end
dgsTextMethods(dgsSwitchButton)

dgsOnTranslationUpdate["dgs-switchbutton"] = function(instance, key, value)
    local on, off = instance.dt._translation_textOn, instance.dt._translation_textOff
    if key then
        if on then on[key] = value end
        if off then off[key] = value end
    end
    instance:setText(on, off)
    if instance.dt._translation_font then instance:setFont(instance.dt._translation_font) end
end

dgsRegisterProperties("dgs-switchbutton", dgsMergeProperties(
    dgsPlainProperties("paint", "colorOn", "colorOff", "cursorColor", "imageOn", "imageOff", "cursorImage", "textColorOn",
        "textColorOff", "textOffset", "cursorLength", "cursorWidth", "troughWidth", "style", "isReverse", "clip", "wordBreak",
        "colorCoded", "shadow", "stateAnim"),
    dgsPlainProperties("none", "cursorMoveSpeed", "clickState"), {
        state = { onSet = function(instance, value) instance:setState(value) end,
            onGet = function(instance) return instance.dt.state end, dirty = false },
        textOn = { onSet = function(instance, value) instance:setText(value, nil) end,
            onGet = function(instance) return instance.dt.textOn end, dirty = false },
        textOff = { onSet = function(instance, value) instance:setText(nil, value) end,
            onGet = function(instance) return instance.dt.textOff end, dirty = false },
        font = { onSet = function(instance, value) instance:setFont(value) end,
            onGet = function(instance) return dgsFont.real(instance.dt.font) end, dirty = false },
        textSize = { onSet = function(instance, sx, sy)
            if type(sx) == "table" then sx, sy = sx[1], sx[2] end
            instance:setTextSize(sx, sy)
        end, onGet = function(instance) return instance.dt.textSize end, dirty = false },
    }))

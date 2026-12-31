-- Property fix regressions: progress bar progressReverse, writable relative, defaults (PixelInt/alignment/textOffset/label rotation/memo colorCoded/shadow)
showCursor(true)

local label = dgsCreateLabel(100, 60, 240, 80, "Rotate", false)
local button = dgsCreateButton(100, 160, 160, 40, "Button", false)
local memo = dgsCreateMemo(100, 220, 220, 80, "memo #FF0000", false)
local radio = dgsCreateRadioButton(380, 60, 120, 26, "radio", false)
local selector = dgsCreateSelector(380, 100, 120, 30, false)
local image = dgsCreateImage(380, 150, 100, 60, nil, false)
local pb = dgsCreateProgressBar(380, 230, 200, 30, false)
Sim.step(2)

-- Defaults
for _, item in ipairs({ { "label", label }, { "button", button }, { "memo", memo }, { "radio", radio }, { "selector", selector }, { "image", image } }) do
    local n, el = item[1], item[2]
    for _, k in ipairs({ "PixelInt", "positionAlignment", "contentPositionAlignment", "textOffset", "colorCoded", "shadow" }) do
        note(n .. "." .. k, dgsGetProperty(el, k))
    end
end
-- rotation/rotationCenter: in DGS3 only label/image/3D elements have this data key
note("label.rotation", dgsGetProperty(label, "rotation"))
note("label.rotationCenter", dgsGetProperty(label, "rotationCenter"))
note("image.rotation", dgsGetProperty(image, "rotation"))
note("image.rotationCenter", dgsGetProperty(image, "rotationCenter"))

-- label rotation
dgsSetProperty(label, "rotation", 30)
Sim.step(3) shot("labelrotation")

-- Writing back relative
local rel = dgsCreateLabel(100, 320, 160, 40, "R", false)
Sim.step(1)
local function relstate(tag)
    note(tag, dgsGetProperty(rel, "relative"), dgsGetProperty(rel, "absPos"), dgsGetProperty(rel, "rltPos"),
        dgsGetProperty(rel, "absSize"), dgsGetProperty(rel, "rltSize"))
end
relstate("relative initial")
dgsSetProperty(rel, "relative", { true, true }); Sim.step(1); relstate("relative true")
dgsSetProperty(rel, "relative", { false, false }); Sim.step(1); relstate("relative false")

-- progressReverse
dgsSetProperty(pb, "progress", 30)
Sim.step(2) shot("progress")
dgsSetProperty(pb, "progressReverse", true)
Sim.step(2) shot("progressreverse")
local pbv = dgsCreateProgressBar(600, 230, 30, 120, false)
dgsSetProperty(pbv, "style", "normal-vertical")
dgsSetProperty(pbv, "progress", 30)
dgsSetProperty(pbv, "progressReverse", true)
Sim.step(2) shot("progressvertical")

note("errors", Sim.errors or 0)

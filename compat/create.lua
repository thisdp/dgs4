--[[
================================================================================
DGS 3 compatibility: creation functions and per-component functions
================================================================================

Creation functions take positional arguments or a single table. define's second argument specifies the argument order; "w=width|wide" means the table also accepts those names.
]]

local need = dgsNeedElement

local function define(name, signature, required, build)
    local names, aliases = {}, {}
    for word in signature:gmatch("%S+") do
        local key, others = word:match("^([^=]+)=?(.*)$")
        names[#names + 1] = key
        for other in others:gmatch("[^|]+") do aliases[other] = key end
    end
    _G[name] = function(...)
        local a, first = {}, (...)
        if select("#", ...) == 1 and type(first) == "table" and not first.dt then
            for i = 1, #names do
                a[names[i]] = first[names[i]]
                if a[names[i]] == nil then a[names[i]] = first[i] end
            end
            for other, key in pairs(aliases) do
                if a[key] == nil then a[key] = first[other] end
            end
        else
            for i = 1, #names do a[names[i]] = (select(i, ...)) end
        end
        for i = 1, #names do
            local name = names[i]
            if name:find("[cC]olor") and type(a[name]) == "string" then a[name] = dgsReadColor(a[name]) end
            local expected = required[name]
            if expected and type(a[names[i]]) ~= expected then error(dgsGenAsrt(a[names[i]], name, i, expected), 2) end
        end
        local creator = sourceResource
        -- Record internal child elements created during compatibility setup first, and fire them after the main element's extras are set and before the main element's Create,
        -- so the main element's Create still happens after all arguments are set, as before, and the order matches DGS3.
        local previousQueue = gDGSCompatCreateQueue
        local queue = {}
        gDGSCompatCreateQueue = queue
        local ok, result = pcall(build, a, dgsResolveInstanceStrict(a.parent))
        gDGSCompatCreateQueue = previousQueue
        if not ok then error(result, 0) end
        local instance = result
        if not instance then return false end
        if a.relative and a.x then
            instance:setPosition(a.x, a.y, true)
            instance:setSize(a.w, a.h, true)
        end
        if a.scaleX or a.scaleY then
            local size = instance.dt.textSize or { 1, 1 }
            instance:setTextSize(a.scaleX or size[1], a.scaleY or size[2])
        end
        for _, element in ipairs(queue) do
            if element ~= instance and element.dt and element.dt.valid and isElement(element.dt.element) then
                triggerEvent("onDgsCreate", element.dt.element, creator)
            end
        end
        triggerEvent("onDgsCreate", instance.dt.element, creator)
        sourceResource = creator
        return instance.dt.valid and instance.dt.element or false
    end
end
local BOX = { x = "number", y = "number", w = "number", h = "number" }
local XYZ = { x = "number", y = "number", z = "number" }

-- Tristate values: use the style value when not given; for images, hover and pressed fall back to the normal image when not given
local function three(dt, key, normal, hover, click, follow)
    if normal == nil and hover == nil and click == nil then return end
    local old = dt[key] or {}
    if type(old) ~= "table" then old = { old, old, old } end
    if follow then
        normal = normal or old[1]
        dt[key] = { normal, hover or old[2] ~= old[1] and old[2] or normal, click or old[3] ~= old[1] and old[3] or normal }
    else
        dt[key] = { normal or old[1], hover or old[2], click or old[3] }
    end
end

-- ==================== 2D components ====================

local TOP_LEFT = { 0, 0 }      -- Shared by everyone; only the whole table is replaced, values inside are not modified
define("dgsCreateLabel", "x y w=width h=height text=txt relative=rlt parent=p textColor scaleX scaleY shadowOffsetX shadowOffsetY shadowColor hAlign=horizontalAlign|horizontalAlignment vAlign=verticalAlign|verticalAlignment", BOX, function(a, parent)
    local label = dgsLabel(parent, a.x, a.y, a.w, a.h, a.text, a.textColor)
    if a.shadowOffsetX then label.dt.shadow = { a.shadowOffsetX, a.shadowOffsetY, a.shadowColor } end
    label.dt.alignment = { a.hAlign or "left", a.vAlign or "top" }
    label.dt.textRotationCenter = TOP_LEFT      -- The old version rotates around the top-left by default; dgsLabel(...) creates one rotating around the center
    label.dt.colorCoded = false                 -- The old version displays #RRGGBB literally by default; dgsLabel(...) creates one that auto-detects it
    return label
end)

define("dgsCreateButton", "x y w=width h=height text=txt relative=rlt parent=p textColor scaleX scaleY normalImage hoveringImage clickedImage normalColor hoveringColor clickedColor", BOX, function(a, parent)
    local button = dgsButton(parent, a.x, a.y, a.w, a.h, a.text)
    if a.textColor then button.dt.textColor = a.textColor end
    three(button.dt, "image", a.normalImage, a.hoveringImage, a.clickedImage, true)
    three(button.dt, "color", a.normalColor, a.hoveringColor, a.clickedColor)
    return button
end)

define("dgsCreateImage", "x y w=width h=height image=img relative=rlt parent=p color", BOX, function(a, parent)
    return dgsImage(parent, a.x, a.y, a.w, a.h, a.image, a.color)
end)

local CHECK_STATES = "nImageF=normalUncheckedImage hImageF=hoveringUncheckedImage cImageF=clickedUnCheckedImage nColorF=normalUnCheckedColor hColorF=hoveringUnCheckedColor cColorF=clickedUnCheckedColor nImageT=normalCheckedImage hImageT=hoveringCheckedImage cImageT=clickedCheckedImage nColorT=normalCheckedColor hColorT=hoveringCheckedColor cColorT=clickedCheckedColor"
local function checkStates(dt, a)
    if a.textColor then dt.textColor = a.textColor end
    three(dt, "imageUnchecked", a.nImageF, a.hImageF, a.cImageF, true)
    three(dt, "colorUnchecked", a.nColorF, a.hColorF, a.cColorF)
    three(dt, "imageChecked", a.nImageT, a.hImageT, a.cImageT, true)
    three(dt, "colorChecked", a.nColorT, a.hColorT, a.cColorT)
end
define("dgsCreateCheckBox", "x y w=width h=height text=txt state relative=rlt parent=p textColor scaleX scaleY " .. CHECK_STATES .. " nImageN=normalIndeterminateImage hImageN=hoveringIndeterminateImage cImageN=clickedIndeterminateImage nColorN=normalIndeterminateColor hColorN=hoveringIndeterminateColor cColorN=clickedIndeterminateColor", BOX, function(a, parent)
    local box = dgsCheckBox(parent, a.x, a.y, a.w, a.h, a.text, a.state)
    checkStates(box.dt, a)
    three(box.dt, "imageIndeterminate", a.nImageN, a.hImageN, a.cImageN, true)
    three(box.dt, "colorIndeterminate", a.nColorN, a.hColorN, a.cColorN)
    return box
end)
define("dgsCreateRadioButton", "x y w=width h=height text=txt relative=rlt parent=p textColor scaleX scaleY " .. CHECK_STATES, BOX, function(a, parent)
    local radio = dgsRadioButton(parent, a.x, a.y, a.w, a.h, a.text)
    checkStates(radio.dt, a)
    return radio
end)

define("dgsCreateSwitchButton", "x y w=width h=height textOn textOff state relative=rlt parent=p textColorOn textColorOff scaleX scaleY", BOX, function(a, parent)
    local switch = dgsSwitchButton(parent, a.x, a.y, a.w, a.h, a.state, a.textOn, a.textOff)
    if a.textColorOn then switch.dt.textColorOn = a.textColorOn end
    if a.textColorOff then switch.dt.textColorOff = a.textColorOff end
    return switch
end)

define("dgsCreateProgressBar", "x y w=width h=height relative=rlt parent=p bgImage bgColor indicatorImage indicatorColor indicatorMode", BOX, function(a, parent)
    local bar = dgsProgressBar(parent, a.x, a.y, a.w, a.h)
    for _, key in ipairs({ "bgImage", "bgColor", "indicatorImage", "indicatorColor" }) do
        if a[key] then bar.dt[key] = a[key] end
    end
    bar.dt.indicatorMode = a.indicatorMode and true or false
    return bar
end)

define("dgsCreateScrollBar", "x y w=width h=height isHorizontal=horizontal relative=rlt parent=p arrowImage troughImage cursorImage nColorA=normalArrowColor hColorA=hoveringArrowColor cColorA=clickedArrowColor troughColor nColorC=normalCursorColor hColorC=hoveringCursorColor cColorC=clickedCursorColor", BOX, function(a, parent)
    local bar = dgsScrollBar(parent, a.x, a.y, a.w, a.h, a.isHorizontal)
    for _, key in ipairs({ "arrowImage", "troughImage", "cursorImage", "troughColor" }) do
        if a[key] then bar.dt[key] = a[key] end
    end
    three(bar.dt, "arrowColor", a.nColorA, a.hColorA, a.cColorA)
    three(bar.dt, "cursorColor", a.nColorC, a.hColorC, a.cColorC)
    bar.dt.disabledColor = false        -- The old scrollbar does not darken when disabled; if the script sets disabledColor, use that
    return bar
end)

define("dgsCreateScrollPane", "x y w=width h=height relative=rlt parent=p", BOX, function(a, parent)
    return dgsScrollPane(parent, a.x, a.y, a.w, a.h)
end)

define("dgsCreateScalePane", "x y w=width h=height relative=rlt parent=p resolutionX=resolX|resX resolutionY=resolY|resY", BOX, function(a, parent)
    return dgsScalePane(parent, a.x, a.y, a.w, a.h, a.resolutionX, a.resolutionY)
end)

define("dgsCreateEffectView", "x y w=width h=height relative=rlt parent=p", BOX, function(a, parent)
    return dgsEffectView(parent, a.x, a.y, a.w, a.h)
end)

function dgsEffectViewSetEffectShader(handle, shader)
    local view = need(handle, "dgsEffectViewSetEffectShader", 1, "dgs-dxeffectview")
    if not view:setEffect(shader) then error(dgsGenAsrt(shader, "dgsEffectViewSetEffectShader", 2, "shader"), 2) end
    return true
end

define("dgsCreateBrowser", "x y w=width h=height relative=rlt parent=p isLocal isTransparent resolutionX=resX resolutionY=resY color", BOX, function(a, parent)
    local browser = dgsBrowser(parent, a.x, a.y, a.w, a.h, a.isLocal, a.isTransparent, a.resolutionX, a.resolutionY)
    if a.color then browser.dt.color = a.color end
    return browser
end)

--[[
Layout. layoutStyle:
  "horizontal" / "vertical": like DGS 3, arrange one after another, size follows content
  "row" "column" "row-reverse" "column-reverse" "grid" "absolute": fixed size, the rest set by properties (see dgsLayout.lua)
  Any other string is treated as Lua and must return a function function(items, w, h, layout) that fills x, y for each items[i]
    (the { onItemAdd, onItemRemove } written in the DGS 3 docs never worked: it checked for a string instead of reading the table)
]]
define("dgsCreateLayout", "x y w=width h=height layoutStyle=style relative=rlt parent=p", BOX, function(a, parent)
    local style = a.layoutStyle
    if type(style) ~= "string" then error(dgsGenAsrt(style, "dgsCreateLayout", 5, "string"), 3) end
    local layout = dgsLayout(nil, a.x, a.y, a.w, a.h, "horizontal")
    if style == "horizontal" or style == "vertical" then
        layout.dt.fitContent = true
        layout:setLayoutType(style)
    elseif not layout:setLayoutType(style) then
        local chunk, problem = loadstring("return " .. style)
        if not chunk then layout:destroy() error("[DGS] dgsCreateLayout: failed to load layout style: " .. problem, 3) end
        local ok, arranger = pcall(chunk)
        if not ok or type(arranger) ~= "function" then
            layout:destroy()
            error("[DGS] dgsCreateLayout: layout style should return function(items, w, h, layout)", 3)
        end
        layout:setArranger(arranger)
    end
    layout:setParent(parent)
    return layout
end)

function dgsLayoutAddItem(handle, item, priority)
    local layout = need(handle, "dgsLayoutAddItem", 1, "dgs-dxlayout")
    local child = need(item, "dgsLayoutAddItem", 2)
    if priority ~= nil and type(priority) ~= "number" then error(dgsGenAsrt(priority, "dgsLayoutAddItem", 3, "number/nil"), 2) end
    if child.parent ~= layout then
        dgsDetachElements(child)
        child:setParent(layout)
    end
    if priority then layout:setItemSortPriority(child, priority) end
    return layout:getItemIndex(child)
end

function dgsLayoutRemoveItem(handle, item)
    local layout = need(handle, "dgsLayoutRemoveItem", 1, "dgs-dxlayout")
    local child = need(item, "dgsLayoutRemoveItem", 2)
    if child.parent ~= layout then return false end
    local x, y = child:getLocalPosition()
    child:setParent(nil)
    child:setPosition(x, y)
    return true
end

function dgsLayoutGetItemIndex(handle, item)
    return need(handle, "dgsLayoutGetItemIndex", 1, "dgs-dxlayout"):getItemIndex(need(item, "dgsLayoutGetItemIndex", 2))
end

local function itemLayout(item, name)
    local child = need(item, name, 1)
    if not (child.parent and child.parent.dt.type == "dgs-layout") then error(dgsGenAsrt(item, name, 1, "dgs-dxlayout as parent"), 3) end
    return child, child.parent
end
function dgsLayoutSetItemSortPriority(item, priority)
    local child, layout = itemLayout(item, "dgsLayoutSetItemSortPriority")
    if priority ~= nil and type(priority) ~= "number" then error(dgsGenAsrt(priority, "dgsLayoutSetItemSortPriority", 2, "number/nil"), 2) end
    return layout:setItemSortPriority(child, priority)
end
function dgsLayoutGetItemSortPriority(item)
    return itemLayout(item, "dgsLayoutGetItemSortPriority").dt.sortPriority or false
end

local TEXT_INPUT = "x y w=width h=height text=txt relative=rlt parent=p textColor scaleX scaleY bgImage bgColor"
local function textInput(class)
    return function(a, parent)
        local input = _G[class](parent, a.x, a.y, a.w, a.h, a.text)
        for _, key in ipairs({ "textColor", "bgImage", "bgColor" }) do
            if a[key] then input.dt[key] = a[key] end
        end
        return input
    end
end
define("dgsCreateEdit", TEXT_INPUT, BOX, textInput("dgsEdit"))
define("dgsCreateMemo", TEXT_INPUT, BOX, textInput("dgsMemo"))

define("dgsCreateGridList", "x y w=width h=height relative=rlt parent=p columnHeight bgColor columnTextColor columnColor cColorR=normalRowColor hColorR=hoveringRowColor sColorR=selectedRowColor bgImage columnImage nImageR=normalRowImage hImageR=hoveringRowImage sImageR=selectedRowImage", BOX, function(a, parent)
    local list = dgsGridList(parent, a.x, a.y, a.w, a.h)
    for _, key in ipairs({ "columnHeight", "bgColor", "columnTextColor", "columnColor", "bgImage", "columnImage" }) do
        if a[key] then list.dt[key] = a[key] end
    end
    three(list.dt, "rowColor", a.cColorR, a.hColorR, a.sColorR)
    three(list.dt, "rowImage", a.nImageR, a.hImageR, a.sImageR, true)
    return list
end)

define("dgsCreateWindow", "x y w=width h=height text=txt relative=rlt textColor titleHeight titleImage titleColor image=img color borderSize noCloseButton", BOX, function(a)
    local closable = nil
    if a.noCloseButton ~= nil then closable = not a.noCloseButton end
    local window = dgsWindow(nil, a.x, a.y, a.w, a.h, a.text, closable)
    for _, key in ipairs({ "textColor", "titleHeight", "titleImage", "titleColor", "image", "color", "borderSize" }) do
        if a[key] then window.dt[key] = a[key] end
    end
    if a.titleColor then window.dt.titleColorBlur = a.titleColor end
    return window
end)
function dgsCloseWindow(handle) return need(handle, "dgsCloseWindow", 1, "dgs-dxwindow"):close() end

define("dgsCreateComboBox", "x y w=width h=height caption=text|txt relative=rlt parent=p itemHeight textColor scaleX scaleY nImage=normalImage|defaultImage hImage=hoveringImage cImage=clickedImage nColor=normalColor|defaultColor hColor=hoveringColor cColor=clickedColor", BOX, function(a, parent)
    local combo = dgsComboBox(parent, a.x, a.y, a.w, a.h, a.caption)
    local dt = combo.dt
    if a.itemHeight then dt.itemHeight = a.itemHeight end
    if a.textColor then dt.textColor, dt.itemTextColor = a.textColor, a.textColor end
    if a.scaleX or a.scaleY then dt.itemTextSize = { a.scaleX or 1, a.scaleY or a.scaleX or 1 } end
    three(dt, "image", a.nImage, a.hImage, a.cImage, true)
    three(dt, "color", a.nColor, a.hColor, a.cColor)
    return combo
end)

define("dgsCreateSelector", "x y w=width h=height relative=rlt parent=p textColor scaleX scaleY shadowOffsetX shadowOffsetY shadowColor", BOX, function(a, parent)
    local selector = dgsSelector(parent, a.x, a.y, a.w, a.h)
    if a.textColor then selector.dt.itemTextColor = a.textColor end
    if a.shadowOffsetX then selector.dt.shadow = { a.shadowOffsetX, a.shadowOffsetY, a.shadowColor } end
    return selector
end)

define("dgsCreateLine", "x y w=width h=height relative=rlt parent=p lineWidth=lwid|lw color", BOX, function(a, parent)
    local line = dgsLine(parent, a.x, a.y, a.w, a.h, a.color, a.lineWidth)
    line:clear()
    return line
end)

-- Items without a position are only used as shapes; see dgsApplyDetectArea
define("dgsCreateDetectArea", "x y w=width h=height relative=rlt parent=p", {}, function(a, parent)
    for i, name in ipairs({ "x", "y", "w", "h" }) do
        if a.x and type(a[name]) ~= "number" then error(dgsGenAsrt(a[name], "dgsCreateDetectArea", i, "number"), 3) end
    end
    return dgsDetectArea(parent, a.x, a.y, a.w, a.h)
end)

define("dgsCreateMenu", "x y w=width h=height relative=rlt parent=p", BOX, function(a, parent)
    return dgsMenu(parent, a.x, a.y, a.w, a.h)
end)

define("dgsCreateTabPanel", "x y w=width h=height relative=rlt parent=p tabHeight bgImage bgColor", BOX, function(a, parent)
    local panel = dgsTabPanel(parent, a.x, a.y, a.w, a.h)
    if a.tabHeight then panel.dt.tabHeight = { a.tabHeight, false } end
    if a.bgImage then panel.dt.bgImage = a.bgImage end
    if a.bgColor then panel.dt.bgColor = a.bgColor end
    return panel
end)
define("dgsCreateTab", "text=txt parent=tabPanel|tabpanel scaleX scaleY textColor bgImage bgColor nImage=normalImage hImage=hoveringImage cImage=clickedImage nColor=normalColor hColor=hoveringColor cColor=clickedColor", {}, function(a)
    local tab = need(a.parent, "dgsCreateTab", 2, "dgs-dxtabpanel"):addTab(a.text)
    for _, key in ipairs({ "textColor", "bgImage", "bgColor" }) do
        if a[key] then tab.dt[key] = a[key] end
    end
    tab.dt.tabImage = { a.nImage or tab.dt.tabImage[1], a.hImage or tab.dt.tabImage[2], a.cImage or tab.dt.tabImage[3] }
    tab.dt.tabColor = { a.nColor or tab.dt.tabColor[1], a.hColor or tab.dt.tabColor[2], a.cColor or tab.dt.tabColor[3] }
    return tab
end)
function dgsDeleteTab(handle) return need(handle, "dgsDeleteTab", 1, "dgs-dxtab"):destroy() end
function dgsGetSelectedTab(handle, useNumber)
    local panel = need(handle, "dgsGetSelectedTab", 1, "dgs-dxtabpanel")
    if useNumber then return panel.dt.selected end
    local tab = panel:getActiveTab()
    return tab and tab.dt.element
end
function dgsSetSelectedTab(handle, tab)
    local panel = need(handle, "dgsSetSelectedTab", 1, "dgs-dxtabpanel")
    if type(tab) ~= "number" then tab = need(tab, "dgsSetSelectedTab", 2, "dgs-dxtab") end
    return panel:setActiveTab(tab)
end
function dgsTabPanelGetWidth(handle, includeInvisible)
    return need(handle, "dgsTabPanelGetWidth", 1, "dgs-dxtabpanel"):getHeadersWidth(includeInvisible)
end
function dgsTabPanelGetTabID(handle) return need(handle, "dgsTabPanelGetTabID", 1, "dgs-dxtab"):getIndex() end

-- ==================== 3D elements ====================

define("dgsCreate3DInterface", "x y z w=width h=height resX=resolutionX resY=resolutionY color faceX faceY faceZ distance roll",
    { x = "number", y = "number", z = "number", w = "number", h = "number", resX = "number", resY = "number" }, function(a)
    return dgs3DInterface(a.x, a.y, a.z, a.w, a.h, a.resX, a.resY, a.color, a.faceX, a.faceY, a.faceZ, a.distance, a.roll)
end)
define("dgsCreate3DText", "x y z text=txt color font sizeX=scaleX sizeY=scaleY maxDistance colorCoded", XYZ, function(a)
    return dgs3DText(a.x, a.y, a.z, a.text, a.color, a.font, a.sizeX, a.sizeY, a.maxDistance, a.colorCoded or false)
end)
define("dgsCreate3DImage", "x y z image=img color width height maxDistance", XYZ, function(a)
    return dgs3DImage(a.x, a.y, a.z, a.image, a.color, a.width, a.height, a.maxDistance)
end)
define("dgsCreate3DLine", "x y z rx ry rz lineWidth color maxDistance", XYZ, function(a)
    return dgs3DLine(a.x, a.y, a.z, a.rx, a.ry, a.rz, a.lineWidth, a.color, a.maxDistance)
end)

-- Functions usable by all four 3D element types
local function need3D(handle, name)
    local instance = need(handle, name, 1)
    if not instance.setWorldPosition then error(dgsGenAsrt(handle, name, 1, "dgs-dx3delement"), 3) end
    return instance
end
function dgs3DSetPosition(handle, x, y, z)
    local instance = need3D(handle, "dgs3DSetPosition")
    for i, value in ipairs({ x or false, y or false, z or false }) do
        if type(value) ~= "number" then error(dgsGenAsrt(value, "dgs3DSetPosition", i + 1, "number"), 2) end
    end
    return instance:setWorldPosition(x, y, z)
end
function dgs3DGetPosition(handle) return need3D(handle, "dgs3DGetPosition"):getWorldPosition() end
for name, largest in pairs({ Interior = math.huge, Dimension = 65535 }) do
    local key = name:lower()
    _G["dgs3DSet" .. name] = function(handle, value)
        local instance = need3D(handle, "dgs3DSet" .. name)
        if type(value) ~= "number" or value < -1 or value > largest then
            error(dgsGenAsrt(value, "dgs3DSet" .. name, 2, "number", "-1~" .. largest), 2)
        end
        instance.dt[key] = value - value % 1
        return true
    end
    _G["dgs3DGet" .. name] = function(handle) return need3D(handle, "dgs3DGet" .. name).dt[key] end
end

-- ==================== Plugins ====================

function dgsCreateGIF(pathOrData, lazyLoad)
    if type(pathOrData) ~= "string" then error(dgsGenAsrt(pathOrData, "dgsCreateGIF", 1, "string or binary data"), 2) end
    return dgsGIF(pathOrData, lazyLoad).dt.element
end

function dgsCreateToolTip(textColor, bgColor, bgImage) return dgsTooltip(textColor, bgColor, bgImage).dt.element end
function dgsTooltipApplyTo(tooltip, target, text, font, maxWidth)
    return need(tooltip, "dgsTooltipApplyTo", 1, "dgs-dxtooltip"):applyTo(need(target, "dgsTooltipApplyTo", 2), text, font, maxWidth)
end
function dgsTooltipRemoveFrom(target)
    local instance = need(target, "dgsTooltipRemoveFrom", 1)
    if instance.dt.tooltip then dgsTooltipLeave(instance) end
    instance.dt.tooltip = nil
    return true
end

-- ==================== Per-component functions ====================

--[[
Functions like dgsLabelSetTextColor(element, ...) call the instance's setTextColor method.
Names that match are generated automatically (export list in meta.xml); mismatches are written in RENAMED.
]]
local PREFIXES = {
    "Label", "Button", "Image", "CheckBox", "RadioButton", "SwitchButton", "ProgressBar", "ScrollBar", "ScrollPane", "ScalePane",
    "Edit", "Memo", "GridList", "ComboBox", "Selector", "TabPanel", "Window", "Menu", "Line", "Layout", "Browser", "DetectArea",
    "EffectView", "CustomRenderer", "3DInterface", "3DText", "3DImage", "3DLine",
    "GIF",
}
local RENAMED = {
    dgsLabelSetColor = "setTextColor",
    dgsTabPanelGetTabFromID = "getTab",
    dgsCheckBoxSetSelected = "setState", dgsCheckBoxGetSelected = "getState",
    dgsRadioButtonGetSelected = "isSelected",
    dgsCheckBoxSetButtonAlign = "setButtonAlignment", dgsCheckBoxGetButtonAlign = "getButtonAlignment",
    dgsRadioButtonSetButtonAlign = "setButtonAlignment", dgsRadioButtonGetButtonAlign = "getButtonAlignment",
}

local function outward(value, ...)
    if type(value) == "table" and value.dt then value = value.dt.element end
    if select("#", ...) == 0 then return value end
    return value, outward(...)
end

-- The old version returns false when there is no image; the new getImage returns nil
function dgsImageGetImage(handle)
    return outward(need(handle, "dgsImageGetImage", 1, "dgs-dximage"):getImage() or false)
end
-- Returns r, g, b, a; when whole is true, returns one combined color
function dgsLabelGetColor(handle, whole)
    local color = need(handle, "dgsLabelGetColor", 1, "dgs-dxlabel").dt.textColor
    if whole then return color end
    return fromcolor(color)
end
function dgs3DImageGetImage(handle)
    return outward(need(handle, "dgs3DImageGetImage", 1, "dgs-dx3dimage"):getImage() or false)
end

local function forward(name, prefix, rest)
    local method = RENAMED[name] or rest:sub(1, 1):lower() .. rest:sub(2)
    local typeName = "dgs-dx" .. prefix:lower()
    local changes = rest:find("^Set") or rest:find("^Add") or rest:find("^Remove") or rest:find("^Clear")
    _G[name] = function(handle, ...)
        if changes and type(handle) == "table" and not handle.dt then
            for _, item in pairs(handle) do _G[name](item, ...) end
            return true
        end
        local instance = need(handle, name, 1, typeName)
        local action = instance[method]
        if not action then error("[DGS] " .. name .. " is not supported", 2) end
        if not changes then return outward(action(instance, ...)) end
        local first, second, third = action(instance, ...)
        if first == nil then first = true end
        return outward(first, second, third)
    end
end

function dgsDefineForwarders()
    table.sort(PREFIXES, function(a, b) return #a > #b end)
    for _, name in ipairs(getResourceExportedFunctions(resource)) do
        if not _G[name] then
            for _, prefix in ipairs(PREFIXES) do
                if name:sub(1, #prefix + 3) == "dgs" .. prefix and name:sub(#prefix + 4):find("^%u") then
                    forward(name, prefix, name:sub(#prefix + 4))
                    break
                end
            end
        end
    end
end
dgsDefineForwarders()

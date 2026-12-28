-- Destroying self/parent inside an event handler, or the framework continuing to handle it or modify the same property again, must not error.
-- Each case only compares Sim.errors before and after this short section; DGS3 has a few old-code errors, DGS4 should be all 0.
showCursor(true)
local base = 0
local function check(name, fn)
    base = Sim.errors or 0
    local ok, err = pcall(fn)
    note(name, "errors", (Sim.errors or 0) - base, "ok", tostring(ok))
    if not ok then note(name .. " call error", tostring(err)) end
end
local function nuke(...)
    for i = 1, select("#", ...) do
        local e = select(i, ...)
        if isElement(e) then destroyElement(e) end
    end
end

-- 1) Text change: destroy self; after destroying self modify the same property on the parent; after destroying the parent modify another element
check("TextChange destroy self", function()
    local l = dgsCreateLabel(0, 0, 100, 20, "a", false)
    addEventHandler("onDgsTextChange", l, function() destroyElement(source) end)
    dgsSetText(l, "x")
end)
do
    local parent
    check("TextChange destroy self then set parent text", function()
        parent = dgsCreateButton(0, 30, 120, 30, "parent", false)
        local child = dgsCreateLabel(2, 2, 80, 20, "child", false, parent)
        addEventHandler("onDgsTextChange", child, function()
            destroyElement(source)
            dgsSetText(parent, "newtitle")
        end)
        dgsSetText(child, "y")
        note("parent text", dgsGetText(parent))
    end)
    nuke(parent)
end
do
    local other
    check("TextChange destroy parent then set other text", function()
        local w = dgsCreateWindow(300, 30, 200, 120, "w", false)
        local child = dgsCreateLabel(5, 30, 80, 20, "child", false, w)
        other = dgsCreateButton(520, 30, 100, 30, "other", false)
        addEventHandler("onDgsTextChange", child, function()
            destroyElement(w)
            dgsSetText(other, "after")
        end)
        dgsSetText(child, "z")
        note("other text", dgsGetText(other))
    end)
    nuke(other)
end

-- 2) Component events: the framework continues writing state after self is destroyed
check("CheckBoxChange destroy self", function()
    local cb = dgsCreateCheckBox(0, 60, 100, 20, "c", false)
    addEventHandler("onDgsCheckBoxChange", cb, function() destroyElement(source) end)
    dgsCheckBoxSetSelected(cb, true)
end)
check("PropertyChange destroy self", function()
    local l = dgsCreateLabel(0, 90, 100, 20, "p", false)
    dgsAddPropertyListener(l, "text")
    addEventHandler("onDgsPropertyChange", l, function() destroyElement(source) end)
    dgsSetProperty(l, "text", "q")
end)
check("PositionChange destroy self", function()
    local l = dgsCreateLabel(0, 120, 100, 20, "pos", false)
    addEventHandler("onDgsPositionChange", l, function() destroyElement(source) end)
    dgsSetPosition(l, 10, 120, false)
end)
check("SizeChange destroy self", function()
    local l = dgsCreateLabel(0, 150, 100, 20, "size", false)
    addEventHandler("onDgsSizeChange", l, function() destroyElement(source) end)
    dgsSetSize(l, 50, 10, false)
end)
check("ComboBoxSelect destroy self", function()
    local c = dgsCreateComboBox(0, 180, 120, 28, "c", false)
    dgsComboBoxAddItem(c, "a") dgsComboBoxAddItem(c, "b")
    addEventHandler("onDgsComboBoxSelect", c, function() destroyElement(source) end)
    dgsComboBoxSetSelectedItem(c, 2)
end)
check("ComboBoxStateChange destroy self", function()
    local c = dgsCreateComboBox(0, 220, 120, 28, "c", false)
    dgsComboBoxAddItem(c, "a")
    addEventHandler("onDgsComboBoxStateChange", c, function() destroyElement(source) end)
    dgsComboBoxSetState(c, true)
end)
check("TabSelect destroy self", function()
    local tp = dgsCreateTabPanel(250, 180, 200, 100, false)
    dgsCreateTab("A", tp)
    local b = dgsCreateTab("B", tp)
    addEventHandler("onDgsTabSelect", b, function() destroyElement(source) end)
    dgsSetSelectedTab(tp, b)
end)
check("SelectorSelect destroy self", function()
    local s = dgsCreateSelector(0, 260, 120, 28, false)
    dgsSelectorAddItem(s, "a") dgsSelectorAddItem(s, "b")
    addEventHandler("onDgsSelectorSelect", s, function() destroyElement(source) end)
    dgsSelectorSetSelectedItem(s, 2)
end)
check("GridListSelect destroy self", function()
    local g = dgsCreateGridList(0, 300, 200, 100, false)
    dgsGridListAddColumn(g, "A", 0.5)
    dgsGridListAddRow(g, "a") dgsGridListAddRow(g, "b")
    addEventHandler("onDgsGridListSelect", g, function() destroyElement(source) end)
    dgsGridListSetSelectedItem(g, 2, 1)
end)

-- 3) Input, keyboard, window, render events
do
    local e = dgsCreateEdit(550, 180, 150, 28, "abc", false)
    Sim.step(2)
    Sim.click(600, 194) Sim.step(2)
    addEventHandler("onDgsEditAccepted", e, function() destroyElement(source) end)
    check("EditAccepted destroy self", function() Sim.press("enter") Sim.step(2) end)
    nuke(e)
end
do
    local w = dgsCreateWindow(550, 220, 150, 100, "w", false)
    Sim.step(2)
    addEventHandler("onDgsWindowClose", w, function() destroyElement(source) end)
    check("WindowClose destroy self", function() dgsCloseWindow(w) Sim.step(1) end)
end
do
    local b = dgsCreateButton(0, 420, 100, 40, "m", false)
    Sim.step(2)
    addEventHandler("onDgsMouseClick", b, function() destroyElement(source) end)
    check("MouseClick destroy self", function() Sim.click(50, 440) Sim.step(2) end)
end
do
    local w = dgsCreateWindow(200, 300, 200, 150, "w", false)
    local b = dgsCreateButton(10, 40, 100, 30, "b", false, w)
    Sim.step(2)
    addEventHandler("onDgsMouseClick", b, function() destroyElement(getElementParent(source)) end)
    check("MouseClick destroy parent", function() Sim.click(260, 355) Sim.step(2) end)
end
do
    local b = dgsCreateButton(0, 480, 100, 40, "d", false)
    dgsAddDragHandler(b, { "x" })
    Sim.step(2)
    addEventHandler("onDgsDrag", b, function() destroyElement(source) end)
    check("Drag destroy self", function()
        Sim.move(50, 500) Sim.step(2)
        Sim.mouse("left", "down") Sim.step(1)
        Sim.move(70, 510) Sim.step(2)
        Sim.mouse("left", "up") Sim.step(2)
    end)
end
do
    local h = function() destroyElement(source) end
    addEventHandler("onDgsCreate", root, h)
    check("Create destroy self", function() dgsCreateLabel(700, 300, 120, 20, "new", false) Sim.step(1) end)
    removeEventHandler("onDgsCreate", root, h)
end
do
    local l = dgsCreateLabel(700, 350, 120, 20, "r", false)
    dgsSetProperty(l, "renderEventCall", true)
    Sim.step(2)
    addEventHandler("onDgsElementRender", l, function() destroyElement(source) end)
    check("ElementRender destroy self", function() Sim.step(2) end)
end
do
    local b = dgsCreateButton(700, 400, 100, 40, "e", false)
    Sim.step(2)
    addEventHandler("onDgsMouseEnter", b, function() destroyElement(source) end)
    check("MouseEnter destroy self", function() Sim.move(750, 420) Sim.step(2) end)
end
do
    local b = dgsCreateButton(700, 460, 100, 40, "f", false)
    Sim.step(2)
    addEventHandler("onDgsFocus", b, function() destroyElement(source) end)
    check("Focus destroy self", function() Sim.click(750, 480) Sim.step(2) end)
end
note("total errors", Sim.errors or 0)

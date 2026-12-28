showCursor(true)
dgsAddStyleSheet([[ * { color: gold; background-color: #223; font-size: 120%; border: 1px solid red; border-radius: 6px; opacity: .9; text-align: center; font-weight: bold }
 *:hover { background-color: rgb(90,20,20) } gridlist { row-height: 30px; row-color: #111 #333 #555 } scrollbar { cursor-color: teal; background-color: black }
 gridlist scrollbar { trough-color: navy } edit { caret-color: red; place-holder-color: gray } progressbar { indicator-color: lime } switchbutton:checked { color-on: teal } tab { background-color: maroon } ]])
local made = {}
local function add(name, element) made[#made + 1] = { name, element } end
add("window", dgsCreateWindow(10, 10, 200, 100, "w", false)) add("button", dgsCreateButton(220, 10, 100, 30, "b", false)) add("label", dgsCreateLabel(330, 10, 100, 30, "l", false))
add("edit", dgsCreateEdit(440, 10, 100, 30, "e", false)) add("memo", dgsCreateMemo(550, 10, 100, 60, "m", false)) add("check", dgsCreateCheckBox(660, 10, 100, 30, "c", true, false))
add("radio", dgsCreateRadioButton(10, 120, 100, 30, "r", false)) add("switch", dgsCreateSwitchButton(120, 120, 60, 24, "on", "off", true, false)) add("progress", dgsCreateProgressBar(200, 120, 100, 20, false))
local list = dgsCreateGridList(310, 120, 200, 100, false) dgsGridListAddColumn(list, "n", 0.8) for i = 1, 9 do dgsGridListAddRow(list, i, "r" .. i) end add("list", list)
local combo = dgsCreateComboBox(520, 120, 120, 30, "x", false) dgsComboBoxAddItem(combo, "a") add("combo", combo)
local tabs = dgsCreateTabPanel(10, 240, 200, 100, false) add("tabs", tabs) add("tab", dgsCreateTab("t1", tabs)) add("pane", dgsCreateScrollPane(220, 240, 100, 100, false)) add("bar", dgsCreateScrollBar(330, 240, 20, 100, false, false))
add("selector", dgsCreateSelector(360, 240, 100, 30, false)) add("image", dgsCreateImage(470, 240, 60, 60, nil, false)) add("menu", dgsCreateMenu(540, 240, 100, 100, false)) add("line", dgsCreateLine(10, 360, 100, 20, false))
add("layout", dgsCreateLayout(120, 360, 100, 60, "row", false)) add("area", dgsCreateDetectArea(230, 360, 60, 60, false)) add("scale", dgsCreateScalePane(300, 360, 60, 60, false, nil, 60, 60))
Sim.step(4)
for _, item in ipairs(made) do note(item[1], isElement(item[2]) and dgsGetType(item[2]) or "none", item[2] and dgsGetProperty(item[2], "borderWidth")) if item[2] then local x, y = dgsGetPosition(item[2], false, true) Sim.move(x + 4, y + 4) Sim.step(2) end end
shot("all", 3) for _, item in ipairs(made) do if isElement(item[2]) then destroyElement(item[2]) end end Sim.step(3) note("end")

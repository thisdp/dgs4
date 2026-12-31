-- Resource translation: 12 text-like element types bind to the resource-level translation table at creation; changing the resource table later
-- does not affect already-created elements; updating table contents retranslates; types outside the list do not bind.
local DGS = exports.dgs
DGS:dgsSetTranslationTable("A", { hello = "A-Hello", world = "A-World" })
DGS:dgsSetTranslationTable("B", { hello = "B-Hello", world = "B-World" })

local ORDER = {
    "switchbutton", "label", "button", "gridlist", "combobox", "edit", "window",
    "text3d", "tab", "menu", "checkbox", "radiobutton", "initial",
}
local function makeBatch(panel)
    local b = {}
    b.switchbutton = DGS:dgsCreateSwitchButton(0, 0, 60, 24, "", "", false, false)
    b.label = DGS:dgsCreateLabel(0, 0, 100, 20, "", false)
    b.button = DGS:dgsCreateButton(0, 0, 100, 20, "", false)
    b.gridlist = DGS:dgsCreateGridList(0, 0, 100, 60, false)
    b.combobox = DGS:dgsCreateComboBox(0, 0, 100, 20, "", false)
    b.edit = DGS:dgsCreateEdit(0, 0, 100, 20, "", false)
    b.window = DGS:dgsCreateWindow(0, 0, 100, 100, "", false, nil, false)
    b.text3d = DGS:dgsCreate3DText(0, 0, 4, "")
    b.tab = DGS:dgsCreateTab("", panel)
    b.menu = DGS:dgsCreateMenu(0, 0, 100, 100, false)
    b.checkbox = DGS:dgsCreateCheckBox(0, 0, 100, 20, "", false, false)
    b.radiobutton = DGS:dgsCreateRadioButton(0, 0, 100, 20, "", false)
    b.initial = DGS:dgsCreateButton(0, 0, 100, 20, { "hello" }, false)
    return b
end
local function noteNames(tag, batch)
    for _, name in ipairs(ORDER) do note(tag .. " name " .. name, DGS:dgsGetTranslationName(batch[name])) end
end
local function setTexts(batch)
    DGS:dgsSwitchButtonSetText(batch.switchbutton, { "hello" }, { "world" })
    DGS:dgsSetText(batch.label, { "hello" })
    DGS:dgsSetText(batch.button, { "hello" })
    batch.column = DGS:dgsGridListAddColumn(batch.gridlist, "c", 0.5)
    batch.row = DGS:dgsGridListAddRow(batch.gridlist)
    DGS:dgsGridListSetItemText(batch.gridlist, batch.row, batch.column, { "hello" })
    DGS:dgsComboBoxSetCaptionText(batch.combobox, { "hello" })
    DGS:dgsSetText(batch.window, { "hello" })
    DGS:dgsSetText(batch.text3d, { "hello" })
    DGS:dgsSetText(batch.tab, { "hello" })
    DGS:dgsSetText(batch.checkbox, { "hello" })
    DGS:dgsSetText(batch.radiobutton, { "hello" })
end
local function noteTexts(tag, batch)
    local on, off = DGS:dgsSwitchButtonGetText(batch.switchbutton)
    note(tag .. " switchbutton", on, off)
    note(tag .. " label", DGS:dgsGetText(batch.label))
    note(tag .. " button", DGS:dgsGetText(batch.button))
    note(tag .. " gridlist", DGS:dgsGridListGetItemText(batch.gridlist, batch.row, batch.column))
    note(tag .. " combobox", DGS:dgsComboBoxGetCaptionText(batch.combobox))
    note(tag .. " window", DGS:dgsGetText(batch.window))
    note(tag .. " 3dtext", DGS:dgsGetText(batch.text3d))
    note(tag .. " tab", DGS:dgsGetText(batch.tab))
    note(tag .. " checkbox", DGS:dgsGetText(batch.checkbox))
    note(tag .. " radiobutton", DGS:dgsGetText(batch.radiobutton))
    note(tag .. " initial", DGS:dgsGetText(batch.initial))
end

DGS:dgsSetAttachTranslation("A")
local panelA = DGS:dgsCreateTabPanel(0, 0, 300, 200, false)
local batchA = makeBatch(panelA)
noteNames("A", batchA)

-- Types outside the list: must not bind at creation
local excluded = {
    { "memo", DGS:dgsCreateMemo(0, 0, 100, 60, "", false) },
    { "tabpanel", panelA },
    { "scrollpane", DGS:dgsCreateScrollPane(0, 0, 100, 100, false) },
    { "scalepane", DGS:dgsCreateScalePane(0, 0, 100, 100, false, nil, 200, 200) },
    { "effectview", DGS:dgsCreateEffectView(0, 0, 100, 100, false) },
    { "tooltip", DGS:dgsCreateToolTip() },
    { "3dimage", DGS:dgsCreate3DImage(0, 0, 4, nil) },
}
for _, item in ipairs(excluded) do note("not bound " .. item[1], DGS:dgsGetTranslationName(item[2])) end

DGS:dgsSetAttachTranslation("B")
noteNames("A after switch", batchA)
local panelB = DGS:dgsCreateTabPanel(0, 0, 300, 200, false)
local batchB = makeBatch(panelB)
noteNames("B", batchB)

setTexts(batchA)
setTexts(batchB)
noteTexts("A batch", batchA)
noteTexts("B batch", batchB)

DGS:dgsSetTranslationTable("A", { hello = "A2-Hello", world = "A2-World" })
noteTexts("A updated, A batch", batchA)
noteTexts("A updated, B batch", batchB)
DGS:dgsSetTranslationTable("B", { hello = "B2-Hello", world = "B2-World" })
noteTexts("B updated, A batch", batchA)
noteTexts("B updated, B batch", batchB)
note("errors", Sim.errors or 0)

--[[
================================================================================
DGS4 phase one tests - basic element creation and management
================================================================================

This test file verifies the following:
  1. Element creation and destruction
  2. Parent-child management
  3. Position and size settings
  4. Dirty flags and updates
  5. Basic rendering
  6. Mouse hover detection and events
]]

-- Register commands with MTA's native addCommandHandler

-- Global test variables
local testElements = {}
local testButton = nil
local testWindow = nil

-- ==================== Command handlers ====================

-- Create the test elements
function dgsTestCreateElements()
    outputChatBox("[DGS4 Test] Creating test elements...")
    
    -- Create a window (top-level element)
    testWindow = dgsWindow()
    testWindow:setPosition(100, 100)
    testWindow:setSize(400, 300)
    testWindow:setParent(nil)  -- Add as a root element
    
    outputChatBox(string.format("[DGS4 Test] Created window #%d at (100,100) size (400,300)",
        testWindow.dt.uid))
    
    -- Create a button (child of the window)
    testButton = dgsButton(testWindow)
    testButton:setPosition(50, 50)
    testButton:setSize(300, 40)
    
    outputChatBox(string.format("[DGS4 Test] Created button #%d at (50,50) size (300,40)",
        testButton.dt.uid))
    
    -- Add event handlers
    -- Event names must have the onDgs prefix: these are exactly the names registered in DGSEvents (utils/events.lua),
    -- Writing an old name like "onMouseEnter" makes addEventHandler silently return false — the handler is never attached.
    testButton:addEventListener("onDgsMouseEnter", function()
        outputChatBox("[Button] Mouse entered")
        testButton:setColor(120, 170, 220, 255)
    end)

    testButton:addEventListener("onDgsMouseLeave", function()
        outputChatBox("[Button] Mouse left")
        testButton:setColor(100, 150, 200, 255)
    end)

    testButton:addEventListener("onDgsMouseClick", function()
        outputChatBox("[Button] Clicked!")
        testButton:setColor(80, 130, 180, 255)
    end)
    
    -- Save to the global list
    table.insert(testElements, testWindow)
    table.insert(testElements, testButton)
end

-- Create the image test element.
--
-- Specifically exercises the dgsDrawImage path: it calls dgsGetPluginType on the image, and that function
-- once did not exist at all (old code relied on undefined dgsElementData/dgsCustomTexture).
-- Drawing only labels goes through dgsDrawText and would never expose this bug — hence this command.
function dgsTestCreateImages()
    outputChatBox("[DGS4 Test] Creating image elements...")

    -- ① Normal texture: goes through dgsGetPluginType → no asPlugin → falls back to native dxDrawImage
    local tex = dxCreateTexture(64, 64, "argb")
    if not tex then
        outputChatBox("[DGS4 Test] dxCreateTexture failed")
        return
    end
    local px = dxGetTexturePixels(tex)
    if px then
        dxSetPixelColor(px, 0, 0, 255, 90, 90, 255)
        dxSetTexturePixels(tex, px)
    end

    local imgA = dgsImage(nil, 560, 100, 200, 200, tex)
    outputChatBox(string.format("[DGS4 Test] Created texture image #%d (type=%s plugin=%s)",
        imgA.dt.uid, dgsTypeOf(imgA), tostring(dgsGetPluginType(imgA))))

    -- ② Custom renderer as image source: goes through dgsGetPluginType → asPlugin → gDGSCustomTexture
    local cr = dgsCustomRenderer(560, 320, 200, 200, nil)
    cr:setRenderFunction(function(x, y, w, h)
        dxDrawRectangle(x, y, w, h, tocolor(80, 200, 120, 255))
    end)

    local imgB = dgsImage(nil, 560, 320, 200, 200, cr)
    outputChatBox(string.format("[DGS4 Test] Created customRenderer image #%d (describe: %s)",
        imgB.dt.uid, dgsDescribeDrawable(cr)))

    table.insert(testElements, imgA)
    table.insert(testElements, imgB)
    table.insert(testElements, cr)
end

-- Destroy the test elements
function dgsTestDestroyElements()
    outputChatBox("[DGS4 Test] Destroying test elements...")
    
    for _, element in ipairs(testElements) do
        if element:isValid() then
            element:destroy()
            outputChatBox(string.format("[DGS4 Test] Destroyed element #%d", element.dt.uid))
        end
    end
    
    testElements = {}
    testButton = nil
    testWindow = nil
end

-- Show the element tree
function dgsTestShowTree()
    outputChatBox("[DGS4 Test] Element tree:")
    dgsPrintElementTree(nil, 5)
end

-- Print the dirty list
function dgsTestShowDirty()
    local count = 0
    -- Walk the test element list and check which are marked dirty
    -- (The old code used dgsElementData / dgsElementType, old-architecture globals; new-architecture data is in element.dt)
    for _, element in ipairs(testElements) do
        if element and element:isValid() then
            if element.dt.isDirty then
                count = count + 1
                outputChatBox(string.format("Dirty: Element #%d (%s)",
                    element.dt.uid, element.dt.type or "unknown"))
            end
        end
    end
    outputChatBox(string.format("Total dirty elements: %d", count))
end

-- ==================== Command registration ====================

addCommandHandler("dgstest", function()
    dgsTestCreateElements()
end)

addCommandHandler("dgstestdestroy", function()
    dgsTestDestroyElements()
end)

addCommandHandler("dgstestimg", function()
    dgsTestCreateImages()
end)

addCommandHandler("dgsdebugtree", function()
    dgsTestShowTree()
end)

addCommandHandler("dgsdebugdirty", function()
    dgsTestShowDirty()
end)

-- Drive main.lua's input pipeline directly (no real mouse simulation; it calls the same handlers).
-- Use: verify the whole chain hover→hit test→down/up→click→double-click→focus in an automated environment without mouse interaction.
-- Usage: /dgsdebugsim           — click the center of the test button
--       /dgsdebugsim <x> <y>   — click the given screen coordinates
--
-- With no arguments, derive the center from the button's cache, so the coordinates always follow the element and never break when the layout changes.
--
-- Note the signature: a client command handler receives (commandName, arg1, ...) — there is no player placeholder,
-- unlike the server's (player, commandName, ...). Writing it like a server handler shifts all arguments by one.
addCommandHandler("dgsdebugsim", function(_, sx, sy)
    local x, y = tonumber(sx), tonumber(sy)
    if not x or not y then
        if testButton and testButton:isValid() then
            local c = testButton.dt.cache
            if c and c.position and c.size then
                x = c.position.x + c.size.w / 2
                y = c.position.y + c.size.h / 2
            end
        end
        x, y = x or 200, y or 200
    end

    outputChatBox(string.format("[DGS4 Sim] click at (%d,%d)", x, y))
    onClientClickHandler("left", "down", x, y)
    onClientClickHandler("left", "up", x, y)
    onClientMouseWheelHandler("up")
    onClientKeyHandler("a", true)
    onClientKeyHandler("a", false)
    onClientCharHandler("a")
    outputChatBox(string.format("[DGS4 Sim] done. hovered=%s focused=%s",
        gElementState.hovered and ("#" .. tostring(gElementState.hovered.dt.uid)) or "nil",
        gElementState.focused and ("#" .. tostring(gElementState.focused.dt.uid)) or "nil"))
end)

-- ==================== Type and property system ====================

-- /dgsprop           — prints the type registry + integrity check
-- /dgsprop test      — runs the get/set pipeline on a real button and reconciles each result
--
-- This command exists to make failures visible: typical property system failures are
-- "wrote it but cannot read it back" or "validation did not take effect"; neither reports itself.
-- So here every value set is immediately read back and compared, and differences are printed as text.
addCommandHandler("dgsprop", function(_, sub)
    if sub == "test" then
        dgsTestPropertyPipeline()
        return
    end

    dgsPrintTypeRegistry()

    local ok, problems = dgsValidateTypeRegistry()
    if ok then
        outputChatBox("[DGS4] 类型注册表完整性校验: 通过")
    else
        outputChatBox("[DGS4] 类型注册表完整性校验: "..#problems.." 个问题")
        for i = 1, math.min(#problems, 15) do
            outputChatBox("  ! "..problems[i])
        end
    end

    if #gDGSPropertyViolations > 0 then
        outputChatBox("[DGS4] 被拒绝的属性写入: "..#gDGSPropertyViolations.." 条"
            .."（最近一条: "..tostring(gDGSPropertyViolations[#gDGSPropertyViolations].property).."）")
    end
end)

function dgsTestPropertyPipeline()
    if not (testButton and testButton:isValid()) then
        outputChatBox("[DGS4] 先执行 /dgstest 创建测试元素")
        return
    end

    local el = testButton
    outputChatBox("[DGS4] 属性管线测试 @ "..tostring(el.dt.type))

    local function check(label, got, want)
        local pass = (got == want)
        outputChatBox(string.format("  %s %-16s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)))
        return pass
    end

    local pass = true

    -- ① Write a normal property declared in the schema and read it back
    dgsSetProperty(el, "enabled", false)
    pass = check("set/get enabled", dgsGetProperty(el, "enabled"), false) and pass

    -- ② Read-only properties must be rejected
    pass = check("readonly uid", dgsSetProperty(el, "uid", 999), false) and pass

    -- ③ Type validation must take effect (enabled is boolean; a string must be rejected)
    pass = check("type check", dgsSetProperty(el, "enabled", "yes"), false) and pass

    -- ④ Enum validation (blendMode allows only four values)
    pass = check("enum check", dgsSetProperty(el, "blendMode", "nonsense"), false) and pass

    -- ⑤ onSet routing: position should really go through setPosition
    dgsSetProperty(el, "position", 55, 66)
    local px, py = dgsGetProperty(el, "position")
    pass = check("onSet position.x", px, 55) and pass
    pass = check("onSet position.y", py, 66) and pass

    -- ⑥ Multi-argument properties without onSet must be rejected (rotationCenter has one; here we test a single-argument property other than font)
    pass = check("no onSet, multi-arg",
        dgsSetProperty(el, "enabled", true, true), false) and pass

    -- ⑦ Undeclared properties on a type with a declared schema must be rejected
    pass = check("unknown prop", dgsSetProperty(el, "notARealProp", 1), false) and pass

    -- ⑧ Inheritance: a button should be able to read element2d properties
    pass = check("inherited isTypeOf", el:isTypeOf("dgs-element2d"), true) and pass
    pass = check("inherited isTypeOf(root)", el:isTypeOf("dgs-element"), true) and pass
    pass = check("not a window", el:isTypeOf("dgs-window"), false) and pass

    -- ⑨ Alias / unknown property queries must not crash
    pass = check("hasProperty yes", dgsHasProperty(el, "color"), true) and pass
    pass = check("hasProperty no", dgsHasProperty(el, "definitelyNotAProp"), false) and pass

    -- ⑩ nil = clear, letting the default value take effect again
    dgsSetProperty(el, "enabled", nil)
    pass = check("clear->default", dgsGetProperty(el, "enabled"), true) and pass

    outputChatBox("[DGS4] 属性管线测试: "..(pass and "全部通过" or "有失败项"))
end

-- ==================== Multi-language system ====================

-- /dgstrans — full closed-loop test of the multi-language system.
-- Covers: translation table management / pure function translation (%rep%, $variable, conditional translation) /
--       element binding + setText translation entry / hot reload / font translation / dynamic property watching / unbinding.
function dgsTestTranslation()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-30s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Set two translation tables
    dgsSetTranslationTable("zh", {
        greeting = "你好",
        welcome = "欢迎 %rep%",
        hp = "生命值 $health",
        cond = { "health == 100", "满血", "health <= 0", "死亡", "生命 $health" },
        mainfont = "default-bold",
    })
    dgsSetTranslationTable("en", {
        greeting = "Hello",
        welcome = "Welcome %rep%",
        hp = "HP $health",
        cond = { "health == 100", "Full", "health <= 0", "Dead", "HP $health" },
        mainfont = "default",
    })
    pass = check("dgsTranslationTableExists", dgsTranslationTableExists("zh"), true) and pass
    pass = check("getTranslationValue", dgsGetTranslationValue("zh", "greeting"), "你好") and pass

    -- ② Pure function translation (does not depend on elements)
    pass = check("translateText zh", dgsTranslateText({"greeting"}, "zh"), "你好") and pass
    pass = check("translateText en", dgsTranslateText({"greeting"}, "en"), "Hello") and pass
    pass = check("translateText %rep%", dgsTranslateText({"welcome", "小明"}, "zh"), "欢迎 小明") and pass
    pass = check("translateText $var", dgsTranslateText({"hp", health = 80}, "zh"), "生命值 80") and pass
    pass = check("translateText cond", dgsTranslateText({"cond", health = 100}, "zh"), "满血") and pass

    -- ③ Element binding + setText translation entry
    local btn = dgsButton(nil, 400, 340, 220, 40)
    dgsAttachToTranslation(btn, "zh")
    dgsSetProperty(btn, "text", {"greeting"})
    pass = check("button text zh", btn:getText(), "你好") and pass
    pass = check("getTranslationName", dgsGetTranslationName(btn), "zh") and pass

    -- ④ Switch translation table → hot reload retranslates automatically
    dgsSetTranslationTable("zh", {
        greeting = "你好啊",
        welcome = "欢迎 %rep%",
        hp = "生命值 $health",
        cond = { "health == 100", "满血", "health <= 0", "死亡", "生命 $health" },
        mainfont = "default-bold",
    })
    pass = check("hot update", btn:getText(), "你好啊") and pass

    -- ⑤ Conditional translation (variables injected through string keys in textTable)
    dgsSetProperty(btn, "text", {"cond", health = 100})
    pass = check("cond full", btn:getText(), "满血") and pass
    dgsSetProperty(btn, "text", {"cond", health = 50})
    pass = check("cond mid", btn:getText(), "生命 50") and pass

    -- ⑥ Font translation
    dgsSetProperty(btn, "font", {"mainfont"})
    pass = check("font translate", btn.dt.font, "default-bold") and pass

    -- ⑦ Dynamic property watching: $health replaced with the element's current property value
    btn.dt.health = 80
    dgsTranslationAddPropertyListener(btn, "health")
    dgsSetProperty(btn, "text", {"hp"})
    pass = check("dynamic listener", btn:getText(), "生命值 80") and pass

    -- ⑧ Unbind
    dgsDetachFromTranslation(btn)
    pass = check("detach name nil", dgsGetTranslationName(btn), nil) and pass

    btn:destroy()
    outputDebugString("[DGS4] 多语言测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgstrans", dgsTestTranslation)

-- /dgsres — check whether shader / html resources referenced by plugins were completed in the migration
function dgsTestResources()
    local files = {
        "compat/plugin/shaders/blurBox.fx",
        "compat/plugin/shaders/gradient.fx",
        "html/media.html",
        "pasteHandler/pasteHandler.html",
    }
    for _, f in ipairs(files) do
        outputDebugString(string.format("  %s %s",
            fileExists(f) and "OK  " or "MISS", f), 3)
    end
    outputDebugString("[DGS4] 资源检查完成", 3)
end

addCommandHandler("dgsres", dgsTestResources)

-- /dgsplugin — old plugin runtime closed-loop test.
-- Covers: dgsIsPluginType detection / creation auto-registers in dgsPluginTable /
--       onDgsPluginCreate broadcast / destruction removes automatically.
function dgsTestPluginRuntime()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-30s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Type detection: built-in plugins true, core types false
    pass = check("dgsCircle is plugin", dgsIsPluginType("dgs-circle"), true) and pass
    pass = check("dgsButton not plugin", dgsIsPluginType("dgs-button"), false) and pass

    -- ② Create a plugin → auto-registers in dgsPluginTable
    local circle = dgsCircle(nil, 300, 300, 100, 100, tocolor(200, 60, 60, 255), 0.5)
    local ptype = dgsGetPluginType(circle)
    pass = check("dgsGetPluginType", ptype, "dgs-circle") and pass

    local list = dgsPluginTable[ptype]
    pass = check("registered in table",
        list and (table.find(list, circle) ~= nil) or false, true) and pass

    -- ③ onDgsPluginCreate broadcast.
    -- MTA's handler receives the extra argument (sourceResource) first; the event source is recovered via
    -- the global source — this is exactly how the old manager.lua consumed it (function(theResource) + source).
    local eventFired = false
    addEventHandler("onDgsPluginCreate", root, function(theResource)
        local inst = dgsResolveInstanceStrict(source)
        if inst and inst.dt.type == "dgs-circle" then eventFired = true end
    end)
    local circle2 = dgsCircle(nil, 320, 320, 60, 60)
    pass = check("onDgsPluginCreate fired", eventFired, true) and pass

    -- ④ Destroy → automatically removed from the registry
    circle:destroy()
    pass = check("unregistered on destroy",
        dgsPluginTable[ptype] and (table.find(dgsPluginTable[ptype], circle) ~= nil) or false, false) and pass

    circle2:destroy()
    outputDebugString("[DGS4] 插件运行时测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsplugin", dgsTestPluginRuntime)

-- /dgsdynshader — dynamicShader port verification.
-- Only reconciles the HLSL source string emitted by generate() (the most observable, not depending on whether dxCreateShader
-- compilation succeeds), and verifies findNest-style getTechniqueID / removeTechnique semantics.
function dgsTestDynamicShader()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Type detection
    pass = check("dgsIsPluginType", dgsIsPluginType("dgs-dynamicshader"), true) and pass

    -- ② Create + auto-register in dgsPluginTable
    local ds = dgsDynamicShader()
    pass = check("dgsGetPluginType", dgsGetPluginType(ds), "dgs-dynamicshader") and pass
    pass = check("registered in table",
        table.find(dgsPluginTable["dgs-dynamicshader"] or {}, ds) ~= nil, true) and pass

    -- ③ Modification APIs should be reflected in generate output
    ds:setMacro("MASK_COUNT", "2")
    pass = check("addTechnique returns 1", ds:addTechnique("texMaskTech"), 1) and pass
    pass = check("addPassToTechnique returns 1", ds:addPassToTechnique(1), 1) and pass
    pass = check("setPassValue", ds:setPassValue(1, 1, "PixelShader", "compile ps_2_0 Main()"), true) and pass
    pass = check("setFunction", ds:setFunction("PSInput", "texMask", "PSInput PS",
        "PS.Diffuse.r = PS.TexCoord.x; return PS;"), true) and pass
    pass = check("addFunctionToMain", ds:addFunctionToMain("texMask"), true) and pass

    local src = ds:generate()
    pass = check("gen #define", src:find("#define MASK_COUNT 2", 1, true) ~= nil, true) and pass
    pass = check("gen technique", src:find("technique texMaskTech", 1, true) ~= nil, true) and pass
    pass = check("gen pass p0", src:find("pass p0", 1, true) ~= nil, true) and pass
    pass = check("gen PixelShader", src:find("PixelShader = compile ps_2_0 Main()", 1, true) ~= nil, true) and pass
    pass = check("gen function", src:find("PSInput texMask(PSInput PS)", 1, true) ~= nil, true) and pass
    pass = check("gen main call", src:find("PS = texMask(PS)", 1, true) ~= nil, true) and pass

    -- ④ getTechniqueID uses findNest (looks up by v.name)
    pass = check("getTechniqueID", ds:getTechniqueID("texMaskTech"), 1) and pass

    -- ⑤ removeTechnique returns true on success and actually removes
    pass = check("removeTechnique", ds:removeTechnique("texMaskTech"), true) and pass
    pass = check("getTechniqueID after rm", ds:getTechniqueID("texMaskTech"), nil) and pass

    ds:destroy()
    outputDebugString("[DGS4] dynamicShader 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsdynshader", dgsTestDynamicShader)

-- /dgssvg — SVG port verification.
-- svg is an MTA native element (not a DGS class); verify type fallback + drawer registration +
-- node creation/property setting + util round-trip. Avoid pairs order dependence; use find to decide.
function dgsTestSVG()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Create + type fallback + drawer registration
    local svg = dgsCreateSVG(100, 100)
    pass = check("dgsTypeOf svg", dgsTypeOf(svg), "svg") and pass
    pass = check("dgsGetPluginType svg", dgsGetPluginType(svg), "svg") and pass
    pass = check("drawer registered", dgsGetCustomTextureDrawer("svg") ~= nil, true) and pass

    -- ② document node
    local doc = dgsSVGGetDocument(svg)
    pass = check("document node name", xmlNodeGetName(doc), "svg") and pass

    -- ③ Create rect + set/read properties (svgSetColor round-trip)
    local rect = dgsSVGCreateNode(doc, "rect", 0, 0, 50, 50)
    pass = check("create rect", xmlNodeGetName(rect), "rect") and pass
    pass = check("set fill attr", dgsSVGNodeSetAttribute(rect, "fill", 0xFF0000), true) and pass
    pass = check("get fill attr num", dgsSVGNodeGetAttribute(rect, "fill", "number"), 0xFF0000) and pass

    -- ④ util round-trip
    pass = check("svgSetColor num", svgSetColor(0xFF0000), "#ff0000") and pass
    pass = check("svgGetColor num", svgGetColor("#00ff00", "number"), 0x00ff00) and pass
    pass = check("svgSetPoints", svgSetPoints(0, 0, 10, 20), "0,0 10,20") and pass
    pass = check("svgGetPoints #", #svgGetPoints("0,0 10,20", "table"), 4) and pass

    local styleStr = svgToStyle({fill = "#f00", stroke = "#00f"})
    pass = check("svgToStyle fill", styleStr:find("fill:#f00", 1, true) ~= nil, true) and pass
    pass = check("svgToStyle stroke", styleStr:find("stroke:#00f", 1, true) ~= nil, true) and pass
    pass = check("svgFromStyle fill", svgFromStyle("fill:#f00;stroke:#00f;").fill, "#f00") and pass

    destroyElement(svg)
    outputDebugString("[DGS4] SVG 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgssvg", dgsTestSVG)

-- /dgseffect3d — effect3D port verification (degraded version: shader creation + state layer + apply/remove semantics).
-- The render effect depends on the scrollpane filter underpinnings (not built yet); only observable API behavior is reconciled here.
function dgsTestEffect3D()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Create shader (effect3d is a native shader element, not a DGS class)
    local e3d = dgsCreateEffect3D()
    pass = check("create returns shader", isElement(e3d), true) and pass
    pass = check("dgsTypeOf shader", dgsTypeOf(e3d), "shader") and pass

    -- ② rotFactor defaults to 2, round-trip 5
    pass = check("default rotFactor", dgsEffect3DGetRotationFactor(e3d), 2) and pass
    pass = check("set rotFactor", dgsEffect3DSetRotationFactor(e3d, 5), true) and pass
    pass = check("get rotFactor", dgsEffect3DGetRotationFactor(e3d), 5) and pass

    -- ③ alwaysEnable defaults to false, round-trip true
    pass = check("default alwaysEnable", dgsEffect3DGetAlwaysEnabled(e3d), false) and pass
    pass = check("set alwaysEnable", dgsEffect3DSetAlwaysEnabled(e3d, true), true) and pass
    pass = check("get alwaysEnable", dgsEffect3DGetAlwaysEnabled(e3d), true) and pass

    -- ④ apply to scrollpane: filter data in place, filter[1] is the shader
    local sp = dgsScrollPane(nil, 0, 0, 200, 200)
    pass = check("apply", dgsEffect3DApplyToScrollPane(e3d, sp), true) and pass
    local f = sp.dt.filter
    pass = check("filter set", f ~= nil and f[1] == e3d, true) and pass
    pass = check("renderEventCall", sp.dt.renderEventCall, true) and pass

    -- ⑤ remove takes the shader path
    pass = check("remove via shader", dgsEffect3DRemoveFromScrollPane(e3d), true) and pass
    pass = check("filter cleared", sp.dt.filter, nil) and pass

    -- ⑥ Re-apply then remove through the scrollpane path
    dgsEffect3DApplyToScrollPane(e3d, sp)
    pass = check("remove via pane", dgsEffect3DRemoveFromScrollPane(sp), true) and pass
    pass = check("filter cleared again", sp.dt.filter, nil) and pass

    destroyElement(e3d)
    sp:destroy()
    outputDebugString("[DGS4] effect3D 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgseffect3d", dgsTestEffect3D)

-- /dgsremoteimage — remoteImage port verification (functional shader plugin).
-- fetchRemote download is asynchronous and network-dependent; here only deterministic API behavior is reconciled (state flow +
-- abort/destroy semantics), without waiting for the download callback result.
function dgsTestRemoteImage()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Create shader (no website passed, no automatic request)
    local ri = dgsCreateRemoteImage()
    pass = check("create returns shader", isElement(ri), true) and pass
    pass = check("dgsTypeOf shader", dgsTypeOf(ri), "shader") and pass

    -- ② Default state
    pass = check("default loadState", dgsGetRemoteImageLoadState(ri), 0) and pass
    pass = check("getTexture placeholder", isElement(dgsRemoteImageGetTexture(ri)), true) and pass

    -- ③ request → loading
    dgsRemoteImageRequest(ri, "http://example.com/remote.png")
    pass = check("loadState after request", dgsGetRemoteImageLoadState(ri), 1) and pass

    -- ④ Request again while loading (without forceReload) returns false
    pass = check("request while loading", dgsRemoteImageRequest(ri, "http://example.com/2.png"), false) and pass

    -- ⑤ forceReload requests again
    dgsRemoteImageRequest(ri, "http://example.com/3.png", true)
    pass = check("loadState after forceReload", dgsGetRemoteImageLoadState(ri), 1) and pass

    -- ⑥ abort does not error (returns true or nil, depending on whether fetchRemote has called the handler)
    local ok = pcall(dgsRemoteImageAbort, ri)
    pass = check("abort no error", ok, true) and pass

    -- ⑦ destroy triggers onClientElementDestroy cleanup (placeholder texture is not destroyed, no error)
    local ok2 = pcall(destroyElement, ri)
    pass = check("destroy no error", ok2, true) and pass

    outputDebugString("[DGS4] remoteImage 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsremoteimage", dgsTestRemoteImage)

-- /dgsqrcode — QRCode port verification (functional texture plugin, generated locally).
-- dgsQrEncode generates locally in pure Lua and returns synchronously with no network dependency. Verify here:
--   ① generator QR structure invariants (finder/timing patterns, unaffected by version or mask)
--   ② dgsRequestQRCode texture API + local synchronous loaded=true
function dgsTestQRCode()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① dgsQrEncode structure invariants
    local qr = dgsQrEncode("hello world")
    pass = check("encode returns table", type(qr) == "table", true) and pass
    if qr then
        pass = check("size >= 21", qr.size >= 21, true) and pass
        pass = check("size-17 是 4 的倍数", (qr.size - 17) % 4 == 0, true) and pass
        -- Top-left finder pattern (7×7 concentric squares, masks do not apply here)
        pass = check("finder (0,0) dark", dgsQrGetModule(qr, 0, 0), true) and pass
        pass = check("finder (1,1) light", dgsQrGetModule(qr, 1, 1), false) and pass
        pass = check("finder (2,2) dark", dgsQrGetModule(qr, 2, 2), true) and pass
        pass = check("finder (3,3) dark", dgsQrGetModule(qr, 3, 3), true) and pass
        pass = check("finder (4,4) dark", dgsQrGetModule(qr, 4, 4), true) and pass
        pass = check("finder (6,6) dark", dgsQrGetModule(qr, 6, 6), true) and pass
        -- Horizontal timing pattern: y=6, dark from x=8 (x=7 is the light outer edge of the finder)
        pass = check("timing (8,6) dark", dgsQrGetModule(qr, 8, 6), true) and pass
    end

    -- ② dgsRequestQRCode API (locally generated synchronously, loaded is always true)
    local tex = dgsRequestQRCode("https://wiki.multitheftauto.com")
    pass = check("create returns texture", isElement(tex), true) and pass
    pass = check("dgsTypeOf texture", dgsTypeOf(tex), "texture") and pass
    pass = check("loaded = true（本地同步）", dgsGetQRCodeLoaded(tex), true) and pass

    -- ③ Destruction does not error
    local ok = pcall(destroyElement, tex)
    pass = check("destroy no error", ok, true) and pass

    outputDebugString("[DGS4] QRCode 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsqrcode", dgsTestQRCode)

-- /dgscursor — customCursor port verification (degraded version: global CursorData state + set/get API).
-- Rendering + hover switching depend on styleManager/MouseData (missing); only the state layer is reconciled here.
function dgsTestCustomCursor()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Default state
    pass = check("default size", dgsGetCustomCursorSize(), 18) and pass
    pass = check("default enabled", dgsGetCustomCursorEnabled(), false) and pass
    pass = check("default color", dgsGetCustomCursorColor(), tocolor(255, 255, 255, 255)) and pass
    pass = check("default type", dgsGetCustomCursorType(), "arrow") and pass

    -- ② size round-trip
    pass = check("set size", dgsSetCustomCursorSize(24), true) and pass
    pass = check("get size", dgsGetCustomCursorSize(), 24) and pass

    -- ③ enabled round-trip
    pass = check("set enabled", dgsSetCustomCursorEnabled(true), true) and pass
    pass = check("get enabled", dgsGetCustomCursorEnabled(), true) and pass
    dgsSetCustomCursorEnabled(false)
    pass = check("get enabled off", dgsGetCustomCursorEnabled(), false) and pass

    -- ④ color round-trip
    pass = check("set color", dgsSetCustomCursorColor(tocolor(255, 0, 0, 255)), true) and pass
    pass = check("get color", dgsGetCustomCursorColor(), tocolor(255, 0, 0, 255)) and pass

    -- ⑤ image round-trip
    pass = check("get image none", dgsGetCustomCursorImage("arrow"), false) and pass
    local tex = dxCreateTexture(8, 8)
    pass = check("set image", dgsSetCustomCursorImage("arrow", tex), true) and pass
    pass = check("get image set", dgsGetCustomCursorImage("arrow") ~= false, true) and pass
    pass = check("clear image", dgsSetCustomCursorImage("arrow", nil), true) and pass
    pass = check("get image cleared", dgsGetCustomCursorImage("arrow"), false) and pass
    destroyElement(tex)

    -- ⑥ Fallback path + type validation
    pass = check("load style cursors", dgsSetCustomCursorImage(), true) and pass
    pass = check("arrow cursor loaded", dgsGetCustomCursorImage("arrow") ~= false, true) and pass
    local ok = pcall(dgsSetCustomCursorImage, "invalid_type", tex)
    pass = check("invalid type errors", ok, false) and pass

    -- Restore defaults
    dgsSetCustomCursorSize(18)
    dgsSetCustomCursorColor(tocolor(255, 255, 255, 255))

    outputDebugString("[DGS4] customCursor 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgscursor", dgsTestCustomCursor)

-- /dgslabelblur — LabelBlurEffect compatibility plugin verification.
-- The compatibility layer returns DGS3-style MTA elements (dgs-dxblurbox / dgs-dxcustomrenderer),
-- not DGS4 instance tables, so this uses public entry points and no longer asserts .dt/.parent/.dt.sourceTexture:
--   · returned blurbox: checked with isElement and dgsGetPluginType
--   · blurBox / blurEffect written to the label by the plugin: read with compat's dgsGetProperty
--     (dgsSetData stores them in the label's props, not in label-declared properties)
--   · blur source: dgsCustomRendererGetRenderTarget + dgsBlurBoxGetTexture
--   · render injection: label:getCustomPreRender()
-- Verify: ① creation succeeds, preRender installed on the label
--      ② running preRender manually does not error; texture/resolution match customRenderer (including rebinding after scaling)
--      ③ invalid label arguments error
--      ④ after the label is destroyed, blurbox and customRenderer are destroyed automatically
function dgsTestLabelBlurEffect()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Create label + blur effect
    local label = dgsLabel(nil, 100, 100, 300, 60, "模糊文本效果", tocolor(255, 255, 255, 255))
    pass = check("label created", dgsTypeOf(label), "dgs-label") and pass

    local blurbox = dgsCreateBlurTextEffect(label, 0, 0, 5, 1.0, 1.5)
    pass = check("returns blurbox element", isElement(blurbox), true) and pass
    pass = check("blurbox plugin type", dgsGetPluginType(blurbox), "dgs-dxblurbox") and pass
    pass = check("label.blurBox set", dgsGetProperty(label, "blurBox") == blurbox, true) and pass

    local effect = dgsGetProperty(label, "blurEffect")
    pass = check("effect is customRenderer",
        isElement(effect) and dgsGetPluginType(effect) == "dgs-dxcustomrenderer", true) and pass
    pass = check("effect bound to label",
        dgsGetData(effect, "parentLabel") == label, true) and pass

    local preRender = label:getCustomPreRender()
    pass = check("preRender installed", type(preRender) == "function", true) and pass

    -- ② Manually trigger preRender once (simulate a render frame); verify the blur source is bound to the customRenderer's RT
    label:update()
    local x, y = label:getAbsPosition()
    local w, h = label:getAbsSize()
    if w <= 0 or h <= 0 then w, h = dgsGetSize(label) end
    local ok, err = pcall(preRender, x, y, w, h, label)
    if not ok then outputDebugString("[DGS4] labelblur preRender 出错: " .. tostring(err), 3) end
    pass = check("preRender runs", ok, true) and pass

    local rt = dgsCustomRendererGetRenderTarget(effect)
    pass = check("effect RT is element", isElement(rt), true) and pass
    pass = check("blurbox samples effect RT", dgsBlurBoxGetTexture(blurbox) == rt, true) and pass
    local rtW, rtH = dgsCustomRendererGetRenderTargetSize(effect)
    local bbW, bbH = dgsBlurBoxGetResolution(blurbox)
    pass = check("blurbox/RT sizes match", bbW == rtW and bbH == rtH, true) and pass

    -- After a size change, preRender should rebuild the RT and rebind the new texture to blurbox
    dgsSetSize(label, 240, 80, false)
    local nw, nh = dgsGetSize(label)
    local okResize = pcall(preRender, x, y, nw, nh, label)
    pass = check("preRender runs after resize", okResize, true) and pass
    local newRt = dgsCustomRendererGetRenderTarget(effect)
    pass = check("RT recreated on resize", newRt ~= rt and isElement(newRt), true) and pass
    pass = check("blurbox resamples new RT", dgsBlurBoxGetTexture(blurbox) == newRt, true) and pass
    local nbbW, nbbH = dgsBlurBoxGetResolution(blurbox)
    pass = check("blurbox size follows label", nbbW == nw and nbbH == nh, true) and pass

    -- ③ Argument type validation
    local okBad = pcall(dgsCreateBlurTextEffect, "not-a-label", 0, 0, 5, 1.0, 1.0)
    pass = check("invalid label errors", okBad, false) and pass
    local okNil = pcall(dgsCreateBlurTextEffect, nil, 0, 0, 5, 1.0, 1.0)
    pass = check("nil label errors", okNil, false) and pass

    -- ④ Destroy label → blurbox / customRenderer destroyed automatically
    label:destroy()
    pass = check("label destroyed", label:isValid(), false) and pass
    pass = check("blurbox auto-destroyed", isElement(blurbox), false) and pass
    pass = check("customRenderer auto-destroyed", isElement(effect), false) and pass

    outputDebugString("[DGS4] LabelBlurEffect 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgslabelblur", dgsTestLabelBlurEffect)

function dgsTestObjPrevSupport()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Exported functions exist (6 public APIs)
    pass = check("dgsLocateObjectPreviewResource", type(dgsLocateObjectPreviewResource), "function") and pass
    pass = check("dgsCreateObjectPreviewHandle", type(dgsCreateObjectPreviewHandle), "function") and pass
    pass = check("dgsObjectPreviewGetHandleByID", type(dgsObjectPreviewGetHandleByID), "function") and pass
    pass = check("dgsAttachObjectPreviewToImage", type(dgsAttachObjectPreviewToImage), "function") and pass
    pass = check("dgsRemoveObjectPreviewFromImage", type(dgsRemoveObjectPreviewFromImage), "function") and pass
    pass = check("dgsConfigureObjectPreview", type(dgsConfigureObjectPreview), "function") and pass

    -- ② Type is registered as a plugin type
    pass = check("dgsIsPluginType handle", dgsIsPluginType("dgs-dxobjectpreviewhandle"), true) and pass

    -- ③ Returns false for a nonexistent ID
    pass = check("getHandleByID missing", dgsObjectPreviewGetHandleByID("nope"), false) and pass

    -- ④ configure returns an injection code string containing renID
    local cfg = dgsConfigureObjectPreview()
    pass = check("configure returns string", type(cfg), "string") and pass
    pass = check("configure contains renID", cfg:find("renID") ~= nil, true) and pass

    -- ⑤ locate on a nonexistent resource should error
    local okBad = pcall(dgsLocateObjectPreviewResource, "definitely_not_a_resource")
    pass = check("locate missing errors", okBad, false) and pass

    outputDebugString("[DGS4] ObjPrevSupport 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsobjprev", dgsTestObjPrevSupport)

function dgsTestCmd()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Exported functions exist (10 public APIs)
    pass = check("dgsCreateCmd", type(dgsCreateCmd), "function") and pass
    pass = check("dgsCmdAddCommandHandler", type(dgsCmdAddCommandHandler), "function") and pass
    pass = check("dgsCmdRemoveCommandHandler", type(dgsCmdRemoveCommandHandler), "function") and pass
    pass = check("dgsCmdApplyDefaultCommands", type(dgsCmdApplyDefaultCommands), "function") and pass
    pass = check("dgsCmdClearText", type(dgsCmdClearText), "function") and pass
    pass = check("dgsCmdIsInWhiteList", type(dgsCmdIsInWhiteList), "function") and pass
    pass = check("dgsCmdGetEdit", type(dgsCmdGetEdit), "function") and pass
    pass = check("outputCmdMessage", type(outputCmdMessage), "function") and pass
    pass = check("receiveCmdEditInput", type(receiveCmdEditInput), "function") and pass
    pass = check("executeCmdCommand", type(executeCmdCommand), "function") and pass

    -- ② Type is registered as a plugin type
    pass = check("dgsIsPluginType type", dgsIsPluginType("dgs-cmd"), true) and pass

    -- ③ Create cmd (memo instance, asPlugin marker)
    local cmdElement = dgsCreateCmd(0, 0, 400, 300, false, nil)
    pass = check("create returns element", isElement(cmdElement), true) and pass
    local cmd = dgsResolveInstanceStrict(cmdElement)
    pass = check("create returns instance", dgsGetPluginType(cmd), "dgs-cmd") and pass
    pass = check("dgsTypeOf instance memo", dgsTypeOf(cmd), "dgs-memo") and pass

    -- ④ edit is attached at the bottom of the memo
    local edit = dgsCmdGetEdit(cmd)
    pass = check("dgsCmdGetEdit returns element", isElement(edit), true) and pass
    pass = check("dgsCmdGetEdit returns edit", dgsTypeOf(dgsResolveInstanceStrict(edit)), "dgs-edit") and pass

    -- ⑤ Register + execute a command, verify output is written into the memo
    dgsCmdAddCommandHandler(cmd, "selftest", function(c)
        outputCmdMessage(c, "SELFTEST_OK")
    end)
    executeCmdCommand(cmd, "selftest")
    pass = check("output written to memo", cmd:getText():find("SELFTEST_OK") ~= nil, true) and pass

    -- ⑥ Unknown command does not crash (enableCommandInfo prints Could't Find)
    local okUnknown = pcall(executeCmdCommand, cmd, "definitely_unknown_cmd")
    pass = check("unknown command safe", okUnknown, true) and pass

    -- ⑦ Remove command handler (3-arg version, does not touch the global table)
    local rmOk = pcall(dgsCmdRemoveCommandHandler, cmd, "selftest", function() end)
    pass = check("remove handler safe", rmOk, true) and pass

    -- ⑧ Whitelist: unregistered rules return false, preinstalled/base whitelist is true (empty table here)
    pass = check("whitelist empty false", dgsCmdIsInWhiteList(cmd, "random_rule"), false) and pass

    -- ⑨ Clear text
    dgsCmdClearText(cmd)
    pass = check("clear text", cmd:getText(), "") and pass

    -- ⑩ Destroy
    cmd:destroy()

    outputDebugString("[DGS4] Cmd 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgscmd", dgsTestCmd)

function dgsTestGIF()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① Exported functions exist (15 public APIs)
    pass = check("dgsCreateGIF", type(dgsCreateGIF), "function") and pass
    pass = check("dgsGIFDecode", type(dgsGIFDecode), "function") and pass
    pass = check("dgsGIFGetSize", type(dgsGIFGetSize), "function") and pass
    pass = check("dgsGIFGetImageCount", type(dgsGIFGetImageCount), "function") and pass
    pass = check("dgsGIFGetImages", type(dgsGIFGetImages), "function") and pass
    pass = check("dgsGIFPlay", type(dgsGIFPlay), "function") and pass
    pass = check("dgsGIFStop", type(dgsGIFStop), "function") and pass
    pass = check("dgsGIFSetSpeed", type(dgsGIFSetSpeed), "function") and pass
    pass = check("dgsGIFGetSpeed", type(dgsGIFGetSpeed), "function") and pass
    pass = check("dgsGIFGetPlaying", type(dgsGIFGetPlaying), "function") and pass
    pass = check("dgsGIFSetLooped", type(dgsGIFSetLooped), "function") and pass
    pass = check("dgsGIFGetLooped", type(dgsGIFGetLooped), "function") and pass
    pass = check("dgsGIFSetFrameID", type(dgsGIFSetFrameID), "function") and pass
    pass = check("dgsGIFGetFrameID", type(dgsGIFGetFrameID), "function") and pass
    pass = check("dgsGIFCalculateCurrentFrameID", type(dgsGIFCalculateCurrentFrameID), "function") and pass

    -- ② Type is registered as a plugin type
    pass = check("dgsIsPluginType type", dgsIsPluginType("dgs-gif"), true) and pass

    -- ③ 1x1 standard transparent GIF binary (43 bytes), parsed synchronously
    local gifBytes = {
        0x47,0x49,0x46,0x38,0x39,0x61,  -- "GIF89a"
        0x01,0x00,0x01,0x00,              -- width=1, height=1 (LE16)
        0x80,0x00,0x00,                    -- packed(GCT), bgIndex, aspect
        0x00,0x00,0x00,0xFF,0xFF,0xFF,    -- GCT: black, white
        0x21,0xF9,0x04,0x00,0x00,0x00,0x00,0x00,  -- GCE (no transparent)
        0x2C,0x00,0x00,0x00,0x00,0x01,0x00,0x01,0x00,0x00,  -- image descriptor
        0x02,                                -- LZW min code size
        0x02,0x44,0x01,0x00,                -- image data
        0x3B,                                -- trailer
    }
    local gifData = string.char(unpack(gifBytes))
    local framesMeta, delays, width, height = dgsGIFDecode(gifData)
    pass = check("decode width", width, 1) and pass
    pass = check("decode height", height, 1) and pass
    pass = check("decode frame count", #framesMeta, 1) and pass
    pass = check("decode delay count", #delays, 1) and pass

    -- ④ Create GIF instance
    local gif = dgsCreateGIF(gifData, true)
    pass = check("create returns instance", dgsGetPluginType(gif), "dgs-gif") and pass
    pass = check("dgsTypeOf instance", dgsTypeOf(gif), "dgs-gif") and pass
    local sw, sh = dgsGIFGetSize(gif)
    pass = check("getSize", sw .. "x" .. sh, "1x1") and pass
    pass = check("getImageCount", dgsGIFGetImageCount(gif), 1) and pass

    -- ⑤ Playback state logic
    pass = check("getPlaying initial", dgsGIFGetPlaying(gif), false) and pass
    pass = check("getLooped initial", dgsGIFGetLooped(gif), true) and pass
    pass = check("play returns true", dgsGIFPlay(gif), true) and pass
    pass = check("getPlaying after play", dgsGIFGetPlaying(gif), true) and pass
    pass = check("getFrameID", dgsGIFGetFrameID(gif), 1) and pass
    pass = check("stop returns true", dgsGIFStop(gif), true) and pass
    pass = check("getPlaying after stop", dgsGIFGetPlaying(gif), false) and pass

    -- ⑥ Setters
    pass = check("setSpeed returns true", dgsGIFSetSpeed(gif, 2), true) and pass
    pass = check("getSpeed", dgsGIFGetSpeed(gif), 2) and pass
    pass = check("setLooped returns true", dgsGIFSetLooped(gif, false), true) and pass
    pass = check("getLooped after set", dgsGIFGetLooped(gif), false) and pass
    pass = check("setFrameID returns true", dgsGIFSetFrameID(gif, 1), true) and pass

    -- ⑦ Get image table (queues decoding, non-blocking)
    local images = dgsGIFGetImages(gif)
    pass = check("getImages returns table", type(images), "table") and pass

    -- ⑧ Error handling
    pass = check("decode bad input errors", pcall(dgsGIFDecode, "not a gif"), false) and pass
    pass = check("create bad type errors", pcall(dgsCreateGIF, 123), false) and pass

    -- ⑨ Destroy
    gif:destroy()

    outputDebugString("[DGS4] GIF 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsgif", dgsTestGIF)

-- ==================== Help information ====================

function dgsTestShowHelp()
    local help = [[
=== DGS4 第一阶段测试命令 ===
/dgstest - 创建测试元素
/dgstestdestroy - 销毁测试元素
/dgsdebugtree - 显示元素树
/dgsdebugdirty - 显示脏元素列表
/dgsdebugsim [x] [y] - 模拟一次点击，验证输入管线
/dgsprop - 打印类型注册表 + 完整性校验
/dgsprop test - 对真实按钮跑一遍属性 get/set 管线并逐条对账
/dgstrans - 多语言系统完整闭环测试
/dgsres - 检查 plugin shader/html 资源是否补齐
/dgsplugin - 插件运行时闭环测试（登记/广播/销毁清理）
/dgstesthelp - 显示此帮助信息
]]
    outputChatBox(help)
end

addCommandHandler("dgstesthelp", dgsTestShowHelp)

-- ==================== Auto-start message ====================

addEventHandler("onClientResourceStart", resourceRoot, function()
    outputChatBox("[DGS4] Version 4.0 (Phase 1 - Core Basics)")
    outputChatBox("[DGS4] Type /dgstesthelp for test commands")
end)

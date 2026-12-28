--[[
================================================================================
DGS4 第一阶段测试 - 基础元素创建和管理
================================================================================

这个测试文件验证以下功能：
  1. 元素的创建和销毁
  2. 父子关系管理
  3. 位置和大小设置
  4. 脏标记和更新
  5. 基础渲染
  6. 鼠标悬停检测和事件
]]

-- 使用 MTA 原生的 addCommandHandler 注册命令

-- 全局测试变量
local testElements = {}
local testButton = nil
local testWindow = nil

-- ==================== 命令处理器 ====================

-- 创建测试元素
function dgsTestCreateElements()
    outputChatBox("[DGS4 Test] Creating test elements...")
    
    -- 创建一个窗口（顶层元素）
    testWindow = dgsWindow()
    testWindow:setPosition(100, 100)
    testWindow:setSize(400, 300)
    testWindow:setParent(nil)  -- 添加为根元素
    
    outputChatBox(string.format("[DGS4 Test] Created window #%d at (100,100) size (400,300)",
        testWindow.dt.uid))
    
    -- 创建一个按钮（窗口的子元素）
    testButton = dgsButton(testWindow)
    testButton:setPosition(50, 50)
    testButton:setSize(300, 40)
    
    outputChatBox(string.format("[DGS4 Test] Created button #%d at (50,50) size (300,40)",
        testButton.dt.uid))
    
    -- 添加事件处理器
    -- 事件名必须带 onDgs 前缀：DGSEvents（utils/events.lua）里注册的就是这些名字，
    -- 写成 "onMouseEnter" 这类旧名时 addEventHandler 会静默返回 false —— 处理器压根没挂上。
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
    
    -- 保存到全局列表
    table.insert(testElements, testWindow)
    table.insert(testElements, testButton)
end

-- 创建图像测试元素。
--
-- 专门覆盖 dgsDrawImage 那条路：它会对 image 调用 dgsGetPluginType，而该函数
-- 曾经根本不存在（老代码依赖未定义的 dgsElementData/dgsCustomTexture）。
-- 只画标签时走的是 dgsDrawText，永远暴露不出这个错误 —— 所以需要这个命令。
function dgsTestCreateImages()
    outputChatBox("[DGS4 Test] Creating image elements...")

    -- ① 普通贴图：走 dgsGetPluginType → 无 asPlugin → 回退原生 dxDrawImage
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

    -- ② 自定义渲染器当图像源：走 dgsGetPluginType → asPlugin → gDGSCustomTexture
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

-- 销毁测试元素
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

-- 显示元素树
function dgsTestShowTree()
    outputChatBox("[DGS4 Test] Element tree:")
    dgsPrintElementTree(nil, 5)
end

-- 打印脏列表
function dgsTestShowDirty()
    local count = 0
    -- 遍历测试元素列表，检查哪些被标记为脏
    -- （旧代码用的 dgsElementData / dgsElementType 是旧架构全局，新架构数据在 element.dt）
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

-- ==================== 命令注册 ====================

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

-- 直接驱动 main.lua 的输入管线（不模拟真实鼠标，而是调用同一批处理器）。
-- 用途：在没有鼠标交互的自动化环境里验证 悬停→命中测试→按下/抬起→点击→双击→焦点 整条链。
-- 用法：/dgsdebugsim           —— 点击测试按钮的中心
--       /dgsdebugsim <x> <y>   —— 点击指定屏幕坐标
--
-- 无参数时从按钮的 cache 反推中心点，这样坐标永远跟着元素走，不会因为改了布局而失效。
--
-- 注意签名：客户端命令处理器的参数是 (commandName, arg1, ...) —— 没有 player 占位，
-- 与服务端的 (player, commandName, ...) 不同。写成服务端的样子会让参数整体错位一位。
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

-- ==================== 类型与属性系统 ====================

-- /dgsprop           —— 打类型注册表 + 完整性校验
-- /dgsprop test      —— 对真实按钮跑一遍 get/set 管线并逐条对账
--
-- 这个命令的存在理由是"让失败可见"：属性系统的典型故障是
-- "写进去了但读不回来"或"校验没生效"，两者都不会自己报错。
-- 所以这里每设一个值就立刻读回来比对，把差异打成文本。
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

    -- ① 写入一个 schema 里声明过的普通属性，读回来
    dgsSetProperty(el, "enabled", false)
    pass = check("set/get enabled", dgsGetProperty(el, "enabled"), false) and pass

    -- ② 只读属性必须被拒绝
    pass = check("readonly uid", dgsSetProperty(el, "uid", 999), false) and pass

    -- ③ 类型校验必须生效（enabled 是 boolean，给字符串应被拒）
    pass = check("type check", dgsSetProperty(el, "enabled", "yes"), false) and pass

    -- ④ 枚举校验（blendMode 只允许四个值）
    pass = check("enum check", dgsSetProperty(el, "blendMode", "nonsense"), false) and pass

    -- ⑤ onSet 路由：position 应该真的走到 setPosition
    dgsSetProperty(el, "position", 55, 66)
    local px, py = dgsGetProperty(el, "position")
    pass = check("onSet position.x", px, 55) and pass
    pass = check("onSet position.y", py, 66) and pass

    -- ⑥ 多参数属性没有 onSet 时应被拒绝（rotationCenter 有，这里用 font 之外的单参属性测）
    pass = check("no onSet, multi-arg",
        dgsSetProperty(el, "enabled", true, true), false) and pass

    -- ⑦ 未声明的属性在已声明 schema 的类型上必须被拒绝
    pass = check("unknown prop", dgsSetProperty(el, "notARealProp", 1), false) and pass

    -- ⑧ 继承：button 应能读到 element2d 的属性
    pass = check("inherited isTypeOf", el:isTypeOf("dgs-element2d"), true) and pass
    pass = check("inherited isTypeOf(root)", el:isTypeOf("dgs-element"), true) and pass
    pass = check("not a window", el:isTypeOf("dgs-window"), false) and pass

    -- ⑨ 别名 / 未知属性查询不应炸
    pass = check("hasProperty yes", dgsHasProperty(el, "color"), true) and pass
    pass = check("hasProperty no", dgsHasProperty(el, "definitelyNotAProp"), false) and pass

    -- ⑩ nil = 清除，让默认值重新生效
    dgsSetProperty(el, "enabled", nil)
    pass = check("clear->default", dgsGetProperty(el, "enabled"), true) and pass

    outputChatBox("[DGS4] 属性管线测试: "..(pass and "全部通过" or "有失败项"))
end

-- ==================== 多语言系统 ====================

-- /dgstrans —— 多语言系统完整闭环测试。
-- 覆盖：翻译表管理 / 纯函数翻译（%rep%、$variable、条件翻译）/
--       元素绑定 + setText 翻译入口 / 热更新 / 字体翻译 / 动态属性监听 / 解绑。
function dgsTestTranslation()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-30s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 设置两张翻译表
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

    -- ② 纯函数翻译（不依赖元素）
    pass = check("translateText zh", dgsTranslateText({"greeting"}, "zh"), "你好") and pass
    pass = check("translateText en", dgsTranslateText({"greeting"}, "en"), "Hello") and pass
    pass = check("translateText %rep%", dgsTranslateText({"welcome", "小明"}, "zh"), "欢迎 小明") and pass
    pass = check("translateText $var", dgsTranslateText({"hp", health = 80}, "zh"), "生命值 80") and pass
    pass = check("translateText cond", dgsTranslateText({"cond", health = 100}, "zh"), "满血") and pass

    -- ③ 元素绑定 + setText 翻译入口
    local btn = dgsButton(nil, 400, 340, 220, 40)
    dgsAttachToTranslation(btn, "zh")
    dgsSetProperty(btn, "text", {"greeting"})
    pass = check("button text zh", btn:getText(), "你好") and pass
    pass = check("getTranslationName", dgsGetTranslationName(btn), "zh") and pass

    -- ④ 切换翻译表 → 热更新自动重译
    dgsSetTranslationTable("zh", {
        greeting = "你好啊",
        welcome = "欢迎 %rep%",
        hp = "生命值 $health",
        cond = { "health == 100", "满血", "health <= 0", "死亡", "生命 $health" },
        mainfont = "default-bold",
    })
    pass = check("hot update", btn:getText(), "你好啊") and pass

    -- ⑤ 条件翻译（变量通过 textTable 字符串键注入）
    dgsSetProperty(btn, "text", {"cond", health = 100})
    pass = check("cond full", btn:getText(), "满血") and pass
    dgsSetProperty(btn, "text", {"cond", health = 50})
    pass = check("cond mid", btn:getText(), "生命 50") and pass

    -- ⑥ 字体翻译
    dgsSetProperty(btn, "font", {"mainfont"})
    pass = check("font translate", btn.dt.font, "default-bold") and pass

    -- ⑦ 动态属性监听：$health 用元素当前属性值替换
    btn.dt.health = 80
    dgsTranslationAddPropertyListener(btn, "health")
    dgsSetProperty(btn, "text", {"hp"})
    pass = check("dynamic listener", btn:getText(), "生命值 80") and pass

    -- ⑧ 解绑
    dgsDetachFromTranslation(btn)
    pass = check("detach name nil", dgsGetTranslationName(btn), nil) and pass

    btn:destroy()
    outputDebugString("[DGS4] 多语言测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgstrans", dgsTestTranslation)

-- /dgsres —— 检查 plugin 引用的 shader / html 资源是否随迁移补齐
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

-- /dgsplugin —— 旧版插件运行时闭环测试。
-- 覆盖：dgsIsPluginType 判定 / 创建自动登记进 dgsPluginTable /
--       onDgsPluginCreate 广播 / 销毁自动移除。
function dgsTestPluginRuntime()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-30s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 类型判定：内置插件 true，核心类型 false
    pass = check("dgsCircle is plugin", dgsIsPluginType("dgs-circle"), true) and pass
    pass = check("dgsButton not plugin", dgsIsPluginType("dgs-button"), false) and pass

    -- ② 创建插件 → 自动登记进 dgsPluginTable
    local circle = dgsCircle(nil, 300, 300, 100, 100, tocolor(200, 60, 60, 255), 0.5)
    local ptype = dgsGetPluginType(circle)
    pass = check("dgsGetPluginType", ptype, "dgs-circle") and pass

    local list = dgsPluginTable[ptype]
    pass = check("registered in table",
        list and (table.find(list, circle) ~= nil) or false, true) and pass

    -- ③ onDgsPluginCreate 广播。
    -- MTA handler 的第一个参数是额外参数（sourceResource），事件源经全局变量
    -- source 取回 —— 老版 manager.lua 正是这么消费的（function(theResource) + source）。
    local eventFired = false
    addEventHandler("onDgsPluginCreate", root, function(theResource)
        local inst = dgsResolveInstanceStrict(source)
        if inst and inst.dt.type == "dgs-circle" then eventFired = true end
    end)
    local circle2 = dgsCircle(nil, 320, 320, 60, 60)
    pass = check("onDgsPluginCreate fired", eventFired, true) and pass

    -- ④ 销毁 → 自动从注册表移除
    circle:destroy()
    pass = check("unregistered on destroy",
        dgsPluginTable[ptype] and (table.find(dgsPluginTable[ptype], circle) ~= nil) or false, false) and pass

    circle2:destroy()
    outputDebugString("[DGS4] 插件运行时测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsplugin", dgsTestPluginRuntime)

-- /dgsdynshader —— dynamicShader 移植验证。
-- 只对账 generate() 输出的 HLSL 源码字符串（最可观察、不依赖 dxCreateShader
-- 编译是否成功），并验证 findNest 版 getTechniqueID / removeTechnique 语义。
function dgsTestDynamicShader()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 类型判定
    pass = check("dgsIsPluginType", dgsIsPluginType("dgs-dynamicshader"), true) and pass

    -- ② 创建 + 自动登记进 dgsPluginTable
    local ds = dgsDynamicShader()
    pass = check("dgsGetPluginType", dgsGetPluginType(ds), "dgs-dynamicshader") and pass
    pass = check("registered in table",
        table.find(dgsPluginTable["dgs-dynamicshader"] or {}, ds) ~= nil, true) and pass

    -- ③ 修改 API 应反映进 generate 输出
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

    -- ④ getTechniqueID 走 findNest（按 v.name 查）
    pass = check("getTechniqueID", ds:getTechniqueID("texMaskTech"), 1) and pass

    -- ⑤ removeTechnique 成功返回 true 且真删
    pass = check("removeTechnique", ds:removeTechnique("texMaskTech"), true) and pass
    pass = check("getTechniqueID after rm", ds:getTechniqueID("texMaskTech"), nil) and pass

    ds:destroy()
    outputDebugString("[DGS4] dynamicShader 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsdynshader", dgsTestDynamicShader)

-- /dgssvg —— SVG 移植验证。
-- svg 是 MTA 原生 element（非 DGS class），验证类型回退 + drawer 注册 +
-- 节点创建/属性设置 + util 往返。避免 pairs 顺序依赖，用 find 判定。
function dgsTestSVG()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 创建 + 类型回退 + drawer 注册
    local svg = dgsCreateSVG(100, 100)
    pass = check("dgsTypeOf svg", dgsTypeOf(svg), "svg") and pass
    pass = check("dgsGetPluginType svg", dgsGetPluginType(svg), "svg") and pass
    pass = check("drawer registered", dgsGetCustomTextureDrawer("svg") ~= nil, true) and pass

    -- ② document 节点
    local doc = dgsSVGGetDocument(svg)
    pass = check("document node name", xmlNodeGetName(doc), "svg") and pass

    -- ③ 创建 rect + 设置/读取属性（svgSetColor 往返）
    local rect = dgsSVGCreateNode(doc, "rect", 0, 0, 50, 50)
    pass = check("create rect", xmlNodeGetName(rect), "rect") and pass
    pass = check("set fill attr", dgsSVGNodeSetAttribute(rect, "fill", 0xFF0000), true) and pass
    pass = check("get fill attr num", dgsSVGNodeGetAttribute(rect, "fill", "number"), 0xFF0000) and pass

    -- ④ util 往返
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

-- /dgseffect3d —— effect3D 移植验证（降级版：shader 创建 + 状态层 + apply/remove 语义）。
-- 渲染效果依赖 scrollpane filter 底层（尚未构建），此处只对账可观察的 API 行为。
function dgsTestEffect3D()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 创建 shader（effect3d 是原生 shader element，非 DGS class）
    local e3d = dgsCreateEffect3D()
    pass = check("create returns shader", isElement(e3d), true) and pass
    pass = check("dgsTypeOf shader", dgsTypeOf(e3d), "shader") and pass

    -- ② rotFactor 默认 2，往返 5
    pass = check("default rotFactor", dgsEffect3DGetRotationFactor(e3d), 2) and pass
    pass = check("set rotFactor", dgsEffect3DSetRotationFactor(e3d, 5), true) and pass
    pass = check("get rotFactor", dgsEffect3DGetRotationFactor(e3d), 5) and pass

    -- ③ alwaysEnable 默认 false，往返 true
    pass = check("default alwaysEnable", dgsEffect3DGetAlwaysEnabled(e3d), false) and pass
    pass = check("set alwaysEnable", dgsEffect3DSetAlwaysEnabled(e3d, true), true) and pass
    pass = check("get alwaysEnable", dgsEffect3DGetAlwaysEnabled(e3d), true) and pass

    -- ④ apply 到 scrollpane：filter 数据就位，filter[1] 是 shader
    local sp = dgsScrollPane(nil, 0, 0, 200, 200)
    pass = check("apply", dgsEffect3DApplyToScrollPane(e3d, sp), true) and pass
    local f = sp.dt.filter
    pass = check("filter set", f ~= nil and f[1] == e3d, true) and pass
    pass = check("renderEventCall", sp.dt.renderEventCall, true) and pass

    -- ⑤ remove 走 shader 路径
    pass = check("remove via shader", dgsEffect3DRemoveFromScrollPane(e3d), true) and pass
    pass = check("filter cleared", sp.dt.filter, nil) and pass

    -- ⑥ 重新 apply 后走 scrollpane 路径移除
    dgsEffect3DApplyToScrollPane(e3d, sp)
    pass = check("remove via pane", dgsEffect3DRemoveFromScrollPane(sp), true) and pass
    pass = check("filter cleared again", sp.dt.filter, nil) and pass

    destroyElement(e3d)
    sp:destroy()
    outputDebugString("[DGS4] effect3D 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgseffect3d", dgsTestEffect3D)

-- /dgsremoteimage —— remoteImage 移植验证（函数式 shader 插件）。
-- fetchRemote 下载是异步且依赖网络，此处只对账确定性的 API 行为（状态流转 +
-- abort/destroy 语义），不等待下载回调结果。
function dgsTestRemoteImage()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 创建 shader（不传 website，不自动请求）
    local ri = dgsCreateRemoteImage()
    pass = check("create returns shader", isElement(ri), true) and pass
    pass = check("dgsTypeOf shader", dgsTypeOf(ri), "shader") and pass

    -- ② 默认状态
    pass = check("default loadState", dgsGetRemoteImageLoadState(ri), 0) and pass
    pass = check("getTexture placeholder", isElement(dgsRemoteImageGetTexture(ri)), true) and pass

    -- ③ request → loading
    dgsRemoteImageRequest(ri, "http://example.com/remote.png")
    pass = check("loadState after request", dgsGetRemoteImageLoadState(ri), 1) and pass

    -- ④ 正在 loading 时再次 request（无 forceReload）返回 false
    pass = check("request while loading", dgsRemoteImageRequest(ri, "http://example.com/2.png"), false) and pass

    -- ⑤ forceReload 重新请求
    dgsRemoteImageRequest(ri, "http://example.com/3.png", true)
    pass = check("loadState after forceReload", dgsGetRemoteImageLoadState(ri), 1) and pass

    -- ⑥ abort 不报错（返回值 true 或 nil，取决于 fetchRemote 是否已回 handler）
    local ok = pcall(dgsRemoteImageAbort, ri)
    pass = check("abort no error", ok, true) and pass

    -- ⑦ destroy 触发 onClientElementDestroy 清理（占位纹理不销毁，不报错）
    local ok2 = pcall(destroyElement, ri)
    pass = check("destroy no error", ok2, true) and pass

    outputDebugString("[DGS4] remoteImage 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsremoteimage", dgsTestRemoteImage)

-- /dgsqrcode —— QRCode 移植验证（函数式 texture 插件，本地生成）。
-- dgsQrEncode 是纯 Lua 本地生成，同步返回，无网络依赖。此处验证：
--   ① 生成器的 QR 结构不变量（finder/定时图案，不受版本与掩码影响）
--   ② dgsRequestQRCode 的 texture API + 本地同步 loaded=true
function dgsTestQRCode()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① dgsQrEncode 结构不变量
    local qr = dgsQrEncode("hello world")
    pass = check("encode returns table", type(qr) == "table", true) and pass
    if qr then
        pass = check("size >= 21", qr.size >= 21, true) and pass
        pass = check("size-17 是 4 的倍数", (qr.size - 17) % 4 == 0, true) and pass
        -- 左上角 finder 图案（7×7 同心方框，掩码不作用于此）
        pass = check("finder (0,0) dark", dgsQrGetModule(qr, 0, 0), true) and pass
        pass = check("finder (1,1) light", dgsQrGetModule(qr, 1, 1), false) and pass
        pass = check("finder (2,2) dark", dgsQrGetModule(qr, 2, 2), true) and pass
        pass = check("finder (3,3) dark", dgsQrGetModule(qr, 3, 3), true) and pass
        pass = check("finder (4,4) dark", dgsQrGetModule(qr, 4, 4), true) and pass
        pass = check("finder (6,6) dark", dgsQrGetModule(qr, 6, 6), true) and pass
        -- 水平定时图案：y=6，x=8 起为 dark（x=7 是 finder 外沿 light）
        pass = check("timing (8,6) dark", dgsQrGetModule(qr, 8, 6), true) and pass
    end

    -- ② dgsRequestQRCode API（本地同步生成，loaded 恒 true）
    local tex = dgsRequestQRCode("https://wiki.multitheftauto.com")
    pass = check("create returns texture", isElement(tex), true) and pass
    pass = check("dgsTypeOf texture", dgsTypeOf(tex), "texture") and pass
    pass = check("loaded = true（本地同步）", dgsGetQRCodeLoaded(tex), true) and pass

    -- ③ 销毁不报错
    local ok = pcall(destroyElement, tex)
    pass = check("destroy no error", ok, true) and pass

    outputDebugString("[DGS4] QRCode 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsqrcode", dgsTestQRCode)

-- /dgscursor —— customCursor 移植验证（降级版：全局 CursorData 状态 + set/get API）。
-- 渲染 + hover 切换依赖 styleManager/MouseData（缺失），此处只对账状态层。
function dgsTestCustomCursor()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 默认状态
    pass = check("default size", dgsGetCustomCursorSize(), 18) and pass
    pass = check("default enabled", dgsGetCustomCursorEnabled(), false) and pass
    pass = check("default color", dgsGetCustomCursorColor(), tocolor(255, 255, 255, 255)) and pass
    pass = check("default type", dgsGetCustomCursorType(), "arrow") and pass

    -- ② size 往返
    pass = check("set size", dgsSetCustomCursorSize(24), true) and pass
    pass = check("get size", dgsGetCustomCursorSize(), 24) and pass

    -- ③ enabled 往返
    pass = check("set enabled", dgsSetCustomCursorEnabled(true), true) and pass
    pass = check("get enabled", dgsGetCustomCursorEnabled(), true) and pass
    dgsSetCustomCursorEnabled(false)
    pass = check("get enabled off", dgsGetCustomCursorEnabled(), false) and pass

    -- ④ color 往返
    pass = check("set color", dgsSetCustomCursorColor(tocolor(255, 0, 0, 255)), true) and pass
    pass = check("get color", dgsGetCustomCursorColor(), tocolor(255, 0, 0, 255)) and pass

    -- ⑤ image 往返
    pass = check("get image none", dgsGetCustomCursorImage("arrow"), false) and pass
    local tex = dxCreateTexture(8, 8)
    pass = check("set image", dgsSetCustomCursorImage("arrow", tex), true) and pass
    pass = check("get image set", dgsGetCustomCursorImage("arrow") ~= false, true) and pass
    pass = check("clear image", dgsSetCustomCursorImage("arrow", nil), true) and pass
    pass = check("get image cleared", dgsGetCustomCursorImage("arrow"), false) and pass
    destroyElement(tex)

    -- ⑥ 降级路径 + 类型校验
    pass = check("load style cursors", dgsSetCustomCursorImage(), true) and pass
    pass = check("arrow cursor loaded", dgsGetCustomCursorImage("arrow") ~= false, true) and pass
    local ok = pcall(dgsSetCustomCursorImage, "invalid_type", tex)
    pass = check("invalid type errors", ok, false) and pass

    -- 恢复默认
    dgsSetCustomCursorSize(18)
    dgsSetCustomCursorColor(tocolor(255, 255, 255, 255))

    outputDebugString("[DGS4] customCursor 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgscursor", dgsTestCustomCursor)

-- /dgslabelblur —— LabelBlurEffect 兼容插件验证。
-- 兼容层返回的是 DGS3 风格的 MTA 元素（dgs-dxblurbox / dgs-dxcustomrenderer），
-- 不是 DGS4 实例表，所以这里统一走公开入口，不再断言 .dt/.parent/.dt.sourceTexture：
--   · 返回的 blurbox：用 isElement 和 dgsGetPluginType 核对
--   · 插件写到 label 上的 blurBox / blurEffect：用 compat 的 dgsGetProperty 读取
--     （dgsSetData 把它们存进 label 的 props，不是 label 声明的属性）
--   · 模糊源：dgsCustomRendererGetRenderTarget + dgsBlurBoxGetTexture
--   · 渲染注入：label:getCustomPreRender()
-- 验证：① 创建成功，preRender 已装到 label 上
--      ② 手动执行 preRender 不报错，贴图/分辨率跟 customRenderer 对得上（含缩放后重绑）
--      ③ 非法 label 参数会报错
--      ④ label 销毁后 blurbox 和 customRenderer 自动销毁
function dgsTestLabelBlurEffect()
    local function check(label, got, want)
        local pass = (got == want)
        outputDebugString(string.format("  %s %-34s got=%s want=%s",
            pass and "OK " or "FAIL", label, tostring(got), tostring(want)), 3)
        return pass
    end

    local pass = true

    -- ① 创建 label + blur 效果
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

    -- ② 手动触发一次 preRender（模拟渲染帧），核对模糊源已绑到 customRenderer 的 RT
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

    -- 尺寸变化后 preRender 应重建 RT 并把新贴图重新绑给 blurbox
    dgsSetSize(label, 240, 80, false)
    local nw, nh = dgsGetSize(label)
    local okResize = pcall(preRender, x, y, nw, nh, label)
    pass = check("preRender runs after resize", okResize, true) and pass
    local newRt = dgsCustomRendererGetRenderTarget(effect)
    pass = check("RT recreated on resize", newRt ~= rt and isElement(newRt), true) and pass
    pass = check("blurbox resamples new RT", dgsBlurBoxGetTexture(blurbox) == newRt, true) and pass
    local nbbW, nbbH = dgsBlurBoxGetResolution(blurbox)
    pass = check("blurbox size follows label", nbbW == nw and nbbH == nh, true) and pass

    -- ③ 参数类型校验
    local okBad = pcall(dgsCreateBlurTextEffect, "not-a-label", 0, 0, 5, 1.0, 1.0)
    pass = check("invalid label errors", okBad, false) and pass
    local okNil = pcall(dgsCreateBlurTextEffect, nil, 0, 0, 5, 1.0, 1.0)
    pass = check("nil label errors", okNil, false) and pass

    -- ④ 销毁 label → blurbox / customRenderer 自动销毁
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

    -- ① 导出函数存在（6 个对外 API）
    pass = check("dgsLocateObjectPreviewResource", type(dgsLocateObjectPreviewResource), "function") and pass
    pass = check("dgsCreateObjectPreviewHandle", type(dgsCreateObjectPreviewHandle), "function") and pass
    pass = check("dgsObjectPreviewGetHandleByID", type(dgsObjectPreviewGetHandleByID), "function") and pass
    pass = check("dgsAttachObjectPreviewToImage", type(dgsAttachObjectPreviewToImage), "function") and pass
    pass = check("dgsRemoveObjectPreviewFromImage", type(dgsRemoveObjectPreviewFromImage), "function") and pass
    pass = check("dgsConfigureObjectPreview", type(dgsConfigureObjectPreview), "function") and pass

    -- ② 类型已登记为插件类型
    pass = check("dgsIsPluginType handle", dgsIsPluginType("dgs-dxobjectpreviewhandle"), true) and pass

    -- ③ 对不存在的 ID 返回 false
    pass = check("getHandleByID missing", dgsObjectPreviewGetHandleByID("nope"), false) and pass

    -- ④ configure 返回含 renID 的注入代码字符串
    local cfg = dgsConfigureObjectPreview()
    pass = check("configure returns string", type(cfg), "string") and pass
    pass = check("configure contains renID", cfg:find("renID") ~= nil, true) and pass

    -- ⑤ locate 不存在的资源应报错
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

    -- ① 导出函数存在（10 个对外 API）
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

    -- ② 类型已登记为插件类型
    pass = check("dgsIsPluginType type", dgsIsPluginType("dgs-cmd"), true) and pass

    -- ③ 创建 cmd（memo 实例，asPlugin 标记）
    local cmdElement = dgsCreateCmd(0, 0, 400, 300, false, nil)
    pass = check("create returns element", isElement(cmdElement), true) and pass
    local cmd = dgsResolveInstanceStrict(cmdElement)
    pass = check("create returns instance", dgsGetPluginType(cmd), "dgs-cmd") and pass
    pass = check("dgsTypeOf instance memo", dgsTypeOf(cmd), "dgs-memo") and pass

    -- ④ edit 挂在 memo 底部
    local edit = dgsCmdGetEdit(cmd)
    pass = check("dgsCmdGetEdit returns element", isElement(edit), true) and pass
    pass = check("dgsCmdGetEdit returns edit", dgsTypeOf(dgsResolveInstanceStrict(edit)), "dgs-edit") and pass

    -- ⑤ 注册 + 执行命令，验证输出写入 memo
    dgsCmdAddCommandHandler(cmd, "selftest", function(c)
        outputCmdMessage(c, "SELFTEST_OK")
    end)
    executeCmdCommand(cmd, "selftest")
    pass = check("output written to memo", cmd:getText():find("SELFTEST_OK") ~= nil, true) and pass

    -- ⑥ 未知命令不崩溃（enableCommandInfo 打印 Could't Find）
    local okUnknown = pcall(executeCmdCommand, cmd, "definitely_unknown_cmd")
    pass = check("unknown command safe", okUnknown, true) and pass

    -- ⑦ 移除命令处理器（3 参版，不碰全局表）
    local rmOk = pcall(dgsCmdRemoveCommandHandler, cmd, "selftest", function() end)
    pass = check("remove handler safe", rmOk, true) and pass

    -- ⑧ 白名单：未注册规则返回 false，预装/基础白名单为真（此处空表）
    pass = check("whitelist empty false", dgsCmdIsInWhiteList(cmd, "random_rule"), false) and pass

    -- ⑨ 清空文本
    dgsCmdClearText(cmd)
    pass = check("clear text", cmd:getText(), "") and pass

    -- ⑩ 销毁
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

    -- ① 导出函数存在（15 个对外 API）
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

    -- ② 类型已登记为插件类型
    pass = check("dgsIsPluginType type", dgsIsPluginType("dgs-gif"), true) and pass

    -- ③ 1x1 标准透明 GIF 二进制（43 字节），同步解析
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

    -- ④ 创建 GIF 实例
    local gif = dgsCreateGIF(gifData, true)
    pass = check("create returns instance", dgsGetPluginType(gif), "dgs-gif") and pass
    pass = check("dgsTypeOf instance", dgsTypeOf(gif), "dgs-gif") and pass
    local sw, sh = dgsGIFGetSize(gif)
    pass = check("getSize", sw .. "x" .. sh, "1x1") and pass
    pass = check("getImageCount", dgsGIFGetImageCount(gif), 1) and pass

    -- ⑤ 播放状态逻辑
    pass = check("getPlaying initial", dgsGIFGetPlaying(gif), false) and pass
    pass = check("getLooped initial", dgsGIFGetLooped(gif), true) and pass
    pass = check("play returns true", dgsGIFPlay(gif), true) and pass
    pass = check("getPlaying after play", dgsGIFGetPlaying(gif), true) and pass
    pass = check("getFrameID", dgsGIFGetFrameID(gif), 1) and pass
    pass = check("stop returns true", dgsGIFStop(gif), true) and pass
    pass = check("getPlaying after stop", dgsGIFGetPlaying(gif), false) and pass

    -- ⑥ 设置器
    pass = check("setSpeed returns true", dgsGIFSetSpeed(gif, 2), true) and pass
    pass = check("getSpeed", dgsGIFGetSpeed(gif), 2) and pass
    pass = check("setLooped returns true", dgsGIFSetLooped(gif, false), true) and pass
    pass = check("getLooped after set", dgsGIFGetLooped(gif), false) and pass
    pass = check("setFrameID returns true", dgsGIFSetFrameID(gif, 1), true) and pass

    -- ⑦ 获取图像表（入队解码，不阻塞）
    local images = dgsGIFGetImages(gif)
    pass = check("getImages returns table", type(images), "table") and pass

    -- ⑧ 错误处理
    pass = check("decode bad input errors", pcall(dgsGIFDecode, "not a gif"), false) and pass
    pass = check("create bad type errors", pcall(dgsCreateGIF, 123), false) and pass

    -- ⑨ 销毁
    gif:destroy()

    outputDebugString("[DGS4] GIF 测试: " .. (pass and "全部通过" or "有失败项"), 3)
end

addCommandHandler("dgsgif", dgsTestGIF)

-- ==================== 帮助信息 ====================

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

-- ==================== 自动启动消息 ====================

addEventHandler("onClientResourceStart", resourceRoot, function()
    outputChatBox("[DGS4] Version 4.0 (Phase 1 - Core Basics)")
    outputChatBox("[DGS4] Type /dgstesthelp for test commands")
end)

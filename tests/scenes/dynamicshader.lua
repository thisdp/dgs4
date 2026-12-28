-- dynamicShader: old global builder interface (the DGS 3 meta does not export them; take them from its environment),
-- HLSL source generation, modification APIs, rendering, and drawing position after window move/scroll
if version == "dgs3" then
    local env = Sim.resources.dgs.env
    for _, name in ipairs({
        "dgsCreateDynamicShader", "dgsDynamicShaderGenerate",
        "dgsDynamicShaderSetMacro", "dgsDynamicShaderSetConstant", "dgsDynamicShaderSetClass",
        "dgsDynamicShaderAddTechnique", "dgsDynamicShaderRemoveTechnique",
        "dgsDynamicShaderSetFunction", "dgsDynamicShaderRemoveFunction",
        "dgsDynamicShaderAddFunctionToMain", "dgsDynamicShaderRemoveFunctionFromMain",
        "dgsDynamicShaderGetTechniqueID", "dgsDynamicShaderAddPassToTechnique",
        "dgsDynamicShaderSetPassValue",
    }) do
        if type(_G[name]) ~= "function" then _G[name] = env[name] end
    end
end

local ds = dgsCreateDynamicShader()
note("type", dgsGetType(ds))
note("macro", dgsDynamicShaderSetMacro(ds, "MASK_COUNT", "2"))
note("constant", dgsDynamicShaderSetConstant(ds, "float4", "tint", "float4(1,0,0,1)"))
note("class", dgsDynamicShaderSetClass(ds, "struct", "Extra", "float4 color;"))
note("function", dgsDynamicShaderSetFunction(ds, "PSInput", "tintIt", "PSInput PS",
    "PS.Diffuse.r = 0.5; return PS;"))
note("main", dgsDynamicShaderAddFunctionToMain(ds, "tintIt"))
local technique = dgsDynamicShaderAddTechnique(ds, "tech")
local pass = dgsDynamicShaderAddPassToTechnique(ds, technique)
note("technique", technique, pass, dgsDynamicShaderGetTechniqueID(ds, "tech"))
note("pass value", dgsDynamicShaderSetPassValue(ds, technique, pass, "PixelShader", "compile ps_2_0 Main()"))
note("source", (dgsDynamicShaderGenerate(ds):gsub("\n", "\\n")))

dgsCreateImage(100, 100, 160, 120, ds, false)
Sim.step(3) shot("dynamic")

note("remove main", dgsDynamicShaderRemoveFunctionFromMain(ds, "tintIt"))
note("remove function", dgsDynamicShaderRemoveFunction(ds, "tintIt"))
note("remove technique", dgsDynamicShaderRemoveTechnique(ds, "tech"))
note("technique gone", dgsDynamicShaderGetTechniqueID(ds, "tech"))

local function makeShader()
    local shader = dgsCreateDynamicShader()
    dgsDynamicShaderSetFunction(shader, "PSInput", "tint", "PSInput PS", "PS.Diffuse.b = 1; return PS;")
    dgsDynamicShaderAddFunctionToMain(shader, "tint")
    local tech = dgsDynamicShaderAddTechnique(shader, "tech")
    local p = dgsDynamicShaderAddPassToTechnique(shader, tech)
    dgsDynamicShaderSetPassValue(shader, tech, p, "PixelShader", "compile ps_2_0 Main()")
    return shader
end

local function shaderOps(width, height)
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.kind == "image" and o.w == width and o.h == height
            and o.material and o.material.shader then
            list[#list + 1] = ("%d,%d"):format(math.floor(o.x + 0.5), math.floor(o.y + 0.5))
        end
    end
    return table.concat(list, " | ")
end

local window = dgsCreateWindow(900, 60, 340, 260, "", false)
local winShader = makeShader()
dgsCreateImage(10, 10, 311, 199, winShader, false, window)
Sim.step(4) Sim.step(1)
note("window", shaderOps(311, 199))
dgsSetPosition(window, 200, 200, false)
Sim.step(4) Sim.step(1)
note("window moved", shaderOps(311, 199))

local pane = dgsCreateScrollPane(0, 0, 300, 200, false)
local paneShader = makeShader()
dgsCreateImage(0, 0, 281, 603, paneShader, false, pane)
Sim.step(4) Sim.step(1)
note("pane", shaderOps(281, 603))
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(4) Sim.step(1)
note("pane scrolled", shaderOps(281, 603))

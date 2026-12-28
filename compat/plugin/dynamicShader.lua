--[[
================================================================================
兼容 DGS 3：DynamicShader
================================================================================

运行时拼装 HLSL 源码并生成 shader。DGS 4 这边用实例方法组织，同时保留旧版
dgsCreateDynamicShader / dgsDynamicShader... 那组全局函数，旧脚本不用改。

  - 数据存 instance.dt.shaderData（单一真相源，不再有 dgsSetData 第二张表）
  - 被 dgsImage 当作 image 源引用时，走 dgsRegisterCustomTexture 注册的绘制分发
  - 类型标记 dgsRegisterType(..., { plugin = true }) 让 dgsIsPluginType 识别
  - 旧版 shaderData 结构不变：
      macros / consts / classes / functions / techniques / mainRenderFunction

Inheritance chain: dgsElement -> dgsElement2D -> dgsDynamicShader
类型名: "dgs-dynamicshader"（旧版元素类型名用 dgsGetType 仍得到 dgs-dxdynamicshader）
================================================================================
]]

local dxCreateShader = dxCreateShader
local dxDrawImage = dxDrawImage
local isElement = isElement

dgsRegisterPluginType("dgs-dxdynamicshader")

class "dgsDynamicShader" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsDynamicShader = function(self, parent)
        dgsElement2D.dgsElement2D(self, "dgs-dynamicshader")

        -- 声明插件名：被 dgsDrawImage(image=本实例) 引用时走注册表绘制函数。
        -- 旧版属性系统通过 dt.props 取 asPlugin（compat/core 的 dgsGetPluginType），
        -- DGS 4 的 drawer 查找则读 dt.asPlugin，两处都写上。
        self.dt.asPlugin = "dgs-dynamicshader"
        self.dt.props.asPlugin = "dgs-dynamicshader"

        self.dt.shaderData = {
            macros = {},
            consts = {},
            classes = {},
            functions = {},
            techniques = {},
            mainRenderFunction = nil,
        }
        -- 旧版创建时就是 true（第一次绘制/取出 shader 时生成）。
        self.dt.regenerateNeeded = true
        self.dt.shader = false

        -- 旧版 dynamicShader 只是被图片引用的 Shader 来源，本身不进界面树。
        -- 只有显式给了 parent 才作为普通元素挂进去；默认不当根元素每帧画一次。
        if parent then
            self:setParent(parent)
        else
            self.dt.detached = true
        end
        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        if isElement(self.dt.shader) then destroyElement(self.dt.shader) end
        self.dt.shader = false
        self.dt.shaderData = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Shader 源码生成（对应老版 dgsDynamicShaderGenerate）
================================================================================
]]
    generate = function(self)
        local shaderData = self.dt.shaderData
        local shaderString = ""

        -- Macros
        local macroString = "//-----------Macros\n"
        for macroKey, macroValue in pairs(shaderData.macros) do
            macroString = macroString .. "#define " .. macroKey .. " " .. macroValue .. "\n"
        end
        shaderString = shaderString .. macroString .. "\n"

        -- Constants
        local constantString = "//-----------Constants\n"
        for name, constant in pairs(shaderData.consts) do
            constantString = constantString .. constant.type .. " " .. name
            if constant.value == nil then
                constantString = constantString .. ";\n"
            else
                constantString = constantString .. " = " .. constant.value .. ";\n"
            end
        end
        shaderString = shaderString .. constantString .. "\n"

        -- Classes（默认 PSInput / VSInput + 用户自定义）
        local classString = "//-----------Classes\n"
        classString = classString .. [[
struct PSInput{
    float4 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float2 PixPos : TEXCOORD1;
    float4 UvToView : TEXCOORD2;
    float4 Diffuse : COLOR0;
};

struct VSInput{
    float3 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float4 Diffuse : COLOR0;
};
]]
        for name, class in pairs(shaderData.classes) do
            classString = classString .. class.type .. " " .. name .. "{\n" .. class.data .. "\n};\n\n"
        end
        shaderString = shaderString .. classString .. "\n"

        -- Functions
        local fncString = "//-----------Functions\n"
        for name, fnc in pairs(shaderData.functions) do
            if fnc.register then
                fncString = fncString .. fnc.type .. " " .. name .. "(" .. fnc.argument .. "):" .. fnc.register .. "{\n" .. fnc.body .. "};\n\n"
            else
                fncString = fncString .. fnc.type .. " " .. name .. "(" .. fnc.argument .. "){\n" .. fnc.body .. "};\n\n"
            end
        end
        shaderString = shaderString .. fncString .. "\n"

        -- Main Render（若启用）
        local mainRenderFunction = shaderData.mainRenderFunction
        if mainRenderFunction then
            local fncMainString = "//-----------Main Render Function\n"
            fncMainString = fncMainString .. "float4 Main(PSInput PS):COLOR0{\n"
            for index, fncName in ipairs(mainRenderFunction) do
                fncMainString = fncMainString .. "	PS = " .. fncName .. "(PS);\n"
            end
            fncMainString = fncMainString .. "	return PS.Diffuse;\n"
            fncMainString = fncMainString .. "}\n"
            shaderString = shaderString .. fncMainString .. "\n"
        end

        -- Techniques
        local techniqueString = "//-----------Techniques\n"
        for techniqueID, techniqueData in ipairs(shaderData.techniques) do
            local passString = ""
            for passID, passData in ipairs(techniqueData.passes) do
                local pX = passID - 1
                passString = passString .. "	pass p" .. pX .. "{\n"
                for index, passSentence in ipairs(passData) do
                    passString = passString .. "		" .. passSentence[1] .. " = " .. passSentence[2] .. ";\n"
                end
                passString = passString .. "	}\n"
            end
            techniqueString = techniqueString .. "technique " .. techniqueData.name .. "{\n" .. passString .. "}"
        end
        shaderString = shaderString .. techniqueString

        return shaderString
    end,

--[[
================================================================================
惰性重建：数据变更后标记 regenerateNeeded，getShader 时真正 dxCreateShader
================================================================================
]]
    getShader = function(self)
        if self.dt.regenerateNeeded then
            if isElement(self.dt.shader) then destroyElement(self.dt.shader) end
            self.dt.shader = dxCreateShader(self:generate())
            self.dt.regenerateNeeded = false
            if not self.dt.shader then
                outputDebugString("[DGS]Failed to generate dynamic shader", 2)
            end
        end
        return self.dt.shader
    end,

--[[
================================================================================
shaderData 修改 API（老版同名函数，去掉 dgsSetData / dgsElementData 间接层）
================================================================================
]]
    setMacro = function(self, key, value)
        self.dt.shaderData.macros[key] = value
        self.dt.regenerateNeeded = true
        return true
    end,

    setConstant = function(self, theType, constant, value)
        self.dt.shaderData.consts[constant] = {type = theType, value = value}
        self.dt.regenerateNeeded = true
        return true
    end,

    setClass = function(self, classType, className, classData)
        self.dt.shaderData.classes[className] = {type = classType, data = classData}
        self.dt.regenerateNeeded = true
        return true
    end,

    addTechnique = function(self, techniqueName)
        local techniques = self.dt.shaderData.techniques
        local id = table.findNest(techniques, techniqueName, "name")
        if id then return false end
        local newIndex = #techniques + 1
        techniques[newIndex] = {
            name = techniqueName,
            passes = {},
        }
        self.dt.regenerateNeeded = true
        return newIndex
    end,

    removeTechnique = function(self, techniqueName)
        local techniques = self.dt.shaderData.techniques
        local id = table.findNest(techniques, techniqueName, "name")
        if id then
            table.remove(techniques, id)
            self.dt.regenerateNeeded = true
            return true
        end
        return false
    end,

    setFunction = function(self, retType, functionName, args, functionBody, outputRegister)
        self.dt.shaderData.functions[functionName] = {
            type = retType, argument = args, body = functionBody, register = outputRegister,
        }
        self.dt.regenerateNeeded = true
        return true
    end,

    removeFunction = function(self, functionName)
        self.dt.shaderData.functions[functionName] = nil
        self.dt.regenerateNeeded = true
        return true
    end,

    addFunctionToMain = function(self, functionName)
        local mainRenderFunction = self.dt.shaderData.mainRenderFunction
        if not mainRenderFunction then
            mainRenderFunction = {}
            self.dt.shaderData.mainRenderFunction = mainRenderFunction
        end
        table.insert(mainRenderFunction, functionName)
        self.dt.regenerateNeeded = true
        return true
    end,

    removeFunctionFromMain = function(self, functionName)
        local mainRenderFunction = self.dt.shaderData.mainRenderFunction or {}
        local id = table.find(mainRenderFunction, functionName)
        if id then
            table.remove(mainRenderFunction, id)
        end
        self.dt.regenerateNeeded = true
        return true
    end,

    getTechniqueID = function(self, techniqueName)
        return table.findNest(self.dt.shaderData.techniques, techniqueName, "name")
    end,

    addPassToTechnique = function(self, techniqueID)
        local shaderTechnique = self.dt.shaderData.techniques[techniqueID]
        if shaderTechnique then
            local newIndex = #shaderTechnique.passes + 1
            shaderTechnique.passes[newIndex] = {}
            self.dt.regenerateNeeded = true
            return newIndex
        end
        return false
    end,

    setPassValue = function(self, techniqueID, passID, variable, value)
        local shaderTechnique = self.dt.shaderData.techniques[techniqueID]
        if shaderTechnique and shaderTechnique.passes then
            local pass = shaderTechnique.passes[passID]
            if pass then
                table.insert(pass, {variable, value})
                self.dt.regenerateNeeded = true
                return true
            end
        end
        return false
    end,

--[[
================================================================================
Render（作为独立树节点时：画出自己的 shader）
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end
        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h
        if w <= 0 or h <= 0 then return end

        local shader = self:getShader()
        if shader then
            local a = math.floor(getA(self.dt.color) * self.dt.cache.alpha)
            dxDrawImage(x, y, w, h, shader, 0, 0, 0, tocolor(255, 255, 255, a), self.dt.postGUI)
        end

    end,
}

--[[
================================================================================
注册为可绘制插件（对应老版 dgsCustomTexture["dgs-dxdynamicshader"]）

任何地方 dgsDrawImage(..., image = dgsDynamicShader 实例, ...) 都会走这里，
而不是把实例当纹理交给 dxDrawImage。签名见 core/functions/drawable.lua。
================================================================================
]]
local function drawDynamicShader(posX, posY, width, height, _, _, _, _, drawable, rotation, rotationX, rotationY, color, postGUI, isInRndTgt)
    local instance = dgsResolveDrawableInstance(drawable)
    if not instance then return end
    local shader = instance:getShader()
    if shader then
        dxDrawImage(posX, posY, width, height, shader, rotation, rotationX, rotationY, color, postGUI)
    end
end

dgsRegisterCustomTexture("dgs-dynamicshader", drawDynamicShader)
dgsRegisterCustomTexture("dgs-dxdynamicshader", drawDynamicShader)

-- 类型标记：声明本组件为插件（位于 plugin/ 目录）。
dgsRegisterType("dgs-dynamicshader", { plugin = true })
dgsRegisterType("dgs-dxdynamicshader", { plugin = true })

--[[
================================================================================
旧版全局函数（dgsCreateDynamicShader / dgsDynamicShaderSet... 等）
================================================================================
]]
local function dynamicShaderOf(handle, name)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance or not instance.dt.shaderData then
        error(dgsGenAsrt(handle, name, 1, "dgs-dxdynamicshader"), 3)
    end
    return instance
end

function dgsCreateDynamicShader()
    local instance = dgsDynamicShader()
    return instance.dt.element
end

function dgsDynamicShaderGenerate(dynamicShader)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderGenerate"):generate()
end

function dgsDynamicShaderSetMacro(dynamicShader, key, value)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderSetMacro"):setMacro(key, value)
end

function dgsDynamicShaderSetConstant(dynamicShader, theType, constant, value)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderSetConstant"):setConstant(theType, constant, value)
end

function dgsDynamicShaderSetClass(dynamicShader, classType, className, classData)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderSetClass"):setClass(classType, className, classData)
end

function dgsDynamicShaderAddTechnique(dynamicShader, techniqueName)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderAddTechnique"):addTechnique(techniqueName)
end

function dgsDynamicShaderRemoveTechnique(dynamicShader, techniqueName)
    local instance = dynamicShaderOf(dynamicShader, "dgsDynamicShaderRemoveTechnique")
    local id = instance:getTechniqueID(techniqueName)
    if id then
        table.remove(instance.dt.shaderData.techniques, id)
        return true
    end
    instance.dt.regenerateNeeded = true
    return nil
end

function dgsDynamicShaderSetFunction(dynamicShader, retType, functionName, args, functionBody, outputRegister)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderSetFunction"):setFunction(retType, functionName, args, functionBody, outputRegister)
end

function dgsDynamicShaderRemoveFunction(dynamicShader, functionName)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderRemoveFunction"):removeFunction(functionName)
end

function dgsDynamicShaderAddFunctionToMain(dynamicShader, functionName)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderAddFunctionToMain"):addFunctionToMain(functionName)
end

function dgsDynamicShaderRemoveFunctionFromMain(dynamicShader, functionName)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderRemoveFunctionFromMain"):removeFunctionFromMain(functionName)
end

function dgsDynamicShaderGetTechniqueID(dynamicShader, techniqueName)
    local instance = dynamicShaderOf(dynamicShader, "dgsDynamicShaderGetTechniqueID")
    local id = instance:getTechniqueID(techniqueName)
    instance.dt.regenerateNeeded = true
    return id or false
end

function dgsDynamicShaderAddPassToTechnique(dynamicShader, techniqueID)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderAddPassToTechnique"):addPassToTechnique(techniqueID)
end

function dgsDynamicShaderSetPassValue(dynamicShader, techniqueID, passID, variable, value)
    return dynamicShaderOf(dynamicShader, "dgsDynamicShaderSetPassValue"):setPassValue(techniqueID, passID, variable, value)
end

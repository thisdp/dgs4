# 53 - DynamicShader 插件蓝图

## 基本信息

- **插件名称**: DynamicShader (动态 Shader 构建器)
- **插件类型**: `dgs-dxdynamicshader`
- **源文件**: `plugin/dynamicShader.lua`
- **分类**: 渲染 / Shader 工具
- **实现方式**: 纯 Lua 动态生成 HLSL Shader 字符串，通过 `dxCreateShader` 编译

---

## 功能概述

DynamicShader 是一个高级 Shader 构建系统。它允许开发者用 Lua 代码以编程方式构建 HLSL Shader 管线的各个组件——宏定义、常量、结构体类、函数、Technique/Pass——而无需手动编写 .fx 文件。DynamicShader 将这些组件拼接成完整的 HLSL 源代码字符串，然后通过 `dxCreateShader` 编译为可用 Shader。

该插件还注册了一个 `dgsCustomTexture` 渲染器，使 DynamicShader 可以直接作为 `dgs-dximage` 的纹理使用。

---

## 创建函数

### dgsCreateDynamicShader

```lua
dgs-dxdynamicshader dgsCreateDynamicShader()
```

无参数，返回一个 `dgs-dxdynamicshader` 类型的插件元素。

**内部初始化**:
- `shaderData.macros = {}` — 宏定义表
- `shaderData.consts = {}` — 常量表
- `shaderData.classes = {}` — 结构体类表
- `shaderData.functions = {}` — 函数表
- `shaderData.techniques = {}` — 渲染技术表
- `shaderData.mainRenderFunction = nil` — 主渲染函数链
- `shaderData.regenerateNeeded = true` — 需要重新生成标记
- `shaderData.shader = false` — 编译后的 DX Shader 对象

---

## Setter 函数 (构建器)

### 宏定义

| 函数 | 参数 | 说明 |
|------|------|------|
| `dgsDynamicShaderSetMacro(dynamicShader, key, value)` | key: string, value: string | 添加/修改宏 `#define key value` |

### 常量

| 函数 | 参数 | 说明 |
|------|------|------|
| `dgsDynamicShaderSetConstant(dynamicShader, theType, constant, value)` | theType: string (如 `"float4"`), constant: string, value: string/number | 添加/修改常量声明 `type name = value;` |

### 结构体类

| 函数 | 参数 | 说明 |
|------|------|------|
| `dgsDynamicShaderSetClass(dynamicShader, classType, className, classData)` | classType: string (如 `"struct"`), className: string, classData: string | 添加/修改结构体定义 |

### Shader 函数

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsDynamicShaderSetFunction(dynamicShader, retType, functionName, args, functionBody, outputRegister)` | retType: string, functionName: string, args: string, functionBody: string, outputRegister: string/nil | boolean | 添加/修改函数，outputRegister 可选用于指定寄存器 |
| `dgsDynamicShaderRemoveFunction(dynamicShader, functionName)` | functionName: string | boolean | 删除函数 |

### 主渲染函数链

| 函数 | 参数 | 说明 |
|------|------|------|
| `dgsDynamicShaderAddFunctionToMain(dynamicShader, functionName)` | functionName: string | 将函数加入主渲染管线末尾，按序执行 |
| `dgsDynamicShaderRemoveFunctionFromMain(dynamicShader, functionName)` | functionName: string | 从主渲染管线中移除函数 |

### Technique / Pass 管理

| 函数 | 参数 | 返回值 | 说明 |
|------|------|--------|------|
| `dgsDynamicShaderAddTechnique(dynamicShader, techniqueName)` | techniqueName: string | number (techniqueID) / false | 创建新 Technique |
| `dgsDynamicShaderRemoveTechnique(dynamicShader, techniqueName)` | techniqueName: string | boolean | 删除 Technique |
| `dgsDynamicShaderGetTechniqueID(dynamicShader, techniqueName)` | techniqueName: string | number/nil | 按名称查找 Technique ID |
| `dgsDynamicShaderAddPassToTechnique(dynamicShader, techniqueID)` | techniqueID: number | number (passID) / false | 向 Technique 添加新 Pass |
| `dgsDynamicShaderSetPassValue(dynamicShader, techniqueID, passID, variable, value)` | techniqueID: number, passID: number, variable: string, value: string | boolean | 设置 Pass 内属性，如 `PixelShader = compile ps_2_0 Main()` |

所有 Setter 函数都会将 `regenerateNeeded` 设为 true，在下次渲染时触发重新编译。

---

## 代码生成 (`dgsDynamicShaderGenerate`)

该函数遍历 `shaderData` 的所有组件，按以下顺序拼接 HLSL 源代码：

```
1. //-----------Macros           →  #define key value
2. //-----------Constants        →  type name = value;
3. //-----------Classes          →  默认 PSInput/VSInput + 用户自定义结构体
4. //-----------Functions        →  type name(args):register{body};
5. //-----------Main Render Fn   →  float4 Main(PSInput PS):COLOR0{ PS = fn1(PS); PS = fn2(PS); return PS.Diffuse; }
6. //-----------Techniques       →  technique name { pass p0 { ... } }
```

**默认结构体** (自动包含):
```hlsl
struct PSInput {
    float4 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float2 PixPos : TEXCOORD1;
    float4 UvToView : TEXCOORD2;
    float4 Diffuse : COLOR0;
};

struct VSInput {
    float3 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float4 Diffuse : COLOR0;
};
```

---

## 渲染系统

### dgsCustomTexture 集成

DynamicShader 注册了 `dgsCustomTexture["dgs-dxdynamicshader"]` 函数，使得它可以作为 Image 元素的纹理源：

1. 检查 `regenerateNeeded`，若需要则:
   - 销毁旧的 DX Shader 对象
   - 调用 `dgsDynamicShaderGenerate` 生成 Shader 代码
   - 调用 `dxCreateShader` 编译
2. 若编译成功，调用 `__dxDrawImage` 使用生成的 Shader 进行渲染
3. 若编译失败，输出调试信息，图像不渲染

---

## 注册的属性 (dgsElementData)

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `asPlugin` | string | `"dgs-dxdynamicshader"` |
| `shaderData` | table | 包含 macros/consts/classes/functions/techniques/mainRenderFunction 的完整 Shader 构建数据 |
| `regenerateNeeded` | boolean | 标记上次生成后是否有修改，需要重新编译 |
| `shader` | element/false | 编译后的 DX Shader 对象，false 表示尚未编译 |

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `onDgsPluginCreate` | DynamicShader 创建时 |

---

## 依赖

- 无外部 .fx Shader 文件 (Shader 完全由 Lua 动态生成)
- 无 HTML 依赖

---

## 使用示例

```lua
-- 创建一个动态 Shader
local dyn = dgsCreateDynamicShader()

-- 定义宏
dgsDynamicShaderSetMacro(dyn, "PI", "3.14159265")

-- 定义常量
dgsDynamicShaderSetConstant(dyn, "float4", "myColor", "float4(1,0,0,1)")

-- 定义 Shader 函数
dgsDynamicShaderSetFunction(dyn, "PSInput", "redTint", "PSInput PS", [[
    PS.Diffuse.r = PS.TexCoord.x;
    return PS;
]])

-- 将函数加入主渲染管线
dgsDynamicShaderAddFunctionToMain(dyn, "redTint")

-- 创建一个 Technique
local techID = dgsDynamicShaderAddTechnique(dyn, "mainTech")

-- 添加一个 Pass
local passID = dgsDynamicShaderAddPassToTechnique(dyn, techID)

-- 设置 Pass 的 Pixel Shader
dgsDynamicShaderSetPassValue(dyn, techID, passID, "PixelShader", "compile ps_2_0 Main()")

-- 使用 DynamicShader 作为 Image 的纹理
local img = dgsCreateImage(100, 100, 200, 200, dyn, false)
```

---

## 注意事项

1. 每次修改 Shader 组件后，实际编译在下次渲染时触发（延迟编译）
2. Shader 编译错误只会输出调试信息，不会导致崩溃
3. 主渲染函数签名固定为 `float4 Main(PSInput PS):COLOR0`，且必须 `return PS.Diffuse`
4. Technique ID 和 Pass ID 是数字索引，从 1 开始
5. 查找 Technique 是按 `name` 字段匹配的
6. Technique 的 Pass 是从 0 开始编号的 (pass p0, p1, ...)
7. `dgsDynamicShaderRemoveTechnique` 存在一个 bug：第 157 行 `return newIndex` 应为 `return true`，当 Technique 不存在时返回了一个未定义的变量

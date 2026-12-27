--[[
================================================================================
DGS4 Effect3D - dgsCreateEffect3D
================================================================================

基于 shader 的 scrollpane 后处理插件。effect3d 是原生 shader element（dxCreateShader
返回），不是 DGS class 实例，所以保持【函数式 API】。

老版 effect3d 依赖两套新版尚未构建的底层，本移植只就位【API 层 + 状态层】，
渲染效果待底层补齐（见文件末尾 TODO 与 memory dgs4-port-gaps）：

  1. scrollpane 的 filter 后处理机制（渲染内容到 render target → 作为
     sourceTexture 喂 shader → 画 shader）。新版 scrollpane 是"直接绘制"架构，
     没有 render target，`scrollpane.dt.filter` 只是预留数据、尚未被 render 消费。
  2. onDgsElementRender 事件触发。新版 dgsRenderElement（main.lua）递归画到屏幕，
     没有在 render 前后 triggerEvent("onDgsElementRender")，所以鼠标驱动的 3D 变换
     （dgsEffect3DMouseMoveCheck）暂时挂不上。

老版 effect3D.lua 有 4 处 bug，此处一并修正：
  1. SetRotationFactor/GetRotationFactor/SetAlwaysEnabled/GetAlwaysEnabled 用未定义的
     rectShader（应为 effect3d）—— 复制粘贴残留
  2. `not(dgsGetPluginType(effect3d) == "dgs-dxeffect3d")` —— not 优先级高于 ==，恒 false
  3. `not(dgsGetType(scrollpane) == "dgs-dxscrollpane")` —— 同上
  4. dgsEffect3DRemoveFromScrollPane 在 if 块外 dgsSetData(sp, ...)，sp 可能为 nil

状态用 module 级弱表（shader element → 状态表），shader 销毁后自动清理。
================================================================================
]]

local effect3DShader = [[
texture sourceTexture;
technique effect3D {
	pass p0 {
		Texture[0] = sourceTexture;
	}
}
]]

-- shader element → { rotFactor, alwaysEnable, applyToScrollPane }
local dgsEffect3DState = setmetatable({}, {__mode = "k"})

-- @dgsLazy 首次调用 dgsCreateEffect3D 才加载
function dgsCreateEffect3D(rotFactor)
    local effect3d = dxCreateShader(effect3DShader)
    if not effect3d then return false end
    dgsEffect3DState[effect3d] = {
        rotFactor = rotFactor or 2,
        alwaysEnable = false,
        applyToScrollPane = nil,
    }
    return effect3d
end

function dgsEffect3DApplyToScrollPane(effect3d, scrollpane)
    if not dgsEffect3DState[effect3d] then
        error(dgsGenAsrt(effect3d, "dgsEffect3DApplyToScrollPane", 1, "plugin dgs-effect3d"))
    end
    if dgsGetType(scrollpane) ~= "dgs-scrollpane" then
        error(dgsGenAsrt(scrollpane, "dgsEffect3DApplyToScrollPane", 2, "dgs-scrollpane"))
    end

    dgsEffect3DRemoveFromScrollPane(effect3d)

    dgsEffect3DState[effect3d].applyToScrollPane = scrollpane
    -- filter 数据预留：{shader, rotX, rotY, ...}。render 消费待 scrollpane filter 底层
    scrollpane.dt.filter = {effect3d, 0, 0, 0, 0, 0}
    scrollpane.dt.enableFullEnterLeaveCheck = true
    scrollpane.dt.renderEventCall = true

    -- TODO(底层缺口): onDgsElementRender 触发缺失，鼠标 3D 变换暂不注册。
    -- 老版：addEventHandler("onDgsElementRender", scrollpane, dgsEffect3DMouseMoveCheck, true)
    return true
end

-- 鼠标驱动的 3D 变换（依赖 onDgsElementRender 触发 + dgsIsMouseWithinGUI 等，
-- 这些底层就位后再接上）。保留函数体作参考实现。
function dgsEffect3DMouseMoveCheck()
    local sp = source
    local filter = sp and sp.dt and sp.dt.filter
    if not filter or not dgsEffect3DState[filter[1]] then
        return false
    end
    local effect3d = filter[1]
    local state = dgsEffect3DState[effect3d]
    if not isCursorShowing() then return false end

    -- 新版缺 dgsIsMouseWithinGUI / dgsGetCursorPosition 的等价判定，先占位：
    -- 实际接入时用 sp 的 hit 状态 + 光标绝对坐标换算 rotFactor。
    if state.alwaysEnable then
        -- TODO: 计算 dx/dy 并写回 filter[2]/filter[3]
    end
    return false
end

function dgsEffect3DSetRotationFactor(effect3d, rotFactor)
    if not dgsEffect3DState[effect3d] then
        error(dgsGenAsrt(effect3d, "dgsEffect3DSetRotationFactor", 1, "plugin dgs-effect3d"))
    end
    assert(type(rotFactor) == "number", "Bad argument @dgsEffect3DSetRotationFactor at argument 2, expect number got " .. type(rotFactor))
    dgsEffect3DState[effect3d].rotFactor = rotFactor
    return true
end

function dgsEffect3DGetRotationFactor(effect3d)
    if not dgsEffect3DState[effect3d] then
        error(dgsGenAsrt(effect3d, "dgsEffect3DGetRotationFactor", 1, "plugin dgs-effect3d"))
    end
    return dgsEffect3DState[effect3d].rotFactor
end

function dgsEffect3DSetAlwaysEnabled(effect3d, state)
    if not dgsEffect3DState[effect3d] then
        error(dgsGenAsrt(effect3d, "dgsEffect3DSetAlwaysEnabled", 1, "plugin dgs-effect3d"))
    end
    assert(type(state) == "boolean", "Bad argument @dgsEffect3DSetAlwaysEnabled at argument 2, expect boolean got " .. type(state))
    dgsEffect3DState[effect3d].alwaysEnable = state
    return true
end

function dgsEffect3DGetAlwaysEnabled(effect3d)
    if not dgsEffect3DState[effect3d] then
        error(dgsGenAsrt(effect3d, "dgsEffect3DGetAlwaysEnabled", 1, "plugin dgs-effect3d"))
    end
    return dgsEffect3DState[effect3d].alwaysEnable
end

-- 接受 effect3d shader 或 scrollpane，从 scrollpane 移除 filter。
function dgsEffect3DRemoveFromScrollPane(effect3d)
    local state = dgsEffect3DState[effect3d]
    if state then
        local sp = state.applyToScrollPane
        if sp and dgsGetType(sp) == "dgs-scrollpane" then
            sp.dt.renderEventCall = false
            sp.dt.filter = nil
        end
        state.applyToScrollPane = nil
        return true
    elseif dgsGetType(effect3d) == "dgs-scrollpane" then
        local sp = effect3d
        local filter = sp.dt.filter
        if filter and dgsEffect3DState[filter[1]] then
            dgsEffect3DState[filter[1]].applyToScrollPane = nil
        end
        sp.dt.renderEventCall = false
        sp.dt.filter = nil
        return true
    end
    return false
end

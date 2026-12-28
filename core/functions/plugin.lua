--[[
================================================================================
DGS4 Plugin Runtime - 旧版插件运行时
================================================================================

老版 dgs 的插件机制在新版被拆散到两个文件里，但"插件实例的全局注册表 +
创建/销毁通知"这一层始终没人接上：

  - dgsIsPluginType(typeName)  → property.lua（类型描述符 plugin = true）
  - dgsGetPluginType(mixed)    → drawable.lua（dt.asPlugin，否则回退类型名）

这个文件把两者重新拼起来，恢复老版第三方插件依赖的接口：

  dgsPluginTable[pluginType] = { instance, instance, ... }

登记与清理都靠【钩子】而非事件监听完成：
  - 插件创建 → classlib 工厂函数在 return 前调 dgsRegisterPlugin
  - 插件销毁 → dgsElement.destroy 在销毁 MTA Element 前调 dgsUnregisterPlugin

第三方可以用两种方式接入：
  1. 直接读 dgsPluginTable["dgs-circle"] 遍历同类型插件实例；
  2. addEventHandler("onDgsPluginCreate", root, function(theResource) ... end)
     监听新插件诞生。注意 MTA 语义：handler 第一个参数是额外参数（这里即
     创建者 sourceResource），事件源要经【全局变量 source】取回 —— 它是插件
     的 MTA Element，需 dgsResolveInstance 换回实例。老版 manager.lua 同理。

为什么不复刻老版"核心监听自己触发的事件"：老版 manager.lua 里 onDgsPluginCreate
和 onDgsDestroy 是两段分离的逻辑，靠全局事件串起来，注册表状态容易在事件
错过时失真。这里把登记/清理做成显式钩子，事件只作为【广播】保留。
]]

dgsPluginTable = dgsPluginTable or {}

-- 类库在构造完一个元素后调用。核心元素（包括内部子元素）都发 onDgsCreate，和
-- DGS3 的 onDGSElementCreate 一样；插件元素和 DGS3 一样不发 Create（改发
-- onDgsPluginCreate）。兼容创建期间先排进 queue，由 compat/create.lua 在外层元素
-- 发 Create 之前统一发，顺序和 DGS3 一样。
function dgsElementConstructed(instance)
    local dt = instance and instance.dt
    if not dt or instance.noLifeEvents or not isElement(dt.element) then return end
    if dt.asPlugin or (dgsIsPluginType and dgsIsPluginType(dt.type)) then return end
    local queue = gDGSCompatCreateQueue
    if queue then
        queue[#queue + 1] = instance
        return
    end
    triggerEvent("onDgsCreate", dt.element, sourceResource or resource)
end

-- 把插件实例登记进 dgsPluginTable，并广播 onDgsPluginCreate。
-- 由 classlib 工厂函数在构造完成后调用；第三方也可手动调用。
function dgsRegisterPlugin(handle)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance or not instance.dt then return false end

    -- 防御：只登记真正的插件类型，避免误把核心元素塞进注册表
    if dgsIsPluginType and not dgsIsPluginType(instance.dt.type) then
        return false
    end

    local pluginType = dgsGetPluginType(instance)
    if not pluginType then return false end

    local list = dgsPluginTable[pluginType]
    if not list then
        list = {}
        dgsPluginTable[pluginType] = list
    end
    if not table.find(list, instance) then
        table.insert(list, instance)
    end

    -- 老版所有 DGS 元素都 setElementParent 到 resourceRoot/父元素，事件因此能
    -- 传播到 resourceRoot。新版 MTA element 是 orphan（绘制用 strict 解析，不依赖
    -- MTA 层级），事件触发到 orphan 不会向上传播，第三方用 root/resourceRoot 监听
    -- onDgsPluginCreate 就收不到。这里把插件 element 平铺挂到 resourceRoot，恢复
    -- 老版的事件传播语义（strict 绘制 dgsResolveInstanceStrict 不上溯，不受影响）。
    if isElement(instance.dt.element) and resourceRoot then
        setElementParent(instance.dt.element, resourceRoot)
    end

    -- sourceResource 作为额外参数透传，让监听器拿到"谁创建了它"
    dgsTriggerEvent("onDgsPluginCreate", instance, sourceResource)
    return true
end

-- 把插件实例从 dgsPluginTable 移除。
-- 由 dgsElement.destroy 在销毁前调用；也可被第三方手动调用。
function dgsUnregisterPlugin(handle)
    local instance = dgsResolveInstanceStrict(handle)
    if not instance or not instance.dt then return false end

    local pluginType = dgsGetPluginType(instance)
    if pluginType and dgsPluginTable[pluginType] then
        local id = table.find(dgsPluginTable[pluginType], instance)
        if id then
            table.remove(dgsPluginTable[pluginType], id)
        end
    end
    return true
end

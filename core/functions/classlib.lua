--[[
================================================================================
DGS4 Class Library - 面向对象编程支持
================================================================================

设计理念：
  - 支持单继承和多继承
  - 自动处理初始化函数
  - 支持方法覆盖和调用父类方法
  - 性能优化：避免不必要的table查询
]]

local getmetatable = getmetatable
local setmetatable = setmetatable
local tostring = tostring
local tonumber = tonumber
local setfenv = setfenv
local rawget = rawget
local rawset = rawset

-- ==================== 类定义系统 ====================

--[[
继承图的自动采集。

class() 本来就知道每个类的父类是谁 —— 把这些信息记下来，属性/类型系统
（core/functions/property.lua）就能直接读，不再要求"OOP 层声明一次父类、
类型系统再声明一次"两份人工同步。老版 DGS 正是栽在这上面：classlib 的
dgsRoot→dgsBasic→dgs2D→具体类 与底层 tag 系统是两套独立层级，靠人肉对齐。

  gDGSClassNames   类表 → 类名        （把 extends 里的"类表引用"还原成名字）
  gDGSClassParents 类名 → {父类名,…}  （没有父类的根类记为空表）
]]
gDGSClassNames = gDGSClassNames or {}
gDGSClassParents = gDGSClassParents or {}

-- 创建类
function class(name)
    return function(definition)
        local newClassTable = {}

        -- 记录继承图。必须在这里做 —— 下面的第三步会把 definition.extends 置 nil，
        -- 那之后就再也拿不到父类信息了。
        gDGSClassNames[newClassTable] = name
        local parentNames = {}
        if type(definition.extends) == "table" then
            for _, parentClass in pairs(definition.extends) do
                local parentName = gDGSClassNames[parentClass]
                if parentName then parentNames[#parentNames + 1] = parentName end
            end
        end
        gDGSClassParents[name] = parentNames

        -- 第一步：继承父类方法
        if definition.extends then
            local extends = definition.extends
            if type(extends) == "table" then
                -- 支持多继承：{parentClass1, parentClass2, ...}
                if extends[1] then
                    for i, parentClass in ipairs(extends) do
                        if type(parentClass) == "table" then
                            for methodName, method in pairs(parentClass) do
                                newClassTable[methodName] = method
                            end
                        end
                    end
                else
                    -- 单个父类 {parentClass}
                    for methodName, method in pairs(extends) do
                        newClassTable[methodName] = method
                    end
                end
            end
        end
        
        -- 第二步：添加本类定义，覆盖继承的方法
        definition.extends = nil
        for methodName, method in pairs(definition) do
            newClassTable[methodName] = method
        end
        
        -- 第三步：创建类的元表，使其可被调用来创建实例
        --
        -- 实例的元表【每个类只建一次】并复用。
        -- 旧写法是 setmetatable(newInstance, {__index = newClassTable}) ——
        -- 每个实例都新建一张 {__index=…} 表。对 1000 个元素就是 1000 张
        -- 多余的哈希表（每张 ~40B 表头 + 1 个槽），纯内存浪费；LuaJIT 也
        -- 没法把"元表形状"当成常量来优化。
        local instanceMetatable = { __index = newClassTable }

        _G[name] = setmetatable(newClassTable, {
            __call = function(self, ...)
                local newInstance = setmetatable({}, instanceMetatable)
                -- 调用初始化函数（同名：class的名字）
                if self[name] then
                    self[name](newInstance, ...)
                end
                -- 插件运行时钩子：构造完成后若类型是插件则登记。
                -- 延迟查找全局（classlib 在引导层最先执行，dgsRegisterPlugin 要等 L1 才加载）
                if newInstance.dt and newInstance.dt.type and dgsIsPluginType and dgsRegisterPlugin and dgsIsPluginType(newInstance.dt.type) then
                    dgsRegisterPlugin(newInstance)
                end
                -- onDgsCreate 在构造完成后发（内部子元素也会发，和 DGS3 的 onDGSElementCreate 一样）
                if dgsElementConstructed then dgsElementConstructed(newInstance) end
                return newInstance
            end,
            __index = {
                -- 添加静态方法（类方法）
                new = function(self, ...)
                    local newInstance = setmetatable({}, instanceMetatable)
                    if self[name] then
                        self[name](newInstance, ...)
                    end
                    -- 插件运行时钩子：与 __call 保持一致
                    if newInstance.dt and newInstance.dt.type and dgsIsPluginType and dgsRegisterPlugin and dgsIsPluginType(newInstance.dt.type) then
                        dgsRegisterPlugin(newInstance)
                    end
                    if dgsElementConstructed then dgsElementConstructed(newInstance) end
                    return newInstance
                end,
                -- 获取类名
                getClassName = function(self)
                    return name
                end,
                -- 检查是否是某个类的实例
                isInstance = function(self, value)
                    return getmetatable(value) and getmetatable(value).__index == newClassTable
                end
            }
        })
    end
end

-- ==================== 工具函数 ====================

-- 获取对象所属的类（类表, 类名）
-- 实例的元表是每个类共享的，__index 直接指向类表 —— 一次查表即可，
-- 不需要遍历 _G 去反查（旧实现的比较对象是静态方法表，永远不相等）。
function getClass(instance)
    if not instance then return nil end
    local mt = getmetatable(instance)
    if not mt then return nil end
    local klass = mt.__index
    if type(klass) ~= "table" then return nil end
    return klass, gDGSClassNames[klass]
end

-- 检查对象是否为某个类的实例
function instanceof(instance, className)
    if not instance or not className then return false end
    local klass = _G[className]
    if not klass then return false end
    local mt = getmetatable(instance)
    return mt ~= nil and mt.__index == klass
end

-- 调用父类方法（支持方法链）
function super(instance, parentName, methodName, ...)
    if not instance or not parentName or not methodName then return nil end
    local parent = _G[parentName]
    if parent and parent[methodName] then
        return parent[methodName](instance, ...)
    end
    return nil
end

-- ==================== 实用工具 ====================

-- 复制表（浅拷贝）
function tableCopy(t)
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = v
    end
    return copy
end

-- 合并表
function tableMerge(target, source)
    for k, v in pairs(source) do
        if target[k] == nil then
            target[k] = v
        end
    end
    return target
end
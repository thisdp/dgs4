--[[
================================================================================
DGS4 基础元素类 - 所有元素的基类
================================================================================

设计理念：
  1. 统一 MTA Element 创建：每个元素都创建一个 MTA Element，避免按需创建的复杂性
  2. 分层缓存：使用 dt 表存储数据，cache 表存储计算结果
  3. 脏标记系统：最小化重复计算，实现"无操作无开销"
  4. 关键数据结构：
      - uid: 全局唯一ID
      - type: 元素类型
      - valid: 是否有效（未被销毁）
      - element: 关联的 MTA Element
     - dt: 数据表（包含可见性、位置、大小等）
     - parent/children: 父子关系

]]

--[[
核心概念：
  Instance（实例）：一个简单的表，具有：
    - Metatable：__index 指向类方法表
    - 数据：dt.uid, dt.type, dt.valid, dt.element
    - 属性：self.dt (数据), self.parent, self.children
    
  关键设计决策：
    - 统一创建 MTA Element：每个实例都创建，避免复杂的按需创建逻辑
    - 高效的父子树：parent/children 直接引用，避免二次查询
    - 脏标记级联：修改属性时，递归标记所有子孙为"脏"
]]

-- 全局数据表
gElements = {}

-- 创建基础 dt 表
local function createDtTable(instance)
    local dt = {
        -- 元数据：元素标识信息
        uid = gDGSElementIndexCounter,
        type = "dgs-instance",
        valid = true,
        element = nil,
        
        -- 状态标志
        isDirty = true,
        visible = true,
        enabled = true,

        -- 是否【故意不接入渲染树】。
        -- 绝大多数元素是树节点（root 或某元素的子元素）；但文本分段、文本渲染器
        -- 这类"被别的元素持有的绘制器"本来就没有 parent。默认 false = 应该进树，
        -- 于是 dgsGetOrphanElements 能用它把"漏接进树的元素"和"正常的辅助对象"分开。
        detached = false,
        
        -- 管理污染元素的列表
        destructionList = nil,

        -- 属性系统：只存"被 dgsSetProperty 显式设置过"的值。
        -- 默认值不在这里 —— 它们由类型 schema 提供（core/functions/property.lua）。
        -- 这正是老版本做不到的地方：那时默认值散落在创建函数、styleManager、
        -- dgsApplyGeneralProperties 三处，且"实例值"和"默认值"混在同一张表里，
        -- 无法回答"类型 X 的属性 Y 默认值是多少"。分开存之后：
        --   dt.props[名] 有值 → 用户设过
        --   没有              → 走 schema 默认值，且默认值可程序化查询
        props = {},
        
        -- 创建者资源：sourceResource 由导出包装器设置；否则就是 DGS 自己
        resource = (function()
            local creator = sourceResource or resource
            local selfRes = resource
            local name = creator and getResourceName and getResourceName(creator) or "?"
            if name == "?" then return "dgs" end
            if selfRes and name == getResourceName(selfRes) then return "dgs" end
            return name
        end)(),

        -- 缓存（存储计算结果，不直接修改）
        cache = {
            visible = true,
            enabled = true,
            alpha = 1,
            isDirty = true
        }
    }
    return dt
end

class "dgsElement" {
--[[
================================================================================
基础初始化和属性管理
================================================================================
]]

    -- element：已经有现成的 MTA 元素时用它（浏览器），不写就新建一个
    dgsElement = function(self, instanceType, element)
        -- 初始化数据表
        self.dt = createDtTable(self)

        -- 生成全局唯一ID
        self.dt.uid = gDGSElementIndexCounter
        -- This counter can be used till end of the universe, but we will reset it to prevent overflow
        gDGSElementIndexCounter = (gDGSElementIndexCounter + 1) % dgsMaxDoubleInteger
        
        -- 设置实例类型
        self.dt.type = instanceType or "dgs-element"
        
        -- 标记为有效（未销毁）
        self.dt.valid = true
        
        -- 统一创建 MTA Element
        -- 优势：代码简洁、行为一致、利用MTA原生事件系统
        self.dt.element = element or createElement(dgsLegacyTypeName(self.dt.type))

        -- 建立 MTA Element -> 实例 的反查（旧版 API 与事件回调依赖它）
        gElementsByMTAElement[self.dt.element] = self

        -- 是谁创建的：那个资源停止时，这个元素要跟着销毁
        dgsBindToResource(self, sourceResource or resource)

        -- 初始化销毁列表（用于管理附属对象）
        self.dt.destructionList = nil
        
        -- 初始化父子关系
        self.parent = nil
        self.children = nil
        
        -- 初始化自定义渲染函数（可选，用于重载默认渲染器）
        --
        -- 默认【不建表】：99% 的元素没有任何渲染注入，为一个空表付 264B/元素
        -- （实测：1000 元素 ≈ 258KB）不值得。第一次 setCustom*Render 时才创建，
        -- main.lua 里 `local cr = element.customRenderers` 对 nil 本来就是安全的。
        self.customRenderers = nil
        
        -- 添加到全局元素表
        gElements[self.dt.uid] = self
        
        return self
    end,
    
--[[
================================================================================
生命周期管理：销毁和有效性检查
================================================================================
]]

    destroy = function(self)
        local dt = self.dt
        -- 1. 防止重复销毁
        if not dt.valid then return false end
        if isElement(dt.element) and not self.noLifeEvents then
            -- 和 DGS3 一样，销毁前先失去焦点、离开鼠标：靠这两个事件收起提示的脚本才收得到
            local state = gElementState
            if state.focused then dgsBlurInside(self) end
            if state.hovered == self then
                state.hovered = nil
                dgsTriggerEvent("onDgsMouseLeave", self)
            end
            if not dt.valid then return false end
            dgsTriggerEvent("onDgsDestroy", self)
        end
        if not dt.valid then return false end      -- 事件里又销毁了一次
        dt.valid = false
        dgsForgetElement(self)
        
        -- 2. 从全局元素表中移除
        gElements[dt.uid] = nil
        
        -- 3. 从根元素列表中清除
        if not self.parent then
            dgsRemoveRootElement(self)
        end

        -- 4. 从父元素的子列表中移除
        if self.parent and self.parent.children then
            local childIdx = table.find(self.parent.children, self)
            if childIdx then
                table.remove(self.parent.children, childIdx)
                if self.parent.dt.valid and self.parent.onChildRemoved then self.parent:onChildRemoved(self) end
            end
        end

        -- 5. 递归销毁所有子元素
        if self.children then
            for i = #self.children, 1, -1 do
                self.children[i]:destroy()
            end
        end

        -- 6. 销毁待销毁列表中的元素
        if dt.destructionList then
            for _, instance in ipairs(dt.destructionList) do
                if instance and instance:isValid() then
                    instance:destroy()
                end
            end
        end

        -- 跟着这个元素一起销毁的贴图、着色器、声音等（dgsAttachToAutoDestroy）
        local autoDestroyList = dt.autoDestroyList
        if autoDestroyList then
            for _, item in pairs(autoDestroyList) do
                if isElement(item) then destroyElement(item) end
            end
        end

        -- 6.5 插件运行时清理：从 dgsPluginTable 移除（若插件系统已加载）。
        -- 必须在第 7 步之前 —— dgsGetPluginType 走反查表，此刻表还没清。
        if dgsUnregisterPlugin then
            dgsUnregisterPlugin(self)
        end

        -- 7. 销毁 MTA Element
        local handle = dt.element
        if handle then
            gElementsByMTAElement[handle] = nil
            if not dt.nativeDestroying and isElement(handle) then destroyElement(handle) end
        end

        return true
    end,

    -- 从任意句柄取回 DGS 实例：实例本身 / MTA Element / 其子元素，都能解析
    getInstance = function(self)
        return self
    end,

    isValid = function(self)
        return self.dt.valid
    end,

    addToDestructionList = function(self, instance)
        if not instance then return false end
        if not self.dt.destructionList then
            self.dt.destructionList = {}
        end
        table.insert(self.dt.destructionList, instance)
        return true
    end,

    removeFromDestructionList = function(self, instance)
        if not instance or not self.dt.destructionList then return false end
        local idx = table.find(self.dt.destructionList, instance)
        if idx then
            table.remove(self.dt.destructionList, idx)
            return true
        end
        return false
    end,

--[[
================================================================================
MTA Element 访问接口
================================================================================
]]

    getMTAElement = function(self)
        return self.dt.element
    end,

--[[
================================================================================
父子关系管理
================================================================================
]]

    setParent = function(self, parent)
        -- 检查有效性
        if not self:isValid() then return false end
        if parent and not parent:isValid() then return false end
        
        -- 如果父元素改变，标记为脏
        if self.parent ~= parent then
            self:markDirty()
        end
        
        -- 从旧父元素的子列表中移除
        gTreeChanged = true
        if not self.parent then dgsRemoveRootElement(self) end
        if self.parent and self.parent.children then
            local oldChildIdx = table.find(self.parent.children, self)
            if oldChildIdx then
                table.remove(self.parent.children, oldChildIdx)
            end
            if self.parent.onChildRemoved then self.parent:onChildRemoved(self) end
        end
        
        -- 设置新父元素
        self.parent = parent
        
        -- 添加到新父元素的子列表
        if parent then
            if not parent.children then
                parent.children = {}
            end
            table.insert(parent.children, self)
            if parent.onChildAdded then parent:onChildAdded(self) end
        else
            -- 添加为根元素
            dgsAddRootElement(self)
        end

        -- MTA 元素的父子关系保持一致：事件会沿着它往上冒泡，
        -- 于是在面板上挂一个 onDgsMouseClickUp，就能收到里面所有按钮的点击（source 是按钮）。
        setElementParent(self.dt.element, parent and parent.dt.element or resourceRoot)
        
        return true
    end,

    getParent = function(self)
        return self.parent
    end,

    getChildren = function(self)
        return self.children or {}
    end,

    addChild = function(self, child)
        if not child or not child:isValid() then return false end
        return child:setParent(self)
    end,

--[[
================================================================================
脏标记系统：级联标记、更新管理
================================================================================
]]

    -- 标记此元素为"脏"（会自动级联更新子元素）
    -- 注意：不递归标记子元素，因为在更新时会级联更新它们
    markDirty = function(self)
        if not self.dt.valid then return end
        
        -- 调用全局脏标记函数
        dgsMarkElementAsDirty(self)
        local parent = self.parent
        if parent and parent.onChildDirty then parent:onChildDirty(self) end      -- 布局容器要重新排
    end,

    -- 只有外观变了（颜色、文字、图片），位置和大小没变：不用重新布局
    markPaint = function(self)
        if self.dt.valid then dgsMarkElementPaint(self) end
    end,



--[[
================================================================================
自定义渲染函数设置
================================================================================
]]

    setCustomPreRender = function(self, func)
        if not self:isValid() then return false end
        if func and type(func) == "function" then
            local cr = self.customRenderers
            if not cr then cr = {}; self.customRenderers = cr end
            cr.preRender = func
            return true
        elseif func == nil then
            if self.customRenderers then self.customRenderers.preRender = nil end
            return true
        end
        return false
    end,

    setCustomRender = function(self, func)
        if not self:isValid() then return false end
        if func and type(func) == "function" then
            local cr = self.customRenderers
            if not cr then cr = {}; self.customRenderers = cr end
            cr.render = func
            return true
        elseif func == nil then
            if self.customRenderers then self.customRenderers.render = nil end
            return true
        end
        return false
    end,

    setCustomPostRender = function(self, func)
        if not self:isValid() then return false end
        if func and type(func) == "function" then
            local cr = self.customRenderers
            if not cr then cr = {}; self.customRenderers = cr end
            cr.postRender = func
            return true
        elseif func == nil then
            if self.customRenderers then self.customRenderers.postRender = nil end
            return true
        end
        return false
    end,

    getCustomPreRender = function(self)
        local cr = self.customRenderers
        return cr and cr.preRender or nil
    end,

    getCustomRender = function(self)
        local cr = self.customRenderers
        return cr and cr.render or nil
    end,

    getCustomPostRender = function(self)
        local cr = self.customRenderers
        return cr and cr.postRender or nil
    end,

    -- 虚方法：由子类实现的更新逻辑
    update = function(self)
        -- 基础实现：更新可见性缓存
        self.dt.cache.visible = self:isVisible()
        self.dt.isDirty = false
    end,

--[[
================================================================================
可视性和隐藏管理
================================================================================
]]

    setVisible = function(self, visible)
        if self.dt.visible ~= visible then
            self.dt.visible = visible
            gTreeChanged = true
            self:markDirty()
            if not visible then dgsBlurInside(self) end
        end
    end,

    -- 停用的元素（和它里面的元素）不响应鼠标，点击会落到它下面的元素上
    setEnabled = function(self, enabled)
        enabled = enabled and true or false
        if self.dt.enabled ~= enabled then
            self.dt.enabled = enabled
            gHoverStale = true
            self:markDirty()
        end
    end,

    getEnabled = function(self)
        return self.dt.enabled
    end,

    getVisible = function(self)
        return self.dt.visible
    end,

    isVisible = function(self)
        -- 检查此元素和所有父元素都可见
        local current = self
        while current do
            if not current.dt.visible then
                return false
            end
            current = current.parent
        end
        return true
    end,

--[[
================================================================================
位置和大小管理
================================================================================
]]



--[[
================================================================================
虚方法：由子类实现
================================================================================
]]

    render = function(self)
        -- 虚方法，子类应重写
    end,

--[[
================================================================================
事件系统：使用 MTA 原生事件
================================================================================
]]

    -- MTA 签名：addEventHandler(eventName, attachedTo, handlerFunction, propagated, priority)
    -- 第 4 个参数是 propagated(布尔)，不是 priority —— 写成 priority 会让元素
    -- 接收别的元素传播过来的同名事件。这里固定 false。
    addEventListener = function(self, eventName, handler, priority)
        if type(eventName) ~= "string" or type(handler) ~= "function" then
            return false
        end
        return addEventHandler(eventName, self.dt.element, handler, false, priority or "normal")
    end,

    removeEventListener = function(self, eventName, handler)
        if type(eventName) ~= "string" or type(handler) ~= "function" then
            return false
        end
        return removeEventHandler(eventName, self.dt.element, handler)
    end,

    -- 触发事件。事件名必须在 utils/events.lua 的 DGSEvents 里注册过，
    -- 否则 MTA 会静默返回 false（这是"事件系统整体不工作"的常见原因）。
    triggerEvent = function(self, eventName, ...)
        if type(eventName) ~= "string" then
            return false
        end
        return triggerEvent(eventName, self.dt.element, ...)
    end,

    -- 旧版 API 兼容
    dgsAddEventHandler = function(self, eventName, handler)
        return self:addEventListener(eventName, handler)
    end,

    dgsRemoveEventHandler = function(self, eventName, handler)
        return self:removeEventListener(eventName, handler)
    end,

--[[
================================================================================
属性系统（薄封装，真正的实现在 core/functions/property.lua）

为什么不在这里直接实现：属性的读写要能作用于"任何 DGS 句柄"
（实例 / MTA Element），这是模块级函数（dgsGetProperty(el, "color")）的用法；
而 here 的方法形式是给"我确定手上就是实例"的场景用的语法糖。
两者共用同一条管线，不存在两套行为。
================================================================================
]]

    setProperty = function(self, propName, ...)
        return dgsSetProperty(self, propName, ...)
    end,

    getProperty = function(self, propName)
        return dgsGetProperty(self, propName)
    end,

    hasProperty = function(self, propName)
        return dgsHasProperty(self, propName)
    end,

    getProperties = function(self, includeInternal)
        return dgsDumpProperty(self, includeInternal)
    end,

    -- 这个实例是不是某个类型（沿继承链判断，不是字符串相等）
    isTypeOf = function(self, baseTypeName)
        return dgsIsTypeOf(self.dt.type, baseTypeName)
    end,

    -- 这个实例是不是插件（核心 vs 插件的运行时区分）
    isPlugin = function(self)
        return dgsIsPluginType(self.dt.type)
    end,

    -- 该实例所属类型的属性 schema 里声明的默认值
    getPropertyDefault = function(self, propName)
        return dgsGetPropertyDefault(self.dt.type, propName, self)
    end,
}

--[[
================================================================================
类型 schema：dgs-element（所有元素的根类型）

放在类定义【同一个文件】里是刻意的：老版本把属性登记放在一个中央文件，
每加一个类型都要改中央文件，且"类型定义"与"属性声明"隔了几百行，
两边漂移了没人知道。schema 与类定义同处一文件，改一个类型只动一个文件。
================================================================================
]]
dgsRegisterProperties("dgs-element", {
    -- 标识类属性：只读。它们反映实例的真实状态，不允许从外部改写。
    uid   = { type = "number",  readOnly = true },
    type  = { type = "string",  readOnly = true },
    valid = { type = "boolean", readOnly = true },

    -- visible 不写 dt.props —— 它由元素自己的 dt.visible 持有，
    -- onSet 只做转发（setVisible 里带缓存失效逻辑，绕过它会让脏标记失效）。
    visible = {
        type = "boolean",
        default = true,
        onSet = function(instance, value) instance:setVisible(value and true or false) end,
        onGet = function(instance) return instance.dt.visible end,
    },

    enabled = {
        type = "boolean", default = true,
        onSet = function(instance, value) instance:setEnabled(value) end,
        onGet = function(instance) return instance.dt.enabled end,
    },

    -- 故意不接入渲染树的辅助对象（文本分段 / 文本渲染器）。
    -- internal = true：它是内部约定，不该出现在公共属性枚举里。
    detached = { type = "boolean", default = false, internal = true },
})

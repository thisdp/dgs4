# DGS4 分阶段编程计划

## 📋 总体架构

```
DGS4 实现流程
└── 第一阶段：核心基础（数据结构 + 初始化）
    ├── GUI树与元素基类
    ├── 脏标记系统
    └── 基础生命周期
    
└── 第二阶段：渲染系统（深度优先遍历）
    ├── 递归渲染函数
    ├── 旋转与坐标变换
    └── 基础缓存机制
    
└── 第三阶段：事件系统（坐标分发）
    ├── Hit测试 (isHit)
    ├── 事件分发器
    └── 焦点管理
    
└── 第四阶段：样式系统（CSS-like引擎）
    ├── 样式解析与计算
    ├── 选择器匹配
    └── 伪类状态
    
└── 第五阶段：Shader系统（效果组合）
    ├── 模块化效果定义
    ├── 动态Shader生成
    └── Pass拆分机制
    
└── 第六阶段：兼容层与导出（旧API支持）
    ├── API适配器
    ├── 属性映射
    └── 元素创建包装
```

---

## 🎯 第一阶段：核心基础层（1-2周）

**目标**：建立稳固的数据结构基础，确保所有元素可以被创建、管理和销毁

### 任务 1.1：GUI树架构实现
- 实现 `gRenderRoots` 表（顶级元素列表）
- 实现 `dgsElement.lua` 基类
  - `parent`, `children` 属性
  - 添加/移除子元素方法
  - 生成唯一UID
- 实现MTA Element的创建与关联

### 任务 1.2：脏标记系统
- 实现 `dt.isDirty` 标志
- 实现 `dt.cache` 表结构
- 实现级联标记算法（元素改变 → 所有子孙标脏）
- 实现 `gDirtyList` 脏元素收集

### 任务 1.3：维度与坐标系统
- 实现 `dt.position` 和 `dt.size`（相对坐标）
- 实现 `dt.absPosition` 和 `dt.absSize`（绝对坐标）
- 实现 `dt.rotation` 和 `dt.rotationCenter`（旋转参数）
- 更新系统：坐标缓存计算 (update树遍历)

### 任务 1.4：生命周期管理
- `dgsInstance:new()` - 构造函数
- `dgsInstance:destroy()` - 析构函数
- `dgsInstance:isValid()` - 有效性查询
- `dgsInstance:setParent()` / `getParent()`

### 任务 1.5：基础属性系统
- 实现 `:setProperty()` / `getProperty()` 方法
- 实现属性验证与默认值
- 实现属性改变事件触发与脏标记

**输出物**：
- `core/elements/dgsElement.lua` - 基类实现
- `core/functions/dimensionManager.lua` - 坐标管理器（脏标记）

---

## 🎯 第二阶段：渲染系统（2-3周）

**目标**：实现高效的深度优先渲染，支持旋转和坐标变换

### 任务 2.1：递归渲染函数
- 实现 `dgsRender()` 主入口函数
- 实现 `drawRecursive(element)` 递归函数
  - 检查可见性
  - 调用元素 `:render()` 方法
  - 递归绘制子元素
  - 应用alpha透明度

### 任务 2.2：坐标变换与旋转
- 实现屏幕坐标 → 局部坐标转换
- 实现旋转变换矩阵
- 在 `:render()` 中应用变换
- 支持 `dt.rotation` 和 `dt.rotationCenter`

### 任务 2.3：基础缓存系统（第二层）
- 实现独立RenderTarget缓存
  - 检测元素内容变化
  - 创建/销毁RenderTarget
  - Shader绘制到RenderTarget
  - 后续用`dxDrawImage`渲染RT
- 缓存失效与重建机制

### 任务 2.4：性能优化基础
- 实现更新阶段（遍历gDirtyList）
- 渲染前确保所有缓存有效
- 批量渲染相同shader的元素
- 简单的背面剔除

### 任务 2.5：基础元素实现
实现最简单的几种元素类型，用于测试渲染系统：
- **dgsElement2D** - 基类（矩形填充）
- **dgsLabel** - 文本标签
- **dgsImage** - 图像显示
- **dgsRectangle** - 矩形（带颜色和边框）

**输出物**：
- `core/functions/renderer.lua` - 渲染器核心
- `core/functions/rtCacheManager.lua` - RenderTarget缓存管理
- `core/elements/dgsElement2D.lua` - 2D元素基类
- `core/elements/text.lua` - 文本元素

---

## 🎯 第三阶段：事件系统（2周）

**目标**：实现完整的坐标分发机制，使UI元素可以响应用户输入

### 任务 3.1：Hit测试实现
- 实现 `element:isHit(mouseX, mouseY)` 虚方法
- 坐标转换（屏幕 → 局部）
- 标准矩形检测
- 支持 `dt.hitFunction` 自定义形状

### 任务 3.2：事件分发器
- 实现 `dgsProcessEvents()` 函数
- 正向遍历GUI树，调用isHit找到 `gHoveredElement`
- 鼠标移动事件
- 鼠标进入/离开事件（mouseEnter, mouseLeave）
- 记录 `gFocusedElement` 和 `gClickCandidates`

### 任务 3.3：鼠标事件
- 实现鼠标点击事件（mouseClick）
- 支持多键点击（左键、右键、中键）
- 实现拖拽事件（drag, drop）
- 实现滚轮事件（mouseWheel）
- 实现双击事件（doubleClick）

### 任务 3.4：键盘事件
- 实现键盘事件（keyDown, keyUp）
- 实现文本输入事件（character）
- 焦点元素优先处理键盘事件
- 事件冒泡机制

### 任务 3.5：焦点管理
- 实现 `element:focus()` / `blur()` 方法
- 焦点切换时的事件触发
- Tab键焦点导航（可选）
- 实现 `gFocusedElement` 全局焦点追踪

**输出物**：
- `core/functions/function.lua` - 事件处理器（hitTest）
- 新增事件类型到 `main.lua`

---

## 🎯 第四阶段：样式系统（2-3周）

**目标**：实现CSS-like样式引擎，支持选择器和伪类

### 任务 4.1：样式数据结构
- 实现 `element.dt.styleClass` - 样式类列表
- 实现 `element.dt.inlineStyles` - 内联样式
- 实现 `element.dt.computedStyles` - 计算后的最终样式
- 实现 `element.dt.pseudoStates` - 伪类状态（hover, active, focus, disabled）

### 任务 4.2：样式计算引擎
- 实现样式继承机制
  - 可继承属性列表（color, fontSize等）
  - 从父元素继承
- 实现样式优先级计算
  - 浏览器默认 < 继承 < 全局样式表 < 内联样式
  - 选择器特异性计算
- 实现样式值合并

### 任务 4.3：选择器系统
- 实现基础选择器
  - 类型选择器（`dgs-button`）
  - 类选择器（`.primary`）
  - ID选择器（`#main-menu`）
  - 属性选择器（`[disabled]`）
- 实现组合选择器
  - 后代选择器（`dgs-window dgs-button`）
  - 子选择器（`dgs-window > dgs-button`）
- 实现伪类选择器
  - `:hover`, `:active`, `:focus`, `:disabled`
  - `:first-child`, `:last-child`

### 任务 4.4：样式表管理
- 实现 `gStyleManager` 全局样式管理器
- `addStylesheet()` - 添加样式表
- `findMatchingRules()` - 查找匹配的规则
- 样式规则解析与编译

### 任务 4.5：动态样式更新
- 伪类状态变化时重新计算样式
- 样式缓存失效机制
- 类名(addClass/removeClass)变化处理
- 属性变化驱动样式更新

### 任务 4.6：样式应用到渲染
- 在渲染时使用 `computedStyles`
- 颜色、字体等样式应用
- 背景色、边框等样式应用
- 动画与过渡样式预备（为第五阶段做准备）

**输出物**：
- `core/functions/styleManager.lua` - 样式管理器（新扩展）
- `core/functions/renderer.lua` - 增强渲染器以使用样式

---

## 🎯 第五阶段：Shader系统（3周）

**目标**：实现模块化的Shader组合器，支持效果叠加和自适应Pass拆分

### 任务 5.1：效果模块化设计
- 实现 `DGS4ShaderEffects` 全局效果库
- 定义标准效果模块接口
  - name: 效果名称
  - priority: 执行优先级
  - parameters: 参数定义
  - code: HLSL代码
  - apply: 应用方式
- 实现核心效果模块
  - roundedRect（圆角）
  - circle（圆形）
  - gradient（渐变）

### 任务 5.2：Shader组合器
- 实现Shader生成器
  - 收集有效效果的HLSL代码
  - 动态生成完整Shader
  - 编译并缓存
- 实现 `ShaderComposer.compose(effectStack)`
- 实现效果栈到HLSL的转换

### 任务 5.3：缓存与复用
- 实现 `ShaderCache` 缓存管理
  - 按效果组合缓存shader
  - LRU淘汰机制
  - 预编译常用组合
- 实现 `RenderTargetPool` 临时RT池
  - 获取/释放RT
  - 减少频繁创建销毁

### 任务 5.4：复杂度评估与Pass拆分
- 实现效果复杂度定义
  - 算术指令数
  - 纹理采样数
- 实现 `ShaderComposer.needsSplit()` 检测
- 实现Pass拆分算法
  - 按效果边界拆分
  - 按复杂度均衡拆分
  - 智能拆分（考虑效果语义）

### 任务 5.5：执行器与回退机制
- 实现Pass执行器 `executePasses()`
- 编译失败回退机制
  - 加载简化版shader
  - 移除低优先级效果
- 完整的错误处理与日志

### 任务 5.6：样式到Shader的映射
- 实现 `StyleToShaderMapping`
  - 将样式属性映射到shader效果
  - borderRadius → roundedRect效果
  - backgroundGradient → gradient效果
  - boxShadow → shadow效果
- 样式变化时更新效果栈
- 自动触发Shader重编译

### 任务 5.7：更高阶效果（可选）
- 实现模糊效果（需要多Pass）
- 实现阴影效果
- 实现发光效果
- 构建BlurBox兼容层

**输出物**：
- `core/functions/shaderComposer.lua` - Shader组合器（新文件）
- `shader/` 目录中的.fx文件 - 基础Shader代码

---

## 🎯 第六阶段：兼容层与导出（2-3周）

**目标**：实现完整的旧版API兼容，使旧项目可无缝运行

### 任务 6.1：API适配器框架
- 实现 `DGSCompat` 兼容层命名空间
- 实现元素类型映射表
  - `dgs-dxbutton` → `DGSButton` (新结构)
  - 其他所有旧版类型
- 实现属性名映射表
  - absPos → position
  - textColor → color
  - 等等

### 任务 6.2：创建函数适配
实现旧版创建函数包装：
- `dgsCreateButton()` - 按钮
- `dgsCreateWindow()` - 窗口
- `dgsCreateLabel()` - 标签
- `dgsCreateEdit()` - 输入框
- ... 其他基础控件
- `dgsCreateGridList()` - 网格列表
- `dgsCreateComboBox()` - 下拉框
- 等等

### 任务 6.3：属性设置适配
- 包装 `dgsSetProperty()` / `dgsGetProperty()`
- 自动属性名转换
- 值类型自动转换
- 验证与错误处理

### 任务 6.4：事件系统桥接
- 实现事件名映射
  - `onDgsMouseClick` → `onClick`
  - `onDgsMouseEnter` → `onMouseEnter`
  - 等等
- 包装 `dgsAddEventHandler()` / `dgsRemoveEventHandler()`
- 事件参数格式转换

### 任务 6.5：GUI兼容层
- `guiCreateButton` → `dgsCreateButton` 映射
- `guiSetText` → `dgsSetText` 映射
- 索引修正（GUI vs DGS）
- 完整的GUI函数覆盖

### 任务 6.6：高级控件兼容（可选）
根据优先级实现：
- 中等优先级控件
  - Checkbox, RadioButton
  - ProgressBar, ScrollBar
  - TabPanel
- 高优先级控件
  - GridList, ComboBox
  - Menu, Selector
  - Window, ScrollPane
- 特殊控件
  - Browser
  - 3D元素
  - DetectArea

### 任务 6.7：导出函数实现
- 汇总所有导出函数列表
- `dgsImportFunction()` 支持
- 确保导出函数在新架构下有效
- 性能与兼容性测试

**输出物**：
- `utils/compatibility.lua` - 兼容层核心（新文件）
- 各个控件的可选文件

---

## 📊 实施时间线

```
第一阶段（1-2周）
├── GUI树架构 ............... 3天
├── 脏标记系统 ............... 3天  
├── 维度坐标系统 ............. 3天
├── 生命周期管理 ............. 2天
└── 基础属性系统 ............. 2天

第二阶段（2-3周）
├── 递归渲染 ................. 3天
├── 坐标变换与旋转 ........... 3天
├── RenderTarget缓存 ......... 4天
├── 性能优化基础 ............. 2天
└── 基础元素实现 ............. 3天

第三阶段（2周）
├── Hit测试 .................. 2天
├── 事件分发器 ............... 3天
├── 鼠标事件 ................. 3天
├── 键盘事件 ................. 2天
└── 焦点管理 ................. 2天

第四阶段（2-3周）
├── 样式数据结构 ............. 2天
├── 样式计算引擎 ............. 4天
├── 选择器系统 ............... 4天
├── 样式表管理 ............... 2天
├── 动态样式更新 ............. 2天
└── 样式应用到渲染 ........... 2天

第五阶段（3周）
├── 效果模块化 ............... 3天
├── Shader组合器 ............. 4天
├── 缓存与复用 ............... 3天
├── 复杂度评估与Pass拆分 ..... 4天
├── 执行器与回退 ............. 2天
├── 样式-Shader映射 .......... 2天
└── 高阶效果（可选）.......... 3天

第六阶段（2-3周）
├── 适配器框架 ............... 2天
├── 创建函数适配 ............. 4天
├── 属性设置适配 ............. 3天
├── 事件系统桥接 ............. 3天
├── GUI兼容层 ................ 2天
├── 高级控件兼容 ............. 5天
└── 导出函数实现 ............. 2天

总计：约 12-16 周（3-4 个月）
```

---

## ✅ 阶段验收标准

### 第一阶段
- ✓ 能创建、添加、移除、销毁元素
- ✓ 父子关系正确维护
- ✓ 脏标记机制正常工作
- ✓ 坐标计算正确

### 第二阶段
- ✓ 元素能正确显示
- ✓ 旋转变换生效
- ✓ 静态内容能缓存到RT
- ✓ 渲染性能满足要求（1000+元素）

### 第三阶段
- ✓ 鼠标操作能正确分发到元素
- ✓ 焦点控制正常
- ✓ 事件冒泡机制可靠

### 第四阶段
- ✓ 样式能正确应用到元素
- ✓ 选择器匹配逻辑无误
- ✓ 伪类状态变化时样式更新

### 第五阶段
- ✓ Shader效果能正确组合
- ✓ Pass拆分机制可靠
- ✓ 编译失败不导致崩溃
- ✓ 效果性能满足要求

### 第六阶段
- ✓ 旧版API全部可用
- ✓ 旧版项目无需修改即可运行
- ✓ 性能与新API相当

---

## 🎓 建议同步进行的工作

1. **单元测试**
   - 每个模块完成后立即编写测试
   - 避免后期集成时出现意外

2. **文档更新**
   - 在 `GEMINI.md` 中记录设计决策
   - 记录遇到的问题与解决方案

3. **性能基准**
   - 建立基准测试用例
   - 持续监控性能指标

4. **示例代码**
   - 每个阶段完成后提供示例
   - 便于测试和演示

---

## 🚀 快速启动建议

**立即可开始的任务**：
1. 创建 `core/functions/classlib.lua` - 基础类库（如果还没有）
2. 实现 `core/elements/dgsElement.lua` - 基类
3. 完成任务 1.1-1.3，就可以看到第一批可工作的元素了

**会遇到的关键决策点**：
- 何时启用shader系统（建议第二阶段末期）
- 何时开始兼容层开发（建议与第四/五阶段并行）
- 性能优化的详细策略（建议每阶段进行）

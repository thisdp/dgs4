# dgs-dxmenu 元素蓝图

## 基本信息

- **类型名称**: `dgs-dxmenu` (菜单)
- **源文件**: `Core/menu.lua` (549 行)
- **继承链**: `dgsBasic` -> `dgsType2D` -> `dgs-dxmenu`
- **功能描述**: 右键菜单/弹出菜单控件。支持多级子菜单（嵌套）、分隔线、动态项管理。通过唯一的整数索引 (uniqueIndex) 管理每一个菜单项，支持树形父子结构。

---

## 菜单项数据结构

每个菜单项内部存储格式：

```lua
item = {
    [-7] = nil,              -- ComboBox_itemColorCoded (复用常量名，实际为 colorCoded)
    [-6] = nil,              -- 项文本尺寸 {scaleX, scaleY} 覆盖
    [-5] = nil,              -- 项文本颜色覆盖 (普通/hover双色)
    [-4] = true,             -- selectable (是否可选中)
    [-3] = command,          -- 命令: true=分隔线, 其他=命令值
    [-2] = text,             -- 显示文本 (nil=分隔线画线)
    [-1] = uniqueIndex,      -- 唯一整数索引 (itemUniqueIndex)
    [0]  = parentItemID,     -- 父项唯一索引 (0=根级)
    [1..N] = children...,    -- 子菜单项 (递归结构)
}
```

### 项映射表 (itemMap)

```
itemMap = {
    [uniqueIndex] = item,  -- 通过唯一索引快速查找项
}
```

---

## 创建函数

### dgsCreateMenu(...)

**文件位置**: `Core/menu.lua:29`

**函数签名**:
```lua
element dgsCreateMenu(
    number x, number y, number w, number h,
    [bool relative, element parent]
)
```

**参数说明**:

| # | 参数名 | 类型 | 必需 | 说明 |
|---|--------|------|------|------|
| 1 | x | number | 是 | X 坐标 |
| 2 | y | number | 是 | Y 坐标 |
| 3 | w | number | 是 | 宽度 |
| 4 | h | number | 是 | 高度 |
| 5 | relative | bool | 否 | 是否相对 |
| 6 | parent | element | 否 | 父元素 (若非 menu 则注册 blur 隐藏事件) |

**初始化行为**:
- 创建后自动调用 `dgsMenuHide(menu)` 隐藏
- 若非子菜单 (parent 不是 menu)，注册 `onDgsBlur` 事件自动隐藏
- 设置 `childOutsideHit = true` 使子菜单可超出父级响应
- `itemMap[0]` 指向根级的 `itemData`

---

## 函数 API

### 显示/隐藏

| 函数 | 描述 | 位置 |
|------|------|------|
| `dgsMenuShow(menu, x, y)` | 显示菜单: 设位置为指定坐标或鼠标位置，bringToFront | `:113` |
| `dgsMenuHide(menu)` | 隐藏菜单: blur -> clean -> setVisible(false) | `:123` |
| `dgsMenuClean(menu)` | 清理子菜单: 销毁 subMenu 元素 | `:103` |

### 项管理

| 函数 | 描述 | 返回 |
|------|------|------|
| `dgsMenuAddItem(menu, text, command, parentItemID, pos)` | 添加普通项: parentItemID为父项索引(0=根), pos为插入位置 | uniqueIndex, position |
| `dgsMenuAddSeparator(menu, text, parentItemID, pos)` | 添加分隔线: text=nil时画线, 否则画文本 | uniqueIndex, position |
| `dgsMenuRemoveItem(menu, uniqueID)` | 删除项(递归删除子项) | bool |

### 项属性管理

| 函数 | 描述 |
|------|------|
| `dgsMenuGetItemCommand(menu, uniqueID)` | 获取项命令值 |
| `dgsMenuSetItemCommand(menu, uniqueID, command)` | 设置项命令值 (若非分隔线) |
| `dgsMenuGetItemText(menu, uniqueID)` | 获取项文本 |
| `dgsMenuSetItemText(menu, uniqueID, text)` | 设置项文本 |
| `dgsMenuGetItemColor(menu, uniqueID, notSplitColor)` | 获取项颜色: notSplitColor返回整色值, 否则返回RGBA分量 |
| `dgsMenuSetItemColor(menu, uniqueID, ...)` | 设置项颜色: table{w,h} / {r,g,b,a} / r,g,b[,a] |
| `dgsMenuGetItemTextSize(menu, uniqueID)` | 获取项文本尺寸 |
| `dgsMenuSetItemTextSize(menu, uniqueID, sizeX, sizeY)` | 设置项文本尺寸 |

### 自动调整

#### dgsMenuAutoResize(menu)

**位置**: `menu.lua:130`

遍历所有项，计算实际需要的总高度（项高度 + gap + 分隔线 + 文本/线），然后自动调整菜单高度。

---

## 子菜单系统

### onDgsMenuHover(source, nPreSelect, nPreSelectDrawPos)

**位置**: `menu.lua:373`

当鼠标悬停在某个菜单项上时：

1. 清理旧子菜单 (`dgsMenuClean`)
2. 若 `nPreSelect != -1` 且该项有子项:
   - 创建新的 `dgs-dxmenu` 作为子菜单
   - 复制父菜单的所有样式属性
   - 将 `itemMap[nPreSelect]` 作为子菜单的项数据
   - 显示子菜单在父菜单右侧对应位置
3. 触发 `onDgsMenuHover(rootMenu, source, nPreSelect, nPreSelectDrawPos)`

---

## 事件

| 事件名 | 触发时机 | 参数 |
|--------|----------|------|
| `onDgsMenuSelect` | 用户点击菜单项 (mouse up) | rootMenu, menu, preSelect (选中项的uniqueID) |
| `onDgsMenuHover` | 鼠标悬停菜单项变化时 | rootMenu, currentMenu, preSelect, drawPosY |

---

## 注册属性 (dgsRegisterProperties)

Menu 的 `dgsRegisterProperties` 为空表 `{}`，即不注册任何专门属性。所有视觉属性通过 `dgsSetProperties` 批量设置或通过样式系统继承。

### 内部数据属性 (通过 dgsSetProperties 设置)

| 属性名 | 类型 | 默认值 | 说明 |
|--------|------|--------|------|
| autoHide | `Bool` | true | (预留) 点击后自动隐藏 |
| arrowOffset | `{Number, Bool}` | `{0,false}` | 子菜单箭头偏移 |
| bgColor | `Color` | 样式定义 | 菜单背景色 |
| bgImage | `Material` | 样式定义 | 菜单背景图 |
| itemData | `Table` | `{}` | 根级菜单项数组 |
| itemHeight | `Number` | 20 | 项高度 |
| itemGap | `Number` | 0 | 项垂直间距 |
| itemColor | `{Color, Color}` | 样式定义 | 项背景色: {normal, hover} |
| itemTextColor | `Color` | 样式定义 | 项文本颜色 |
| itemTextOffset | `{Number, Bool}` | `{10,false}` | 项文本水平偏移 |
| itemImage | `{Material, Material}` | 样式定义 | 项背景图: {normal, hover} |
| itemTextSize | `{Number, Number}` | `{1,1}` | 项文本尺寸 |
| itemIconSize | `{Number,Number,Bool}` | `{1,1,true}` | 项图标尺寸 |
| itemIconOffset | `{Number,Number,Bool}` | `{0,0,false}` | 项图标偏移 |
| padding | `{Number, Number}` | `{4,4}` | 菜单内边距 |
| colorCoded | `Bool` | false | 颜色代码 |
| separatorHeight | `Number` | 1 | 分隔线高度 |
| separatorTextColor | `Color` | 样式定义 | 分隔线颜色 |
| separatorGap | `Number` | 8 | 分隔线上下间距 |
| separatorLine | `{Number,Number,Bool}` | `{0.05,0.95,true}` | 分隔线起止: {start,end,relative} |
| itemUniqueIndex | `Number` | 0 (自增) | 项唯一索引计数器 |
| itemMap | `Table` | `{[0]=itemData}` | 项映射表 |
| subMenu | `Element/nil` | nil | 当前展开的子菜单 |
| preSelect | `Number` | -1 | 当前悬停项的唯一索引 |
| childOutsideHit | `Bool` | true | 子元素可超出父级命中 |

---

## 内部渲染逻辑

### PreRenderer (`menu.lua:437`)

```lua
dgsPreRenderer["dgs-dxmenu"] = function(source)
    if eleData.autoResizeMenu then
        dgsMenuAutoResize(source)
    end
end
```

在所有渲染前先执行自动调整大小。

### 渲染器 (`menu.lua:446`)

1. **背景绘制**: `dxDrawImage` 绘制 bgImage + bgColor
2. **项遍历**: 逐个遍历 `itemData`
3. **分隔线处理**:
   - 若 `command == true`:
     - text 为 nil: 绘制分隔线 (`dxDrawImage` 用位置参数)
     - text 存在: 绘制分隔文本 (`dgsDrawText`)
4. **普通项处理**:
   - 判断鼠标位置更新 `nPreSelect`
   - 确定交互状态 (Normal=1, Hover=2)
   - 绘制项背景 (`dxDrawImage` + `itemImage[state]` + `itemColor[state]`)
   - 绘制项文本 (`dgsDrawText`)
   - 若有子项 (`#item >= 1`): 绘制 ">" 箭头指示
5. **子菜单触发**: 检测 `preSelect` 变化，调用 `onDgsMenuHover`

---

## 鼠标交互

### 点击 (`menu.lua:420`)

```lua
dgsOnMouseClickAction["dgs-dxmenu"] = function(dgsEle, button, state)
    if state ~= "up" then return end
    dgsTriggerEvent("onDgsMenuSelect", rootMenu, dgsEle, eleData.preSelect)
end
```

- 仅在 mouse up 时触发
- 传递 rootMenu、当前菜单和选中项索引

---

## 属性监听器

| 属性 | 行为 |
|------|------|
| visible | 空函数 (预留) |

---

## 样式属性 (styleSettings.txt menu 段)

| 样式属性 | 默认值 | 说明 |
|----------|--------|------|
| bgColor | `tocolor(43,43,43,255)` | 菜单背景色 |
| itemColor | `{dark(43..), gray(65..)}` | 项背景色: {normal, hover} |
| itemTextColor | `tocolor(255,255,255,255)` | 项文本颜色 |
| bgImage | `nil` | 背景图片 |
| itemImage | `{{},{}}` | 项背景图片: {normal, hover} |
| itemHeight | `20` | 项高度 |
| itemGap | `0` | 项间距 |
| itemTextOffset | `{10,false}` | 项文本水平偏移 |
| itemTextSize | `{1,1}` | 项文本尺寸 |
| padding | `{4,4}` | 菜单内边距 |
| separatorTextColor | `tocolor(128,128,128,255)` | 分隔文本颜色 |
| separatorHeight | `1` | 分隔线高度 |
| separatorGap | `8` | 分隔线上下间距 |
| separatorLine | `{0.05, 0.95, true}` | 分隔线起止位置 (相对) |
| font | `false` | 使用系统字体 |

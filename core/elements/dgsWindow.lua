--[[
================================================================================
DGS4 窗口元素 - dgsWindow
================================================================================

窗口是最常见的 GUI 容器元素，可以包含其他元素。
继承链：dgsElement → dgsElement2D → dgsWindow

注意：窗口的 parent 通常为 nil（窗口是根元素）。
      必须显式调用 setParent，否则不会进入 gRenderRoots，永远不渲染。
]]
--[[
核心概念：
  窗口是根容器，允许 parent 参数以保持与其它元素一致的 (parent, x, y, w, h) 签名，
  传 nil 时 setParent 会把它注册为根元素。
]]

-- @dgsLazy 首次调用才加载本文件（tools/scan_lazy.py 扫描生成 wake）
class "dgsWindow" { extends = {dgsElement2D},
    dgsWindow = function(self, parent, x, y, w, h)
        -- 调用父类初始化
        dgsElement2D.dgsElement2D(self, "dgs-window")

        x = x or 100
        y = y or 100
        w = w or 400
        h = h or 300

        self:setPosition(x, y)
        self:setSize(w, h)
        self:setColor(50, 50, 50, 200)

        -- 关键：parent 为 nil 时 setParent 会把窗口注册为根元素。
        -- 之前这里漏掉了这一步，导致 dgsWindow() 创建后从不渲染。
        self:setParent(parent)

        return self
    end,
}

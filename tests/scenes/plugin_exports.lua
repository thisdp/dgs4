-- dgsCreateCmd / dgsCmdClearText / dgsCmdGetEdit / outputCmdMessage /
-- dgsCircleGetRotation 只在 DGS4 补进了导出；DGS3 参考的 meta.xml 没有这些导出，
-- 所以这里在 dgs4 侧从测试资源调用验证。
if version ~= "dgs4" then return end
local DGS = exports.dgs

-- dgsCreateCmd 返回 cmd 的元素句柄；dgsCmdClearText 用同一个句柄清空
local cmd = DGS:dgsCreateCmd(10, 10, 200, 80, false)
DGS:dgsSetText(cmd, "before")
local before = DGS:dgsGetText(cmd)
DGS:dgsCmdClearText(cmd)
note("cmd", type(cmd), isElement(cmd), before, DGS:dgsGetText(cmd))
DGS:outputCmdMessage(cmd, "hello")
local edit = DGS:dgsCmdGetEdit(cmd)
DGS:dgsSetText(edit, "netstatus")
note("cmd output/edit", isElement(edit), DGS:dgsGetText(cmd), DGS:dgsGetText(edit))

-- dgsCircleGetRotation 读取另一个资源创建并设置的 circle
local circle = DGS:dgsCreateCircle(0.5, 0.3)
DGS:dgsCircleSetRotation(circle, 30)
note("circle rotation", DGS:dgsCircleGetRotation(circle))
note("errors", Sim.errors or 0)

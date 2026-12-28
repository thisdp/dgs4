-- dgsCreateCmd / dgsCmdClearText / dgsCmdGetEdit / outputCmdMessage /
-- dgsCircleGetRotation was only added to the exports in DGS4; the DGS3 reference meta.xml does not have these exports,
-- so here it is verified by calling from the test resource on the dgs4 side.
if version ~= "dgs4" then return end
local DGS = exports.dgs

-- dgsCreateCmd returns the cmd's element handle; dgsCmdClearText clears using the same handle
local cmd = DGS:dgsCreateCmd(10, 10, 200, 80, false)
DGS:dgsSetText(cmd, "before")
local before = DGS:dgsGetText(cmd)
DGS:dgsCmdClearText(cmd)
note("cmd", type(cmd), isElement(cmd), before, DGS:dgsGetText(cmd))
DGS:outputCmdMessage(cmd, "hello")
local edit = DGS:dgsCmdGetEdit(cmd)
DGS:dgsSetText(edit, "netstatus")
note("cmd output/edit", isElement(edit), DGS:dgsGetText(cmd), DGS:dgsGetText(edit))

-- dgsCircleGetRotation reads a circle created and set by another resource
local circle = DGS:dgsCreateCircle(0.5, 0.3)
DGS:dgsCircleSetRotation(circle, 30)
note("circle rotation", DGS:dgsCircleGetRotation(circle))
note("errors", Sim.errors or 0)

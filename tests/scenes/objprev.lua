-- Object Preview 桥接：第三方资源不在模拟器里，只比导出、配置注入代码、运行中资源定位
-- 和查询这些无副作用的分支。创建/绑定需要真实 Object Preview 资源。
local function checksum(s)
    local h = 0
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 1000000007 end
    return h
end

note("api", type(dgsLocateObjectPreviewResource), type(dgsCreateObjectPreviewHandle),
    type(dgsObjectPreviewGetHandleByID), type(dgsAttachObjectPreviewToImage),
    type(dgsRemoveObjectPreviewFromImage), type(dgsConfigureObjectPreview))
note("missing handle", dgsObjectPreviewGetHandleByID("nope"))
local cfg = dgsConfigureObjectPreview()
note("configure", type(cfg), #cfg, checksum(cfg), cfg:find("renID", 1, true) ~= nil)
note("locate running", pcall(dgsLocateObjectPreviewResource, "test"))
note("missing handle 2", dgsObjectPreviewGetHandleByID("nope"))

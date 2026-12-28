-- Object Preview bridge: the third-party resource is not in the simulator; only compare exports, config injection code, and runtime resource lookup
-- and queries, the side-effect-free branches. Creation/binding needs the real Object Preview resource.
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

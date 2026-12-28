-- 动图：test1 每帧整张，keep/clear/restore 是三种擦除方式，inter 是隔行的
local names = {} for _, name in ipairs({ "test1", "test2", "keep", "clear", "restore", "solid", "inter", "tri" }) do if fileExists("gif/" .. name .. ".gif") then names[#names + 1] = name end end        -- 前两个在 old_dgs/dgs 里，拷到 gif/ 就会一起跑
local gifs = {}
for i, name in ipairs(names) do
    local gif = dgsCreateGIF("gif/" .. name .. ".gif") gifs[name] = gif
    local x, y = (i - 1) % 4 * 260 + 20, math.floor((i - 1) / 4) * 260 + 20
    dgsCreateImage(x, y, 240, 240, nil, false, nil, tocolor(60, 90, 70)) local w, h = dgsGIFGetSize(gif) local k = math.min(2, 240 / w, 240 / h) dgsCreateImage(x, y, w * k, h * k, gif, false)
    note(name, w, h, dgsGIFGetImageCount(gif), dgsGIFGetPlaying(gif), dgsGIFGetFrameID(gif)) dgsGIFSetFrameID(gif, 6)
end
note("type", dgsGetPluginType(gifs.keep)) Sim.step(400) shot("still")
for _, name in ipairs(names) do note(name, dgsGIFGetFrameID(gifs[name])) end
local log = {} for _, e in ipairs({ "onDgsGIFPlay", "onDgsGIFStop" }) do addEventHandler(e, gifs.keep, function() log[#log + 1] = e end) end
dgsGIFPlay(gifs.keep, 1, 1) dgsGIFPlay(gifs.clear, 2, 1) dgsGIFSetLooped(gifs.restore, false) dgsGIFPlay(gifs.restore, 1, 1)
note("play", dgsGIFGetSpeed(gifs.clear), dgsGIFGetPlaying(gifs.keep), dgsGIFGetLooped(gifs.restore)) Sim.step(20) note("later", dgsGIFGetFrameID(gifs.keep), dgsGIFGetFrameID(gifs.clear)) shot("playing")
dgsGIFStop(gifs.keep) local at = dgsGIFGetFrameID(gifs.keep) Sim.step(30) note("stopped", dgsGIFGetFrameID(gifs.keep) == at, table.concat(log, " ")) Sim.step(60) note("ended", dgsGIFGetFrameID(gifs.restore))
note("bad", pcall(dgsCreateGIF, "gif/none.gif") and "ok" or "error")
if version ~= "dgs4" then return end
note("playing", dgsGIFGetPlaying(gifs.restore)) local images = dgsGIFGetImages(gifs.keep) Sim.step(30) note("images", #images, dxGetMaterialSize(images[8]))
for i, image in ipairs(images) do dgsCreateImage(20 + i * 95, 560, 90, 70, image, false) end for i, image in ipairs(dgsGIFGetImages(gifs.restore)) do end
local label = dgsCreateButton(20, 640, 200, 60, "Button", false, nil, nil, nil, nil, gifs.solid, gifs.solid, gifs.solid) dgsSetAlpha(label, 0.5) Sim.step(5) shot("images")

-- 媒体：浏览器元素创建、就绪前的命令排队、加载图片、播放控制。
-- 模拟器不播放 CEF 视频/音频，这里只比较传给浏览器的 JS 调用和参数。
local f = fileCreate("dgs-media-test.png")
if f then fileWrite(f, "x") fileClose(f) end

local media = dgsCreateMediaBrowser(320, 180, false)
note("plugin", dgsGetPluginType(media))
note("element", getElementType(media), isElement(media))
note("initial size", Sim.info[media].width, Sim.info[media].height)

-- 浏览器文档就绪前调用：旧版会排队，就绪后按顺序重放
note("queue", dgsMediaSetFilled(media, false), dgsMediaSetLooped(media, true), dgsMediaPlay(media))
Sim.step(6)
note("url", getBrowserURL(media))

local function noteScripts(prefix, target)
    local list = Sim.info[target].scripts or {}
    note(prefix .. " count", #list)
    for i, script in ipairs(list) do
        script = script:gsub("%s+", " ")
        if #script <= 180 then
            note(prefix .. i, script)
        else
            for j = 1, #script, 180 do
                note(prefix .. i .. "." .. j, script:sub(j, j + 179))
            end
        end
    end
end

noteScripts("ready", media)

-- 图片走 IMAGE 分支：清空旧媒体后创建 img 元素，并应用当前的显示设置
note("load image", dgsMediaLoadMedia(media, "dgs-media-test.png", "IMAGE"))
note("after load", dgsMediaGetFilled(media), dgsMediaGetFullScreen(media))
noteScripts("loaded", media)

-- 播放/显示控制
dgsMediaSetSpeed(media, 1.5)
dgsMediaSetCurrentPosition(media, 2.5)
dgsMediaSetSize(media, 640, 360)
dgsMediaSetFullScreen(media, true)
dgsMediaSetLooped(media, false)
dgsMediaPause(media)
dgsMediaStop(media)
note("final size", Sim.info[media].width, Sim.info[media].height)
note("state", dgsMediaGetSpeed(media), dgsMediaGetFullScreen(media), dgsMediaGetFilled(media), dgsMediaGetDuration(media), dgsMediaGetCurrentPosition(media))
noteScripts("final", media)

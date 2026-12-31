-- Media: browser element creation, queuing commands before ready, loading images, playback control.
-- The simulator does not play CEF video/audio; here only the JS calls and arguments passed to the browser are compared.
local f = fileCreate("dgs-media-test.png")
if f then fileWrite(f, "x") fileClose(f) end

local media = dgsCreateMediaBrowser(320, 180, false)
note("plugin", dgsGetPluginType(media))
note("element", getElementType(media), isElement(media))
note("initial size", Sim.info[media].width, Sim.info[media].height)

-- Called before the browser document is ready: the old version queues them and replays in order when ready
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

-- Images take the IMAGE branch: clear old media, create an img element, and apply the current display settings
note("load image", dgsMediaLoadMedia(media, "dgs-media-test.png", "IMAGE"))
note("after load", dgsMediaGetFilled(media), dgsMediaGetFullScreen(media))
noteScripts("loaded", media)

-- Playback/display control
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

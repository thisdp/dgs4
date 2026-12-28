-- 用法（资源根目录）：lua5.1 tests/sim/run.lua 场景.lua [dgs3|dgs4] [输出目录]
-- 场景在名叫 test 的资源里执行，dgs 函数已经导入，还能用这些：
--   Sim（见 mta.lua）、shot(名称) 把这一帧画成图片、note(名称, 值…) 记下来供两个版本对比
local Sim = dofile("tests/sim/mta.lua")
local scenario, version, out = arg[1], arg[2] or "dgs4", arg[3]
-- 独立随机用例可固定视口；没有此头部的原场景仍用默认分辨率。
local header = assert(io.open(scenario, "r"))
local line = header:read("*l") or ""
header:close()
local w, h = line:match("^%-%- sim%-viewport: (%d+) (%d+)%s*$")
if w then
    w,h = tonumber(w),tonumber(h)
    assert(w>=1 and w<=4096 and h>=1 and h<=4096, "bad sim viewport")
    Sim.width, Sim.height, Sim.cursor.x, Sim.cursor.y = w,h,w/2,h/2
end
local where = {dgs3 = os.getenv("DGS3") or "old_dgs/dgs", dgs4 = "."}
local dgs = Sim.load("dgs", where[version] or version)
if Sim.errors then io.stderr:write("dgs 载入时有 ", Sim.errors, " 个错误\n") end
Sim.resources.test = nil
local dir = scenario:match("^(.*)/") or "."
local env = Sim.load("test", dir, {scripts = {}})
env.Sim, env.version, env.arg = Sim, version, arg
local shots, notes = {}, {}
function env.shot(name, frames) Sim.step(frames or 1) Sim.keepFrames = Sim.keepFrames or {} Sim.keepFrames[Sim.frame] = name shots[#shots + 1] = {name = name, frame = Sim.frame} end
function env.note(name, ...)
	local parts = {}
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if type(v) == "number" then v = ("%.3f"):format(v):gsub("%.?0+$", "") end
		if type(v) == "table" then v = Sim.toJSON(v) end
		if type(v) == "userdata" then v = Sim.info[v] and "<" .. tostring(Sim.info[v].type) .. ">" or "<userdata>" end
		parts[i] = tostring(v)
	end
	notes[#notes + 1] = name .. " = " .. table.concat(parts, ", ")
end
local import = Sim.resources.dgs.exports.dgsImportFunction
if import then Sim.run(env, 'loadstring(exports.dgs:dgsImportFunction())()') end
local f = assert(loadfile(scenario))
Sim.run(env, f)
for _, n in ipairs(notes) do print(n) end
local warned = {}
for _, m in ipairs(Sim.messages) do
	if m.level <= 2 and not warned[m.text] then warned[m.text] = true io.stderr:write(m.level == 1 and "错误 " or "警告 ", m.text, "\n") end
end
local missing = {}
for name, count in pairs(Sim.missing) do missing[#missing + 1] = name .. "×" .. count end
if #missing > 0 then table.sort(missing) io.stderr:write("模拟器还没实现：", table.concat(missing, " "), "\n") end
if out then dofile("tests/sim/export.lua")(Sim, shots, out) end
os.exit(Sim.errors and 1 or 0)

-- Usage (from the resource root): lua5.1 tests/sim/run.lua scene.lua [dgs3|dgs4] [output directory]
-- The scene runs in a resource named test, with dgs functions already imported; these are also available:
--   Sim (see mta.lua), shot(name) renders this frame to an image, note(name, values...) records it for comparison between the two versions
local Sim = dofile("tests/sim/mta.lua")
local scenario, version, out = arg[1], arg[2] or "dgs4", arg[3]
-- Independent random cases can pin the viewport; original scenes without this header still use the default resolution.
local header = assert(io.open(scenario, "r"))
local line = header:read("*l") or ""
header:close()
local w, h = line:match("^%-%- sim%-viewport: (%d+) (%d+)%s*$")
if w then
    w,h = tonumber(w),tonumber(h)
    assert(w>=1 and w<=4096 and h>=1 and h<=4096, "bad sim viewport")
    Sim.width, Sim.height, Sim.cursor.x, Sim.cursor.y = w,h,w/2,h/2
end
-- dgs3 is not part of this repository: set DGS3 to a folder that holds it (https://github.com/thisdp/dgs)
local where = {dgs3 = os.getenv("DGS3"), dgs4 = "."}
assert(version ~= "dgs3" or where.dgs3, "set DGS3 to the folder of the old dgs")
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

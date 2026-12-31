-- Files with a wake function are compiled at the start and run on first use.
-- Nothing may be left to compile when the player types a command: MTA has ended the game in loadstring then
local dgs = Sim.resources.dgs.env
local late, real = {}, dgs.loadstring
dgs.loadstring = function(text, name) late[#late + 1] = tostring(name) return real(text, name) end
local ok = true
local function check(name, got, want) if got ~= want then ok = false note("FAIL " .. name, got, "wanted", want) end end

check("not run yet", dgs.dgsMemo == nil or type(dgs.dgsMemo) == "function", true)
-- The two commands themselves only start a timer
for _, command in ipairs({"debugdgs", "dgscmd"}) do
	local count = #late
	Sim.command(command)
	check("compiled inside /" .. command, #late - count, 0)
	Sim.step(3)
end
local list = {}
for name in pairs(Sim.resources.dgs.exports) do if name:find("^dgsCreate") then list[#list + 1] = name end end
table.sort(list)
local made = 0
for _, name in ipairs(list) do
	local before = Sim.errors
	local good, element = pcall(_G[name], 10, 10, 100, 60, false)
	Sim.errors = before				-- some need other arguments
	if good and isElement(element) then made = made + 1 end
end
Sim.step(3)
check("elements made", made > 25, true)
for _, name in ipairs(late) do if name:find("^@") then check("compiled late", name, "nothing") end end

-- Tracing (/debugdgs 3) from a coroutine: there is no calling line
Sim.command("debugdgs 3") Sim.step(1)
local before, label = Sim.errors or 0
coroutine.wrap(function() label = dgsCreateLabel(10, 230, 100, 20, "label", false) end)()
Sim.step(2)
check("made in a coroutine", isElement(label), true)
check("errors with tracing", (Sim.errors or 0) - before, 0)
note(ok and "ALL OK" or "FAILED")

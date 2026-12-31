-- Write the recorded drawing into a directory render.py can read. First drop drawing that has no effect on the final image
local function prune(Sim, wanted, keepTargets)		-- From the end backwards: drawing not used by any canvas afterward is dropped
	local ops, live, keep, exists = Sim.ops, {}, {}, {}
	local frameEnd = false
	for i = #ops, 1, -1 do
		local o = ops[i]
		if o.kind == "frame" then
			keep[i] = true
			frameEnd = false
		else
			local needed
			if o.kind == "create" then needed = exists[o.id] or live[o.id] or keepTargets live[o.id], exists[o.id] = nil, nil
			elseif o.kind == "copy" then needed = true
			else
				needed = keepTargets and o.target ~= 0 or live[o.target] or o.target == 0 and wanted[o.frame]
				if o.kind == "clear" and needed and not keepTargets then live[o.target] = nil end
				if needed then exists[o.target] = true end
				if needed and o.material then
					if o.material.texture then live[o.material.texture] = true end
					for _, v in pairs(o.material.values or {}) do if type(v) == "table" and v.texture then live[v.texture] = true end end
				end
			end
			keep[i] = needed
		end
	end
	local out = {}
	for i = 1, #ops do if keep[i] then out[#out + 1] = ops[i] end end
	Sim.ops = out
end

local function export(Sim, shots, directory)
	os.execute('mkdir -p "' .. directory .. '"')
	local wanted, frame = {}, 0
	for _, s in ipairs(shots) do wanted[s.frame] = s.name end
	for _, o in ipairs(Sim.ops) do if o.kind == "frame" then frame = o.id end o.frame = frame end
	prune(Sim, wanted)
	local used, shaders = {}, {}
	local f = assert(io.open(directory .. "/ops.json", "w"))
	local function str(s) return '"' .. s:gsub('[%z\1-\31\\"]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"' end
	local function write(v)
		local t = type(v)
		if t == "table" then
			local n, isList = 0, true
			for k in pairs(v) do n = n + 1 if type(k) ~= "number" then isList = false end end
			local p = {}
			if isList and n == #v and n > 0 then for i = 1, n do p[i] = write(v[i]) end return "[" .. table.concat(p, ",") .. "]" end
			for k, x in pairs(v) do if k ~= "font" then p[#p + 1] = str(tostring(k)) .. ":" .. write(x) end end
			return "{" .. table.concat(p, ",") .. "}"
		elseif t == "string" then return str(v)
		elseif t == "number" then if v ~= v or v == math.huge or v == -math.huge then return "0" end return ("%.14g"):format(v)
		elseif t == "boolean" then return tostring(v) end
		return "null"
	end
	for _, o in ipairs(Sim.ops) do
		if o.kind == "frame" then o.shot = wanted[o.id] end
		if o.material then
			if o.material.texture then used[o.material.texture] = true end
			if o.material.shader then
				shaders[o.material.shader] = true
				for _, v in pairs(o.material.values) do if type(v) == "table" and v.texture then used[v.texture] = true end end
			end
		end
		if o.kind == "text" then
			local paths = {}
			for _, face in ipairs(o.font.faces) do paths[#paths + 1] = face and face.path end
			o.fontPath, o.bold = paths[1], o.font.bold
		end
		f:write(write(o), "\n")
	end
	f:close()
	local m = assert(io.open(directory .. "/assets.json", "w"))
	for id in pairs(used) do
		local i = Sim.textures[id]
		if i and not i.isTarget then
			local raw = i.svg or i.raw
			if raw then local t = assert(io.open(directory .. "/tex" .. id .. ".bin", "wb")) t:write(raw) t:close() end
			m:write(write({id = id, w = i.width, h = i.height, format = i.format, path = i.path, edge = i.edge}), "\n")
		end
	end
	for id in pairs(shaders) do
		local i = Sim.shaders[id]
		local t = assert(io.open(directory .. "/fx" .. id .. ".fx", "wb"))
		t:write(i.source) t:close()
		m:write(write({shader = id, directory = i.directory, path = i.path, macros = i.macros}), "\n")
	end
	m:write(write({width = Sim.width, height = Sim.height, fallbacks = Sim.fallbacks, fonts = Sim.fontDirectory}), "\n")
	m:close()
end

return setmetatable({prune = prune}, {__call = function(_, ...) return export(...) end})

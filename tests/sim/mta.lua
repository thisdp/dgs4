--[[
================================================================================
MTA client simulator (headless)
================================================================================

Runs full client resources in plain Lua 5.1: element tree, event bubbling, resource isolation, exports,
timers, GUI input fields, mouse and keyboard, and dx drawing. All drawing is recorded as instructions,
which render.py hands to real D3D9 to make images.

Where it matches the real client (behavior checked against mtasa-blue source):
  · Events bubble from the source up through parents, then to all child elements; propagate=false triggers only when the source is self
  · For events not addEvent'ed and not built in, addEventHandler / triggerEvent error and return false
  · Passed cross-resource arguments copy tables; functions and metatables do not cross
  · Calling a function that does not exist on the real client errors; those that exist but are not implemented here are recorded in Sim.missing

See run.lua for usage.
================================================================================
]]

local builtin = dofile("tests/sim/builtin.lua")
local Sim = {
	now = 1000, width = 1920, height = 1080,
	cursor = {x = 960, y = 540, showing = false, alpha = 255},
	messages = {}, missing = {}, resources = {}, ops = {}, frame = 0,
	serial = 0, files = {}, clipboard = "", strict = true,
}
local isBuiltinEvent, isClientFunction = {}, {}
for _, name in ipairs(builtin.events) do isBuiltinEvent[name] = true end
for _, name in ipairs(builtin.functions) do isClientFunction[name] = true end

--------------------------------------------------------------------------------
-- Logging
--------------------------------------------------------------------------------
function Sim.log(level, text, env)		-- level: 1 error, 2 warning, 3 info
	Sim.messages[#Sim.messages + 1] = {level = level, text = tostring(text), resource = env and env.__resource and env.__resource.name}
	if Sim.verbose or level == 1 then io.stderr:write(("[%s] %s\n"):format(level == 1 and "错误" or level == 2 and "警告" or "信息", tostring(text))) end
end
local function bad(env, name, what)		-- Argument error: on the real client it is a warning and returns false
	local info
	for depth = 3, 12 do
		info = debug.getinfo(depth, "Sl")
		if not info then break end
		if info.short_src ~= "tests/sim/mta.lua" and info.currentline > 0 then break end
	end
	Sim.log(2, ("%s:%s: Bad argument @ '%s' [%s]"):format(info and info.short_src or "?", info and info.currentline or 0, name, what), env)
	return false
end

--------------------------------------------------------------------------------
-- Elements
--------------------------------------------------------------------------------
local proto = newproxy(true)
local info = setmetatable({}, {__mode = "k"})		-- [userdata] = {type, parent, children, data, handlers…}
getmetatable(proto).__tostring = function(e)
	local i = info[e]
	return i and (i.kind == "timer" and "luatimer: " or "elem:" .. (i.type or "?")) .. ("%08X"):format(i.serial) or "userdata"
end
Sim.info = info

local function make(kind, elementType, parent, env)
	local e = newproxy(proto)
	Sim.serial = Sim.serial + 1
	info[e] = {kind = kind, type = elementType, serial = Sim.serial, children = {}, data = {}, handlers = {}, env = env, parent = parent, dimension = 0, interior = 0, x = 0, y = 0, z = 0}
	if parent then
		local list = info[parent].children
		list[#list + 1] = e
	end
	return e
end

local root = make("element", "root")
local guiRoot = make("element", "guiroot", root)
local localPlayer = make("element", "player", root)
info[localPlayer].name = "Player"
Sim.root, Sim.localPlayer = root, localPlayer

local function isElement(e) local i = info[e] return i ~= nil and i.kind == "element" and not i.dead end
Sim.isElement = isElement
local function isOf(e, ...)
	local i = info[e]
	if not i or i.dead then return false end
	for _, t in ipairs({...}) do if i.type == t then return true end end
	return false
end
local function detach(e)
	local i = info[e]
	if not i.parent then return end
	local list = info[i.parent] and info[i.parent].children or {}
	for n = #list, 1, -1 do if list[n] == e then table.remove(list, n) break end end
	i.parent = nil
end

-- Cross-VM passing: copy tables, strip functions and metatables
local function copy(value, seen)
	if type(value) ~= "table" then
		if type(value) == "function" or type(value) == "thread" then return nil end
		return value
	end
	seen = seen or {}
	if seen[value] then return seen[value] end
	local result = {}
	seen[value] = result
	for k, v in pairs(value) do
		k, v = copy(k, seen), copy(v, seen)
		if k ~= nil then result[k] = v end
	end
	return result
end
local function copyAll(...)
	local n, result = select("#", ...), {}
	for i = 1, n do result[i] = copy((select(i, ...))) end
	return result, n
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local cancelled, wasCancelled = false, false
local running = {}		-- The resource currently executing; the last one is current
local PRIORITY = {high = 1, normal = 2, low = 3}

local function protected(env, f, ...)
	running[#running + 1] = env
	local args, n = {...}, select("#", ...)
	local result = {xpcall(function() return f(unpack(args, 1, n)) end, function(e) return debug.traceback(tostring(e), 2) end)}
	running[#running] = nil
	if not result[1] then
		Sim.errors = (Sim.errors or 0) + 1
		Sim.log(1, result[2], env)
		return false
	end
	return true, unpack(result, 2, table.maxn(result))
end
Sim.protected = protected

local GLOBALS = {"source", "this", "sourceResource", "sourceResourceRoot", "eventName"}
local function callOn(e, name, args, n, src)
	local i = info[e]
	local list = i and i.handlers[name]
	if not list then return end
	list = {unpack(list)}
	for _, h in ipairs(list) do
		if not h.removed and (src == e or h.propagate) and not h.env.__stopped then
			local env, old = h.env, {}
			local from = running[#running]
			for k, g in ipairs(GLOBALS) do old[k] = rawget(env, g) end
			env.source, env.this, env.eventName = src, e, name
			env.sourceResource, env.sourceResourceRoot = from and from.resource, from and from.resourceRoot
			protected(env, h.fn, unpack((copyAll(unpack(args, 1, n))), 1, n))
			for k, g in ipairs(GLOBALS) do env[g] = old[k] end
		end
	end
end
local function callDown(e, name, args, n, src)
	if e ~= src then callOn(e, name, args, n, src) end
	local i = info[e]
	if not i or #i.children == 0 then return end
	for _, child in ipairs({unpack(i.children)}) do
		if info[child] and not info[child].dead then callDown(child, name, args, n, src) end
	end
end
function Sim.trigger(name, src, ...)
	local args, n = {...}, select("#", ...)
	local old = cancelled
	cancelled, wasCancelled = false, false		-- Same as the client's CEvents::PreEventPulse: in a handler wasEventCancelled() is false; you only know after the trigger whether it was cancelled
	local e = src
	while e do
		callOn(e, name, args, n, src)
		e = info[e] and info[e].parent
	end
	if info[src] and not info[src].dead then callDown(src, name, args, n, src) end
	wasCancelled = cancelled
	cancelled = old
	return not wasCancelled
end
local trigger = Sim.trigger

local function destroy(e)
	local i = info[e]
	if not i or i.dead then return false end
	if i.kind == "timer" then i.dead = true return true end
	trigger("onClientElementDestroy", e)
	if i.dead then return true end
	i.dying = true
	for _, child in ipairs({unpack(i.children)}) do destroy(child) end
	detach(e)
	i.dead = true
	if Sim.focused == e then Sim.focused = nil end
	return true
end
Sim.destroy = destroy

--------------------------------------------------------------------------------
-- Files (writes stay in memory only)
--------------------------------------------------------------------------------
local function readDisk(path)
	local f = io.open(path, "rb")
	if not f then return nil end
	local s = f:read("*a")
	f:close()
	return s
end
Sim.listed = {}		-- [resource directory] = {[files listed in meta.xml] = true}
local function resolve(env, path)
	path = tostring(path):gsub("\\", "/")
	local name, rest = path:match("^:([^/]+)/(.*)$")
	if name then
		local res = Sim.resources[name]
		return res and res.path .. "/" .. rest or nil
	end
	return env.__resource.path .. "/" .. path:gsub("^@", "@")
end
local function content(full)
	if not full then return nil end
	local v = Sim.files[full]
	if v == false then return nil end
	if v == nil then		-- Like the real client: files not listed in meta.xml are not downloaded and cannot be read
		for path, listed in pairs(Sim.listed) do
			if full:sub(1, #path + 1) == path .. "/" and not listed[full:sub(#path + 2)] then return nil end
		end
	end
	return v or readDisk(full)
end
Sim.content, Sim.resolve = content, resolve

--------------------------------------------------------------------------------
-- XML
--------------------------------------------------------------------------------
local ENTITY = {lt = "<", gt = ">", amp = "&", quot = '"', apos = "'"}
local function unescape(s)
	return (s:gsub("&(#?x?)(%w+);", function(kind, v)
		if kind == "" then return ENTITY[v] end
		return Sim.utf8char(tonumber(v, kind == "#x" and 16 or 10))
	end))
end
local function escape(s) return (tostring(s):gsub("[&<>\"]", {["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;"})) end
local function parseXML(s)
	s = s:gsub("^\239\187\191", ""):gsub("<!%-%-.-%-%->", ""):gsub("<%?.-%?>", ""):gsub("<!DOCTYPE.->", "")
	local top, stack = nil, {}
	local pos = 1
	while true do
		local a, b, close, name, rest = s:find("<(/?)([%w_:%.%-]+)(.-)>", pos)
		if not a then break end
		-- Attribute values may contain >
		while select(2, rest:gsub('"', "")) % 2 == 1 do
			local _, e = s:find(">", b + 1, true)
			if not e then return nil end
			rest = rest .. s:sub(b, e - 1)
			b = e
		end
		local current = stack[#stack]
		if current then current.value = current.value .. unescape(s:sub(pos, a - 1)) end
		if close == "/" then
			if not current or current.name ~= name then return nil, ("</%s> 对不上 <%s>"):format(name, current and current.name or "") end
			stack[#stack] = nil
		else
			local single = rest:match("/%s*$")
			local node = {name = name, attributes = {}, order = {}, children = {}, value = "", parent = current}
			for k, q, v in rest:gmatch("([%w_:%.%-]+)%s*=%s*([\"'])(.-)%2") do
				node.attributes[k] = unescape(v)
				node.order[#node.order + 1] = k
			end
			if current then current.children[#current.children + 1] = node elseif not top then top = node end
			if not single then stack[#stack + 1] = node end
		end
		pos = b + 1
	end
	return #stack == 0 and top or nil, stack[#stack] and "没有关闭 <" .. stack[#stack].name .. ">"
end
local function writeXML(node, depth, out)
	out[#out + 1] = ("    "):rep(depth) .. "<" .. node.name
	for _, k in ipairs(node.order) do if node.attributes[k] ~= nil then out[#out + 1] = (' %s="%s"'):format(k, escape(node.attributes[k])) end end
	if #node.children == 0 and node.value:match("^%s*$") then out[#out + 1] = " />\n" return end
	out[#out + 1] = ">" .. escape(node.value:match("^%s*(.-)%s*$"))
	if #node.children > 0 then
		out[#out + 1] = "\n"
		for _, c in ipairs(node.children) do writeXML(c, depth + 1, out) end
		out[#out + 1] = ("    "):rep(depth)
	end
	out[#out + 1] = "</" .. node.name .. ">\n"
end
local xmlNodes = setmetatable({}, {__mode = "k"})		-- [userdata] = node
local function wrapNode(node)
	if not node then return false end
	if not node.handle then
		node.handle = newproxy(proto)
		info[node.handle] = {kind = "xmlnode", type = "xml-node", serial = 0, children = {}, handlers = {}, data = {}}
		xmlNodes[node.handle] = node
	end
	return node.handle
end

--------------------------------------------------------------------------------
-- UTF-8
--------------------------------------------------------------------------------
local function decode(s)		-- Code point array and the starting byte of each character
	local out, at, i, n = {}, {}, 1, #s
	while i <= n do
		local b = s:byte(i)
		local len = b < 0x80 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4
		local cp = len == 1 and b or b % (len == 2 and 0x20 or len == 3 and 0x10 or 8)
		for k = 1, len - 1 do cp = cp * 64 + (s:byte(i + k) or 0x80) % 64 end
		out[#out + 1], at[#at + 1] = cp, i
		i = i + len
	end
	at[#at + 1] = n + 1
	return out, at
end
local function encode(cp)
	if cp < 0x80 then return string.char(cp) end
	if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
	if cp < 0x10000 then return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64) end
	return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64, 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end
Sim.utf8char, Sim.decode = encode, decode

local function makeUTF8()
	local u = {charpattern = "[%z\1-\127\194-\244][\128-\191]*"}
	local function range(count, i, j)
		i, j = i or 1, j or -1
		if i < 0 then i = math.max(count + i + 1, 1) elseif i == 0 then i = 1 end
		if j < 0 then j = count + j + 1 elseif j > count then j = count end
		return i, j
	end
	function u.len(s) return #(decode(tostring(s))) end
	function u.sub(s, i, j)
		s = tostring(s)
		local cps, at = decode(s)
		i, j = range(#cps, i, j)
		if i > j then return "" end
		return s:sub(at[i], at[j + 1] - 1)
	end
	function u.char(...)
		local t = {...}
		for k, v in ipairs(t) do t[k] = encode(v) end
		return table.concat(t)
	end
	function u.byte(s, i, j)
		local cps = decode(s)
		i = i or 1
		i, j = range(#cps, i, j or i)
		return unpack(cps, i, j)
	end
	u.codepoint = u.byte
	function u.insert(s, i, sub)
		if sub == nil then return s .. i end
		local count = u.len(s)
		if i < 0 then i = count + i + 1 end
		return u.sub(s, 1, i - 1):sub(1, i <= 1 and 0 or -1) .. sub .. u.sub(s, i)
	end
	function u.remove(s, i, j)
		local cps = decode(s)
		i, j = range(#cps, i or -1, j or -1)
		return (i <= 1 and "" or u.sub(s, 1, i - 1)) .. (j >= #cps and "" or u.sub(s, j + 1))
	end
	local function toChar(s, byte) local _, at = decode(s) for k, b in ipairs(at) do if b >= byte then return k end end return #at end
	local function toByte(s, char) local cps, at = decode(s) if char < 0 then char = math.max(#cps + char + 1, 1) end return at[math.min(char, #at)] or 1 end
	-- A . in a pattern must match one complete character
	local function convert(p) return (p:gsub("%%?.", function(c) if c == "." then return "[%z\1-\127\194-\244][\128-\191]*" end end)) end
	function u.find(s, p, init, plain)
		local r = {s:find(plain and p or p, toByte(s, init or 1), plain)}
		if not r[1] then return nil end
		r[1], r[2] = toChar(s, r[1]), r[2] >= r[1] and toChar(s, r[2] + 1) - 1 or toChar(s, r[1]) - 1
		return unpack(r)
	end
	function u.match(s, p, init) return s:match(p, toByte(s, init or 1)) end
	function u.gmatch(s, p) return s:gmatch(p == "." and convert(p) or p) end
	function u.gsub(s, p, r, n) return s:gsub(p == "." and convert(p) or p, r, n) end
	function u.reverse(s) local c = decode(s) local t = {} for k = #c, 1, -1 do t[#t + 1] = encode(c[k]) end return table.concat(t) end
	u.lower, u.upper, u.fold = string.lower, string.upper, string.lower
	function u.next(s, byte) local _, at = decode(s) for k, b in ipairs(at) do if b > (byte or 0) and k < #at then return b, (decode(s))[k] end end end
	function u.escape(s) return s end
	return u
end

--------------------------------------------------------------------------------
-- Fonts: read the TTF cmap and hmtx directly to get each character's width
--------------------------------------------------------------------------------
local fontFiles = {}
local function loadFace(path)
	if fontFiles[path] ~= nil then return fontFiles[path] end
	local s = content(path)
	if not s or #s < 100 then fontFiles[path] = false return false end
	local function u16(o) local a, b = s:byte(o + 1, o + 2) return a * 256 + b end
	local function u32(o) return u16(o) * 65536 + u16(o + 2) end
	local tables, base = {}, s:sub(1, 4) == "ttcf" and u32(12) or 0
	for i = 0, u16(base + 4) - 1 do tables[s:sub(base + 13 + i * 16, base + 16 + i * 16)] = u32(base + 20 + i * 16) end
	local face = {path = path, units = u16(tables.head + 18), ascent = u16(tables.hhea + 4), descent = 65536 - u16(tables.hhea + 6), cache = {}}
	local count, hmtx = u16(tables.hhea + 34), tables.hmtx
	local cmap, best, bestRank = tables.cmap, nil, 0
	for i = 0, u16(cmap + 2) - 1 do
		local o = cmap + u32(cmap + 8 + i * 8)
		local format = u16(o)
		local rank = format == 12 and 2 or format == 4 and 1 or 0
		if rank > bestRank then best, bestRank = o, rank end
	end
	local function glyph(cp)
		if not best then return 0 end
		if bestRank == 2 then
			local lo, hi = 0, u32(best + 12) - 1
			while lo <= hi do
				local mid = math.floor((lo + hi) / 2)
				local g = best + 16 + mid * 12
				if cp < u32(g) then hi = mid - 1 elseif cp > u32(g + 4) then lo = mid + 1 else return u32(g + 8) + cp - u32(g) end
			end
			return 0
		end
		if cp > 0xFFFF then return 0 end
		local segX2 = u16(best + 6)
		for i = 0, segX2 - 2, 2 do
			if cp <= u16(best + 14 + i) then
				local start = u16(best + 16 + segX2 + i)
				if cp < start then return 0 end
				local delta, ro = u16(best + 16 + segX2 * 2 + i), best + 16 + segX2 * 3 + i
				local offset = u16(ro)
				if offset == 0 then return (cp + delta) % 65536 end
				local g = u16(ro + offset + (cp - start) * 2)
				return g == 0 and 0 or (g + delta) % 65536
			end
		end
		return 0
	end
	function face.advance(cp)		-- Returns nil when the character is missing
		local v = face.cache[cp]
		if v == nil then
			local g = glyph(cp)
			v = g ~= 0 and u16(hmtx + math.min(g, count - 1) * 4) / face.units or false
			face.cache[cp] = v
		end
		return v or nil
	end
	fontFiles[path] = face
	return face
end
Sim.loadFace = loadFace

local FONTS = "/usr/share/fonts/truetype/"
Sim.fontDirectory = os.getenv("SIM_FONTS") or "tests/sim/fonts/"
local STANDARD = {		-- Tahoma, Verdana, etc. used on the real client cannot be brought in; similar-sized substitutes are used
	default = {"DejaVuSansCondensed.ttf", 15}, ["default-bold"] = {"DejaVuSansCondensed-Bold.ttf", 15}, clear = {"DejaVuSans.ttf", 15}, arial = {"LiberationSans-Regular.ttf", 15},
	sans = {"LiberationSans-Bold.ttf", 15}, pricedown = {"LiberationSans-Bold.ttf", 30}, bankgothic = {"DejaVuSans.ttf", 30}, diploma = {"LiberationSerif-Italic.ttf", 30},
	beckett = {"LiberationSerif-Bold.ttf", 30}, unifont = {"DejaVuSansMono.ttf", 14},
}
Sim.fallbacks = {"DejaVuSans.ttf", "fallback-cjk.ttf"}
local fallbackFaces
local function getFont(font)		-- Returns {faces, height}
	if font == nil or font == false then font = "default" end
	if type(font) == "string" then
		local s = STANDARD[font]
		if not s then return nil end
		s.faces = s.faces or {loadFace(Sim.fontDirectory .. s[1])}
		s.height, s.name = s[2], font
		return s
	end
	local i = info[font]
	return i and not i.dead and i.type == "dx-font" and i.font or nil
end
local function advance(font, cp)		-- In pixels, rounded like GDI
	font.widths = font.widths or {}
	local w = font.widths[cp]
	if w then return w end
	local em = font.height / 1.17		-- Font height includes line spacing; the glyph size is about 0.85 times that
	local v
	for _, face in ipairs(font.faces) do v = v or face and face.advance(cp) end
	if not v then
		if not fallbackFaces then
			fallbackFaces = {}
			for _, name in ipairs(Sim.fallbacks) do local f = loadFace(Sim.fontDirectory .. name) if f then fallbackFaces[#fallbackFaces + 1] = f end end
		end
		for _, face in ipairs(fallbackFaces) do v = v or face.advance(cp) end
	end
	if cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0x200E or cp == 0x200F or cp >= 0x064B and cp <= 0x0652 then v = 0 end
	w = math.floor((v or 0.6) * em + 0.5)
	font.widths[cp] = w
	return w
end

-- Arabic joining changes the width: measure using the corresponding presentation glyphs. [letter] = {isolated, final, initial, medial}
local FORMS = {}
do
	local forms = {
		{0x621, 0xFE80, 1}, {0x622, 0xFE81, 2}, {0x623, 0xFE83, 2}, {0x624, 0xFE85, 2}, {0x625, 0xFE87, 2}, {0x626, 0xFE89, 4}, {0x627, 0xFE8D, 2}, {0x628, 0xFE8F, 4}, {0x629, 0xFE93, 2},
		{0x62A, 0xFE95, 4}, {0x62B, 0xFE99, 4}, {0x62C, 0xFE9D, 4}, {0x62D, 0xFEA1, 4}, {0x62E, 0xFEA5, 4}, {0x62F, 0xFEA9, 2}, {0x630, 0xFEAB, 2}, {0x631, 0xFEAD, 2}, {0x632, 0xFEAF, 2},
		{0x633, 0xFEB1, 4}, {0x634, 0xFEB5, 4}, {0x635, 0xFEB9, 4}, {0x636, 0xFEBD, 4}, {0x637, 0xFEC1, 4}, {0x638, 0xFEC5, 4}, {0x639, 0xFEC9, 4}, {0x63A, 0xFECD, 4}, {0x641, 0xFED1, 4},
		{0x642, 0xFED5, 4}, {0x643, 0xFED9, 4}, {0x644, 0xFEDD, 4}, {0x645, 0xFEE1, 4}, {0x646, 0xFEE5, 4}, {0x647, 0xFEE9, 4}, {0x648, 0xFEED, 2}, {0x649, 0xFEEF, 2}, {0x64A, 0xFEF1, 4},
	}
	for _, f in ipairs(forms) do FORMS[f[1]] = {f[2], f[3]} end
end
local function isMark(cp) return cp >= 0x64B and cp <= 0x65F or cp == 0x670 end
local function shape(cps)		-- Only used to measure width; order is unchanged
	local hasArabic = false
	for i = 1, #cps do if cps[i] >= 0x621 and cps[i] <= 0x64A then hasArabic = true break end end
	if not hasArabic then return cps end
	local out = {}
	local function neighbour(i, step)
		i = i + step
		while cps[i] and isMark(cps[i]) do i = i + step end
		return cps[i], i
	end
	local i = 1
	while i <= #cps do
		local cp, form = cps[i], FORMS[cps[i]]
		if form then
			local before, after, afterIndex = neighbour(i, -1), neighbour(i, 1)
			local joinsBefore = before == 0x200D or before == 0x640 or FORMS[before] and FORMS[before][2] == 4
			local joinsAfter = form[2] == 4 and (after == 0x200D or after == 0x640 or FORMS[after] and FORMS[after][2] >= 2)
			if cp == 0x644 and (after == 0x622 or after == 0x623 or after == 0x625 or after == 0x627) then		-- lam-alef forms one glyph
				local base = ({[0x622] = 0xFEF5, [0x623] = 0xFEF7, [0x625] = 0xFEF9, [0x627] = 0xFEFB})[after]
				out[#out + 1] = base + (joinsBefore and 1 or 0)
				local _, index = neighbour(i, 1)
				out[#out + 1] = 0x200D
				i = index
			else
				local kind = joinsBefore and joinsAfter and 3 or joinsAfter and 2 or joinsBefore and form[2] >= 2 and 1 or 0
				out[#out + 1] = form[1] + kind
			end
		else
			out[#out + 1] = cp
		end
		i = i + 1
	end
	return out
end

local function measure(font, s)		-- Width of a line of text (before scaling)
	local width = 0
	for _, cp in ipairs(shape((decode(s)))) do
		if cp ~= 10 and cp ~= 13 then width = width + (cp == 9 and advance(font, 32) * 8 or advance(font, cp)) end
	end
	return width
end
Sim.measure, Sim.getFont = measure, getFont

local function breakLines(font, text, width)		-- DT_WORDBREAK: break at spaces; if a single word is too long, break by character
	local lines = {}
	for paragraph in (text .. "\n"):gmatch("(.-)\r?\n") do
		if not width or measure(font, paragraph) <= width then
			lines[#lines + 1] = paragraph
		else
			local cps, at = decode(paragraph)
			local start, i, w, lastBreak = 1, 1, 0, nil
			while i <= #cps do
				local cp = cps[i]
				local a = advance(font, cp)
				if cp == 32 then
					lastBreak = i
				elseif cp >= 0x2E80 and i > start then
					lastBreak = i - 1
				end
				if w + a > width and i > start and cp ~= 32 then
					local cut = lastBreak and lastBreak >= start and lastBreak or i - 1
					lines[#lines + 1] = paragraph:sub(at[start], at[cut + 1] - 1)
					start = cut + 1
					i, w, lastBreak = start, 0, nil
				else
					w = w + a
					i = i + 1
				end
			end
			lines[#lines + 1] = paragraph:sub(at[start])
		end
	end
	return lines
end

--------------------------------------------------------------------------------
-- Image size
--------------------------------------------------------------------------------
local function imageSize(s)
	if s:sub(1, 8) == "\137PNG\r\n\26\n" then
		local a, b, c, d, e, f, g, h = s:byte(17, 24)
		return ((a * 256 + b) * 256 + c) * 256 + d, ((e * 256 + f) * 256 + g) * 256 + h, "png"
	elseif s:sub(1, 4) == "DDS " then
		local a, b, c, d, e, f, g, h = s:byte(13, 20)
		return e + f * 256 + g * 65536, a + b * 256 + c * 65536, "dds"
	elseif s:sub(1, 2) == "\255\216" then
		local i = 3
		while i < #s do
			local m, h1, h2 = s:byte(i + 1), s:byte(i + 2, i + 3)
			if not m then break end
			if m >= 0xC0 and m <= 0xCF and m ~= 0xC4 and m ~= 0xC8 and m ~= 0xCC then
				local a, b, c, d = s:byte(i + 5, i + 8)
				return c * 256 + d, a * 256 + b, "jpeg"
			end
			i = i + 2 + h1 * 256 + h2
		end
	elseif #s >= 8 and #s > 4 then		-- plain: pixels followed by width and height
		local a, b, c, d = s:byte(-4, -1)
		local w, h = a + b * 256, c + d * 256
		if w * h * 4 + 4 == #s then return w, h, "plain" end
	end
	return nil
end

--------------------------------------------------------------------------------
-- Draw instructions
--------------------------------------------------------------------------------
local target, blend = nil, "blend"		-- Current canvas and blend mode
local function op(t)
	t.target, t.blend = target and info[target].serial or 0, blend
	t.stage = Sim.stage
	Sim.ops[#Sim.ops + 1] = t
	Sim.opCount = (Sim.opCount or 0) + 1
end

local function snapshot(material)		-- How the material looks right now. Shader parameters may still change later
	local i = info[material]
	if i.type == "shader" then
		local values = {}
		for k, v in pairs(i.values) do values[k] = info[v] and {texture = info[v].serial} or type(v) == "table" and copy(v) or v end
		return {shader = i.serial, values = values, transform = i.transform and copy(i.transform)}
	end
	return {texture = i.serial}
end

--------------------------------------------------------------------------------
-- The resource's global environment
--------------------------------------------------------------------------------
local STANDARD_LUA = {"assert", "collectgarbage", "error", "getmetatable", "setmetatable", "ipairs", "next", "pairs", "pcall", "xpcall", "rawequal", "rawget", "rawset", "select", "tonumber", "tostring", "type", "unpack", "math", "string", "table", "coroutine", "os", "debug", "gcinfo", "newproxy"}
local MATERIAL = {"texture", "render-target-texture", "screen-source-texture", "shader", "svg", "webbrowser"}

local timers = {}

function Sim.newEnvironment(res)
	local env = {__resource = res}
	res.env = env
	env._G = env
	for _, name in ipairs(STANDARD_LUA) do env[name] = _G[name] end
	env.string = setmetatable({}, {__index = string})
	env.table, env.math, env.debug = setmetatable({}, {__index = table}), setmetatable({}, {__index = math}), setmetatable({}, {__index = debug})
	for k, v in pairs(string) do env.string[k] = v end
	for k, v in pairs(table) do env.table[k] = v end
	for k, v in pairs(math) do env.math[k] = v end
	for k, v in pairs(debug) do env.debug[k] = v end
	-- Functions added to the string table by scripts must also work as ("x"):foo()
	env.string.format = string.format
	setmetatable(env.string, {__newindex = function(t, k, v) rawset(t, k, v) if not string[k] then string[k] = v end end})
	env.os = {clock = os.clock, time = os.time, date = os.date}
	env.utf8 = makeUTF8()
	env.setfenv = function(f, e) return setfenv(type(f) == "number" and f > 0 and f + 1 or f, e) end
	env.getfenv = function(f) if f == 0 then return env end if type(f) == "function" then return getfenv(f) end return getfenv((f or 1) + 1) end
	env.loadstring = function(s, name)
		local f, e = loadstring(s, name)
		if f then setfenv(f, env) end
		return f, e
	end
	env.load = function(f, name) local parts = {} while true do local p = f() if not p or p == "" then break end parts[#parts + 1] = p end return env.loadstring(table.concat(parts), name) end
	env.print = function(...) env.outputDebugString(table.concat({...}, "\t"), 3) end

	env.root, env.guiRoot, env.localPlayer = root, guiRoot, localPlayer
	env.resource, env.resourceRoot = res.handle, res.root
	local w = env		-- Write functions into it

	--==== output ====
	function w.outputDebugString(text, level) Sim.log(level or 3, text, env) return true end
	function w.outputChatBox(text, r, g, b) Sim.log(3, "[聊天框] " .. tostring(text), env) Sim.chat = Sim.chat or {} Sim.chat[#Sim.chat + 1] = tostring(text) trigger("onClientChatMessage", root, tostring(text), r or 231, g or 217, b or 176, 0) return true end
	function w.outputConsole(text) Sim.log(3, "[控制台] " .. tostring(text), env) return true end
	function w.iprint(...) local t = {...} for i = 1, select("#", ...) do t[i] = tostring(t[i]) end Sim.log(3, table.concat(t, " "), env) return true end
	function w.inspect(v) return tostring(v) end

	--==== elements ====
	w.isElement = isElement
	function w.createElement(kind, id)
		if type(kind) ~= "string" then return bad(env, "createElement", "Expected string at argument 1, got " .. type(kind)) end
		local e = make("element", kind, res.dynamicRoot, env)
		info[e].id = id
		return e
	end
	function w.destroyElement(e)
		if not isElement(e) then return bad(env, "destroyElement", "Expected element at argument 1, got " .. type(e)) end
		return destroy(e)
	end
	function w.getElementType(e) if not isElement(e) then return bad(env, "getElementType", "Expected element at argument 1, got " .. type(e)) end return info[e].type end
	function w.getUserdataType(e) local i = info[e] if not i then return type(e) == "userdata" and "userdata" or bad(env, "getUserdataType", "Expected userdata") end return i.kind == "element" and "element" or i.kind == "timer" and "lua-timer" or i.kind == "resource" and "resource-data" or i.kind == "xmlnode" and "xml-node" or i.kind end
	function w.getElementID(e) if not isElement(e) then return bad(env, "getElementID", "Expected element at argument 1") end return info[e].id or "" end
	function w.setElementID(e, id) info[e].id = id return true end
	function w.getElementByID(id) for e, i in pairs(info) do if i.id == id and not i.dead then return e end end return false end
	function w.getElementParent(e) if not isElement(e) then return bad(env, "getElementParent", "Expected element at argument 1") end return info[e].parent or false end
	function w.setElementParent(e, parent)
		if not isElement(e) or not isElement(parent) then return bad(env, "setElementParent", "Expected element") end
		detach(e)
		info[e].parent = parent
		local list = info[parent].children
		list[#list + 1] = e
		return true
	end
	function w.getElementChildren(e, kind) local t = {} for _, c in ipairs(info[e].children) do if not kind or info[c].type == kind then t[#t + 1] = c end end return t end
	function w.getElementChildrenCount(e) return #info[e].children end
	function w.getElementChild(e, n) return info[e].children[n + 1] or false end
	function w.getElementsByType(kind, start)
		local out = {}
		local function walk(e) for _, c in ipairs(info[e].children) do if info[c].type == kind then out[#out + 1] = c end walk(c) end end
		walk(start or root)
		return out
	end
	function w.getElementData(e, key) if not isElement(e) then return bad(env, "getElementData", "Expected element at argument 1, got " .. type(e)) end local v = info[e].data[key] if v == nil then return false end return copy(v) end
	function w.setElementData(e, key, value)
		if not isElement(e) then return bad(env, "setElementData", "Expected element at argument 1, got " .. type(e)) end
		local old = info[e].data[key]
		info[e].data[key] = copy(value)
		if type(value) == "table" or old ~= value then trigger("onClientElementDataChange", e, key, old, value) end
		return true
	end
	function w.removeElementData(e, key) info[e].data[key] = nil return true end
	function w.getAllElementData(e) return copy(info[e].data) end
	function w.getElementPosition(e) if not isElement(e) then return bad(env, "getElementPosition", "Expected element at argument 1") end local i = info[e] return i.x, i.y, i.z end
	function w.setElementPosition(e, x, y, z) local i = info[e] i.x, i.y, i.z = x, y, z return true end
	function w.getElementRotation(e) local i = info[e] return i.rx or 0, i.ry or 0, i.rz or 0 end
	function w.setElementRotation(e, x, y, z) local i = info[e] i.rx, i.ry, i.rz = x, y, z return true end
	function w.getElementMatrix(e) local i = info[e] return {{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {i.x, i.y, i.z, 1}} end
	function w.getElementDimension(e) return info[e].dimension end
	function w.setElementDimension(e, v) info[e].dimension = v return true end
	function w.getElementInterior(e) return info[e].interior end
	function w.setElementInterior(e, v) info[e].interior = v return true end
	function w.isElementStreamedIn(e) return true end
	function w.isElementOnScreen(e) return true end
	function w.getElementModel(e) return info[e].model or 0 end
	function w.isElementAttached() return false end
	function w.getPlayerName(p) return info[p] and info[p].name or false end
	function w.getLocalPlayer() return localPlayer end
	function w.getRootElement() return root end
	function w.getCamera() if not Sim.camera then Sim.camera = make("element", "camera", root) end return Sim.camera end
	function w.getCameraMatrix() return 0, 0, 5, 0, 10, 5, 0, 70 end
	function w.getCameraInterior() return 0 end
	function w.getScreenFromWorldPosition(x, y, z) if y <= 0 then return false end local d = y local f = Sim.width / 2 / math.tan(math.rad(35)) return Sim.width / 2 + x / d * f, Sim.height / 2 - (z - 5) / d * f, d end
	function w.getWorldFromScreenPosition(x, y, d) local f = Sim.width / 2 / math.tan(math.rad(35)) return (x - Sim.width / 2) / f * d, d, 5 - (y - Sim.height / 2) / f * d end
	function w.isLineOfSightClear() return true end
	function w.processLineOfSight() return false end
	function w.hasElementDataSubscriber() return false end

	function w.getElementAlpha(e) return info[e].alpha or 255 end
	function w.setElementAlpha(e, v) info[e].alpha = v return true end
	function w.getElementHealth(e) return info[e].health or 100 end
	function w.getPedArmor(e) return info[e].armor or 0 end
	function w.getPedStat() return 569 end
	function w.getElementVelocity(e) return 0, 0, 0 end
	function w.getPlayerNametagColor() return 255, 255, 255 end
	function w.getPlayerPing() return 20 end
	function w.getPlayerTeam() return false end
	function w.getPedOccupiedVehicle(p) return info[p].vehicle or false end
	function w.isPedInVehicle(p) return info[p].vehicle and true or false end
	function w.isPedDead() return false end
	function w.getCameraTarget() return localPlayer end
	function w.createPed(model, x, y, z) local e = make("element", "ped", res.dynamicRoot, env) local i = info[e] i.model, i.x, i.y, i.z = model, x, y, z return e end
	function w.createObject(model, x, y, z) local e = make("element", "object", res.dynamicRoot, env) local i = info[e] i.model, i.x, i.y, i.z = model, x, y, z return e end
	function w.createVehicle(model, x, y, z) local e = make("element", "vehicle", res.dynamicRoot, env) local i = info[e] i.model, i.x, i.y, i.z = model, x, y, z return e end
	function w.createColSphere(x, y, z) return w.createElement("colshape") end
	function w.createMarker(x, y, z) return w.createElement("marker") end
	function w.engineLoadTXD() return w.createElement("txd") end
	function w.engineLoadDFF() return w.createElement("dff") end
	function w.engineLoadCOL() return w.createElement("col") end
	function w.engineRequestModel() Sim.nextModel = (Sim.nextModel or 20000) + 1 return Sim.nextModel end
	function w.getVehicleName() return "Infernus" end
	function w.getVehicleNameFromModel() return "Infernus" end
	function w.getVehicleColor() return 255, 255, 255, 255, 255, 255 end
	function w.getGroundPosition() return 0 end
	function w.getTime() return 12, 0 end
	function w.getGameSpeed() return 1 end
	function w.getNetworkStats() return {packetlossLastSecond = 0, packetlossTotal = 0} end

	--==== events ====
	function w.addEvent(name) if type(name) ~= "string" then return bad(env, "addEvent", "Expected string at argument 1") end if isBuiltinEvent[name] then return false end Sim.events = Sim.events or {} Sim.events[name] = true return true end
	function w.addEventHandler(name, e, fn, propagate, priority)
		if type(name) ~= "string" then return bad(env, "addEventHandler", "Expected string at argument 1, got " .. type(name)) end
		if not isElement(e) then return bad(env, "addEventHandler", "Expected element at argument 2, got " .. type(e)) end
		if type(fn) ~= "function" then return bad(env, "addEventHandler", "Expected function at argument 3, got " .. type(fn)) end
		if not isBuiltinEvent[name] and not (Sim.events and Sim.events[name]) then error("addEventHandler: 事件 " .. name .. " 不存在，要先 addEvent") end
		local list = info[e].handlers[name] or {}
		info[e].handlers[name] = list
		for _, h in ipairs(list) do if h.fn == fn and h.env == env then return bad(env, "addEventHandler", "'" .. name .. "' with this function is already handled") end end
		local kind, extra = tostring(priority or "normal"):match("^(%a+)([%+%-]?%d*%.?%d*)$")
		local rank = (PRIORITY[kind] or 2) * 1000 - (tonumber((extra or ""):gsub("^%+", ""), 10) or 0)
		local h = {fn = fn, env = env, propagate = propagate ~= false, rank = rank}
		local at = #list + 1
		while at > 1 and list[at - 1].rank > rank do at = at - 1 end
		table.insert(list, at, h)
		return true
	end
	function w.removeEventHandler(name, e, fn)
		local list = isElement(e) and info[e].handlers[name]
		for i, h in ipairs(list or {}) do if h.fn == fn and h.env == env then h.removed = true table.remove(list, i) return true end end
		return false
	end
	function w.triggerEvent(name, e, ...)
		if type(name) ~= "string" then return bad(env, "triggerEvent", "Expected string at argument 1, got " .. type(name)) end
		if not isElement(e) then return bad(env, "triggerEvent", "Expected element at argument 2, got " .. type(e)) end
		if not isBuiltinEvent[name] and not (Sim.events and Sim.events[name]) then error("triggerEvent: 事件 " .. name .. " 不存在，要先 addEvent") end
		return trigger(name, e, ...)
	end
	function w.triggerServerEvent(name, e, ...) Sim.sent = Sim.sent or {} Sim.sent[#Sim.sent + 1] = {name, ...} return true end
	w.triggerLatentServerEvent = w.triggerServerEvent
	function w.cancelEvent(v) cancelled = v ~= false return true end
	function w.wasEventCancelled() return wasCancelled end
	function w.getEventHandlers(name, e) local t = {} for _, h in ipairs(info[e].handlers[name] or {}) do if h.env == env then t[#t + 1] = h.fn end end return t end

	--==== timers and time ====
	function w.getTickCount() return math.floor(Sim.now) end
	function w.setTimer(fn, interval, times, ...)
		if type(fn) ~= "function" then return bad(env, "setTimer", "Expected function at argument 1") end
		local t = make("timer", "lua-timer", nil, env)
		local i = info[t]
		i.fn, i.interval, i.left, i.at, i.args, i.count = fn, math.max(interval, 0), times == 0 and math.huge or times, Sim.now + interval, {...}, select("#", ...)
		timers[#timers + 1] = t
		return t
	end
	function w.isTimer(t) local i = info[t] return i ~= nil and i.kind == "timer" and not i.dead end
	function w.killTimer(t) if not w.isTimer(t) then return bad(env, "killTimer", "Expected lua-timer at argument 1") end info[t].dead = true return true end
	function w.resetTimer(t) if not w.isTimer(t) then return bad(env, "resetTimer", "Expected lua-timer at argument 1") end info[t].at = Sim.now + info[t].interval return true end
	function w.getTimers() local out = {} for _, t in ipairs(timers) do if info[t].env == env and not info[t].dead then out[#out + 1] = t end end return out end
	function w.getTimerDetails(t) if not w.isTimer(t) then return false end local i = info[t] return i.at - Sim.now, i.left == math.huge and 0 or i.left, i.interval end
	function w.setTimerPaused() return true end
	function w.getRealTime(seconds) local d = os.date("*t", seconds or 1700000000 + Sim.now / 1000) return {second = d.sec, minute = d.min, hour = d.hour, monthday = d.day, month = d.month - 1, year = d.year - 1900, weekday = d.wday - 1, yearday = d.yday - 1, isdst = 0, timestamp = seconds or 1700000000 + math.floor(Sim.now / 1000)} end

	--==== resources ====
	w.exports = setmetatable({}, {__index = function(_, name)
		local other = type(name) == "string" and Sim.resources[name] or info[name] and info[name].resource
		if not other then Sim.log(2, "exports: 没有资源 " .. tostring(name), env) return nil end
		return setmetatable({}, {__index = function(_, fn)
			return function(_, ...) return w.call(other.handle, fn, ...) end
		end})
	end, __call = function() return true end})
	function w.call(handle, fn, ...)
		local other = info[handle] and info[handle].resource
		if not other or not other.running then return bad(env, "call", "资源没有运行") end
		if not other.exports[fn] then return bad(env, "call", "failed to call '" .. other.name .. ":" .. tostring(fn) .. "' [没有导出]") end
		local target = other.env
		local args, n = copyAll(...)
		if Sim.onCall then Sim.onCall(other.name, fn, args, n, env) end
		local oldRes, oldRoot = rawget(target, "sourceResource"), rawget(target, "sourceResourceRoot")
		target.sourceResource, target.sourceResourceRoot = res.handle, res.root
		local f = target[fn]
		if type(f) ~= "function" then Sim.log(1, "导出的函数不存在 " .. other.name .. ":" .. fn, env) return false end
		local result = {protected(target, f, unpack(args, 1, n))}
		target.sourceResource, target.sourceResourceRoot = oldRes, oldRoot
		if not result[1] then return bad(env, "call", "failed to call '" .. other.name .. ":" .. fn .. "'") end
		local count = table.maxn(result)
		return unpack((copyAll(unpack(result, 2, count))), 1, count - 1)
	end
	function w.getThisResource() return res.handle end
	function w.getResourceRootElement(r) if not r then return res.root end local o = info[r] and info[r].resource return o and o.root or false end
	function w.getResourceDynamicElementRoot(r) local o = r and info[r].resource or res return o.dynamicRoot end
	function w.getResourceName(r) local o = info[r] and info[r].resource if not o then return bad(env, "getResourceName", "Expected resource-data at argument 1, got " .. type(r)) end return o.name end
	function w.getResourceFromName(name) local o = Sim.resources[name] return o and o.handle or false end
	function w.getResourceState(r) local o = info[r].resource return o.running and "running" or "loaded" end
	function w.getResources() local t = {} for _, o in pairs(Sim.resources) do t[#t + 1] = o.handle end return t end
	function w.getResourceExportedFunctions(r) local t = {} for k in pairs(info[r or res.handle].resource.exports) do t[#t + 1] = k end return t end
	function w.getResourceConfig(path) return w.xmlLoadFile(path) end
	function w.getVersion() return {number = 0x160, mta = "1.6", name = "MTA:SA Client", netcode = 1, os = "Windows", type = "Release", tag = "", sortable = "1.6.0-9.23000.0"} end
	function w.isObjectInACLGroup() return false end
	function w.hasObjectPermissionTo() return true end

	--==== commands and keys ====
	function w.addCommandHandler(name, fn) Sim.commands = Sim.commands or {} Sim.commands[name] = {env = env, fn = fn} return true end
	function w.executeCommandHandler(name, args) return Sim.command(name .. " " .. (args or "")) end
	function w.bindKey(key, state, fn, ...) Sim.binds = Sim.binds or {} Sim.binds[#Sim.binds + 1] = {key = key, state = state, fn = fn, env = env, args = {...}} return true end
	function w.unbindKey(key, state, fn) for i = #(Sim.binds or {}), 1, -1 do local b = Sim.binds[i] if b.key == key and b.env == env and (not state or b.state == state) and (not fn or b.fn == fn) then table.remove(Sim.binds, i) end end return true end
	function w.getKeyState(key) return Sim.keys and Sim.keys[key] or false end
	function w.toggleControl() return true end
	function w.toggleAllControls() return true end

	--==== cursor and screen ====
	function w.guiGetScreenSize() return Sim.width, Sim.height end
	function w.isCursorShowing() return Sim.cursor.showing end
	function w.showCursor(state)		-- Each resource computes its own; if any one wants to show it, show it
		Sim.cursorBy = Sim.cursorBy or {}
		Sim.cursorBy[res.name] = state and true or nil
		Sim.cursor.showing = next(Sim.cursorBy) ~= nil
		return true
	end
	function w.getCursorPosition() if not Sim.cursor.showing then return false end return Sim.cursor.x / Sim.width, Sim.cursor.y / Sim.height, 0, 0, 0 end
	function w.setCursorPosition(x, y) Sim.cursor.x, Sim.cursor.y = x, y return true end
	function w.getCursorAlpha() return Sim.cursor.alpha end
	function w.setCursorAlpha(v) Sim.cursor.alpha = v return true end
	function w.getLocalization() return {code = "en_US", name = "English (United States)"} end
	function w.getColorFilter() return 0, 0, 0, 0, 0, 0, 0, 0 end
	function w.isMainMenuActive() return false end
	function w.isConsoleActive() return false end
	function w.isChatBoxInputActive() return false end
	-- Native chat box: Sim.chatBox = { visible, blocked = input disallowed }. Settings use MTA defaults; Sim.chatLayout can change them
	function w.showChat(visible, blocked) Sim.chatBox = { visible = visible, blocked = blocked or false } return true end
	function w.isChatVisible() return not Sim.chatBox or Sim.chatBox.visible end
	function w.getChatboxLayout()
		local out = { chat_font = 2, chat_lines = 10, chat_color = { 0, 0, 0, 0 }, chat_text_color = { 172, 213, 254, 255 }, chat_scale = { 1, 1 }, chat_position_offset_x = 0.0125, chat_position_offset_y = 0.015,
			chat_position_horizontal = 0, chat_position_vertical = 0, chat_text_alignment = 0, chat_width = 1.5, chat_css_style_text = 0, chat_css_style_background = 0, chat_line_life = 12000, chat_line_fade_out = 3000 }
		for k, v in pairs(Sim.chatLayout or {}) do out[k] = v end
		return out
	end
	function w.getCommandsBoundToKey(key, state)
		local out = {}
		if state ~= "up" then
			for name, command in pairs({ t = "chatbox", y = "chatbox", pgup = "chatscrollup", pgdn = "chatscrolldown" }) do if name == key then out[command] = "" end end
		end
		for _, b in ipairs(Sim.binds or {}) do if type(b.fn) == "string" and b.key == key and (not state or b.state == state) then out[b.fn] = b.args[1] or "" end end
		return out
	end
	function w.downloadFile(path)
		if content(resolve(env, path)) == nil then return bad(env, "downloadFile", "file is not in meta.xml: " .. tostring(path)) end
		w.setTimer(function() trigger("onClientFileDownloadComplete", env.resourceRoot, path, true, env.resource) end, 50, 1)
		return true
	end
	function w.isTransferBoxActive() return false end
	function w.isMTAWindowActive() return false end
	function w.isMTAWindowFocused() return true end
	function w.setClipboard(text) Sim.clipboard = text return true end
	function w.getFPSLimit() return 60 end
	-- CJ's clothes: pretend each slot has 20 items, with names about as long as in the game
	function w.getClothesByTypeIndex(slot, i) if i < 0 or i > 19 then return false end return ({[0] = "tshirtwhite", [2] = "jeansdenim", [3] = "sneakerbincblk", [13] = "dogtag", [14] = "watchcro", [15] = "glasses03dark", [16] = "bandblack2"})[slot] .. (i == 0 and "" or i), ({[0] = "tshirt", [2] = "jeans", [3] = "sneaker"})[slot] or "neck" end
	function w.playSound(path) local e = make("element", "sound", res.dynamicRoot, env) Sim.sounds = Sim.sounds or {} Sim.sounds[#Sim.sounds + 1] = path return e end
	function w.playSoundFrontEnd() return true end
	function w.setSoundVolume() return true end
	function w.getPerformanceStats() return {}, {} end

	--==== GUI (only input fields need behavior) ====
	local function gui(kind, text, parent)
		local e = make("element", kind, parent and isElement(parent) and parent or res.guiRoot, env)
		local i = info[e]
		i.isGui, i.text, i.caret, i.selection, i.selectionLength, i.visible, i.enabled, i.properties, i.maxLength = true, text or "", 0, 0, 0, true, true, {}, 65535
		return e
	end
	function w.guiCreateEdit(x, y, sw, sh, text, relative, parent) return gui("gui-edit", text, parent) end
	function w.guiCreateMemo(x, y, sw, sh, text, relative, parent) return gui("gui-memo", text, parent) end
	function w.guiCreateLabel(x, y, sw, sh, text, relative, parent) return gui("gui-label", text, parent) end
	function w.guiCreateWindow(x, y, sw, sh, text, relative) return gui("gui-window", text) end
	function w.guiCreateButton(x, y, sw, sh, text, relative, parent) return gui("gui-button", text, parent) end
	function w.guiCreateStaticImage(x, y, sw, sh, path, relative, parent) return gui("gui-staticimage", "", parent) end
	function w.guiGetText(e) if not isElement(e) then return bad(env, "guiGetText", "Expected gui-element at argument 1") end local t = info[e].text if info[e].type == "gui-memo" then return t .. "\n" end return t end		-- The real memo always has one extra newline
	function w.guiSetText(e, text)
		if not isElement(e) then return bad(env, "guiSetText", "Expected gui-element at argument 1") end
		local i = info[e]
		text = tostring(text)
		if i.type == "gui-memo" then text = text:gsub("\r\n", "\n") end
		if i.text == text then return true end
		i.text = text
		local count = #(decode(text))
		i.caret, i.selection, i.selectionLength = math.min(i.caret, count), math.min(i.selection, count), 0
		if i.type == "gui-edit" or i.type == "gui-memo" then trigger("onClientGUIChanged", e, e) end
		return true
	end
	function w.guiFocus(e) if not isElement(e) then return bad(env, "guiFocus", "Expected gui-element at argument 1") end Sim.focus(e) return true end
	w.guiBringToFront = function(e) if not isElement(e) then return bad(env, "guiBringToFront", "Expected gui-element at argument 1") end Sim.focus(e) return true end
	function w.guiBlur(e) if not isElement(e) then return bad(env, "guiBlur", "Expected gui-element at argument 1") end if Sim.focused == e then Sim.focus(nil) end return true end
	function w.guiMoveToBack() return true end
	function w.guiSetVisible(e, v) info[e].visible = v if not v and Sim.focused == e then Sim.focus(nil) end return true end
	function w.guiGetVisible(e) return info[e].visible end
	function w.guiSetEnabled(e, v) info[e].enabled = v return true end
	function w.guiGetEnabled(e) return info[e].enabled end
	function w.guiSetAlpha() return true end
	function w.guiSetPosition(e, x, y) info[e].gx, info[e].gy = x, y return true end
	function w.guiSetSize(e, x, y) info[e].gw, info[e].gh = x, y return true end
	function w.guiGetSize(e) return info[e].gw or 100, info[e].gh or 20 end
	function w.guiSetProperty(e, k, v) if not isElement(e) then return bad(env, "guiSetProperty", "Expected gui-element at argument 1") end local i = info[e] 
		local count = i.text and #(decode(i.text)) or 0
		v = tostring(v)
		if k == "MaxTextLength" then i.maxLength = tonumber(v)
		elseif k == "CaratIndex" then i.caret = math.min(count, tonumber(v))
		elseif k == "SelectionStart" then i.selection = math.min(count, tonumber(v))
		elseif k == "SelectionLength" then i.selectionLength = math.max(0, math.min(count - i.selection, tonumber(v)))
		else i.properties[k] = v end
		return true
	end
	function w.guiGetProperty(e, k) return info[e].properties[k] or "" end
	function w.guiEditSetCaretIndex(e, v) local i = info[e] i.caret = math.max(0, math.min(math.floor(v), #(decode(i.text)))) return true end
	function w.guiEditGetCaretIndex(e) return info[e].caret end
	w.guiMemoSetCaretIndex, w.guiMemoGetCaretIndex, w.guiEditSetCaretPosition, w.guiEditGetCaretPosition = w.guiEditSetCaretIndex, w.guiEditGetCaretIndex, w.guiEditSetCaretIndex, w.guiEditGetCaretIndex
	function w.guiEditSetMaxLength(e, v) info[e].maxLength = v return true end
	function w.guiEditSetMasked(e, v) info[e].masked = v return true end
	function w.guiEditSetReadOnly(e, v) info[e].readOnly = v return true end
	w.guiMemoSetReadOnly = w.guiEditSetReadOnly
	function w.guiEditIsReadOnly(e) return info[e].readOnly or false end
	function w.guiSetInputMode(mode) Sim.inputMode = mode return true end
	function w.guiGetInputMode() return Sim.inputMode or "allow_binds" end
	function w.guiSetInputEnabled(v) Sim.inputEnabled = v return true end
	function w.guiGetInputEnabled() return Sim.isTyping() end
	function w.guiGetCursorType() return "arrow" end

	--==== files ====
	local function file(full, readOnly)
		local f = newproxy(proto)
		info[f] = {kind = "element", type = "file", serial = 0, children = {}, handlers = {}, data = {}, full = full, content = content(full) or "", pos = 0, readOnly = readOnly}
		return f
	end
	local function opened(f, name) local i = info[f] if not i or i.type ~= "file" or i.dead then return nil, bad(env, name, "Expected file at argument 1, got " .. type(f)) end return i end
	function w.fileExists(path) return content(resolve(env, path)) ~= nil end
	function w.fileOpen(path, readOnly) local full = resolve(env, path) if content(full) == nil then return bad(env, "fileOpen", "Unable to load file '" .. tostring(path) .. "'") end return file(full, readOnly) end
	function w.fileCreate(path) local full = resolve(env, path) if not full then return false end Sim.files[full] = "" return file(full) end
	function w.fileClose(f) local i = opened(f, "fileClose") if not i then return false end i.dead = true return true end
	function w.fileGetSize(f) local i = opened(f, "fileGetSize") return i and #i.content end
	function w.fileRead(f, n) local i = opened(f, "fileRead") if not i then return false end local s = i.content:sub(i.pos + 1, i.pos + n) i.pos = i.pos + #s return s end
	function w.fileGetContents(f) local i = opened(f, "fileGetContents") return i and i.content end
	function w.fileWrite(f, ...) local i = opened(f, "fileWrite") if not i or i.readOnly then return false end local s = table.concat({...}) i.content = i.content:sub(1, i.pos) .. s .. i.content:sub(i.pos + #s + 1) i.pos = i.pos + #s Sim.files[i.full] = i.content return #s end
	function w.fileSetPos(f, p) local i = opened(f, "fileSetPos") if not i then return false end i.pos = math.min(p, #i.content) return i.pos end
	function w.fileGetPos(f) return info[f].pos end
	function w.fileIsEOF(f) return info[f].pos >= #info[f].content end
	function w.fileFlush() return true end
	function w.fileGetPath(f) return info[f].full end
	function w.fileDelete(path) local full = resolve(env, path) if content(full) == nil then return bad(env, "fileDelete", "File doesn't exist") end Sim.files[full] = false return true end
	function w.fileRename(a, b) Sim.files[resolve(env, b)] = content(resolve(env, a)) Sim.files[resolve(env, a)] = false return true end
	function w.fileCopy(a, b) local s = content(resolve(env, a)) if not s then return false end Sim.files[resolve(env, b)] = s return true end

	--==== XML ====
	local function node(h) return xmlNodes[h] end
	function w.xmlLoadString(s) return wrapNode(parseXML(s)) end
	w.xmlLoadStr = nil
	function w.xmlLoadFile(path) local full = resolve(env, path) local s = content(full) local n = s and parseXML(s) if not n then return false end n.file = full return wrapNode(n) end
	function w.xmlCreateFile(path, name) return wrapNode({name = name, attributes = {}, order = {}, children = {}, value = "", file = resolve(env, path)}) end
	function w.xmlSaveFile(h) local n, out = node(h), {} writeXML(n, 0, out) Sim.files[n.file] = table.concat(out) return true end
	function w.xmlUnloadFile() return true end
	function w.xmlCopyFile(h, path) return w.xmlCreateFile(path, node(h).name) end
	function w.xmlCreateChild(h, name) local n = node(h) if not n then return bad(env, "xmlCreateChild", "Expected xml-node at argument 1") end local c = {name = name, attributes = {}, order = {}, children = {}, value = "", parent = n} n.children[#n.children + 1] = c return wrapNode(c) end
	function w.xmlDestroyNode(h) local n = node(h) for i, c in ipairs(n.parent.children) do if c == n then table.remove(n.parent.children, i) return true end end return false end
	function w.xmlFindChild(h, name, index) local n = index or 0 for _, c in ipairs(node(h).children) do if c.name == name then if n == 0 then return wrapNode(c) end n = n - 1 end end return false end
	function w.xmlNodeGetChildren(h, index) local n = node(h) if not n then return bad(env, "xmlNodeGetChildren", "Expected xml-node at argument 1") end if index then return wrapNode(n.children[index + 1]) end local t = {} for i, c in ipairs(n.children) do t[i] = wrapNode(c) end return t end
	function w.xmlNodeGetName(h) return node(h).name end
	function w.xmlNodeSetName(h, v) node(h).name = v return true end
	function w.xmlNodeGetValue(h) return node(h).value end
	function w.xmlNodeSetValue(h, v) node(h).value = tostring(v) return true end
	function w.xmlNodeGetParent(h) return wrapNode(node(h).parent) end
	function w.xmlNodeGetAttribute(h, k) local n = node(h) if not n then return bad(env, "xmlNodeGetAttribute", "Expected xml-node at argument 1") end local v = n.attributes[k] if v == nil then return false end return v end
	function w.xmlNodeGetAttributes(h) return copy(node(h).attributes) end
	function w.xmlNodeSetAttribute(h, k, v) local n = node(h) if n.attributes[k] == nil then n.order[#n.order + 1] = k end if v == nil then n.attributes[k] = nil else n.attributes[k] = tostring(v) end return true end

	--==== strings and encoding ====
	function w.split(s, sep) if type(sep) == "number" then sep = string.char(sep) end local t = {} for part in tostring(s):gmatch("[^" .. sep:gsub("[%]%^%-%%]", "%%%0") .. "]+") do t[#t + 1] = part end return t end
	function w.gettok(s, n, sep) return w.split(s, sep)[n] or false end
	function w.toJSON(v) return Sim.toJSON(v) end
	function w.fromJSON(s) return Sim.fromJSON(s) end
	function w.hash(kind, s) local h = 5381 for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end return ("%08X"):format(h) end
	function w.md5(s) return w.hash("md5", s) end
	w.sha256 = w.md5
	function w.encodeString(kind, s) return s end
	function w.decodeString(kind, s) return s end
	function w.base64Encode(s) return Sim.base64(s) end
	function w.base64Decode(s) return Sim.unbase64(s) end
	function w.bitAnd(a, b) local r, p = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end return r end
	function w.bitOr(a, b) return a + b - w.bitAnd(a, b) end
	function w.bitXor(a, b) return a + b - 2 * w.bitAnd(a, b) end
	function w.bitLShift(a, n) return (a * 2 ^ n) % 4294967296 end
	function w.bitRShift(a, n) return math.floor(a / 2 ^ n) end
	function w.bitExtract(v, field, width) return math.floor(v / 2 ^ field) % 2 ^ (width or 1) end
	function w.bitReplace(v, r, field, width) local m = 2 ^ (width or 1) return v - w.bitExtract(v, field, width) * 2 ^ field + (r % m) * 2 ^ field end
	function w.bitTest(a, b) return w.bitAnd(a, b) ~= 0 end
	function w.getColorFromString(s)
		local h = tostring(s):match("^#(%x+)$")
		if not h or (#h ~= 6 and #h ~= 8 and #h ~= 3 and #h ~= 4) then return false end
		if #h <= 4 then h = h:gsub(".", "%0%0") end
		return tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16), #h == 8 and tonumber(h:sub(7, 8), 16) or 255
	end
	function w.tocolor(r, g, b, a) return ((math.floor(a or 255) % 256 * 256 + math.floor(r or 0) % 256) * 256 + math.floor(g or 0) % 256) * 256 + math.floor(b or 0) % 256 end
	function w.getEasingValue(p, kind) return Sim.easing(p, kind) end
	function w.interpolateBetween(x1, y1, z1, x2, y2, z2, p, kind) p = Sim.easing(p, kind) return x1 + (x2 - x1) * p, y1 + (y2 - y1) * p, z1 + (z2 - z1) * p end
	function w.getDistanceBetweenPoints2D(a, b, c, d) return ((a - c) ^ 2 + (b - d) ^ 2) ^ 0.5 end
	function w.getDistanceBetweenPoints3D(a, b, c, d, e, f) return ((a - d) ^ 2 + (b - e) ^ 2 + (c - f) ^ 2) ^ 0.5 end
	function w.Vector2(x, y) return {x = x, y = y, getX = function(s) return s.x end, getY = function(s) return s.y end} end
	function w.Vector3(x, y, z) return {x = x, y = y, z = z} end

	--==== dx resources ====
	local function material(e, name)
		if type(e) == "string" then		-- Directly use the file name: loaded on first use
			res.images = res.images or {}
			if not isElement(res.images[e]) then
				local full = resolve(env, e)
				if not content(full) then return nil, bad(env, name, "Can't find file '" .. e .. "'") end
				res.images[e] = w.dxCreateTexture(e)
			end
			return res.images[e]
		end
		if not isOf(e, unpack(MATERIAL)) then return nil, bad(env, name, "Expected material at argument 5, got " .. (info[e] and tostring(info[e].type) .. (info[e].dead and "（已删除）" or "") or type(e))) end
		return e
	end
	function w.dxCreateTexture(a, b, c, d)
		local e, i
		if type(a) == "string" then
			local raw = #a < 300 and not a:find("[%z\1-\31]") and content(resolve(env, a)) or (#a >= 8 and imageSize(a) and a) or nil
			if not raw then return bad(env, "dxCreateTexture", "Can't find file '" .. a:sub(1, 80) .. "'") end
			local tw, th, format = imageSize(raw)
			if not tw then return bad(env, "dxCreateTexture", "无法识别的图片 " .. a:sub(1, 80)) end
			e = make("element", "texture", res.dynamicRoot, env)
			i = info[e]
			i.width, i.height, i.raw, i.format, i.path = tw, th, raw, format, #a < 300 and a or nil
		else
			e = make("element", "texture", res.dynamicRoot, env)
			i = info[e]
			i.width, i.height, i.raw, i.format = a, b, nil, "blank"
		end
		Sim.textures = Sim.textures or {}
		Sim.textures[i.serial] = i
		return e
	end
	function w.dxCreateRenderTarget(tw, th, alpha, format)
		if type(tw) ~= "number" or type(th) ~= "number" then return bad(env, "dxCreateRenderTarget", "Expected number at argument 1") end
		if tw < 1 or th < 1 then return bad(env, "dxCreateRenderTarget", "尺寸不能小于 1：" .. tw .. "x" .. th) end
		local e = make("element", "render-target-texture", res.dynamicRoot, env)
		local i = info[e]
		i.width, i.height, i.alpha, i.isTarget = math.floor(tw), math.floor(th), alpha and true or false, true
		op({kind = "create", id = i.serial, w = i.width, h = i.height, alpha = i.alpha})
		Sim.textures = Sim.textures or {}
		Sim.textures[i.serial] = i
		return e
	end
	function w.dxCreateScreenSource(tw, th)
		local e = make("element", "screen-source-texture", res.dynamicRoot, env)
		local i = info[e]
		i.width, i.height, i.isTarget = math.floor(tw), math.floor(th), true
		op({kind = "create", id = i.serial, w = i.width, h = i.height, alpha = false})
		Sim.textures = Sim.textures or {}
		Sim.textures[i.serial] = i
		return e
	end
	function w.dxUpdateScreenSource(e) op({kind = "copy", id = info[e].serial}) return true end
	function w.dxCreateFont(path, size, bold)
		local full = resolve(env, path)
		if not content(full) then return bad(env, "dxCreateFont", "Can't find file '" .. tostring(path) .. "'") end
		local e = make("element", "dx-font", res.dynamicRoot, env)
		info[e].font = {faces = {loadFace(full)}, height = math.floor(math.max(5, math.min(math.floor(size or 9), 150)) * 1.75), path = full, bold = bold}
		return e
	end
	function w.dxCreateShader(source, a, b, c, d)
		if type(source) ~= "string" then return bad(env, "dxCreateShader", "Expected string at argument 1, got " .. type(source)) end
		local macros = type(a) == "table" and a or nil
		local isRaw = source:find("[\n{;]") ~= nil
		local text, full = source, nil
		if not isRaw then
			full = resolve(env, source)
			text = content(full)
			if not text then return bad(env, "dxCreateShader", "Can't find file '" .. source .. "'") end
		end
		local e = make("element", "shader", res.dynamicRoot, env)
		local i = info[e]
		i.source, i.path, i.directory, i.values, i.macros, i.width, i.height = text, full, (full or res.path .. "/x"):match("^(.*)/"), {}, macros, 1, 1
		Sim.shaders = Sim.shaders or {}
		Sim.shaders[i.serial] = i
		return e, text:match("technique%s+([%w_]+)") or "tec0"
	end
	function w.dxSetShaderValue(e, name, ...)
		if not isOf(e, "shader") then return bad(env, "dxSetShaderValue", "Expected shader at argument 1, got " .. type(e)) end
		if type(name) ~= "string" then return bad(env, "dxSetShaderValue", "Expected string at argument 2") end
		local v = select("#", ...) > 1 and {...} or (...)
		if v == nil then return bad(env, "dxSetShaderValue", "Expected bool at argument 3, got nil") end
		if type(v) == "table" then v = copy(v) for k = 1, table.maxn(v) do if type(v[k]) == "boolean" then v[k] = v[k] and 1 or 0 end end end
		if not info[e].source:find("%f[%w_]" .. name .. "%f[^%w_]") then return false end
		info[e].values[name] = v
		return true
	end
	function w.dxSetShaderTransform(e, ...) info[e].transform = {...} return true end
	function w.dxSetShaderTessellation() return true end
	function w.dxGetMaterialSize(e)
		e = material(e, "dxGetMaterialSize")
		if not e then return false end
		return info[e].width, info[e].height
	end
	function w.dxSetTextureEdge(e, mode, color) if not isOf(e, "texture", "render-target-texture", "screen-source-texture", "svg") then return bad(env, "dxSetTextureEdge", "Expected texture at argument 1") end info[e].edge = mode return true end
	function w.dxGetTexturePixels(a, b)
		local e = type(a) == "number" and b or a
		local i = info[e]
		if i.format == "plain" then return i.raw end
		local s = Sim.decodeImage and Sim.decodeImage(i)
		return s or ("\0"):rep(i.width * i.height * 4) .. string.char(i.width % 256, math.floor(i.width / 256), i.height % 256, math.floor(i.height / 256))
	end
	function w.dxSetTexturePixels(a, b)
		local e, pixels = a, b
		if type(a) == "number" then return true end
		if Sim.edits and Sim.edits[pixels] then
			local edits, parts, at = Sim.edits[pixels], {}, 1
			local list = {}
			for k in pairs(edits) do list[#list + 1] = k end
			table.sort(list)
			for _, k in ipairs(list) do parts[#parts + 1] = pixels:sub(at, k - 1) .. edits[k] at = k + 4 end
			Sim.edits[pixels] = nil
			pixels = table.concat(parts) .. pixels:sub(at)
		end
		local i = info[e]
		i.raw, i.format, i.version = pixels, select(3, imageSize(pixels)) or i.format, (i.version or 0) + 1
		return true
	end
	function w.dxGetPixelsSize(p) local tw, th = imageSize(p) return tw or false, th end
	function w.dxGetPixelsFormat(p) return select(3, imageSize(p)) or false end
	function w.dxConvertPixels(p) return p end
	function w.dxGetPixelColor(p, x, y) local tw, th = imageSize(p) if not tw or x < 0 or y < 0 or x >= tw or y >= th then return false end local o = (math.floor(y) * tw + math.floor(x)) * 4 local b, g, r, a = (Sim.edits and Sim.edits[p] and Sim.edits[p][o + 1] or p:sub(o + 1, o + 4)):byte(1, 4) return r, g, b, a end
	function w.dxSetPixelColor(p, x, y, r, g, b, a)		-- The real client modifies string memory in place; record it here and swap it in when used
		local tw, th = imageSize(p)
		if not tw or x < 0 or y < 0 or x >= tw or y >= th then return false end
		Sim.edits = Sim.edits or {}
		local e = Sim.edits[p] or {}
		Sim.edits[p] = e
		e[(math.floor(y) * tw + math.floor(x)) * 4 + 1] = string.char(b, g, r, a or 255)
		return true
	end
	function w.dxGetStatus() return {VideoCardName = "Sim", VideoCardRAM = 8192, VideoCardPSVersion = "3", VideoMemoryFreeForMTA = 4096, SettingDrawDistance = 100, VideoMemoryUsedByRenderTargets = 0, VideoMemoryUsedByTextures = 0, VideoMemoryUsedByFonts = 0, TestMode = "none", AllowScreenUpload = true, Setting32BitColor = true} end
	function w.svgCreate(tw, th, a, b)
		local e = make("element", "svg", res.dynamicRoot, env)
		local i = info[e]
		local raw, callback = type(a) == "string" and a or nil, type(a) == "function" and a or type(b) == "function" and b or nil
		if raw and not raw:find("<") then raw = content(resolve(env, raw)) if not raw then destroy(e) return bad(env, "svgCreate", "Can't find file") end end
		i.width, i.height, i.svg, i.callback = math.floor(tw), math.floor(th), raw or ('<svg viewBox="0 0 %d %d" xmlns="http://www.w3.org/2000/svg"></svg>'):format(tw, th), callback
		i.format = "svg"
		Sim.textures = Sim.textures or {}
		Sim.textures[i.serial] = i
		if callback then w.setTimer(function() if isElement(e) then callback(e) end end, 0, 1) end
		return e
	end
	function w.svgGetSize(e) return info[e].width, info[e].height end
	function w.svgSetSize(e, tw, th, callback) info[e].width, info[e].height, info[e].version = math.floor(tw), math.floor(th), (info[e].version or 0) + 1 if callback then w.setTimer(function() callback(e) end, 0, 1) end return true end
	function w.svgGetDocumentXML(e) return wrapNode(parseXML(info[e].svg)) end
	function w.svgSetDocumentXML(e, h, callback) local out = {} writeXML(node(h), 0, out) info[e].svg, info[e].version = table.concat(out), (info[e].version or 0) + 1 if callback then w.setTimer(function() callback(e) end, 0, 1) end return true end
	function w.svgSetUpdateCallback(e, f) info[e].callback = f return true end
	function w.createBrowser(tw, th) local e = make("element", "webbrowser", res.dynamicRoot, env) info[e].width, info[e].height = tw, th w.setTimer(function() if isElement(e) then trigger("onClientBrowserCreated", e) end end, 0, 1) return e end
	function w.loadBrowserURL(e, url) info[e].url = url w.setTimer(function() if isElement(e) then trigger("onClientBrowserDocumentReady", e, url) end end, 0, 1) return true end
	function w.executeBrowserJavascript(e, code) info[e].scripts = info[e].scripts or {} table.insert(info[e].scripts, code) return true end
	function w.resizeBrowser(e, tw, th) info[e].width, info[e].height = tw, th return true end
	function w.focusBrowser(e) Sim.browser = e return true end
	function w.getBrowserTitle(e) return info[e].url or "" end
	function w.isBrowserLoading() return false end
	function w.canBrowserNavigateBack() return false end
	w.canBrowserNavigateForward = w.canBrowserNavigateBack
	function w.getBrowserVolume(e) return info[e].volume or 1 end
	-- All input sent to the web page is recorded; scenes can inspect it
	Sim.pageInput = Sim.pageInput or {}
	for _, n in ipairs({"injectBrowserMouseMove", "injectBrowserMouseDown", "injectBrowserMouseUp", "injectBrowserMouseWheel", "setBrowserRenderingPaused"}) do
		w[n] = function(e, ...) table.insert(Sim.pageInput, n:gsub("Browser", ""):gsub("inject", "") .. " " .. table.concat({tostring((...)), tostring((select(2, ...)))}, " ")) return true end
	end
	function w.isBrowserFocused(e) return Sim.browser == e end
	function w.isBrowserDomainBlocked() return false end
	function w.requestBrowserDomains() return true end
	function w.getBrowserURL(e) return info[e].url end
	for _, n in ipairs({"setBrowserVolume", "navigateBrowserBack", "navigateBrowserForward", "reloadBrowserPage"}) do w[n] = function() return true end end
	function w.fetchRemote(url, ...) Sim.requests = Sim.requests or {} Sim.requests[#Sim.requests + 1] = {url = url, env = env, args = {...}} return true end
	function w.getRemoteRequests() return {} end
	function w.abortRemoteRequest() return true end

	--==== dx drawing ====
	function w.dxSetRenderTarget(e, clear)
		if not e then target = nil return true end
		if not isOf(e, "render-target-texture") then target = nil return bad(env, "dxSetRenderTarget", "Expected render-target at argument 1, got " .. (info[e] and info[e].type or type(e))) end
		target = e
		if clear then op({kind = "clear"}) end
		return true
	end
	function w.dxGetRenderTarget() return target or false end
	function w.dxSetBlendMode(mode) if mode ~= "blend" and mode ~= "add" and mode ~= "modulate_add" and mode ~= "overwrite" then return bad(env, "dxSetBlendMode", "Expected blend-mode at argument 1") end blend = mode return true end
	function w.dxGetBlendMode() return blend end
	function w.dxSetAspectRatioAdjustmentEnabled() return true end
	function w.dxDrawRectangle(x, y, rw, rh, color, postGUI)
		if type(x) ~= "number" or type(y) ~= "number" or type(rw) ~= "number" or type(rh) ~= "number" then return bad(env, "dxDrawRectangle", "Expected number") end
		op({kind = "rect", x = x, y = y, w = rw, h = rh, color = color or 0xFFFFFFFF, post = postGUI})
		return true
	end
	function w.dxDrawImage(x, y, iw, ih, m, rot, cx, cy, color, postGUI)
		if type(x) ~= "number" or type(y) ~= "number" or type(iw) ~= "number" or type(ih) ~= "number" then return bad(env, "dxDrawImage", "Expected number") end
		m = material(m, "dxDrawImage")
		if not m then return false end
		op({kind = "image", x = x, y = y, w = iw, h = ih, u = 0, v = 0, uw = 1, vh = 1, material = snapshot(m), rot = rot or 0, cx = cx or 0, cy = cy or 0, color = color or 0xFFFFFFFF, post = postGUI})
		return true
	end
	function w.dxDrawImageSection(x, y, iw, ih, u, v, uw, vh, m, rot, cx, cy, color, postGUI)
		for _, n in ipairs({x or false, y or false, iw or false, ih or false, u or false, v or false, uw or false, vh or false}) do if type(n) ~= "number" then return bad(env, "dxDrawImageSection", "Expected number") end end
		m = material(m, "dxDrawImageSection")
		if not m then return false end
		local mw, mh = info[m].width, info[m].height
		op({kind = "image", x = x, y = y, w = iw, h = ih, u = u / mw, v = v / mh, uw = uw / mw, vh = vh / mh, material = snapshot(m), rot = rot or 0, cx = cx or 0, cy = cy or 0, color = color or 0xFFFFFFFF, post = postGUI})
		return true
	end
	function w.dxDrawLine(x1, y1, x2, y2, color, width, postGUI)
		if type(x1) ~= "number" or type(y1) ~= "number" or type(x2) ~= "number" or type(y2) ~= "number" then return bad(env, "dxDrawLine", "Expected number") end
		op({kind = "line", x = x1, y = y1, w = x2, h = y2, color = color or 0xFFFFFFFF, width = width or 1, post = postGUI})
		return true
	end
	function w.dxDrawCircle(x, y, radius, from, to, color, center, segments, ratio, postGUI) op({kind = "circle", x = x, y = y, r = radius, from = from or 0, to = to or 360, color = color or 0xFFFFFFFF, center = center or color or 0xFFFFFFFF, segments = segments or 32, ratio = ratio or 1, post = postGUI}) return true end
	-- Like MTA, vertices must be one table each: {x, y[, color]}; with a material, u and v follow; the count must be valid for the primitive type
	local function vertices(name, kind, size, ...)
		local list, n = {...}, 0
		for i = 1, select("#", ...) do
			local v = list[i]
			if type(v) ~= "table" then return bad(env, name, "Expected table as vertex " .. i .. ", got " .. type(v)) end
			for k = 1, size == 5 and #v == 4 and 4 or size do if type(v[k]) ~= "number" and not (k == 3 and size == 3) then return bad(env, name, "Expected number in vertex " .. i) end end
			n = i
		end
		if kind == "trianglelist" and (n < 3 or n % 3 ~= 0) or kind == "linelist" and (n < 2 or n % 2 ~= 0) or (kind == "trianglefan" or kind == "trianglestrip") and n < 3 or kind == "linestrip" and n < 2 or n < 1 then
			return bad(env, name, "Wrong number of vertices: " .. n)
		end
		return true
	end
	function w.dxDrawPrimitive(kind, postGUI, ...) if not vertices("dxDrawPrimitive", kind, 3, ...) then return false end op({kind = "primitive", type = kind, vertices = copy({...}), post = postGUI}) return true end
	function w.dxDrawMaterialPrimitive(kind, m, postGUI, ...) m = material(m, "dxDrawMaterialPrimitive") if not m or not vertices("dxDrawMaterialPrimitive", kind, 5, ...) then return false end op({kind = "primitive", type = kind, material = snapshot(m), vertices = copy({...}), post = postGUI}) return true end
	-- Rectangles placed in the world: compute the four corners like CMaterialLine3DBatcher, split into small cells and project to the screen (small cells make perspective error invisible)
	function w.dxDrawMaterialLine3D(x1, y1, z1, x2, y2, z2, m, width, color, ...)
		local args = {...}
		local flip = type(args[1]) == "boolean" and table.remove(args, 1)
		if type(args[1]) == "string" then table.remove(args, 1) end
		m = material(m, "dxDrawMaterialLine3D")
		if not m then return false end
		local fx, fy, fz = args[1], args[2], args[3]
		if not fx then fx, fy, fz = w.getCameraMatrix() end
		local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
		local t = (dx * (fx - x1) + dy * (fy - y1) + dz * (fz - z1)) / (dx * dx + dy * dy + dz * dz)
		local tx, ty, tz = x1 + dx * t - fx, y1 + dy * t - fy, z1 + dz * t - fz
		local lx, ly, lz = dy * tz - dz * ty, dz * tx - dx * tz, dx * ty - dy * tx
		local n = (width or 1) / 2 / math.sqrt(lx * lx + ly * ly + lz * lz)
		lx, ly, lz = lx * n, ly * n, lz * n
		local N, list = 24, {}
		local function corner(u, v)
			local a = u * 2 - 1
			local x, y = w.getScreenFromWorldPosition(x1 + dx * v + lx * a, y1 + dy * v + ly * a, z1 + dz * v + lz * a)
			if not x then return nil end
			return {x, y, color or 0xFFFFFFFF, flip and v or u, flip and 1 - u or v}
		end
		for i = 0, N - 1 do
			for j = 0, N - 1 do
				local a, b, c, d = corner(i / N, j / N), corner((i + 1) / N, j / N), corner(i / N, (j + 1) / N), corner((i + 1) / N, (j + 1) / N)
				if a and b and c and d then for _, p in ipairs({a, b, c, b, d, c}) do list[#list + 1] = p end end
			end
		end
		if list[1] then op({kind = "primitive", type = "trianglelist", material = snapshot(m), vertices = list}) end
		return true
	end
	function w.dxDrawLine3D(x1, y1, z1, x2, y2, z2, color, width)
		local ax, ay, ad = w.getScreenFromWorldPosition(x1, y1, z1)
		local bx, by, bd = w.getScreenFromWorldPosition(x2, y2, z2)
		if ax and bx then op({kind = "line", x = ax, y = ay, w = bx, h = by, color = color or 0xFFFFFFFF, width = math.max(1, (width or 1) * 10 / ((ad + bd) / 2))}) end
		return true
	end
	for _, n in ipairs({"dxDrawMaterialSectionLine3D", "dxDrawPrimitive3D", "dxDrawMaterialPrimitive3D", "dxDrawWiredSphere", "dxDrawModel3D"}) do w[n] = function(...) op({kind = "3d", name = n, args = {...}}) return true end end

	local function fontOf(f, name) local font = getFont(f) if not font then bad(env, name, "Expected font, got " .. (info[f] and (info[f].type .. (info[f].dead and "（已删除）" or "")) or tostring(f))) font = getFont("default") end return font end
	local function strip(s, coded) return coded and s:gsub("#%x%x%x%x%x%x", "") or s end
	function w.dxGetTextWidth(text, scale, font, coded)
		if text == nil then return bad(env, "dxGetTextWidth", "Expected string at argument 1, got nil") end
		if type(font) == "boolean" then font, coded = nil, font end
		-- The system does not count trailing whitespace at line end (zero-width characters count as whitespace too); MTA only adds back the trailing consecutive spaces
		local f, s = fontOf(font, "dxGetTextWidth"), strip(tostring(text), coded)
		local body = #s
		while true do
			if s:sub(body, body) == " " then body = body - 1
			elseif body >= 3 and s:sub(body - 2, body) == "\226\128\142" then body = body - 3
			else break end
		end
		return (measure(f, s:sub(1, body)) + #s:match(" *$") * advance(f, 32)) * (scale or 1)
	end
	function w.dxGetFontHeight(scale, font) return fontOf(font, "dxGetFontHeight").height * (scale or 1) end
	function w.dxGetTextSize(text, width, scaleX, a, b, c, d)
		local scaleY, font, wordBreak, coded = scaleX, a, b, c
		if type(a) == "number" then scaleY, font, wordBreak, coded = a, b, c, d end
		scaleX, scaleY = scaleX or 1, scaleY or 1
		local f = fontOf(font, "dxGetTextSize")
		local lines, widest = breakLines(f, strip(tostring(text), coded), wordBreak and (width or 0) / scaleX or nil), 0
		for _, line in ipairs(lines) do widest = math.max(widest, measure(f, line)) end
		return widest * scaleX, #lines * f.height * scaleY
	end
	function w.dxDrawText(text, left, top, right, bottom, color, scaleX, ...)
		if text == nil then return bad(env, "dxDrawText", "Expected string at argument 1, got nil") end
		if type(left) ~= "number" or type(top) ~= "number" then return bad(env, "dxDrawText", "Expected number at argument 2, got " .. type(left)) end
		local rest = {...}
		local n = select("#", ...)
		local scaleY = scaleX or 1
		if type(rest[1]) == "number" then scaleY = rest[1] for k = 1, n do rest[k] = rest[k + 1] end end
		scaleX = scaleX or 1
		local font, alignX, alignY, clip, wordBreak, postGUI, coded, subPixel, rot, cx, cy = rest[1], rest[2] or "left", rest[3] or "top", rest[4], rest[5], rest[6], rest[7], rest[8], rest[9] or 0, rest[10] or 0, rest[11] or 0
		right, bottom = right or left, bottom or top
		if coded then clip, wordBreak = false, false end
		local f = fontOf(font, "dxDrawText")
		text = tostring(text)
		if text == "" then return true end
		-- Lay out line by line and record. Same as CGraphics::DrawStringQueued: divide coordinates by scale first, round the rectangle, and centering also uses integer division;
		-- fractions are kept only when subPixel; color-coded text takes another path and uses fractions
		local floor = math.floor
		local runs, lineList = {}, breakLines(f, text, wordBreak and (right - left) / scaleX or nil)
		local x1, y1, x2, y2 = left / scaleX, top / scaleY, right / scaleX, bottom / scaleY
		local fx, fy = 0, 0
		if not coded then
			if subPixel then fx, fy = x1 - floor(x1), y1 - floor(y1) end
			x1, y1, x2, y2 = floor(x1), floor(y1), floor(x2), floor(y2)
		end
		local round = coded and function(v) return v end or floor
		local total = #lineList * f.height
		local y = alignY == "center" and y1 + round((y2 - y1 - total) / 2) or alignY == "bottom" and y2 - total or y1
		for _, line in ipairs(lineList) do
			local plain = strip(line, coded)
			local lw = measure(f, plain)
			local x = alignX == "center" and x1 + round((x2 - x1 - lw) / 2) or alignX == "right" and x2 - lw or x1
			local px, py = x + fx, y + fy
			if not subPixel then px, py = floor(px), floor(py) end
			if plain ~= "" then runs[#runs + 1] = {text = coded and line or plain, x = px * scaleX, y = py * scaleY, w = lw * scaleX} end
			y = y + f.height
		end
		left, top, right, bottom = (x1 + fx) * scaleX, (y1 + fy) * scaleY, (x2 + fx) * scaleX, (y2 + fy) * scaleY
		op({kind = "text", text = text, runs = runs, color = color or 0xFFFFFFFF, scaleX = scaleX, scaleY = scaleY, font = f, height = f.height, clip = clip and {left, top, right, bottom} or nil, coded = coded, rot = rot, cx = cx, cy = cy, post = postGUI})
		return true
	end

	setmetatable(env, {__index = function(_, k)
		if type(k) == "string" and isClientFunction[k] then
			Sim.missing[k] = (Sim.missing[k] or 0) + 1
			local f = function() return false end
			rawset(env, k, f)
			return f
		end
		return nil
	end})
	return env
end

--------------------------------------------------------------------------------
-- JSON, easing, base64
--------------------------------------------------------------------------------
function Sim.toJSON(v)
	local function write(x)
		local t = type(x)
		if t == "number" then return x == math.floor(x) and math.abs(x) < 1e15 and ("%d"):format(x) or ("%.14g"):format(x) end
		if t == "string" then return '"' .. x:gsub('[%z\1-\31\\"]', function(c) return ({['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t"})[c] or ("\\u%04x"):format(c:byte()) end) .. '"' end
		if t == "table" then
			local n, isList = 0, true
			for k in pairs(x) do n = n + 1 if type(k) ~= "number" then isList = false end end
			local parts = {}
			if isList and n == #x then for i = 1, n do parts[i] = write(x[i]) end return "[ " .. table.concat(parts, ", ") .. " ]" end
			for k, y in pairs(x) do parts[#parts + 1] = '"' .. tostring(k) .. '": ' .. write(y) end
			return "{ " .. table.concat(parts, ", ") .. " }"
		end
		if info[x] then return ('"^E^%d"'):format(info[x].serial) end
		return x == nil and "null" or tostring(x)
	end
	return "[ " .. write(v) .. " ]"
end
function Sim.fromJSON(s)
	local pos = 1
	local value
	local function space() pos = s:find("[^%s]", pos) or #s + 1 end
	local function str()
		local out = {}
		pos = pos + 1
		while true do
			local c = s:sub(pos, pos)
			if c == '"' or c == "" then pos = pos + 1 return table.concat(out) end
			if c == "\\" then
				local n = s:sub(pos + 1, pos + 1)
				if n == "u" then out[#out + 1] = encode(tonumber(s:sub(pos + 2, pos + 5), 16)) pos = pos + 6
				else out[#out + 1] = ({n = "\n", r = "\r", t = "\t", b = "\b", f = "\f"})[n] or n pos = pos + 2 end
			else out[#out + 1] = c pos = pos + 1 end
		end
	end
	function value()
		space()
		local c = s:sub(pos, pos)
		if c == "[" then
			local t = {} pos = pos + 1 space()
			while s:sub(pos, pos) ~= "]" do if pos > #s then error("json") end t[#t + 1] = value() space() if s:sub(pos, pos) == "," then pos = pos + 1 space() end end
			pos = pos + 1 return t
		elseif c == "{" then
			local t = {} pos = pos + 1 space()
			while s:sub(pos, pos) ~= "}" do if pos > #s then error("json") end local k = str() space() pos = pos + 1 local v = value() t[tonumber(k) or k] = v space() if s:sub(pos, pos) == "," then pos = pos + 1 space() end end
			pos = pos + 1 return t
		elseif c == '"' then return str() end
		local word = s:match("^[%w%.%+%-]+", pos)
		if not word then error("json") end
		pos = pos + #word
		if word == "true" then return true elseif word == "false" then return false elseif word == "null" then return nil end
		return tonumber(word)
	end
	local ok, v = pcall(value)
	if not ok then return nil end
	return s:match("^%s*%[") and type(v) == "table" and unpack(v) or v
end
function Sim.easing(p, kind)
	kind = kind or "Linear"
	if kind == "Linear" then return p end
	local mode, name = kind:match("^(InOut)(%a+)$")
	if not mode then mode, name = kind:match("^(OutIn)(%a+)$") end
	if not mode then mode, name = kind:match("^(In)(%a+)$") end
	if not mode then mode, name = kind:match("^(Out)(%a+)$") end
	local back = 1.70158
	local f = ({Quad = function(t) return t * t end, Elastic = function(t) return t == 0 and 0 or t == 1 and 1 or -(2 ^ (10 * (t - 1))) * math.sin((t - 1.075) * 2 * math.pi / 0.3) end, Back = function(t) return t * t * ((back + 1) * t - back) end, Bounce = function(t) t = 1 - t local r if t < 1 / 2.75 then r = 7.5625 * t * t elseif t < 2 / 2.75 then t = t - 1.5 / 2.75 r = 7.5625 * t * t + 0.75 elseif t < 2.5 / 2.75 then t = t - 2.25 / 2.75 r = 7.5625 * t * t + 0.9375 else t = t - 2.625 / 2.75 r = 7.5625 * t * t + 0.984375 end return 1 - r end})[name]
	if not f then return p end
	if mode == "In" then return f(p) elseif mode == "Out" then return 1 - f(1 - p) end
	if mode == "InOut" then return p < 0.5 and f(p * 2) / 2 or 1 - f(2 - p * 2) / 2 end
	return p < 0.5 and (1 - f(1 - p * 2)) / 2 or 0.5 + f(p * 2 - 1) / 2
end
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function Sim.base64(s)
	local out = {}
	for i = 1, #s, 3 do
		local a, b, c = s:byte(i, i + 2)
		local v = a * 65536 + (b or 0) * 256 + (c or 0)
		for k = 3, 0, -1 do local d = math.floor(v / 64 ^ k) % 64 out[#out + 1] = (k == 1 and not b or k == 0 and not c) and "=" or B64:sub(d + 1, d + 1) end
	end
	return table.concat(out)
end
function Sim.unbase64(s)
	local out, v, bits = {}, 0, 0
	for c in s:gmatch("[%w%+/]") do
		v, bits = v * 64 + B64:find(c, 1, true) - 1, bits + 6
		if bits >= 8 then bits = bits - 8 out[#out + 1] = string.char(math.floor(v / 2 ^ bits) % 256) v = v % 2 ^ bits end
	end
	return table.concat(out)
end

--------------------------------------------------------------------------------
-- Load a resource
--------------------------------------------------------------------------------
function Sim.load(name, path, options)		-- options: {scripts = replace meta.xml's script list, exports = {...}, skip = {[script] = true}}
	options = options or {}
	local res = {name = name, path = path, exports = {}}
	res.handle = make("resource", "resource")
	info[res.handle].resource = res
	res.root = make("element", "resource", root)
	info[res.root].id = name
	res.dynamicRoot = make("element", "map", res.root)
	res.guiRoot = res.dynamicRoot
	Sim.resources[name] = res
	local env = Sim.newEnvironment(res)
	local scripts = options.scripts
	if not scripts then
		scripts = {}
		local meta, reason = parseXML(assert(readDisk(path .. "/meta.xml"), "没有 " .. path .. "/meta.xml"))
		assert(meta, "meta.xml 解析失败 " .. path .. " " .. tostring(reason))
		local listed = {}
		for _, n in ipairs(meta.children) do if n.attributes.src then listed[n.attributes.src] = true end end
		Sim.listed[path] = listed
		for _, n in ipairs(meta.children) do
			local kind = n.attributes.type
			if n.name == "script" and (kind == "client" or kind == "shared") then scripts[#scripts + 1] = n.attributes.src end
			if n.name == "export" and (kind == "client" or kind == "shared") then res.exports[n.attributes["function"]] = true end
		end
	end
	for _, fn in ipairs(options.exports or {}) do res.exports[fn] = true end
	res.running = true
	for _, src in ipairs(scripts) do
		if not (options.skip and options.skip[src]) then
			local text = readDisk(path .. "/" .. src)
			if not text then
				Sim.log(1, name .. "：缺少脚本 " .. src)
			else
				local f, e = loadstring(text:gsub("^\239\187\191", ""), "@" .. name .. "/" .. src)
				if not f then Sim.errors = (Sim.errors or 0) + 1 Sim.log(1, e) else setfenv(f, env) protected(env, f) end
			end
		end
	end
	trigger("onClientResourceStart", res.root, res.handle)
	return env, res
end
function Sim.stop(name)
	local res = Sim.resources[name]
	trigger("onClientResourceStop", res.root, res.handle)
	destroy(res.root)
	res.running, res.env.__stopped = false, true
	for _, t in ipairs(timers) do if info[t].env == res.env then info[t].dead = true end end
	Sim.resources[name] = nil
end
function Sim.run(env, code, name)		-- Execute some code inside a resource
	local f = type(code) == "function" and code or assert(loadstring(code, name or "=scenario"))
	setfenv(f, env)
	return protected(env, f)
end

--------------------------------------------------------------------------------
-- Frames and input
--------------------------------------------------------------------------------
function Sim.step(count, ms)		-- Advance some frames. Only the last frame's screen drawing is kept, but everything on canvases is kept
	for _ = 1, count or 1 do
		ms = ms or 16
		Sim.now = Sim.now + ms
		Sim.frame = Sim.frame + 1
		local n = 0
		for i = 1, #timers do
			local t = timers[i]
			local d = info[t]
			if not d.dead and Sim.now >= d.at then
				d.left = d.left - 1
				d.at = Sim.now + d.interval
				if d.left <= 0 then d.dead = true end
				d.env.sourceTimer = t
				protected(d.env, d.fn, unpack(d.args, 1, d.count))
				d.env.sourceTimer = nil
			end
		end
		for i = 1, #timers do if not info[timers[i]].dead then n = n + 1 timers[n] = timers[i] end end
		for i = #timers, n + 1, -1 do timers[i] = nil end
		target, blend = nil, "blend"
		if #Sim.ops > 30000 then		-- Drop drawings that are no longer used when running long, to save memory
			Sim.keepFrames = Sim.keepFrames or {}
			local frame = 0
			for _, o in ipairs(Sim.ops) do if o.kind == "frame" then frame = o.id end o.frame = frame end
			dofile("tests/sim/export.lua").prune(Sim, Sim.keepFrames, true)
		end
		op({kind = "frame", id = Sim.frame})
		Sim.opCount = 0
		for _, event in ipairs({"onClientPreRender", "onClientHUDRender", "onClientRender"}) do
			Sim.stage = event
			trigger(event, root, event == "onClientPreRender" and ms or nil)
			if target then target = nil end
			if blend ~= "blend" then blend = "blend" end
		end
		Sim.stage = nil
		Sim.lastCount = Sim.opCount
	end
end

function Sim.focus(e)
	local old = Sim.focused
	if old == e then return end
	Sim.focused = e
	if old and isElement(old) then trigger("onClientGUIBlur", old) end
	if e then trigger("onClientGUIFocus", e) end
end

function Sim.move(x, y)
	Sim.cursor.x, Sim.cursor.y = x, y
	trigger("onClientCursorMove", root, x / Sim.width, y / Sim.height, x, y, 0, 0, 0)
end
function Sim.isTyping()		-- Whether the keyboard is given to a GUI input field (guiGetInputEnabled)
	if Sim.inputEnabled or Sim.inputMode == "no_binds" then return true end
	local i = Sim.inputMode == "no_binds_when_editing" and Sim.focused and info[Sim.focused]
	return i and not i.dead and (i.type == "gui-edit" or i.type == "gui-memo") and not i.readOnly or false
end
-- Same as CKeyBinds::ProcessKeyStroke: first check whether typing, then fire onClientKey, and only then check binds.
-- A bind on "release" only triggers if it was already bound when the key went down. Executed commands are recorded in Sim.executed
function Sim.key(key, isDown)
	local toGUI = Sim.isTyping()
	Sim.keys = Sim.keys or {}
	Sim.keys[key] = isDown or nil
	local go = trigger("onClientKey", root, key, isDown and true or false)
	for _, b in ipairs({unpack(Sim.binds or {})}) do
		if b.key == key and type(b.fn) == "string" then
			local changed = (b.pressed or false) ~= (isDown or false)
			b.pressed = isDown or false
			if changed and go and not toGUI and b.state == (isDown and "down" or "up") then Sim.executed = Sim.executed or {} Sim.executed[#Sim.executed + 1] = b.fn .. " " .. (b.args[1] or "") end
		elseif b.key == key and go and not toGUI and (b.state == "both" or b.state == (isDown and "down" or "up")) and type(b.fn) == "function" then
			protected(b.env, b.fn, key, isDown and "down" or "up", unpack(b.args))
		end
	end
	return go
end
function Sim.mouse(button, state)		-- state："down" / "up"
	local isDown = state == "down"
	Sim.key(({left = "mouse1", right = "mouse2", middle = "mouse3"})[button], isDown)
	trigger("onClientClick", root, button, state, Sim.cursor.x, Sim.cursor.y, 0, 0, 0)
end
function Sim.click(x, y, button)
	button = button or "left"
	Sim.move(x, y)
	Sim.step(1)
	Sim.mouse(button, "down")
	Sim.step(1)
	Sim.mouse(button, "up")
	Sim.step(1)
end
function Sim.drag(x1, y1, x2, y2, steps)
	Sim.move(x1, y1)
	Sim.step(1)
	Sim.mouse("left", "down")
	Sim.step(1)
	for i = 1, steps or 5 do
		-- The real cursor only stops on integer pixels
		Sim.move(math.floor(x1 + (x2 - x1) * i / (steps or 5) + 0.5), math.floor(y1 + (y2 - y1) * i / (steps or 5) + 0.5))
		Sim.step(1)
	end
	Sim.step(1)		-- Pause before releasing
	Sim.mouse("left", "up")
	Sim.step(1)
end
function Sim.wheel(isUp, times)
	for _ = 1, times or 1 do
		trigger("onClientKey", root, isUp and "mouse_wheel_up" or "mouse_wheel_down", true)
		Sim.step(1)
	end
end

--[[
CEGUI input field behavior, written following the MTA source:
  · text is replaced first (triggering onClientGUIChanged), then the caret moves, so the caret read inside the event is the old one
  · selection and caret are separate; setting the caret does not clear the selection
]]
local function edit(e, i, text)
	if i.dead or i.readOnly or i.type ~= "gui-edit" and i.type ~= "gui-memo" then return false end
	local cps, at = decode(i.text)
	local from, count = i.selectionLength > 0 and i.selection or i.caret, i.selectionLength
	local before, after = i.text:sub(1, at[from + 1] - 1), i.text:sub(at[from + count + 1])
	local added = #(decode(text))
	if #cps - count + added > i.maxLength or text == "" and count == 0 then return false end
	if count > 0 then i.caret = from end
	i.text, i.selection, i.selectionLength = before .. text .. after, 0, 0
	trigger("onClientGUIChanged", e, e)
	i.caret = math.min(from + added, #(decode(i.text)))		-- Text may have been shortened again inside the event
	return true
end
local function target()
	local e = Sim.focused
	if e and isElement(e) then return e, info[e] end
end
local function guiKey(key)
	local e, i = target()
	if not e or i.type ~= "gui-edit" and i.type ~= "gui-memo" then return end
	local count = #(decode(i.text))
	local keys = Sim.keys or {}
	local ctrl = keys.lctrl or keys.rctrl
	if ctrl and key == "v" then edit(e, i, Sim.clipboard or "")
	elseif ctrl and (key == "c" or key == "x") then
		if i.selectionLength > 0 then
			local _, at = decode(i.text)
			Sim.clipboard = i.text:sub(at[i.selection + 1], at[i.selection + i.selectionLength + 1] - 1)
			if key == "x" then edit(e, i, "") end
		end
	elseif ctrl and key == "a" then i.selection, i.selectionLength = 0, count
	elseif i.readOnly then return
	elseif key == "arrow_l" then i.caret, i.selectionLength = math.max(0, i.caret - 1), 0
	elseif key == "arrow_r" then i.caret, i.selectionLength = math.min(count, i.caret + 1), 0
	elseif key == "home" then i.caret, i.selectionLength = 0, 0
	elseif key == "end" then i.caret, i.selectionLength = count, 0
	elseif key == "backspace" or key == "delete" then
		if i.selectionLength == 0 then
			local at = key == "backspace" and i.caret - 1 or i.caret
			if at < 0 or at >= count then return end
			i.selection, i.selectionLength = at, 1
		end
		edit(e, i, "")
	elseif key == "enter" or key == "num_enter" then
		if i.type == "gui-memo" then edit(e, i, "\n") else trigger("onClientGUIAccepted", e, e) end
	end
end
function Sim.type(text)		-- Keyboard typing, one character at a time
	for _, cp in ipairs((decode(text))) do
		local c = encode(cp)
		Sim.key(#c == 1 and c:lower() or "a", true)
		trigger("onClientCharacter", root, c)
		local e, i = target()
		if e then edit(e, i, c) end
		Sim.step(1)
	end
end
-- IME composition: each step first sends backspaces to delete the previous step's spelling, then writes the new one; confirmation does the same. During this, there is no onClientKey.
-- step is how many frames pass between steps; 0 means squeezed into the same frame
function Sim.compose(steps, final, step)
	local typed = 0
	local function replace(text)
		for _ = 1, typed do
			local e, i = target()
			if e then
				if i.selectionLength == 0 and i.caret > 0 then i.selection, i.selectionLength = i.caret - 1, 1 end
				edit(e, i, "")
			end
		end
		typed = 0
		for _, cp in ipairs((decode(text))) do
			local e, i = target()
			if e then edit(e, i, encode(cp)) end
			typed = typed + 1
		end
		Sim.step(step or 1)
	end
	for _, s in ipairs(steps) do replace(s) end
	replace(final)
	typed = 0
end
-- Press a key. It can be prefixed with "ctrl+", "shift+". onClientKey fires first, the input field always handles it too, and cancelling the event cannot stop that
function Sim.press(keys)
	local held = {}
	for name in keys:gmatch("(%a+)%+") do held[#held + 1] = "l" .. name end
	local key = keys:match("([^+]+)$")
	for _, k in ipairs(held) do Sim.key(k, true) end
	Sim.key(key, true)
	guiKey(key)
	Sim.step(1)
	Sim.key(key, false)
	for _, k in ipairs(held) do Sim.key(k, false) end
	Sim.step(1)
end
-- Hold for ms milliseconds: onClientKey only fires the first time; after that the system repeats every 33 milliseconds, and only GUI input fields receive it
function Sim.hold(keys, ms)
	local held = {}
	for name in keys:gmatch("(%a+)%+") do held[#held + 1] = "l" .. name end
	local key = keys:match("([^+]+)$")
	for _, k in ipairs(held) do Sim.key(k, true) end
	Sim.key(key, true)
	guiKey(key)
	local stop, again = Sim.now + ms, Sim.now + 500
	while Sim.now < stop do
		Sim.step(1)
		while Sim.now >= again do guiKey(key) again = again + 33 end
	end
	Sim.key(key, false)
	for _, k in ipairs(held) do Sim.key(k, false) end
	Sim.step(1)
end
function Sim.paste(text)
	Sim.clipboard = text
	trigger("onClientPaste", root, text)
	Sim.press("ctrl+v")
end
function Sim.command(line)
	local words = {}
	for word in line:gmatch("%S+") do words[#words + 1] = word end
	local c = Sim.commands and Sim.commands[words[1]]
	if not c then return false end
	return protected(c.env, c.fn, unpack(words))
end

return Sim

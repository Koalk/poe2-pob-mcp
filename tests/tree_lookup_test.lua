
local dir = arg[0]:match("^(.*)/[^/]+$") or "."
local root = dir .. "/.."

local failures = 0
local function check(name, cond, detail)
	print((cond and "PASS " or "FAIL ") .. name .. ((not cond and detail) and ("  (" .. detail .. ")") or ""))
	if not cond then failures = failures + 1 end
end

local function show(v)
	if type(v) ~= "table" then return tostring(v) end
	local parts = {}
	for i, x in ipairs(v) do parts[i] = show(x) end
	return "{" .. table.concat(parts, ",") .. "}"
end

StripEscapes = function(s) return s end
for _, name in ipairs({ "dkjson", "base64", "sha2" }) do package.preload[name] = function() return {} end end

local passes = 0
local nodes = {}
local words = { "Iron Will", "Ironhide", "Sharp Edge", "Vitality", "Mana Well", "Heavy Buffer", "Quick Step", "Node" }
for id = 1, 300 do
	if id % 53 ~= 0 then
		local dn = words[id % 8 + 1] .. " " .. (id % 13)
		if id % 5 == 0 then dn = "Vitality" end
		if id % 17 == 0 then dn = "Heavy Buffer" end
		local typ = "Normal"
		if id % 29 == 0 then typ = "Keystone" elseif id % 11 == 0 then typ = "Notable" end
		if id == 1 then typ, dn = "ClassStart", "Marauder" end
		local node = { id = id, dn = dn, type = typ,
			sd = { ("+%d%% to maximum Life"):format(id % 9 * 5), ("Gain %d Iron Reflexes"):format(id % 4) } }
		if id % 37 ~= 0 then
			node.path = {}
			for i = 1, (id * 7) % 6 + 1 do node.path[i] = { id = -i, dn = "p", type = "Normal" } end
		end
		nodes[id] = node
	end
end
nodes[7].sd = nil
nodes[300] = { id = 300, type = "Normal", sd = { "Unnamed" } }

local realPairs = pairs
pairs = function(t) if t == nodes then passes = passes + 1 end return realPairs(t) end

local allocNodes = {}
for id, node in next, nodes do allocNodes[id] = node end

local spec = {
	nodes = nodes,
	allocNodes = allocNodes,
	CountAllocNodes = function() return 0, 0 end,
	CreateUndoState = function() return {} end,
	RestoreUndoState = function() end,
}
local build = { spec = spec }
launch = { main = { mode = "BUILD", newMode = false, modes = { BUILD = build } } }

local bridge = {
	Defer = function(fn) return fn end,
	Fail = function(code, message) error({ code = code, message = message }, 0) end,
	log = function() end,
	scriptDir = root .. "/bridge",
	debug = false,
}
local api = assert(loadfile(root .. "/bridge/PoBMCP/Api.lua"))()(bridge)

local function ids(list)
	local out = {}
	for i, n in ipairs(list) do out[i] = n.id end
	return out
end

local function search(query)
	local r = api.tree_search({ query = query, limit = 15 })
	return ids(r.nodes), r.count
end

local function resolve(ref)
	local ok, r = pcall(api.tree_path_to, { node = ref })
	if ok then return r.node.id end
	return nil, r.code, r.message
end

local searchCases = {
	{ "vitality", "{30,60,90,120,150,180,210,240,270,25,55,115,145,175,205}", 84 },
	{ "iron", "{6,12,18,24,30,36,42,48,54,60,66,72,78,84,90}", 292 },
	{ "heavy buffer", "{102,204,85,187,289,68,170,272,51,153,255,34,136,238,17}", 44 },
	{ "node", "{7,31,79,103,127,151,199,223,247,271,39,63,87,183,207}", 27 },
	{ "+40", "{40}", 1 },
	{ "gain 2", "{6,18,30,42,54,66,78,90,102,114,126,138,150,162,174}", 74 },
	{ "marauder", "{}", 0 },
	{ "zzz", "{}", 0 },
}
for _, c in ipairs(searchCases) do
	local got, count = search(c[1])
	check("tree_search " .. c[1], show(got) == c[2] and count == c[3], show(got) .. " " .. count)
end

local resolveCases = {
	{ "Vitality", 30 }, { "Heavy Buffer", 102 }, { "Sharp Edge 3", 42 }, { "Quick Step 9", 126 },
	{ "Ironhide 4", 121 }, { "42", 42 }, { "137", 137 }, { "mana well 1", 92 },
}
for _, c in ipairs(resolveCases) do
	local id = resolve(c[1])
	check("resolve " .. c[1], id == c[2], tostring(id))
end

local notFound = { "keystone", "unnamed", "marauder", "zzz" }
for _, ref in ipairs(notFound) do
	local id, code = resolve(ref)
	check("resolve not found " .. ref, id == nil and code == "NOT_FOUND", tostring(code))
end
local _, ambiguousCode, ambiguousMessage = resolve("iron")
check("resolve ambiguous iron", ambiguousCode == "AMBIGUOUS" and ambiguousMessage == "several nodes match 'iron': Quick Step 6 (6), Mana Well 12 (12), Sharp Edge 5 (18), Iron Will 11 (24), Vitality (30), Mana Well 10 (36), Sharp Edge 3 (42), Iron Will 9 (48); pass a node id", tostring(ambiguousMessage))

local refs20 = {
	"Vitality", "Heavy Buffer", "Sharp Edge 3", "Quick Step 9", "Ironhide 4", "Mana Well 6", "Node 2",
	"Sharp Edge 11", "Quick Step 5", "Ironhide 12", "Mana Well 8", "Heavy Buffer 7", "Node 10",
	"Vitality", "Sharp Edge 1", "Quick Step 3", "Ironhide 9", "Mana Well 4", "Node 11", "Heavy Buffer 2",
}
passes = 0
local ok, res = pcall(api.tree_allocate, { nodes = refs20 })
local resolvedIds = {}
if ok then
	for i, n in ipairs(res.alreadyAllocated or {}) do resolvedIds[i] = n.id end
end
check("tree_allocate resolves 20 name refs", ok, ok and "" or tostring(type(res) == "table" and res.message or res))
check("tree_allocate 20 name refs ids", show(resolvedIds) == "{30,102,42,126,121,84,223,258,174,129,164,189,127,30,66,198,217,108,271,93}", show(resolvedIds))
check("name index built once per call", passes == 1, "pairs over spec.nodes ran " .. passes .. " times")

if failures > 0 then
	print(failures .. " failed")
	os.exit(1)
end
print("all passed")

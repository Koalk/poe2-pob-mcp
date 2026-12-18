-- Offline check of build_edit_batch change reporting, with a stubbed build (no PoB or PoE needed).
-- Run from the repo root: luajit tests/test_batch_changes.lua

package.preload.dkjson = function() return {} end

local dir = arg[0]:match("^(.*)/[^/]+$") or "."
local analysis = assert(loadfile(dir .. "/../bridge/PoBMCP/Analysis.lua"))()

local failures = 0
local function check(name, cond)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then failures = failures + 1 end
end

local function copy(t)
	local c = {}
	for k, v in pairs(t) do c[k] = v end
	return c
end

local function equal(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not equal(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- Same semantics as Api.lua diff()
local function diff(before, after)
	local d = {}
	local seen = {}
	for k, a in pairs(after) do
		seen[k] = true
		local b = before[k]
		if b ~= a then d[k] = { before = b, after = a } end
	end
	for k, b in pairs(before) do
		if not seen[k] then d[k] = { before = b, after = nil } end
	end
	return d
end

local build
local function newBuild(stats)
	return { stats = stats, SaveDB = function() return "<PathOfBuilding/>" end }
end
local function headline() return copy(build.stats) end

local h = {
	Defer = function(fn, timeoutMs) return { fn = fn, timeoutMs = timeoutMs or 0 } end,
	Fail = function(code, msg) error({ code = code, message = msg }, 0) end,
	log = function() end,
	bridge = {},
	strip = function(v) return v end,
	isFinite = function(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end,
	capList = function(list) return list end,
	currentBuild = function() return build end,
	outputOf = function(b) return b.stats end,
	headline = headline,
	headlineOf = function(out) return copy(out) end,
	diff = diff,
	recalcNow = function() end,
}

local api = {}
analysis(api, h)

-- Mutating ops report their own changes the way Api.lua afterRecalc does
local function mutate(key, value, deferred)
	return function()
		local before = headline()
		build.stats[key] = value
		local res = { set = key, changes = diff(before, headline()) }
		if deferred then return h.Defer(function() return true, res end) end
		return res
	end
end

api.config_set = mutate("Life", 1100)
api.item_add = mutate("FullDPS", 5600, true)
api.tree_path_to = mutate("Armour", 12)

local function countChanges(t, seen)
	seen = seen or {}
	if type(t) ~= "table" or seen[t] then return 0 end
	seen[t] = true
	local n = t.changes ~= nil and 1 or 0
	for _, v in pairs(t) do n = n + countChanges(v, seen) end
	return n
end

build = newBuild({ Life = 1000, FullDPS = 5000, Armour = 10, Evasion = 7 })
local before = copy(build.stats)
local ops = {
	{ cmd = "config_set", args = {} },
	{ cmd = "item_add", args = {} },
	{ cmd = "tree_path_to", args = {} },
}
local deferred = api.build_edit_batch({ ops = ops })
local done, res
repeat
	done, res = deferred.fn()
until done

check("batch returns one top-level changes block", countChanges(res) == 1 and res.changes ~= nil)
check("top-level changes equal the diff of the state before and after the batch",
	equal(res.changes, diff(before, build.stats)))
check("per-op results carry no changes block", res.ops[1].result.changes == nil
	and res.ops[2].result.changes == nil and res.ops[3].result.changes == nil)
check("per-op results still show what each op did", res.ops[1].result.set == "Life"
	and res.ops[2].result.set == "FullDPS" and res.ops[3].result.set == "Armour")
check("per-op results keep their command names", res.ops[1].cmd == "config_set"
	and res.ops[2].cmd == "item_add" and res.ops[3].cmd == "tree_path_to")

build = newBuild({ Life = 1000, FullDPS = 5000, Armour = 10 })
local direct = api.config_set({})
check("ops called directly keep their changes block", direct.changes ~= nil and direct.changes.Life ~= nil)

if failures > 0 then
	print(failures .. " check(s) failed")
	os.exit(1)
end
print("all checks passed")

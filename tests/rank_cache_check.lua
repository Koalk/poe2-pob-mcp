-- Offline check of the anoint_rank and affix_rank result cache, with stubbed PoB objects.
-- Run: luajit tests/rank_cache_check.lua bridge/PoBMCP/Analysis.lua   (exits 1 on failure)

local analysisPath = assert(arg[1], "usage: luajit rank_cache_check.lua <Analysis.lua>")
local failures = 0
local function check(name, cond, detail)
	print((cond and "PASS " or "FAIL ") .. name .. (detail and not cond and ("  (" .. detail .. ")") or ""))
	if not cond then failures = failures + 1 end
end

package.preload.dkjson = function() return {} end

local calls = 0
local build

local function newItem(raw)
	return {
		raw = raw, base = { type = "Amulet" }, enchantModLines = {}, title = "Test Amulet",
		BuildRaw = function(self) return self.raw end,
		BuildAndParseRaw = function() end,
	}
end
new = newItem
GetTime = function() return 0 end

local h = {
	Defer = function(fn, timeoutMs) return { fn = fn, timeoutMs = timeoutMs or 0 } end,
	Fail = function(code, message) error({ code = code, message = message }, 0) end,
	log = function() end, bridge = {}, construct = function(_, raw) return newItem(raw) end,
	strip = function(s) return s end,
	isFinite = function(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end,
	currentBuild = function() return build end,
	outputOf = function() return {} end,
	headline = function() return {} end,
	headlineOf = function() return {} end,
	diff = function() return {} end,
	recalcNow = function() end,
	capList = function(list) return list end,
	unsupportedLines = function() return nil end,
}

local function newBuild()
	local nodes = {}
	for i = 1, 5 do
		nodes[i] = { id = i, dn = "Notable " .. i, recipe = { "Recipe" }, modKey = "mod" .. i, sd = {} }
	end
	local calcFunc = function(override)
		calls = calls + 1
		local item = override.repItem
		local line = item and item.enchantModLines[1] and item.enchantModLines[1].line or ""
		local raw = item and item.raw or ""
		return { FullDPS = 1000 + #line + #raw, TotalEHP = 5000 + #raw }
	end
	return {
		outputRevision = 1, buildFlag = false,
		itemsTab = {
			slots = { Amulet = { selItemId = 1 } },
			items = { [1] = newItem("Rarity: RARE\nTest Amulet\nSapphire Amulet") },
			getAnoint = function() return { "None" } end,
		},
		spec = { nodes = nodes, allocNodes = {} },
		calcsTab = { GetMiscCalculator = function() return calcFunc, { FullDPS = 1000, TotalEHP = 5000 } end },
	}
end

local api = {}
loadfile(analysisPath)()(api, h)

local function drive(res)
	if type(res) ~= "table" or not res.fn then return res end
	for _ = 1, 100000 do
		local done, out = res.fn()
		if done then return out end
	end
	error("deferred step never finished")
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function call(fn, args)
	local before = calls
	local out = drive(fn(args or {}))
	return out, calls - before
end

build = newBuild()

local cold, coldCalls = call(api.anoint_rank)
check("anoint_rank cold call computes", coldCalls > 0, "calcs=" .. coldCalls)
local warm, warmCalls = call(api.anoint_rank)
check("anoint_rank warm call skips calc passes", warmCalls == 0, "calcs=" .. warmCalls)
check("anoint_rank warm result equals cold", same(cold, warm))
local _, otherLimit = call(api.anoint_rank, { limit = 2 })
check("anoint_rank different limit computes", otherLimit > 0, "calcs=" .. otherLimit)
build.outputRevision = build.outputRevision + 1
local _, afterRev = call(api.anoint_rank)
check("anoint_rank recomputes after outputRevision changes", afterRev > 0, "calcs=" .. afterRev)

local acold, acoldCalls = call(api.affix_rank)
check("affix_rank cold call computes", acoldCalls > 0, "calcs=" .. acoldCalls)
local awarm, awarmCalls = call(api.affix_rank)
check("affix_rank warm call skips calc passes", awarmCalls == 0, "calcs=" .. awarmCalls)
check("affix_rank warm result equals cold", same(acold, awarm))
local _, dpsCalls = call(api.affix_rank, { focus = "dps" })
check("affix_rank different focus computes", dpsCalls > 0, "calcs=" .. dpsCalls)
local _, customCalls = call(api.affix_rank, { lines = { "+5 to Strength" } })
check("affix_rank custom lines compute", customCalls > 0, "calcs=" .. customCalls)
build.outputRevision = build.outputRevision + 1
local _, afterRev2 = call(api.affix_rank)
check("affix_rank recomputes after outputRevision changes", afterRev2 > 0, "calcs=" .. afterRev2)

call(api.affix_rank)
build.itemsTab.items[1] = newItem("Rarity: RARE\nTest Amulet\nRuby Amulet")
local _, carrierCalls = call(api.affix_rank)
check("affix_rank different carrier raw computes", carrierCalls > 0, "calcs=" .. carrierCalls)

local origin = build
call(api.anoint_rank)
call(api.affix_rank)
local other = newBuild()
other.outputRevision = origin.outputRevision
other.itemsTab.items[1] = origin.itemsTab.items[1]
other.spec.allocNodes[1] = true
build = other
local _, switchAnoint = call(api.anoint_rank)
check("anoint_rank another build at the same revision recomputes", switchAnoint > 0, "calcs=" .. switchAnoint)
local _, switchAffix = call(api.affix_rank)
check("affix_rank another build at the same revision recomputes", switchAffix > 0, "calcs=" .. switchAffix)

local bare = newBuild()
for _, node in pairs(bare.spec.nodes) do node.recipe = nil end
build = bare
local noCandidates = call(api.anoint_rank)
check("anoint_rank explains a tree with no anointable notables",
	#noCandidates.ranked == 0 and noCandidates.note:find("no anointable notables", 1, true) ~= nil)

if failures > 0 then
	print(failures .. " check(s) failed")
	os.exit(1)
end
print("all rank cache checks passed")

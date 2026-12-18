local dir = (arg and arg[0] or ""):match("^(.*)[/\\]") or "."
local bridgeDir = dir .. "/../bridge"

for _, name in ipairs({ "dkjson", "base64", "sha2" }) do
	package.preload[name] = function() return {} end
end

StripEscapes = function(s) return s end
MakeDir = function() end
Paste = function() return nil end
wipeGlobalCache = function() end

local CONFIG_OPTIONS = {
	{ section = "Stub" },
	{ var = "a1", type = "check", label = "A1" },
	{ var = "a2", type = "check", label = "A2" },
	{ var = "a3", type = "check", label = "A3" },
	{ var = "a4", type = "check", label = "A4" },
	{ var = "a5", type = "check", label = "A5" },
	{ var = "n1", type = "integer", label = "N1" },
	{ var = "n2", type = "integer", label = "N2" },
	{ var = "customMods", type = "text", label = "Custom mods" },
}
LoadModule = function() return CONFIG_OPTIONS end

local launch = { main = nil }
_G.launch = launch

local failures = 0
local function check(name, cond, detail)
	print((cond and "PASS " or "FAIL ") .. name .. ((not cond and detail ~= nil) and ("  (" .. tostring(detail) .. ")") or ""))
	if not cond then failures = failures + 1 end
end

local bridge = {
	Defer = function(fn, timeoutMs) return { fn = fn, timeoutMs = timeoutMs or 60000 } end,
	Fail = function(code, message) error({ code = code, message = message }, 0) end,
	log = function() end,
	scriptDir = bridgeDir,
	debug = false,
}
local api = assert(loadfile(bridgeDir .. "/PoBMCP/Api.lua"))()(bridge)

local function newBuild()
	local nodes = {}
	for id = 1, 5 do nodes[id] = { id = id, dn = "Node " .. id, type = "Normal" } end
	local classes = {
		[1] = { name = "Warrior", classes = { [0] = { name = "Warlord" }, [1] = { name = "Titan" } } },
		[2] = { name = "Ranger", classes = { [0] = { name = "Deadeye" }, [1] = { name = "Pathfinder" } } },
	}
	local spec = {
		nodes = nodes, allocNodes = { [1] = nodes[1], [2] = nodes[2] }, tree = { classes = classes },
		curClassId = 1, curClassName = "Warrior", curClass = classes[1], undo = 0, modFlag = false,
	}
	function spec:DeallocNode(node) self.allocNodes[node.id] = nil end
	function spec:AddUndoState() self.undo = self.undo + 1 end
	function spec:CountAllocNodes()
		local n = 0
		for _ in pairs(self.allocNodes) do n = n + 1 end
		return n, 0
	end
	function spec:IsClassConnected() return false end
	function spec:SelectClass(id)
		self.curClassId = id
		self.curClass = self.tree.classes[id]
		self.curClassName = self.curClass.name
		self.curAscendClassName = nil
	end
	function spec:SelectAscendClass(i)
		self.curAscendClassId = i
		self.curAscendClassName = self.curClass.classes[i].name
	end
	function spec:SetWindowTitleWithBuildClass() end

	local build = {
		spec = spec, characterLevel = 90, characterLevelAutoMode = false, buildFlag = false, modFlag = false,
		outputRevision = 1, viewMode = "TREE",
		calcsTab = { mainOutput = { Life = 100 } },
		configTab = { input = {}, modFlag = false },
		controls = { characterLevel = { SetText = function() end }, levelScalingButton = {} },
	}
	function build.configTab:UpdateControls() end
	function build.configTab:BuildModList() end
	return build
end

local function settle(result)
	if type(result) ~= "table" or not result.fn then return result end
	local build = launch.main.modes.BUILD
	build.buildFlag = false
	build.outputRevision = build.outputRevision + 1
	local done, res = result.fn()
	assert(done, "deferred result did not finish")
	return res
end

local function call(fn, args)
	local ok, res = pcall(fn, args)
	if not ok then return nil, res end
	return settle(res)
end

local function dump(v)
	if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = {}
	for _, k in ipairs(keys) do
		parts[#parts + 1] = tostring(k) .. "=" .. dump(v[k])
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

local function snapshot(build)
	local spec, configTab = build.spec, build.configTab
	local alloc = {}
	for id in pairs(spec.allocNodes) do alloc[#alloc + 1] = id end
	table.sort(alloc)
	return dump({
		alloc = alloc, undo = spec.undo, specMod = spec.modFlag, classId = spec.curClassId,
		className = spec.curClassName, ascName = spec.curAscendClassName, buildMod = build.modFlag,
		level = build.characterLevel, input = configTab.input, configMod = configTab.modFlag,
	})
end

local function errCode(err)
	return type(err) == "table" and err.code or tostring(err)
end

do
	local build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	local before = snapshot(build)
	local res, err = call(api.tree_deallocate, { nodes = { 1, 2, "No Such Node" } })
	check("tree_deallocate: unknown ref is rejected", res == nil and errCode(err) == "NOT_FOUND", errCode(err))
	check("tree_deallocate: failing request leaves the tree unchanged", snapshot(build) == before)

	build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	res, err = call(api.tree_deallocate, { nodes = { 1, 2 } })
	check("tree_deallocate: valid request deallocates the nodes", err == nil and build.spec.allocNodes[1] == nil and build.spec.allocNodes[2] == nil, errCode(err))
	check("tree_deallocate: valid request records one undo state", build.spec.undo == 1, build.spec.undo)
	check("tree_deallocate: valid request reports the removed nodes", res and res.deallocated and #res.deallocated == 2)
end

do
	local build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	local before = snapshot(build)
	local res, err = call(api.config_set, { values = { a1 = true, a2 = true, a3 = true, a4 = true, a5 = true, n1 = 7, bogus = 1 } })
	check("config_set: unknown var is rejected", res == nil and errCode(err) == "BAD_ARGS", errCode(err))
	check("config_set: failing request leaves the config unchanged", snapshot(build) == before)

	build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	res, err = call(api.config_set, { values = { a1 = true, n1 = 7 } })
	check("config_set: valid request applies the values", err == nil and build.configTab.input.a1 == true and build.configTab.input.n1 == 7, errCode(err))
	check("config_set: valid request reports applied values", res and res.applied and res.applied.n1 == 7)
end

do
	local build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	local before = snapshot(build)
	local res, err = call(api.build_set, { class = "Ranger", ascendancy = "NoSuch", resetTree = true })
	check("build_set: unknown ascendancy is rejected", res == nil and errCode(err) == "BAD_ARGS", errCode(err))
	check("build_set: failing request leaves the class unchanged", snapshot(build) == before)

	build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	before = snapshot(build)
	res, err = call(api.build_set, { class = "Ranger", level = "abc", resetTree = true })
	check("build_set: bad level is rejected", res == nil and errCode(err) == "BAD_ARGS", errCode(err))
	check("build_set: bad level leaves the class unchanged", snapshot(build) == before)

	build = newBuild()
	launch.main = { mode = "BUILD", newMode = false, modes = { BUILD = build } }
	res, err = call(api.build_set, { class = "Ranger", ascendancy = "Pathfinder", resetTree = true })
	check("build_set: valid request changes class and ascendancy", err == nil and build.spec.curClassName == "Ranger"
		and build.spec.curAscendClassName == "Pathfinder", errCode(err))
	check("build_set: valid request reports the change", res and res.set and res.set.class == "Ranger" and res.set.ascendancy == "Pathfinder")
end

print(failures == 0 and "ALL PASS" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)

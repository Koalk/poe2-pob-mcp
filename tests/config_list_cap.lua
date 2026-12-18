local root = arg and arg[0] and arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."
local failures = 0

for _, name in ipairs({ "dkjson", "base64", "sha2" }) do package.preload[name] = function() return {} end end

local function check(name, cond, detail)
	print((cond and "PASS " or "FAIL ") .. name .. (detail and not cond and ("  (" .. detail .. ")") or ""))
	if not cond then failures = failures + 1 end
end

local options = {}
for i = 1, 78 do
	options[#options + 1] = { var = "cfgCheck" .. i, label = "Check " .. i, type = "check", defaultState = false }
end
local shortList = { { val = "a", label = "A" }, { val = "b", label = "B" }, { val = "c", label = "C" } }
options[#options + 1] = { var = "shortList", label = "Short list:", type = "list", list = shortList, defaultIndex = 1 }
local longList = {}
for i = 1, 200 do longList[i] = { val = "enemy" .. i, label = "Enemy " .. i } end
options[#options + 1] = { var = "enemyType", label = "Enemy type:", type = "list", list = longList, defaultIndex = 1 }

local controls, input = {}, {}
for _, opt in ipairs(options) do controls[opt.var] = { IsShown = function() return true end } end
local build = {
	configTab = {
		input = input,
		varControls = controls,
		GetDefaultState = function() return nil end,
	},
}

StripEscapes = function(s) return s end
LoadModule = function() return options end
launch = { main = { mode = "BUILD", modes = { BUILD = build } } }

local api = loadfile(root .. "/bridge/PoBMCP/Api.lua")()(
	{ Defer = function() end, log = function() end, scriptDir = root .. "/bridge",
	  Fail = function(code, msg) error(code .. ": " .. msg) end })

local function find(entries, var)
	for _, e in ipairs(entries) do if e.var == var then return e end end
end

local function keysOf(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys)
	return table.concat(keys, ",")
end

local res = api.config_list({ visibleOnly = true, limit = 80 })
check("80 entries returned", res.total == 80 and #res.options == 80, "total " .. tostring(res.total))

local enemy = find(res.options, "enemyType")
check("long list capped at 20 options", enemy and #enemy.options == 20, enemy and #enemy.options)
check("long list reports optionsTotal 200", enemy and enemy.optionsTotal == 200, enemy and tostring(enemy.optionsTotal))
check("capped options are the first 20", enemy and enemy.options[1].value == "enemy1" and enemy.options[20].value == "enemy20")

local short = find(res.options, "shortList")
check("short list keeps all 3 options", short and #short.options == 3 and short.optionsTotal == 3)

local check1 = find(res.options, "cfgCheck1")
check("non-list entry keeps its fields", check1 and keysOf(check1) == "default,label,type,var,visible",
	check1 and keysOf(check1))

local limited = api.config_list({ visibleOnly = true, limit = 5 })
check("limit still caps entries", limited.total == 80 and #limited.options == 5, "entries " .. #limited.options)

local full = api.config_list({ visibleOnly = true, query = "enemyType" })
local fullEnemy = find(full.options, "enemyType")
check("query on one var returns all 200 options", fullEnemy and #fullEnemy.options == 200 and fullEnemy.optionsTotal == 200,
	fullEnemy and #fullEnemy.options)

local partial = api.config_list({ visibleOnly = true, query = "enemy" })
local partialEnemy = find(partial.options, "enemyType")
check("partial query stays capped", partialEnemy and #partialEnemy.options == 20)

if failures > 0 then
	print(failures .. " check(s) failed")
	os.exit(1)
end
print("all config_list cap checks passed")

# PoB 0.26.0 compatibility of the pob-mcp bridge (static analysis)

Baseline: poe2-pob-mcp `82cae14`. PoB 0.23.1 = `7d6f530`, PoB 0.26.0 = `3d6df1a` (tag v0.26.0, 2026-12-14).
Nothing was run from PoB. Lua was only read; the Python generator was run.

## Verdict summary

- BREAKING, confirmed: 2 (class constructor syntax; this breaks item and login flows).
- Changed, needs a bridge change: 3 (tree 1_0 passive table, inventory slot map, pob.codes host).
- Fixed upstream, workaround can be gated: 2.
- Unchanged or compatible: see table. Entries marked "not checked" were not read.

## Dependency table

| Dependency | 0.23.1 evidence | 0.26.0 evidence | Verdict |
|---|---|---|---|
| `new("Item", raw)` (Api.lua:1115, Analysis.lua:328/359/963) | Classes/Item.lua:71 `newClass("Item", function(self, raw,...))` | Classes/Item.lua:92-94 `newClass("Item")` + `ItemClass:Item(raw,...)`; Modules/Common.lua:189-192 `new(className, extraArg)` errors on any 2nd arg | **BREAKING** (patch 01) |
| `new("PoEAPI", tok, ref, exp)` (Account.lua:31) | Classes/PoEAPI.lua:14 constructor function | Classes/PoEAPI.lua:15-17 `PoEAPIClass:PoEAPI(...)`; same `new` error | **BREAKING** (patch 01) |
| PoEAPI.lua:188 crash on failed refresh (`response.header`) | PoEAPI.lua:186-190 `onComplete` reads `response.header` unguarded | PoEAPI.lua:91-97 `if not response then callback(nil, errMsg) return end` | Fixed upstream; the validate-first step in Account.lua still gives a clean AUTH_REQUIRED, so keep it, but the crash comment is stale |
| Stuck rate limiter | TradeQueryRateLimiter.lua:156 `NextRequestTime` blocks on `requestHistory[policy].timestamps` | TradeQueryRateLimiter.lua:160-164 blocks only on in-flight `pendingRequests` | Fixed upstream; `unstickRateLimiter` can be gated to 0.23.x (harmless otherwise) |
| `launch` object: OnInit/OnFrame/OnSubCall/RegisterSubScript/DownloadPage/subScripts/versionNumber/devMode | Launch.lua | Launch.lua (diff: only jit opts and an UpdateApply call shape) | Unchanged |
| `LaunchSubScript`, `IsSubScriptRunning`, `GetTime`, `ConPrintf`, `OpenURL`, `Copy`, `Paste`, `StripEscapes`, `Inflate`, `Deflate`, `NewFileSearch`, `MakeDir`, `GetScriptPath`, `LoadModule`, `SetWindowTitle` | not in src for 0.23.1 (host-provided) | src/_SimpleGraphic.def.lua:330-533 lists them all (new file, headless harness only) | Unchanged as far as this file shows; the host binary is not checked |
| `main:SetMode(mode, ...)`, `newModeArgs`, `main.modes.BUILD`, `buildPath`, `Settings.xml` | Modules/Main.lua:504 | Modules/Main.lua:536 same body | Unchanged |
| `buildMode:Init(db, name, xml, convert, link)`, `SaveDB`, `SaveDBFile`, `Shutdown`, `abortSave` | Modules/Build.lua:30, 2432, 2459 | Modules/Build.lua:34, 2749, 2776; abortSave logic same | Unchanged |
| Build XML: root `PathOfBuilding2`, `<Build level className ascendClassName mainSocketGroup>`, `<Gem nameSpec gemId>`, `<Notes>` | Build.lua:1153, SkillsTab.lua:478, NotesTab Save | Build.lua:1189, SkillsTab.lua:518, NotesTab.lua:84 | Unchanged |
| `calcsTab:GetMiscCalculator()` returning `(calcFunc, base)`; `calcFunc(override, useFullDPS)` | CalcsTab.lua:703, Calcs.lua:123 | CalcsTab.lua:789-790, 529; Calcs.lua:91 (extra optional args only) | Unchanged |
| override keys addNodes/removeNodes/repItem/repSlotName/toggleFlask/toggleCharm | CalcSetup.lua:775+ | CalcSetup.lua:1093+ | Unchanged |
| `calcsTab:BuildOutput()` | CalcsTab.lua:466 `BuildOutput()` | CalcsTab.lua:491 `BuildOutput(validateWeaponSets)` optional | Compatible |
| `ItemsTab:NewItemSet(id,name)`, `DeleteItemSet`, `SetActiveItemSet`, `AddItem`, `DeleteItem`, `PopulateSlots`, `IsItemValidForSlot`, `getAnoint` | ItemsTab.lua:1439, 1469, 1476, 1577, 1666, 2275, 2563 | ItemsTab.lua:1633, 1663, 1670, 1782, 1871, 2654, 2947 | Unchanged signatures |
| Weapon-set slots (`Weapon 1 Swap`, `Weapon 2 Swap`), item set `useSecondWeaponSet` | ItemsTab.lua:2331 | new `weaponSetSlotName`, `Set 3` slots; Common.lua:600-614; `useSecondWeaponSet` replaced by `weaponSet` (still read) | Changed-compatible; `Set 3` slots added (patch 02) |
| GameExport slot map (hard-coded) | not in 0.23.1 src | Data/InventorySlots.lua: adds `Trinket`, `Weapon 1 Set 3`, `Weapon 2 Set 3`; Modules/Data.lua:771 `data.buildFileInventorySlotMap` | Changed; patch 02 adds the three entries (bridge could read the map instead, not done) |
| Passive node fields: `allocNodes`, `dn`, `type` strings, `path`, `sd`, `recipe`, `modKey`, `depends`, `isFreeAllocate`, `isGrantedPassive`, `allocMode`, `ascendancyName`, `hashOverrides` | PassiveSpec.lua | PassiveSpec.lua / PassiveTree.lua (counts higher, no removals found) | Unchanged (names checked by grep, not semantics) |
| `node.stringId` (GameExport prefers it) | 0.23.1 tree.lua: no stringId at all | 0.26 tree.lua: stringId present for 0_4, 0_5, 1_0 (PassiveTree.lua:214) | Now provided by tree data; table only a fallback |
| `spec.nodeNotes` | absent | PassiveSpec.lua:114 table keyed by node id | Compatible (bridge already handles nil) |
| `spec:CountAllocNodes()` first two returns (used, ascUsed) | PassiveSpec.lua:1018 | PassiveSpec.lua:1208 (extra returns only) | Compatible |
| Tree versions: `treeVersionList`, `latestTreeVersion` | GameVersions.lua: 0_1..0_5 | GameVersions.lua: adds `1_0`, latest = `1_0` | **Changed**; new builds default to 1_0 |
| `PassiveIds.lua` table (0_4, 0_5) | committed, generated from dev | regenerated from 0.26 tree data: 0_4 (4701) and 0_5 (4914) identical to committed; 1_0 new (5422) | Changed: add 1_0 (patch 04) |
| ConfigOptions: `resistancePenalty`, `customMods`, `quest*` vars, section/var/type/list | ConfigOptions.lua | same names (1053 vars vs 1023) | Unchanged |
| `data.questRewards` keys (Act, Description, Area, Info, Stat, useConfig) | Data/QuestRewards.lua | same | Unchanged |
| `data.gems[gemId]`, `grantedEffect.support`, `tags.meta`, `gameId`, `name` | Data/Gems.lua, Modules/Data.lua:968 | Data/Gems.lua, Modules/Data.lua:1037 | Unchanged |
| Item fields: baseName, title, requirements, mod-line lists, rarity, raw, quality, corrupted, canBeAnointed, BuildRaw, BuildAndParseRaw, GetPrimarySlot, CheckModLineVariant, GetModLineVariantCount | Item.lua | Item.lua | Unchanged (grep level) |
| LaunchServer.lua patch patterns: `stopAt = os.time() + N`, `OpenURL(url)`, `Copy(url)`, return `code, errMsg, state, port` | LaunchServer.lua:199, 115 | LaunchServer.lua:192 (60 s), 115-116 (`Copy(url)` then `OpenURL(url)`), same return | Compatible; `Copy` removal still valid; PoB 0.26 already waits 60 s |
| `DownloadPage(url, cb, params)` | Launch.lua:254 | Launch.lua:267 | Unchanged |
| Build sites: `buildSites.websiteList`, `matchURL`, `DownloadBuild(link, site, cb)` | BuildSiteTools.lua:19, 87 | BuildSiteTools.lua:19, 91; adds **pob.codes** site | Changed; patch 03 adds `pob.codes` to the exact-host allowlist (policy call, review it) |
| ImportTab: `DownloadCharacterList`, `BuildCharacterList`, `DownloadCharacter`, `ImportPassiveTreeAndJewels`, `ImportItemsAndSkills`, `charImportMode/Status`, `lastCharList`, `controls.charSelect`, clear checkboxes, mode strings | ImportTab.lua | same names; mode strings identical | Names unchanged. Payload/behaviour changed by 1.0 data export (#2761) and unrecognised-skill reporting (#2769): **not checked**, live |
| Calc output keys (Life, EnergyShield, TotalEHP, FullDPS, CombinedDPS, SkillDPS, resist totals, `*Unreserved`, ailment DPS) | CalcDefence/CalcOffence | present in 0.26 (ailment DPS are generated names) | Present; numeric meaning not checked |
| `buildMode:Save` attrib `characterLevelAutoMode` | Build.lua:1153 | Build.lua:1189 | Unchanged |

## Patches (in `patches/`, all pass `git apply --check` against 82cae14)

- `01-construct-pob026-classes.patch` (BREAKING): adds `M.construct(className, ...)` to Bridge.lua. It uses `new(name):Name(...)` when the class has a constructor method (0.26), otherwise `new(name, ...)` (0.23.x). Api.lua, Account.lua and Analysis.lua use it. Without this, item_parse/item_add/gear_compare/affix_rank/anoint_rank and all account commands fail on 0.26.
- `02-inventory-slots-0.26.patch`: adds `Weapon 1 Set 3`, `Weapon 2 Set 3`, `Trinket` to GameExport's slot table. Missing keys are skipped on 0.23.1.
- `03-allow-pob-codes-import.patch`: adds `pob.codes` to `build_import`'s exact host allowlist. This widens a deliberate SSRF control, so it needs a human decision.
- `04-passive-ids-1_0.patch`: regenerated PassiveIds.lua with the 1_0 section. Generated with tools/gen_passive_ids.py run against the 0.26 checkout; output is in `gen/`. Only the 1_0 block is new. It is a fallback: 0.26 tree data already supplies `stringId`.
- `05-readme-target-0.26.patch`: changes the "Tested with 0.23.1" line to a 0.26.0 target, marked not yet validated live.

Not yet applied (suggested follow-ups, not patched):
- Gate `unstickRateLimiter` and update the PoEAPI.lua:188 comment in Account.lua to 0.23.x only.
- Read `data.buildFileInventorySlotMap` instead of the hard-coded GameExport table (needs a sorted iteration).
- PoB 0.26 ships its own `.build` exporter (Modules/BuildExportPoE2.lua). It uses `node.stringId` only and `spec.nodeNotes`. The bridge's exporter could be checked against it, or delegated to it.

## Validate live on 0.26.0 (not determinable statically)

1. Start with PoBMCP.lua on 0.26.0 and check bridge.log for "bridge installed (PoB 0.26.0 ...)" and no load errors.
2. build_new, then build_summary/state: confirm treeVersion `1_0` and headline stats.
3. item_parse and item_add with a real PoE2 item text (fails before patch 01). Also gear_compare and affix_rank.
4. build_simulate, anoint_rank: check that PROBES mod lines still parse (ModParser wording changes in 1.0; unrecognised probes show up in notUnderstoodByPoB).
5. tree_search/tree_allocate on 1_0 tree; check node names and allocated counts.
6. build_export_game on a 1_0 build: passive ids present, no UNSUPPORTED_TREE, weapon-set entries, gear with Set 3 / Trinket slots.
7. build_export / build_import (code and xml), snapshot_create/restore, build_edit_batch atomic rollback.
8. config_list / config_set (resistancePenalty, quest vars) and build_issues.
9. Account: account_status, account_authorize (returnUrl), characters_list, character_import (new and current) with a real login. Confirm the expired-token path returns AUTH_REQUIRED and no crash.
10. Import from a pob.codes link, if patch 03 is accepted; also confirm poe.ninja and pobb.in still import.
11. Run `tools/`-style tests if present in the repo (not run here).

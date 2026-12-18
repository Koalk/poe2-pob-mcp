# Validated on PoB 0.26.0

The `all-fixes` branch was merged, finished and run against a live Path of Building (PoE2) **0.26.0** on Windows 11
(test copy of the installed PoB, bridge on port 49101, one realistic build: an 11-loadout Duelist / Master at Arms
guide build imported with `build_import`).

## What changed on the way

- Branches 6-17 and the trim of the `build_export_game` description are merged. Conflicts were in `server.py`
  decorators and instructions, `Api.lua` (`tree_deallocate`: validate first, using the shared name index),
  `Analysis.lua` (`anoint_rank` limit is clamped where the cache key is built) and `pyproject.toml` (dev extras keep
  `jsonschema`, `uv.lock` re-locked).
- Two fixes in merged branches: `tests/test_output_policy.py` called `sys.exit` at import and broke `pytest tests`
  (now real tests); the merged instructions are under 1,000 characters again (the limit their test enforces).
- Upstream PRs #3 (class construction for PoB 0.25+) and #2 (1.0 passive ids) are merged from their branches, not
  re-implemented; both work on 0.26.0 (items, rankings and the account path no longer fail; the export writes real
  ids such as `attack_speed2_` from PoB 0.26's own `stringId`s). One extra commit adds the Trinket and Set 3 weapon
  slots to the Build Planner export.
- Skipped on purpose: allowing `pob.codes` in `build_import` (it widens an SSRF control; paste the code instead).
- New: `anoint_rank` says so when the passive tree has no anointable notables (the 1_0 tree data has none, PoB's own
  Anoint dialog lists none either); the bridge logs the PoB version once it is known (it logged `nil nil`).

## Checked live

| Area | Result |
|---|---|
| Bridge start | `PoB 0.26.0 master`, tree version `1_0` on `build_new` and on imports |
| Items | `item_parse`, `item_add` (also into `Weapon 1 Set 3`), `gear_compare`, `affix_rank` work. The Trinket slot has no item base in PoB 0.26.0 (`not valid for slot Trinket`), so only the slot map entry is covered |
| Rankings | `affix_rank` and `anoint_rank` return identical results until the build changes, then recompute; the probes parse. `anoint_rank` returns nothing on the 1_0 tree (see above) and ranks 581 candidates on a 0_1 tree |
| Tree | search, path, allocate preview and allocate on the 1_0 tree; a failing `build_edit_batch` restores the tree |
| Snapshots, round trip | create, list, restore; `build_export`/`build_import` code and XML round trip |
| Build Planner | `build_export_game` writes `Weapon3`; `LEVELS_NEEDED` and `FILE_EXISTS` paths |
| Config | `config_list` with and without a query, `config_set` |
| Account | `account_status`, expired-token path (`AUTH_REQUIRED`, no crash). **Not run:** the browser login, a successful `characters_list` and `character_import` |
| Suites | `pytest tests`, the five offline Lua tests (run with LuaJIT through `lupa`), `tests/live/*` (all pass), `tests/scenario.ps1`, `tests/security/attack.py` (39 safe, 0 vulnerable) |

## Before and after

`main` = `82cae14`, measured on the same build and PoB through the MCP host. `main` cannot parse items on 0.26.0.

| Measure | main | all-fixes |
|---|---|---|
| tools/list (compact JSON chars) | 30,957 | 25,434 |
| Tool count | 44 | 44 |
| Server instructions (chars) | 1,136 | 997 |
| `build_summary` (chars) | 16,787 | 9,652 (`summary=true`: 7,246) |
| `tree_get` (chars) | 1,213 | 940 (`summary=true`: 635) |
| `skills_list` (chars) | 6,971 | 3,683 (`summary=true`: 1,259) |
| `items_equipped` (chars) | 6,379 | 4,044 (`summary=true`: 1,019) |
| `config_list` (chars) | 17,104 | 11,125 (one var: 431) |
| `stats_get` / `tree_search` (chars) | 3,768 / 3,292 | 2,415 / 2,205 |
| `build_export` xml / code (chars) | 380,582 / 25,256 | 380,573 / 25,255 |
| `item_parse`, `gear_compare`, `affix_rank` | fail on 0.26.0 | work (8,467 chars for `gear_compare`, 3,423 for `affix_rank`) |

Most of the size drop is compact JSON; the tool list also lost titles and null defaults.

| Call | main (ms) | all-fixes (ms) |
|---|---|---|
| `build_import` | 793 | 1,007 |
| `tree_path_to` | 285 | 240 |
| `build_simulate` | 179 | 134 |
| `snapshot_create` | 187 | 349 |
| `snapshot_restore` | 1,294 | 935 |
| `gear_compare` / `affix_rank` (cold) | fail | 243 / 269 |
| `anoint_rank` / `affix_rank` repeat | - / - | 5 / 8 |

Single runs, so small differences are noise. Nothing got bigger in size. `snapshot_create` and `build_import` are
slower in this run; not repeated, and the snapshot folder had grown to 66 files / 16 MB in between.

## Checked against upstream issue #9 and the PR texts

- **`build_export_game` lacks the Trinket and Weapon 1/2 Set 3 slots on 0.26: correct.** Set 3 weapons are exported
  as `Weapon3`/`Offhand3` once added. PoB 0.26.0 has no item base for the Trinket slot yet, so a Trinket cannot be
  exercised live.
- **README "Workarounds" bugs fixed in 0.26:** true in PoB's source (`PoEAPI.lua` guards a missing response, the rate
  limiter only waits on in-flight requests). Not shown live, because the bridge's own check answers first
  (`AUTH_REQUIRED`, no crash).
- **PoB 0.26 import tab accepts pob.codes:** true in `Modules/BuildSiteTools.lua` (`pob.codes/b/...`, downloaded from
  `api.pob.codes`). Not clicked through in the UI. The bridge allowlist was left as is.
- **Real sizes against the PR and issue texts** (synthetic numbers there): the compact-JSON cut (#4: 26-40%) is 4% on
  `build_list`, 22% on `tree_get`, 33-36% on `tree_search`/`stats_get` and 35-47% on `config_list`/`skills_list`.
  Issue #8's `summary=true` cut (`build_summary` 74%) is 25% on this build (9,652 to 7,246); `tree_get` 32%,
  `skills_list` 66%, `items_equipped` 75%. #5's tool-list figure was not re-measured alone: all branches together
  take 30,957 to 25,434.

## Still worth filing upstream

- **`build_save(saveAs)` overwrites an existing build without a check.** Confirmed live: saving "Shockwave Totems
  Test" over an existing file replaced it silently. Suggested: `FILE_EXISTS` unless an overwrite flag is passed.
- **Snapshots grow without bound** (66 files and 16 MB after 11 days of use, and the index is rewritten on each call).
- **One slow bridge command blocks every other tool call** (host lock plus PoB's single thread; `anoint_rank` takes
  5 s on a 0_1 tree).
- The tree-allocate "never costs more" docstring claim and the logout / in-flight-login race are code-proven only;
  they were not exercised live.
- Not for this repo: PoB 0.26.0's own skill data still has empty `baseFlags` for Perforate, Charged Slash, Engage,
  Bloodied Blade, Earthrend, Sand Scour and 2H Sword Slash, so they ignore the weapon (Perforate 24,979 instead of
  63,566 DPS on the test build). That belongs to PoB.

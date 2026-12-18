# Branches
Merge order for `all-fixes`. Status: **merged** = already in `all-fixes`; **ready** = reviewed, merge next; **unreviewed** = committed but never independently reviewed; **wip** = not committed, see `validation/wip/`.

## 1. `fix-negative-limit-hang` (pr, merged)

**Reject negative limit arguments that froze the PoB window**

A negative `limit` made `build_list`, `config_list` and `anoint_rank` spin forever in `table.remove` on PoB's main thread, freezing the window. The host now rejects a negative `limit` on the five limit tools before it reaches the bridge, and the bridge clamps it to a non-negative integer before each trim loop. The tool list grows from 30,957 to 31,017 chars for the `"minimum": 0` schema entries.

<details><summary>Spec</summary>

Add Field(ge=0) to the limit parameters of build_list, config_list, anoint_rank, tree_search and stats_search in host/pob_mcp/server.py. In bridge/PoBMCP/Api.lua and Analysis.lua, clamp limit to a non-negative integer before each while-remove loop (build_list, config_list, anoint_rank).

Test plan: Fails before: the generated inputSchema for build_list/config_list/anoint_rank has no minimum, and LuaJIT running the limit loop with limit=-1 never terminates (the repro in bugs-repro/limit_loop.lua). Passes after: pytest asserts minimum 0 on each limit field and that a -1 call is rejected by the host before reaching the bridge (offline, fake bridge); the LuaJIT repro terminates for limit=-1, 0 and 2 with the clamp in place.
</details>

Review notes:
- Nit: the commit body says the host declares `limit` as `ge=0` on "all five list tools", but tree_search and stats_search are not list tools. Suggested wording: "all five limit tools". Not amended here, since the implementer owns the commit SHA.
- Nit: tests/test_limit_args.py imports pytest, which is not declared anywhere in the repo (host/pyproject.toml lists only mcp; the other tests are plain scripts). The test passes under the host venv's pytest 9.2.0, but a contributor needs pytest installed to run it.
- Note: the bridge clamp has no repo-side test, since bridge tests need a live PoB. The LuaJIT check that covers it lives only in the scratch dir. The clamp itself was verified: -1 and 0 give 0 rows, 2 gives 2, "abc" and nil fall back to the default, and the original loop still hits the 1e6 cap at -1.
- Behaviour change: a negative limit on tree_search and stats_search is now a schema validation error, where before it returned an empty result. This is the spec's intent and does not affect valid calls.
- Tool list measured with the probe: 30,957 chars on 82cae14 and 31,017 on the branch (+60, `"minimum":0` on five fields). The cost is small and is the price of the schema bound.

## 2. `offline-unit-tests` (pr, merged)

**Add an offline pytest suite and move the bridge tests under tests/live**

Before this change `pytest tests` stopped with four collection errors on a machine without a running PoB, so the suite could not report anything. The new tests/unit suite covers the build planner file names and writes and the MCP tool list over stdio, and runs in about 0.6 s with no bridge. The bridge-dependent scripts moved to tests/live and are skipped by collection, and the smoke script now starts the host with sys.executable instead of a Windows venv path.

<details><summary>Spec</summary>

Add tests/unit/ with pytest coverage for pure host logic: file_stem reserved-name, separator and length rules; write_builds round-trip with the traversal guard; and an in-process stdio tools/list check (44 tools, each with a valid schema). Declare pytest in a dev extra in host/pyproject.toml. Move the four bridge-dependent test_*.py modules under tests/live/ so collection does not run them. Replace the Windows-only HOST path in tests/mcp_smoke.py with sys.executable -m pob_mcp.

Test plan: Fails before: `pytest tests` gives 4 collection errors and 0 tests run on macOS. Passes after: `pytest tests/unit` passes 3+ checks offline in under 2 s on macOS and Linux with no PoB running; `pytest tests` collects only tests/unit. Prototype exists in the scratch offline/ directory and passed 3/3 in 0.6 s.
</details>

Review notes:
- Fixed: the round-trip test only checked the path and the FILE_EXISTS guard. Mutating the JSON payload to "{}" still passed, so it now reads the file back and compares it with json.loads. A mutation test catches it.
- Fixed: the schema check was only truthiness (all(t.output_schema)). It now runs jsonschema Draft202012Validator.check_schema on each tool, and jsonschema was added to the dev extra.
- Fixed: tests/mcp_smoke.py had three blank lines left where the HOST line was removed. It now has two.
- Nit, left as is: test_tools_list_over_stdio_without_bridge hard-codes 44, so adding a tool will break it. The spec asks for this count, so it is kept.
- Verified: before (82cae14) pytest tests gives 4 collection errors, each a BridgeError NOT_RUNNING at import. After, pytest tests gives 3 passed in about 0.6 s with no PoB. tests/live is not collected, and the smoke script starts the host through sys.executable and reports NOT_RUNNING as expected.
- Verified: mutation tests in a scratch copy each fail the offline suite. Removing the reserved-name rule, the length cap or the separator substitution fails the file_stem test. Removing the overwrite guard fails the traversal test. Dropping the JSON payload fails the round-trip test. Removing one @mcp.tool decorator fails the tools/list test. The restored code passes.
- Verified: exactly one commit on branch offline-unit-tests, author da.sanchez.suarez@gmail.com, no attribution lines, sentence-style subject matching the repo. No code comments were added, and the diff contains no local or scratch paths. No tool names or parameters changed, and the tool count stays at 44.

## 3. `compact-tool-text` (pr, merged)

**Send compact JSON text in tool results**

Tool results sent the text block pretty-printed, because the MCP SDK serializes dict results with indent=2. Each tool now returns the same dict as structuredContent and compact JSON as the text, which cuts the text by 26-40% on synthetic pob_state, build_list and tree_search results (real PoB output not measured). The tool list is unchanged: 44 tools with the same output schemas and server instructions.

<details><summary>Spec</summary>

In host/pob_mcp/server.py, change the result path so the text content of each tool result is compact JSON (json.dumps with separators (',',':')) instead of the SDK default indent=2. Keep the structured dict so structuredContent and outputSchema are unchanged. Add a single helper used by all tools.

Test plan: Fails before: the text content of a fake-bridge tool result contains newline-indent. Passes after: the text has no newlines and is at least 13% shorter on the synthetic payloads (pob_state, build_list, tree_search), structuredContent is still present and equal to the dict, and the offline suite passes.
</details>

Review notes:
- Process incident in the implementer report, not in the diff: a broad pgrep -f kill during fake-bridge cleanup reportedly sent SIGKILL to about 100 unrelated PIDs on this machine, and the affected processes are unknown. Needs follow-up by the owner of this machine; it does not affect the branch.
- Small deviation from the spec: json.dumps also uses ensure_ascii=False and default=str. Justified (non-ASCII stays compact and matches the SDK fallback) and verified on the wire: 'Ärger – ✓' is emitted raw with 0 newlines.
- Not verified: the build_notes path (ElicitationResult via Resolve) and any live PoB tool call. The wrapper is generic and tools/list is identical, but the elicitation flow was not exercised.
- Wording nit in the body: the 26-40% figures are from synthetic payloads; the body says so, but the numbers are not from real PoB output.
- The implementer's offline-suite count (6 passed) is only reached when the scratch test_offline.py and tests/test_compact_text.py run together; test_offline.py alone is 3 tests. The count is correct in that combined run.

## 4. `clamp-list-limits` (pr, merged)

**Cap list limit arguments at the host**

build_list, tree_search, stats_search, config_list and anoint_rank accepted any limit, so one call could return an unbounded list. The host now rejects limits above each tool's cap (100, 50, 200, 200 and 50) before calling the bridge, and defaults are unchanged. Requests above a cap now return a tool error where they used to return the full list; tools/list grows by 68 chars (30,957 to 31,025).

<details><summary>Spec</summary>

Add Field(le=N) to build_list (100), tree_search (50), stats_search (200), config_list (200) and anoint_rank (50) limit parameters in host/pob_mcp/server.py. Keep current defaults.

Test plan: Fails before: schema has no maximum and limit=100000 is accepted. Passes after: schema asserts maximum for each field and limit above the cap is rejected by the host (offline test with fake bridge). Defaults unchanged, so existing calls return the same output.
</details>

Review notes:
- Behaviour change for clients: a limit above the cap used to return the full list and now fails with a tool error. This is what the spec asks for, but the PR body should say so.
- Bridge Lua (Api.lua) is unchanged, so direct bridge callers that bypass the host still have no ceiling. Host-only per spec, so not a blocker.
- Expected merge conflict with fix-negative-limit-hang on the same signature lines (it adds ge=1). This branch does not depend on it.
- Nit: test_schema_has_default_and_cap unpacks `required` and never uses it.
- Nit: the test module docstring has a 'Run:' line; harmless but beyond the minimal-comment rule.
- Verified, not a problem: the commit is a single commit (6931fa7) on 82cae14 with author DanielS <da.sanchez.suarez@gmail.com>, with no attribution lines. The diff adds no # or // comment lines, and no local or scratch paths appear in the code, test, or commit.

## 5. `strip-input-schema-titles-defaults` (pr, merged)

**Drop redundant titles and null defaults from tool input schemas**

Pydantic repeats each argument name as a "title" and writes "default": null for every optional argument, which the model reads on every turn. The host now strips both from the advertised input schemas, recursively, keeping required lists and non-null defaults; tools/list drops from 30,957 to 26,640 chars across 44 tools.

<details><summary>Spec</summary>

In the host tool registration, post-process each inputSchema to remove property 'title' keys and 'default': null entries, recursively including $defs. Keep non-null defaults and 'required'.

Test plan: Fails before: 162 'title' keys and 59 'default': null entries in tools/list. Passes after: zero of each, required lists unchanged, and every tool still validates its arguments (offline test calls each tool with a valid and an invalid argument). Measured tools/list drop about 4.3k chars on the probe dump.
</details>

Review notes:
- tests/test_tool_schemas.py imports pytest, which is not declared in host/pyproject.toml or anywhere else in the repo (the venv has it only because it was installed by hand). A fresh install cannot run the new test file from the instructions in its docstring. Not amended here; either add a test extra or leave it as a known gap.
- Non-blocking: _compact_schema also drops a top-level "title" on each input schema, not only property titles. Harmless and counted in the 162 figure, so left as is.
- Non-blocking: the one-line module docstring in tests/test_tool_schemas.py contains a run instruction. It is comment-like under the no-comments rule, but tests/test_live.py uses the same pattern, so left as is.

## 6. `index-findnodes-names` (pr, ready)

**Index passive node names once per lookup call**

Name references in tree_allocate, build_simulate and tree_deallocate each scanned every passive node, so a 200-name call did 200 full passes. A per-call index of lowercased names and stats replaces those scans; on the 0_5 tree in LuaJIT, 200 names went from about 150-180 ms to 58-61 ms. Node ids and tree_search ordering are unchanged, and the new test fails with the source reverted.

<details><summary>Spec</summary>

In bridge/PoBMCP/Api.lua, build a lowercased name and stat index once per call and use it in resolveNode for every reference, instead of a full pairs(spec.nodes) scan per name. Output and byCost ordering must stay identical.

Test plan: Fails before: a counter of node visits for 200 name references is about 980k. Passes after: visits are one index build plus O(1) per reference, and for a set of 20 name refs the returned node ids and byCost order equal the old output (paired LuaJIT run on the same tree data).
</details>

Review notes:
- Undisclosed single-lookup slowdown: the per-call index is built on every findNodes call that has no shared cache, so one-name calls (tree_search, tree_path_to, tree_get) got slower on the real 0_5 tree in LuaJIT: tree_search 'life' 0.84 ms -> 1.79 ms, 'damage' 1.38 ms -> 2.35 ms, resolve single name 0.60 ms -> 1.45 ms. Batch calls win (20 names 14.7 ms -> 8.0 ms, 200 names 152 ms -> 63 ms), but the PR body does not mention the single-call cost. Fixing it would need a no-cache path that keeps the original scan or a lazier index; not done here.
- Scope note: the test is standalone LuaJIT with stubs, and the live PoB tests in tests/ (test_buildplanner.py, test_notes_consent.py) need a running PoB and were not run. The repo's Python tests cannot run offline here.
- Fixed: the new tests/tree_lookup_test.lua had three rationale comment lines, which the no-code-comments rule forbids. They were removed and the commit amended (now 8686f79b9dbd7226c63847a25c5c2836d54140a8, one commit on 82cae14, author da.sanchez.suarez@gmail.com, no attribution lines).

## 7. `reconnect-on-stale-socket` (pr, ready)

**Reconnect to the bridge when it closed the connection before a call**

A call after the bridge had closed its end of the socket was sent on the dead connection and failed with DISCONNECTED, so the first call after every PoB restart failed before the next call reconnected. The client now checks for a peer-closed socket before sending and reconnects first. A request that was sent and got no reply still raises DISCONNECTED and is never resent.

Against a fake bridge on 127.0.0.1, the first call after a peer close went from DISCONNECTED to success.

<details><summary>Spec</summary>

In host/pob_mcp/client.py call(), detect a dead socket before sending (select with zero timeout plus recv(MSG_PEEK) returning b'') and reconnect; keep DISCONNECTED only for a request that was actually sent and got no reply.

Test plan: Fails before: fake bridge accepts, reads, closes, and the first call raises DISCONNECTED. Passes after: the same sequence succeeds on the first call after a reconnect, and a bridge that closes after receiving the request still raises DISCONNECTED (offline, fake bridge on 127.0.0.1).
</details>

Review notes:
- Test convention: tests/test_client_reconnect.py uses pytest, but the repo's existing tests are standalone scripts with check() and exit codes, and host/pyproject.toml does not declare pytest. The file only runs after pytest is installed into the shared venv, which is not documented anywhere in the repo.
- Evidence scope: the 'first call after every PoB restart' cause is inferred from the code path and the fake bridge, not from a live PoB restart. The commit body states it as fact. The implementer's own caveat says the live restart path was not exercised.
- Timing: test_call_after_bridge_closed_connection_reconnects relies on time.sleep(0.1) for the FIN to arrive. It passed 6 of 6 runs here (3 more in this review), but it is timing-dependent on a loaded machine.
- Coverage: only the 2 offline tests in tests/test_client_reconnect.py were run. The other tests (test_buildplanner, test_notes_consent, test_two_clients, test_live) need a live PoB on port 49101 and were not run.
- Windows-only target: the code path (select on a socket plus MSG_PEEK) was verified on macOS only. The project ships Windows-only, so select and MSG_PEEK behaviour there is unverified.

## 8. `windows-device-names-buildplanner` (pr, ready)

**Reject Windows device names that carry an extension in build file names**

Windows treats the part before the first dot as the device name, so NUL.tar, COM1.x and LPT9.backup target device files, and the superscript COM and LPT variants were not matched. The reserved-name check now tests that part and includes the superscript digits. Offline unit tests: 9 of 13 fail on the base file and all 13 pass with the change, and ordinary names such as nullify and com-build are unchanged.

<details><summary>Spec</summary>

In host/pob_mcp/buildplanner.py, test the part before the first dot against the reserved device set (case-insensitive), and add superscript digit variants COM1-3 and LPT1-3. Add unit tests in the new offline suite.

Test plan: Fails before: 'COM1.x', 'NUL.tar', 'nul.txt', 'LPT9.backup' and 'COM¹' produce valid build names. Passes after: those names are rejected and ordinary names such as 'nullify' or 'com-build' still pass (offline unit test; Windows device behaviour not executed on macOS, noted in the PR).
</details>

Review notes:
- Not rebased on offline-unit-tests: base 82cae14 has no tests/unit suite or conftest, so the new tests only run standalone via their own sys.path insert. A trial merge onto offline-unit-tests (git merge-tree, no working-tree changes) is clean and 16 tests pass there, so this is a sequencing note, not a blocker.
- Once the offline suite lands, tests/conftest.py already inserts the host path, so the sys.path block in tests/unit/test_file_stem.py is redundant (nit).
- Trailing space before the dot (e.g. "NUL .txt") is not treated as reserved. Windows strips trailing spaces from the device name, but the spec asks for the part before the first dot, and Windows behaviour was not executed here, so this is a possible follow-up only (nit).
- Pre-existing: re.fullmatch with \d matches non-ASCII Unicode digits, which Windows does not reserve. Not introduced by this change (nit).
- Commit subject and body follow the repo's sentence-style convention. Author is da.sanchez.suarez@gmail.com, one commit, no attribution lines, no code comments, no local paths.

## 9. `validate-before-mutate-partial-errors` (pr, ready)

**Validate tree, config and class args before any build mutation**

A tree_deallocate, config_set or build_set request that failed partway used to leave the earlier changes applied, with no undo entry or recalculation. Each handler now resolves and validates every ref, value and class before it mutates the build, so a failing request leaves the build unchanged. The offline LuaJIT check on a stubbed build goes from 4 failing checks to 0, and valid requests behave as before.

<details><summary>Spec</summary>

In bridge/PoBMCP/Api.lua, resolve and validate every ref in tree_deallocate before DeallocNode; validate every var in applyConfigValues before assigning configTab.input; look up the ascendancy in build_set before spec:SelectClass. Failing requests then leave the build unchanged.

Test plan: Fails before: a LuaJIT run on a stubbed build shows a deallocation or config write persisting after a later error. Passes after: the same scripted failing requests leave the build table identical to its pre-call state, and valid requests behave as before.
</details>

Review notes:
- Nit: the Python wrapper tests/test_validate_before_mutate.py has a docstring that restates the test's purpose; the repo convention favours no comments, so it could be dropped (non-blocking).
- Nit: the implementer's evidence says the tool list is unchanged at 44 tools; this is true (the diff touches no host/ files, so the host tool list cannot change), but the clause is not needed in the PR body.
- Not verified: the live tests (tests/test_live.py, test_notes_consent.py, etc.) need a running Path of Building on port 49101 and were not run; the new offline check exercises the validation ordering against a stub build, not the in-game UI. Verified: the offline LuaJIT check passes on the branch (16 PASS, exit 0) and fails 4 checks with Api.lua reverted to 82cae14 (tree_deallocate, config_set, build_set failing-request-unchanged, build_set bad level), matching the implementer's report. tests/test_validate_before_mutate.py passes on the branch and fails on the reverted source. Pre-PR gate comment grep returns no hits; no scratch paths, attribution lines or Co-Authored-By in the commit or diff.

## 10. `output-schema-policy` (direction, ready)

**Pin the tool result shape: outputSchema and structuredContent on every tool**

Adds an offline test that every tool declares an outputSchema and that a tool call returns structuredContent, so a later change to structured output has to be deliberate. Policy kept as is (no structured_output=False), so tools/list stays at 30,957 chars and build_list still sends 36,179 wire chars per call; the savings come from compact text, not from dropping these fields.

<details><summary>Spec</summary>

Keep outputSchema and structuredContent (the MCP spec says structuredContent MUST when outputSchema is declared). Do not set structured_output=False yet. Savings come from compact text (PR compact-tool-text), not from removing protocol fields.
(alternatives considered, not to implement: (a) structured_output=False on all 44 tools: saves about 4.1k chars of tools/list and the duplicate structuredContent per call, but clients lose typed results. (b) structured_output=False only on the largest read tools (build_list, config_list, tree_search, items_equipped). Pick (a) or (b) only after a live Claude Code session shows which copy the model receives.)

Test plan: Measure tools/list chars and per-call wire bytes with the probe before and after. Live check in Claude Code: call build_list once and confirm which payload reaches the model (text or structuredContent). Offline test asserts structuredContent is present for the chosen option.
</details>

Review notes:
- Fixed in the commit: tests/test_output_policy.py used the pytest-only monkeypatch fixture and had no script entry point, so it could not run with the repo's test convention (script-style files with check() and asyncio.run(main())). Rewrote it in that style with no pytest dependency; amended into the single commit 2f39236.
- Fail-before is not applicable: the commit changes no source, so the test passes on the base code by design. Mutation check on the amended file: setting structured_output=False on pob_state makes both checks fail (exit 1); reverted, server.py unchanged in the commit. Offline run on the unmodified code: 3 checks pass, exit 0.
- The commit saves nothing by itself: tools/list stays at 30,957 chars and build_list at 36,179 wire chars. It is a regression guard for the chosen policy, so its value is only to keep a later structured_output change deliberate. The before/after numbers in the body are the implementer's synthetic-payload measurements; I re-ran the probe (44 tools, 30,957 chars, 1,136 instruction chars, build_export_game 3,228) and they match.
- Not verified: the live Claude Code check of whether the model receives the text or the structuredContent copy, and the Lua harness (host-only change, not run).
- Author is DanielS <da.sanchez.suarez@gmail.com>, one commit on 82cae14, no trailers, no scratch paths in code, tests or message. The pre-PR gate grep on the diff finds no comment lines beyond the module docstring and one noqa lint directive. Nothing pushed, no PR opened.

## 11. `detail-size-policy` (direction, ready)

**Add summary views to the large list tools and cap affix_rank lists**

tree_get, build_summary, skills_list and items_equipped take summary=true for counts and the first 10 entries (items_equipped lists every slot without mods or raw text), and their default output stays byte-identical. On a synthetic build fixture the summary views are 30-86% smaller (build_summary 6,619 to 1,742 bytes), and affix_rank now caps each list at 20 with a total count, which changes its default output (4,705 to 2,381 bytes).

<details><summary>Spec</summary>

Add an opt-in summary flag to tree_get, build_summary, items_equipped and skills_list, with counts plus top-N entries. Keep the current output as the default so existing clients are unchanged. For affix_rank, cap each bucket at top 20 with a total count. Mention summary-first in the instructions.
(alternatives considered, not to implement: (a) Make summary the default: smaller responses for every call, but a change in output shape that existing clients may rely on. (b) Cursor pagination on the same tools: more protocol work for a single build's data.)

Test plan: Fake-bridge test: summary=true returns counts and at most N entries for each tool and the default output is byte-identical to the current output. Harness measurement on a real build once the headless run is approved (see issue on measuring real responses).
</details>

Review notes:
- Fixed in the single commit (amended, still one commit, author da.sanchez.suarez@gmail.com, no attribution lines): the commit body said items_equipped returns "the first 10 entries", but its summary returns every equipped slot without mods or raw text. The corrected body is in the commit field.
- Judgment call, not fixed: affix_rank's cap of 20 applies to every call, so its default output changes (4,705 to 2,381 bytes on the fixture, with new *Total keys and truncated lists). The spec explicitly asks for this cap, but it conflicts with the general 'default unchanged' rule. A reviewer may prefer making it opt-in; the commit body discloses the default change.
- Verified: all 7 tests in tests/test_detail_size.py pass in the worktree. With host/pob_mcp reverted to 82cae14 (server.py restored, detail.py removed), 6 fail and the default-output test passes, as claimed. tools/list reproduces at 30957 to 31404 chars and instructions at 1136 bytes to 1236.
- Verified: default output of tree_get, build_summary, skills_list and items_equipped is byte-identical to baseline on the same fake bridge. Summary sizes reproduce (tree_get 1080 to 758, build_summary 6619 to 1742, skills_list 6138 to 1281, items_equipped 7257 to 1024).
- Verified against bridge/PoBMCP Lua: field names used by detail.py (keystones, notables, ascendancyNodes, jewelSockets, skillGroups, gems, isMain, warnings, slot, name, base, rarity, ranked, cappedAlready, noEffect, notUnderstoodByPoB) match the bridge output. affix_rank's 'ranked' is already sorted descending by the focus score, so the first 20 are the best. No outputSchema change is needed (all schemas are open dicts).
- Not verified: the sizes come from a synthetic fixture only, since headless PoB is not available. The offline run of the other tests (test_buildplanner, test_notes_consent) is blocked because they need a live bridge; they were not run.
- No local or scratch paths, Co-Authored-By or AI attribution lines in the diff or message. The only added comment-like lines are the module and test docstrings, which match the repo's existing docstring convention.

## 12. `config-list-options-cap` (direction, ready)

**Cap config_list list options at 20 and add a per-var query**

config_list copied every list option into each entry, so one long list (enemy type, for example) dominated the response. Entries now return at most 20 options with optionsTotal, and query set to an exact var name returns that list in full; limit is unchanged. On a synthetic 80-entry payload the default response drops from 14,973 to 7,787 bytes, and tools/list grows by 88 chars from the description hint.

<details><summary>Spec</summary>

Return at most 20 options per entry with an optionsTotal field. Add an optional query argument that returns the full option list for one var. The limit argument keeps its current meaning.
(alternatives considered, not to implement: (a) Return only the current value plus a count for list options, with no full list in config_list. (b) Leave output unchanged and document the size.)

Test plan: Fake-bridge test with an 80-entry payload where one list option has 200 values: config_list returns at most 20 options and optionsTotal=200; config_list(query=var) returns all 200; the output for non-list options is unchanged.
</details>

Review notes:
- Removed a run-instruction comment from tests/config_list_cap.lua and amended the single commit (old 4e42d93 is now f946acf). Author remains DanielS <da.sanchez.suarez@gmail.com>, no attribution lines.
- Reverting bridge/PoBMCP/Api.lua to 82cae14 makes 5 of 9 checks fail; with the fix all 9 pass. The offline pytest wrapper passes (1 passed).
- Probe re-measured on the worktree code: tools/list 30,957 -> 31,045 chars (+88), instructions unchanged at 1,136. The probe was run with cwd in the worktree host dir so it imported the worktree pob_mcp, not the main clone.
- The spec asks for an optional query argument; query already exists as a substring filter. The implementation reuses it and returns full lists only when query equals a var name exactly, so a broad query still returns capped lists. This is a reasonable reading and is noted in the commit body, not a breaking change.
- The +88 chars of docstring hint add to the fixed tool-list cost, which works against the token-saving goal; it is kept because the model needs the hint to use optionsTotal and query.
- Not verified against a live PoB: real ConfigOptions list sizes and wire size with indented JSON are unmeasured. test_buildplanner.py and test_notes_consent.py need a live PoB and were not run.

## 13. `tool-text-accuracy-and-trim` (direction, ready)

**Trim tool descriptions, document the tab switch and narrow the undo claim**

Trims the descriptions of 11 tools, leaving build_export_game for its own PR, and states the tab switch on the six tools with a reveal parameter. The Ctrl+Z claim is narrowed to tree, skill and item edits, which still overstates skill_group_add and main_skill_set. tools/list drops from 30,957 to 30,014 chars (-3.0%).

<details><summary>Spec</summary>

Apply the trimmed docstrings in the scratch directives/docs.json for every tool except build_export_game (covered by its own PR), keeping ask-first, consent and error-code phrases. Add one sentence to each reveal-bearing tool: 'Switches PoB to the affected tab unless reveal=false.' Narrow the instructions and README undo claim to tree, skill and item edits.
(alternatives considered, not to implement: (a) Add AddUndoState pushes to config_set, main_skill_set and skill_group_add so the universal Ctrl+Z claim is true. (b) Drop the reveal parameter and always reveal, or never reveal.)

Test plan: Measure tools/list: about 30,957 to about 28,500 chars. Offline test asserts every tool with a reveal parameter mentions reveal in its description and no tool description regresses below the error-code phrases. Confirm the undo and tab-switch claims in a live PoB before merging.
</details>

Review notes:
- Undo claim still overstates for skill edits: skill_group_add (bridge/PoBMCP/Api.lua:769-797) and main_skill_set (Api.lua:933-1010) never call AddUndoState; only skill_group_edit (Api.lua:909) does. The narrowed wording 'tree, skill and item edits' is therefore still false for two of the three skill tools. The wording comes from the spec. Fix by naming skill group toggles only, or by adding AddUndoState to skill_group_add and main_skill_set (spec alternative a).
- character_import always switches PoB to the TREE tab (bridge/PoBMCP/Account.lua:457) with no reveal parameter exposed, and its docstring does not mention the tab switch. It is outside the spec's reveal-bearing set, but the user-visible behaviour is undocumented. This is pre-existing and not introduced by the branch.
- Undo and tab-switch claims are unverified against live PoB; the Lua was only read, not run. The reveal test checks the description text, not the behaviour.
- Minor: the only word dropped from an error-code-adjacent description is WITHOUT emphasis in build_simulate. No uppercase error codes were lost or added.
- Offline tests: only tests/test_tool_descriptions.py runs offline. tests/test_buildplanner.py and the other test files fail at collection on both base and branch because they need a live PoB on port 49101.

## 14. `cache-expensive-ranking-calls` (direction, ready)

**Reuse anoint and affix rankings until the build changes**

Anoint and affix rankings are now cached per build object and output revision, keyed on carrier item, focus, limit and custom lines, so any build change or recalculation clears them. A warm call makes no calc passes: with stubbed PoB objects the offline check counts 0 where the uncached code made 5 (anoint_rank) and 50 (affix_rank). Wall time on a real PoB build is not measured yet.

<details><summary>Spec</summary>

Measure cold wall time for one anoint_rank and one affix_rank on a test build first. Then cache the ranked result keyed on build.outputRevision, the carrier or amulet raw text, focus and the custom lines, and clear it on any change. Warm calls skip the calc passes.
(alternatives considered, not to implement: (a) PoB's accelerated calc path (fastCalcOptions) for item-mod probes, adopted only after a paired comparison shows identical ranked output on several builds. (b) Lower the number of probes per call.)

Test plan: Paired run on the same build: cold and warm timings for both tools, and the warm result equals the cold result. Invalidation test: change one config value and confirm the next call recomputes. Needs the approved PoB headless run.
</details>

Review notes:
- Cold and warm wall time on a real PoB build is not measured. The spec's first step was a measurement gate, and the headless PoB run was denied with no recorded approval, so the speedup is unverified. Measure before any PR claims a speedup.
- Fixed in review: the cache was keyed only on build.outputRevision. Two builds both start at revision 1, so a second build with the same revision received the first build's ranking, including a notable allocated only in the second build. The cache now also keys on the build object. Two new offline checks fail on the previous code and pass now. The fix is folded into the single commit.
- Config changes set buildFlag in pob2/src/Classes/ConfigTab.lua, which bumps outputRevision on the next recalculation, so the cache clears on config changes. This was checked by reading PoB source, not by running PoB.
- Only tests/test_rank_cache.py runs offline. The other tests/test_*.py scripts need a live PoB bridge and were not run.
- Cached results are returned by reference. The bridge does not mutate them, but a future caller that did would corrupt the cache.

## 15. `ci-and-dependency-pinning` (direction, ready)

**Add an offline CI workflow and lock the host dependencies**

The workflow runs the offline tests and builds the host wheel on Ubuntu and macOS with Python 3.10 and 3.13. Committing host/uv.lock pins mcp to 2.3.0 on every machine, and a pytest dev extra supports the test step. The tool surface is unchanged: 44 tools, 30,957 chars, instructions 1,136 chars, same as before.

<details><summary>Spec</summary>

Add a GitHub Actions workflow on ubuntu-latest and macos-latest with Python 3.10 and 3.13. It runs the offline suite and builds the host wheel. Commit a uv.lock so the mcp SDK resolves the same version everywhere.
(alternatives considered, not to implement: (a) Pin mcp==2.3.* in a dev requirements file instead of uv.lock. (b) Add only the wheel build and skip the test matrix.)

Test plan: Workflow green on a PR from a fork, with the offline suite passing on both OS and both Python versions. Locally, `uv sync --locked` in host/ reproduces the lock. Live PoB tests stay out of CI.
</details>

Review notes:
- The offline step runs only tests/unit, which holds just this commit's three config-text tests. The root-level tests (test_buildplanner.py, test_notes_consent.py, test_two_clients.py) need a live PoB bridge on 127.0.0.1:49101, so on this base CI does not exercise the host or bridge at all. It is only a real suite once the offline-unit-tests branch (c2dad20) lands; merge order matters.
- tests/unit/test_ci_config.py checks substrings of the workflow, lock and pyproject text rather than parsing them, so it is brittle (e.g. the exact quoting "'3.10'"). It catches a missing file or item, not a broken workflow.
- Not verified here: the GitHub Actions run itself, the ubuntu-latest leg, and that astral-sh/setup-uv@v10 exists at runtime. The first real check is the fork PR's CI.
- host/dist is not in .gitignore, so a local `python -m build --wheel host` leaves untracked output in the checkout. Nit only; CI runs in a fresh checkout.

## 16. `instructions-rewrite` (pr, unreviewed)

**docs: tighten server instructions and fix pob_state guidance**

The server instructions now start with pob_state instead of build_summary, cover the never-saved build case for UNSAVED_CHANGES, and drop per-tool error text that the tool descriptions already carry. Instructions shrink from 1,136 to 981 characters, sent once per session; the tool list is unchanged at 44 tools and 30,957 characters.

<details><summary>Spec</summary>

Replace INSTRUCTIONS in host/pob_mcp/server.py with the variant in the scratch directives/instr_new.txt (981 chars, from 1,136). It orients with pob_state, adds the never-saved build case (use build_save with saveAs first), and removes per-tool error text that tool descriptions already carry. Keeps every cross-tool rule.

Test plan: Fails before: instructions are 1,136 chars and point to build_summary first. Passes after: instructions are at most 1,000 chars, mention pob_state first, contain the never-saved sentence, and every snake_case identifier in them is a real tool or parameter (offline check already used in the audit).
</details>

## 17. `dedupe-batch-change-blocks` (pr, unreviewed)

**build_edit_batch: report one changes block per batch**

## 18. `trim-build-export-game-description` (pr, wip)

**trim-build-export-game-description**

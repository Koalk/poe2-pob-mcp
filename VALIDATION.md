# VALIDATION

This branch (`all-fixes`) collects fixes and improvements for poe2-pob-mcp found by an audit of token use,
performance, bugs and usage guidance. It was prepared on macOS, where Path of Building (PoE2) can't run, so
**nothing here has been checked against a live PoB yet**. Finish and validate it on Windows with a real
Path of Building (PoE2) **0.26.0** by giving Claude Code the prompt below.

## What's here

| Path | Contents |
|---|---|
| `validation/BRANCHES.md` | Every fix branch in merge order, with status, PR text, spec, test plan and review notes |
| `validation/0.26.0/REPORT.md` | Static compatibility check of the bridge against PoB 0.26.0 |
| `validation/0.26.0/*.patch` | Fixes for 0.26.0 (two BREAKING: `new()` no longer accepts constructor args, which breaks item parsing and every account command) |
| `validation/wip/trim-build-export-game-description.patch` | Uncommitted work for the one branch that never got committed |
| `validation/issues/` | Drafts for maintainer decisions (not filed) |

State when handed over: branches 1-5 in `validation/BRANCHES.md` are merged here; 6-15 are reviewed and
pushed but not merged; 16-17 are committed but were never independently reviewed; 18 exists only as the WIP
patch. All fix branches are on the same remote as this branch. Offline tests are run with
`python -m pytest tests` from the host venv (`tests/live` needs a running PoB).

## Prompt

> Finish and validate the `all-fixes` branch of this repo (poe2-pob-mcp) against a real Path of Building
> (PoE2) 0.26.0 on this Windows machine. Read `VALIDATION.md`, `validation/BRANCHES.md` and
> `validation/0.26.0/REPORT.md` first. Commit as `da.sanchez.suarez@gmail.com`, sentence-style subjects like
> the repo's history, no AI attribution lines, no code comments unless they stop a reader doing the wrong
> thing. Ask me before pushing.
>
> 1. **Setup.** Install PoB (PoE2) 0.26.0 if missing. Fetch all branches from `origin`. Run `install.ps1`
>    against a separate PoB test install (see README "Development") so my everyday PoB is untouched, and use
>    `POB_MCP_PORT=49101`. Record baselines on `main` first: `tools/list` size (compact JSON chars and tool
>    count), instructions length, and the response size and wall time of every tool you can call on one
>    realistic build (import one with `build_import`, XML or code). Note `main` itself is expected to fail
>    on 0.26.0 for items and account commands (see the report); record which.
> 2. **Merge.** On `all-fixes`, merge branches 6-15 from `validation/BRANCHES.md` in order with
>    `git merge --no-ff`, resolving conflicts so both intents survive (most conflicts are in
>    `host/pob_mcp/server.py` decorators and `Field` bounds). Run the offline tests after each merge.
> 3. **Unreviewed and WIP.** Review branches 16-17 the way BRANCHES.md describes the others (diff minimal,
>    test fails without the change, offline tests pass); fix or drop, then merge. Apply
>    `validation/wip/trim-build-export-game-description.patch` on a new branch from `main`, finish it with a
>    test, review, then merge.
> 4. **0.26.0.** Apply `validation/0.26.0/*.patch` in order (they were written against `main`; adjust if a
>    merged branch touched the same lines). Decide with me on `03-allow-pob-codes-import.patch`: it widens
>    the import allowlist, which is an SSRF control.
> 5. **Live validation.** With the test PoB 0.26.0 running the bridge from this branch, work through every
>    item under "Validate live on 0.26.0" in the report, then call every tool at least once on the same
>    build as the baseline, including: an item paste through `item_parse`, `item_add` and `gear_compare`;
>    `affix_rank` and `anoint_rank` (check the probes still parse and the cache returns identical results
>    until the build changes); tree search/path/allocate on the 1_0 tree; `build_simulate`; a failing
>    `build_edit_batch` (tree must be restored); snapshots; `build_export`/`build_import` round trip;
>    `build_export_game` with a Trinket and Set 3 weapons; `config_list` with and without a query;
>    the account flow (login, `characters_list`, `character_import`, expired token). Run `tests/live`,
>    `tests/test_two_clients.py`, `tests/scenario.ps1` and `tests/security/attack.py` against the test PoB.
>    Fix anything broken with a test where possible.
> 6. **Measure.** Repeat the step 1 measurements on `all-fixes` and put a before/after table in this file,
>    noting anything that got bigger or slower.
> 7. **Finish.** Replace `validation/` and this file's handover sections with a short "Validated on PoB
>    0.26.0" section listing what was checked, update the README's tested-version line, run all tests, and
>    give me a summary of what changed, what failed, and which `validation/issues/` drafts are still worth
>    filing upstream.

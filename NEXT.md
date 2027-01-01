<!-- Version: 0.3.0-dev | 2026-12-31 -->
# NEXT — continue the Godot 4.8 rewrite from exactly here

This file is the handoff for the next agent session. It records the original
plan, what has been achieved, what remains, and every convention/ruling needed
to continue without re-discovering anything.

**Read these two documents first (they are the authority):**
- Spec: `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`
- Plan: `docs/superagent/plans/2026-12-31-godot-rewrite-engine-parity.md` (Plan 1 of 3 — the 28-task engine-parity plan)

The project: rewrite the deterministic Python CRPG *The Cradle Plateau: The
Wrath of Doctor Voss* (Python 3.12 + tcod, still present in `src/`, `tests/`)
as a Godot 4.8 game, preserving the abstract game logic with **golden-hash
parity** as the acceptance proof. The Python implementation is the *parity
oracle* during development and is removed only in a later phase (Plan 3).

---

## 0. TL;DR — resume in 60 seconds

- You are on branch **`godot-parity`** (continues after PR #4 merged into `main` at `fc584f2`; the work lives in this branch/worktree). HEAD at handoff: see `git log -1`.
- **Done & merged: Tasks 1–26 of 28** (foundations, determinism kernel, content loader/audit, test runner, CI job, transactional engine core, persistence + save I/O, journey harness, sim_cli, cross-engine parity driver, CI parity job, creation director + first cross-engine parity script, roster director, training director, credit director, body module, timekeep + infirmary + PyJson int-key fix, outfitter director + minimal quests score slice, trail + encounters directors, combat director + engine.regs bridge, feats director, sites director + minimal scripts slice, scripts director full port + quests slice, quests director: filmon_consult/debrief/end_game, tribunal director). Godot suite: `25 files, 246 passed, 0 failures`. Parity scripts `13_muster.txt`, `14_roster.txt`, `15_training.txt`, `16_credit.txt`, `18_infirmary.txt`, `19_outfitter.txt`, `20_trail.txt`, `21_combat.txt`, `22_feats.txt`, `23_sites.txt`, `24_scripts.txt`, `25_quests.txt`, `26_tribunal.txt` all PARITY OK (no 17 script). Python oracle: `708 passed` (694 baseline + 14 new parity-tool tests in `tests/test_parity_tool.py`) + `cradle-content-check` OK.
- **Next action: Task 27 — "Integration — golden gate, audits, performance"** (full text: plan §"Task 27"): `godot/tests/test_campaigns_gd.gd`, `godot/tests/test_economy_gd.gd`, `godot/tests/test_audits.gd`, `tools/gen_verb_fixture.py`, `godot/tests/fixtures/verb_table.json`. See §6-T27.
- Then T28 (closeout + final whole-branch review), following the plan's wave table (§1 below).
- All work is on `godot-parity`; `main` carries merged PR #4 (Tasks 1–10 + bundle content path fixes `096f3b4`, `83a6579`).

---

## 1. Original plan vs. achieved

Plan = 28 tasks in 22 waves (table from the plan, statuses added here).
"Done" = implemented, task-reviewed (spec + quality), and merged into
`godot-parity` via `--no-ff` merge of its per-task branch.

| Wave | Task | Status | Commits (branch history) | Notes |
|---|---|---|---|---|
| 1 | **T1** Godot scaffold, headless test runner, CI job | ✅ | `ebfb3cd`, `2975154` (+plan `d3ed50e`) | Runner contract + engine-fact deviations (below) |
| 2 | **T2** Relocate content + golden data (shared, single copy) | ✅ | `0133635` (+plan `e050f88`) | 59 pure renames; oracle 693 green; PyInstaller datas dest amended (`096f3b4`) |
| 3 | **T3** Content loader with oracle-locked load order | ✅ | `689c020`, `84bfbca` (merge `000d71a`) | 48-file load order byte-identical to oracle fixture |
| 3 | **T5** Python-semantics compatibility helpers (`py_compat.gd`) | ✅ | `1cd38e6` (merge `9130100`) | floor div, banker's round, tuple cmp, `parse_dice`, `bit_length` |
| 3 | **T6** Bit-exact CPython MT19937 port | ✅ | `569b7af` (merge `be318e9`) | plan amended `050ba47` — see incident below |
| 3 | **T8** Canonical JSON serializer + sha256 (`py_json.gd`) | ✅ | `b3105c3`, `506ed4b`, `a2152d4` (merge `db720e8`) | byte-identical to `json.dumps(sort_keys=True, separators=(",",":"))` |
| 4 | **T4** Content audit port (`contentaudit.gd`) | ✅ | `ead2b1a` (merge `704fac9`) | 15 check families, corruption tests, mutation-tested BFS |
| 4 | **T7** SeededRng port (draw log, rollback, replay hash) | ✅ | `34fe98b`, `5c989c0` (merge `17007e5`) | fixture byte-identical under Python 3.12 |
| 5 | **T9** Engine foundations (errors, events, types, support) | ✅ | `8233aed` (merge `a2e6fb3`) | 33-case cross-engine mutation matrix identical |
| 6 | **T10** State, command registry, engine core w/ transactional dispatch | ✅ | `b02a62d`→`a42c41e`, `3394c71` (merge `de5c5e0`) | recovered post-usage-limit; review fix round 1 (type-safe compares, args copy) |
| 7 | **T11** Persistence + save I/O (`persistence.gd`, `paths.gd`, `saveio.gd`) | ✅ | `2583e9a`, `42b60a5`, `e27555f` (merge `a51f376`) | review fix round 1: `restore` guards missing `expedition.ranks` |
| 8 | **T12** Journey harness, `sim_cli`, parity driver, CI parity job | ✅ | `8054620`, `4bf11ff` (merge `f243576`) | review fix round 1: parity/sim_cli tests + dedupe temp helpers |
| 9 | **T13** creation director (+ first parity script) | ✅ | `7c9f6a1` (merge `7f403a1`) | ruled minimal `open_stock` slice in `outfitter.gd`; review Approved (3 minors deferred) |
| 10 | **T14** roster director | ✅ | `2e1a209`, `df98912` (merge `a93e872`) | pre-review fixed stale chr.list not-ported sentinel in test_contracts_gd.gd; review Approved (5 minors deferred) |
| 11 | **T15** training director | ✅ | `361013d` (merge `7e16880`) | review Approved (5 minors deferred) |
| 12 | **T16** credit director | ✅ | `9241cf9`, `6172acd` (merge `7273fb2`) | review fix round 1 removed GameState-injected tests → pure cap helpers + mustered-party-subset dispatch test |
| 12 | **T17** body module | ✅ | `05b4824` (merge `c33dd3c`) | Body.fresh replaces inline creation body; review Approved |
| 13 | **T18** timekeep library + infirmary director | ✅ | `5bc5019`, `03a2d38`, `7f38f06` (merge `73a3ab0`) | PyJson int/bool-key serialization fix included; fix round 1 committed fallback tests |
| 13 | **T19** outfitter director | ✅ | `e47a412` (merge `9f3a6fb`) | minimal quests `update_score` slice included; review Approved |
| 14 | **T20** trail + encounters directors | ✅ | `b1fd0fd` (merge `59c1502`) | review Approved (3 minors deferred) |
| 15 | **T21** combat director | ✅ | `35deac9`, `8e78d18` (merge `b462d18`) | ruled engine.gd regs field; pre-review updated stale T20 trail T21-lock tests; review Approved (8 minors deferred) |
| 16 | **T22** feats director | ✅ | `a845b95`, `cc10154` (merge `c37f6ee`) | pre-review updated stale T20/T21 feats-lock assertions; review Approved (6 minors deferred) |
| 17 | **T23** sites director | ✅ | `0dcd677` (merge `244a2a4`) | ruled minimal scripts.gd slice; review Approved (5 minors deferred) |
| 18 | **T24** scripts director (site DSL + special scenes) | ✅ | `517bb63`, `66446b5` (merge `bd90d61`) | review fix round 1: option_key/damage gates + RED-evidenced wood/vendor/filmon tests; stale T23/T21 script-lock tests updated |
| 19 | **T25** quests director | ✅ | `a5a4a34` (merge `79df770`) | review Approved (3 minors deferred) |
| 20 | **T26** tribunal director | ✅ | `9a41751` (merge `563739d`) | mini-golden hashes match hashes.json; stale T20/21/23/24/25 T26-lock tests updated; review Approved (4 minors deferred) |
| 21 | **T27** Integration — golden gate, audits, performance | pending | — | THE parity gate: 4 campaigns ×3 + advanced_training vs `golden/hashes.json` |
| 22 | **T28** Plan-1 closeout — verification evidence and docs | pending | — | |

After Plan 1: **Plan 2** (spec §9 phases 4–5: presentation & platform —
isometric world, UI, exports) and **Plan 3** (phase 6: Python removal) are
not written yet. Write Plan 2 with the `writing-plans` skill once T27/T28
close; it must build on the as-built engine surface (see §8).

### What exactly was built (files on `godot-parity`)

```
godot/
  project.godot                    Godot 4.8 project (gl_compatibility)
  .gitignore
  content/                         the 48-file JSON content pack (moved from src/cradle/content)
  sim/                             pure sim code (RefCounted only; NO scene tree access)
    py_compat.gd                   Python semantics: py_floor_div, banker_round, cmp_tuples, parse_dice, bit_length
    mt19937.gd                     bit-exact CPython MT19937 (seeding incl. init_genrand prefill, randint/randrange, 625-int state)
    py_json.gd                     Python-canonical JSON dumps + sha256_hex + event_stream_hash
    rng.gd                         SeededRng: d100/dice/chance/pick + draw log + checkpoint/rollback + state/restore + replay_hash
    errors.gd                      error RECORDS ({__err__: DomainError|ContentError|SaveError|InvariantBreach, ...})
    events.gd                      event constructors (MSG/MENU/STATE/MAP/COMBAT/SFX_FLAG/SAVE_WRITTEN/ENDING/ERROR) + stamp
    types.gd                       SimTypes consts (all 17 Literal enums) + member/DTO validators (hand-written, error strings byte-exact)
    support.gd                     lookup guards, thaw, party helpers, require
    state.gd                       GameState factory, invariants, clone/project (T10)
    commands.gd                    67-verb registry + validate -> error records (T10)
    engine.gd                      CradleEngine: dispatch, core handlers, build_engine with real SaveIO sinks (T10/T11); carries Python-compatible `regs` (set in build_engine, T21)
    persistence.gd                 port of persistence.py: snapshot/validate/restore, site helpers (T11)
    body.gd                        T17 Body static library (fresh/apply_damage/heal/can_act/roll_area)
    timekeep.gd                    T18 Timekeep static advance (clock/time_out, aging, decline stages)
    directors/                     combat.gd (T21 combat director), creation.gd (T13 port of creation.py + starter_six; T17 uses Body.fresh), credit.gd (T16 port of credit.py: withdraw/deposit + static apportion/treasury_within_cap/credit_within_cap), encounters.gd (T20 encounters director), feats.gd (T22 feats director), infirmary.gd (T18 stay: resthouse heal/rest + Timekeep.advance), outfitter.gd (T19 full port of outfit.py: open_stock + list_page/buy/sell/use_item/distribute/trade/give), quests.gd (T25 full port of quests.py: update_score/add_infamy/infamy_tier/filmon_consult/debrief/end_game), roster.gd (T14 port of roster.py: list/add/drop/rename/purge/designate_automaton/inspect), scripts.gd (T24 full port of scripts.py, replacing T23 minimal run_square slice), sites.gd (T23 sites director), trail.gd (T20 trail director), training.gd (T15: train/train_skill/learn_feat/divide_xp + static xp_needed/cost_curve/cost/mp_growth), tribunal.gd (T26 tribunal director), .gitkeep
  platform/
    contentload.gd                 load_all(content_dir) + envelope/dup validation + lint_strings + check()
    contentaudit.gd                audit(regs) -> Array[String]; 15 check families
    paths.gd                       port of config.py: Paths/resolve_paths/load_config/save_config + CPython json.dumps(indent=2) (T11); static remove_tree(path) (T12 fix)
    saveio.gd                      port of saveio.py: slots/backups/erase, atomic writes, regex+symlink guards (T11)
  tools/
    sim_cli.gd                     port of simcli.py + --dump-events/--hash/--home; execute(args) testable (T12)
  tests/
    harness/base_test.gd           BaseTest (var t); shared write_text(path, text) (T12 fix)
    harness/run_tests.gd           headless runner (see §3 for invocation)
    harness/journey.gd             T12 port of tests/harness.py
    test_sanity.gd, test_py_compat.gd, test_py_json.gd (T18 added int/bool-key + fallback tests, 8 total), test_mt19937.gd, test_rng.gd,
    test_contentload.gd, test_content_pack.gd, test_foundations.gd,
    test_body.gd (T17, 15 tests), test_contracts_gd.gd (T10), test_saveio.gd (T11), test_journey_harness.gd (T12),
    traces/test_creation.gd (T13, 9 tests), traces/test_roster.gd (T14, 11 tests), traces/test_training.gd (T15, 7 tests),
    traces/test_credit.gd (T16, 10 tests), traces/test_infirmary.gd (T18, 7 tests), traces/test_outfitter.gd (T19, 12 tests),
    traces/test_trail.gd (T20, 10 tests), traces/test_combat.gd (T21, 10 tests), traces/test_feats.gd (T22, 10 tests), traces/test_sites.gd (T23, 17 tests), traces/test_scripts.gd (T24, 20 tests), traces/test_quests.gd (T25, 9 tests), traces/test_tribunal.gd (T26, 5 tests)
    fixtures/                      content_order.json, json_canon.json, rng_vectors.json, rng_seeded.json, python_save.json
golden/                            MOVED from tests/golden: 5 campaign scripts + hashes.json + parity/ (13_muster.txt, 14_roster.txt, 15_training.txt, 16_credit.txt, 18_infirmary.txt, 19_outfitter.txt, 20_trail.txt, 21_combat.txt, 22_feats.txt, 23_sites.txt, 24_scripts.txt, 25_quests.txt, 26_tribunal.txt; 13 scripts, no 17 script)
tools/
  gen_content_order.py             oracle fixture generator (run with Python 3.12 venv)
  gen_json_fixtures.py
  gen_rng_fixtures.py
  gen_rng_seeded_fixture.py
  gen_save_fixture.py              already there (T11)
  parity.py                        Python parity driver (T12)
  (build_*.py unchanged, from the Python project)
tests/
  test_parity_tool.py              T12, 14 tests
docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md
docs/superagent/plans/2026-12-31-godot-rewrite-engine-parity.md   (Plan 1 — AMENDED on this branch: 3 plan amendments)
```

Added by Task 10 (merged): `godot/sim/state.gd`, `godot/sim/commands.gd`,
`godot/sim/engine.gd`, `godot/sim/directors/.gitkeep`,
`godot/tests/test_contracts_gd.gd` (16 tests). Note `build_engine` still has
placeholder in-memory sinks + `TODO(T11)` markers for T11 to replace.

Added by Task 11 (merged `a51f376`): `godot/sim/persistence.gd`,
`godot/platform/paths.gd`, `godot/platform/saveio.gd`,
`godot/tests/test_saveio.gd`, `godot/tests/fixtures/python_save.json`,
`tools/gen_save_fixture.py`; `build_engine` now wires real SaveIO sinks.

Not yet existing (T27 will add): `godot/tests/test_campaigns_gd.gd`,
`godot/tests/test_economy_gd.gd`, `godot/tests/test_audits.gd`,
`tools/gen_verb_fixture.py`, `godot/tests/fixtures/verb_table.json` — all
specified in the plan.

### Measured state at handoff

- Godot suite (HEAD `563739d`, T26 merged): `25 files, 246 passed, 0 failures`, exit 0.
- Parity: `PARITY OK` for `13_muster.txt`, `14_roster.txt`, `15_training.txt`, `16_credit.txt`, `18_infirmary.txt`, `19_outfitter.txt`, `20_trail.txt`, `21_combat.txt`, `22_feats.txt`, `23_sites.txt`, `24_scripts.txt`, `25_quests.txt`, `26_tribunal.txt` (13 scripts, no 17 script).
- Python oracle: `cradle-content-check` OK (48 registries); `pytest -q` = **708 passed** (includes 14 new parity-tool tests; 694 prior baseline).

### Incident log (things a successor must know)

1. **Plan's MT19937 transcription was wrong** — omitted CPython's
   `init_genrand(19650218)` pre-fill; the oracle-truth fixture caught it; the
   port was fixed against `_randommodule.c` v3.12.14 and the plan amended
   (`050ba47`). `godot/sim/mt19937.gd` is authoritative, not the plan text.
   The fixture is truth: never regenerate fixtures to force a pass.
2. **T10's "stall" was an OpenCode Go 5-hour usage limit ("OpenCode Go 5
   hour usage limit reached"; provider quota, not a logic failure). The
   session had in fact COMMITTED its work (`b02a62d`) before dying without
   writing a report; the controller recovered it by cherry-pick onto the
   then-current feature HEAD (`a42c41e`), then review + fix round 1
   (`3394c71`) closed it. Lesson: when a session "completes" with zero
   artifacts, check for uncommitted/unreachable commits (`git fsck
   --unreachable`) and the branch head/date — the work may exist.
3. **Job-board "completed" is unreliable** — it sometimes showed completed for
   sessions that had produced nothing. **Authoritative completion evidence =
   branch commits exist + report file exists** (git log of the task branch).
4. **Harness blind spots** (mitigated by §5 conventions): a runtime error
   inside a test method does NOT fail the run; a compile-failed preload gives a
   vacuous green with SCRIPT ERROR lines; zero discovered test files exits 0
   green; `passed` counts executed methods including failed ones.
5. **Task 9 review found a report-accuracy error** (claimed 33 oracle-compared
   cases; actually 32). Fixed; the 33rd case was then oracle-recorded. Lesson:
   reports are claims — reviewers verify.

---

## 2. Current repo layout for continuing work

The work is developed in a **worktree** (`.worktrees/godot-parity`, branch
`godot-parity`) so `main` stays clean. Per-task worktrees
`.worktrees/godot-parity/t<N>` on flat branches `godot-parity-t<N>` are
created from the feature HEAD for each task, then merged back:

```bash
# create task worktree from current feature HEAD
git worktree add .worktrees/godot-parity/t<N> -b godot-parity-t<N> <feature-head>
# ... implement, test, commit on the task branch ...
# merge back after review:
git -C .worktrees/godot-parity merge --no-ff godot-parity-t<N> -m "Merge Task <N>: <title>"
git worktree remove .worktrees/godot-parity/t<N>
git merge-base --is-ancestor godot-parity-t<N> godot-parity && git branch -D godot-parity-t<N>
git worktree prune
```

At handoff, these local-only extra worktrees/branches existed (from the
stalled T10): worktree `.worktrees/godot-parity/t10` on branch
`godot-parity-t10` at `17007e5` (with a full `.venv`), and the task brief at
`.superagent/sdd/2026-12-31-godot-rewrite-engine-parity/task-10-brief.md`
(local-only, untracked). On a fresh checkout you don't have them — recreate
from the plan text (plan §"Task 10") with the same conventions.

The local SDD workspace (git-ignored `.superagent/sdd/2026-12-31-godot-rewrite-engine-parity/`)
holds the ledger (`progress.md`), task briefs (`task-N-brief.md`), implementer
reports (`task-N-report.md`), and review packages (`review-*.diff`). It exists
only on the original machine; this NEXT.md is the durable, tracked handoff.

---

## 3. Environment & commands

- **Godot**: `Godot_v4.8-stable_linux.x86_64` on PATH (exact name; there is
  **no** `godot` alias on this host — use the full name).
- **Tests** (from the worktree root that has `godot/`):
  ```bash
  Godot_v4.8-stable_linux.x86_64 --headless --path godot \
    -s res://tests/harness/run_tests.gd -- --filter <substring>
  # omit --filter for the full suite; expect "N files, M passed, K failures"
  ```
  Current full suite = `25 files, 246 passed, 0 failures` (see §1 measured state);
  `tools/parity.py` runs `golden/parity/13_muster.txt`, `14_roster.txt`,
  `15_training.txt`, `16_credit.txt`, `18_infirmary.txt`, `19_outfitter.txt`,
  `20_trail.txt`, `21_combat.txt`, `22_feats.txt`, `23_sites.txt`,
  `24_scripts.txt`, `25_quests.txt`, `26_tribunal.txt` (`PARITY OK`; 13
  scripts, no 17 script).
- **Python 3.12** (oracle) — **never use the system python3 (it is 3.14)**.
  Create a per-worktree venv with uv:
  ```bash
  uv venv .venv --python 3.12
  uv pip install --python .venv/bin/python -e '.[dev]'
  .venv/bin/cradle-content-check
  .venv/bin/python -m pytest -q            # 708 passed (694 baseline + 14 parity tool tests)
  .venv/bin/python -m cradle.simcli golden/golden_good.txt --seed 7 --hash
  ```
  Fixture generators (`tools/gen_*.py`) run with `.venv/bin/python`.
  Parity driver: `.venv/bin/python tools/parity.py` resolves Godot via `$GODOT`,
  PATH (`Godot_v4.8-stable_linux.x86_64`), or the repo-root binary.
- **CI** (`.github/workflows/verify.yml`): existing 3-OS Python `verify` job
  (untouched) + a Linux `godot-verify` job that downloads
  `https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip`
  and runs the headless suite; T12 extended it with Python 3.12 + the parity step.
- 4.8 asset URL verified HTTP 200 at T1.

---

## 4. Execution methodology (proven to work — keep using it)

Superagent **subagent-driven development** (SDD), one fresh subagent per
task, review after each:

1. **Task brief** = the task's full text from the plan. Prefer extracting with
   the skill script if present on the machine:
   `/home/daniel/.cache/opencode/npm/git-superagent-570ebcb71ec6/1798639348029/node_modules/superagent/skills/subagent-driven-development/scripts/task-brief PLAN_FILE N`
   Otherwise copy the task section verbatim from the plan into a workspace
   file. **Briefs contain only the task text — the dispatch prompt must add**
   the Global Constraints (§5), environment facts (§3), ownership line
   (`<!-- superagent-ownership: write=<paths>; read=** -->`), and any
   carry-notes (§6).
2. **Dispatch implementer** with the brief path, report path
   (`task-N-report.md`), "no subagents" rule, TDD requirement, and the report
   contract (Status DONE/DONE_WITH_CONCERNS/BLOCKED/NEEDS_CONTEXT; commits;
   test summary incl. file count; report path).
3. **Review** with `task-reviewer` over a review package diff of
   `BASE..HEAD` (BASE = feature HEAD before the task), giving it the brief,
   report, diff file, global constraints. Reviewer returns spec compliance
   verdict + quality verdict + issues by severity.
4. **Fix loop** (max 5 rounds): resume the implementer with findings → scoped
   re-review (`re-reviewer`). Minor findings are deferred to a ledger list
   (→ final review triage). Spec ❌ or Critical/Important findings must be
   fixed (or parked with a recorded ruling at the cap).
5. **Merge back** (recipe in §2), mark the task complete.
6. **Parallel waves**: when a wave's tasks have disjoint files and all their
   dependencies are merged, dispatch them concurrently in per-task worktrees
   from the feature HEAD; merge each after its review.
7. **Chase stalls**: if an implementer session "completes" with zero artifacts
   (no commits on its branch, no report file), send it a follow-up message
   ("chase") — this revived T6/T7/T9. T10 resisted a chase (see §1 incident 2).

SDD skill scripts dir (on this machine only):
`/home/daniel/.cache/opencode/npm/git-superagent-570ebcb71ec6/1798639348029/node_modules/superagent/skills/subagent-driven-development/scripts/`
(`sdd-workspace`, `task-brief`, `review-package`). Review packages are just
`git log --oneline BASE..HEAD` + `git diff --stat` + `git diff -U10` (or
`git diff`) redirected to a uniquely named file.

---

## 5. Binding conventions & rulings (must not be violated)

These came from task reviews/engine probes; breaking any of them wastes work
or breaks parity:

- **Script resolution**: Godot 4.8 headless `-s` runs on fresh trees cannot
  resolve `class_name` globals (no editor cache). Therefore: test files
  **`extends "res://tests/harness/base_test.gd"` by path**, and every
  cross-file class reference uses
  `const <Name> := preload("res://<path>.gd")`. `class_name` may exist but is
  never load-bearing. No `--import` step anywhere.
- **Sim purity**: nothing under `godot/sim/` may `extends` a Node type, call
  `get_tree()`/`get_node()`, reference `Engine.`, `Input.`, `Time.`,
  `SceneTree`, or preload `res://scenes`. A purity scan test exists (added in
  T10 per plan). Directories `godot/platform/` may do file I/O
  (`FileAccess`/`DirAccess`/`OS`).
- **Directors access state via `e.s`** (engine reference), never a captured
  Dictionary — rollback reassigns `s = pre` on failure.
- **Error model**: handlers return either an Array of events or a single
  error **record** Dictionary (`errors.gd` — `{ "__err__": "...", ... }`,
  detectable with `has("__err__")`); no exceptions. `Errors.domain/content/save/invariant`
  build records; `SaveError`/`InvariantBreach` messages live under `"msg"` (T9 convention).
- **Names/formats byte-exact from Python**: verb strings, event kinds, error
  reason strings, dist strings (`"d100"`, `"3d6"`, `"chance(50)"`, `"pick(17)"`),
  event/log/snapshot shapes, enum member strings — all parity-visible.
- **Fixtures are oracle truth**: never regenerate or edit a fixture to make a
  test pass; debug the GDScript instead. Generate fixtures only with the
  Python 3.12 venv (never system 3.14). All fixture comparisons coerce parsed
  numbers to `int` (Godot JSON parser types every number as float).
- **Golden anchor**: `golden/hashes.json` is fixed — never regenerate or edit.
  The four campaigns + `advanced_training` must reproduce these exact hashes
  (T27 gate).
- **Content pack**: `godot/content/` is the single canonical copy (shared with
  the Python oracle — `cradle-content-check` + `pytest` must stay green; the
  Python suite is the oracle, never break it in this plan). Never modify
  content files.
- **Python semantics**: use `PyCompat.py_div` / `py_floor_div` /
  `banker_round` / `cmp_tuples` / `parse_dice` / `bit_length` for Python
  arithmetic behavior; raw int `/` in `godot/sim/` is a defect (audit test).
- **Version headers**: new code/data files carry
  `# Version: 0.2.0 | 2026-12-31` (bump date per change; data JSON files carry
  no header unless the existing file does).
- **Branch naming**: per-task branches are flat — `godot-parity-t<N>` (slashed
  `godot-parity/tN` hits a git D/F conflict with branch `godot-parity`).
- **Worktree staging**: nested worktrees inside the feature worktree are
  ignored via `/home/daniel/projects/wrath/.git/info/exclude` line
  `/t[0-9]*/` — never `git add -A` from the feature worktree; use targeted
  staging (T2 implementer caught this).
- **Commit messages**: short imperative one-liners, like existing history.
- **Report conventions** (every implementer report):
  - filtered run must show a **nonzero file count** (zero-file run exits 0
    green — silent no-op);
  - must **attest zero `SCRIPT ERROR` lines** in test output (runtime errors
    inside test methods do NOT fail the run — and a compile-failed preload
    yields vacuous green plus SCRIPT ERROR lines);
  - expectations reason on `failures` + exit code only (`passed` counts
    executed methods, even failing ones).
  - every new unit needs TDD evidence: RED (command + failing output + why
    expected) and GREEN (command + passing output).
- **Determinism discipline**: a single `Rng` per engine; handlers call
  `e.rng.*` in the exact same order as Python; `dispatch` clones state first
  (`s.duplicate(true)`), checkpoints RNG, validates envelope, runs handler,
  restores clone + RNG on rejection, otherwise stamps events, updates
  `menu_id`/phase, appends bounded event log (512).
- **Content ordering matters**: Dictionary insertion order from the loader
  feeds shops/ending rewards; never re-sort registry lists.
- **Glossary of scope names**: T10 adds `godot/sim/state.gd`,
  `commands.gd`, `engine.gd`, `directors/.gitkeep`, `tests/test_contracts_gd.gd`;
  see plan for exact interfaces.

---

## 6. Carry-notes for the remaining tasks (T10 → T28)

Read the plan's task text for each; these are additions from earlier reviews:

- **T10 (engine core) — DONE** (merged `de5c5e0`): `state.gd`, `commands.gd`
  (67 verbs), `engine.gd` (`CradleEngine` dispatch + core handlers +
  `build_engine` with placeholder sinks), `test_contracts_gd.gd` (16 tests).
  Review fix round 1 added `_safe_eq`/`_truthy` type-safe guards and
  `duplicate(false)` on nested director args. Carry-forward items for T11:
  - `build_engine` still wires placeholder in-memory sinks — swap for real
    `SaveIO`/`Persistence`-backed Callables (TODO(T11) markers at
    engine.gd:147,163-165,176,426,433,487,499,510,577).
  - `session_continue`, `backup_member`, `restore_member` handlers are
    persistence stubs — complete them in T11 (reviewer minor notes: the
    success return shape is `[Events.menu("post", {}, []), Events.state({"continued": slot})]`
    and `backup_member`'s non-persistence half is `doc["roster"]` member
    lookup / `runtime_unknown_member` / `backup_sink` / `Events.save_written`).
  - `contentaudit.gd:66-134` freezes the 67-verb vocabulary as a const —
    reconcile/import from `commands.gd` (now possible).
  - Whole-branch note: `engine.gd:32` preloads `res://platform/contentload.gd`
    inside `godot/sim/` — decide whether the purity gate should forbid
    platform imports in sim (Python ADR-1 did).
- **T11 (persistence/saveio) — DONE** (merged `a51f376`): `persistence.gd`,
  `paths.gd`, `saveio.gd`, real SaveIO sinks in `build_engine`, completed
  handlers, 20 tests, `python_save.json` fixture + generator,
  `SimTypes.SCHEMA_VERSION := 1`; review fix round 1 guards missing
  `expedition.ranks`.
- **T12 (journey/sim_cli/parity driver/CI) — DONE** (merged `f243576`):
  `godot/tests/harness/journey.gd` port of `tests/harness.py`;
  `godot/tools/sim_cli.gd` with `--dump-events`/`--hash`/`--home` and
  testable `execute(args)`; `tools/parity.py` (resolves Godot via
  `$GODOT`/PATH/repo-root); `tests/test_parity_tool.py` (14 tests);
  `.github/workflows/verify.yml` `godot-verify` extended with Python 3.12 +
  parity step; temp/helper dedupe. Review fix round 1 added tests for
  parity/sim_cli and hoisted shared temp helpers.
- **T13–T26 (director wave)**: each task ships a `golden/parity/NN_*.txt`
  script gated by `python tools/parity.py`; each director with
  `const DIRECTOR_NAME := "<module>"` and handler names after the table's
  `module.function`. Notes:
  - **T13 (creation director + first parity script) — DONE** (merged `7f403a1`): creation.gd (roll_member/starter_six/begin_recruit/pick_strain/pick_profession/accept/reject; inline body.fresh for T17), outfitter.gd minimal open_stock slice (T19 expands), tests/traces/test_creation.gd (9 tests), golden/parity/13_muster.txt (PARITY OK), test_journey_harness boot-option-1 updated to session.new success + unknown-module call_director proof. Review Approved; 3 minors deferred.
    - Python `core.session_new` calls `creation.starter_six(self)` then
      `outfitter.open_stock(self)` (core.py:146-147); `open_stock` makes an RNG
      draw (`e.rng.pick`) and sets `s["stock"]`/`s["shop_page"]`
      (outfitter.py:30-56). T13 must ALSO create
      `godot/sim/directors/outfitter.gd` with ONLY the exact port of
      `open_stock` (`DIRECTOR_NAME` "outfitter") so `session.new` completes
      with parity; T19 expands that same file with the remaining handlers.
      T13 ownership extends to `outfitter.gd`.
    - `starter_six`: engine `call_director` invokes
      `director.call(handler, self, call_args)`, so implement engine-compatible
      `func starter_six(e, _args: Dictionary = {})` (instance method) returning
      non-error (null/[]) on success — not a one-arg static method.
    - `golden/parity/13_muster.txt` contents (brief's `chr.list`/`chr.add`
      belong to T14 roster): `session.new` + creation verbs
      (`chr.begin_recruit`, `chr.pick_strain STRANGE`,
      `chr.pick_profession prof=...`, `chr.accept name=...`,
      `chr.begin_recruit`, `chr.reject`) + `session.save 1` +
      `session.continue 1`; roster add/list go in T14's `14_roster.txt`.
    - Arg names: `chr.pick_profession` takes `prof` (not `profession`);
      `chr.pick_strain` takes `strain`; `chr.accept` takes `name`
      (default "Explorer").
    - `body.fresh` is owned by T17 (`godot/sim/body.gd`): T13 inlines
      `{area: {"sev":"ok","dmg_taken":0}}` over `e.rules["body_areas"]` in
      `creation.gd` with exact Python key order; T17 replaces it with
      `Body.fresh(e)`.
    - Member dict key order in `roll_member` is a save-format contract — match
      Python dict literal order exactly.
    - T12 test `test_journey_harness.gd` asserts boot option 1 (`session.new`)
      yields `runtime_module_not_ported`; T13 makes `session.new` succeed, so
      update that assertion (e.g. keep the parser/machinery intent with a
      still-unported module/director scan check, or adjust to the new
      behavior) — do not leave a failing test.
    - Port `creation.py` (153 LOC).
  - **T14 (roster director) — DONE** (merged `a93e872`): roster.gd (list_members/add_to_expedition/drop/rename/purge/designate_automaton/inspect; confirm is True bool gate; safe member compare; drop/purge shared _drop_member), tests/traces/test_roster.gd (11 tests incl. trace01_03 port + presentation service-column flow + malformed args), golden/parity/14_roster.txt (PARITY OK), test_contracts_gd.gd stale chr.list sentinel fixed by erasing roster director before dispatch. Review Approved; 5 minors deferred.
  - **T15 (training director) — DONE** (merged `7e16880`): training.gd (train/train_skill/learn_feat instance handlers; divide_xp engine-callable for arrive; static xp_needed/cost_curve/cost/mp_growth for tests/T18; PyCompat.py_div + int(floor) float parity; credit_money return discarded per Python quirk), tests/traces/test_training.gd (7 tests: cost anchors, trace09 rejected advancement + rollback, learn_feat menu, invalid feats, train_skill context, malformed args, mp_growth short-circuit + empty divide_xp), golden/parity/15_training.txt (PARITY OK). Review Approved; 5 minors deferred.
  - **T16 (credit director) — DONE** (merged `7273fb2`): credit.gd (withdraw/deposit; static apportion; static treasury_within_cap/credit_within_cap pure gates), tests/traces/test_credit.gd (10 tests incl. trace04_05 flow, apportion exemplar, funded T15 learn_feat payment/append/slots lock, pure gate helpers, mustered-party-subset deposit), golden/parity/16_credit.txt (PARITY OK). Fix round 1 removed GameState-injected tests per §12a; runtime-locked branches documented (T18 death, T20+ wealth). Review Approved after fix; 3 minors deferred.
  - **T17 (body module) — DONE** (merged `c33dd3c`): godot/sim/body.gd (class_name Body static fresh/apply_damage/heal/can_act/roll_area; can_act returns {} or Errors.domain("", reason); py_div fraction; heal tiers/cure_order; one-draw roll_area with last-area fallback), creation.gd now delegates to Body.fresh(e), tests/test_body.gd 15 pure-helper tests using real engine rules/rng/text + hand-built member dicts (T21/T18 lock dispatch-level behavior). Review Approved; 5 minors deferred.
  - **T18 (timekeep + infirmary + PyJson int keys) — DONE** (merged `73a3ab0`): godot/sim/timekeep.gd (static advance: clock/time_out per post vs non-post, age mustered party, py_div years, decline marks stages + decline_physical decay floor 1, final int/cha -1, decline_applied); directors/infirmary.gd (stay: resthouse truthiness/cost/afford, living party Training.mp_growth error propagation + mp_cur=mp_max + Body.heal tier 2, Timekeep.advance(rest_days), STATE rested); py_json.gd int/bool-key CPython parity fix (numeric int-key sort → quoted decimal strings; bool keys "false"/"true"; mixed/float push_error deterministic fallback) + tests; test_py_json 8 total + test_infirmary.gd 7 tests; golden/parity/18_infirmary.txt (PARITY OK). Review Approved after fix round 1 (committed fallback tests); minors deferred.
  - **T19 (outfitter director) — DONE** (merged `9f3a6fb`): full outfitter.gd port (open_stock kept + list_page/buy/sell/use_item/distribute/trade/give; static usable/kit_item; stable distribute ordering; trade sell/dst-7 redirect; runtime-locked site04 phial/non-empty distribute/give documented), minimal directors/quests.gd update_score slice called from give (T25 expands), tests/traces/test_outfitter.gd 12 tests (trace04_05 flow, paging, buy/kit/equip/trade/folio/tonic, usable elder ceil/twostr_plus_dex, empty distribute, quests smoke; no e.s writes), golden/parity/19_outfitter.txt 39 lines (PARITY OK). Review Approved; 6 minors deferred.
  - **T20 (trail + encounters directors) — DONE** (merged `59c1502`): trail.gd (step/camp_rest/perform/use_tonic/inspect exact port; direction/bounds/terrain/escarpment border, Timekeep travel_days, river/lava hazards via Body, resthouse/site/post/return features, band via py_floor_div, encounter/camp roll order, tonic forwarding, feats/tribunal delegation contracts), encounters.gd (begin_set/begin_random/begin_ambush/morale_check internals; fight/accept_surrender/parley/beg_mercy/flee with combat call_director contracts start/aftermath{kind}/foes_free_attacks and draw-before-delegate RNG order), tests/traces/test_trail.gd 10 tests no e.s writes, golden/parity/20_trail.txt (PARITY OK). Review Approved; 3 minors deferred.
  - **T21 (combat director) — DONE** (merged `b462d18`): godot/sim/directors/combat.gd (start/assign/redo/player_attack/foe_attack/run_round/foes_free_attacks/treasure/aftermath + static field/pos_mod/dice_string/asleep; exact RNG/key-order parity; PyCompat py_div/py_floor_div/banker_round; dice_string parse_dice sentinel→1; treasure via e.regs["world/encounters_tables.json"]["treasure"]; aftermath victory xp/treasure/site dead_sets/scripts on_win contract), engine.gd adds `var regs` set in build_engine, tests/traces/test_combat.gd 10 tests (tactic fallbacks/ranks/pos_mod/dice_string/asleep/start/assign/redo/run_round cast-free oracle/treasure/aftermath/defeat rollback/contract locks), golden/parity/21_combat.txt 138 lines (PARITY OK), test_trail.gd stale T21-lock assertions updated to live combat (commit 8e78d18). Review Approved; 8 minors deferred.
  - **T22 (feats director) — DONE** (merged `c37f6ee`): feats.gd (DIRECTOR_NAME "feats"; handlers options/can_perform/perform/perform_combat/counter_passive/put_field satisfying T21 contracts; exact feats.py routing for 1-4 sutures, 44 revive, 54 recall/arrive, 58 boon, 5-12/33-40 damage families, 13-21/28-32/41-42/45-50 fields, 26/43 combat aftermath, 48 automaton, 49 counter talisman, 51 awaken, 52 assessment, 55/56 pugilist, 57 site09 climax/DLG-084; py_floor_div floors; MP/spent_mp timing; exact key orders), tests/traces/test_feats.gd 10 tests (oracle-confirmed via Python; starts/options/rejections/combat integration; high-level feats runtime-locked documented), golden/parity/22_feats.txt 35 lines (PARITY OK), pre-review updated stale T20/T21 feats-lock assertions in test_combat.gd/test_trail.gd (commit cc10154; T24/T26 locks intact). Review Approved; 6 minors deferred.
  - **T23 (sites director) — DONE** (merged `244a2a4`): sites.gd (DIRECTOR_NAME "sites"; enter/move/look/listen_continue/pick_lock/spot_trap/disarm/leave_trap/exit + internals; exact sites.py port incl state key order, Persistence.site_restore/site_snapshot, gates site06 sun_key/DLG-060, site07 gate_open/DLG-062, site04 crag-mesa/DLG-041, doors unpickable/locked/enclave/listen menu/pick_lock, look Chebyshev/LOS banker_round/py_div/open_doors, traps range-first d100/rear slice/Body damage/tribunal lock, site_rate encounter begin_set, exit day charge/save_state truthiness/plane_return), minimal scripts.gd run_square slice + lock stubs preserving pre-T24 cross-director contracts, tests/traces/test_sites.gd 17 tests, golden/parity/23_sites.txt 71 lines (PARITY OK). Review Approved; 5 minors deferred.
  - **T24 (scripts director) — DONE** (merged `bd90d61`): full scripts.gd port (gates with fixed dead_set, run_square incl site03 cold_and_silent, prompt/choose/execute/remove_item/special_prompt 19 scenes/broth/reveal_hermit/climax; DSL actions msg/set_flag/menu/combat/give_item/take_item/mp_zero/damage/transport/award_con/award_xp/infamy/ending locked T25/journal_hint/unknown bad_args; update_score after loop; cross-director contracts), quests.gd extended with add_infamy/infamy_tier, test_scripts.gd 20 tests, 24_scripts.txt 55 lines (PARITY OK), stale T23/T21 script-lock tests updated (incl fixed inverted T23 dead_set gate). Fix round 1: option_key conversion gated to menu.choose with site.choose regression test; damage area type-gated string key in m.body else bad_args with malformed-area test; dedicated wood/vendor/filmon tests with RED/GREEN evidence. Review Approved after fix; minors deferred.
  - **T25 (quests director) — DONE** (merged `79df770`): quests.gd full port (filmon_consult stage/milestone/DLG-001/002/DLG-010+; debrief update_score/ratings emit fmt score; end_game kind gate/idempotence/ending flag/credit_money forfeit/living party xp/give choices draws/elder-work & Obsidian Regalia/urn labels+curio key order/update_score/DLG-086/087+ENDING), tests/traces/test_quests.gd 9 tests (oracle cross-checked), golden/parity/25_quests.txt 553 lines (PARITY OK), stale T24 T25-lock tests updated minimally (T26 lock retained). Review Approved; 3 minors deferred.
  - **T26 (tribunal director) — DONE** (merged `563739d`): tribunal.gd (DIRECTOR_NAME "tribunal"; judge: treasury=0; Support.party(e) all mustered; p=clamp(r.base+(luck-luck_center)*luck_factor+quest_score*score_factor,min,max); Body.fresh; frozen short-circuit consumes no d100; returned vital okay/hp_cur=max(1,int(hp_max*hp_fraction))/con-1; hollowed hp_max formula hp_table[-1]/level_cap/frozen/hp_cur/body fresh; post lookup/world map+pos/phase post/combat null/script_ctx null/autosave propagate; results+auto), pure static return_probability; tests/traces/test_tribunal.gd 5 dispatch tests (golden replay wipe + hashes.json mini-golden, seed7 six-member branches, frozen second-wipe skip-draw, clamps/score pure helper, seeds 15/30 equality/strict-above boundaries), golden/parity/26_tribunal.txt 13 lines (PARITY OK), stale T20/21/23/24/25 T26-lock assertions updated oracle-verified minimal. Review Approved; 4 minors deferred.
  - **T27 (Integration — golden gate, audits, performance) — PRE-FLIGHT RULINGS:**
    - **Golden gate hashes:** `golden/hashes.json` contains ONLY keys `_version, good, evil, tribunal, site_reset` (no advanced_training entry; never edit it). `godot/tests/test_campaigns_gd.gd` replays good/evil/tribunal/site_reset each ×3 (fresh isolated home per run, seed 7; parse via `SimCli.parse_script`, dispatch through engine/Journey), asserting each run's `e.rng.replay_hash()` and canonical event-stream hash (SAVE_WRITTEN data blanked to `{}` like Python `simcli.run_script`; `PyJson.event_stream_hash` over stream) equal `hashes.json` entries and all 3 runs identical; port summary invariants from `tests/test_campaigns.py` (treasury 0..65000, found_items <=90; good/evil ending flag, quest_score 100, phase site, map_id site09, exact flags list, any member xp>=50000; tribunal phase post, roster[0].frozen, level 20; site_reset shrine_boon, rites count 58, site01.resonator).
    - **advanced_training.txt (no hashes.json entry):** replay ONCE seed 7 in isolated home; assert no ERROR events, completion, and end-state invariants; Python oracle measured values from `python -m cradle.simcli golden/advanced_training.txt --seed 7` / replay: rng replay hash `62fc29c2f4bceeee56360773ff89b4798a619a4347fc3eecfad374effb7da415`, event-stream hash `0a4f4093e29bf88a3dc1c09e09fed078bcd6a699236ed71582f34f13df162fad`, moves 2538, phase post, menu_id post (Python replay ~42s). Rule: assert Godot event-stream hash and rng replay hash equal these Python-oracle constants (document the measurement command in test comment), or at minimum record measured equality in report and assert determinism; do NOT edit hashes.json. Performance: measure advanced_training replay wall time (Godot sim_cli/replayer) — spec budget ≤ 5 minutes (300s); record exact measured number in report; if exceeded, STOP and report as ruling/blocker.
    - **test_economy_gd.gd:** port `tests/properties/test_economy.py` fully: deposit exemplar `Credit.apportion(6000, [1]*6, fee) == [999]*6` and rounding property over `range(6,2000,37)` shares [1,2,3,1,2,3] fee 1; `Training.cost_curve` anchors (8,11,24→3520; 15,3,45→17550); rejected-command atomicity battery via Journey.muster (`credit.withdraw {"member":1,"amount":65001}`, `credit.deposit {"amount":-1}`, `shop.buy {"member":1,"item_no":99999}`, `adv.learn_feat {"member":1,"feat_id":53}`, `chr.purge {"member":1,"confirm":false}`, `session.save {"slot":"../evil"}`) each one ERROR + full state/RNG unchanged + `State.check_invariants() == {}`; malformed envelopes None/[]/{}/bogus ERROR + rollback. No GameState injection; seed 7 isolated homes.
    - **test_audits.gd:** (a) event-payload audit: replay four golden streams once each and recursively walk every event: allowed types String/int/bool/Array/Dictionary (and null only if actually present in oracle stream — inspect first; no floats; string keys/values valid BMP/UTF-8 no astral). RULING on ASCII: plan says ASCII but oracle truth has content-defined typographic chars in golden good/evil events (U+2212 minus in console labels, U+2026 ellipsis, U+2014 em dash in content text/labels); audit must allow those content-sourced non-ASCII BMP chars (whitelist observed content codepoints and/or assert they exist in shipped content text) while banning other non-ASCII/astral/float; record deviation from plan ASCII wording in report. (b) sim-purity scan: keep/re-run existing T10 scan across godot/sim/** (Node/scene/autoload/Input/Engine/Time/raw int `/` audit); ensure test_audits covers or keeps existing test_contracts_gd scan green. (c) verb-table equality: create `tools/gen_verb_fixture.py` (run with venv Python 3.12) reading Python `cradle.engine.commands.VERBS` and writing `godot/tests/fixtures/verb_table.json` (keys + phase sets, canonical sorted; oracle truth, never hand-edit); test_audits asserts Godot `Commands.VERBS` keys == fixture keys and phase sets identical (order-insensitive). Commit generator + fixture.
    - CI confirm: `.github/workflows/verify.yml` godot-verify already runs full headless suite (will include new tests) + parity step; verify/no structural change expected.
    - **Debugging authority:** if golden/parity/audit runs reveal divergences, T27 is authorized to fix the responsible `godot/sim/**` (or tooling/tests) bugs to reach golden hashes: systematic-debugging — bisect by replaying prefixes through both engines via parity/tools, diff the director against Python line-by-line, find root cause; never edit `golden/hashes.json`, content files, or Python `src/`/`tests/`; never paper over a genuine un-portable mismatch — STOP and report as spec ruling. Record every divergence + fix + evidence in report. Minimal stale test updates allowed if required; final full suite green (`28 files?` count TBD), parity 13 scripts OK, pytest 708, content-check OK.
    - T27 owns: `godot/tests/test_campaigns_gd.gd`, `godot/tests/test_economy_gd.gd`, `godot/tests/test_audits.gd`, `tools/gen_verb_fixture.py`, `godot/tests/fixtures/verb_table.json`, report; plus any parity-bug fixes in `godot/sim/**` or tests required (document in report).
  - **T20 trail** (179) +
    **encounters** (133), **T21 combat** (389; hardest: tactics/fallbacks,
    banker_round pos_mod, body-area ballistics, statuses, morale handoff,
    spoils; **bridge `parse_dice`'s `["ERR", spec]` sentinel vs Python's
    `else 1` fallback at combat.py:120**, and pin `parse_dice`
    error/anchoring tests here (T5 minor)), **T22 feats** (291; effect router
    — Strategy pattern; BR-37 passive/active counters; MP economy), **T23
    sites** (275; progressive maps, LOS), **T24 scripts** (489; site DSL
    interpreter + ~20 special-prompt scenes), **T25 quests** (94; Filmon
    spine, infamy tiers, gates, endings), **T26 tribunal** (46; OQ-11).
  - Wave parallelism: T16‖T17 (wave 12), T18‖T19 (wave 13) — file-disjoint.
  - Every task: read the Python source fully, port line-by-line, exact RNG
    draw order, exact strings/messages via text registries.
- **T27 (golden gate)**: replay `golden/golden_good.txt`, `golden_evil.txt`,
  `golden_tribunal.txt`, `golden_site_reset.txt` ×3 + `golden/advanced_training.txt`
  once, asserting `rng.replay_hash()` AND the event-stream hash equal
  `golden/hashes.json` values (read the file for keys); port
  `tests/properties/test_economy.py`; audits: event-payload types
  (ASCII str/int/bool/list/dict only), verb-table equality vs Python, purity
  scan; **performance budget**: advanced_training replay ≤ 5 min headless on
  CI runner (measure and record; escalate if exceeded). A hash mismatch:
  bisect with parity driver, diff the director against Python.
- **T28 (closeout)**: update `docs/verification_audit.md` with measured
  evidence, check off spec §9 phase gates, write `PLAN2_README.md` describing
  the as-built engine surface for Plan 2's author.
- **Deferred minors list** (for the final whole-branch review triage):
  - T1: CI `godot-verify` lacks `timeout-minutes:`; runtime errors in tests
    count as passed (structural).
  - T3: unknown-group error selection order (multi-bad-file pack, theoretical);
    `check()` ANCHOR_CHECKS hardcode is a Plan-2 concern; `check()` stdout
    lines non-silent by design.
  - T5: `bit_length(INT64_MIN)` wraps; `banker_round` wraps |x|≥2^63;
    parse_dice error-path tests (pin in T21).
  - T6: multi-word-key seeding (seed ≥ 2^32) fixture-uncovered (JSON int64);
    asserts doc-only in release.
  - T7: release-build bad-arg residues diverge (assert-inert);
    `test_bad_draw_does_not_advance` vacuous on debug builds; both coercion
    paths covered.
  - T8: stale `del_not_escaped` name/comment in `tools/gen_json_fixtures.py`
    contradicts pinned 0x7f→`\u007f`; float/astral push_error paths
    probe-verified only.
  - T9: `types.gd:20-24` comment overclaim; `events.gd:66` stamp non-dict
    degradation; `schema_version` Literal unowned (resolved in T11 via
    `SimTypes.SCHEMA_VERSION := 1`).
  - T11: `_in_list` set-membership unhashable values give different message
    than Python TypeError→`Invalid save snapshot`; `_check_invariants`
    requires `items` Array where Python accepts a string until later
    `validate_member`; `backup_member` `_safe_eq` bool vs int id divergence;
    erase wiring `util.new_game_erase` confirm=true path untested (blocked on
    `session.new`; add regression test when T13 lands); `_expand_user` checks
    only HOME (no USERPROFILE); temp name `.tmp` vs Python `.json.tmp` for
    suffixless config paths; TDD RED was preload-failure level for new modules
    (engine-wiring changes had no assertion-level RED); `test_saveio.gd:544`
    sets `phase` directly (pre-session.new pattern); `Persistence.snapshot`
    reads `expedition["ranks"]` unguarded (safe for live state; note from T11
    re-review).
  - T12: `test_journey_harness.gd` boot-option-1 test pins
    `runtime_module_not_ported` (T13 must update); default `sim_cli` summary
    mode uses `Paths.json_dumps_indent2` (ensure_ascii=False) vs Python
    `json.dumps(indent=2)` (ensure_ascii=True) — diverges on non-ASCII state,
    parity gate unaffected; `sim_cli` parses whole script before dispatch vs
    Python generator (invalid-script ordering only); `Journey._init(home = null)`
    allows empty home falling back to real `user://`; `tools/parity.py`
    requires `$GODOT` to be an executable file path (bare command on PATH
    rejected); RED evidence load-failure-level for some modules; header comment
    nit in `test_journey_harness.gd`; `PyJson.sha256_hex("")` /
    `Rng.replay_hash()` empty-log triggers Godot 4.8 `HashingContext`
    zero-length error/backtrace (worked around in `sim_cli`; foundation files
    untouched).
  - T13: _py_truthy/_is_error duplicated across creation.gd, outfitter.gd, engine.gd (consider PyCompat cleanup); creation.gd pick_strain/accept lack non-dict recruit/candidate type guard for hand-edited save script_ctx (Python bad_args ERROR vs GDScript runtime error; unreachable via commands); test_journey_harness assertion update has no separately recorded RED run; T11 minor util.new_game_erase confirm=true path now reachable since session.new works (still untested; add with roster/training tests or T28).
  - T14: bool-as-member rejects with Unknown member. in Godot where Python True==1 matches id 1 (documented _safe_eq convention; tests encode it without annotation); stale comment test_contracts_gd.gd:268-272 says directors dir empty; not_resident gate untested until travel/arrive lands; helper duplication across directors/core (_safe_eq/_py_truthy/_py_str/_is_error/_bad_args — consider shared cleanup); misleading _remove_first comment roster.gd:114-115.
  - T15: `test_training.gd` bool member asserts Unknown member (documented quirk vs Python True==1); training.gd train_skill rejects non-int repeats/left on hand-edited saves (corrupt-data only); helper duplication across directors; GDScript RED compile-level (parity gave behavioral RED); mp_growth returns {} not None (T18 must check error/empty).
  - T16: bool-member divergence assertions should note _safe_eq convention; apportion param typing narrower than Python (int casts; safe for content); helper duplication across directors/tests.
  - T17: test_creation_uses_body_fresh has brittle source-text contains checks (behavior assertion is real); _home leaks 15 user:// dirs per run; _expected_area partly self-referential (literal boundary table pins shipped weights); roll_area typed Variant (could be String); heal int-coerces amount (Python float if future caller passes one).
  - T18: _is_error/_py_truthy now duplicated in 7 files (consider PyCompat/Support cleanup); timekeep out-of-range decline_physical guard returns bad_args where Python raises IndexError (unreachable defensive branch untested); test_infirmary shared days counter cosmetic.
  - T19: _py_int_arg accepts ASCII-only int() subset (rejects underscore separators/Unicode digits); usable returns false on missing item ident vs Python KeyError (content invariant); _py_truthy duplicated (outfitter/quests); give unused `unique` dead store; non-empty distribute ordering/usability/item branch untested until T21/T24 (could be covered via give + call_director without e.s writes); kit_item direct static test missing; RED compile-stage evidence elided.
  - T20: trail step missing/invalid dir returns runtime_invalid_direction vs CPython missing-arg bad_args (test locks divergent text; report overstated "all malformed args match"); parity 20_trail.txt omits post arrival/save-continue from brief Steps despite unit test coverage; malformed-content integral-float encounter denominator / bool band_min coerced vs Python TypeError (valid content unreachable).
  - T21: empty-feats random.choice error text Godot-authored; duplicate-tactic bad_args text oracle-unverified; bool member id _member diverges (malformed args); perform_combat member overwrite unreachable; casts_left type check after draw (malformed content); combat.gd/test_combat.gd large (could share _append_result helpers); 0d6 release-gated test skipped in debug; RED compile-level only.
  - T22: test_feats _snapshot calls PyJson.dumps directly (needs _string_keys helper if future _expect_error after rank/assignment); hard-coded 43+10 draw count (capture baseline); feats _missing_args Oxford comma for 3+ missing args (unreachable); direct read-only Feats.new().can_perform call wording vs dispatch-only; repeated _fx guard blocks (~60 lines helper possible); commit message wording.
  - T23: test_sites header says two internal exceptions but lists three + _assert_gave fixture helper; stale comment test_sites.gd:373; helper duplication sites/scripts; _max_skill_member misleading bad_args message on malformed roster; RED representative lines only.
  - T24: dead_set blocked direction untested (absent only); combat action on_win+tail non-empty untested; award_xp/damage dead-member filtering, remove_item/special_prompt public wrappers/malformed branches untested; stale comments test_sites/test_combat/feats; helper duplication scripts/quests; redundant branch scripts.gd:328-331; remove_item public id alias / special_prompt/broth accept raw non-dict args looser than Python; large files.
  - T25: stale scripts.gd header says quests filmon/end_game T25-locked; test_quests comment claims 19/20 boundary not actually tested (parity hits 19; legend case catches <=); malformed-content id fallback `row.get("id", ident)` and truncated milestone TypeError detail text.
  - T26: tribunal header claims malformed-state bad_args while level_cap/hp_max/Body.fresh body_areas unguarded (validated content unreachable, sibling consistency); test_tribunal _settle duplicates Journey.settle; test_sites header has contradictory T24/T26 lock wording (partly pre-existing); test_combat stale update dropped explicit pre-fatal living_actors == [1,5] assertion.
  - T4: `.get(..., [])` vacuous-pass on missing iterable fields
    (out-of-envelope); duplicate header violations in collect-all; 11/15
    families lack seeded corruptions; **VERBS const must reconcile with
    commands.gd after T10**.
- **Answers already given (do not re-derive)**:
  - `godot/sim/mt19937.gd` as committed is authoritative over the plan text.
  - Content loader uses `JSON.parse()` instance method (not `parse_string`) so
    a malformed file doesn't print an engine ERROR line; `ContentLoad.check()`
    returns bool + prints Python's summary line.
  - `ContentLoad.load_all` returns keys `"<group>/<filename>"` with full parsed
    doc values; ordering = group order (registries, world, scripts, text,
    presentation) then path-sorted, with `world/scripts/**` mapped to scripts
    group (see `contentload.gd` `_group_of`).
  - Fixture generators must be given Python 3.12 (`uv` venv .venv).

---

## 7. Scope boundaries

- **Do NOT** write Plan 2 / Plan 3 work yet (presentation, autoloads, scenes,
  exports, Python removal). Plan 1 ends at T28.
- Do not push or merge to `main` without authorization; PR handling is the
  operator's call.
- If a parity mismatch cannot be resolved by faithful porting (i.e., Python
  depends on something genuinely un-portable), STOP and record it as a ruling
  for the operator — do not paper over it.
- The Python suite (708 tests) is the oracle and must stay green through all
  Plan-1 work. Content files never modified. `golden/hashes.json` never
  edited.

---

## 8. After Plan 1 (for planning Plan 2 later)

Spec §9: phases 4–5 (presentation & platform) then 6 (Python removal).
Plan 2's author must build on:
- the sim surface (autoload `Content` + `Game` wrapping `CradleEngine` state,
  signals, etc. — spec §4.3–4.4/§6);
- isometric TileMapLayer presentation, entity views, sprite registry extension
  of `symbols.json` (ADR-1/ADR-P4/P5), UI panels + `MenuController`
  (descriptors from `menus.json` produce identical command dicts), pacing,
  demo replay, `--smoke`/`--screenshot` CLI via `OS.get_cmdline_args`;
- plan 2 must also pick the CC0 asset pack (Kenney candidate) and document it
  in `godot/assets/ASSETS.md`;
- `contentaudit.gd`'s `check()` ANCHOR_CHECKS hardcode (T3 minor) is Plan 2's
  concern;
- Linux-first packaging (export presets committed; Linux gated in CI).

---

## 9. Quick checklist for the next agent

1. `git checkout godot-parity` (or fetch PR branch), confirm `git log -1`
   equals the PR's latest.
2. Run the Godot suite: expect `25 files, 246 passed, 0 failures`.
3. (Optional) run the Python oracle: `.venv/bin/cradle-content-check` +
   `.venv/bin/python -m pytest -q` → 708 passed; parity:
   `.venv/bin/python tools/parity.py` → `PARITY OK` for `13_muster`, `14_roster`, `15_training`, `16_credit`, `18_infirmary`, `19_outfitter`, `20_trail`, `21_combat`, `22_feats`, `23_sites`, `24_scripts`, `25_quests`, `26_tribunal` (expect PARITY OK 13..26 except 17).
4. Dispatch **Task 27** (§6-T27 rulings; brief from plan §"Task 27", §5
   constraints, §3 environment).
5. Proceed T28 closeout + final whole-branch review per §1 wave table,
   following §4 methodology and §5 conventions.
6. When T27+T28 close: record evidence, then write Plan 2 with
   `writing-plans` and continue.

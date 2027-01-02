<!-- Version: 0.3.0 | 2027-01-01 -->
# NEXT — Godot 4.8 rewrite complete (Plan 3 handoff)

This file is the handoff for the next agent session. Plans 1–3 and spec phases
0–6 are complete; the repository is the Godot 4.8 game plus docs.

**Read these documents first (they are the authority):**
- Spec: `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`
- Plan 3 (current, complete): `docs/superagent/plans/2027-01-01-godot-rewrite-python-removal.md` (4 tasks, spec phase 6)
- Plan 2 (historical): `docs/superagent/plans/2027-01-01-godot-rewrite-presentation-platform.md` (18 tasks, spec phases 4–5)
- Plan 1 (historical): `docs/superagent/plans/2026-12-31-godot-rewrite-engine-parity.md` (28 tasks, spec phases 0–3)

The project is the deterministic isometric CRPG *The Cradle Plateau: The
Wrath of Doctor Voss* in Godot 4.8, with golden-hash parity preserved. The
original Python 3.12 + tcod oracle was removed in Plan 3; its frozen fixtures
and golden hashes remain as truth.

---

## 0. TL;DR — resume in 60 seconds

- **Plan 3 complete — Tasks 1–4 of 4 (spec phase 6: Python removal); all phases 0–6 closed.** Repo contains only the Godot game, `godot/content/`, `golden/` scripts + `hashes.json`, frozen fixtures, CI and docs. `src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`, `golden/parity/` are removed; `.github/workflows/verify.yml` has only `godot-verify`.
- **Version 0.3.0.** `godot/project.godot` and `godot/sim/engine.gd::PACKAGE_VERSION` stamp `0.3.0`; frozen Python save fixture remains `0.2.0` historical truth and still loads.
- **Measured at Plan 3 closeout:** full suite `55 files, 383 passed, 0 failures` (zero `SCRIPT ERROR`/leaks); golden hashes unchanged (`git diff --exit-code 476b173..HEAD -- golden/...`); headless smoke exit 0; xvfb screenshot non-empty; Linux export + packaged smoke exit 0. Evidence: `docs/verification_audit.md` "Godot Python removal (Plan 3)".
- **Git history:** Plan 1 merged PR #5 (`512be3d`); Plan 2 merged PR #6 (`476b173`, includes `f9cd9b3` export-scan fix); Plan 3 is the current branch (operator PR/merge action).
- **No further plan is required by the spec.** Non-blocking follow-ups remain in §6 (Plan 1) and §10 (Plan 2) deferred-minors ledgers: HUD panel overlap at 1280×720, special-panel overlay behavior, FieldNotes display parity, per-apply/per-bind churn, Main hardening, content/defs/saves minors, world/view formation offsets, menu/sprite hardening, window-scale keyboard access, test minor gaps, optional audio/trail-screenshot polish.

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
| 21 | **T27** Integration — golden gate, audits, performance | ✅ | `cc43f6b`, `f0096d6` (merge `bb481f7`) | golden gate green (4 campaigns ×3 hashes.json; advanced_training oracle hashes; perf 134.17s<300s); fixed engine.dispatch Variant; audit content-BMP whitelist; fix round 1 moved purity scan; review Approved |
| 22 | **T28** Plan-1 closeout — verification evidence and docs | ✅ | `e0059f7`, `751fc9a` (merge `60cd8b4`) | docs-only closeout: verification audit, spec §9 phases 0–3 ✅, PLAN2_README; fix round 1 corrected ContentLoad order/counts; review Approved after fix |

All 28 Plan 1 tasks are ✅. After Plan 1: **Plan 2** (spec §9 phases 4–5:
presentation & platform — isometric world, UI, exports) and **Plan 3**
(phase 6: Python removal) are not written yet. Write Plan 2 with the
`writing-plans` skill once PR #5 is reviewed/merged; it must build on the
as-built engine surface (see §8). (historical — Plan 2 is complete; see §10)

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
    engine.gd                      CradleEngine: dispatch(cmd: Variant) (T10; Variant parity fix T27), core handlers, build_engine with real SaveIO sinks (T10/T11); carries Python-compatible `regs` (set in build_engine, T21)
    persistence.gd                 port of persistence.py: snapshot/validate/restore, site helpers (T11)
    body.gd                        T17 Body static library (fresh/apply_damage/heal/can_act/roll_area)
    timekeep.gd                    T18 Timekeep static advance (clock/time_out, aging, decline stages)
    directors/                     14 directors: combat.gd (T21 combat director), creation.gd (T13 port of creation.py + starter_six; T17 uses Body.fresh), credit.gd (T16 port of credit.py: withdraw/deposit + static apportion/treasury_within_cap/credit_within_cap), encounters.gd (T20 encounters director), feats.gd (T22 feats director), infirmary.gd (T18 stay: resthouse heal/rest + Timekeep.advance), outfitter.gd (T19 full port of outfit.py: open_stock + list_page/buy/sell/use_item/distribute/trade/give), quests.gd (T25 full port of quests.py: update_score/add_infamy/infamy_tier/filmon_consult/debrief/end_game), roster.gd (T14 port of roster.py: list/add/drop/rename/purge/designate_automaton/inspect), scripts.gd (T24 full port of scripts.py, replacing T23 minimal run_square slice), sites.gd (T23 sites director), trail.gd (T20 trail director), training.gd (T15: train/train_skill/learn_feat/divide_xp + static xp_needed/cost_curve/cost/mp_growth), tribunal.gd (T26 tribunal director), .gitkeep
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
    test_body.gd (T17, 15 tests), test_contracts_gd.gd (T10, 15 tests; purity scan moved to test_audits in T27), test_saveio.gd (T11), test_journey_harness.gd (T12),
    test_campaigns_gd.gd, test_economy_gd.gd, test_audits.gd (T27),
    traces/test_creation.gd (T13, 9 tests), traces/test_roster.gd (T14, 11 tests), traces/test_training.gd (T15, 7 tests),
    traces/test_credit.gd (T16, 10 tests), traces/test_infirmary.gd (T18, 7 tests), traces/test_outfitter.gd (T19, 12 tests),
    traces/test_trail.gd (T20, 10 tests), traces/test_combat.gd (T21, 10 tests), traces/test_feats.gd (T22, 10 tests), traces/test_sites.gd (T23, 17 tests), traces/test_scripts.gd (T24, 20 tests), traces/test_quests.gd (T25, 9 tests), traces/test_tribunal.gd (T26, 5 tests)
    fixtures/                      content_order.json, json_canon.json, rng_vectors.json, rng_seeded.json, python_save.json, verb_table.json (T27)
golden/                            MOVED from tests/golden: 5 campaign scripts + hashes.json + parity/ (13_muster.txt, 14_roster.txt, 15_training.txt, 16_credit.txt, 18_infirmary.txt, 19_outfitter.txt, 20_trail.txt, 21_combat.txt, 22_feats.txt, 23_sites.txt, 24_scripts.txt, 25_quests.txt, 26_tribunal.txt; 13 scripts, no 17 script)
tools/
  gen_content_order.py             oracle fixture generator (run with Python 3.12 venv)
  gen_json_fixtures.py
  gen_rng_fixtures.py
  gen_rng_seeded_fixture.py
  gen_save_fixture.py              T11 Python save fixture generator
  gen_verb_fixture.py              T27 verb-table oracle fixture generator
  parity.py                        Python parity driver (T12)
  (build_*.py unchanged, from the Python project)
tests/
  test_parity_tool.py              T12, 14 tests
docs/
  verification_audit.md            T28 "Godot engine parity (Plan 1)" section
  superagent/specs/2026-12-31-godot-4-rewrite-design.md   (T28: §9 phases 0–3 marked ✅)
  superagent/plans/2026-12-31-godot-rewrite-engine-parity.md   (Plan 1 — AMENDED on this branch: 3 plan amendments)
  superagent/plans/PLAN2_README.md (T28, 165 lines: Plan 2 handoff)
```

Plan 1 has no remaining files; next work is Plan 2 (presentation/platform,
spec phases 4–5; see §7–§8). (historical — Plan 2 is complete; see §10)

Added by Task 10 (merged): `godot/sim/state.gd`, `godot/sim/commands.gd`,
`godot/sim/engine.gd`, `godot/sim/directors/.gitkeep`,
`godot/tests/test_contracts_gd.gd` (16 tests; 15 after T27 moved the purity scan
to `test_audits.gd`). Note `build_engine` still has
placeholder in-memory sinks + `TODO(T11)` markers for T11 to replace.

Added by Task 11 (merged `a51f376`): `godot/sim/persistence.gd`,
`godot/platform/paths.gd`, `godot/platform/saveio.gd`,
`godot/tests/test_saveio.gd`, `godot/tests/fixtures/python_save.json`,
`tools/gen_save_fixture.py`; `build_engine` now wires real SaveIO sinks.

Task 28 (closeout) adds only docs: `docs/superagent/plans/PLAN2_README.md`
(165 lines), edits `docs/verification_audit.md` (Godot engine parity section)
and spec §9 gates (phases 0–3 marked ✅).

### Measured state at handoff

- Godot suite (HEAD `60cd8b4`, T28 merged): `28 files, 257 passed, 0 failures`, exit 0, zero SCRIPT ERROR (~184–185s incl golden replays; audit measured 185.51s).
- Parity: `PARITY OK` for `13_muster.txt`, `14_roster.txt`, `15_training.txt`, `16_credit.txt`, `18_infirmary.txt`, `19_outfitter.txt`, `20_trail.txt`, `21_combat.txt`, `22_feats.txt`, `23_sites.txt`, `24_scripts.txt`, `25_quests.txt`, `26_tribunal.txt` (13 scripts, no 17 script).
- Python oracle: `cradle-content-check` OK (48 registries); `pytest -q` = **708 passed** (includes 14 new parity-tool tests; 694 prior baseline).
- Golden gate / performance: 4 campaigns ×3 match `golden/hashes.json` rng+events; `advanced_training` matches Python-oracle hashes `62fc29c2f4bceeee56360773ff89b4798a619a4347fc3eecfad374effb7da415` / `0a4f4093e29bf88a3dc1c09e09fed078bcd6a699236ed71582f34f13df162fad`, moves 2538, phase/menu post; Godot replay 134.74s ≤ 300s budget. Full hashes table and gate details: `docs/verification_audit.md` "Godot engine parity (Plan 1)" (measurements local; remote CI status on PR #5 not claimed observed).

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

**Plan 2 layout:** the feature branch is **`godot-plan2`** (worktree
`.worktrees/2027-01-01-godot-rewrite-presentation-platform`). Per-task
worktrees live at `.worktrees/2027-01-01-godot-rewrite-presentation-platform/t<N>`
on branches `2027-01-01-godot-rewrite-presentation-platform/t<N>`, created
from the current `godot-plan2` HEAD and merged back with `--no-ff` after
review (waves were merged as T6–T12, T13–T14, T11, T15, T16‖T17, then T18).
The SDD workspace for Plan 2 is
`.superagent/sdd/2027-01-01-godot-rewrite-presentation-platform/` (local-only,
untracked). The final review fix wave used worktree `.worktrees/final-fix` on
branch `godot-plan2-final-fix` (removed/deleted after merge). At T18 closeout
only the t18 worktree remained; worktrees t1–t17 were removed and their
branches deleted after merge.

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
  Godot_v4.8-stable_linux.x86_64 --headless --path godot --import  # once per fresh worktree
  Godot_v4.8-stable_linux.x86_64 --headless --path godot \
    -s res://tests/harness/run_tests.gd -- --filter <substring>
  # omit --filter for the full suite; expect "N files, M passed, K failures"
  ```
  Current full suite (Plan 2 complete, HEAD `52d16c1`) = `54 files, 380 passed, 0 failures`
  (~3–4 min incl golden replays; see §0/§10 and
  `docs/verification_audit.md`; Plan 1 baseline was `28 files, 257 passed`);
  `tools/parity.py` runs `golden/parity/13_muster.txt`, `14_roster.txt`,
  `15_training.txt`, `16_credit.txt`, `18_infirmary.txt`, `19_outfitter.txt`,
  `20_trail.txt`, `21_combat.txt`, `22_feats.txt`, `23_sites.txt`,
  `24_scripts.txt`, `25_quests.txt`, `26_tribunal.txt` (`PARITY OK` for 13
  scripts, 13..26 except 17).
- **Python 3.12** (oracle) — **never use the system python3 (it is 3.14)**.
  Create a per-worktree venv with uv:
  ```bash
  uv venv .venv --python 3.12
  uv pip install --python .venv/bin/python -e '.[dev]'
  .venv/bin/cradle-content-check
  .venv/bin/python -m pytest -q            # 708 passed (694 baseline + 14 parity tool tests; final measured at HEAD 52d16c1: 708 passed in 99.81s)
  .venv/bin/python -m cradle.simcli golden/golden_good.txt --seed 7 --hash
  ```
  Fixture generators (`tools/gen_*.py`) run with `.venv/bin/python`.
  Parity driver: `.venv/bin/python tools/parity.py` resolves Godot via `$GODOT`,
  PATH (`Godot_v4.8-stable_linux.x86_64`), or the repo-root binary.
- **CI** (`.github/workflows/verify.yml`): existing 3-OS Python `verify` job
  (untouched) + a Linux `godot-verify` job (`timeout-minutes: 30`) that
  downloads
  `https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip`,
  runs `--import`, the headless suite with a `SCRIPT ERROR` grep guard,
  headless `--smoke`, xvfb `--screenshot` smoke, Python 3.12 + parity, and
  installs export templates for the Linux export + packaged smoke (T17).
  Remote CI status has not been observed for `godot-plan2` (no PR yet).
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

## 6. Carry-notes for Plan 1 tasks (T10 → T28) — all done

**Plan 1 is complete (Tasks 1–28 merged).** Final whole-branch review completed: Approved for merge, no Critical/Important findings; all deferred minors triaged as acceptable follow-ups (none merge-blocking). No fix wave was required.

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
  - **T27 (golden gate + audits + performance) — DONE** (merged `bb481f7`): test_campaigns_gd.gd (good/evil/tribunal/site_reset ×3 fresh homes seed 7 vs hashes.json rng+events + summary invariants; advanced_training once vs Python-oracle hashes 62fc29c2…/0a4f4093… moves 2538 phase/menu post); test_economy_gd.gd (apportion exemplar/rounding, cost_curve anchors, rejection battery + malformed envelopes); test_audits.gd (payload types/no floats/null/non-string keys/astral with content-BMP whitelist U+2014/U+2026/U+2212 ruling; sim-purity scan incl directors/no autoloads; verb-table fixture equality); tools/gen_verb_fixture.py + verb_table.json (67 verbs); engine.dispatch(cmd: Variant) parity fix for malformed envelopes; perf 134.17s ≤300s; fix round 1 moved T10 purity scan into test_audits (test_contracts_gd 15 tests). Review Approved after fix; minors deferred.
  - **T28 (Plan-1 closeout) — DONE** (merged `60cd8b4`, commits `e0059f7`, `751fc9a`): docs-only — appended "Godot engine parity (Plan 1)" to `docs/verification_audit.md`; marked spec §9 phases 0–3 ✅ with accurate phase-3 caveat (`advanced_training` has no `hashes.json` entry, matched Python-oracle hashes instead); created `docs/superagent/plans/PLAN2_README.md` (165 lines; fix round 1 corrected ContentLoad five-group order/count details). Review Approved after fix. No code/content/hashes/Python changes.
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
- **Deferred minors list** (Plan 1 complete — final whole-branch review Approved for merge; all deferred minors triaged as acceptable follow-ups, T1–T27 items remain for future cleanup/Plan 2):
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
  - T27: _rng_hash duplicates SimCli._replay_hash; temp-home helper duplicated across 3 new test files; stale j.e.call("dispatch") indirection in test_economy_gd; CI workflow checks only exit code while a SCRIPT ERROR inside a test method counts passed — recommend adding a SCRIPT ERROR grep/guard to CI; wrapped header command comment; fixture Array type check & U+007F "non-ASCII" wording.
  - T28: PLAN2_README is ~3 printed pages vs the one-page target (accepted; content complete for Plan 2 author); no other minors from review.
  - T4: `.get(..., [])` vacuous-pass on missing iterable fields
    (out-of-envelope); duplicate header violations in collect-all; 11/15
    families lack seeded corruptions; **VERBS const must reconcile with
    commands.gd after T10**.
  - T1–T27 deferred minors remain for future cleanup / Plan 2. Plan 1 is complete; final whole-branch review Approved for merge — all deferred minors triaged as acceptable follow-ups.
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

- **Plans 1–3 are complete; spec phases 0–6 are closed.** The Python oracle
  and its tooling were removed by Plan 3; do not reintroduce Python build or
  test steps. Frozen `golden/**` and `godot/tests/fixtures/**` are truth —
  never regenerate them to force a pass.
- Do not push or merge to `main` without authorization; PR handling is the
  operator's call.
- If a parity mismatch cannot be resolved by faithful porting (i.e., Python
  depends on something genuinely un-portable), STOP and record it as a ruling
  for the operator — do not paper over it.
- Historical (Plan 1–2): The Python suite (708 tests) is the oracle while it exists (retired by
  Plan 3); final measured result at T18 is `708 passed` after T18 fix round 1
  (the earlier T18 closeout failure `tests/test_content_pack.py::test_generation_is_reproducible`
  was resolved by emitting the T1 presentation-only `symbols.json`
  `sprite`/`tint` columns in `tools/build_content.py`; see §10). Content files
  never modified otherwise; `symbols.json` regenerates byte-for-byte.
  `golden/hashes.json` never edited.

---

## 8. After Plan 1 (for planning Plan 2 later)

> Historical planning notes — Plan 2 is complete; see §10 for its final status
> and deferred minors.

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

1. Branch carries Plan 3 (base `476b173`, Plan 2 PR #6 merged); operator PR/merge pending.
2. Fresh worktree: run `Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` once.
3. Full Godot suite: `55 files, 383 passed, 0 failures` (zero SCRIPT ERROR/leaks).
4. Smoke: headless `-- --smoke --seed 7`; rendered `xvfb-run -a ... --smoke --screenshot`; Linux `--export-release "Linux"` + packaged smoke (CI-gated and locally run at Plan 3 closeout).
5. `test_fr_coverage` (95 rows) and `test_audits` (sim purity, 4 autoloads, verb fixture) stay green.
6. No Python commands remain; `golden/parity/` is removed; `tools/parity.py` is gone.
7. Follow-ups: deferred-minors lists in §6 (Plan 1) and §10 (Plan 2); no blocking plan remains.

---

## 10. Plan 2 (presentation & platform) — complete

**Post-merge note:** Plan 2 was merged into main via PR #6 at 476b173 (2027-01-01, includes f9cd9b3 export-scan fix; CI checks green). Statements below that no PR/merge had occurred are historical from the branch handoff.

Plan 2 = 18 tasks on branch `godot-plan2` (plan commit `fcfb79a`; base
`512be3d` = `main` with Plan 1 PR #5 merged). All tasks implemented, reviewed
(Approved), and merged locally into `godot-plan2`; **no PR, push, or merge to
`main` has occurred** — operator action is pending. Per-task branches were
`2027-01-01-godot-rewrite-presentation-platform/t<N>`; merge order was
T1–T5, T6–T10+T12, T11, T13–T14, T15, T16‖T17, T18 (`eb25f76`). The final
whole-branch review (`512be3d..eb25f76`) returned "With fixes"; its findings
(fixed in `77b5e88` and `16e75f6`) were merged as `52d16c1` (HEAD) after
scoped re-review returned all findings ADDRESSED with no new
Critical/Important. Measured evidence at HEAD `52d16c1`:
`docs/verification_audit.md` "Godot presentation & platform (Plan 2)".

### Task status

| Task | Status | Commit(s) | Notes |
|---|---|---|---|
| T1 | ✅ | `75ab8d9` (merge `cb89413`) | CC0 Kenney assets, palette, sprite registry |
| T2 | ✅ | `fc3abe9` (merge `51beadc`) | Content autoload with typed frozen defs and audit-on-load |
| T3 | ✅ | `b7a682f` (merge `3772347`) | Config and Saves autoload services |
| T4 | ✅ | `6688f8c` (merge `2f15b5d`) | MenuController, input tokens, entry forms |
| T5 | ✅ | `e893f4b` (merge `ee14443`) | Game autoload service and PhaseRouter |
| T6 | ✅ | `09bf1d1` (merge `2c17c66`) | Pacing, event queue, demo driver, CLI parsing |
| T7 | ✅ | `b451303` (merge `3ba392b`) | WorldModel and TileAtlas |
| T8 | ✅ | `91511a2`, `28d790b` (merge `d396ff4`) | Member card, field notes, figures, menu panel |
| T9 | ✅ | `b0e9d73` (merge `8bdcbd8`) | Outfitter, debrief, combat panels |
| T10 | ✅ | `8ff6c70` (merge `ca411fc`) | Save slots, utilities, config screens |
| T11 | ✅ | `70d64b5`, `21add07` (merge `235443b`) | Entity views, entity factory, isometric world scene |
| T12 | ✅ | `6f05e68` (merge `79bd1a7`) | Autoloads registered, project settings, InputMap actions |
| T13 | ✅ | `fc5c9ec` (merge `03d4f35`) | HUD scene composing world and panels |
| T14 | ✅ | `803b6a4`, `9382665` (merge `495870b`) | Phase scenes with enter/exit state discipline |
| T15 | ✅ | `3d45e4f` (merge `76f1375`) | Main composition root, input loop, idle demo, smoke CLI |
| T16 | ✅ | `90054d8` (merge `bd5f839`) | UI reachability and scene integration tests |
| T17 | ✅ | `6ba6b08` (merge `df27b58`) | Export presets and CI gates |
| T18 | ✅ | `fe8feb6`, `2f76376` (merge `eb25f76`) | FR coverage remap, verification evidence, docs closeout; fix round 1 emits `sprite`/`tint` in `tools/build_content.py` (Python oracle 708 passed) |
| Final review fix wave | ✅ | `77b5e88`, `16e75f6` (merge `52d16c1`, HEAD) | Whole-branch review findings: input/focus, world features + sector label, EventQueue clock-origin pacing, `chr.list` roster detail; Enter-semantics follow-up; scoped re-review ADDRESSED, no new Critical/Important |

### Plan 2 deferred minors (collected from task reviews; non-blocking)

- **T1:** `godot/assets/ASSETS.md` lacks a `# Version:` header line; missing
  tier-5/negative-tier/bytes-error/base-tint test assertions; RED was
  preload-failure level.
- **T2:** `MapDef`/`SiteDef`/`ScriptDef.data` raw `_regs` floats inconsistent
  with thawed `data()`; frozen defs/accessors shallow (nested data/grid
  mutable); contentload ruling comment sits above `check()` not in header;
  tests miss post-rejection state retention, invalid-dir `load_content`, text
  precedence, scripts count/order; `load_regs` partial-regs unguarded.
- **T3:** partial `update_from_echo` untested; `set_window_scale` lower bound
  0 untested; `erase_all` non-bool (`1`) untested; `slot_summaries`
  absent-row/days/tick/label assertions missing.
- **T4:** prior-session RED evidence not preserved; InputMap-action path of
  `translate_event` untested; form edge coverage (bool, int signs, skin
  B/bow, page wrap, long-menu 0/-/=, E S W moves); `_parse_int` sign
  assertion; ASCII digit check; name uppercase nuance spec-mandated;
  descriptors shallow copy safe; float page token ignored.
- **T5:** null-engine `snapshot()` fallback untested; `phase()`/`menu_id()`
  `str(null)` hardening; T5 full-suite baseline stderr noted pre-existing.
- **T6:** `EventQueue.clear()` cursor carry-over; `test_demo_driver` row
  lookup unguarded; report stale counts.
- **T7:** world feature `int()` id collapsing; `tile_atlas` source id recorded
  before load validation; site feature synthetic names/ids; tests assert
  types not positions; `rows[0]` unguarded.
- **T8:** `field_notes` fallback `"Recruit"` for id-only assessment; dangling
  `"Assessment: "` line on empty array; visible shadow in `menu_panel`; theme
  rebuilt each bind; empty Kit line; `UiStyle` fallback color duplication;
  in-tree button test gap.
- **T9:** `outfitter_panel` var name shadows `Node.name`; page not clamped to
  `pages-1` (Python parity); CombatView tests assert getters not rendered
  labels; debrief show_ending-before-bind/rebind untested; report stale
  full-suite note.
- **T10:** `_slot_options` member state could be local; valid-slot status
  text lacks literal valid marker; `ConfigPanel.texts` before bind empty;
  report stale full-suite sentence.
- **T11:** none remaining beyond fix-round cleanup (spawn_all/apply pairing,
  atlas caching, y_sort redundancy fixed in fix round).
- **T12:** describe-vs-InputMap category assertions could classify actual
  events; unguarded `erase_action` in test; idempotency only checked
  `game_accept`.
- **T13:** handler param `scale` shadows `Control.scale`; panel rects overlap
  at 1280×720 (fix pass not folded in); `_build_texts` untested; encounter
  precedence untested; `sprite_registry` null fallback; report stale
  full-suite note.
- **T14:** `_handler_for` indirection; phase scripts no autoload; report notes
  fresh-worktree full-suite env failures (not applicable after merge).
- **T15:** `_switch_phase` frees old before validating new path; mixed clock
  in `boot`/`_ready` vs `_now_ms`; demo ERROR/unhandled input/CLI invalid
  paths untested; `set_input_as_handled` called on null token; screenshot
  capture not exercised headless.
- **T16:** descriptor snapshot assertion in reachability compares across
  separate `MenuController` instances (vacuous; core live-option check still
  valid); chapter `O` full snapshot not re-asserted after `_command` appended
  option.
- **T17:** test sidecar message says committed though checks disk; duplicate
  `PRESET_NAMES`/`PLATFORMS`; `_job_block` header heuristic; Windows
  `embed_pck`/mac bundle id extras; `--export-release`/packaged smoke
  CI-gated (templates absent locally), template archive layout unverified
  offline.
- **T1 follow-up (oracle reconciliation, found at T18; RESOLVED in T18 fix
  round 1):** `tools/build_content.py` now emits the Plan 2 `sprite`/`tint`
  row columns (explicit map for ids 256–264 and 300–324; cycle for menaces
  id ≥ 325) and state-variant `tint` for
  `godot/content/presentation/symbols.json`, reproducing the committed file
  byte-for-byte. Python oracle
  `tests/test_content_pack.py::test_generation_is_reproducible` passes and the
  full suite measured `708 passed` (the T18 closeout run had `707 passed,
  1 failed` before this generator fix). No manual restore of `symbols.json`
  is needed.
- **T18:** none recorded from review at handoff.

### Final whole-branch review additions (non-blocking; duplicates cross-referenced)

Final whole-branch review (`512be3d..eb25f76`) confirmed all T1–T18 entries
above as acceptable follow-ups and added the items below; none is
merge-blocking.

- **HUD layout:** panel overlap at 1280×720 remains (T13: MemberPanel/FieldNotes,
  MenuPanel/CombatView, OutfitterPanel/FiguresPanel/CombatView); follow-up
  visual pass.
- **HUD overlay behavior:** special panels (`save_slots`/`utilities`/`config`/
  `outfitter`/`debrief`) show while `MenuPanel` stays bound/visible, so
  selection highlight/navigation still acts on the underlying menu
  (pre-existing; non-blocking).
- **FieldNotes display parity (extends T8):** blank-name member/candidate
  falls back to `"Recruit"`; `_py_str` floats use Godot formatting (dangling
  `"Assessment: "` line / empty `"Kit: "` line already T8).
- **Performance/churn:** per-apply rebuilds in `IsometricWorld.apply` (up to
  3,750 cells + all entity views) and `Hud._render_member_cards`; per-bind
  `Theme` rebuilds (T8); `Main.boot_services` deep-copies
  `content.registries()` three times; `Game.dispatch` copies `config_echo`
  each dispatch. Fine for turn-based cadence; dirty-tracking later.
- **Main hardening:** `_dispatch_command(cmd, immediate)` ignores `immediate`
  (dead parameter); `last_input_ms` set in both `boot_services` and `_ready`;
  mixed `Time.get_ticks_msec` vs `_now_ms` test override paths (`_switch_phase`
  free-before-validate already T15; null-token `set_input_as_handled` fixed in
  `77b5e88`).
- **Content/defs/saves minor:** `Content._build_defs` indexes
  `_regs["world/..."]`/`rows[0]` unguarded for partial `regs` passed to public
  `load_regs` (T2 partial-regs item); `Saves` has no `_ready` fallback (null
  `paths` if used before `setup`, unlike `Config`); shallow frozen defs / raw
  float `data()` already T2.
- **World/view minor:** no model path produces `kind: "automaton"` entities
  although `AutomatonView`/factory support exists; `MemberView.set_rank` is
  never called by `IsometricWorld`; party members and combat foes share one
  camera `pos` so sprites stack exactly on one tile (formation offsets
  deferred).
- **Menu/sprite hardening:** `MenuController.render_rows` assumes dictionary
  options (runtime error on malformed non-dict `data_rows`); `TileAtlas.tint`
  is typed `-> Color` but may return a palette error Dictionary;
  `SpriteRegistry.resolve` sorts `states` without type guard;
  `profession_sprite` `.get` on non-dict guarded only by ternary.
- **Window-scale button mouse-only:** `config_panel.gd` sets
  `window_scale_button` `FOCUS_NONE` with no token/accelerator alternative
  (keyboard/gamepad access lost; `README.md` only documents mouse clicks).
- **Test minor gaps:** no live `Input.parse_input_event` +
  `await get_tree().process_frame` interaction test (structural `FOCUS_NONE`
  assertions + deterministic method-level tests cover; cross-instance
  descriptor snapshot already T16; EventQueue clock-origin gap fixed in
  `77b5e88`); `test_fr_coverage.gd` checks 95 unique rows and link
  existence/format, not semantic relevance or canonical FR-register ID
  equality; `test_demo_driver.gd` writes `e.s` directly for unreachable
  adaptive fallback branches (commented policy deviation).
- **Docs minor:** `godot/assets/ASSETS.md` lacks a `# Version:` header (T1);
  `docs/roadmap.md` new section has no version comment (original file had
  none); verification-audit commit count/HEAD corrected by this closeout.
- **Trail-phase screenshot smoke absent:** smoke finishes at `post`, so the
  world view is never rendered in screenshots (review recommendation only,
  not in final fix-wave scope).
- **Tactic Enter behavior note:** `tactic` menu has no `key == "ENTER"`
  option, so Enter activates the highlighted option (`cmb.thrust` for the
  first member) rather than controller `menu.return`; non-destructive/redoable,
  retained from `77b5e88` and documented in the re-review.

---

## 11. Plan 3 (Python removal) — complete

Plan 3 = 4 tasks on branch `godot-plan3` (plan commit `d6d587c`; base
`476b173` = `main`, Plan 2 PR #6 merged 2027-01-01; includes `f9cd9b3`
export-scan fix). Spec phase 6 is closed; game version is **0.3.0**.
Measured code state before this docs commit: `00d054a` (T3). Commit range
from base: `d6d587c` plan, `34f1aac` T1, `23319d0` T2, `00d054a` T3; T4 is
this docs-only closeout commit.

| Task | Status | Commit | Notes |
|---|---|---|---|
| T1 | ✅ | `34f1aac` | Retired Python oracle and cross-engine parity assets: deleted 99 files — `src/` (48), `tests/` (20), `tools/` (15), `golden/parity/` (14), `deploy/pyinstaller.spec`, `pyproject.toml`; `.gitignore` and `test_packaging.gd` updated |
| T2 | ✅ | `23319d0` | Retired oracle CI: `.github/workflows/verify.yml` is Godot-only (`godot-verify`); `test_packaging.gd` gates updated |
| T3 | ✅ | `00d054a` | Set release version 0.3.0 (`project.godot`, `engine.gd::PACKAGE_VERSION`); tests updated for package/version/journey |
| T4 | ✅ | this commit | Final verification and Python-removal docs closeout (README, roadmap, fr_coverage, verification audit, spec, NEXT) |

**Deletion inventory:** `src/`, `tests/`, `tools/`, `deploy/`,
`pyproject.toml` and `golden/parity/` are removed; the repository is the
Godot 4.8 game plus `golden/` scripts + `hashes.json`, frozen fixtures, CI
and docs. `godot/tests/fixtures/python_save.json` remains historical 0.2.0
truth and still loads. Golden scripts, `golden/hashes.json`, content (48
JSON files) and frozen fixtures are byte-identical to `476b173`.

**Final measured results (Godot 4.8-stable headless, local):**

- Full suite: `55 files, 383 passed, 0 failures`, exit 0, zero `SCRIPT
  ERROR`, zero leaks.
- Frozen truth: `git diff --exit-code 476b173..HEAD -- golden/hashes.json
  golden/golden_*.txt golden/advanced_training.txt godot/tests/fixtures
  godot/content` exit 0; `test_campaigns_gd` `1 files, 5 passed, 0 failures`.
- Headless smoke (`-- --smoke --seed 7`): exit 0, zero `SCRIPT ERROR`.
- xvfb screenshot smoke: exit 0, PNG 1280×720 RGBA, 79,603 bytes (benign
  V-Sync warning).
- Linux export (`--export-release "Linux" build/linux/cradle.x86_64`): exit 0;
  packaged `--headless -- --smoke --seed 7`: exit 0, zero `SCRIPT ERROR`/leaks;
  binary 79,028,712 bytes.
- `test_packaging` `1 files, 6 passed`; `test_saveio` `1 files, 20 passed`;
  `test_fr_coverage` `1 files, 2 passed`; `test_audits` `1 files, 3 passed`
  (all 0 failures).
- CI workflow: `.github/workflows/verify.yml` has only `godot-verify`
  (`ubuntu-latest`, `timeout-minutes: 30`, import, `SCRIPT ERROR` guard,
  headless smoke, xvfb screenshot, export templates, Linux export, packaged
  smoke).

Evidence: `docs/verification_audit.md` "Godot Python removal (Plan 3)";
plan: `docs/superagent/plans/2027-01-01-godot-rewrite-python-removal.md`.
Remote CI status for the Plan 3 PR is not claimed unless observed on GitHub.
Non-blocking follow-ups remain the deferred-minors ledgers in §6 and §10.

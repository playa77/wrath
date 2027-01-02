<!-- Version: 0.3.0-dev | 2027-01-01 -->
# Godot Rewrite Plan 3 — Python Removal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superagent:subagent-driven-development (recommended) or superagent:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Complete spec §9 phase 6: remove the Python 3.12 + tcod parity oracle and its tooling, retire the Python/oracle CI, set the game version to 0.3.0, prove the golden hashes and packaged Linux smoke stay green, and close the documentation.

**Architecture:** No simulation, presentation, content, save-schema or golden-data behavior changes except the release version echo (`0.2.0` → `0.3.0`). Delete the oracle (`src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`) and oracle-only parity inputs (`golden/parity/`); keep the canonical `godot/content/`, `golden/*.txt` + `golden/hashes.json`, and frozen `godot/tests/fixtures/`. Reduce `.github/workflows/verify.yml` to the existing `godot-verify` job (minus Python setup and cross-engine parity) and make the packaging/removal tests fail before each change and pass after. Finish with measured closeout evidence in `docs/verification_audit.md`, spec phase 6 marked ✅, and Godot-only README/NEXT.

**Tech Stack:** Godot 4.8-stable (`gl_compatibility`), GDScript only, custom headless test runner (`godot/tests/harness/run_tests.gd`), GitHub Actions (`ubuntu-latest`), Linux x86_64 export preset.

**Spec:** `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md` (GD-3, §8 parity workflow, §9 phase 6, ADR-P10; also read `NEXT.md`, `docs/verification_audit.md`, and `docs/superagent/plans/PLAN2_README.md`).

## Global Constraints

- **Baseline (main after PR #6, `476b173`):** Godot 4.8-stable headless; local binary `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64`; fresh worktree needs `--import` once. Full Godot suite baseline is `55 files, 382 passed, 0 failures` (includes the `f9cd9b3` export-scan fix with `godot/tests/test_engine_export_scan.gd`), zero `SCRIPT ERROR` lines. Plan 3 adds exactly one test method (`test_packaging.gd::test_python_oracle_removed`), so the final suite target is `55 files, 383 passed, 0 failures`.
- **Delete exactly:** `src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`, and `golden/parity/` (the oracle-only cross-engine parity scripts). Never confuse repo-root `tests/` / `tools/` with `godot/tests/` / `godot/tools/sim_cli.gd`; the latter stay. Do not delete untracked environments or worktrees outside these paths.
- **Keep byte-identical:** `godot/content/**` (48 JSON files), `golden/hashes.json`, `golden/golden_good.txt`, `golden/golden_evil.txt`, `golden/golden_tribunal.txt`, `golden/golden_site_reset.txt`, `golden/advanced_training.txt`, `godot/tests/fixtures/**` (including `python_save.json` with its historical `config_echo.version == "0.2.0"`). Never edit golden/fixture truth to make tests pass.
- **Version 0.3.0:** `godot/project.godot` `config/version="0.3.0"`; `godot/sim/engine.gd` `PACKAGE_VERSION := "0.3.0"`; README/NEXT/spec/audit headers as listed below. New sessions/saves stamp `0.3.0`; loading the frozen Python save fixture keeps its `0.2.0` value (do not rewrite the fixture). Save schema stays version 1.
- **CI:** `.github/workflows/verify.yml` contains only the `godot-verify` job (`ubuntu-latest`, `timeout-minutes: 30`) with steps: checkout, install Godot 4.8, `--import`, headless suite with `SCRIPT ERROR` guard, headless smoke, xvfb screenshot smoke, export-template install, `--export-release "Linux"`, packaged smoke. No `setup-python`, `pytest`, `pyinstaller`, `cradle-content-check`, `tools/parity.py`, or Python `verify` matrix.
- **Sim purity (AC-2):** `godot/sim/**` stays pure `RefCounted`, no scene tree/autoload/`Input`/`Engine`/`OS`/`Time` references, no raw int division; `test_audits.gd::test_sim_purity` must stay green. The only `godot/sim/**` edit is `engine.gd`'s version constant/comment. Four autoloads unchanged.
- **No rule/content/string/save-schema changes:** no edits to `godot/content/**`, `godot/platform/**`, `godot/presentation/**`, `godot/ui/**`, `godot/world/**`, `godot/scenes/**`, `godot/autoload/**`, or directors. Historical provenance comments in GDScript tests that name ported `src/...py` files may stay; only assertions and workflow/test paths that break or guard removal are edited.
- **Test protocol:** run from repo root with `GODOT=/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64`; fresh worktree: `"$GODOT" --headless --path godot --import` once. Test runner counts executed methods in `passed` (including ones with failures) and reports failures separately. Every task commits on its branch; never push or merge to `main` from a task.
- **Final verification gates (Task 4, all must be green before marking phase 6 ✅):** full suite `55 files, 383 passed, 0 failures` with zero `SCRIPT ERROR` and zero leak warnings; `git diff --exit-code 476b173..HEAD -- golden/hashes.json golden/golden_*.txt golden/advanced_training.txt godot/tests/fixtures godot/content`; headless smoke exit 0; xvfb screenshot exits 0 with non-empty PNG; Linux `--export-release` exit 0 and packaged `build/linux/cradle.x86_64 --headless -- --smoke --seed 7` exit 0; `test_fr_coverage` and `test_audits` stay green.

## Task Order & Dependencies

| Task | Agent | Depends on | Parallel with | Shared-file note |
|---|---|---|---|---|
| 1 — Retire Python oracle and parity assets | implementer | — | — | modifies `godot/tests/test_packaging.gd` |
| 2 — Godot-only CI workflow | implementer | 1 | — | modifies `.github/workflows/verify.yml`, `godot/tests/test_packaging.gd` |
| 3 — Release version 0.3.0 | implementer | 2 | — | modifies `godot/tests/test_packaging.gd`, `godot/project.godot`, `godot/sim/engine.gd`, `godot/tests/test_journey_harness.gd`, `godot/tests/test_saveio.gd` |
| 4 — Final verification and Plan 3 docs closeout | implementer | 3 | — | `README.md`, `docs/**`, `NEXT.md`; records Task 3 results |

All tasks are serial: T1–T3 share `godot/tests/test_packaging.gd` (one writer per file), T2 needs the deletion guard from T1, T3's version change must precede final verification, and T4 records T3's measured results. Wave computation: W1 = {1}, W2 = {2}, W3 = {3}, W4 = {4}. No parallel wave exists.

---

### Task 1: Retire Python oracle and cross-engine parity assets

**Files:**
- Delete: `src/` (all), `tests/` (all repo-root Python tests), `tools/` (all repo-root Python generators/parity CLI), `deploy/`, `pyproject.toml`, `golden/parity/`
- Modify: `.gitignore`, `godot/tests/test_packaging.gd`

**Interfaces:**
- Consumes: repo-root path helper pattern already used by `test_packaging.gd::_workflow_text()` (`ProjectSettings.globalize_path("res://")` → parent of `godot/`).
- Produces:
  - `test_packaging.gd::_repo_root() -> String` returning the repository root.
  - `test_packaging.gd::test_python_oracle_removed()` asserting the oracle paths are gone and the golden game scripts/hashes remain.
  - Root `.gitignore` trimmed to the Godot-only ignore list; `godot/.gitignore` untouched (`*.uid`, `.godot/`).

**Verify:** `"$GODOT" --headless --path godot --import` (once per fresh worktree), then `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_packaging` → `1 files, 6 passed, 0 failures` (exit 0).

- [ ] **Step 1: Write the removal guard test and extract `_repo_root()`**

In `godot/tests/test_packaging.gd`, replace the local root computation in `_workflow_text()` with `_repo_root()`, and add `test_python_oracle_removed()`:

```gdscript
## Read the workflow above godot/ (repo root .github/workflows/verify.yml).
func _workflow_text() -> String:
	return FileAccess.get_file_as_string(
		_repo_root().path_join(".github/workflows/verify.yml")
	)


## Repository root above the Godot project directory (res:// -> godot/).
func _repo_root() -> String:
	var project_dir := ProjectSettings.globalize_path("res://")
	return project_dir.trim_suffix("/").get_base_dir()


func test_python_oracle_removed() -> void:
	var repo_root := _repo_root()
	for rel in ["src", "tests", "tools", "deploy", "golden/parity"]:
		t.is_true(
			not DirAccess.dir_exists_absolute(repo_root.path_join(rel)),
			rel + " directory is removed"
		)
	t.is_true(
		not FileAccess.file_exists(repo_root.path_join("pyproject.toml")),
		"pyproject.toml is removed"
	)
	t.is_true(
		FileAccess.file_exists(repo_root.path_join("golden/hashes.json")),
		"golden/hashes.json remains"
	)
	t.is_true(
		FileAccess.file_exists(repo_root.path_join("golden/golden_good.txt")),
		"golden/golden_good.txt remains"
	)
```

Run the focused filter and verify the new test fails on the still-present oracle paths:

```sh
GODOT=/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64
"$GODOT" --headless --path godot --import
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_packaging
```

Expected: `1 files, 6 passed, 1 failures` with FAIL lines for `src`, `tests`, `tools`, `deploy`, `golden/parity`, and `pyproject.toml` (the 5 existing packaging tests still pass).

- [ ] **Step 2: Delete the Python oracle, tooling, deployment and parity scripts**

Use exact repo-root paths only (never `godot/tests` or `godot/tools`):

```sh
git rm -r --quiet src tests tools deploy golden/parity pyproject.toml
rm -rf src tests tools deploy golden/parity
```

Also replace root `.gitignore` with the Godot-only ignore list (Python caches/venv/coverage/PyInstaller `dist/` and `userdata/` are no longer repo artifacts; keep `.worktrees/` and `.superagent/`):

```gitignore
# Version: 0.3.0 | 2027-01-01
build/
.worktrees/
.superagent/
```

Do not remove `godot/tests/fixtures/**`, `golden/hashes.json`, the five `golden/*.txt` scripts, `godot/tools/sim_cli.gd`, or `godot/content/**`.

- [ ] **Step 3: Run the focused packaging filter to verify the guard passes**

```sh
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_packaging
```

Expected: `1 files, 6 passed, 0 failures`, exit 0. (The workflow test still passes here because `.github/workflows/verify.yml` is unchanged in this task.)

- [ ] **Step 4: Commit**

```sh
git add .gitignore godot/tests/test_packaging.gd
git add -A -- src tests tools deploy golden/parity pyproject.toml
git commit -m "Plan 3 T1: retire Python oracle and cross-engine parity assets"
```

---

### Task 2: Godot-only CI workflow

**Files:**
- Modify: `.github/workflows/verify.yml`, `godot/tests/test_packaging.gd`

**Interfaces:**
- Consumes: `_repo_root()`, `_workflow_text()`, `_job_block()` already in `test_packaging.gd`.
- Produces: a single `godot-verify` job (same job name and exact gate tokens used by tests/docs); updated `test_verify_workflow_gates()` asserting one job and no Python/oracle tokens.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_packaging` → `1 files, 6 passed, 0 failures`.

- [ ] **Step 1: Update the workflow test to require a Godot-only workflow**

Replace `test_verify_workflow_gates()` in `godot/tests/test_packaging.gd` with:

```gdscript
func test_verify_workflow_gates() -> void:
	var workflow := _workflow_text()
	t.is_true(workflow != "", "verify.yml readable")
	var godot_job := _job_block(workflow, "godot-verify")
	t.is_true(godot_job != "", "godot-verify job present")
	t.eq(_job_block(workflow, "verify"), "", "Python verify job removed")
	t.is_true(
		godot_job.contains("timeout-minutes: 30"),
		"godot-verify has timeout-minutes: 30"
	)
	for token in [
		"--import",
		"SCRIPT ERROR",
		"xvfb-run",
		"--screenshot",
		"--export-release",
		"--smoke",
		"linux_release.x86_64",
	]:
		t.is_true(godot_job.contains(token), "godot-verify contains %s" % token)
	for forbidden in [
		"setup-python",
		"pytest",
		"pyinstaller",
		"cradle-content-check",
		"tools/parity.py",
		"python -m pip",
	]:
		t.is_true(
			not workflow.contains(forbidden),
			"workflow has no Python/oracle token: %s" % forbidden
		)
```

Run the filter; expect `1 files, 6 passed, 1 failures` (the old workflow still has `verify:`, `setup-python`, `pytest`, `pyinstaller`, `cradle-content-check`, `tools/parity.py`).

- [ ] **Step 2: Replace `.github/workflows/verify.yml` with the Godot-only workflow**

Write exactly:

```yaml
# Version: 0.3.0 | 2027-01-01
name: Verify and package
on: [push, pull_request]
jobs:
  godot-verify:
    runs-on: ubuntu-latest
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v4
      - name: Install Godot 4.8
        run: |
          curl -L -o godot.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
          unzip godot.zip
          chmod +x Godot_v4.8-stable_linux.x86_64
          ./Godot_v4.8-stable_linux.x86_64 --version
      - name: Import Godot assets
        run: ./Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
      - name: Headless test suite
        run: |
          set -o pipefail
          ./Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd 2>&1 | tee godot-tests.log
          if grep -q "SCRIPT ERROR" godot-tests.log; then echo "SCRIPT ERROR detected in Godot suite"; exit 1; fi
      - name: Headless logic smoke
        run: CRADLE_HOME="$RUNNER_TEMP/cradle-smoke" ./Godot_v4.8-stable_linux.x86_64 --headless --path godot -- --smoke --seed 7
      - name: Install xvfb
        run: sudo apt-get update && sudo apt-get install -y xvfb
      - name: Screenshot smoke
        run: |
          CRADLE_HOME="$RUNNER_TEMP/cradle-shot" xvfb-run -a ./Godot_v4.8-stable_linux.x86_64 --path godot -- --smoke --seed 7 --screenshot "$RUNNER_TEMP/smoke.png"
          test -s "$RUNNER_TEMP/smoke.png"
      - name: Install export templates
        run: |
          mkdir -p "$HOME/.local/share/godot/export_templates/4.8.stable"
          curl -L -o /tmp/templates.tpz https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz
          unzip -q /tmp/templates.tpz -d /tmp/templates
          cp /tmp/templates/templates/linux_release.x86_64 "$HOME/.local/share/godot/export_templates/4.8.stable/"
          cp /tmp/templates/templates/version.txt "$HOME/.local/share/godot/export_templates/4.8.stable/"
      - name: Export Linux build
        run: |
          mkdir -p build/linux
          ./Godot_v4.8-stable_linux.x86_64 --headless --path godot --export-release "Linux" "$PWD/build/linux/cradle.x86_64"
      - name: Packaged smoke
        run: CRADLE_HOME="$RUNNER_TEMP/cradle-pkg" ./build/linux/cradle.x86_64 --headless -- --smoke --seed 7
```

- [ ] **Step 3: Run the focused filter to verify it passes**

```sh
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_packaging
```

Expected: `1 files, 6 passed, 0 failures`, exit 0.

- [ ] **Step 4: Commit**

```sh
git add .github/workflows/verify.yml godot/tests/test_packaging.gd
git commit -m "Plan 3 T2: retire oracle CI, make verify workflow Godot-only"
```

---

### Task 3: Release version 0.3.0

**Files:**
- Modify: `godot/project.godot`, `godot/sim/engine.gd`, `godot/tests/test_packaging.gd`, `godot/tests/test_journey_harness.gd`, `godot/tests/test_saveio.gd`

**Interfaces:**
- Consumes: `project.godot` `[application] config/version`; `CradleEngine.PACKAGE_VERSION` stamped into `s["config_echo"]["version"]` by `build_engine` and emitted by `configure`.
- Produces: game/application version `0.3.0` everywhere a new session/save/config echo is stamped; frozen fixture assertions stay `0.2.0` (historical Python save); no golden hash change.

**Verify:** import once, then each focused filter passes: `--filter test_packaging` (`1 files, 6 passed`), `--filter test_journey_harness` (`1 files, 8 passed`), `--filter test_saveio` (`1 files, 20 passed`), `--filter test_campaigns_gd` (`1 files, 5 passed`, golden hashes unchanged).

- [ ] **Step 1: Write the failing version expectations**

In `godot/tests/test_packaging.gd`, add a version assertion inside `test_project_declares_main_scene()` after the `run/main_scene` assertion:

```gdscript
	t.eq(
		cfg.get_value("application", "config/version", ""),
		"0.3.0",
		"project.godot declares version 0.3.0"
	)
```

In `godot/tests/test_journey_harness.gd`, change:
- `test_journey_builds_engine_in_isolated_home()` line `t.eq(j.e.s["config_echo"]["version"], "0.2.0", "config_echo version")` → expected `"0.3.0"`.
- `test_sim_cli_execute_dump_events_hash_and_summary()` expected `config` dictionary `"version": "0.2.0"` → `"version": "0.3.0"`.

In `godot/tests/test_saveio.gd`, change only the new-engine-save assertion in `test_engine_save_and_autosave_wiring()`:
- `t.eq(doc["config_echo"]["version"], "0.2.0", "config_echo version")` → expected `"0.3.0"` (message `"new save stamps release version"`).

Leave these fixture assertions at `"0.2.0"` (the frozen Python-written save fixture is historical truth and must not change):
- `test_python_save_fixture_validates_and_restores()` (`config_echo carries package version`)
- `test_engine_loads_python_save_and_continues()` (`config_echo version survived`)

Run `--filter test_packaging` (expect `1 files, 6 passed, 1 failures`), `--filter test_journey_harness` (expect `1 files, 8 passed, 2 failures`), `--filter test_saveio` (expect `1 files, 20 passed, 1 failures`).

- [ ] **Step 2: Bump project and engine version to 0.3.0**

In `godot/project.godot`:
- Header `; Version: 0.3.0-dev | 2027-01-01` → `; Version: 0.3.0 | 2027-01-01`.
- `[application] config/version="0.3.0-dev"` → `config/version="0.3.0"`.

In `godot/sim/engine.gd` replace the version constant/comment:

```gdscript
## Release version echoed into save config (spec §9 phase 6: version 0.3.0
## after the Python package metadata is removed).
const PACKAGE_VERSION := "0.3.0"
```

Do not edit `godot/tests/fixtures/python_save.json`, `golden/hashes.json`, `golden/*.txt`, or any content file. Leave existing GDScript file header comments unchanged.

- [ ] **Step 3: Run the focused filters and confirm golden hashes are unchanged**

```sh
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_packaging
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_journey_harness
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_saveio
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_campaigns_gd
git diff --exit-code -- golden/hashes.json golden/golden_good.txt golden/golden_evil.txt golden/golden_tribunal.txt golden/golden_site_reset.txt golden/advanced_training.txt godot/content godot/tests/fixtures
```

Expected: all four filters exit 0 (`1 files, 6 passed`, `8 passed`, `20 passed`, `5 passed`, all `0 failures`); `git diff --exit-code` exits 0 (no golden content/fixture changes).

- [ ] **Step 4: Commit**

```sh
git add godot/project.godot godot/sim/engine.gd godot/tests/test_packaging.gd godot/tests/test_journey_harness.gd godot/tests/test_saveio.gd
git commit -m "Plan 3 T3: set release version 0.3.0"
```

---

### Task 4: Final verification and Plan 3 docs closeout

**Files:**
- Modify: `README.md`, `docs/roadmap.md`, `docs/fr_coverage.md`, `docs/verification_audit.md`, `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`, `NEXT.md`
- Read-only verification targets: `golden/**`, `godot/content/**`, `godot/tests/fixtures/**`, `.github/workflows/verify.yml`

**Interfaces:**
- Consumes: Tasks 1–3 changes and their committed state; `docs/verification_audit.md` previous sections (historical Python, Plan 1, Plan 2); `docs/fr_coverage.md` 95-row map enforced by `test_fr_coverage.gd`.
- Produces: Godot-only README/NEXT/roadmap/FR intro; `docs/verification_audit.md` section `## Godot Python removal (Plan 3)` with measured evidence; spec §9 phase 6 ✅ and ADR-P10 noted realised.

**Verify:** the full final verification command list in Step 3 must all pass, then `git diff --exit-code 476b173..HEAD -- golden/hashes.json ...` and the documentation commit.

- [ ] **Step 1: Update README.md for the shipped Godot 0.3.0 repository**

Apply these exact changes:
1. Header `<!-- Version: 0.3.0-dev | 2027-01-01 -->` → `<!-- Version: 0.3.0 | 2027-01-01 -->`.
2. Replace the version paragraph with:

```markdown
Version **0.3.0**: the Godot 4.8 rewrite is complete through spec phase 6.
The repository is the Godot game, its content pack, golden replay scripts and
documentation; the original Python 3.12 + tcod parity oracle and its tooling
were removed in Plan 3.
```

3. Replace the whole `## Verify` shell block and following explanatory paragraph with:

````markdown
## Verify

```sh
GODOT=/path/to/Godot_v4.8-stable_linux.x86_64

# One-time asset import in a fresh checkout/worktree
"$GODOT" --headless --path godot --import

# Full Godot headless suite (golden replays, traces, presentation tests)
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd

# Headless logic smoke (boot -> new -> add -> save -> quit -> continue)
CRADLE_HOME=/tmp/cradle-smoke "$GODOT" --headless --path godot -- --smoke --seed 7

# Rendered screenshot smoke (needs a display or xvfb)
CRADLE_HOME=/tmp/cradle-shot xvfb-run -a "$GODOT" --path godot \
  -- --smoke --seed 7 --screenshot /tmp/smoke.png
test -s /tmp/smoke.png
```

`--smoke` runs boot/new/save/continue and exits; add `--screenshot <path>` to
export the rendered viewport frame. The four primary golden scripts replay
three times each and compare RNG and event-stream hashes against
`golden/hashes.json`; `golden/advanced_training.txt` replays once against
frozen oracle-hash constants. [docs/fr_coverage.md](docs/fr_coverage.md) maps
all 95 FRs to Godot test files and is enforced by
`godot/tests/test_fr_coverage.gd`.
````

4. In `## Build and export`, keep the existing presets paragraph/commands; add a sentence that Linux export + packaged smoke run in the `godot-verify` CI job.
5. In `## Assets, docs and version`, add the Plan 3 link and label Plan 2 historical:
   - `- Plan 3 (Python removal): [docs/superagent/plans/2027-01-01-godot-rewrite-python-removal.md](docs/superagent/plans/2027-01-01-godot-rewrite-python-removal.md)`
   - keep Plan 2 link as `Plan 2 (presentation & platform, historical)`.
   - Replace the final version sentence with: `Version 0.3.0 is the Godot game release; no v1.0.0 release tag is claimed.`
6. Ensure no `tools/parity.py`, `.venv`, `pytest`, `cradle-content-check`, or "Python oracle retained" text remains in README.

- [ ] **Step 2: Update fr_coverage, roadmap, spec and NEXT**

`docs/fr_coverage.md`:
- Header `<!-- Version: 0.3.0-dev | 2027-01-01 -->` → `<!-- Version: 0.3.0 | 2027-01-01 -->`.
- Replace the intro paragraph (lines 3–7) with:

```markdown
This maps each amended functional requirement to executable Godot test files.
All 95 rows link Godot tests; the Python oracle tests were removed in Plan 3.
A link is a traceability reference, not an assertion of exhaustive branch
coverage. See [verification audit](verification_audit.md) for measured gates
and limits.
```

- Do not change the 95 table rows.

`docs/roadmap.md`:
- Add `<!-- Version: 0.3.0 | 2027-01-01 -->` as line 1.
- Replace the Plan 3 bullet under `## Godot 4 rewrite status` with:

```markdown
- **Plan 3 — Python removal (complete):** spec phase 6; removed the Python
  oracle (`src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`) and
  cross-engine parity scripts; CI is Godot-only; version 0.3.0; evidence in
  `docs/verification_audit.md` "Godot Python removal (Plan 3)".
```

- Update the intro sentence "retained intact as the reference for parity" to "retained intact as the historical reference; the Python code was removed after parity".

`docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`:
- Change the phase 6 row of the §9 table to:

```markdown
| 6 | Python removal (src/, tests/, tools/, deploy/, pyproject), oracle CI retired, final verification pass | ✅ Golden hashes unchanged; packaged Linux smoke green; version 0.3.0. Evidence: Plan 3 T1–T4; `docs/verification_audit.md` "Godot Python removal (Plan 3)"; Python oracle files and `golden/parity/` removed; `.github/workflows/verify.yml` Godot-only. |
```

- Replace the line `Phases 0–5 gates closed (...) phase 6 remains future (Plan 3 Python removal) and is deliberately unmarked.` with:

```markdown
Phases 0–6 gates closed (phases 0–3 on `godot-parity`, Plan 1 T1–T28; phases 4–5 on `godot-plan2`, Plan 2 T1–T18; phase 6 on Plan 3 T1–T4); all phases complete at game version 0.3.0.
```

- Change the document status line to `**Version:** 1.0.0 · **Date:** 2026-12-31 · **Status:** Implemented — phases 0–6 closed (game v0.3.0)`.
- In the ADR register row for ADR-P10, append ` — realised by Plan 3 (spec phase 6)`.

`NEXT.md`:
- Header → `<!-- Version: 0.3.0 | 2027-01-01 -->`; title → `# NEXT — Godot 4.8 rewrite complete (Plan 3 handoff)`.
- Replace the read-first block and project paragraph (lines 4–17) with:

```markdown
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
```

- Replace `## 0. TL;DR — resume in 60 seconds` body with:

```markdown
- **Plan 3 complete — Tasks 1–4 of 4 (spec phase 6: Python removal); all phases 0–6 closed.** Repo contains only the Godot game, `godot/content/`, `golden/` scripts + `hashes.json`, frozen fixtures, CI and docs. `src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`, `golden/parity/` are removed; `.github/workflows/verify.yml` has only `godot-verify`.
- **Version 0.3.0.** `godot/project.godot` and `godot/sim/engine.gd::PACKAGE_VERSION` stamp `0.3.0`; frozen Python save fixture remains `0.2.0` historical truth and still loads.
- **Measured at Plan 3 closeout:** full suite `55 files, 383 passed, 0 failures` (zero `SCRIPT ERROR`/leaks); golden hashes unchanged (`git diff --exit-code 476b173..HEAD -- golden/...`); headless smoke exit 0; xvfb screenshot non-empty; Linux export + packaged smoke exit 0. Evidence: `docs/verification_audit.md` "Godot Python removal (Plan 3)".
- **Git history:** Plan 1 merged PR #5 (`512be3d`); Plan 2 merged PR #6 (`476b173`, includes `f9cd9b3` export-scan fix); Plan 3 is the current branch (operator PR/merge action).
- **No further plan is required by the spec.** Non-blocking follow-ups remain in §6 (Plan 1) and §10 (Plan 2) deferred-minors ledgers: HUD panel overlap at 1280×720, special-panel overlay behavior, FieldNotes display parity, per-apply/per-bind churn, Main hardening, content/defs/saves minors, world/view formation offsets, menu/sprite hardening, window-scale keyboard access, test minor gaps, optional audio/trail-screenshot polish.
```

- Replace `## 7. Scope boundaries` first bullet with:

```markdown
- **Plans 1–3 are complete; spec phases 0–6 are closed.** The Python oracle
  and its tooling were removed by Plan 3; do not reintroduce Python build or
  test steps. Frozen `golden/**` and `godot/tests/fixtures/**` are truth —
  never regenerate them to force a pass.
```

- Keep the remaining scope bullets, noting the Python-suite bullet as historical (wrap it with `Historical (Plan 1–2):`).
- Replace `## 9. Quick checklist for the next agent` body with:

```markdown
1. Branch carries Plan 3 (base `476b173`, Plan 2 PR #6 merged); operator PR/merge pending.
2. Fresh worktree: run `Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` once.
3. Full Godot suite: `55 files, 383 passed, 0 failures` (zero SCRIPT ERROR/leaks).
4. Smoke: headless `-- --smoke --seed 7`; rendered `xvfb-run -a ... --smoke --screenshot`; Linux `--export-release "Linux"` + packaged smoke (CI-gated and locally run at Plan 3 closeout).
5. `test_fr_coverage` (95 rows) and `test_audits` (sim purity, 4 autoloads, verb fixture) stay green.
6. No Python commands remain; `golden/parity/` is removed; `tools/parity.py` is gone.
7. Follow-ups: deferred-minors lists in §6 (Plan 1) and §10 (Plan 2); no blocking plan remains.
```

- In `## 10. Plan 2 (presentation & platform) — complete`, add a note at the top: `**Post-merge note:** Plan 2 was merged into main via PR #6 at 476b173 (2027-01-01, includes f9cd9b3 export-scan fix; CI checks green). Statements below that no PR/merge had occurred are historical from the branch handoff.` Leave the rest of §10 and §1–§6/§8 historical text intact.
- Append a final `## 11. Plan 3 (Python removal) — complete` section recording: Plan 3 = 4 tasks (plan commit, task commits, base `476b173`), spec phase 6 closed, version 0.3.0, deletion inventory, final measured results from Step 3, and links to `docs/verification_audit.md` "Godot Python removal (Plan 3)" and Plan 3 doc. Record the actual commit hashes listed by `git log --oneline` since the plan commit; never invent hashes.

- [ ] **Step 3: Run the final verification commands and record exact results**

Run from the repository root (fresh worktree/merged tree; import once):

```sh
GODOT=/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64

# 1. Import + full suite
"$GODOT" --headless --path godot --import
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd 2>&1 | tee /tmp/opencode/plan3_full.log
grep -c "SCRIPT ERROR" /tmp/opencode/plan3_full.log

# 2. Frozen truth unchanged vs main baseline
git diff --exit-code 476b173..HEAD -- \
  golden/hashes.json golden/golden_good.txt golden/golden_evil.txt \
  golden/golden_tribunal.txt golden/golden_site_reset.txt \
  golden/advanced_training.txt godot/tests/fixtures godot/content

# 3. Headless logic smoke
rm -rf /tmp/opencode/plan3_smoke
CRADLE_HOME=/tmp/opencode/plan3_smoke "$GODOT" --headless --path godot -- --smoke --seed 7

# 4. Rendered screenshot smoke
rm -rf /tmp/opencode/plan3_shot
CRADLE_HOME=/tmp/opencode/plan3_shot xvfb-run -a "$GODOT" --path godot \
  -- --smoke --seed 7 --screenshot /tmp/opencode/plan3_shot.png
test -s /tmp/opencode/plan3_shot.png
file /tmp/opencode/plan3_shot.png

# 5. Linux export + packaged smoke (install templates once if absent)
if [ ! -f "$HOME/.local/share/godot/export_templates/4.8.stable/linux_release.x86_64" ]; then
  mkdir -p "$HOME/.local/share/godot/export_templates/4.8.stable" /tmp/opencode/p3_templates
  curl -L -o /tmp/opencode/p3_templates.tpz https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz
  unzip -q /tmp/opencode/p3_templates.tpz -d /tmp/opencode/p3_templates
  cp /tmp/opencode/p3_templates/templates/linux_release.x86_64 "$HOME/.local/share/godot/export_templates/4.8.stable/"
  cp /tmp/opencode/p3_templates/templates/version.txt "$HOME/.local/share/godot/export_templates/4.8.stable/"
  rm -rf /tmp/opencode/p3_templates /tmp/opencode/p3_templates.tpz
fi
mkdir -p build/linux
"$GODOT" --headless --path godot --export-release "Linux" "$PWD/build/linux/cradle.x86_64"
test -x build/linux/cradle.x86_64
rm -rf /tmp/opencode/plan3_pkg
CRADLE_HOME=/tmp/opencode/plan3_pkg ./build/linux/cradle.x86_64 --headless -- --smoke --seed 7
```

Expected:
1. Full suite last line `55 files, 383 passed, 0 failures`, exit 0, `grep -c "SCRIPT ERROR"` prints `0`, no `ObjectDB instance was leaked`/RID leak lines. If count/output differs, stop and investigate; do not write stale numbers.
2. `git diff --exit-code` exits 0.
3. Headless smoke exits 0 with zero `SCRIPT ERROR`.
4. xvfb screenshot exits 0; `test -s` exits 0; record PNG size/dimensions from `file` (benign V-Sync warning allowed).
5. Export and packaged smoke both exit 0 with zero `SCRIPT ERROR`; record exported binary size.
Clean up temporary homes `/tmp/opencode/plan3_smoke`, `/tmp/opencode/plan3_shot`, `/tmp/opencode/plan3_pkg` after recording. If the 1.35 GB template download is blocked in the environment, stop and report the blocked gate (do not mark phase 6 ✅); the gate requires packaged smoke green.

- [ ] **Step 4: Append the measured evidence section to docs/verification_audit.md**

Header → `<!-- Version: 0.3.0 | 2027-01-01 -->`. Add a note after the opening paragraph that the Python v0.2.0 sections below are historical evidence and the Python implementation/tooling was removed in Plan 3 (final section). Append the section below; record the measured T3 code-state commit (`git rev-parse --short HEAD` at Step 3 before this docs commit), plan commit (`git log --format=%h -1 --grep '^Add Plan 3'`), commit count and list from `git log --oneline` since the plan commit, PNG size/pixel dimensions, and exported binary byte size from Step 3:

```markdown
## Godot Python removal (Plan 3)

Measured 2027-01-01 at Plan 3 closeout on branch `godot-plan3` (code state at
the T3 commit; T4 adds this evidence section only) (Godot 4.8-stable headless).
Plan 3 implements spec phase 6 on top of `476b173` (`main`, Plan 2 PR #6
merged 2027-01-01; includes `f9cd9b3` export-scan fix). The Python oracle
(`src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`), cross-engine parity
scripts (`golden/parity/`) and the Python CI job were removed; CI is
Godot-only; game version is 0.3.0. Golden scripts, `golden/hashes.json`,
content (48 JSON files) and frozen fixtures are byte-identical to `476b173`.

### Commit range

Base `476b173` (`main`, Plan 2 PR #6 merged); plan commit is the `Add Plan 3`
commit; tasks T1–T3 precede the measured code state and T4 adds this evidence
section. Record the concrete hashes from `git log --oneline` since the plan
commit in this section.

### Measured command results

- Full Godot suite (`--headless --path godot -s res://tests/harness/run_tests.gd`):
  `55 files, 383 passed, 0 failures`, exit 0, zero `SCRIPT ERROR`, zero leaks
  (from `/tmp/opencode/plan3_full.log`).
- Frozen truth: `git diff --exit-code 476b173..HEAD -- golden/hashes.json
  golden/golden_*.txt golden/advanced_training.txt godot/tests/fixtures
  godot/content` exit 0; four golden campaigns ×3 and `advanced_training`
  passed in the suite; `test_campaigns_gd` `1 files, 5 passed, 0 failures`.
- Headless smoke: exit 0, zero `SCRIPT ERROR`.
- xvfb screenshot smoke: exit 0, PNG with the size/pixel dimensions measured
  in Step 3 (benign V-Sync warning).
- Linux export (`--export-release "Linux" build/linux/cradle.x86_64`) exit 0;
  packaged `build/linux/cradle.x86_64 --headless -- --smoke --seed 7` exit 0,
  zero `SCRIPT ERROR`; exported binary has the byte size measured in Step 3.
- CI workflow: `.github/workflows/verify.yml` has only `godot-verify`
  (`ubuntu-latest`, `timeout-minutes: 30`, `--import`, `SCRIPT ERROR` guard,
  headless smoke, xvfb screenshot, export templates, `--export-release
  "Linux"`, packaged smoke); no `setup-python`, `pytest`, `pyinstaller`,
  `cradle-content-check`, `tools/parity.py` or Python `verify` matrix.
  `test_packaging.gd` `1 files, 6 passed, 0 failures`.
- Version: `project.godot` `config/version="0.3.0"` and
  `engine.gd::PACKAGE_VERSION="0.3.0"`; new save/config echo stamps `0.3.0`;
  frozen `python_save.json` remains historical `0.2.0` and loads/byte-matches
  unchanged (`test_saveio` `1 files, 20 passed, 0 failures`).
- Sim purity/contracts unchanged: `test_audits` green; four autoloads intact;
  no `godot/sim/**` edits except `engine.gd` version constant; no
  content/rule/save-schema changes.
- FR map: 95 rows, Godot links only, enforced by `test_fr_coverage`
  (`1 files, 2 passed, 0 failures`).

Remote CI status for the Plan 3 PR is not claimed here unless observed on
GitHub; local measurements above are the closeout evidence.
```

Fill in the concrete hashes, commit list, PNG dimensions/size and binary bytes from Step 3; leave no generic placeholders in the committed audit. Run `--filter test_fr_coverage` and `--filter test_audits` after docs edits (`1 files, 2 passed` and `1 files, 3 passed`, exit 0).

- [ ] **Step 5: Commit**

```sh
git add README.md docs/roadmap.md docs/fr_coverage.md docs/verification_audit.md docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md NEXT.md
git commit -m "Plan 3 T4: final verification and Python-removal closeout"
```

---

## Self-review notes (author)

- **Spec coverage:** §9 phase 6 gate maps to T1 (delete `src/`, `tests/`, `tools/`, `deploy/`, `pyproject.toml`, retire parity inputs), T2 (oracle CI retired, Godot-only workflow), T3 (version 0.3.0), T4 (golden hashes unchanged via diff + campaigns, packaged Linux smoke, final verification + docs evidence). GD-3/ADR-P10 realised; §8 parity workflow retired; frozen golden fixtures preserved; FR map preserved; sim purity preserved; all 95 FR rows remain Godot-linked.
- **Type/name consistency:** `_repo_root()`, `_workflow_text()`, `_job_block()`, `test_python_oracle_removed()`, `test_verify_workflow_gates()`, `test_project_declares_main_scene()`, `PACKAGE_VERSION`, `config/version`, `config_echo.version` match the existing symbols in `godot/tests/test_packaging.gd` and `godot/sim/engine.gd`. Expected counts: baseline 55 files/382 passed + 1 new test method in `test_packaging.gd` = 55 files/383 passed; `test_packaging` 6 methods, `test_journey_harness` 8, `test_saveio` 20, `test_campaigns_gd` 5, `test_fr_coverage` 2, `test_audits` 3.
- **No placeholders:** every deletion set, exact test code, exact workflow YAML, exact version edits, doc replacement text, verification commands and expected outcomes are specified. The only runtime-filled values are actual commit hashes/sizes in the Task 4 audit section, explicitly taken from measured Step 3 output.
- **Guardrails checked:** no edits to golden/content/fixtures; no `godot/tests`/`godot/tools` deletion mistakes; historical provenance comments untouched; Plan 2 PR #6 merge (`476b173`) and CI green recorded; local Linux export template download is a one-time 1.35 GB Godot release asset with cleanup, and failure blocks phase 6 evidence rather than faking green.

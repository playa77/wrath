# Godot Rewrite — Plan 1 of 3: Engine Parity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superagent:subagent-driven-development (recommended) or superagent:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the Godot 4.8 headless simulation that dispatches the identical command vocabulary over the identical content pack and reproduces the committed golden RNG + event-stream hashes, with the Python engine running alongside as parity oracle.

**Architecture:** The Python engine's 25 modules port to plain GDScript classes (no scene tree) under `godot/sim/`, orchestrated by a `CradleEngine` core with a verb→handler dispatch table and per-command transactional rollback. Determinism is guaranteed by a bit-exact CPython MT19937 port, a Python-compatible canonical JSON serializer, and porting conventions for Python division/rounding/sort semantics. A custom headless test runner (zero third-party addons) replays the Python suite's tests plus a line-diff parity driver that runs the same journey scripts through both engines.

**Tech Stack:** Godot 4.8 (GDScript only, headless `--script` mode), Python 3.12 + tcod (oracle, unchanged), JSON content pack (relocated, shared), GitHub Actions (Linux) for CI.

**Spec:** `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md` — the plan argues from the spec; read §4 (architecture), §4.5–4.6 (determinism kernel + porting conventions), §8 (testing), §9 (phases 0–3). Plans 2 (presentation/platform, spec phases 4–5) and 3 (Python removal, phase 6) are written after this plan lands.

## Global Constraints (apply to every task)

- **Godot 4.8**; GDScript only; **zero third-party addons/plugins**.
- **Python oracle pinned**: Python 3.12 (`pip install -e '.[dev]'` in `.venv`); the Python suite must stay green in CI throughout this plan.
- **Sim purity**: nothing under `godot/sim/` may `extends Node` (or any node/resource type), reference the scene tree, autoloads, `Input`, `Engine`, `Time`, or scene resources. `godot/platform/` may use `FileAccess`/`DirAccess`/`OS` for I/O only. Enforced by a source-scan test (Task 10).
- **No autoloads in this plan**: services are plain classes constructed by the harness (`CradleEngine`, `ContentLoad`, `SaveIO`, `Paths`). Autoload shells are Plan 2 (scene-tree) work.
- **Names preserved verbatim**: verbs, event kinds, director names, function names (snake_case), state-dict keys, and content JSON keys are copied exactly from the Python source. Renaming anything breaks parity.
- **Porting conventions (spec §4.6)**: `PyCompat.py_div` / `PyCompat.py_floor_div` for Python `/` (true) and `//` (floor) semantics; `PyCompat.banker_round` for Python `round()`; `PyCompat.cmp_tuples` for tuple-key sorting; raw int `/` in `godot/sim/` is a defect (audit test, Task 10).
- **Script resolution (as-built ruling from Task 1)**: Godot headless `-s` runs on fresh trees (no `.godot/` editor cache — CI and fresh clones) cannot resolve `class_name` globals. Therefore: test files extend the base by path — `extends "res://tests/harness/base_test.gd"` — and **every cross-file class reference uses `const <Name> := preload("res://<path>.gd")`** (including references between sim scripts, e.g. `rng.gd` holds `const Mt19937 := preload("res://sim/mt19937.gd")`). `class_name` declarations may exist but are never load-bearing for resolution. The bare runner invocation contract is fixed; no `--import` step anywhere.
- **Version headers**: new files carry `# Version: 0.2.0 | <change date>` per the repo's roadmap convention (GDScript uses `#`, `project.godot` uses `;`).
- **Content files are moved, never modified** (Task 2 relocation only). `golden/hashes.json` is a **fixed anchor — never regenerate or edit it**.
- **Test policy** (Doc 2 §12a): no GameState-injection fixtures; all domain setup flows through dispatched commands. Fresh isolated home + seed 7 per test.
- **Event payloads** contain only ASCII strings, ints, bools, lists, dicts — no floats, no non-ASCII (audit test, Task 27).
- **Directors access state via `e.s`** (engine reference), never a captured Dictionary — rollback reassigns the state dict.
- **Commits**: short imperative one-liners matching repo history ("Port combat resolution to GDScript"). One commit per task (or per green step where noted).
- **CI**: Linux only for Godot jobs in this plan (spec ADR-P9). The existing 3-OS Python matrix stays untouched.
- **Worktrees**: execute waves per the Task Order table; per-task worktrees under `.worktrees/godot-parity/tN` on branch `godot-parity/tN`, merged locally after review (session policy).

## Task Order & Dependencies

| Wave | Tasks | Parallel? | Shared-file / dependency notes |
|---|---|---|---|
| 1 | T1 | — | Scaffold + CI |
| 2 | T2 | — | Relocation (Python edits; everything later reads the moved files) |
| 3 | T3, T5, T6, T8 | parallel | Disjoint: `godot/platform/contentload.gd`+`tools/gen_content_order.py` vs `godot/sim/py_compat.gd` vs `godot/sim/mt19937.gd`+`tools/gen_rng_fixtures.py` vs `godot/sim/py_json.gd`+`tools/gen_json_fixtures.py` |
| 4 | T4, T7 | parallel | T4 needs T3 (loader); T7 needs T6 (Mt19937); disjoint files |
| 5 | T9 | — | Foundations (errors/events/types/support) |
| 6 | T10 | — | State + commands + engine core (needs T5–T9) |
| 7 | T11 | — | Persistence + saveio (needs T10) |
| 8 | T12 | — | Journey + sim_cli + parity driver (needs T11) |
| 9 | T13 | — | creation (first dispatchable verbs; parity script 13) |
| 10 | T14 | — | roster (tests dispatch chr.add → needs T13) |
| 11 | T15 | — | training (needs roster) |
| 12 | T16, T17 | parallel | credit / body — disjoint files, tests use only prior verbs |
| 13 | T18, T19 | parallel | timekeep + infirmary (needs T15 training, T17 body) ∥ outfitter (needs T16 credit) — disjoint files |
| 14 | T20 | — | trail + encounters (needs T17, T18; first fight-capable loop is T21) |
| 15 | T21 | — | combat (needs T20 to trigger fights) |
| 16 | T22 | — | feats (needs T21) |
| 17 | T23 | — | sites (needs T20 walk, T21 set fights) |
| 18 | T24 | — | scripts (needs T23) |
| 19 | T25 | — | quests (needs T23+T24) |
| 20 | T26 | — | tribunal |
| 21 | T27 | — | Integration + golden gate + audits + perf |
| 22 | T28 | — | Closeout (verification audit, docs) |

Wave members have disjoint `Files:` blocks (verified above); the executor dispatches each wave in parallel per session policy. All "—" rows are strictly serial: each depends on the previous task's runtime surface (its verbs are the test entry points for the next).

---

### Task 1: Godot project scaffold, headless test runner, CI job

**Files:**
- Create: `godot/project.godot`
- Create: `godot/.gitignore`
- Create: `godot/tests/harness/base_test.gd`
- Create: `godot/tests/harness/run_tests.gd`
- Create: `godot/tests/test_sanity.gd`
- Modify: `.gitattributes` (add `godot/**` text handling if not already covered)
- Modify: `.github/workflows/verify.yml` (add `godot-verify` job)

**Interfaces:**
- Produces: the runner invocation used by every later task: `godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter <substring>` (omit `--filter` to run all). Test classes extend `BaseTest` (below). CI job name `godot-verify` runs on `ubuntu-latest`.

**Verify:** `godot --headless --path godot -s res://tests/harness/run_tests.gd` exits 0 with `1 file, 1 test, 0 failures`.

- [ ] **Step 1: Create `godot/project.godot`**

```ini
; Engine configuration file.
config_version=5

[application]
config/name="The Cradle Plateau: The Wrath of Doctor Voss"
config/features=PackedStringArray("4.8")

[rendering]
renderer/rendering_method="gl_compatibility"
```

- [ ] **Step 2: Create `godot/.gitignore`**

```gitignore
# Godot 4 generated files
.godot/
*.translation
export_presets.cfg.orig
builds/
```

- [ ] **Step 3: Write the test base class `godot/tests/harness/base_test.gd`**

```gdscript
## Base class for all headless tests. The runner instantiates the script,
## sets .t (the assert helper / runner instance), then calls each test_* method.
extends RefCounted
class_name BaseTest

var t  ## the runner instance; provides eq/true/null/fail assert methods
```

- [ ] **Step 4: Write the assert helper + runner `godot/tests/harness/run_tests.gd`**

```gdscript
## Headless test runner: godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter <sub>
## Discovers res://tests/**/test_*.gd (excluding harness/), runs each test_*
## method, prints one line per failure, exits 1 on any failure.
extends SceneTree

var failures: Array = []
var current := ""
var passed := 0

func tree() -> SceneTree:
	return self

# --- assert helpers (methods used via t) -------------------------------
func eq(got, want, note := "") -> void:
	if typeof(got) != typeof(want) or got != want:
		fail("expected %s, got %s%s" % [str(want), str(got), _n(note)])

func is_true(cond: bool, note := "") -> void:
	if not cond:
		fail("expected true%s" % _n(note))

func is_null(v, note := "") -> void:
	if v != null:
		fail("expected null, got %s%s" % [str(v), _n(note)])

func _n(note: String) -> String:
	return (" — " + note) if note != "" else ""

func fail(msg: String) -> void:
	failures.append("%s: %s" % [current, msg])

func begin(name: String) -> void:
	current = name

func end() -> void:
	passed += 1

# --- runner ------------------------------------------------------------
func _init() -> void:
	var filter := ""
	var args := OS.get_cmdline_args()
	var i := 0
	while i < args.size():
		if args[i] == "--filter" and i + 1 < args.size():
			filter = args[i + 1]
		i += 1
	var files := _collect("res://tests")
	var file_count := 0
	for f in files:
		if filter != "" and not f.contains(filter):
			continue
		file_count += 1
		var script: GDScript = load(f)
		var instance: BaseTest = script.new()
		instance.t = self
		for method in instance.get_method_list():
			if method.name.begins_with("test_"):
				begin("%s:%s" % [f.get_file(), method.name])
				instance.callv(method.name, [])
				end()
	var line := "%d files, %d passed, %d failures" % [file_count, passed, failures.size()]
	print(line)
	for f in failures:
		print("FAIL " + f)
	quit(1 if failures.size() > 0 else 0)

func _collect(path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := path + "/" + name
		if dir.current_is_dir():
			if name != "harness" and not name.begins_with("."):
				out.append_array(_collect(full))
		elif name.begins_with("test_") and name.ends_with(".gd"):
			out.append(full)
		name = dir.get_next()
	dir.list_dir_end()
	return out
```

Note: `t` (the runner) doubles as the assert object; test methods take no argument and use the closure-free pattern below.

- [ ] **Step 5: Write the sanity test `godot/tests/test_sanity.gd`**

```gdscript
extends "res://tests/harness/base_test.gd"

func test_runner_works() -> void:
	t.eq(1 + 1, 2, "arithmetic")
	t.is_true(true, "truth")
```

(As built — the runner sets `t` before calling each `test_*` method; every later test file follows this exact pattern. Task 1's engine probes proved the brief's original `extends BaseTest` form cannot resolve in fresh headless `-s` runs; the Global Constraints "Script resolution" rule is binding for all later snippets.)

- [ ] **Step 6: Run it locally**

Run: `godot --headless --path godot -s res://tests/harness/run_tests.gd`
Expected: `1 files, 1 passed, 0 failures`, exit 0.

- [ ] **Step 7: Add the CI job to `.github/workflows/verify.yml`**

```yaml
  godot-verify:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Godot 4.8
        run: |
          curl -L -o godot.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
          unzip godot.zip
          chmod +x Godot_v4.8-stable_linux.x86_64
          ./Godot_v4.8-stable_linux.x86_64 --version
      - name: Headless test suite
        run: ./Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd
```

If the release asset name differs at execution time, find the exact `4.8-stable` linux x86_64 asset on the Godot GitHub releases page and pin that URL; do not substitute a different version.

- [ ] **Step 8: Verify and commit**

Run: `godot --headless --path godot -s res://tests/harness/run_tests.gd` — green.
```bash
git add godot/ .gitattributes .github/workflows/verify.yml
git commit -m "Add Godot 4.8 scaffold and headless test runner"
```

---

### Task 2: Relocate content and golden data (shared, single copy)

**Files:**
- Move: `src/cradle/content/**` → `godot/content/**` (git mv, no content edits)
- Move: `tests/golden/**` → `golden/**` (git mv)
- Modify: `src/cradle/platform/config.py` (content path resolution)
- Modify: `src/cradle/platform/contentload.py` (`check_main` default content path)
- Modify: `tests/test_campaigns.py` (golden path)
- Modify: `tests/test_content_pack.py` (audit ROOT paths)
- Modify: `tools/build_campaigns.py` (golden path, if it references `tests/golden`)
- Modify: `tools/build_content.py` (`OUT` path — without it the reproducibility test runs against a dead path)
- Modify: `tests/traces/test_all_feats.py`, `tests/traces/test_quest_gates.py` (golden path `parents` fix)
- Modify: `deploy/pyinstaller.spec` (content datas path)
- Modify: `pyproject.toml` (remove in-package content globs)
- Modify: `README.md` (verify-command paths)

**Interfaces:**
- Produces: `godot/content/` is the single canonical content location; `golden/` holds `hashes.json` + the five `.txt` scripts. `resolve_paths()` returns a `Paths` whose `content` is `<repo>/godot/content` (repo-checkout layout; frozen bundles resolve content under `sys._MEIPASS/godot/content`). Later Godot tasks load content via `res://content/**` (same files).

**Verify:** `cradle-content-check` passes and `python -m pytest -x -q` (full Python suite) is green.

- [ ] **Step 1: Move the directories**

```bash
mkdir -p godot
git mv src/cradle/content godot/content
mkdir -p golden
git mv tests/golden golden
```

- [ ] **Step 2: Point the Python loader at the new location**

In `src/cradle/platform/config.py`, change the default content path to the repo-root-relative layout: content = `Path(__file__).resolve().parents[3] / "godot" / "content"` (parents: platform → cradle → src → repo). Preserve the `CRADLE_HOME` behavior for user data. Read the whole file first; keep `Paths` a frozen dataclass with the same fields. Note: when `sys.frozen` is true, content resolves to `sys._MEIPASS/godot/content` per the Step 3 amendment.

- [ ] **Step 3: Update the remaining references**

- `tests/test_campaigns.py`: golden script/hash paths `tests/golden/...` → `golden/...` (read the file, update every occurrence).
- `tools/build_campaigns.py`: same treatment.
- `deploy/pyinstaller.spec`: content datas source from `godot/content` (repo root) and the datas **destination** `'godot/content'`, landing data at `<bundle>/_internal/godot/content`. Amended 2026-12-31: the previously controller-ratified `'../godot/content'` destination is rejected by PyInstaller 6.22 ("DEST_DIR must not point outside of application's top-level directory!"); frozen `resolve_paths()` now resolves via `sys._MEIPASS` (`<bundle>/_internal`) so bundle layout and runtime resolution agree.
- `pyproject.toml`: `[tool.setuptools.package-data]` — remove the `content/**/*.json` and `content/*.txt` globs (content is no longer inside the package); keep assets globs.

- [ ] **Step 4: Verify Python suite green**

Run: `. .venv/bin/activate && cradle-content-check && python -m pytest -x -q`
Expected: content check passes; all tests pass (goldens replay from the new location and hashes still match — they must, the files are identical).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "Relocate content pack and golden data to shared locations"
```

---

### Task 3: Content loader port with order parity

**Files:**
- Create: `godot/platform/contentload.gd`
- Create: `tools/gen_content_order.py`
- Create: `godot/tests/test_contentload.gd`
- Test fixture: `godot/tests/fixtures/content_order.json` (generated)

**Interfaces:**
- Consumes: `godot/content/**` (48 JSON files), Task 1's runner.
- Produces: `class_name ContentLoad` in `godot/platform/contentload.gd` with `static func load_all(content_dir: String) -> Dictionary` returning the same structure as Python `load_all(paths.content)`: keys `"<group>/<filename>"` (e.g. `"registries/rules.json"`), values `{registry, schema_version, rows}`. Envelope rule: every file must be `{registry: str, schema_version: 1, rows: Array}`; duplicate registry ids across files are rejected (read `src/cradle/platform/contentload.py` for the exact rules and the load order: group order registries → world → scripts → text → presentation, then path-sorted within group — replicate exactly; iteration order feeds shop stock and ending-item lists).
- Also produces: `golden/parity/` directory (empty, for later tasks) — create with a `.gitkeep`.

**Verify:** `godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter contentload` — green, and the order fixture matches Python exactly.

- [ ] **Step 1: Generate the order fixture from the oracle**

Write `tools/gen_content_order.py` (run with the repo venv):

```python
"""Emit the oracle's content-load iteration order for Godot parity tests."""
import json
from pathlib import Path
from cradle.platform.contentload import load_all

regs = load_all(Path(__file__).resolve().parents[1] / "godot" / "content")
out = {
    "file_order": list(regs.keys()),
    "registry_orders": {
        key: [row.get("id") for row in value["rows"]]
        for key, value in regs.items()
    },
}
dest = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "content_order.json"
dest.write_text(json.dumps(out, indent=1, sort_keys=True) + "\n", encoding="utf-8")
print(f"wrote {dest} ({len(out['file_order'])} files)")
```

Run: `. .venv/bin/activate && python tools/gen_content_order.py` then commit the fixture.

- [ ] **Step 2: Write the failing test `godot/tests/test_contentload.gd`**

```gdscript
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")

const FIXTURE := "res://tests/fixtures/content_order.json"

func test_load_all_matches_oracle_order() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var regs := ContentLoad.load_all("res://content")
	t.eq(regs.keys(), fixture["file_order"].map(func(k): return String(k)), "file order parity")
	for key in fixture["file_order"]:
		var want: Array = fixture["registry_orders"][key]
		var rows: Array = regs[key]["rows"]
		t.eq(rows.map(func(r): return r.get("id")), want, "row order %s" % key)

func test_envelope_validation() -> void:
	var regs := ContentLoad.load_all("res://content")
	t.eq(regs.size(), 48, "48 registries")
	t.eq(regs["registries/rules.json"]["schema_version"], 1, "schema version")
	# Duplicate-id / malformed-file rejection tests: build a temp dir with a
	# bad file via DirAccess in user://tmp and assert the loader errors.
	# (Port the exact error strings from contentload.py's raise sites.)
```

- [ ] **Step 3: Run to verify it fails** — `godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter contentload` → FAIL (ContentLoad missing).

- [ ] **Step 4: Port `contentload.gd`**

Read `src/cradle/platform/contentload.py` fully; port `load_all` + envelope/duplicate validation + `lint_strings` (string blocklist lint) + `check_main` (as a `static func check(content_dir) -> bool` used later by CI/test). Use `FileAccess.get_file_as_string` + `JSON.parse_string`. Dictionary insertion order in GDScript matches call order — build keys in the identical group/path order. No content mutation: return nested structures as parsed (thaw/`duplicate` happens engine-side, ported later with `state.gd`).

- [ ] **Step 5: Run to verify it passes** — same command, green.

- [ ] **Step 6: Commit**

```bash
git add godot/ tools/gen_content_order.py
git commit -m "Port content loader with oracle-locked load order"
```

---

### Task 4: Content audit port

**Files:**
- Create: `godot/platform/contentaudit.gd`
- Create: `godot/tests/test_content_pack.gd`

**Interfaces:**
- Consumes: `ContentLoad.load_all` (Task 3).
- Produces: `class_name ContentAudit` with `static func audit(regs: Dictionary) -> Array[String]` returning a list of violation strings (empty = clean) — port of `src/cradle/platform/contentaudit.py`: exact row counts (15/6/101/20/20/41/58/78/17/112/15, 182 unique items), cross-refs (menaces→feats/symbols, menus→verbs, script items→items), fixed map dimensions, BFS reachability of every script square.

**Verify:** `godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter content_pack` — green, including a seeded-corruption negative test.

- [ ] **Step 1: Write the failing test** — `godot/tests/test_content_pack.gd`: audit of `ContentLoad.load_all("res://content")` returns `[]`; then clone the regs Dictionary, corrupt one count (drop a row from menaces), re-run audit, assert a non-empty violation mentioning menaces.
- [ ] **Step 2: Run to verify it fails** (ContentAudit missing).
- [ ] **Step 3: Port `contentaudit.gd`** — read `src/cradle/platform/contentaudit.py` fully; port every check verbatim (numbers included). BFS uses an Array-as-queue (port `collections.deque` semantics — same algorithm).
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "Port content audit with corruption checks"`

---

### Task 5: Python-semantics compatibility helpers

**Files:**
- Create: `godot/sim/py_compat.gd`
- Create: `godot/tests/test_py_compat.gd`

**Interfaces:**
- Produces: `class_name PyCompat` (all static):
  - `py_div(a: int, b: int) -> float` — Python true division (`float(a) / float(b)`).
  - `py_floor_div(a: int, b: int) -> int` — Python floor division (rounds toward −∞; GDScript `/` truncates toward 0 — must differ on negatives).
  - `banker_round(x: float) -> int` — Python `round()`: ties (exactly .5) go to the even neighbor.
  - `cmp_tuples(a: Array, b: Array) -> bool` — Python tuple `<` lexicographic less-than, for `sort_custom` (compare element-wise; ints/strings compare naturally; assume same-type elements at each index).
  - `parse_dice(spec: String) -> Array` — `"3d6"` → `[3, 6]`; raises-format error string on malformed input (return `["ERR", spec]` sentinel or push_error — port what `re`-based parsing in the engine actually accepts; read `src/cradle/engine/` usages first with `grep -rn "1d\|parse.*dice\|dice(" src/cradle/engine | head`).
  - `bit_length(n: int) -> int` — Python `int.bit_length()` (0 → 0).

**Verify:** `-- --filter py_compat` green, including all negative/边界 cases below.

- [ ] **Step 1: Write the failing test** with these exact cases (write the full file):

```gdscript
extends "res://tests/harness/base_test.gd"

const PyCompat := preload("res://sim/py_compat.gd")

func test_floor_div() -> void:
	t.eq(PyCompat.py_floor_div(7, 2), 3, "positive")
	t.eq(PyCompat.py_floor_div(-7, 2), -4, "negative numerator (Python floors)")
	t.eq(PyCompat.py_floor_div(7, -2), -4, "negative denominator")
	t.eq(PyCompat.py_floor_div(-7, -2), 3, "both negative")
	t.eq(PyCompat.py_floor_div(0, 5), 0, "zero")

func test_banker_round() -> void:
	t.eq(PyCompat.banker_round(2.5), 2, "tie to even (down)")
	t.eq(PyCompat.banker_round(3.5), 4, "tie to even (up)")
	t.eq(PyCompat.banker_round(-2.5), -2, "negative tie")
	t.eq(PyCompat.banker_round(2.4), 2, "below tie")
	t.eq(PyCompat.banker_round(2.6), 3, "above tie")
	t.eq(PyCompat.banker_round(-2.6), -3, "negative below tie")

func test_true_division() -> void:
	t.eq(PyCompat.py_div(1, 3), 1.0 / 3.0, "float semantics")
	t.eq(PyCompat.py_div(7, 2), 3.5, "non-truncating")

func test_tuple_compare() -> void:
	t.is_true(PyCompat.cmp_tuples([1, "a"], [1, "b"]), "second element decides")
	t.is_true(PyCompat.cmp_tuples([0, "z"], [1, "a"]), "first element decides")
	t.is_true(not PyCompat.cmp_tuples([1, "a"], [1, "a"]), "equal is not less")
	t.is_true(PyCompat.cmp_tuples([1], [1, 0]), "prefix is less")

func test_bit_length() -> void:
	t.eq(PyCompat.bit_length(0), 0)
	t.eq(PyCompat.bit_length(1), 1)
	t.eq(PyCompat.bit_length(100), 7)
	t.eq(PyCompat.bit_length(4294967295), 32)

func test_parse_dice() -> void:
	t.eq(PyCompat.parse_dice("1d3"), [1, 3])
	t.eq(PyCompat.parse_dice("2d10"), [2, 10])
```

- [ ] **Step 2: Run to verify it fails.**
- [ ] **Step 3: Implement `py_compat.gd`** — `banker_round`: `var f := floorf(x); var d := x - f; if d > 0.5: return int(f) + 1; if d < 0.5: return int(f); return int(f) if (int(f) % 2 == 0) else int(f) + 1` (verify −2.5 → −2 by the test). `py_floor_div`: divide, then decrement when signs differ and remainder ≠ 0.
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "Add Python-semantics compatibility helpers"`

---

### Task 6: Bit-exact CPython MT19937 port

**Files:**
- Create: `godot/sim/mt19937.gd`
- Create: `tools/gen_rng_fixtures.py`
- Create: `godot/tests/test_mt19937.gd`
- Test fixture: `godot/tests/fixtures/rng_vectors.json` (generated)

**Interfaces:**
- Produces: `class_name Mt19937 extends RefCounted`:
  - `func _init(seed: int)` — CPython `random.seed(int)` semantics: key words = absolute value split into 32-bit little-endian words; empty (seed 0) → `[0]`; then `init_by_array`.
  - `func genrand_int32() -> int` — tempered MT19937 word.
  - `func getrandbits(k: int) -> int` — for `1 <= k <= 32`: `genrand_int32() >> (32 - k)` (k = 32 → full word). k outside range → error.
  - `func _randbelow(n: int) -> int` — `k = bit_length(n)`; loop `r = getrandbits(k)` until `r < n`.
  - `func randint(a: int, b: int) -> int` — `a + _randbelow(b - a + 1)`.
  - `func randrange(n: int) -> int` — `_randbelow(n)`.
  - `func getstate() -> Array` — `[624 words..., index]` (625 ints; index 0..624).
  - `func setstate(state: Array) -> void`.

**Verify:** `-- --filter mt19937` green — every generated vector matches CPython exactly.

- [ ] **Step 1: Write the fixture generator `tools/gen_rng_fixtures.py`**

```python
"""Generate CPython 3.12 random.Random vectors for the GDScript MT19937 port."""
import json
import random
from pathlib import Path

SEEDS = [7, 1, 2, 0, 123456789, 4294967295, 2**31 - 1, 2**63 - 5]

def seq(rnd, fn, n):
    return [fn() for _ in range(n)]

cases = []
for seed in SEEDS:
    r = random.Random(seed)
    cases.append({
        "seed": seed,
        "d100": seq(r, lambda: r.randint(1, 100), 250),
        "randint_1_3": seq(r, lambda: r.randint(1, 3), 250),
        "randint_1_6": seq(r, lambda: r.randint(1, 6), 250),
        "randrange_1": seq(r, lambda: r.randrange(1), 50),
        "randrange_16": seq(r, lambda: r.randrange(16), 250),
        "randrange_17": seq(r, lambda: r.randrange(17), 250),
        "randrange_32": seq(r, lambda: r.randrange(32), 250),
        "randrange_100": seq(r, lambda: r.randrange(100), 250),
        "getrandbits_1": seq(r, lambda: r.getrandbits(1), 100),
        "getrandbits_7": seq(r, lambda: r.getrandbits(7), 100),
        "getrandbits_32": seq(r, lambda: r.getrandbits(32), 100),
        "state_mid": None,  # filled below
    })
    st = r.getstate()
    cases[-1]["state_mid"] = {"version": st[0], "internal": list(st[1]), "gauss": st[2]}
    # continue-after-restore sequence
    cases[-1]["after_setstate"] = seq(r, lambda: r.randint(1, 100), 50)

dest = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "rng_vectors.json"
dest.write_text(json.dumps({"cases": cases}) + "\n", encoding="utf-8")
print(f"wrote {dest}")
```

Run with the repo venv (Python 3.12 — the oracle version). Commit the fixture. The rejection-loop edges are covered by randrange 16/17/32/100 (bit_length 5/5/6/7 with rejects) and randrange_1.

- [ ] **Step 2: Write the failing test `godot/tests/test_mt19937.gd`**

```gdscript
extends "res://tests/harness/base_test.gd"

const Mt19937 := preload("res://sim/mt19937.gd")

const FIXTURE := "res://tests/fixtures/rng_vectors.json"

func test_vectors_match_cpython() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	for case in data["cases"]:
		var mt := Mt19937.new(int(case["seed"]))
		for key in ["d100", "randint_1_3", "randint_1_6", "randrange_1",
				"randrange_16", "randrange_17", "randrange_32", "randrange_100",
				"getrandbits_1", "getrandbits_7", "getrandbits_32"]:
			for want in case[key]:
				var got: int
				match key:
					"d100": got = mt.randint(1, 100)
					"randint_1_3": got = mt.randint(1, 3)
					"randint_1_6": got = mt.randint(1, 6)
					"randrange_1": got = mt.randrange(1)
					"randrange_16": got = mt.randrange(16)
					"randrange_17": got = mt.randrange(17)
					"randrange_32": got = mt.randrange(32)
					"randrange_100": got = mt.randrange(100)
					"getrandbits_1": got = mt.getrandbits(1)
					"getrandbits_7": got = mt.getrandbits(7)
					"getrandbits_32": got = mt.getrandbits(32)
				t.eq(got, int(want), "seed %s key %s" % [case["seed"], key])
		# mid-state snapshot + restore continuation
		var state: Array = mt.getstate()
		var want_state: Array = case["state_mid"]["internal"]
		t.eq(state, want_state.map(func(x): return int(x)), "state snapshot seed %s" % case["seed"])
		for want in case["after_setstate"]:
			t.eq(mt.randint(1, 100), int(want), "post-snapshot continuation")
		mt.setstate(want_state.map(func(x): return int(x)))
		for want in case["after_setstate"]:
			t.eq(mt.randint(1, 100), int(want), "post-restore continuation")
```

- [ ] **Step 3: Run to verify it fails.**

- [ ] **Step 4: Implement `mt19937.gd`** — the canonical MT19937 with CPython seeding:

```gdscript
## Bit-exact port of CPython 3.12 random.Random (MT19937): seeding, draws,
## and state format. Validated against tools/gen_rng_fixtures.py vectors.
class_name Mt19937
extends RefCounted

const N := 624
const MATRIX_A := 0x9908b0df
const UPPER_MASK := 0x80000000
const LOWER_MASK := 0x7fffffff

var mt := []          # N words, each 0..2^32-1
var mti := N          # index; N means "regenerate block on next draw"

func _init(seed: int) -> void:
	for i in N:
		mt.append(0)
	var words := _seed_words(seed)
	_init_by_array(words)

static func _seed_words(seed: int) -> Array:
	var a := seed if seed >= 0 else -seed   # CPython uses abs(int)
	var words: Array = []
	while a > 0:
		words.append(a & 0xffffffff)
		a >>= 32
	if words.is_empty():
		words.append(0)
	return words

func _init_genrand(s: int) -> void:
	## CPython init_genrand: fills the whole state via the Knuth
	## multiplicative recurrence (uint32 wraparound). init_by_array always
	## calls this with 19650218 first — the mixing loops do NOT start from
	## a zeroed array. (As-built correction: the original plan transcription
	## omitted this pre-fill, setting only mt[0]; the CPython-truth vectors
	## caught it — Task 6's committed implementation is authoritative.)
	var prev: int = s
	mt[0] = prev
	for kk in range(1, N):
		prev = (1812433253 * (prev ^ (prev >> 30)) + kk) & 0xffffffff
		mt[kk] = prev

func _init_by_array(key: Array) -> void:
	var i := 1
	var j := 0
	var k := maxi(N, key.size())
	_init_genrand(19650218)
	while k > 0:
		mt[i] = ((mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) * 1664525)) + key[j] + j) & 0xffffffff
		i += 1
		j += 1
		if i >= N:
			mt[0] = mt[N - 1]
			i = 1
		if j >= key.size():
			j = 0
		k -= 1
	k = N - 1
	while k > 0:
		mt[i] = ((mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) * 1566083941)) - i) & 0xffffffff
		i += 1
		if i >= N:
			mt[0] = mt[N - 1]
			i = 1
		k -= 1
	mt[0] = 0x80000000
	mti = N

func _regenerate() -> void:
	for i in N:
		var y := (mt[i] & UPPER_MASK) | (mt[(i + 1) % N] & LOWER_MASK)
		var nxt := y >> 1
		if (y & 1) != 0:
			nxt ^= MATRIX_A
		mt[i] = mt[(i + 397) % N] ^ nxt
	mti = 0

func genrand_int32() -> int:
	if mti >= N:
		_regenerate()
	var y := mt[mti]
	mti += 1
	y ^= y >> 11
	y ^= (y << 7) & 0x9d2c5680
	y &= 0xffffffff
	y ^= (y << 15) & 0xefc60000
	y &= 0xffffffff
	y ^= y >> 18
	return y

func getrandbits(k: int) -> int:
	assert(k >= 1 and k <= 32, "getrandbits supports 1..32 in this port")
	return genrand_int32() >> (32 - k)

func _randbelow(n: int) -> int:
	assert(n >= 1)
	var k := PyCompat.bit_length(n)
	var r := getrandbits(k)
	while r >= n:
		r = getrandbits(k)
	return r

func randint(a: int, b: int) -> int:
	return a + _randbelow(b - a + 1)

func randrange(n: int) -> int:
	return _randbelow(n)

func getstate() -> Array:
	var out := mt.duplicate()
	out.append(mti)
	return out

func setstate(state: Array) -> void:
	assert(state.size() == N + 1)
	for i in N:
		mt[i] = int(state[i])
	mti = int(state[N])
```

If any vector fails, debug against the generator script — do **not** regenerate the fixture (the fixture is CPython truth).

- [ ] **Step 5: Run to verify it passes** — all seeds, all sequences, state round-trips.
- [ ] **Step 6: Commit** — `git commit -m "Port CPython MT19937 bit-exact to GDScript"`

---

### Task 7: SeededRng port (draws, log, checkpoint, replay hash)

**Files:**
- Create: `godot/sim/rng.gd`
- Create: `godot/tests/test_rng.gd`

**Interfaces:**
- Consumes: `Mt19937` (Task 6), `PyJson.sha256_hex` (Task 8 — wave 3 lands it before this task runs).
- Produces: `class_name Rng extends RefCounted` — port of `src/cradle/engine/rng.py` `SeededRng`, method-for-method (read the file; it is reproduced in the plan header of this task):

```gdscript
class_name Rng
extends RefCounted
# Fields: mt: Mt19937, log: Array (of {tick:int, caller:String, dist:String, result:int}), tick: int, caller: String
# Methods (exact semantics from src/cradle/engine/rng.py):
#   _init(seed: int) / reseed(seed: int)          — resets log, tick=0, caller="root"
#   d100() -> int                                  — randint(1,100), dist "d100"
#   dice(n: int, d: int) -> int                    — sum of n separate randint(1,d) draws,
#                                                    ONE log row, dist "nd d" formatted "%dd%d"
#   chance(pct: int) -> bool                       — ONE randint(1,100) draw, result logged as
#                                                    int(roll <= pct), dist "chance(pct)"
#   pick(seq: Array) -> Variant                    — randrange(len), logs the INDEX,
#                                                    dist "pick(len)"; errors on empty
#   checkpoint() -> Dictionary                     — {random_state: Array(625), log: Array (reference!),
#                                                    log_length: int, tick: int, caller: String}
#   rollback(cp: Dictionary) -> void               — setstate, truncate log to log_length,
#                                                    restore tick/caller (log is shared-reference
#                                                    truncation, exactly like Python)
#   state() -> Dictionary                          — {version:3, internal:[625], gauss:null,
#                                                    tick, caller, log: deep copies}
#   static validate_snapshot(d) -> Array           — [random_state, log]; same structural checks
#                                                    (625 ints, word ranges, index 0..624, gauss null,
#                                                    log row fields); error on invalid
#   restore(d: Dictionary) -> void
#   replay_hash() -> String                        — sha256 of "".join(str(result) for each log row)
```

Cross-class references inside `rng.gd` follow the Global Constraints script-resolution rule: `const Mt19937 := preload("res://sim/mt19937.gd")` and `const PyJson := preload("res://sim/py_json.gd")`; type annotations use the const, never a bare class_name.

Dist-string formats must be byte-exact (`"3d6"`, `"chance(50)"`, `"pick(17)"`) — they appear in saves and parity dumps.

**Verify:** `-- --filter rng` green, including a replay of Python-generated draw sequences (new fixture rows appended by extending `tools/gen_rng_fixtures.py` with a `SeededRng`-level case: seed 7, caller-tagged d100/dice/chance/pick sequence with expected log rows and replay hash — regenerate **only the new case** by writing a separate generator `tools/gen_rng_seeded_fixture.py` so `rng_vectors.json` stays untouched).

- [ ] **Step 1: Extend the oracle fixture** — write `tools/gen_rng_seeded_fixture.py` producing `godot/tests/fixtures/rng_seeded.json`: build `cradle.engine.rng.SeededRng(7)`; simulate 3 dispatch-like ticks (set `rng.tick`/`rng.caller` directly in the generator — this is generator code, not a game test, so direct field access is fine); interleave `d100()`, `dice(3,6)`, `chance(50)`, `pick([..."a","b","c","d"])`; dump the full `state()` (incl. log rows) and `replay_hash()`; then `checkpoint()`, draw twice, `rollback(cp)`, and dump a second sequence proving the rollback erased them. Run it, commit fixture.
- [ ] **Step 2: Write the failing test `godot/tests/test_rng.gd`** — port `tests/test_rng.py` (read it; port every test) plus the fixture case above: identical draw results, identical log rows, identical replay hash string, rollback restores both log length and state (next draws match the post-rollback oracle sequence).
- [ ] **Step 3: Run to verify it fails.**
- [ ] **Step 4: Implement `rng.gd`** per the interface above (source of truth: `src/cradle/engine/rng.py`, already fully quoted in the plan header of this task — port line-by-line).
- [ ] **Step 5: Run to verify it passes.**
- [ ] **Step 6: Commit** — `git commit -m "Port SeededRng with draw log and rollback"`

---

### Task 8: Canonical JSON serializer + sha256

**Files:**
- Create: `godot/sim/py_json.gd`
- Create: `tools/gen_json_fixtures.py`
- Create: `godot/tests/test_py_json.gd`
- Test fixture: `godot/tests/fixtures/json_canon.json` (generated)

**Interfaces:**
- Produces: `class_name PyJson` (static):
  - `dumps(v: Variant) -> String` — byte-identical to Python `json.dumps(v, sort_keys=True, separators=(",", ":"))` for payloads of ASCII strings, ints, bools, null, lists, dicts. Dict keys sort lexicographically (String `<`). Escaping: `\"`, `\\`, `\n`, `\t`, `\r`, `\b`, `\f`, other chars < 0x20 as `\u00xx` (lowercase hex); chars ≥ 0x80 → `\uxxxx` (surrogate pair for astral — but such payloads are banned by the audit, so a `push_error` + literal pass-through is acceptable there). Floats: `push_error` (banned in event payloads).
  - `sha256_hex(s: String) -> String` — `HashingContext` SHA-256, hex string (lowercase), matching `hashlib.sha256(s.encode()).hexdigest()`.
  - `event_stream_hash(stream: Array) -> String` — `sha256_hex(dumps(stream))`.

**Verify:** `-- --filter py_json` green; every fixture payload byte-identical.

- [ ] **Step 1: Write the fixture generator** — payloads covering: empty dict/list, nested dicts (sort-order stress: keys inserted unsorted), ints (0, 1, -5, big), bools, null, lists of dicts, strings with `"` `\` `\n` `\t`, consecutive and mixed; plus a **synthetic event-stream case**: an Array of event-shaped dicts (`{kind, tick, data}` with nested data, mixed kinds incl. an ERROR and a SAVE_WRITTEN with path string) hashed both ways. Expected values = `json.dumps(p, sort_keys=True, separators=(",", ":"))`, its sha256, and for the stream case `hashlib.sha256(json.dumps(stream, sort_keys=True, separators=(",", ":")).encode()).hexdigest()` — this is the spec's phase-1 synthetic event-stream hash parity gate. Write to `godot/tests/fixtures/json_canon.json` as `{"cases": [...], "stream_case": {"stream": ..., "expect_hash": "..."}}`. Run, commit.
- [ ] **Step 2: Write the failing test** — for each case: `t.eq(PyJson.dumps(c["payload"]), c["expect"])`; plus `t.eq(PyJson.sha256_hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")` (known vector); plus the synthetic stream case: `t.eq(PyJson.event_stream_hash(sc["stream"]), sc["expect_hash"])` — the phase-1 hash-parity gate.
- [ ] **Step 3: Run to verify it fails.**
- [ ] **Step 4: Implement** — hand-rolled serializer (do not use `JSON.stringify`; Godot's float handling and escaping are not Python's, and this function is the parity linchpin). Sort keys with `keys.sort()` (GDScript String sort is codepoint order — matches Python for ASCII).
- [ ] **Step 5: Run to verify it passes.**
- [ ] **Step 6: Commit** — `git commit -m "Add Python-canonical JSON serializer and sha256 helper"`

---

### Task 9: Engine foundations — errors, events, types, support

**Files:**
- Create: `godot/sim/errors.gd`
- Create: `godot/sim/events.gd`
- Create: `godot/sim/types.gd`
- Create: `godot/sim/support.gd`
- Create: `godot/tests/test_foundations.gd`

**Interfaces:**
- Produces:
  - `class_name Errors` — error *records* (not exceptions): `static func domain(verb: String, reason: String) -> Dictionary` returning `{ "__err__": "DomainError", "verb": verb, "reason": reason }`, plus `content(...)`, `save(...)`, `invariant(...)` with their `__err__` kinds. Handlers return these; the engine core converts them to a single ERROR event and rolls back.
  - `class_name Events` — port of `src/cradle/engine/events.py` constructors exactly (quoted in full in the plan header of this task; source already read): `msg(txt_id, fmt={}, tick=0)`, `menu(menu_id, ctx, slots, tick=0)`, `state(delta, tick=0)`, `map_update(cells, tick=0)`, `combat(rec, tick=0)`, `sfx_flag(name, tick=0)`, `save_written(path, tick=0)`, `ending(kind, tick=0)`, `error(err, tick=0)`, `stamp(pending, tick)`. Event shape `{kind, tick, data}`; data copies are shallow-copied like Python's (`.copy()` semantics — `duplicate(false)`).
  - `godot/sim/types.gd` — no class_name conflicts: file declares `class_name SimTypes` with const string arrays for every `Literal` enum in `src/cradle/engine/types.py` (read it fully): phases, strains, professions, skills, standings, event kinds, map ids, body areas/states, vital statuses, tactic names, feat domains/classes, terrain names, etc. — names and spellings exact. Plus DTO validators: port every `validate_*` function in types.py/persistence.py that Python drives via runtime type hints (`get_type_hints`, `__required_keys__`) — replace reflection with explicit const field lists per DTO (`const MEMBER_FIELDS := [...]`, optional vs required preserved) and hand-written checks with identical error strings.
  - `class_name Support` — port of `src/cradle/engine/support.py` (read it; 77 LOC): lookup guards, `thaw` (sort-normalize set-like lists), party helpers, `require` — exact function names/semantics.
- All four load order-independent; only `PyCompat`/`PyJson`/`Mt19937`/`Rng` dependencies allowed.

**Verify:** `-- --filter foundations` green.

- [ ] **Step 1: Read the four Python sources fully** (`errors.py`, `events.py`, `types.py`, `support.py`).
- [ ] **Step 2: Write the failing test** `godot/tests/test_foundations.gd`: port the events constructor shape assertions from `tests/test_contracts.py` (grep `def test_` tests/test_contracts.py and port the event-purity and constructor tests); test each SimTypes const against a small locked subset (e.g., `SimTypes.PHASES == ["boot","post","trail","site","encounter","combat","tribunal","demo"]` — confirm exact list/spelling from types.py before writing); test member validation accepts a minimal valid member dict (copied from a Python-generated save fixture — generate one via a tiny journey in the venv and copy the member object into the test as a const) and rejects each mutation class the Python validator rejects (missing field, bad enum, out-of-range).
- [ ] **Step 3: Run to verify it fails.**
- [ ] **Step 4: Implement the four files.**
- [ ] **Step 5: Run to verify it passes.**
- [ ] **Step 6: Commit** — `git commit -m "Port engine foundations: errors, events, types, support"`

---

### Task 10: State, command registry, engine core with transactional dispatch

**Files:**
- Create: `godot/sim/state.gd`
- Create: `godot/sim/commands.gd`
- Create: `godot/sim/engine.gd`
- Create: `godot/sim/directors/.gitkeep` (director dir scanned at runtime)
- Create: `godot/tests/test_contracts_gd.gd` (contract + purity audits)

**Interfaces:**
- Produces:
  - `class_name State` — port of `src/cradle/engine/state.py` (92 LOC; read fully): `static new_game(seed: int, rules: Dictionary) -> Dictionary` (the GameState factory — every key and default exactly as Python), invariants, `clone` (= `duplicate(true)`), `project` (read-only deep clone for presentation).
  - `class_name Commands` — the full verb registry as a const Dictionary, ported from `src/cradle/engine/commands.py` (fully quoted in this plan's header source read): `VERBS[verb] == { "phases": Array[String], "handler": "module.function" }`. Include the two phase-set amendments (`trail.perform`/`trail.use_tonic` → trail+site; `shop.*` → post+site). `static func validate(cmd: Dictionary, phase: String) -> Dictionary` — returns an error record (Errors.domain) instead of raising; same messages: `runtime_command_must_be_an_object`, `runtime_unknown_verb`, `not legal during {phase}`, `runtime_actor_must_be_a_column_index_in_1_6`, `runtime_args_must_be_an_object`.
  - `class_name CradleEngine extends RefCounted` (`godot/sim/engine.gd`) — port of `src/cradle/engine/core.py`'s `Engine` class shell + `dispatch` + the core-verb handlers (`session_new`, `session_continue`, `session_save`, `quit_to_menu`, `leave_post`, `backup_member`, `restore_member`, `new_game_erase`, `configure`, `menu_choose`, `menu_return` — read core.py fully; handlers that call not-yet-ported directors resolve dynamically and fail with `Errors.domain(verb, "runtime_module_not_ported")` until their tasks land). Two constructors: low-level `func _init(state: Dictionary, rng: Rng, data: Dictionary, sinks: Dictionary)` (mirrors the Python `Engine(...)` signature; sinks = `{save_sink, read_sink, backup_sink, restore_sink, erase_sink}` Callables) and the factory every harness/CLI uses: `static func build_engine(seed: int, home: String) -> CradleEngine` (mirrors `main.build_engine`: Paths → ContentLoad.load_all + lint → Rng(seed) → State.new_game placeholder, phase boot → sinks via SaveIO with Persistence validators).
    - `dispatch(cmd: Dictionary) -> Array` semantics (from core.py): snapshot `var pre := s.duplicate(true)`; `var cp := rng.checkpoint()`; validate envelope; on invalid → rollback (`rng.rollback(cp)`) and return `[Events.error(rec)]`; set `rng.tick = s.tick + 1`, `rng.caller = verb`; map actor column → member id; resolve handler `"module.function"`: module `core` → method on self, else director instance from `_directors[module]` (scanned from `res://sim/directors/*.gd` at construction — each director script has `const DIRECTOR_NAME := "<module>"`; missing → not-ported error record); call it; if the return contains an error record → **restore** (reassign `s = pre` — directors must access state via `e.s` only) and `rng.rollback(cp)`, return `[Events.error(...)]`; else stamp events with tick, update `menu_id`/phase, append to `event_log` (bounded 512, drop oldest), return events.
    - `var data: Dictionary` (content), `var s: Dictionary` (state), `var rng: Rng`, `var seed: int`, `func lookup(...)` — port core.py's lookup exactly (Journey depends on it).
- **Purity audit test** (this task): scan every `godot/sim/**/*.gd` source via `FileAccess`, assert none contains `extends Node`, `extends Control`, `get_tree(`, `get_node(`, `Engine.`, `Input.`, `Time.`, `SceneTree`, or `preload("res://scenes` (allow `OS.` only in `godot/platform/`). Also assert no raw int division outside `py_div`/`py_floor_div` calls: regex `[^_a-zA-Z"][a-zA-Z_0-9)\]]\s*\/\s*[a-zA-Z_0-9(]` in sim files, whitelisting comments — port this as a best-effort scan; manual review remains the real gate. (Cross-class references inside `engine.gd`/`state.gd` use `const <Name> := preload(...)` per the Global Constraints script-resolution rule.)

**Verify:** `-- --filter contracts` green (envelope errors, phase gating, actor bounds, rollback atomicity on a not-yet-ported verb, purity scan).

- [ ] **Step 1: Read `src/cradle/engine/core.py`, `state.py`, `commands.py` fully.**
- [ ] **Step 2: Write the failing contract tests** — port from `tests/test_contracts.py`: unknown verb, verb in wrong phase, actor 0/7/"x", args not dict; each returns exactly one ERROR event with the exact reason string and — critically — consumes **no** draws and leaves state untouched (compare `rng.state()` before/after and `PyJson.dumps(s)` before/after). Purity scan test as above.
- [ ] **Step 3: Run to verify it fails.**
- [ ] **Step 4: Implement the three files** per Interfaces.
- [ ] **Step 5: Run to verify it passes.**
- [ ] **Step 6: Commit** — `git commit -m "Port state, verb registry, and transactional engine core"`

---

### Task 11: Persistence and save I/O

**Files:**
- Create: `godot/sim/persistence.gd`
- Create: `godot/platform/paths.gd`
- Create: `godot/platform/saveio.gd`
- Create: `godot/tests/test_saveio.gd`

**Interfaces:**
- Consumes: `CradleEngine`, `SimTypes` validators, `Rng.state()`, `PyJson`.
- Produces:
  - `class_name Persistence` — port of `src/cradle/engine/persistence.py` (191 LOC; read fully): `snapshot(engine) -> Dictionary` (the lossless engine snapshot incl. rng state, site snapshots, int-key stringification at the JSON boundary — live state keeps int keys), `validate(doc: Dictionary, regs: Dictionary)` (envelope ≡ engine cross-check; every member re-validated), `restore(doc, ...)`.
  - `class_name Paths` — port of `src/cradle/platform/config.py` `resolve_paths`/`Paths` (repo layout: content at `<repo>/godot/content`, user data honoring `CRADLE_HOME` env override else `user://` — read config.py and map `./userdata` fallback to `user://` for Godot; document the mapping in a comment).
  - `class_name SaveIO` — port of `src/cradle/platform/saveio.py`: `write_slot`, `read_slot`, `backup_member`, `restore_member`, `erase_all`; atomic write (`.tmp` + `DirAccess.rename`); schema validation on load; filename regex guards + symlink refusal (port exactly; symlink refusal is moot under `user://` but keep the check for `CRADLE_HOME` paths). JSON output format must byte-match Python saves for equivalent state (indent 2, same key order — port `json.dumps(indent=2)` key order = insertion order, no sort).
- **Python-save loadability test**: a save written by the Python engine (generate one in the venv via a short journey + `session.save`) must load and validate in Godot, and a Godot-written save must load in Python (run a tiny Python check script in the venv as part of this task's verification — commit the generated fixture save under `godot/tests/fixtures/python_save.json`).

**Verify:** `-- --filter saveio` green + the cross-engine load check.

- [ ] **Step 1: Read `persistence.py`, `saveio.py`, `config.py` fully.** Generate the Python save fixture (venv journey: new game, muster via chr.add ×6, session.save slot 1; copy the slot file).
- [ ] **Step 2: Write the failing tests** — port `tests/test_saveio.py` fully (read it: round-trip, corruption, atomicity, backup/restore, erase) + the fixture load test + save-format byte-parity (snapshot a fixed minimal state in both engines — reuse the Python save fixture; compare Godot's re-serialization of the restored state byte-for-byte).
- [ ] **Step 3: Run to verify it fails.**
- [ ] **Step 4: Implement.**
- [ ] **Step 5: Run to verify it passes.**
- [ ] **Step 6: Commit** — `git commit -m "Port persistence and slot I/O with cross-engine save parity"`

---

### Task 12: Journey harness, sim_cli, parity driver, CI parity job

**Files:**
- Create: `godot/tests/harness/journey.gd`
- Create: `godot/tools/sim_cli.gd`
- Create: `tools/parity.py`
- Modify: `.github/workflows/verify.yml` (extend `godot-verify` or add `godot-parity` job with Python 3.12 + Godot)
- Create: `golden/parity/.gitkeep`

**Interfaces:**
- Consumes: `CradleEngine.build_engine(seed, home)` (Task 10) — Paths → ContentLoad + lint → Rng → State placeholder phase boot → SaveIO/Persistence sinks, mirroring `main.build_engine`.
- Produces:
  - `class_name Journey` (`godot/tests/harness/journey.gd`) — port of `tests/harness.py` (fully quoted in plan header source read): `do(verb, actor=null, allow_error=false, **args)` — GDScript: `do(verb: String, args: Dictionary = {}, actor = null, allow_error := false) -> Array`; `muster()` (session.new + chr.add 1..6); `settle(max_rounds=100)` (enc.flee / combat parry-assign loop via menu.return; reads `e.s` exactly like Python); `path(destination, avoid=true)` (BFS with the same blocked-set construction incl. province border rule and script-square avoidance via `e.data[doc.id + "_scripts"]`); `walk(destination, avoid=true)` (movement + settle + door_continue handling). Access engine via `e.s`, `e.rng`, `e.lookup`, `e.data` — identical surface.
  - `godot/tools/sim_cli.gd` (extends SceneTree) — port of `src/cradle/simcli.py`: args `<script> --seed N --hash --dump-events --home <dir>`; parses `verb {json}` shorthand + JSON-lines; dispatches (abort with error print on any ERROR event); **dump format** (`--dump-events`): one `PyJson.dumps(event)` per line to stdout, with `SAVE_WRITTEN` data blanked (`{}`) exactly like simcli's stream; final line `REPLAY_HASH <hex>`; with `--hash` print only the hash. Event-stream hash computed exactly as simcli: `PyJson.event_stream_hash(stream)` over all events.
  - `tools/parity.py` (Python, venv) — for each `golden/parity/*.txt`: run both engines with seed 7, dump each event stream (Python side: import `cradle.simcli.parse_script` + `cradle.main.build_engine`, replicate the dispatch loop and SAVE_WRITTEN blanking; Godot side: subprocess `godot --headless --path godot -s res://tools/sim_cli.gd -- <script> --seed 7 --dump-events --home <tmp>`), compare line-by-line, print `PARITY OK <script>` or a unified diff; exit 1 on any mismatch.
- CI: job installs Python 3.12 + `-e '.[dev]'` + Godot 4.8, runs the Godot suite then `python tools/parity.py` (over `golden/parity/*.txt` — grows in later tasks).

**Verify:** `-- --filter journey` green (machinery tests below); `python tools/parity.py` reports `no parity scripts` (or OK if any exist) without crashing; CI green.

- [ ] **Step 1: Write the failing machinery tests** (`godot/tests/test_journey_harness.gd`): Journey constructs an engine in an isolated `user://tmp-test-<rand>` home; `do("menu.choose", {"option": 999})` on boot phase returns events (menu boot options dispatch session verbs — not ported yet — so expect ERROR events allowed via `allow_error=true`; assert the ERROR reason is the not-ported/module error, proving dispatch + envelope + director-scan plumbing end-to-end); sim_cli parsing unit tests (shorthand line, JSON line, comment/blank skip, bad line error) with the parse loop factored into a static func for testability.
- [ ] **Step 2: Run to verify it fails.**
- [ ] **Step 3: Implement journey.gd, sim_cli.gd, parity.py.**
- [ ] **Step 4: Run to verify it passes; run `python tools/parity.py` (expects "no parity scripts yet").**
- [ ] **Step 5: Add the CI parity steps; commit** — `git commit -m "Add Journey harness, sim_cli, and cross-engine parity driver"`

---

### Task 13: creation director (+ first parity script)

**Files:**
- Create: `godot/sim/directors/creation.gd`
- Create: `godot/tests/traces/test_creation.gd`
- Create: `golden/parity/13_muster.txt`

**Interfaces:**
- Consumes: engine core dispatch, `Events`, `Errors`, `Rng`, content registries (`strains.json`, `professions.json`, `starting_tables.json`, `rules.json`), `Support`.
- Produces: director script `godot/sim/directors/creation.gd` with `extends RefCounted`, `const DIRECTOR_NAME := "creation"`, and the handlers the verb table routes here: `begin_recruit(e, args)`, `pick_strain(e, args)`, `pick_profession(e, args)`, `accept(e, args)`, `reject(e, args)` — plus `static starter_six(e)` called by core's `session_new` (core.py:146 — after this task, `session.new` works). Handler signature convention for ALL director tasks: `func <verb>(e: CradleEngine, args: Dictionary) -> Array` returning either an Array of events or a single error record (Dictionary) — the engine core detects the error record by `__err__`.
- Parity script convention (all director tasks): a `verb`-shorthand command script that exercises this task's verbs end-to-end; gate = `python tools/parity.py` clean for it.

**Verify:** `-- --filter creation` green; `python tools/parity.py` reports `PARITY OK golden/parity/13_muster.txt`.

- [ ] **Step 1: Read `src/cradle/engine/creation.py` (153 LOC) fully.**
- [ ] **Step 2: Write the failing tests** — port the recruit/starter-six sections of `tests/traces/test_post_domain.py` (grep its `def test_` names; port those covering creation: recruit strain/profession/accept/reject branches, starter six composition incl. the Crag-Folk scout, attribute caps, starting kit per D08). Worked pattern for every director test file:

```gdscript
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")

func test_recruit_accept_adds_member() -> void:
	var home := "user://test-creation-%d" % (Time.get_ticks_msec() if false else randi() % 100000)
	var j := Journey.new(home)
	j.do("session.new")
	var before: int = j.e.s["roster"].size()
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"profession": "white_hunter"})
	j.do("chr.accept", {"name": "Test Hunter"})
	t.eq(j.e.s["roster"].size(), before + 1, "member added")
```

(Exact verb args come from the Python source/tests — read before writing; the worked example shows the shape, not the literal args.)

- [ ] **Step 3: Run to verify it fails.**
- [ ] **Step 4: Port `creation.gd`** — line-by-line from the Python source; RNG draws in identical order (attribute rolls 3d6 per D08, age, luck, credit, kit); message/text ids via `e.data` text registries exactly as Python.
- [ ] **Step 5: Run tests green; write `golden/parity/13_muster.txt`** — session.new, chr.list, chr.add ×6, session.save 1, session.continue 1 (uses Tasks 11/12 machinery). Run `python tools/parity.py` → both engines produce identical dumps.
- [ ] **Step 6: Commit** — `git commit -m "Port creation director; first cross-engine parity script"`

---

### Task 14: roster director

**Files:**
- Create: `godot/sim/directors/roster.gd`
- Create: `godot/tests/traces/test_roster.gd`
- Create: `golden/parity/14_roster.txt`

**Interfaces:**
- Consumes: Task 13 (chr.add needs roster anyway — roster implements it).
- Produces: director `roster` with `list_members`, `purge`, `add_to_expedition`, `drop`, `rename`, `designate_automaton`, `inspect` (verb table routes `chr.list/purge/add/drop/rename/designate_auto` and `post.inspect` here; handler names after the dot in the table).

**Verify:** `-- --filter roster` green; `PARITY OK golden/parity/14_roster.txt`.

- [ ] **Step 1: Read `src/cradle/engine/roster.py` (67 LOC).**
- [ ] **Step 2: Failing tests** — port the roster sections of `test_post_domain.py` (add/drop round trip, purge permanence, automaton designation consumes no slot, resident-post pinning, inspect full sheet).
- [ ] **Step 3: Run to verify fail.**
- [ ] **Step 4: Port.**
- [ ] **Step 5: Green + parity script (muster, add/drop/rename/designate, list, inspect).**
- [ ] **Step 6: Commit** — `git commit -m "Port roster director"`

---

### Task 15: training director

**Files:**
- Create: `godot/sim/directors/training.gd`
- Create: `godot/tests/traces/test_training.gd`
- Create: `golden/parity/15_training.txt`

**Interfaces:**
- Consumes: creation/roster verbs for setup; content `xp_tables.json`, `feat_matrix.json`, `professions.json` (BR-1/BR-2 tables).
- Produces: director `training` with `train`, `train_skill`, `learn_feat` — OQ-3/OQ-4 cost curves (`PyCompat.py_floor_div` for rounding), BR-5 diminishing repeats, OQ-5 slot limits, MP-growth trigger flag for infirmary (FR-ADV-004 — the flag/event contract infirmary will consume in Task 18).

**Verify:** `-- --filter training` green; `PARITY OK golden/parity/15_training.txt`.

- Steps: read `training.py` (168 LOC) → failing tests (port training sections of `test_post_domain.py` + cost-curve anchors from `tests/properties/test_economy.py`) → port → green + parity script (muster; withdraw needed for funds? credit not ported yet — training costs come from treasury; starting treasury after session.new may be 0! Check the Python tests' funding path: if they use `credit.withdraw` first, those specific tests move to Task 16's parity script instead — scope this task's tests to XP-threshold and no-funds error branches, and put funded training in `16_credit.txt`+`15_training.txt` combined scripts as the Python tests dictate) → commit `git commit -m "Port training director"`.

---

### Task 16: credit director (wave with T17)

**Files:**
- Create: `godot/sim/directors/credit.gd`
- Create: `godot/tests/traces/test_credit.gd`
- Create: `golden/parity/16_credit.txt`

**Interfaces:**
- Produces: director `credit` with `withdraw`, `deposit` — BR-7 ceilings ($65,000), OQ-9 shares (1/2/3 by standing), deposit fee, round-down ($6,000 across 6 ⇒ $999 exemplar), no-op branches.

**Verify:** `-- --filter credit` green; `PARITY OK golden/parity/16_credit.txt`.

- Steps: read `credit.py` (49 LOC) → failing tests (port credit sections of `test_post_domain.py` + the deposit exemplar from `test_economy.py`) → port → green + parity (withdraw/deposit incl. the $6,000→$999×6 case + funded `adv.train` from T15) → commit `git commit -m "Port credit director"`.

---

### Task 17: body module (wave with T16)

**Files:**
- Create: `godot/sim/body.gd` (in `godot/sim/`, NOT directors/ — body has no dispatched verbs; it is a library the engine and other directors call)
- Create: `godot/tests/test_body.gd`

**Interfaces:**
- Consumes: `SimTypes` body consts.
- Produces: `class_name Body` (static) — port of `src/cradle/engine/body.py` (93 LOC): six-area damage application, Okay→Injured→Broken→Gone progression, death at 0 HP or head/torso Gone, healing per BR-30 tiers (most vital area first; Gone = break+injury equivalents), right-arm rule helpers. Exact function names — combat (T21) and infirmary (T18) call them.

**Verify:** `-- --filter body` green (pure-function tests: damage/heal sequences applied to hand-built member dicts — this is a library unit test, not a dispatch test; state-injection policy applies to *game setup*, not to unit-testing pure helpers, exactly as Python's body coverage is achieved through combat traces — note in the test file which dispatch-level behaviors get locked by T21).

- Steps: read `body.py` → failing tests (port the pure parts; port combat-trace body assertions when T21 lands) → port → green → commit `git commit -m "Port body model"`.

---

### Task 18: timekeep library + infirmary director (wave with T19)

**Files:**
- Create: `godot/sim/timekeep.gd` (library, not a director — the verb table routes no verbs here; trail/sites/infirmary call it directly, like `Body`)
- Create: `godot/sim/directors/infirmary.gd`
- Create: `godot/tests/traces/test_infirmary.gd`
- Create: `golden/parity/18_infirmary.txt`

**Interfaces:**
- Consumes: T15 training (MP-growth trigger), T17 body (BR-30 cures).
- Produces: `class_name Timekeep` (static, `godot/sim/timekeep.gd`) — port of `src/cradle/engine/timekeep.py` (26 LOC): calendar day costs per OQ-6 (trail/swamp/escarpment/river +1/site per-10-moves/infirmary+rest-house 7/camp 1; 30-day months, 360-day years), aging decline thresholds (50/70/90% of strain lifespan) and attribute decay; and director `infirmary` with `stay` (17 LOC: full HP/MP rest, 1 Broken or 2 Injured cure via `Body`, MP-growth chance via `e.rng` consuming the FR-ADV-004 trigger, free).

**Verify:** `-- --filter infirmary` green; `PARITY OK golden/parity/18_infirmary.txt` (muster → damage is not yet reachable without combat — use infirmary-stay on a fresh expedition (full-heal no-op branch) + `Timekeep` unit tests for day costs/decline; the damaged-member infirmary path locks in T21's parity script).

- Steps: read both Python files → failing tests (port infirmary sections of `test_post_domain.py`; timekeep pure unit tests for the OQ-6 calendar table) → port both → green + parity → commit `git commit -m "Port timekeep and infirmary directors"`.

---

### Task 19: outfitter director

**Files:**
- Create: `godot/sim/directors/outfitter.gd`
- Create: `godot/tests/traces/test_outfitter.gd`
- Create: `golden/parity/19_outfitter.txt`

**Interfaces:**
- Consumes: T16 credit (treasury funding), content `items.json` + stock tiers (D19 five-level bands).
- Produces: director `outfitter` with `list_page`, `buy`, `sell`, `use_item`, `distribute`, `trade`, `give` (verb table routes `shop.*`, `post.use_item/distribute/trade` here) — 278 LOC port: 12-at-a-time stock pages, kit ≤9, BR-8 in-use slots, BR-9 prereqs → Unusable flags, folio/curio persistence vs weapon/tonic restock, "You can't afford that", kit-full branch, distribute best→worst elder-work first ordering (registry iteration order — Task 3's fixture locks it).

**Verify:** `-- --filter outfitter` green; `PARITY OK golden/parity/19_outfitter.txt`.

- Steps: read `outfitter.py` → failing tests (port outfitter/post-services sections of `test_post_domain.py` + kit/economy rules from `test_economy.py`) → port → green + parity (withdraw, list/buy/sell cycles, distribute, trade, use tonic) → commit `git commit -m "Port outfitter director"`.

---

### Task 20: trail + encounters directors

**Files:**
- Create: `godot/sim/directors/trail.gd`
- Create: `godot/sim/directors/encounters.gd`
- Create: `godot/tests/traces/test_trail.gd`
- Create: `golden/parity/20_trail.txt`

**Interfaces:**
- Consumes: T17 body, T18 timekeep; content `province.json`, `encounters_tables.json`, `posts.json`, `menaces.json`.
- Produces: director `trail` with `step`, `perform`, `use_tonic`, `inspect`, `camp_rest` (movement N/E/S/W, terrain day costs, swim rolls on rivers, night-camp ambush every 10th move, rest-house $250 entry, OQ-19 per-terrain menace rolls) and director `encounters` with `fight`, `accept_surrender`, `parley`, `beg_mercy`, `flee` (contact menu, menace generation from terrain pools with `e.rng.pick` in table order, dispositions, morale hooks; `fight` transitions to combat phase — combat not ported until T21, so this task's tests scope to non-fight resolutions: parley-with-non-hostile, flee-success, beg-mercy-accepted/refused paths that don't require round resolution — read the Python tests to find which branches those are).

**Verify:** `-- --filter trail` green; `PARITY OK golden/parity/20_trail.txt`.

- Steps: read `trail.py` (179) + `encounters.py` (133) + the trail/encounter sections of `tests/traces/test_sites_and_encounters.py` → failing tests (scoped as above; `Journey.walk`/`path` now functional on the province) → port both → green + parity (leave post, walk a fixed route with seed 7 — encounters resolve by flee/parley; re-enter post; save/continue) → commit `git commit -m "Port trail and encounters directors"`.

---

### Task 21: combat director

**Files:**
- Create: `godot/sim/directors/combat.gd`
- Create: `godot/tests/traces/test_combat.gd`
- Create: `golden/parity/21_combat.txt`

**Interfaces:**
- Consumes: T17 body (damage/death), T20 (fight entry), content `menaces.json`, `rules.json` (tactics, ballistics weights, D19 thresholds).
- Produces: director `combat` with `assign`, `redo` (389 LOC port — the hardest module): per-member tactic validation + fallbacks (Attack<30→Thrust, Slash<60→Attack, Aim<40→Thrust per D19), rank assignment Front/Middle/Back with `PyCompat.banker_round` in `pos_mod`, reach rules, body-area ballistics (bows/rifles head/torso bias, hand weapons worst, very-tall modifiers, Aim offset), statuses (Sleeping auto-hit, Down), turn order, round resolution events, morale/flee/surrender handoff back to encounters, spoils (XP accrual, dollars→treasury, in-site Find Item rolls, 90-item cap), `menu.return` round execution when all assigned. Non-feat tactics only (feat tactic dispatches to T22's router — not-ported error is correct behavior until T22).

**Verify:** `-- --filter combat` green; `PARITY OK golden/parity/21_combat.txt`.

- Steps: read `combat.py` + `tests/traces/test_combat_rules.py` fully → failing tests (port ALL of test_combat_rules.py — full fights now reachable: `Journey.settle` complete loop incl. parry-assign and menu.return; infirmary-after-damage path from T18 locks here too) → port → green + parity (walk to a fixed encounter, fight to victory/surrender with all basic tactics, return to post, infirmary, save) → commit `git commit -m "Port combat resolution"`.

---

### Task 22: feats director

**Files:**
- Create: `godot/sim/directors/feats.gd`
- Create: `godot/tests/traces/test_feats.gd`
- Create: `golden/parity/22_feats.txt`

**Interfaces:**
- Consumes: T21 combat (feat tactic + round integration), content `feats.json` (58 rows), `rules.json` feat_fx.
- Produces: director `feats` with `perform` (+ the effect router combat calls): 291 LOC port — domain/class gating (BR-37 passive/active, counters: Adrenal Surge cancels Slow), MP economy, the full effect table (Suture tiers, Thermal Lancet/Sweep, Mesmeric family incl. Sleep no-deepen + Dread stacks + progressive Confusion/Enervation/Paralysis, Vitriol body-area, Incendiary/Trance loads, Egress, Revivification CON cost, Hangar Dispatch, Counter-Talisman vs mummified, Awaken, Field Assessment approximation, Supply-Line Recall, Pugilist Trances with the T2-at-lower-MP quirk, elder rites #57/#58 with their scene hooks returning not-ported for quest scenes until T25 — read how feats.py defers to quests/scripts).

**Verify:** `-- --filter feats` green; `PARITY OK golden/parity/22_feats.txt`.

- Steps: read `feats.py` + `tests/traces/test_all_feats.py` (note: its full `advanced_training.txt` replay needs tribunal — scope to the per-feat router tests that don't; the full replay locks in T27) → failing tests → port → green + parity (post.use_feat sequences + a feat-tactic combat) → commit `git commit -m "Port feat router and effects"`.

---

### Task 23: sites director

**Files:**
- Create: `godot/sim/directors/sites.gd`
- Create: `godot/tests/traces/test_sites.gd`
- Create: `golden/parity/23_sites.txt`

**Interfaces:**
- Consumes: T20 walk (site approach), T21 (set fights), T17 body (traps), content `world/sites/*.json` (grids, doors, traps, features, safe_route, pool).
- Produces: director `sites` with `move`, `look`, `listen_continue`, `pick_lock`, `spot_trap`, `disarm`, `leave_trap`, `exit` (275 LOC port): progressive exploration (blank until explored; Look reveals several squares not through walls — LOS ray-trace with `PyCompat.banker_round`), doors/auto-Listen, Pick Lock, hidden panels (move through solid walls), trap spot/disarm/trigger effects, exit + site-state save offer, re-entry saved-vs-original + BR-36 one-time preservation.

**Verify:** `-- --filter sites` green; `PARITY OK golden/parity/23_sites.txt`.

- Steps: read `sites.py` + the sites sections of `test_sites_and_encounters.py` → failing tests (look/LOS geometry, doors/locks incl. unpickable set, panel passage, trap branches, exit save + re-entry states) → port → green + parity (enter the Map Room, explore fixed squares, disarm a trap, open doors, exit with save, re-enter saved) → commit `git commit -m "Port site exploration"`.

---

### Task 24: scripts director (site DSL + special scenes)

**Files:**
- Create: `godot/sim/directors/scripts.gd`
- Create: `godot/tests/traces/test_scripts.gd`
- Create: `golden/parity/24_scripts.txt`

**Interfaces:**
- Consumes: T23 sites; content `world/scripts/*.json` (11 files), `text/dialogue.json`.
- Produces: director `scripts` with `choose` + `execute` (489 LOC port — biggest module): the closed DSL vocabulary (`msg, menu, combat, give_item, take_item, set_flag, damage, mp_zero, transport, award_con, award_xp, journal_hint, infamy, ending`) and gates (`flag, not_flag, once, item, not_item, dead_set`), plus the ~20 special-prompt scenes (shrine, mesmerist, funicular spirals, voss menu, broth bowls, beast levers, vault, egg challenge, funeral, glyph-circle 7-option menu, cipher every-fourth-word, chronos/drake) — scene logic in `scripts.py` ported function-for-function.

**Verify:** `-- --filter scripts` green; `PARITY OK golden/parity/24_scripts.txt`.

- Steps: read `scripts.py` + script sections of `test_sites_and_encounters.py` → failing tests → port → green + parity (Map Room script squares incl. Filmon panels + shrine + pantry; a funicular coordinate sequence; glyph-circle branches that don't transport to Deeps) → commit `git commit -m "Port site script interpreter and special scenes"`.

---

### Task 25: quests director

**Files:**
- Create: `godot/sim/directors/quests.gd`
- Create: `godot/tests/traces/test_quests.gd`
- Create: `golden/parity/25_quests.txt`

**Interfaces:**
- Consumes: T23+T24 (sites/scripts), T22 (#57/#58 hooks), content `text/dialogue.json`, score weights in `rules.json` (D05: 112 weights, floor(raw*100/112)).
- Produces: director `quests` with `debrief` + the spine engine: Filmon staging order (FR-QST-020), infamy counter + tiers (OQ-7: statue +1 ×3, shrine +2, ≥3 blackened), hard gates (BR-34), quest score 0–100, ending branches + rewards (OQ-18), Wood/Voss tier dialogue.

**Verify:** `-- --filter quests` green; `PARITY OK golden/parity/25_quests.txt`.

- Steps: read `quests.py` (94 LOC) + `tests/traces/test_quest_gates.py` fully → failing tests (port the key/infamy matrix, Wood absence, Voss talk tiers, score anchors) → port → green + parity (debrief at milestones, smash-statue infamy sequence, gate checks) → commit `git commit -m "Port quest spine, infamy, and endings"`.

---

### Task 26: tribunal director

**Files:**
- Create: `godot/sim/directors/tribunal.gd`
- Create: `godot/tests/traces/test_tribunal.gd`
- Create: `golden/parity/26_tribunal.txt`

**Interfaces:**
- Consumes: T21 (total-wipe reachability), OQ-11 formula.
- Produces: director `tribunal` (46 LOC port): wipe judgement per member — P(returned) = clamp(0.5 + (Luck−10)×0.02 + questScore×0.002, 0.10, 0.90) with `PyCompat` float ops; Returned (−carried dollars, −1 CON) / Hollowed (level 20 per D14, frozen per D21).

**Verify:** `-- --filter tribunal` green; `PARITY OK golden/parity/26_tribunal.txt` — and `golden/golden_tribunal.txt` (15 lines) already replays clean: `python -m cradle.simcli golden/golden_tribunal.txt --seed 7 --hash` vs the Godot hash both equal `hashes.json`'s tribunal entry.

- Steps: read `tribunal.py` → failing tests (judgement branches, Hollowed freeze) → port → green + parity + the mini-golden check above → commit `git commit -m "Port Séance Tribunal"`.

---

### Task 27: Integration — golden gate, audits, performance

**Files:**
- Create: `godot/tests/test_campaigns_gd.gd`
- Create: `godot/tests/test_economy_gd.gd`
- Create: `godot/tests/test_audits.gd`
- Modify: `tools/parity.py` (no change expected — it already globs `golden/parity/`)
- Modify: `.github/workflows/verify.yml` (godot job now runs the full suite incl. goldens — no structural change if it already runs the runner; confirm)

**Interfaces:**
- Consumes: everything; `golden/hashes.json` (fixed anchor — read its structure first).
- Produces: the **parity gate** — `test_campaigns_gd.gd` replays `golden/golden_good.txt`, `golden_evil.txt`, `golden_tribunal.txt`, `golden_site_reset.txt` each **three times** and `golden/advanced_training.txt` once, asserting `e.rng.replay_hash()` and the sim_cli event-stream hash equal the committed `hashes.json` values for each (port the exact assertion structure from `tests/test_campaigns.py`). `test_economy_gd.gd` ports `tests/properties/test_economy.py` fully (rejection atomicity over a scripted rejection battery, deposit rounding, cost curves). `test_audits.gd`: (a) event-payload audit — walk every event in the four golden streams, assert payload types ∈ {String(ASCII), int, bool, Array, Dictionary} recursively; (b) sim-purity scan (moved/kept from T10, re-run); (c) verb-table equality — `Commands.VERBS` keys == Python `VERBS` keys with identical phase sets (generate a fixture via a venv one-liner into `godot/tests/fixtures/verb_table.json` — add `tools/gen_verb_fixture.py`).

**Verify:** `godot --headless --path godot -s res://tests/harness/run_tests.gd` — FULL suite green, exit 0. `python tools/parity.py` — all `golden/parity/*.txt` OK. Performance: measure `advanced_training` replay wall time via `time` around the sim_cli run; record the number in the task report (spec budget: ≤ 5 min; if exceeded, stop and report — do not silently accept).

- [ ] **Step 1: Read `tests/test_campaigns.py`, `tests/properties/test_economy.py`, `golden/hashes.json`.**
- [ ] **Step 2: Write the three failing test files** (the campaign replayer: parse script via the sim_cli static parse func, dispatch via Journey, compare hashes; note host-path neutrality is already handled by SAVE_WRITTEN blanking in the hash).
- [ ] **Step 3: Run to verify they fail** (they may partially pass if earlier parity was perfect — any failure is a parity bug to fix in the responsible director, not in the test).
- [ ] **Step 4: Fix divergences until the full suite is green** — methodology for any hash mismatch: bisect the script (run prefixes of increasing length through both engines via `tools/parity.py` on a truncated copy) to find the first diverging command, then diff that director's logic against Python line-by-line.
- [ ] **Step 5: Measure performance; record.**
- [ ] **Step 6: Commit** — `git commit -m "Golden parity gate: campaigns, economy properties, audits"`

---

### Task 28: Plan-1 closeout — verification evidence and docs

**Files:**
- Modify: `docs/verification_audit.md` (append a "Godot engine parity" section: measured test counts, golden hash results ×4×3 + advanced_training, parity script list, perf number, CI status links)
- Modify: `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md` (check off phase 0–3 gates in §9's table — add ✅ marks with commit hashes)
- Create: `docs/superagent/plans/PLAN2_README.md` (one page: what Plan 2 builds on — the exact `CradleEngine`/`Journey`/`sim_cli` surface, directors list, remaining verbs already routed, content/sprite-registry extension points — so Plan 2's author has the as-built surface)

**Interfaces:**
- Consumes: T27's measured results.
- Produces: updated verification evidence per repo discipline (measured, not claimed: paste actual command outputs).

**Verify:** `git diff --stat` touches only the three doc files; full suites (Python + Godot) still green.

- Steps: gather outputs (both suites + parity + perf) → write the audit section with real numbers → mark spec gates → write PLAN2_README → commit `git commit -m "Record engine-parity verification evidence"`.

---

## Post-plan notes (for the executor)

- **Plan 2 (presentation & platform) and Plan 3 (removal)** are separate plan documents written after this plan completes; do not implement presentation, autoloads, scenes, exports, or Python removal under this plan.
- **The Python suite and 3-OS matrix must stay green through every merge** — it is the oracle; breaking it breaks parity.
- If a parity mismatch cannot be resolved by faithful porting (i.e., Python behavior depends on something genuinely un-portable, e.g. dict-ordering that differs at a boundary), STOP and report — that is a spec-level decision (spec §4.6), not a task-level patch.

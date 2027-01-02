<!-- Version: 0.3.0 | 2027-01-01 -->
# Implementation and verification audit

Prepared by Codex, 2026-11-02. Base: upstream `main` at `872e15c`.
This is an implementation-candidate audit, not a v1.0.0 release certification.
The original design/specification remain authoritative subject to the explicit
[gap decisions](implementation_decisions.md) authorized by the user.

The Python v0.2.0 sections below are historical evidence; the Python
implementation and its tooling were removed in Plan 3 (see the final section
"Godot Python removal (Plan 3)").

## Implemented work packages

Phases 0–1 are retained from upstream. Phases 2–6 now provide the content pack,
post services, world/site simulation, combat and feats, complete quest scripts,
six-region keyboard UI, SDL renderer, application loop and headless replay CLI.
Phase 7 adds command-only campaigns, branch tests, properties and coverage gates.
Phase 8 supplies the PyInstaller bundle, asset licensing, build instructions and
three-OS packaging workflow. Final release sign-off is tracked separately below.

## Acceptance evidence

| Gate | Evidence | Scope / limitation |
|---|---|---|
| AC-FR | [95-entry traceability map](fr_coverage.md), tests below | Test links identify executable coverage; they do not certify every possible gameplay branch. |
| AC-CMB | `test_sites_and_encounters.py`, `test_all_feats.py`, both ending campaigns | Production assignment/redo/round/aftermath and every ordinary feat route; registry audits preserve numeric tables. |
| AC-Economy | `properties/test_economy.py`, `test_post_domain.py`, paid-learning campaign | Deposit exemplar, caps, costs, kit rules and transactional rejection. |
| AC-QST | `test_campaigns.py`, `test_quest_gates.py`, `test_all_feats.py` | Both endings; key/infamy matrix; Wood absence; Voss tiers; Calling and counter-rites; encounter-free panel route. |
| AC-Persist | `test_post_domain.py`, `test_sites_and_encounters.py`, reset campaign, `test_saveio.py` | Slot round trips, corruption, autosave, backup, original/saved site and once-ever flags. |
| AC-Determinism | Four golden scripts, each replayed three times against RNG and event hashes | Linux replay evidence; cross-OS status is reported by the linked CI runs. Host-specific save paths excluded from canonical event hash. |
| AC-Presentation | `test_presentation.py`, bundled SDL smoke and exported frame | Layout, actual tcod key names, menu forms, legal feat lists, config and attract reel tested. Human window playthrough pending. |
| AC-Campaign | `golden_good.txt`, `golden_evil.txt` | Fresh-seed dispatch-only completion, score 100, both rewards and continuing play. |

Test files without a directory prefix above live in `tests/` or `tests/traces/`.
`advanced_training.txt` is a fresh-game command journey: recruitment, Tribunal
return, battles, XP division, paid training and learning. It contains no state
injection or privileged command. Both ending journeys use the documented Hollowed
Tribunal outcome through ordinary gameplay; this is disclosed rather than
presented as a balance test of six untouched level-one starters.

## Specification §16 checklist

| Rows | Implementation / evidence |
|---|---|
| §16.1 C-1–C-10 | Python 3.12/tcod; 120×40/8×16 font; keyboard menus; injected RNG; JSON slots; silent SFX_FLAG; layer/import tests; offline runtime; content vocabulary audits; autosave and post resume tests. |
| §16.2 OD-1–OD-8 | Canonical nouns/content; requested stack; transfer absent and single Filmon greeting; documented OQ/gap decisions; deterministic replay; canonical persistence; silent sound; complete data audits. |
| §16.3 | All 95 FR IDs mapped in fr_coverage.md. |
| §16.4 BR-1–13,30–37 | Training/body/economy/quest modules and registry audits; tests use dispatched commands and assert caps/invariants. BR-14–29 are absent from the source register. |
| §16.5 OQ-1–20 | Rules, feat matrix, starting tables and content registries; cost-curve, gate, Tribunal, rite and ending tests. See gap decisions for source contradictions. |
| §16.6 ADR-1–10 | Engine has no presentation/platform imports; single injected RNG; JSON content; lossless snapshot; capped credit; command playback; 27+3 roster; vacant53; removed transfer; silent toggle. |
| §16.7 counts | 182 items (corrected named-row arithmetic), 78 menaces, 58 feat rows including vacant53 and rites57/58, 17 posts, 8 rests, 11 sites, 15 strains, 6 professions, 9 skills, 4 standings. All map dimensions audited. |
| §16.8 | Public verb routing and content-reference audits; production commands only in gameplay fixtures; both endings reachable. Renderer remains behind frame contract. |

## Measured checks and release sign-off

Measured Linux CI result at implementation commit `1422a42`: **692 tests passed**,
**92.56% engine line coverage**, content audit, PyInstaller build and packaged SDL
smoke all passed ([job](https://github.com/playa77/wrath/actions/runs/41466657218/job/125349217430)).
Subsequent demo-persistence regression and portable-path/content checks passed
locally. The added explicit D-1/D-2 audit brings the suite to 693 cases.

A clean Python 3.12 environment installed only runtime/release dependencies;
`pip check` passed, followed by a fresh Linux one-folder build and SDL dummy-driver
boot/new/save/continue smoke.
The logical 960×640 frame was exported and inspected for readable glyphs/layout.

The CI workflow repeats tests, engine coverage ≥90%, build and packaged SDL smoke
on Linux, Windows and macOS and uploads each one-folder bundle. CI results must
be checked on [PR #3](https://github.com/playa77/wrath/pull/3/checks); configuring
the workflow is not evidence it has passed. An initial Windows run exposed Unix
path-string assumptions and CRLF checkout drift. Native Path comparisons and
`.gitattributes` now address both; the current CI run is the verification gate.

The v1.0.0 gate requires successful cross-OS CI replay/build/smoke (see live
checks), a human keyboard/window playthrough including the 60-second idle demo,
and final reviewer acceptance. Human playthrough and reviewer acceptance remain
outstanding. No v1.0.0 tag is created before those gates are evidenced.

## Godot engine parity (Plan 1)

Measured 2027-01-01 at T28 closeout on branch `godot-parity` (code state
`d86e863`; Godot 4.8-stable headless, Python 3.12 `.venv` oracle). Plan 1
ports the headless deterministic engine only (spec phases 0–3): no
presentation, autoloads, scenes or Python removal are included (Plan 2/3). The
Python v0.2.0 evidence above is unchanged.

### Measured command results

Godot headless suite (28 test files; includes golden campaigns and the
`advanced_training` replay):

```
$ Godot_v4.8-stable_linux.x86_64 --headless --no-header --path godot \
    -s res://tests/harness/run_tests.gd
28 files, 257 passed, 0 failures
WALL_SECONDS=185.51 EXIT=0
```

Zero `SCRIPT ERROR` lines in the full output; exit 0. (Wall time includes the
~134s `advanced_training` replay; other local suites ran concurrently during
this run.)

Python oracle:

```
$ .venv/bin/cradle-content-check
Validated 48 registry files; 1 anchor suites.
$ .venv/bin/python -m pytest -q
708 passed in 91.08s (0:01:31)
```

Cross-engine parity driver (13 scripts, seed 7, isolated homes; no `17_*.txt`
script exists):

```
$ .venv/bin/python tools/parity.py
PARITY OK golden/parity/13_muster.txt
PARITY OK golden/parity/14_roster.txt
PARITY OK golden/parity/15_training.txt
PARITY OK golden/parity/16_credit.txt
PARITY OK golden/parity/18_infirmary.txt
PARITY OK golden/parity/19_outfitter.txt
PARITY OK golden/parity/20_trail.txt
PARITY OK golden/parity/21_combat.txt
PARITY OK golden/parity/22_feats.txt
PARITY OK golden/parity/23_sites.txt
PARITY OK golden/parity/24_scripts.txt
PARITY OK golden/parity/25_quests.txt
PARITY OK golden/parity/26_tribunal.txt
WALL_SECONDS=10.20 EXIT=0
```

`advanced_training` performance (budget ≤300s per spec §8; the absolute script
path is required because `--path godot` resolves relative paths against the
project directory):

```
$ /usr/bin/time -f 'WALL_SECONDS=%e EXIT=%x' \
    Godot_v4.8-stable_linux.x86_64 --headless --no-header --path godot \
    -s res://tools/sim_cli.gd -- "$PWD/golden/advanced_training.txt" \
    --seed 7 --dump-events > /dev/null
WALL_SECONDS=134.74 EXIT=0
```

T27 measured 134.17s on the same command (`cc43f6b`, merged `bb481f7`); this
closeout re-measurement is 134.74s, within budget.

### Golden determinism gate

`godot/tests/test_campaigns_gd.gd` replays each `hashes.json` campaign three
times from a fresh isolated home at seed 7; every run emits zero `ERROR`
events, all three runs produce identical hashes, and those values equal the
committed `golden/hashes.json` anchors (all 3 runs = `hashes.json`):

| Campaign | RNG replay hash | Event-stream hash |
|---|---|---|
| good | `53138680787888db61b7fce79183b7cb083120a2589c7bfe6483db04fe9310b3` | `a549ed2b5a15fd25e68a427aba69d8359e57e52ae52ff4fed18070844ed62867` |
| evil | `777ae0ee2a39e1f82c6e9663d5b8928311b7533926a608c219f210ae51c998ae` | `bfb32cfa75f0b371523cb7a2b5237e9f3cec678db605410b910a224bf5344e36` |
| tribunal | `eb4a18b96943bb191b3f58f64f93a7f415ea7fd7bdb198a0969f9c83467a89cc` | `b5a6631fc4e247f913c0fb7c9fec6e99b26fd2316f9a10e7f509088524873cbd` |
| site_reset | `1a1e1c6d500fd4c14ccb0e73d5798c6a3d67bcaf76fc0e71d87c773382de5ac9` | `7f88f83ca2b9861110351d355c20a3a99553464d1637704478741f0636f66e92` |

Summary invariants asserted on every run: treasury 0..65000; `found_items <= 90`;
good/evil: `ending_<kind>`, `quest_score == 100`, `phase == "site"`,
`world.map_id == "site09"`, the 13 flags from `tests/test_campaigns.py`, some
roster member `xp >= 50000`; tribunal: `phase == "post"`, `roster[0].frozen`,
`roster[0].level == 20`; site_reset: `flags.shrine_boon`,
`roster[0].rites.count(58) == 1`, `flags["site01.resonator"]`.

`golden/advanced_training.txt` has **no `hashes.json` entry** (`hashes.json`
is a fixed anchor and was not edited). It replays once at seed 7 against
Python-oracle constants measured with CPython 3.12 and re-verified by the full
suite run above: RNG replay hash
`62fc29c2f4bceeee56360773ff89b4798a619a4347fc3eecfad374effb7da415`,
event-stream hash
`0a4f4093e29bf88a3dc1c09e09fed078bcd6a699236ed71582f34f13df162fad`, moves
2538, phase/menu `post`, zero `ERROR` events.

### Gate descriptions

- **Parity gate:** `tools/parity.py` replays each `golden/parity/*.txt` script
  through the Python oracle and Godot `sim_cli --dump-events` at seed 7 in
  isolated temporary homes and diffs canonical event-stream lines (SAVE_WRITTEN
  payloads blanked) line by line. 13 scripts: `13_muster`, `14_roster`,
  `15_training`, `16_credit`, `18_infirmary`, `19_outfitter`, `20_trail`,
  `21_combat`, `22_feats`, `23_sites`, `24_scripts`, `25_quests`,
  `26_tribunal` (no 17 script).
- **Golden gate:** `test_campaigns_gd.gd` replays good/evil/tribunal/site_reset
  ×3 and `advanced_training` once, asserting `e.rng.replay_hash()`,
  `PyJson.event_stream_hash` (SAVE_WRITTEN blanked), zero `ERROR` events and
  the summary invariants above.
- **Economy properties:** `test_economy_gd.gd` ports
  `tests/properties/test_economy.py`: deposit exemplar
  `apportion(6000, [1]*6, deposit_fee) == [999]*6`, rounding sweep,
  cost-curve anchors `(8,11,24)->3520` and `(15,3,45)->17550`,
  rejected-command atomicity battery (no state/RNG mutation) and
  malformed-envelope rejection. Binding ruling: fresh home at seed 7 instead
  of Python's seeds 0..9.
- **Event-payload audit ruling:** `test_audits.gd` walks every raw returned
  event of the four golden streams: String/int/bool/Array/Dictionary only;
  floats, null, non-String dictionary keys, surrogates, astral code points and
  control characters banned. Content-sourced BMP whitelist ruling: the four
  oracle streams contain 114 non-ASCII occurrences — U+2014 EM DASH ×2,
  U+2026 HORIZONTAL ELLIPSIS ×2, U+2212 MINUS SIGN ×110 — all three codepoints
  occur in shipped `godot/content/**`; every other non-ASCII char is rejected.
- **Sim purity:** `test_audits.gd::test_sim_purity` scans all `res://sim/**`
  `.gd` files including the 14 directors (>=28 files, director directory
  reached) for forbidden tokens (`extends Node/Control`, `get_tree(`,
  `get_node(`, `Input.`, `Time.`, `SceneTree`, `preload("res://scenes`, `OS.`),
  the `Engine.` singleton boundary and raw int `/` division; it also asserts
  `project.godot` has no `[autoload]` section. Zero violations.
- **Verb-coverage audit:** `tools/gen_verb_fixture.py` (CPython 3.12 oracle)
  generates headerless `godot/tests/fixtures/verb_table.json` (67 verbs →
  sorted phase lists); `test_audits.gd` asserts Godot `Commands.VERBS` keys
  and per-verb phase sets equal the fixture.
- **T27 divergence fixed:** `CradleEngine.dispatch` was typed `Dictionary`, so
  malformed envelopes (null/list/`{}`) raised a GDScript type error instead of
  Python's `runtime_command_must_be_an_object` rejection. RED run showed
  `SCRIPT ERROR: ... Cannot convert argument 2 from Nil to Dictionary` at
  `test_dispatch_rejects_malformed_envelopes`; the fix changed the parameter to
  `Variant` (the body already type-branches and calls `Commands.validate`),
  GREEN 4/4 economy tests with zero `SCRIPT ERROR`.
- **Test policy compliance:** Doc 2 §12a — setup through dispatched commands,
  no GameState-injection fixtures, fresh isolated home + seed 7. Internal
  scenes with no verb (`encounters.begin_set`, `outfitter.open_stock`,
  `training.divide_xp`, `quests.update_score`, `outfitter.give`, etc.) use
  documented `e.call_director` contracts and pure-helper tests; anchor/
  property tests use pure arithmetic helpers. Tests do not write `e.s`
  directly; golden, economy and audit tests use fresh `user://tmp-t27-*` homes
  removed after use.
- **Deferred minors / known limitations:** triage ledger in `NEXT.md` §6
  "Deferred minors list" (T1–T27; includes the CI `timeout-minutes`/
  `SCRIPT ERROR` blind spot, `ContentLoad.check()` anchor-suite hardcode,
  director helper duplication, `sim_cli` non-ASCII summary divergence). Plan 2
  handoff: `docs/superagent/plans/PLAN2_README.md`.

### CI

`.github/workflows/verify.yml` job `godot-verify` runs: checkout, Python 3.12
setup, `python -m pip install -e ".[dev]"`, download/unzip/chmod Godot
`4.8-stable`, the full headless suite (`res://tests/harness/run_tests.gd`,
which now discovers the three T27 test files including the golden gate and
audits), and `GODOT=./Godot_v4.8-stable_linux.x86_64 python tools/parity.py`.
The existing Python 3-OS `verify` matrix (tests, coverage ≥90%, PyInstaller
build, packaged smoke) remains intact. The measurements above are local to
this worktree; remote CI status for
[PR #5](https://github.com/playa77/wrath/pull/5/checks) must be checked on
GitHub — configuring or running locally is not evidence that remote CI passed.

## Godot presentation & platform (Plan 2)

Measured 2027-01-01 at Plan 2 closeout on branch `godot-plan2` at final HEAD
`52d16c1` (Godot 4.8-stable headless, Python 3.12 `.venv` oracle). Plan 2
implements spec phases 4–5 on top of the Plan 1 engine: four autoloads
(`Content`, `Game`, `Saves`, `Config`), CC0 Kenney assets + `SpriteRegistry`,
isometric `TileMapLayer` world + entity views, UI panels,
`MenuController`/`InputMap`, phase scenes, HUD, Main composition root
(pacing, demo, `--smoke`/`--screenshot`), UI reachability and scene
integration tests, export presets and CI gates, and docs/FR closeout. The
Python v0.2.0 evidence above and "Godot engine parity (Plan 1)" are unchanged.

### Commit range

Base `512be3d` (`main`, Plan 1 PR #5 merged); plan commit `fcfb79a`
("Add Plan 2: presentation and platform implementation plan"); task merges
T1–T18 through `eb25f76` (T18 branch commits `fe8feb6` closeout +
`2f76376` fix round 1); final whole-branch review fixes `77b5e88`
(input/focus, world features, pacing, roster detail) and `16e75f6`
(preserve `MenuController` Enter semantics), merged as `52d16c1` (HEAD).
`git log --oneline fcfb79a..HEAD` = 43 commits (19 merge commits = 18 task
merges + final review fix wave merge; 24 non-merge commits = 18 task commits
+ 4 task fix-round commits [T8 `28d790b`, T11 `21add07`, T14 `9382665`, T18
`2f76376`] + 2 final review fix commits).

Reconstructed oldest → newest first-parent merge order (from `git log
--first-parent --oneline 512be3d..HEAD`, which prints newest → oldest; T18
branch commits and final fix-wave branch commits annotated):

```
fcfb79a Add Plan 2: presentation and platform implementation plan
cb89413 Merge Task 1: CC0 Kenney assets, palette, sprite registry
51beadc Merge Task 2: Content autoload with typed frozen defs and audit-on-load
3772347 Merge Task 3: Config and Saves autoload services
2f15b5d Merge Task 4: MenuController, input tokens, entry forms
ee14443 Merge Task 5: Game autoload service and PhaseRouter
2c17c66 Merge Task 6: pacing, event queue, demo driver, CLI parsing
3ba392b Merge Task 7: WorldModel and TileAtlas
d396ff4 Merge Task 8: compact empty-name candidate and TDD evidence
8bdcbd8 Merge Task 9: outfitter, debrief, combat panels
ca411fc Merge Task 10: save slots, utilities, config screens
79bd1a7 Merge Task 12: register autoloads, project settings, InputMap actions
235443b Merge Task 11: entity views, entity factory, isometric world scene
03d4f35 Merge Task 13: HUD scene composing world and panels
495870b Merge Task 14: phase scenes with enter/exit state discipline
76f1375 Merge Task 15: Main scene composition root, input loop, idle demo, smoke CLI
bd5f839 Merge Task 16: UI reachability and scene integration tests
df27b58 Merge Task 17: export presets and CI gates (timeout, SCRIPT ERROR guard, smoke, screenshot, Linux export)
eb25f76 Merge Task 18: FR coverage remap, verification evidence, docs closeout  [branch: fe8feb6 closeout, 2f76376 fix round 1]
52d16c1 Merge final review fix wave: input/focus, world features, pacing, roster detail, Enter semantics  [branch: 77b5e88, 16e75f6; HEAD]
```

### Final whole-branch review fix wave

The final whole-branch review over `512be3d..eb25f76` returned **With fixes**:
one Critical finding (interactive input/focus — gamepad could not select
menus; mouse-click button focus stole arrow-key movement; focused button +
Enter/Space double-fired) and three Important findings (world features never
rendered and sector label off-screen; `EventQueue` clock-origin mismatch
defeated pacing; `chr.list` roster detail lost in `FieldNotes`). All four
were fixed in `77b5e88` with tests. A scoped re-review found one new
Important regression — `MenuPanel` consumed Enter before `MenuController`,
breaking `ENTER`-key execution (combat round-ready), `site.choose` no-op, and
`erase_confirm` default Enter — fixed in `16e75f6` with panel/HUD/Main tests.
The scoped re-review of `16e75f6` returned all findings ADDRESSED, no new
Critical/Important; both commits are merged at `52d16c1`. Controls now match
`README.md`: gamepad D-pad/A selects menus, and combat Enter executes the
round. Remaining minor findings are non-blocking follow-ups listed in
`NEXT.md` §10 "Final whole-branch review additions".

### Measured command results

Import + full Godot suite:

```
$ /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
(exit 0; fresh-worktree asset import)

$ /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot \
    -s res://tests/harness/run_tests.gd 2>&1 | tee /tmp/opencode/plan2_full.log
54 files, 380 passed, 0 failures
$ grep -c "SCRIPT ERROR" /tmp/opencode/plan2_full.log
0
```

Exit 0, zero `SCRIPT ERROR` lines, zero leaked-instance warnings. Baseline at
`df27b58` was 53 files / 361 passed; `godot/tests/test_fr_coverage.gd` added
two tests (`test_fr_rows_are_95_unique_and_linked`,
`test_ui_row_links_presentation_tests`) → 54 files / 363 passed; the final
whole-branch review fix wave added 17 tests (13 in `77b5e88` across
`test_ui_core_panels`, `test_main_scene`, `test_hud`, `test_world_scene`,
`test_event_queue`; 4 in `16e75f6` across `test_ui_core_panels`,
`test_main_scene`, `test_hud`) → 54 files / 380 passed.

Cross-engine parity (13 scripts; `PYTHONPATH="$(pwd)/src"` resolves the
worktree's own oracle sources in the shared 3.12 venv):

```
$ GODOT=/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 \
    PYTHONPATH="$(pwd)/src" \
    /home/daniel/projects/wrath/.worktrees/godot-parity/.venv/bin/python tools/parity.py
PARITY OK golden/parity/13_muster.txt
PARITY OK golden/parity/14_roster.txt
PARITY OK golden/parity/15_training.txt
PARITY OK golden/parity/16_credit.txt
PARITY OK golden/parity/18_infirmary.txt
PARITY OK golden/parity/19_outfitter.txt
PARITY OK golden/parity/20_trail.txt
PARITY OK golden/parity/21_combat.txt
PARITY OK golden/parity/22_feats.txt
PARITY OK golden/parity/23_sites.txt
PARITY OK golden/parity/24_scripts.txt
PARITY OK golden/parity/25_quests.txt
PARITY OK golden/parity/26_tribunal.txt
```

Exit 0; 13/13 `PARITY OK` (`13..26` except 17). Re-verified at final HEAD
`52d16c1`: 13/13 `PARITY OK`, exit 0.

Content check and Python oracle:

- Godot: `test_contentload.gd::test_check_validates_pack` passes
  `ContentLoad.check("res://content")` (prints `Validated 48 registry files;
  1 anchor suites.`); `test_content_pack.gd::test_full_pack_audit` passes
  `ContentAudit.audit(regs) == []`; the `Content` autoload runs
  `ContentAudit.audit` in dev/test builds. Focused runs:
  `--filter test_contentload` → `1 files, 9 passed, 0 failures`;
  `--filter test_content_pack` → `1 files, 5 passed, 0 failures`.
- Python oracle `cradle-content-check` (same 3.12 venv with
  `PYTHONPATH="$(pwd)/src"`):
  `Validated 48 registry files; 1 anchor suites.`, exit 0.
- Python oracle pytest: the initial T18 closeout run measured
  `1 failed, 707 passed in 99.94s (0:01:39)` — root cause was that Plan 2 T1
  added the presentation-only `sprite`/`tint` columns to
  `godot/content/presentation/symbols.json` (rows and state variants) without
  updating `tools/build_content.py`, so
  `tests/test_content_pack.py::test_generation_is_reproducible`
  (`tests/test_content_pack.py:75`) re-ran the generator, rewrote
  `symbols.json` without those columns, and failed the byte comparison (the
  committed file was restored manually after the run). Fixed in T18 fix
  round 1: `tools/build_content.py` now emits the `sprite`/`tint` row columns
  (explicit mapping for ids 256–264 and 300–324; cycle for menaces id ≥ 325)
  and state-variant `tint`, matching the committed file byte-for-byte.
  T18 fix re-run (same 3.12 venv with `PYTHONPATH="$(pwd)/src"`):
  `708 passed in 92.25s (0:01:32)`, exit 0. Targeted check
  `tests/test_content_pack.py::test_generation_is_reproducible` → `1 passed`;
  no content JSON files changed by the generator or test run. Final
  merged-HEAD (`52d16c1`) re-run: `708 passed in 99.81s (0:01:39)`, exit 0;
  `cradle-content-check` re-verified `Validated 48 registry files; 1 anchor
  suites.`, exit 0.

Headless smoke + xvfb screenshot:

```
$ CRADLE_HOME=/tmp/opencode/s2 /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 \
    --headless --path godot -- --smoke --seed 7
(exit 0; zero SCRIPT ERROR)

$ CRADLE_HOME=/tmp/opencode/s2 xvfb-run -a \
    /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --path godot \
    -- --smoke --seed 7 --screenshot /tmp/opencode/plan2_shot.png
(exit 0; test -s /tmp/opencode/plan2_shot.png -> exit 0)
/tmp/opencode/plan2_shot.png: PNG image data, 1280 x 720, 8-bit/color RGBA, non-interlaced, 79603 bytes
```

Zero `SCRIPT ERROR` lines in both runs; only the benign xvfb V-Sync warning.
The temporary home `/tmp/opencode/s2` was removed after the runs. Re-verified
at final HEAD `52d16c1`: headless smoke exit 0, zero `SCRIPT ERROR`; xvfb
screenshot exit 0, `test -s` exit 0, non-empty PNG 79,603 bytes.

FR coverage + UI reachability:

```
$ /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot \
    -s res://tests/harness/run_tests.gd -- --filter test_fr_coverage
1 files, 2 passed, 0 failures
(exit 0; re-verified at final HEAD 52d16c1; no --import needed)

$ /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot \
    -s res://tests/harness/run_tests.gd -- --filter test_ui_reachability
1 files, 6 passed, 0 failures
```

`docs/fr_coverage.md` keeps all 95 FR rows in their original order with unique
IDs and Godot test links only (existing `.gd` targets; no `../tests/` or
`test_presentation.py` links). `test_ui_reachability.gd` asserts all 17 menu
descriptors are reachable from boot + phase/flow seeds; `test_fr_coverage.gd`
asserts the 95 FR rows are mapped and the three FR-UIX rows link presentation
tests.

CI gates and Linux export:

- `.github/workflows/verify.yml` `godot-verify` (ubuntu,
  `timeout-minutes: 30`) runs: Godot 4.8 download; `--headless --path godot
  --import`; the headless suite with `set -o pipefail`, `tee godot-tests.log`
  and a `SCRIPT ERROR` grep guard; headless `--smoke --seed 7`; `xvfb-run`
  screenshot smoke with `test -s`; Python 3.12 + `tools/parity.py`;
  export-template install; `--export-release "Linux"
  "$PWD/build/linux/cradle.x86_64"`; packaged `./build/linux/cradle.x86_64
  --headless -- --smoke --seed 7`. The existing 3-OS Python `verify` job is
  unchanged. `godot/tests/test_packaging.gd` (5 tests) asserts the preset
  schema and these workflow tokens and passes in the full suite.
- Linux export is **CI-gated**: `~/.local/share/godot/export_templates/4.8.stable/`
  is absent locally, so `--export-release` and the packaged binary smoke were
  not run locally. T17 validated the Linux preset and `include_filter="*.json"`
  with `--headless --path godot --export-pack "Linux" /tmp/opencode/t17_pack.pck`
  (exit 0; 3,136,012-byte PCK containing 48 `content/**/*.json` entries);
  template archive member names remain unverified offline. No PR/push has
  occurred for `godot-plan2`, so remote CI status has not been observed.
- Windows Desktop and macOS presets are committed in
  `godot/export_presets.cfg` (`runnable=false`), not CI-gated (ADR-P9).

Autoloads and sim purity:

- `godot/project.godot` registers exactly four autoloads:
  `Content="*res://autoload/content.gd"`, `Game="*res://autoload/game.gd"`,
  `Saves="*res://autoload/saves.gd"`, `Config="*res://autoload/config.gd"`.
- `test_audits.gd::test_sim_purity` passes in the full suite (`--filter
  test_audits` → `1 files, 3 passed, 0 failures`): scans `res://sim/**`
  (including the 14 directors) for forbidden node/scene/engine-singleton/
  clock tokens and raw int division, and asserts exactly the four autoloads
  in `project.godot`. Sim code is unchanged from Plan 1; content is unchanged
  except the permitted presentation-only `symbols.json` extension;
  `golden/hashes.json` is untouched. Re-verified unchanged at final HEAD
  `52d16c1`: four autoloads intact, content check/audit clean, sim purity
  intact (`test_audits` passes in the full suite; final fix wave touched only
  `godot/**` presentation/tests, no `godot/sim/**`, content, golden, fixture
  or Python oracle edits).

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

Base `476b173` (`main`, Plan 2 PR #6 merged); plan commit `d6d587c` ("Add
Plan 3: Godot rewrite Python removal implementation plan"). Measured code
state (`git rev-parse --short HEAD` at Step 3) is `00d054a` (T3). Four commits
from base to measured state (`git log --oneline 476b173..00d054a`):

```
00d054a Plan 3 T3: set release version 0.3.0
23319d0 Plan 3 T2: retire oracle CI, make verify workflow Godot-only
34f1aac Plan 3 T1: retire Python oracle and cross-engine parity assets
d6d587c Add Plan 3: Godot rewrite Python removal implementation plan
```

Three task commits follow the plan commit (`git log --oneline d6d587c..00d054a`);
T4 adds this evidence section only (docs-only commit on top of `00d054a`).

### Measured command results

- Full Godot suite (`--headless --path godot -s res://tests/harness/run_tests.gd`):
  `55 files, 383 passed, 0 failures`, exit 0, zero `SCRIPT ERROR`, zero leaks
  (from `/tmp/opencode/plan3_full.log`).
- Frozen truth: `git diff --exit-code 476b173..HEAD -- golden/hashes.json
  golden/golden_good.txt golden/golden_evil.txt golden/golden_tribunal.txt
  golden/golden_site_reset.txt golden/advanced_training.txt
  godot/tests/fixtures godot/content` exit 0; four golden campaigns ×3 and
  `advanced_training` passed in the suite; `test_campaigns_gd`
  `1 files, 5 passed, 0 failures`.
- Headless smoke: exit 0, zero `SCRIPT ERROR`.
- xvfb screenshot smoke: exit 0, PNG `1280 x 720` 8-bit/color RGBA,
  79,603 bytes (`file /tmp/opencode/plan3_shot.png`; benign V-Sync warning).
- Linux export (`--export-release "Linux" build/linux/cradle.x86_64`) exit 0;
  packaged `build/linux/cradle.x86_64 --headless -- --smoke --seed 7` exit 0,
  zero `SCRIPT ERROR`/leaks; exported binary is 79,028,712 bytes.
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

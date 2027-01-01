<!-- Version: 0.2.0 | 2026-11-02 -->
# Implementation and verification audit

Prepared by Codex, 2026-11-02. Base: upstream `main` at `872e15c`.
This is an implementation-candidate audit, not a v1.0.0 release certification.
The original design/specification remain authoritative subject to the explicit
[gap decisions](implementation_decisions.md) authorized by the user.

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

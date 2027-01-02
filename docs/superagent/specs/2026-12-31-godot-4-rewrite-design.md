# The Cradle Plateau: The Wrath of Doctor Voss — Godot 4 Rewrite Design

**Version:** 1.0.0 · **Date:** 2026-12-31 · **Status:** Implemented — phases 0–6 closed (game v0.3.0)
**Authority inputs:** Operator interview 2026-12-31 (decisions GD-1…GD-6 below); existing governing docs remain the requirements authority for the game itself — `docs/design_document.md` (Doc 1 v1.0.0), `docs/technical_specification.md` (Doc 2), `docs/implementation_decisions.md` (D01–D22), `docs/fr_coverage.md`. Guidance: `godot-4-game-patterns` knowledge base (Henrique Campos, *Game Development Patterns with Godot 4*), applied by its meta-rule — match the problem to the pattern; never start from one.

## 1. Context and motivation

The game exists as a complete, verified Python 3.12 + tcod implementation (v0.2.0): 5,967 source LOC (4,157 of them a pure, headless, deterministic engine), 48-file JSON content pack, 693 tests, 92.56% engine coverage, four golden replay campaigns locked by RNG and event-stream hashes, 3-OS CI. The engine was deliberately built presentation-blind (C-6, ADR-1) with a planned renderer swap.

This project rewrites the game as a native **Godot 4.8** application with an **isometric 2.5D presentation**, preserving the abstract game logic — rules, content, determinism, command/event contracts, save semantics — with **golden-hash parity** as the acceptance proof. The Python implementation remains in-repo as the parity oracle during development and is removed once parity is proven.

## 2. Operator decisions (2026-12-31)

| ID | Decision |
|---|---|
| GD-1 | Presentation is **isometric 2D** (Godot 2D, isometric TileMapLayer, Y-sorted sprites). |
| GD-2 | Logic preservation is proven by **golden-hash parity**: the port must reproduce the committed RNG and event-stream hashes on the existing golden campaigns. |
| GD-3 | Python stays runnable as the **parity oracle during development**; a final phase removes it and the repo becomes the Godot game. |
| GD-4 | The UI is **redesigned freely** for the isometric presentation (floating panels, mouse + keyboard + gamepad). Supersedes C-2 (keyboard-only v1) and the FR-UIX-001 layout *binding*; the six regions' information content and menus-as-data contract are preserved. |
| GD-5 | Art comes from a **CC0 asset pack** (leading candidate: Kenney isometric family; final pick documented at implementation start), with tinted placeholder fallbacks for uncovered entities. |
| GD-6 | Packaging is **Linux-first**: Linux export built and smoke-gated in CI; Windows/macOS export presets committed but not CI-gated. |

## 3. Goals and non-goals

**Goals.**
1. A Godot 4.8 game, idiomatic in structure (autoload services, signals, Resources, scenes, factories, state-pattern flow), that plays the same game.
2. Golden-hash parity: `golden_good`, `golden_evil`, `golden_tribunal`, `golden_site_reset` (each ×3) and `advanced_training` replay headlessly to the **unchanged** `hashes.json` values.
3. Same command vocabulary, same event semantics, same content pack, same save schema (Python saves loadable).
4. Isometric world presentation with fog-of-war sites, entity views, and a redesigned information-complete UI.
5. Linux CI gates: headless test suite, golden replays, content audit, export build + packaged smoke.
6. All 95 FRs reachable through the new UI; `fr_coverage.md` re-mapped to Godot tests.

**Non-goals (unchanged from Doc 1 §1 plus port-specific).** No rule, content, balance, or string changes — the original docs and D01–D22 stay authoritative; where this spec and Doc 1 conflict on *presentation mechanics*, this spec governs (GD-4). No audio output (D-2 preserved: functional, silent toggle; audio is a possible post-parity polish item, out of scope here). No multiplayer, modding, or save migration. No third-party Godot addons. No Windows/macOS CI gating (presets only, GD-6). No new game features.

## 4. Architecture

### 4.1 Layering (preserves the C-6 invariant, restated for Godot)

```
SIM (plain GDScript, no scene tree)     Godot services + RefCounted classes
  Game autoload: dispatch(cmd) → events; owns GameState Dictionary + Rng
  Directors: RefCounted, injected context, return events or error records
        │ events (typed Dictionaries)          ▲ commands (Dictionary)
        │ read-only projection (deep clone)    │
PRESENTATION (scene tree, fully idiomatic)
  Phase scenes (State pattern), world view (isometric), UI panels,
  entity views (Factory), MenuController (descriptor → command)
PLATFORM
  Saves / Config autoloads, smoke & CLI modes, export packaging
```

The seam that matters for parity is unchanged from the Python engine: **commands in, events out, projection out, sim blind to presentation**. A source-scan audit test (the heir of the Python AST import-direction test) enforces sim purity: no file under `godot/sim/` may `extends Node` (or any node type) or reference the scene tree, autoloads other than its injected context, `Input`, `Engine`, `OS`, `Time`, or scene resources.

### 4.2 The idiomatic/parity reconciliation (ADR-P5)

Scene tree, autoloads, signals, Resources, factories, and state-pattern flow are used everywhere they pay. The one deliberate constraint: **mutable simulation state stays a plain Dictionary** inside the `Game` autoload, not in entity nodes, because (1) per-command transactional rollback needs bit-faithful deep clones (`Dictionary.duplicate(true)`), (2) golden hashes require auditable draw ordering and event payloads, (3) headless testing without a scene tree keeps the sim suite fast and deterministic. Entity *views* are scenes; entity *state* is data. This is the standard idiom for deterministic turn-based games in Godot and follows the Campos meta-rule.

### 4.3 Autoloads (Singleton, ch05 — kept to four)

| Autoload | Responsibility |
|---|---|
| `Content` | Loads and freezes the 48 JSON registries (from `res://content/`), thaws rows into typed `Resource` definitions (`ItemDef`, `MenaceDef`, `FeatDef`, `StrainDef`, `ProfessionDef`, `PostDef`, `MapDef`, `ScriptDef`…), replicating Python's exact load order (group order, then path order within group). Read-only discipline + tests. Runs the content audit in dev/test modes. |
| `Game` | Session service: the verb→Callable dispatch table with phase gating, tick stamping, `menu_id` tracking, bounded event log (512), phase transitions, `project()` read-only deep clones, `events_received` signal (Observer, ch06). Wires directors with injected context (dependency injection, ch03). |
| `Saves` | Slot 0–4 + backup/restore I/O in `user://` (honoring a `CRADLE_HOME`-style override for tests), atomic writes, schema validation, erase-confirmation flows. |
| `Config` | `config.json` persistence: `window_scale`, `time_lag`, `sound`, `debug` (same fields as today), plus presentation-safe additions only. |

### 4.4 Scene flow (State pattern, ch08)

A `Main` scene hosts phase scenes: Boot → MainMenu → Post → Trail → Site → Encounter/Combat → Tribunal (plus Demo as scripted playback through the normal path, ADR-6 preserved). Each phase scene implements `enter()`/`exit()` slates that connect/disconnect signals and toggle processing — the book's state discipline. Transitions are driven by phase-change events from the sim, never by presentation polling.

### 4.5 Determinism kernel (the core of GD-2)

- **`Mt19937.gd`** — bit-exact port of CPython's `random.Random`: `init_by_array` seeding from a non-negative int seed, tempered `genrand_int32`, `getrandbits(k)` (32-bit word, right-shifted for k < 32), CPython's `_randbelow` rejection loop (`k = n.bit_length()`, draw until `< n`), `randint(a,b) = a + _randbelow(b-a+1)`, `randrange(n) = _randbelow(n)`. Snapshot format identical: `{version:3, internal:[625 ints], gauss:null, tick, caller, log}` — Python saves restore and vice versa. Validated against vector fixtures generated from the Python oracle (seeds 7, 1, 2, 2³²−1; draw sequences for `d100`, `dice(n,d)`, `chance`, `pick` over ranges including rejection-loop edges).
- **`Rng.gd`** — the `SeededRng` equivalent: the four draw methods (`d100`, `dice`, `chance`, `pick`), append-only draw log `{tick, caller, dist, result}`, `checkpoint()`/`rollback()` (state array copy + log length), `replay_hash()` = sha256 over concatenated decimal draw results. `session.new` reseeds from the engine seed, resetting tick/caller — identical to today.
- **`PyJson.gd`** — canonical serializer replicating `json.dumps(payload, sort_keys=True, separators=(",", ":"))`. An audit test asserts event payloads contain only ASCII strings, ints, bools, lists, and dicts (no floats, no non-ASCII), so Python and Godot byte-identical serialization is achievable and stays achieved. sha256 via `HashingContext`.
- **Event-stream hashing** — the sim harness hashes all returned events with `SAVE_WRITTEN` payloads blanked (host-path neutrality), exactly as `simcli` does today.
- **Transactional dispatch without exceptions** — each dispatch: clone state (`Dictionary.duplicate(true)`), checkpoint RNG, validate envelope, run handler; handlers return either events or an error record (`DomainError`/`ContentError`/`SaveError`/`InvariantBreach` equivalents carrying `.verb`/`.reason` data). On error: restore clone + checkpoint, emit a single `ERROR` event. Observable behavior identical to the Python try/except boundary; property tests port (rejected commands mutate nothing and consume no draws).

### 4.6 Porting conventions for Python semantics

- **Division**: Python `//` (floor) and `/` (true division) — sim code uses `py_floor_div`/`py_div` helpers; a static audit test flags raw `/` between two ints in `godot/sim/`.
- **Rounding**: Python `round()` is banker's rounding (used in LOS ray-tracing and rank modifiers) — `banker_round()` helper, unit-tested at .5 boundaries; GDScript's `round()` is half-away-from-zero.
- **Sorting**: Python `sorted()` with tuple keys and stable sort order — `sort_custom` comparators replicate tuple lexicographic order; insertion-order discipline (Dictionary order) is preserved by construction; registry iteration order is locked by fixtures.
- **Sets**: `Layer.flags` and various `set(...)` uses — replaced with sorted-array normalization at the boundary where Python normalized via `sorted()`.
- **Dice strings** (`"1d3"` etc.) — parsed at content load by a dedicated parser; parsed values are fixture-compared against the oracle.
- **Int-keyed dicts** (`expedition.ranks`, `combat.assign`) — live state keeps int keys (native in Godot); stringification happens only at the JSON save boundary, exactly as Python does.

## 5. Engine services (sim, reorganized)

The domain decomposition stays as Doc 2 §8.3 ruled it; the plumbing is idiomatic. Directors are `RefCounted`, constructed by `Game` with injected context (state, rng, content, text lookups, sinks), each returning events or error records:

`Creation`, `Roster`, `Training`, `Credit`, `Outfitter`, `Infirmary`, `Timekeep`, `Trail`, `Sites` (progressive maps, doors, LOS, traps, exits), `Scripts` (the site DSL interpreter — closed verb list `msg, menu, combat, give_item, take_item, set_flag, damage, mp_zero, transport, award_con, award_xp, journal_hint, infamy, ending` and gates `flag, not_flag, once, item, not_item, dead_set`, plus the ~20 special-prompt scenes), `Encounters`, `Combat` (tactics, assignment, round resolution, ballistics, aftermath), `Feats` (effect router — Strategy, ch10), `Body`, `Quests`, `Tribunal`, `Persistence` (snapshot/validate/restore, site snapshots), `Support` (lookup guards, thaw, party, require).

Command envelope, verb vocabulary, phase sets, event types (`MSG/MENU/STATE/MAP/COMBAT/SFX_FLAG/SAVE_WRITTEN/ENDING/ERROR`), and tick semantics are ported as-is and locked by the contract tests. Saves reproduce the schema-version-1 document: lossless engine snapshot + §6.4 envelope with cross-validation.

**Content relocation (ADR-P6).** The 48 JSON files move to `godot/content/` (same files, same names); the Python oracle reads them via a path parameter (small, justified supporting change to `contentload`/`main`/`simcli`). Golden scripts and `hashes.json` move to a repo-root `golden/` directory read by both suites (Python test paths updated). One canonical copy of each; zero drift.

## 6. Presentation (GD-1, GD-4)

### 6.1 World view

- Isometric `TileMapLayer` per map: province 75×50 (camera-follow, sector labels A–E/I–V, posts/rest-houses/sites as building sprites), 11 sites × 30×24 (fog-of-war: only explored cells render, driven by the projection), ziggurats 18×9, Deeps 30×15 with lava tiles. Terrain sets: trails, badlands, swamp, escarpment, rivers; site interiors (walls, floors, doors, panels, traps, lava, crystal).
- Entity views: `MemberView`, `MenaceView`, `AutomatonView` scenes spawned by Factory nodes (ch07 pattern: exported product scene, target container, `created` signal), Y-sorted. A presentation-only **sprite mapping registry** extends `symbols.json` rows with `sprite` + `tint` columns (ADR-1's anticipated extension; the engine never reads it). State variants (mummified, sleeping, down, ranks) reuse the existing variant system as sprite/tint swaps.
- Combat presentation: rank columns (Front/Middle/Back), per-member tactic assignment, round resolution animated from the `COMBAT` event stream — an event queue (ch13) paced by `time_lag` (0–9, default 4, persisted).

### 6.2 UI (redesigned, information-complete)

Control scenes around the world view: member cards (HP/MP, six-area body-status widget — the surgeon's diagram modernized), scrolling field-notes log, data-driven menu panel rendering the same `menus.json` descriptors (digit keys remain accelerators; mouse click and gamepad focus navigate; every option emits the identical command dict), inspect/figures panel, outfitter listing (12-at-a-time paging preserved as behavior), save-slot and utilities screens, debrief/score view. A plain `MenuController` class interprets descriptors and typed forms (name entry etc.) into commands — testable headlessly. Semantic input tokens (direction/enter/escape/page/key/text/backspace) remain the internal contract; `InputMap` actions map physical keys, mouse, and gamepad onto them.

### 6.3 Demo, pacing, smoke

Demo/attract replays `demo_script.json` through the normal dispatch path with in-memory save sinks (D22 preserved), triggered at boot menu and after 60 s idle. `--seed N` (default 7), `--smoke` (boot→new→save→continue→exit), and `--screenshot <path>` CLI modes preserved via `OS.get_cmdline_args`; screenshots capture the viewport image (requires a rendering context — CI uses `xvfb-run` on Linux for the screenshot smoke; logic smoke runs fully headless).

## 7. Art (GD-5)

- **Source**: CC0 isometric family; Kenney is the leading candidate (tiles, buildings, characters, monsters, UI, fonts — all CC0). The pick, inventory, and license provenance are documented in `godot/assets/ASSETS.md` at implementation start, extending the repo's asset-licensing discipline.
- **Coverage strategy**: 78 menace types → family silhouettes (Drake, Colossus, Fiend, raiders, megafauna, insect/slime, casters…) + semantic tint variants from color tokens; 15 strains × 6 professions → profession base sprites + strain tints/size variants; 182 items → 8 family icon sets + tier colors; terrain/props from the tileset. Uncovered entities fall back to tinted placeholder shapes — art never blocks logic parity, and the mapping registry keeps later art swaps trivial.

## 8. Testing and verification

- **Custom headless harness, zero third-party addons** (ADR-P7): a ~150-LOC runner executed via `godot --headless` (a `--tests` CLI mode), mirroring the Python suite's structure: fresh isolated home per test, seed 7, all setup through dispatched commands (Doc 2 §12 policy).
- **Ported suites**: `Journey` harness (`do`/`muster`/`settle`/`path`/`walk` BFS routing); golden determinism (4 campaigns ×3 + `advanced_training` vs unchanged `hashes.json`); traces (combat rules, post domain, quest gates, sites & encounters, all-feats); properties (rejection atomicity, deposit rounding, cost-curve anchors); contracts (verb vocabulary, verb×phase matrix, event purity, projection independence, sim-purity source scan); RNG vectors; saveio (round-trip, corruption, atomicity, Python-save loadability); config; contentload (order fixtures); content pack (counts, cross-refs, dimensions, BFS reachability); presentation (descriptor resolution, sprite mapping resolves for every symbol ≥256).
- **Parity workflow**: a parity driver runs identical journey scripts through Python `simcli` and the Godot sim harness and diffs event streams line-by-line; used per-subsystem during phases 1–3, retired at removal. CI runs both suites side-by-side until the removal gate.
- **Coverage-gate substitution (ADR-P8)**: GDScript has no line-coverage tool; the 90% numeric gate does not carry over. The behavioral gates (golden-hash parity, trace breadth, contract tests, 95-FR coverage map) are strictly stronger evidence of behavior preservation; recorded as a conscious substitution, not a silent drop.
- **Performance budget**: the full `advanced_training` replay (8,939 commands) must complete headless in CI within a measured, reasonable budget (target ≤ 5 minutes on a standard runner; measured and recorded in phase 2 — Python's JSON-round-trip clone was slower than Godot's `duplicate(true)`, so this is expected to hold with margin).

## 9. Repository layout and phases

**During transition:** `godot/` (project.godot for 4.8, `content/`, `sim/`, `autoload/`, `scenes/`, `assets/`, `tests/`, `theme/`), repo-root `golden/` (shared scripts + `hashes.json`), Python `src/`, `tests/`, `tools/`, `deploy/` intact and green. After the removal phase, the repo is the Godot game plus docs; game version **0.3.0** (pre-1.0, breaking save changes allowed per C-4 — though none are planned).

| Phase | Content | Gate |
|---|---|---|
| 0 | Godot scaffold, headless CI runner, test harness, content + golden relocation, loader with order parity, content-audit port | ✅ Loader order fixtures match oracle; audit green in Godot. Evidence: T1–T4 on `godot-parity` (`ebfb3cd`, `0133635`, `84bfbca`, `ead2b1a`); `test_contentload.gd` order fixture and `test_content_pack.gd` audit re-run 2027-01-01. |
| 1 | Determinism kernel: `Mt19937`, `PyJson`, sha256, `Rng` | ✅ RNG vector parity; synthetic event-stream hash parity. Evidence: T5–T8 (`1cd38e6`, `569b7af`, `5c989c0`, `a2152d4`); `test_mt19937.gd`, `test_rng.gd`, `test_py_json.gd::test_event_stream_hash_matches_phase1_gate`. |
| 2 | Core sim: state, types, commands, events, errors, support, `Game` dispatch, persistence; `Journey` port | ✅ Short-journey event-stream parity vs oracle (line-diff clean). Evidence: T9–T12 (`a2e6fb3`, `de5c5e0`, `a51f376`, `f243576`); `tools/parity.py` `PARITY OK` from `golden/parity/13_muster.txt` (T13 `7f403a1`) through 13/13 scripts at closeout. |
| 3 | Domain directors in dependency order (creation → roster → training → credit → outfitter → infirmary → timekeep → trail → sites → scripts → encounters → combat → feats → body → quests → tribunal) | ✅ All four golden campaigns ×3 reproduce `golden/hashes.json` exactly (RNG + event-stream hashes, zero ERROR events); `advanced_training` has no `hashes.json` entry and matched the Python-oracle RNG/event hashes (moves 2538, phase/menu `post`). Evidence: T13–T27 merged through `bb481f7` (`cc43f6b`, `f0096d6`; `test_campaigns_gd.gd`); Godot suite 28 files/257 passed, Python oracle 708 passed, parity 13/13 — see `docs/verification_audit.md` "Godot engine parity (Plan 1)". |
| 4 | Presentation: isometric world, entity views + sprite registry, UI panels, MenuController + InputMap, pacing, demo, smoke/screenshot | ✅ All 95 FRs reachable through the new UI; presentation/reachability/integration tests green; smoke + xvfb screenshot verified. Evidence: Plan 2 T1–T16 (`75ab8d9`..`90054d8`, merged `bd5f839`); `test_ui_reachability.gd` (17 descriptors), `test_scene_integration.gd`; `docs/verification_audit.md` "Godot presentation & platform (Plan 2)". |
| 5 | Platform & packaging: slots polish, backup/restore screens, config, Linux export gated in CI (Win/mac presets committed), docs rewrite (README, verification audit, roadmap) | ✅ `fr_coverage.md` re-mapped to Godot tests and enforced by `test_fr_coverage.gd`; Linux export presets + `godot-verify` CI gates wired (`timeout-minutes: 30`, `SCRIPT ERROR` guard, smoke, xvfb screenshot, Linux export; remote CI run pending operator); docs rewritten; 4 autoloads registered with sim purity intact. Evidence: Plan 2 T1–T18 (`fcfb79a`..T18 on `godot-plan2`); `docs/verification_audit.md` "Godot presentation & platform (Plan 2)"; `docs/fr_coverage.md`. |
| 6 | Python removal (src/, tests/, tools/, deploy/, pyproject), oracle CI retired, final verification pass | ✅ Golden hashes unchanged; packaged Linux smoke green; version 0.3.0. Evidence: Plan 3 T1–T4; `docs/verification_audit.md` "Godot Python removal (Plan 3)"; Python oracle files and `golden/parity/` removed; `.github/workflows/verify.yml` Godot-only. |

Phases 1–3 are strictly sequential (each builds on the last); phases 4 and 5 may overlap once phase 3's gate closes. Writing-plans decomposes these into tasks with per-task verification.

Phases 0–6 gates closed (phases 0–3 on `godot-parity`, Plan 1 T1–T28; phases 4–5 on `godot-plan2`, Plan 2 T1–T18; phase 6 on Plan 3 T1–T4); all phases complete at game version 0.3.0.

## 10. ADR register (port decisions)

| ADR | Decision | Supersedes / amends |
|---|---|---|
| ADR-P1 | Isometric 2D presentation in Godot 4.8 (GD-1) | Amends C-1 (tcod/120×40 constraint) — operator 2026-12-31 |
| ADR-P2 | Golden-hash parity via bit-exact CPython MT19937 port + canonical JSON + sha256 (GD-2) | Extends ADR-2 (same PRNG algorithm, ported implementation) |
| ADR-P3 | UI redesigned freely; information content and menus-as-data preserved; input is keyboard + mouse + gamepad (GD-4) | Supersedes C-2 and the FR-UIX-001 layout binding; FR-UIX content preserved |
| ADR-P4 | CC0 asset pack with tint-variant coverage and placeholder fallbacks (GD-5) | New (original had CP437 font only) |
| ADR-P5 | Idiomatic Godot structure with data-oriented sim state: autoload services + Dictionary state + RefCounted directors; scenes for presentation only (§4.2) | Amends ADR-1: the 120×40 frame composer is retired for the Godot renderer; its underlying invariant (sim-blindness, C-6) is preserved and test-enforced |
| ADR-P6 | Content relocated to `godot/content/`, golden data to repo-root `golden/`, shared by both engines during transition | Amends ADR-3 mechanics (content-as-data unchanged; location and single-copy sharing new) |
| ADR-P7 | Custom headless test harness; zero third-party Godot addons | Extends Doc 2 §12 testing policy to Godot |
| ADR-P8 | Coverage-gate substitution: golden-hash parity + traces + contract tests + FR map replace the 90% line-coverage numeric gate | Amends Doc 2 §12 coverage gate — conscious substitution, documented |
| ADR-P9 | Linux-first packaging: Linux export CI-gated; Windows/macOS presets committed, not gated (GD-6) | Amends the 3-OS PyInstaller release gate; cross-OS verification deferred |
| ADR-P10 | Python implementation removed after the parity gate closes (phase 6) | Terminal state of GD-3 — realised by Plan 3 (spec phase 6) |

Original ADR-4 (canonical save model), ADR-5 (money ceilings), ADR-6 (demo as script playback), ADR-7 (roster 30), ADR-8 (feat closure), ADR-9 (transfer removed), ADR-10 (silent sound) carry over unchanged.

## 11. Risks and mitigations

| Risk | Mitigation |
|---|---|
| MT19937 port bug (seeding/rejection edges) | Oracle vector fixtures across seeds and ranges; property tests; earliest phase |
| Canonical JSON drift (floats, escaping, ordering) | Payload-shape audit test (ASCII/int/bool/list/dict only); synthetic stream hash parity in phase 1 |
| Insertion-order or sorted()-order drift feeding draws/events | Registry-order fixtures; comparator porting convention (§4.6); line-diff parity driver |
| Int division / rounding semantic drift | `py_div`/`py_floor_div`/`banker_round` helpers + static audit + boundary unit tests |
| GDScript performance on 8,939-command replay with per-command deep clone | `duplicate(true)` is cheaper than Python's JSON round-trip; measured budget in phase 2, escalation path (targeted clone-on-write) if exceeded |
| Asset coverage gaps (78 menaces, 182 items) | Family-silhouette + tint strategy; placeholder fallback never blocks parity (§7) |
| Presentation completeness (95 FRs through new UI) | FR map re-verification in phase 5; menu descriptors unchanged so every option remains reachable by construction |
| Oracle divergence during transition (accidental Python edits) | Python suite stays green in CI until removal; content/golden shared, never copied |

## 12. Acceptance criteria

| ID | Criterion |
|---|---|
| AC-1 | Determinism: 4 golden campaigns ×3 + `advanced_training` reproduce committed `hashes.json` values, headless, in Linux CI |
| AC-2 | Sim purity: source-scan audit green (no scene-tree/node/platform access in `godot/sim/`) |
| AC-3 | Contracts: verb vocabulary, verb×phase matrix, event purity, projection independence — all green, vocabulary identical to Python |
| AC-4 | Content: audit green against the same 48 files; loader order fixtures match the oracle |
| AC-5 | Saves: round-trip, corruption handling, atomic writes, Python-save loadability, backup/restore, autosave semantics — all tested |
| AC-6 | Presentation: all 95 FRs reachable through the new UI; `fr_coverage.md` re-mapped to Godot tests; keyboard + mouse + gamepad functional |
| AC-7 | Packaging: Linux export builds and packaged smoke passes in CI; Windows/macOS presets committed |
| AC-8 | Removal: Python implementation deleted; docs updated; golden hashes unchanged post-removal; version 0.3.0 |

"Preserving abstract game logic" is defined by AC-1…AC-5 jointly: same commands, same events (hash-equal), same draws (vector-equal), same content, same save semantics.

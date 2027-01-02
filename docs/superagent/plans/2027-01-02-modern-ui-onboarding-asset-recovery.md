# Modern UI, Onboarding, and Asset Recovery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superagent:subagent-driven-development (recommended) or superagent:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the prototype-quality presentation with a modern, coherent isometric CRPG interface; add separate UI and gameplay tutorials plus permanent contextual Help; and produce a fully attributed, non-generative, zero-cash art set that covers the entire game.

**Architecture:** Preserve the deterministic simulation, its 67-command API, the 48-file canonical content pack, save schema 1, and all golden hashes. Rebuild presentation around focused Godot scenes, a shared theme/component system, semantic UI anchors, and a presentation-only onboarding state machine. Acquire CC0/OFL/CC-BY source material into per-batch provenance manifests, normalize 3D and vector sources through a deterministic isometric pipeline, and merge per-batch presentation catalogs without editing the simulation or sharing one mutable asset file between parallel tasks.

**Tech Stack:** Godot 4.8-stable, GDScript, GL Compatibility, existing custom headless test runner, Godot `Theme`/`Control`/`CanvasLayer`/`TileMapLayer`, SVG/PNG, Blender's built-in Python for offline orthographic rendering, and free vector/raster editing tools. No runtime dependency or Godot addon is added. Blender and editors are production tools only; their absence blocks art production until the operator installs or supplies them, and no installer is run implicitly.

**Spec:** The approved product design is embedded in §1 and must be transcribed into `docs/superagent/specs/2027-01-02-modern-presentation-onboarding-assets-design.md` by Task 1. Existing authority: `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`, `docs/design_document.md`, `docs/technical_specification.md`, and `docs/implementation_decisions.md`. The new specification supersedes only presentation/art policy GD-5 and ADR-P4; it does not change game rules or content.

---

## 1. Approved product design

### 1.1 Binding operator choices

- **Modern replacement:** treat the current presentation as a prototype, not a retro style to preserve.
- **Zero cash:** no paid packs, paid tiers, commissions, subscriptions, or asset-store purchases.
- **No generative AI:** no image generation, inpainting, AI upscaling, generated audio, or generated textures. Deterministic rendering, human vector/raster work, and documented procedural shaders are permitted.
- **Vertical slice first:** prove Terminus → trail → Map Room → encounter/combat → return/recovery with both tutorials and final-quality art before bulk production.
- **Audio remains out of scope:** D-2 and the functional-silent sound toggle remain unchanged. This plan covers visual assets only.

### 1.2 UI direction

Use a contemporary 1930s expedition identity: field-journal details, restrained Art Deco geometry, parchment/charcoal/brass colors, and a consistently lit isometric world. Do not imitate a 1930s terminal and do not retain the dense six-region dashboard merely because it exists.

- **Post:** location/objective header, party rail, large service workspace, contextual detail/actions.
- **Trail/site:** world-first layout, compact party rail, objective tracker, minimap/legend, bottom action bar, collapsible FieldNotes journal.
- **Encounter/combat:** separate friendly and enemy ranks, explicit member assignment and target selection, body/status readouts, round summary, Redo, and Execute Round.
- **Inventory/member:** equipment, carried items, prerequisites, comparison, HP/MP, and six-area wounds in one coherent workflow.
- **Overlays/platform screens:** shared components, true modal focus, inert background, consistent Back/Close, and no underlying menu interaction.

### 1.3 UI tutorial and Help

- First launch offers **Start guided game**, **Take interface tour**, and **Skip**.
- A 2–4 minute interactive tour teaches input/focus, party cards and wounds, world/camera/map, objectives/journal/tooltips, and Help/save/configuration.
- Each lesson has one explanation, one spotlight, and one harmless action. Back, Skip, and Replay are always available.
- Hover and keyboard/gamepad focus both show tooltips. F1 opens the current topic from every gameplay screen.
- Help contains controls, icons/statuses, party/equipment, treasury/credit, exploration, combat, wounds, saving, and quest guidance.
- Tutorial state is presentation-side data, never part of the simulation snapshot or canonical save schema.

### 1.4 Guided gameplay tutorial

An optional 15–25 minute guided first expedition uses the real campaign and production commands:

1. Muster six starter members and distinguish roster from expedition.
2. Withdraw member credit into the shared treasury.
3. Buy/read Folio IV; buy and equip one suitable item.
4. Leave Terminus, explain autosave, and traverse the trail.
5. Enter the Map Room, use Look, read the auto-map, and interpret a door/warning.
6. Resolve an encounter; when combat occurs, assign every living member, select tactics/targets, use Redo, and execute a round.
7. Explain HP versus body wounds, found items, and post-only distribution.
8. Return, distribute/sell, heal, inspect training, consult Filmon when his office is available, and manually save.

Guidance observes commands, events, and projections. It adds no bonuses, alternate RNG, disabled encounters, or special combat rules. Players may deviate, skip, disable, save, quit, and resume. Advanced systems receive contextual lessons on first relevance rather than being forced into the first expedition.

### 1.5 Asset production

Use existing Kenney CC0 material selectively; fill gaps with verified free-tier Quaternius and KayKit CC0 meshes, ambientCG/Poly Haven CC0 surfaces, per-item-reviewed Game-icons.net CC-BY icons, and OFL fonts. Author UI, portrait compositions, map ornament, tutorial diagrams, and VFX in-house. Use a fixed 2:1 dimetric camera and shared lighting/palette for Blender→PNG production. Keep every source in quarantine until both license and non-generative provenance pass review.

### 1.6 Measurable outcome

The recovery is accepted only when all of these hold:

- Full Godot suite, content audit, four golden campaigns ×3, advanced training, headless smoke, rendered smoke, Linux export, and packaged smoke pass; golden hashes are byte-identical.
- All 95 FRs remain reachable through the redesigned UI with keyboard, mouse, and gamepad.
- No clipping, unintended panel intersection, invisible focus, or inert-background defect appears in the visual matrix in §8.
- Normal text contrast is at least 4.5:1; large text and essential graphical indicators at least 3:1; no critical state uses color alone.
- At least four of five unfamiliar testers complete the UI-tour tasks and the full guided loop without outside instructions; at least four can explain treasury/credit, carried/equipped/found items, and wound severity.
- Every runtime visual mapping has an existing file and an approved provenance record. No unknown, quarantined, paid-tier, noncommercial, or unreviewed asset ships.
- All 11 sites have distinct landmarks; all 15 strains differ by silhouette/physiology rather than hue alone; all unique bosses have unique source art; all 50 legal strain/profession combinations resolve; all 182 items and 78 menaces resolve to readable presentation mappings; all quest-critical items have unique icons.
- The final set targets **350 unique manifest assets** (79 vertical slice + 89 party/icons + 86 additional menace + 36 early-site + 48 late-site/narrative + 12 tutorial diagrams), with a hard planning ceiling of **375** unless a new reviewed requirement explains an increase. Sprite sheets, atlases, nine-patches, and flipbooks count once; exported frames do not inflate the count. Vertical-slice assets are reused and never counted twice.

---

## 2. Current-state evidence and constraints

- `godot/assets/` contains 287 PNGs and three TTFs, but only 42 distinct PNGs back 112 symbol rows. Eight 8×8 silhouettes cover 78 menaces and eight family icons cover 182 items (`godot/assets/ASSETS.md`).
- No dedicated UI tutorial, gameplay tutorial, Help state, tooltip system, tutorial illustrations, screenshot baselines, custom shaders, music, or sound files were found.
- `godot/ui/hud.gd` currently builds most panels programmatically. `godot/scenes/main.gd` wires services, input, event pacing, demo, and phase scenes.
- Existing documented defects include 1280×720 overlaps, background interaction under overlays, stacked party/foe sprites, mouse-only window-scale access, and wholesale world/member rebuilds.
- A rendered baseline was captured at `/tmp/opencode/cradle-current.png` from the existing Linux binary. It shows repetitive low-contrast world tiles, tiny location text, and no visible HUD. This is evidence for the world/readability audit, not a substitute for capturing every screen from the execution worktree.
- At planning time, `main` has uncommitted changes in `godot/ui/hud.gd` and `godot/tests/test_hud.gd` that isolate HUD panels from the world camera using a `CanvasLayer`. Preserve that user work. Review its behavior and incorporate the fix into the new HUD; never overwrite or discard it for a clean start.

## Global Constraints

- **Toolchain:** Godot `4.8-stable`, renderer `gl_compatibility`, GDScript only for runtime/tools inside Godot. Local executable: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64`; no `godot` alias is assumed.
- **Fresh tree import:** run `"$GODOT" --headless --path godot --import` once before tests, screenshots, or exports that load assets. Commit `.png.import`/`.ttf.import` sidecars; keep `.godot/` and `*.uid` ignored.
- **Behavioral truth:** never edit `golden/hashes.json`, golden scripts, frozen fixtures, simulation rules, RNG, command semantics, event semantics, or the 48 canonical JSON content documents. `godot/content/presentation/symbols.json` remains unchanged; new art uses external presentation catalogs.
- **Simulation purity:** no file under `godot/sim/` gains scene-tree, autoload, input, clock, OS, rendering, or asset access. Presentation communicates through command dictionaries, event dictionaries, and detached projections.
- **Version-only exception:** Task 24 may change `PACKAGE_VERSION` in `godot/sim/engine.gd`; no other sim edit is authorized.
- **Services:** retain exactly four autoloads: `Content`, `Game`, `Saves`, `Config`. Onboarding, catalog, tooltip, and tutorial objects are injected plain objects/Nodes, not new autoloads.
- **Headless compilation:** never rely on bare autoload identifiers in `-s` test code. Preload script paths and instantiate services explicitly. Scene objects expose synchronous `setup()`/`bind()`/`apply()`/`enter()`/`exit()` methods; tests do not depend on `_ready()` delivery.
- **Resource cleanup:** every Node created by a test is freed before return; filtered runs must discover a nonzero file count, report zero failures, and contain zero `SCRIPT ERROR` or leak lines.
- **State setup:** gameplay tests use production commands through `Journey`; pure presentation helpers may use detached projection fixtures copied from production output, never hand-built simulation state.
- **Input:** preserve semantic tokens and identical command dictionaries across digit accelerators, buttons, keyboard, mouse, and gamepad. Camera movement must not dispatch movement commands or shift HUD panels.
- **Persistence:** save schema remains 1; slots remain 0–4 with post-only manual saves. Onboarding uses its own versioned file and cannot overwrite save slots or the demo's isolated sinks. Suspend tutorial observation, progression, and persistence whenever `DemoDriver.is_active()` is true.
- **Observation seam:** Main retains a duplicate of the actual dispatched command and the pre-dispatch projection, collects successful real save writes through the wrapped sink, builds a Task 12 observation with post-dispatch events/projection/menu, and calls the director immediately after `MenuController.consume(events, game.project())`. Hud binds tutorial anchors only after final active-panel visibility is resolved. Modal tutorial input is consumed before `hud.handle_navigation()`; passive coach cards do not consume gameplay input.
- **UI support:** 1280×720, 1920×1080, and 2560×1440; UI scale 100%, 125%, and 150%; long strings wrap or scroll; important information is never truncated.
- **Accessibility:** visible focus, keyboard/gamepad tooltips, reduced motion, readable body type, text/icon redundancy, and no color-only status.
- **Asset rights:** CC0 preferred; OFL for fonts; CC-BY only with per-item attribution; LOC material item-by-item only. Reject unknown, NC, ND, paid-tier, or unapproved share-alike material. CC0 does not clear trademark, publicity, privacy, or endorsement concerns.
- **Provenance:** retain source URL, creator, license/version, evidence snapshot, access/download dates, source hashes, derivative hashes, modifications, tool/recipe, and non-generative evidence. `CC0` alone is not evidence of non-generative authorship.
- **Network conduct:** acquire manually from official pages; one in-flight request per source, no bulk scraping, no retry storms, and no paid-tier downloads. Poly Haven is not scraped. OpenGameArt/itch.io/Wikimedia/museum collections are not bulk-approved.
- **Git:** inspect current state at execution; use an isolated feature worktree; one writer per file; targeted staging; commit after each task; never force-push, reset shared work, clean broadly, merge, or push without separate authorization.
- **Stop gates:** do not start Tasks 18–22 until Task 17's vertical-slice automated and human gates pass. Do not claim human, hardware-gamepad, or cross-platform checks that were not performed.

## 3. File structure and ownership

### 3.1 New presentation/UI units

| Path | Single responsibility |
|---|---|
| `godot/presentation/ui_tokens.gd` | Palette, type, spacing, focus, motion, and scale constants; contrast helpers |
| `godot/ui/components/screen_shell.gd` | Responsive header/navigation/content/sidebar/footer layout |
| `godot/ui/components/modal_shell.gd` | Modal focus, background input blocking, close/return-focus behavior |
| `godot/ui/components/stat_bar.gd` | Labeled HP/MP/XP values with non-color indicators |
| `godot/ui/components/body_diagram.gd` | Six body areas, severity text/icon, selectable detail |
| `godot/ui/components/party_rail.gd` | Party summaries and selection in post/trail/combat modes |
| `godot/ui/components/member_detail.gd` | Attributes, skills, feats, wounds, credit, and status detail |
| `godot/ui/components/inventory_grid.gd` | Carried/equipped/found item presentation and command requests |
| `godot/ui/components/item_compare.gd` | Current-versus-candidate values, prerequisites, and usability |
| `godot/ui/screens/post_screen.gd` | Terminus/post composition and service routing |
| `godot/ui/screens/service_workspace.gd` | Shared service workspace shell and empty/error states |
| `godot/ui/screens/recruitment_workspace.gd` | Recruit, roster, muster, drop, rename, inspect flows |
| `godot/ui/screens/credit_workspace.gd` | Withdraw/deposit and member/treasury balances |
| `godot/ui/screens/outfitter_workspace.gd` | Paged stock, buy/sell, bow/rifle choice, comparison |
| `godot/ui/screens/training_workspace.gd` | Level, three skill trainings, feat learning, costs/errors |
| `godot/ui/screens/exploration_hud.gd` | Trail/site HUD, objective, minimap, action bar, journal |
| `godot/ui/screens/combat_screen.gd` | Encounter choices, ranks, assignments, targets, round review |
| `godot/ui/screens/platform_screens.gd` | Boot, save/continue, utilities, config, debrief/ending composition |
| `godot/presentation/ui_anchor_registry.gd` | Semantic `StringName` → live `Control` registration and rectangles |
| `godot/presentation/tooltip_controller.gd` | Hover/focus tooltip scheduling and topic lookup |
| `godot/ui/onboarding/coach_card.gd` | Goal/why/action/hint/skip presentation |
| `godot/ui/onboarding/spotlight_overlay.gd` | Anchor spotlight without blocking unrelated legal input |
| `godot/ui/onboarding/help_center.gd` | Contextual and browsable Help |

Each screen has a minimal `.tscn` root beside its script. Reusable behavior belongs in the focused files above, not in `hud.gd` or `main.gd`.

### 3.2 New onboarding/platform units

| Path | Single responsibility |
|---|---|
| `godot/platform/onboarding_store.gd` | Atomic versioned onboarding load/save, campaign IDs, and per-slot tutorial snapshots |
| `godot/presentation/tutorial_observation.gd` | Pure before/after command, item, write, wound, and assignment observation DTO builder |
| `godot/presentation/save_write_observer.gd` | Transparent real-save-sink wrapper for successful manual/internal writes |
| `godot/presentation/tutorial_director.gd` | Data-driven UI/guided/contextual step state machine |
| `godot/onboarding/ui_tour.json` | Five interface lessons and semantic anchors |
| `godot/onboarding/first_expedition.json` | Guided route, completion predicates, alternate paths, and copy |
| `godot/onboarding/help_topics.json` | Permanent Help topics and default tooltip copy |
| `godot/onboarding/contextual_lessons.json` | Advanced one-time lessons |
| `godot/tools/visual_audit.gd` | Production-command screen capture and viewport/input audit driver |

### 3.3 New asset units

| Path | Single responsibility |
|---|---|
| `godot/platform/asset_manifest.gd` | Manifest loading, rights/provenance validation, attribution generation |
| `godot/presentation/asset_catalog.gd` | Sorted per-batch catalog merge and symbol/item/party lookup |
| `godot/assets/manifests/*.json` | Per-batch source and derivative provenance; one file owner per batch |
| `godot/assets/catalog/*.json` | Per-batch presentation overrides; no canonical content edits |
| `godot/assets/ASSETS.md` | Acquisition, style, pipeline, inventory, and licensing policy |
| `godot/assets/ATTRIBUTION.md` | Generated CC-BY/OFL/other required notices |
| `art_source/ART_BIBLE.md` | Measurable visual target and per-family design rules |
| `art_source/<batch>/` | Approved source meshes, SVGs, editable files, and license snapshots |
| `tools/art/render_iso.py` | Blender orthographic camera/light/render/export preset |
| `tools/art/README.md` | Exact offline production commands and output contract |

### 3.4 Existing files modified only by integration/closeout tasks

`godot/ui/hud.gd`, `godot/ui/ui_style.gd`, `godot/presentation/sprite_registry.gd`, `godot/scenes/main.gd`, phase scenes, `godot/world/entity_factory.gd`, `godot/world/entity_view.gd`, `godot/world/isometric_world.gd`, `godot/autoload/config.gd`, `godot/project.godot`, `godot/export_presets.cfg`, `.github/workflows/verify.yml`, and existing presentation tests have explicit task owners below. Parallel asset tasks never modify these files.

## 4. Task Order & Dependencies

| Task | Agent | Depends on | Parallel with | Shared-file note |
|---|---|---|---|---|
| 1 — Authority and baseline | implementer | — | — | Owns new spec and `CHANGELOG.md` |
| 2 — Visual audit harness | implementer | 1 | 3 | Owns `main.gd` until integration |
| 3 — Provenance and asset catalog | implementer | 1 | 2 | Owns `sprite_registry.gd` |
| 4 — Design tokens and theme | implementer | 3 | 5 | Owns `ui_style.gd`, tokens, and font manifest |
| 5 — Art bible and deterministic render pipeline | general | 3 | 4 | Offline art/source files only |
| 6 — Responsive components, modal focus, anchors, tooltips | implementer | 2, 4 | 12, 15 | New component files |
| 7 — Party, member, and inventory components | implementer | 5, 6 | 11 | New party/inventory files |
| 8 — Post and service screens | implementer | 7 | 9, 10 | New post/service files |
| 9 — Exploration HUD | implementer | 7 | 8, 10 | New exploration files |
| 10 — Encounter and combat screen | implementer | 7 | 8, 9 | New combat files |
| 11 — Boot, save, config, utilities, ending screens | implementer | 6 | 7 | New platform screen files |
| 12 — Onboarding store and tutorial state machine | implementer | 4 | 6, 15 | New onboarding core files |
| 13 — Help center and interface tour | implementer | 8, 9, 10, 11, 12 | — | Owns Help and `ui_tour.json` |
| 14 — Guided first expedition | implementer | 13 | — | Owns `first_expedition.json` |
| 15 — Vertical-slice asset batch | general | 5 | 6, 12 | Owns vertical-slice manifest/catalog/assets |
| 16 — Integrate new UI, art, and onboarding | implementer | 2, 8, 9, 10, 11, 13, 14, 15 | — | Sole writer of `hud.gd`, phase scenes, world views, config after Task 2 |
| 17 — Vertical-slice verification and human gate | general | 16 | — | Playtest and visual evidence |
| 18 — Party, item, feat, status, command asset batch | general | 17 | 19, 20, 21, 22 | Owns party-items manifest/catalog/assets |
| 19 — Complete menace asset batch | general | 17 | 18, 20, 21, 22 | Owns menace manifest/catalog/assets |
| 20 — D1–D5 environment asset batch | general | 17 | 18, 19, 21, 22 | Owns early-sites manifest/catalog/assets |
| 21 — D6–D11 and narrative asset batch | general | 17 | 18, 19, 20, 22 | Owns late-sites/narrative files |
| 22 — Advanced contextual lessons and diagrams | implementer | 17 | 18, 19, 20, 21 | Owns contextual lesson files |
| 23 — Full visual/input/performance/export hardening | implementer | 18, 19, 20, 21, 22 | — | CI/export/project settings |
| 24 — Attribution, documentation, version, closeout | implementer | 23 | — | Docs, version stamps, generated notices |

**Waves:** W1={1}; W2={2,3}; W3={4,5}; W4={6,12,15}; W5={7,11}; W6={8,9,10}; W7={13}; W8={14}; W9={16}; W10={17}; W11={18,19,20,21,22}; W12={23}; W13={24}. Every same-wave task has disjoint write paths. Shared files are serialized through the dependencies shown.

## 5. Common verification commands

Run from the feature worktree root:

```bash
export GODOT=/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64
"$GODOT" --headless --path godot --import
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_name
"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd
CRADLE_HOME=/tmp/opencode/cradle-smoke "$GODOT" --headless --path godot -- --smoke --seed 7
CRADLE_HOME=/tmp/opencode/cradle-shot xvfb-run -a "$GODOT" --path godot -- --smoke --seed 7 --screenshot /tmp/opencode/cradle-shot.png
```

For every focused test command, record the discovered file count, failures, exit code, and absence of `SCRIPT ERROR`/leaks. Never regenerate golden hashes or fixtures to make a change pass.

---

### Task 1: Authority, preservation, and measured baseline

**Files:**
- Create: `docs/superagent/specs/2027-01-02-modern-presentation-onboarding-assets-design.md`, `CHANGELOG.md`
- Modify: `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md` (add a forward link and supersession note for GD-5/ADR-P4 only)
- Read: current uncommitted `godot/ui/hud.gd`, `godot/tests/test_hud.gd`; `NEXT.md`; all governing specs

**Interfaces:**
- Produces the specification and ADR addendum consumed by every later task.
- Adds ADR-P11 modern context-specific UI; ADR-P12 presentation-only onboarding; ADR-P13 zero-cash non-generative multi-source asset pipeline; ADR-P14 per-batch catalogs/provenance; ADR-P15 human vertical-slice gate.

- [ ] **Step 1: Establish an isolated worktree without discarding current work**

Invoke `using-git-worktrees` at execution. Inspect `git status --short --branch`, worktrees, recent commits, and active decisions. Leave the dirty root untouched. Create the feature worktree from the current committed HEAD and record the root's CanvasLayer diff in the Task 16 brief; do not commit someone else's uncommitted changes implicitly.

- [ ] **Step 2: Measure the committed baseline**

Run the import, full suite, headless smoke, and xvfb screenshot commands from §5. Record actual file/pass/failure counts, elapsed time, golden status, executable version, screenshot path, and any pre-existing failure in the new spec's baseline appendix. Do not copy the historical `55 files, 383 passed` claim as a current result.

- [ ] **Step 3: Write the approved specification**

Transcribe §1 verbatim in substance, plus current-state evidence, architecture boundaries, UI screen contracts, tutorial acceptance targets, asset source/license policy, asset budget, visual matrix, and stop/go gates. Include the screenshot observation without claiming it represents screens not captured.

- [ ] **Step 4: Record architectural decisions**

Add ADR-P11…P15 with context, decision, rationale, consequences, status, and links to this recovery spec. In the old spec, mark GD-5/ADR-P4's tint/placeholder coverage policy superseded by ADR-P13/P14; preserve GD-1…GD-4, GD-6, D-2, all parity requirements, and all historical records.

- [ ] **Step 5: Start the changelog**

Create:

```markdown
# Changelog

## 0.4.0-dev — 2027-01-02

### Changed
- Began a presentation-only modernization of UI, onboarding, and visual assets.

### Preserved
- Deterministic simulation, command/event contracts, content pack, save schema, and golden hashes.
```

- [ ] **Step 6: Commit the authority and baseline**

```bash
git add docs/superagent/specs/2027-01-02-modern-presentation-onboarding-assets-design.md docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md CHANGELOG.md
git commit -m "Define modern presentation and asset recovery"
```

---

### Task 2: Reproducible visual audit harness

**Files:**
- Create: `godot/tools/visual_audit.gd`, `godot/presentation/visual_audit_args.gd`, `godot/tests/test_visual_audit.gd`
- Modify: `godot/scenes/main.gd` (CLI entry only), `README.md` (capture command)

**Interfaces:**
- `VisualAuditArgs.parse(args: Array) -> Dictionary` returns `{enabled: bool, output_dir: String, states: Array[String], error: String}`.
- `VisualAudit.capture_viewport(viewport: Viewport, path: String) -> Error` waits for `RenderingServer.frame_post_draw` and writes a PNG.
- `VisualAudit.run(main: Node, output_dir: String, states: Array[String]) -> int` drives production commands and returns nonzero on a failed command or write.
- CLI: `--visual-audit <directory> [--visual-state boot,post,outfitter,trail,site,encounter,combat,save,config]`. Default is all nine baseline states.

Each state runs in a **fresh engine and fresh isolated home**, never from the preceding capture. Define prefixes `P` = `session.new` + `chr.add` for members 1–6; `T` = `P` + `post.leave`; `S` = `T` + six `trail.move S` + three `trail.move W` + `menu.choose {option_key:"Y",mode:"saved"}` + `site.look`; the final Look must emit a `MAP` event.

| State | Production-command construction | Required assertion before capture |
|---|---|---|
| `boot` | no commands | phase/menu `boot` |
| `post` | `P` | phase/menu `post`, six members |
| `outfitter` | `P` + `menu.choose {option_key:"3"}` | menu `outfitter` |
| `trail` | `T` | phase/menu `trail` |
| `site` | `S` | phase `site`, map `site01`, final `site.look` emitted `MAP` |
| `encounter` | replay unmodified `golden/golden_good.txt` commands from a fresh seed-7 engine until phase first becomes `encounter`, then stop before the next command | phase/menu `encounter`; no ERROR |
| `combat` | encounter construction + `enc.fight` | phase `combat`, living party nonempty |
| `save` | `P` + `menu.choose {option_key:"S"}` | menu `save_slots`; no post-combat state |
| `config` | `T` + `menu.choose {option_key:"G"}` | menu `config` |

A failed command, unexpected phase/menu/map, or empty required party fails the audit without writing a misleading screenshot. Golden files are read-only inputs and are never regenerated.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_visual_audit`

- [ ] **Step 1: Write failing parser and capture-state tests**

Test omitted flags, valid directories, duplicate states, unknown states, missing directory argument, deterministic state ordering, and failed command propagation. Assert that the trail capture path includes `trail.move` and site capture includes `site.look`; the existing post-only smoke is not accepted as visual coverage.

- [ ] **Step 2: Run the focused test and confirm RED**

Run the Verify command. Expected failure: the two new scripts cannot be preloaded. Confirm the runner discovered `test_visual_audit.gd` and emitted no unrelated script error.

- [ ] **Step 3: Implement strict argument parsing**

```gdscript
const STATES := ["boot", "post", "outfitter", "trail", "site", "encounter", "combat", "save", "config"]

static func parse(args: Array) -> Dictionary:
	var result := {"enabled": false, "output_dir": "", "states": STATES.duplicate(), "error": ""}
	var index := args.find("--visual-audit")
	if index < 0:
		return result
	result.enabled = true
	if index + 1 >= args.size() or str(args[index + 1]).begins_with("--"):
		result.error = "--visual-audit requires a directory"
		return result
	result.output_dir = str(args[index + 1])
	return result
```

Extend this implementation to parse `--visual-state`, split on commas, reject duplicates/unknowns, and preserve `STATES` order rather than user order.

- [ ] **Step 4: Implement real viewport capture**

```gdscript
func capture_viewport(viewport: Viewport, path: String) -> Error:
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty():
		return ERR_CANT_ACQUIRE_RESOURCE
	return image.save_png(path)
```

Use `Journey`/production commands for state setup, isolated `CRADLE_HOME`, seed 7, fixed viewport 1280×720, and a two-frame settle after the last command. Name files `<state>-1280x720-s100.png`.

- [ ] **Step 5: Wire the CLI without changing smoke semantics**

Main invokes the audit only when `enabled` is true, prints one line per attempted capture, prints a completion/failure summary, and exits with the audit result. Existing `--smoke` and `--screenshot` behavior stays unchanged.

- [ ] **Step 6: Run tests and capture the baseline**

Run the focused tests, then:

```bash
CRADLE_HOME=/tmp/opencode/cradle-visual-home xvfb-run -a "$GODOT" --path godot -- --seed 7 --visual-audit /tmp/opencode/cradle-visual-baseline
```

Confirm nine nonempty PNGs and visually inspect each. Record concrete clipping, overlap, hierarchy, legibility, and interaction observations in the task report; do not infer appearance from DOM-like node tests.

- [ ] **Step 7: Document and commit**

Add the exact audit command and artifact naming to README, then commit only this task's files.

```bash
git add godot/tools/visual_audit.gd godot/presentation/visual_audit_args.gd godot/tests/test_visual_audit.gd godot/scenes/main.gd README.md
git commit -m "Add reproducible visual audit captures"
```

---

### Task 3: Asset provenance manifests and parallel-safe presentation catalogs

**Files:**
- Create: `godot/platform/asset_manifest.gd`, `godot/presentation/asset_catalog.gd`, `godot/assets/manifests/README.md`, `godot/assets/catalog/README.md`, `godot/tests/test_asset_manifest.gd`, `godot/tests/test_asset_catalog.gd`
- Modify: `godot/presentation/sprite_registry.gd`, `godot/tests/test_sprite_registry.gd`

**Interfaces:**
- `AssetManifest.load_all(directory: String) -> Dictionary` → `{records: Array, errors: Array[String]}`; sorted filenames, duplicate IDs rejected.
- `AssetManifest.validate(records: Array, catalog: Dictionary, final: bool = false) -> Array[String]`.
- `AssetManifest.attribution_markdown(records: Array) -> String`; sorted by creator/title and includes modifications and license links.
- `AssetCatalog.load_all(directory: String) -> Dictionary` → `{outputs: Dictionary, symbols: Dictionary, terrain: Dictionary, items: Dictionary, party: Dictionary, narrative: Dictionary, ui: Dictionary, tutorial: Dictionary, errors: Array[String], output_ids: Array[String]}`. `outputs` is the generic `output_id → runtime resource/metadata` table; typed indexes contain only references into it.
- `AssetCatalog.output(id: String) -> Dictionary` returns a detached output record or `{}`; `resource_path(id: String) -> String` is the shared consumer lookup.
- `SpriteRegistry._init(regs: Dictionary, catalog: Dictionary = {})` remains source-compatible.
- `SpriteRegistry.resolve_combat(symbol_id: int, states: Array = []) -> Dictionary` resolves the separate combat plate while `resolve()` resolves the world sheet.
- `SpriteRegistry.item_sprite(registry_name: String, family: String, tier: int, item_id: String = "") -> Dictionary`.
- `SpriteRegistry.profession_sprite(profession: String, strain_kind: String, strain_id: String = "") -> Dictionary` retains `sprite`/`tint`/`scale` and adds `layers: Array[String]` and `portrait_layers: Array[String]` for runtime modular composition.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_asset`

- [ ] **Step 1: Define the manifest and catalog contracts**

Each manifest is JSON with `schema_version: 1` and `records`. Every record contains:

```json
{
  "id": "quaternius.ruins.wall_01",
  "status": "quarantine",
  "kind": "mesh",
  "title": "Exact source object name",
  "pack": "Ultimate Modular Ruins Pack",
  "creator": "Quaternius",
  "item_url": "https://quaternius.com/packs/ultimatemodularruins.html",
  "accessed_at": "2027-01-02",
  "rights": {
    "type": "CC0",
    "version": "1.0",
    "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
    "evidence_path": "art_source/licenses/quaternius-ultimate-modular-ruins.md",
    "attribution_text": ""
  },
  "original": {"file_path": "art_source/vendor/ruins/wall_01.glb", "sha256": "64-lowercase-hex"},
  "derivatives": {
    "outputs": [{
      "output_id": "iso.ruins.wall_01",
      "path": "godot/assets/sites_early/ruins_wall_01.png",
      "sha256": "64-lowercase-hex",
      "dimensions": [256, 256],
      "pivot": [128, 224]
    }],
    "operations": ["orthographic-render", "crop"],
    "recipe": "blender -b art_source/style_target.blend -P tools/art/render_iso.py -- --object wall_01"
  },
  "non_generative_evidence": "Editable source mesh and creator source files inspected",
  "review": {"period_style": "approved", "reviewer": "recorded-name", "reviewed_at": "2027-01-02"}
}
```

The loader must reject malformed source or derivative hashes, unknown license types, missing evidence, empty non-generative evidence, absent attribution for CC-BY, duplicate output IDs, and derivative outputs whose runtime files do not exist. Every catalog `output_id` must match one derivative record; its catalog path and development/CI SHA-256 must match that derivative's `path` and `sha256`. Dimensions and pivot are required for sprite sheets/layers; frame rectangles are required for flipbooks. `final=true` additionally rejects any referenced quarantined/rejected record and any `placeholder: true` mapping.

Catalog files contain only presentation data:

```json
{
  "schema_version": 1,
  "outputs": {
    "menace.scuttler.world": {
      "path": "res://assets/menaces/scuttler_world.png",
      "kind": "sprite_sheet",
      "dimensions": [1024, 256],
      "frame_size": [256, 256],
      "frames": {"idle": [0, 1], "hit": [2]},
      "pivot": [128, 224],
      "tint": "fen"
    },
    "menace.scuttler.combat": {
      "path": "res://assets/menaces/scuttler_combat.png",
      "kind": "sprite_sheet",
      "dimensions": [1024, 512],
      "frame_size": [512, 512],
      "frames": {"idle": [0, 1]},
      "tint": "fen"
    },
    "party.body.club_stock": {"path": "res://assets/party/club_stock.png", "kind": "layer", "layer_order": 0, "pivot": [128, 224]},
    "party.profession.white_hunter": {"path": "res://assets/party/white_hunter.png", "kind": "layer", "layer_order": 10, "pivot": [128, 224]}
  },
  "symbols": {"325": {"world": "menace.scuttler.world", "combat": "menace.scuttler.combat"}},
  "terrain": {"trail": {"output": "terrain.trail", "tile_size": [256, 128], "region": [0, 0, 256, 128], "y_offset": 0}},
  "items": {"folio_IV": {"output": "item.folio_iv", "tint": "parchment"}},
  "party": {"club_stock:white_hunter": {"layers": ["party.body.club_stock", "party.profession.white_hunter"], "portrait_layers": ["party.body.club_stock", "party.profession.white_hunter"], "scale": 1.0}},
  "narrative": {"ending_good": {"output": "narrative.sun_mind"}},
  "ui": {"panel": {"output": "ui.panel", "nine_patch_margins": [24, 24, 24, 24]}},
  "tutorial": {"body_locations": {"output": "tutorial.body_locations"}}
}
```

This is a schema fragment, not a valid complete catalog: validation tests must reject it until records for `terrain.trail`, `item.folio_iv`, `narrative.sun_mind`, `ui.panel`, and `tutorial.body_locations` are also present. All referenced outputs in shipped typed indexes must exist in `outputs`. `frames` are zero-based rectangles derived from `frame_size`; `idle`, `walk`, `hit`, `attack`, `dead`, and `heal` are the only animation names in this plan. Party layers compose in ascending `layer_order` with a common pivot. Terrain metadata feeds TileAtlas; narrative/UI/tutorial indexes feed their respective controllers. No consumer infers animation, region, pivot, or layer data from a filename.

- [ ] **Step 2: Write failing validation and merge tests**

Cover: sorted merges; duplicate keys in every typed index; duplicate provenance/output IDs; missing files; source and derivative hash mismatch; unknown tint; missing frame/region/pivot/layer metadata; invalid layer ordering; dangling typed-index output references; CC0 accepted; CC-BY without attribution rejected; OFL license text required; quarantined asset referenced; final placeholder rejected; legacy `SpriteRegistry.new(regs)` behavior unchanged; world and combat overrides resolve separately; party layer order is stable; catalog override changes only the intended row.

- [ ] **Step 3: Run both test files and confirm RED**

Run `--filter test_asset` and confirm both files are discovered and fail on missing classes. Run existing `test_sprite_registry` to establish its pre-change result.

- [ ] **Step 4: Implement the loaders and validators**

Use `DirAccess.get_files_at`, sort filenames, parse with `JSON.parse_string`, and return errors rather than exceptions. Merge `outputs` first, validate every typed-index reference, then expose detached lookups. Use `FileAccess.file_exists` and `FileAccess.get_sha256` for development/source and derivative validation. Never read `art_source/` at runtime; exported games load only catalog runtime metadata/files, while source evidence is checked in development/CI.

- [ ] **Step 5: Add catalog overrides to SpriteRegistry**

Resolve in this order: exact catalog symbol/item/party entry → existing `symbols.json` row/family logic → existing placeholder. Preserve sorted state-variant application and existing glyph/fg/bg behavior. `resolve()` reads a symbol's `world` output, `resolve_combat()` its `combat` output, item lookup its item output, and party lookup its ordered layers. Catalog entries may replace presentation metadata but never symbol IDs, glyph IDs, content names, or simulation values.

- [ ] **Step 6: Generate attribution from data**

Implement `attribution_markdown()` so CC-BY entries read:

```text
“Icon title” by Author, via Game-icons.net, <item URL>, CC BY 3.0, <license URL>; recolored/cropped.
```

OFL entries include copyright, font name, reserved-font-name note when present, and the bundled OFL path. Sorting and newline termination must be deterministic.

- [ ] **Step 7: Run tests and commit**

Run `test_asset`, `test_sprite_registry`, and `test_content_pack`. Confirm no canonical content file changed, then commit the task files.

---

### Task 4: Design tokens, typography, and accessible theme

**Files:**
- Create: `godot/presentation/ui_tokens.gd`, `godot/theme/cradle_theme.tres`, `godot/tests/test_ui_tokens.gd`, `godot/assets/manifests/fonts.json`
- Modify: `godot/ui/ui_style.gd`
- Vendor after provenance approval: `godot/assets/fonts/Limelight-Regular.ttf`, `godot/assets/fonts/CourierPrime-Regular.ttf`, their `.import` sidecars, copyright/OFL files; retain `Kenney Future.ttf` for body UI

**Interfaces:**
- `UiTokens.scaled(value: int, ui_scale: float) -> int`.
- `UiTokens.contrast(foreground: Color, background: Color) -> float`.
- `UiTokens.make_theme(ui_scale: float = 1.0) -> Theme`.
- Existing static `UiStyle.build_theme(palette)` and `UiStyle.apply(root, palette)` remain valid; add optional trailing `ui_scale: float = 1.0` to both and delegate to `UiTokens.make_theme(ui_scale)`.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_ui_tokens`

- [ ] **Step 1: Write failing token and contrast tests**

Test accepted scales `1.0`, `1.25`, `1.5`; reject others; body text ≥16 px at scale 1; focus outline ≥2 px; touch/click targets ≥36 logical px; normal text pairs ≥4.5:1; large text and icons ≥3:1; theme font sizes scale exactly once.

- [ ] **Step 2: Run the test and confirm RED**

Confirm failure because `ui_tokens.gd` and the new font assets do not exist.

- [ ] **Step 3: Define the visual tokens**

```gdscript
const INK := Color("17191c")
const PANEL := Color("24282e")
const PANEL_RAISED := Color("30363d")
const PARCHMENT := Color("f2e7ce")
const MUTED := Color("c9c0b1")
const BRASS := Color("d0a75e")
const TEAL := Color("62b6b2")
const DANGER := Color("f07167")
const SUCCESS := Color("8fc97f")
const FOCUS := Color("f2c14e")
const BODY_FONT_SIZE := 18
const SMALL_FONT_SIZE := 16
const HEADING_FONT_SIZE := 28
const LOCATION_FONT_SIZE := 36
const SPACE_UNIT := 8
const MIN_TARGET := 36
```

Use panel/parchment for normal text, muted only where its measured contrast passes, brass for accents rather than paragraphs, and icon+text for danger/success. Limelight is display-only; Courier Prime is report/folio text; Kenney Future is controls/body.

- [ ] **Step 4: Implement WCAG relative-luminance contrast**

```gdscript
static func _linear(channel: float) -> float:
	return channel / 12.92 if channel <= 0.04045 else pow((channel + 0.055) / 1.055, 2.4)

static func contrast(foreground: Color, background: Color) -> float:
	var lf := 0.2126 * _linear(foreground.r) + 0.7152 * _linear(foreground.g) + 0.0722 * _linear(foreground.b)
	var lb := 0.2126 * _linear(background.r) + 0.7152 * _linear(background.g) + 0.0722 * _linear(background.b)
	var light := maxf(lf, lb)
	var dark := minf(lf, lb)
	return (light + 0.05) / (dark + 0.05)
```

- [ ] **Step 5: Vendor fonts with license evidence**

Use official `google/fonts` OFL sources for Limelight and Courier Prime. Record item URLs, copyright, OFL 1.1 text, access date, hashes, and reserved font names in the Task 3 manifest format. Do not rename modified font software contrary to an RFN. No generated or AI-upscaled font is permitted.

- [ ] **Step 6: Build the Theme and compatibility facade**

Define Button normal/hover/pressed/focus/disabled, Panel/PanelContainer, Label, LineEdit, ScrollContainer, TabContainer, Tooltip, and separator styles. Focus must remain visible against both panel and world backgrounds. `UiStyle.build_theme(palette, ui_scale)` returns the shared Theme, `UiStyle.apply(root, palette, ui_scale)` applies it to the supplied root, and both preserve existing two-argument/static callers.

- [ ] **Step 7: Verify and commit**

Run token tests, `test_asset_manifest`, and existing HUD/panel tests. Validate `fonts.json` through `AssetManifest`. Import assets, inspect one rendered button/focus sample, and commit targeted files.

---

### Task 5: Art bible and deterministic 3D→2D pipeline

**Files:**
- Create: `art_source/ART_BIBLE.md`, `art_source/licenses/`, `art_source/style_target/`, `art_source/style_target/manifest.json`, `tools/art/render_iso.py`, `tools/art/README.md`, `godot/tests/test_art_pipeline.gd`
- Create non-runtime study renders under `art_source/style_target/renders/`; they are not exported and do not count toward the final runtime asset budget unless Task 15 explicitly promotes an approved output into its own catalog/manifest

**Interfaces:**
- Ground tile output: 256×128 PNG, transparent outside the diamond.
- World character/prop output: 256×256 PNG or horizontal flipbook, pivot `(128, 224)`, feet/footprint on the same ground origin.
- Combat portrait plate: 512×512 PNG, consistent orthographic close-up and transparent/approved background.
- UI icon source: SVG with 64×64 viewBox, 4 px minimum stroke, 4 px safe padding; runtime PNG 64×64.
- Blender CLI: `blender -b <scene.blend> -P tools/art/render_iso.py -- --object <name> --output <file.png> --size 256`.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_art_pipeline`

- [ ] **Step 1: Write the measurable art bible**

Specify 2:1 dimetric projection, camera azimuth 45°, elevation 30°, fixed orthographic scale per object class, warm key light from screen upper-left, cool low-intensity fill, one shadow direction, parchment/charcoal/brass UI palette, restrained material saturation, no uncontrolled bloom, and final-size silhouette review. Include exact examples for Terminus, Map Room, White Hunter, Ratling, Basalt Colossus, Folio IV, HP/MP icons, and combat screen.

- [ ] **Step 2: Record approved acquisition sources and restrictions**

Use these official pages, accessed serially and manually:

| Source | Approved use | Restriction |
|---|---|---|
| `https://quaternius.com/packs/ultimatemodularruins.html` | Ruin/site meshes | CC0; restyle to period/biome |
| `https://quaternius.com/packs/stylizednaturemegakit.html` | Free Standard vegetation/rocks | Exclude Pro/Source/paid content |
| `https://quaternius.com/packs/universalbasecharacters.html` and `universalanimationlibrary.html` | Free Standard human bases/animations | Do not budget paid animations or wardrobe |
| `https://quaternius.com/packs/animateddinosaurs.html` | Lost-world creatures | CC0; verify selected source files |
| `https://kaylousberg.com/game-assets/resource-bits` | Expedition props | CC0 |
| `https://kaylousberg.com/game-assets/characters-skeletons` | Free skeleton tier | Exclude EXTRA tier |
| `https://ambientcg.com/list` and `https://docs.ambientcg.com/license/` | CC0 surfaces/decals | Prefer documented scan/photo creation methods |
| `https://polyhaven.com/license` | Selected CC0 surfaces/models | Manual selection; no scraping |
| `https://game-icons.net/` | Per-item SVG icons | Treat as CC BY 3.0 unless the item proves otherwise |
| LOC WPA/travel/exploration collections | Period reference | No image ships without item-level rights evidence |

Exclude OpenGameArt, itch.io, Wikimedia, Pixabay, Smithsonian, NGA, and Met assets from bulk sourcing. Any exceptional item requires its own reviewed rights and provenance record.

- [ ] **Step 3: Quarantine and approve the first source batch**

Download only the selected free objects from official pages into `/tmp/opencode/wrath-art-quarantine`. Save the untouched archive hash and contemporaneous license-page wording. Inspect editable source files and creation-method evidence. Copy only approved sources into `art_source/style_target/`; create manifest records with status `approved`. Reject unclear or generated material rather than silently using it.

- [ ] **Step 4: Implement the Blender export preset**

The script must select exactly the requested object/collection, apply the fixed camera/light settings, set transparent RGBA PNG, disable color-management surprises by recording the chosen view transform, write the configured dimensions, and print input/output hashes. Do not use image generation, inpainting, neural upscale, nondeterministic denoising, wall-clock filenames, or random seeds.

- [ ] **Step 5: Produce the style-target package**

Produce one Terminus scene, one Map Room scene, six starter-profession images, Ratling, Basalt Colossus, Voss, Folio IV, twelve representative icons, one nine-patch panel, one button state set, and one combat VFX flipbook. Each study gets final-size crops in the art bible and an approved source/provenance record in `art_source/style_target/manifest.json`. Studies remain outside the exported game; Task 15 must review and explicitly promote any reused final output.

- [ ] **Step 6: Write and run dimensional/provenance tests**

Assert every study output's dimensions, alpha channel, pivot metadata, approved source record, and reproducible recipe. Assert no file under `art_source/` is referenced by an exported runtime catalog. Render the same object twice into `/tmp/opencode/art-repeat-a.png` and `/tmp/opencode/art-repeat-b.png`; compare SHA-256 values. If Blender's build introduces nondeterminism, compare decoded RGBA bytes and record the exact tolerated metadata difference instead of weakening visual review.

- [ ] **Step 7: Inspect and commit**

Open the rendered images, not just their filenames. Reject inconsistent scale, crop, lighting, palette, or silhouette before committing. Commit source scenes, licenses, scripts, outputs, manifests, and tests with targeted paths.

---

### Task 6: Responsive screen shell, modal focus, semantic anchors, and tooltips

**Files:**
- Create: `godot/ui/components/screen_shell.gd/.tscn`, `modal_shell.gd/.tscn`, `stat_bar.gd/.tscn`, `body_diagram.gd/.tscn`
- Create: `godot/presentation/ui_anchor_registry.gd`, `tooltip_controller.gd`
- Create: `godot/tests/test_screen_shell.gd`, `test_modal_shell.gd`, `test_ui_anchors.gd`, `test_body_diagram.gd`

**Interfaces:**
- `ScreenShell.setup(ui_scale: float = 1.0, asset_catalog: Dictionary = {})`, `set_content(content: Control)`, `set_sidebar(sidebar: Control)`, `set_header(header: Control)`, `set_footer(footer: Control)`, `apply_viewport(size: Vector2)`.
- `ModalShell.open(content: Control, title: String, return_focus: Control = null)`, `close()`, signal `closed`; only the top modal accepts input.
- `UiAnchorRegistry.register_anchor(id: StringName, control: Control)`, `unregister_anchor(id: StringName, control: Control)`, `anchor_rect(id: StringName) -> Rect2`, `has_anchor(id: StringName) -> bool`.
- `TooltipController.bind(control: Control, topic: StringName)`, `unbind(control: Control)`, `show_topic(topic: StringName, anchor: Control)`, `hide_tip()`.
- `BodyDiagram.apply(body: Dictionary)`; area keys are exactly `head`, `torso`, `arm_r`, `arm_l`, `leg_r`, `leg_l` when supplied by the production projection.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_screen`

- [ ] **Step 1: Write failing responsive and modal tests**

At all six viewport/scale combinations in §8, assert content minimums are honored, long strings wrap, scrolling appears where needed, no sibling rectangles intersect, and header/footer remain visible. Modal tests assert background `mouse_filter` cannot pass input, focus enters the modal, Tab stays inside, Escape closes only the top modal, and focus returns to the invoking control.

- [ ] **Step 2: Write failing anchor/tooltip/body tests**

Register two controls, resolve their global rectangles, replace one registration, free it, and assert stale lookups fail closed. Show the same tooltip by hover and by keyboard/gamepad focus. Apply Okay/Injured/Broken/Gone and assert each area exposes text plus shape/icon, not color alone.

- [ ] **Step 3: Run tests and confirm RED**

Run filters `test_screen`, `test_modal`, `test_ui_anchors`, and `test_body_diagram`; record each nonzero file count and expected missing-script failures.

- [ ] **Step 4: Implement containers and modal stack**

Use anchors plus `MarginContainer`, `VBoxContainer`, `HBoxContainer`, `GridContainer`, `ScrollContainer`, and minimum sizes. Do not position panels with hard-coded screen rectangles. Put HUD controls under the camera-isolated `CanvasLayer`. Use an explicit modal stack; set the obscured layer inert rather than merely hiding its visuals.

- [ ] **Step 5: Implement semantic anchors**

```gdscript
var _anchors: Dictionary = {}

func register_anchor(id: StringName, control: Control) -> void:
	var existing = _anchors.get(id)
	if is_instance_valid(existing) and existing != control:
		push_error("Duplicate live UI anchor: " + str(id))
		return
	_anchors[id] = control

func anchor_rect(id: StringName) -> Rect2:
	var control = _anchors.get(id)
	if not is_instance_valid(control):
		_anchors.erase(id)
		return Rect2()
	return control.get_global_rect()
```

Registration replaces an old anchor only after unregistration or invalidation; duplicate live IDs are test failures because they make tutorials nondeterministic.

- [ ] **Step 6: Implement tooltips and body semantics**

Use a 400 ms hover delay, immediate display on focus, Escape/Back dismissal, viewport-edge flipping, and no tooltip capture of gameplay input. Body areas use labeled head/torso/arm/leg silhouettes and severity words; reduced-motion mode removes pulsing.

- [ ] **Step 7: Verify and commit**

Run all four filters, the existing HUD tests, and one xvfb capture of a modal at 1280×720/150%. Free all test Nodes and commit.

---

### Task 7: Party, member detail, and inventory components

**Files:**
- Create: `godot/ui/components/party_rail.gd/.tscn`, `member_detail.gd/.tscn`, `inventory_grid.gd/.tscn`, `item_compare.gd/.tscn`
- Create: `godot/tests/test_party_rail.gd`, `test_member_detail.gd`, `test_inventory_grid.gd`

**Interfaces:**
- `PartyRail.setup(mode: StringName = &"post", sprite_registry = null)`, `apply(projection: Dictionary)`, `set_selected(column: int)`, signal `member_selected(column: int)`.
- `MemberDetail.setup(sprite_registry = null)`, `apply(member: Dictionary)`, `set_help_controller(controller)`.
- `InventoryGrid.setup(sprite_registry = null)`, `apply(member: Dictionary, found_items: Array)`, signal `item_action_requested(command: Dictionary)`.
- `ItemCompare.compare(current: Dictionary, candidate: Dictionary, member: Dictionary) -> Dictionary` returns labeled deltas and prerequisite reasons without mutating state.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_inventory_grid`

- [ ] **Step 1: Capture production fixtures through commands**

Use `Journey` to start seed 7, muster six, withdraw funds, buy Folio IV and equipment, and inspect members. Save detached projections as test-local fixtures only after deriving them from production commands; do not hand-build simulation state.

- [ ] **Step 2: Write failing presentation tests**

Assert six party slots, empty-slot state, name/profession/level, HP/MP current/max, wounds, column number, selected/focused state, and Dead/Hollowed text. Inventory tests distinguish equipped/in-use, carried, and found undistributed items; show nine-item capacity; flag Unusable with the actual prerequisite reason; compare values; and emit unchanged production command dictionaries.

- [ ] **Step 3: Run tests and confirm RED**

Run all three filters and confirm the new component scripts are missing rather than getting a vacuous green.

- [ ] **Step 4: Implement PartyRail and MemberDetail**

Use the injected catalog-backed SpriteRegistry with profession+strain fallback; call `profession_sprite(profession, strain_kind, strain)` for party layers and `item_sprite(registry, family, tier, item_id)` for exact item icons. Party rail modes are `post`, `trail`, and `combat`; combat additionally exposes assigned tactic and target. Register anchors `party.member.<column>`, `party.member.<column>.hp`, `.mp`, `.wounds`, and `.portrait`.

- [ ] **Step 5: Implement inventory and comparison**

Every action emits its existing verb (`post.use_item`, `post.distribute`, `post.trade`, `shop.buy`, `shop.sell`) with the same actor/args as MenuController. Display cost, value, requirements, current equipment, and capacity before confirmation. Folio reading remains post-only; tonic target selection remains explicit.

- [ ] **Step 6: Verify visuals and tests**

Run the three filters, then existing `test_outfitter_panel` and `test_hud`. Capture six cards and an item comparison at 1280×720 and 1920×1080; inspect long names, 150% scale, all wound severities, and focus order.

- [ ] **Step 7: Commit**

Commit only the new components, tests, and derived presentation fixtures.

---

### Task 8: Modern post and service screens

**Files:**
- Create: `godot/ui/screens/post_screen.gd/.tscn`, `service_workspace.gd/.tscn`, `recruitment_workspace.gd/.tscn`, `credit_workspace.gd/.tscn`, `outfitter_workspace.gd/.tscn`, `training_workspace.gd/.tscn`
- Create: `godot/tests/test_post_screen.gd`, `test_service_workspaces.gd`

**Interfaces:**
- `PostScreen.setup(regs: Dictionary, palette, menu_controller, sprite_registry = null)`, `apply(projection: Dictionary, events: Array)`, signal `command_requested(command: Dictionary)`; the registry is forwarded to party/member/inventory/service views.
- Every workspace implements `bind(context: Dictionary)`, `apply(projection: Dictionary, events: Array)`, `anchor_id() -> StringName`, and emits `command_requested`.
- Existing `MenuController` remains the authority for descriptor interpretation and typed forms; workspaces supply views and focus targets, not duplicate command rules.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_post_screen`

- [ ] **Step 1: Write failing post navigation tests**

Drive boot→new with production commands. Assert the initial empty expedition explains why muster is first; Chapter exposes roster/recruit/add/drop/rename/inspect; Credit exposes withdraw/deposit; Outfitter preserves 12-row pages and bow/rifle subchoice; Infirmary, Debrief, Use Item, Distribute/Trade, Perform, Leave, Save, and Utilities remain reachable.

- [ ] **Step 2: Write failing command-equivalence tests**

For every current `post` and `chapter` descriptor option, compare the new screen's emitted dictionary with MenuController's dictionary byte-for-byte. Include malformed form cancel, recruit reject, kit full, insufficient funds, unusable equipment, and deposit share presentation; assert the view displays errors without mutating the projection.

- [ ] **Step 3: Run tests and confirm RED**

Run both new filters and `test_ui_reachability` as the existing behavior baseline.

- [ ] **Step 4: Implement the post composition**

Location header shows post name, day, treasury, score, current objective, and Save/Help. Party rail stays on the left at wide sizes and becomes a horizontal scroll strip at 1280×720/150%. The center hosts one service workspace at a time. The right/detail region appears only when it adds relevant information.

- [ ] **Step 5: Implement service workflows**

Recruitment separates roster from expedition and explains column numbers. Credit shows each member's line and the shared treasury before/after a proposed transaction. Outfitter shows stock, shopper, capacity, prerequisites, comparison, cost, and treasury in one view. Training shows XP/cost gates, exactly three skill selections, repeated-skill diminishing values, feat cost/slots, and errors. Use Item handles folios, tonics, and equipment with clear targets.

- [ ] **Step 6: Verify reachability and appearance**

Run both new filters, `test_ui_reachability`, `test_scene_integration`, and the existing post-related traces. Capture post, recruit, credit, outfitter, member, and training states. Inspect every image for clipping, hierarchy, and command clarity.

- [ ] **Step 7: Commit**

Commit the six screens and their tests; do not modify `hud.gd` in this task.

---

### Task 9: World-first trail and site HUD

**Files:**
- Create: `godot/ui/screens/exploration_hud.gd/.tscn`, `godot/ui/components/minimap.gd/.tscn`, `godot/ui/components/objective_card.gd/.tscn`, `godot/ui/components/action_bar.gd/.tscn`
- Create: `godot/tests/test_exploration_hud.gd`, `test_minimap.gd`

**Interfaces:**
- `ExplorationHud.setup(mode: StringName, sprite_registry = null)`, `apply(projection: Dictionary, events: Array)`, `set_journal_open(open: bool)`, signal `command_requested(command: Dictionary)`; the registry feeds party and minimap icons.
- `Minimap.apply(map_projection: Dictionary, player_position: Array)`, `set_legend_visible(visible: bool)`.
- `ObjectiveCard.apply(objective: Dictionary)`; `ActionBar.apply(menu_descriptor: Dictionary, input_device: StringName)`.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_exploration_hud`

- [ ] **Step 1: Write failing trail/site tests**

Assert the world receives the largest region, party rail remains readable, current sector/position is legible, trail is always mapped, site cells remain blank until explored, Look updates only revealed cells, map features have distinct icons+labels, and FieldNotes retains errors/results while collapsed state shows the latest important event.

- [ ] **Step 2: Write failing input-separation tests**

Camera pan/zoom changes no simulation command and never shifts HUD controls. Arrow/numpad/3-E-S-W movement emits exactly `trail.move` or `site.move`; clicking a UI button emits no world movement; gamepad focus prompts match the active device; every current trail/site menu descriptor remains reachable.

- [ ] **Step 3: Run tests and confirm RED**

Run both new filters plus existing world and HUD tests for baseline behavior.

- [ ] **Step 4: Implement exploration layout and minimap**

Use a compact top location/objective bar, left party rail, bottom ActionBar, and collapsible right journal. The minimap provides terrain/site/post/rest icons, a player marker, explored-state mask, and an on-demand legend. Do not reveal hidden panels or unexplored site cells.

- [ ] **Step 5: Implement context actions and terrain readability**

Trail exposes movement, Inspect, Perform, Use Tonic, Camp/Rest, Config, Help; site exposes Look, Listen continuation, Pick Lock, Spot/Disarm/Leave Trap, scripted choices, Exit, Config, Help as legal. Terrain uses shape/texture plus color; sector labels meet contrast requirements and do not shrink below the small-font token.

- [ ] **Step 6: Verify captures and regressions**

Run new filters, `test_hud`, `test_scene_integration`, trail/site traces, and visual audit trail/site states at all six viewport/scale combinations. Inspect hidden-panel secrecy, fog-of-war, camera isolation, and long FieldNotes messages.

- [ ] **Step 7: Commit**

Commit only exploration components and tests.

---

### Task 10: Encounter and combat workflow

**Files:**
- Create: `godot/ui/screens/combat_screen.gd/.tscn`, `godot/ui/components/rank_board.gd/.tscn`, `godot/ui/components/round_summary.gd/.tscn`
- Create: `godot/tests/test_combat_screen.gd`, `test_rank_board.gd`

**Interfaces:**
- `CombatScreen.setup(regs: Dictionary, menu_controller, sprite_registry = null)`, `apply(projection: Dictionary, events: Array)`, signal `command_requested(command: Dictionary)`; foe portraits use `resolve_combat(symbol_id, states)` and party views use exact strain/profession layers.
- `RankBoard.apply(combat_projection: Dictionary)`, `select_target(rank: int, index: int)`, signal `target_selected(rank: int, index: int)`.
- `RoundSummary.apply(assignments: Dictionary, validation: Dictionary)`, `set_execute_enabled(enabled: bool)`.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_combat_screen`

- [ ] **Step 1: Write failing encounter/combat tests**

Cover Fight/Accept Surrender/Parley/Beg for Mercy/Flee; Front/Middle/Back ranks; K/S/U/D status text; per-member tactics; Fire target rank; Feat performer/target; position changes; fallbacks; broken-limb restrictions; Redo after all assigned; Enter/Execute Round; victory/spoils; defeat/Tribunal transition.

- [ ] **Step 2: Write failing assignment-summary tests**

With zero, partial, and complete assignments, assert Execute state and explanatory text match production behavior. Compare every new action's emitted command with MenuController. Assert party and foe views use distinct formation offsets and never share one world position.

- [ ] **Step 3: Run tests and confirm RED**

Run both new filters and existing combat/encounter tests before implementation.

- [ ] **Step 4: Implement rank board and action workflow**

Friendly party rail occupies one side; foes occupy labeled rank lanes. Selection highlights actor, legal tactics, legal targets, and predicted command summary without presenting guesses as deterministic outcomes. Body diagrams and HP/status remain inspectable. Non-combat encounter choices show current disposition and known consequences without revealing hidden rolls.

- [ ] **Step 5: Implement round review and feedback**

RoundSummary lists each living member's chosen tactic/target/rank, marks unassigned members, offers Redo, and requires the existing Enter/execute semantics. Event playback highlights the acting member/foe and result while respecting `time_lag` and reduced motion. FieldNotes remains available for exact results.

- [ ] **Step 6: Verify behavior and appearance**

Run new filters, `test_combat_view`, `test_hud`, combat/trail traces, and golden campaigns. Capture encounter, partial assignment, complete assignment, round result, surrender, and ending-related combat layouts. Inspect overlapping sprites, status legibility, and 150% scale.

- [ ] **Step 7: Commit**

Commit only combat presentation and tests.

---

### Task 11: Boot, save, utilities, configuration, debrief, and ending screens

**Files:**
- Create: `godot/ui/screens/platform_screens.gd/.tscn`, `godot/ui/components/save_slot_card.gd/.tscn`, `godot/tests/test_platform_screens.gd`

**Interfaces:**
- `PlatformScreens.setup(asset_catalog: Dictionary = {})`, `show_screen(id: StringName, context: Dictionary)`, `apply(events: Array)`, signals `command_requested(command: Dictionary)`, `screen_requested(id: StringName)`, and `new_game_requested(guided: bool)`. Narrative/ending art uses the catalog's `narrative` index.
- Screen IDs: `boot`, `save`, `utilities`, `config`, `debrief`, `ending_good`, `ending_evil`.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_platform_screens`

- [ ] **Step 1: Write failing platform-flow tests**

Boot offers New Guided, New Unguided, Continue, Interface Tour, Demo, Utilities, Configuration, Quit. The two New choices emit `new_game_requested(true/false)` rather than directly changing tutorial storage; Main converts that choice into its pending mode before dispatching the unchanged `session.new` command. Save shows autosave slot 0 separately from manual 1–4, post/member/day/tick summaries, corruption errors, and explicit erase confirmation. Utilities preserve member backup/restore and destructive confirmation. Both endings preserve rewards and play-continues messaging.

- [ ] **Step 2: Write failing configuration tests**

Expose existing window scale 1–3, time lag 0–9, functional-silent sound flag, and debug state; add UI scale 100/125/150 and reduced motion through the integration contract. Every setting is keyboard/mouse/gamepad reachable. Label sound honestly as having no audio output in this version.

- [ ] **Step 3: Run tests and confirm RED**

Run the new filter plus existing save/config/utilities/debrief tests.

- [ ] **Step 4: Implement the shared platform composition**

Use one consistent location/title treatment, primary-action ordering, focus defaults, Back behavior, and modal confirmations. Boot displays one restrained key-art composition rather than the live world filling every pixel. Continue selects a valid recent slot without bypassing existing post-resume rules.

- [ ] **Step 5: Implement save/utility/config/debrief/ending details**

Never allow the attract demo or tutorial to write player slots. Utilities show source/destination and irreversible consequences before dispatch. Debrief presents score/rating and contributing milestones. Endings use unique narrative art, exact canonical text/rewards, and a clear Continue Playing action.

- [ ] **Step 6: Verify and commit**

Run new and existing platform tests; capture all seven screen IDs at reference resolutions; inspect focus and destructive confirmations. Commit only this task's files.

---

### Task 12: Observation DTO, per-slot onboarding snapshots, and tutorial state machine

**Files:**
- Create: `godot/platform/onboarding_store.gd`, `godot/presentation/tutorial_observation.gd`, `save_write_observer.gd`, `tutorial_director.gd`
- Create: `godot/tests/test_onboarding_store.gd`, `test_tutorial_observation.gd`, `test_save_write_observer.gd`, `test_tutorial_director.gd`

**Interfaces:**
- `OnboardingStore.setup(home: String)`, `load() -> Dictionary`, `save() -> Variant`, `set_ui_complete(version: int)`, `start_campaign(play_seed: int) -> String`, `set_active_campaign(key: String)`, `campaign_for_slot(slot: int) -> String`, `record_save(slot: int)`, `refresh_manual_save(slot: int)`, `restore_slot(slot: int) -> bool`, `set_campaign_step(key: String, step: String)`, `set_dismissed(key: String, dismissed: bool)`, `mark_lesson(id: String)`.
- `SaveWriteObserver.wrap(sinks: Dictionary, is_player_context: Callable, on_write: Callable) -> Dictionary` wraps only `save_sink`; `drain_writes() -> Array[int]` returns and clears successful slots. The wrapped callable returns the original result unchanged and records only non-error writes.
- `TutorialObservation.build(command: Dictionary, before: Dictionary, after: Dictionary, events: Array, menu_controller, writes: Array[int], item_definitions: Dictionary) -> Dictionary` produces a detached observation with `success`, `command`, `before`, `after`, `menu`, `before_derived`, and `after_derived`; `item_definitions` is keyed once at boot by canonical item `id` across the four item registries.
- `TutorialDirector.setup(store, anchors, definitions: Dictionary)`, `start_ui_tour() -> bool`, `start_guided(campaign_key: String) -> bool`, `observe(observation: Dictionary) -> Array[Dictionary]`, `observe_ui(action: String, projection: Dictionary, menu_controller) -> Array[Dictionary]`, `current_step() -> Dictionary`, `is_active() -> bool`, `is_modal() -> bool`, `back()`, `skip_step() -> Dictionary`, `dismiss()`, `replay()`, signals `card_changed(card: Dictionary)` and `finished(kind: String)`.
- The director returns presentation actions only. Menu predicates consume `MenuController.ident`, `open_generation`, `options`, `ctx`, `form`, and `phase`, never rendered titles or pixels.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_tutorial`

- [ ] **Step 1: Define versioned current state and per-slot snapshots**

```json
{
  "schema_version": 1,
  "next_campaign_id": 2,
  "active_campaign_id": "campaign-1",
  "ui_tour_version": 1,
  "ui_tour_complete": false,
  "campaigns": {
    "campaign-1": {
      "play_seed": 7,
      "guided": true,
      "current": {"definition_version": 1, "step": "muster.open", "dismissed": false}
    }
  },
  "slot_campaigns": {"0": "campaign-1", "1": "campaign-1"},
  "slot_snapshots": {
    "0": {"campaign_id": "campaign-1", "definition_version": 1, "step": "muster.open", "dismissed": false},
    "1": {"campaign_id": "campaign-1", "definition_version": 1, "step": "save.manual", "dismissed": false}
  },
  "lessons": {"wounds.first": true}
}
```

`start_campaign()` allocates a monotonically increasing presentation-only ID, so same-seed campaigns never collide. Every successful real manual save/autosave calls `record_save(slot)`, which writes the active campaign's current tutorial snapshot for that exact slot. `restore_slot(slot)` activates and restores that slot's snapshot, not the campaign's latest mutable step. A missing snapshot starts unguided presentation rather than guessing. Slot overwrite replaces both binding and snapshot. Demo, tour sandbox, and unguided play perform no campaign/snapshot writes. Onboarding corruption falls back to defaults without touching saves.

- [ ] **Step 2: Write failing branch and persistence tests**

Cover first run, round trip, unknown schema, malformed JSON, atomic recovery, UI-tour version upgrade, two same-seed campaigns, and lesson idempotence. Explicitly test: save at step A → advance/save B → load A restores A; mid-trail quit → slot-0 Continue restores the last post snapshot; slot overwrite; failed save leaves the prior snapshot untouched; and loading A after B never restores B. Assert slot 0–4 game files are byte-identical before/after onboarding operations.

- [ ] **Step 3: Implement atomic storage and snapshot semantics**

Write JSON to a temporary sibling, flush/close, retain `.bak`, and rename using SaveIO conventions. Store under the resolved home outside `saves/` and `backups/`. Capture at write time so internal autosaves match the post state actually saved. After a real successful manual save advances `save.manual`, `refresh_manual_save(slot)` updates only that presentation snapshot so reloading does not repeat the completed save lesson; never refresh an internal autosave after the subsequent trail/site transition.

- [ ] **Step 4: Implement successful-save observation**

The real sink has signature `save_sink.call(slot, doc)` and returns a path or error record. Wrap it without changing that contract:

```gdscript
var wrapped := sinks.duplicate()
var original: Callable = sinks["save_sink"]
wrapped["save_sink"] = func(slot, doc):
	var result = original.call(slot, doc)
	var failed := result is Dictionary and (result as Dictionary).has("__err__")
	if not failed and is_player_context.call():
		_writes.append(int(slot))
		on_write.call(int(slot))
	return result
```

Use a fresh wrapper around the real `Saves.make_sinks()` at composition. DemoDriver's in-memory sinks and the tour sandbox bypass this wrapper. `drain_writes()` supplies the observation's successful slot list; no path parsing is used.

- [ ] **Step 5: Implement the pure observation builder**

Build `before_derived` and `after_derived` independently. Include:
- `used_item_id` and `used_item_family`: resolve `command.args.member` against that projection's `roster`, resolve the one-based numeric `command.args.item` as `member.items[item - 1]`, and resolve `item_id`/family through `item_definitions`; also accept a direct string item ID.
- `bought_item_id` and `bought_item_family` from successful `STATE data.bought` plus item definitions.
- `saved_slots` and `manual_save_written` from successful observed writes; manual means slot 1–4, including writes initiated by `menu.choose`.
- `living_member_ids` from expedition members whose roster vital is not `dead`; `assigned_living_ids` from `combat.assign` intersected with living IDs.
- `wounded_member_ids` where any of six body areas has severity other than `ok`; `needs_infirmary` when any living member has HP/MP below maximum or a non-okay area.
- `declined_member_ids` where `int(decline_applied) > 0`; production uses integer decline stages, so the test must cover the 0→1 transition through production time advancement.

Missing paths produce empty/neutral derived values. Input projections and item definitions are never mutated. `success` is false when any event has `kind == "ERROR"`.

- [ ] **Step 6: Write failing observation and predicate tests**

Use production commands to prove `shop.buy item_no` resolves to `STATE data.bought`, numeric `post.use_item item` resolves Folio IV and equipment, `menu.choose {slot:1}` produces a manual write, internal autosave produces slot 0, failed writes produce no observation, and demo sinks produce no snapshot. Test living assignments, wounds, decline, empty loot, full health, and before/after infamy transitions. Run all four new filters and confirm the new classes are absent before implementation.

- [ ] **Step 7: Implement the bounded declarative predicate grammar**

Support only:

```gdscript
{"all_of": [predicate, predicate]}
{"any_of": [predicate, predicate]}
{"not": predicate}
{"command": {"verb": "chr.add", "args": {"member": 1}}}
{"event": {"kind": "STATE", "data": {"bought": "folio_IV"}}}
{"event": {"kind": "COMBAT", "data_in": {"outcome": ["avoided", "mercy", "fled", "victory"]}}}
{"event": {"kind": "STATE", "data_keys": ["learned"]}}
{"menu": {"ident": "chapter", "open_generation_at_least": 1}}
{"ui": {"action": "open_training"}}
{"value": {"path": "after.expedition.members", "size_equals": 6}}
{"transition": {"before_path": "before.expedition.infamy", "after_path": "after.expedition.infamy", "after_gt_before": true}}
```

`value` supports exactly one operator: `equals`, `not_equals`, `at_least`, `at_most`, `contains`, `in`, `size_equals`, `size_at_least`, `is_empty`, or `not_empty`. Paths traverse the observation with dots. Command/event predicates fail when `success` is false. Missing paths, malformed predicates, unknown operators, and recursion deeper than eight fail closed with a development validation error. No arbitrary script, timers, random draws, or pixel coordinates are permitted.

- [ ] **Step 8: Test the state machine and commit**

Test every operator, `all_of`/`any_of`/`not`, failed-command exclusion, out-of-order legal actions, Back, Skip, Dismiss, Resume, missing anchors, and completion signals. Run all four new filters, persistence/config tests, and golden replays; hashes must remain unchanged. Commit only the observation/store/director files and tests.

---

### Task 13: Permanent Help, tooltips, and the five-lesson UI tour

**Files:**
- Create: `godot/ui/onboarding/help_center.gd/.tscn`, `coach_card.gd/.tscn`, `spotlight_overlay.gd/.tscn`
- Create: `godot/onboarding/help_topics.json`, `ui_tour.json`
- Create: `godot/tests/test_help_center.gd`, `test_ui_tour.gd`

**Interfaces:**
- `HelpCenter.setup(topics: Dictionary, asset_catalog: Dictionary = {})`, `open_topic(id: StringName)`, `open_context(screen: StringName)`, `close()`, signal `closed`; diagram references resolve through the catalog's `tutorial` index.
- `CoachCard.apply(card: Dictionary)`, signals `back_requested`, `skip_requested`, `dismiss_requested`, `help_requested(topic: StringName)`.
- `SpotlightOverlay.show_anchor(id: StringName, blocks_input: bool = false)`, `clear()`.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_ui_tour`

- [ ] **Step 1: Author the Help topic inventory**

Create topics `controls`, `focus_and_forms`, `party_roster`, `hp_mp`, `body_wounds`, `equipment`, `found_items`, `credit_treasury`, `training`, `feats`, `posts_services`, `saving`, `trail_terrain`, `camping`, `site_maps`, `doors_traps`, `encounters`, `combat_rounds`, `combat_ranks`, `quest_filmon`, `infamy`, `aging`, `revival_tribunal`, `planes`, `endings`, `accessibility`, `asset_credits`. Each has title, summary, 3–8 ordered sections, related topic IDs, icon legend entries where relevant, and no rule values that contradict canonical docs.

- [ ] **Step 2: Write failing Help tests**

Every screen context maps to an existing topic; every related ID resolves; F1 opens Help in ≤2 actions; focus enters Help; Back returns to the invoking control; underlying UI is inert; tooltip focus works without hover; long topics scroll; controller prompts match active input.

- [ ] **Step 3: Author the exact UI tour**

| Step | Anchor | Required harmless action | Teaching outcome |
|---|---|---|---|
| `ui.navigation` | `screen.primary_action` | Move focus and return without dispatch | Focus, Enter/A, Escape/B |
| `ui.party` | `party.member.1` | Focus a member and open/close detail | HP/MP, wounds, inspect |
| `ui.world` | `world.viewport` | Pan/zoom camera and open legend | Camera differs from movement; icons |
| `ui.journal` | `objective.card` | Open objective and FieldNotes | Current goal and event history |
| `ui.help_save` | `screen.help` | Open Help, Saving topic, close | F1, autosave 0, manual 1–4, config |

Store concise player-facing copy in JSON. No lesson action buys, moves, saves, deletes, or dispatches gameplay. When launched from boot, Main first constructs an isolated seed-7 presentation sandbox through production setup with in-memory save/read sinks; this setup is not the player's campaign. Exiting or completing the tour frees the sandbox and restores the prior screen/services without writing player slots or onboarding campaign progress. Only `ui_tour_complete` persists.

- [ ] **Step 4: Write failing tour tests**

Run forward/back/skip/replay, first-launch choices, completion version, missing-anchor fallback, resize/scale while visible, input-device switch, and tour interruption by opening Help. Assert no simulation command or RNG draw results from any tour action.

- [ ] **Step 5: Run tests and implement**

Confirm both new filters fail, then implement Help and the spotlight/coach components. Spotlight uses `UiAnchorRegistry.anchor_rect`; if the anchor is absent it shows a nonblocking text card and Help link rather than trapping the player.

- [ ] **Step 6: Verify and commit**

Run both filters, onboarding tests, UI reachability, and xvfb tour captures at all viewport/scale combinations. Inspect spotlight alignment after camera movement and resize. Commit Help, tour data, components, and tests.

---

### Task 14: Guided first-expedition tutorial

**Files:**
- Create: `godot/onboarding/first_expedition.json`, `godot/tests/test_first_expedition.gd`
- Modify: `godot/tests/fixtures/` only by adding production-derived tutorial transcripts, never editing frozen parity fixtures

**Interfaces:**
- Consumes Task 12 predicates and Task 13 coach/spotlight/Help.
- Produces campaign definition ID `first_expedition`, version 1, with 22 independently latched steps below and explicit `all_of`/`any_of` alternatives.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_first_expedition`

- [ ] **Step 1: Author the guided steps and exact completion predicates**

For each of `combat.assign`, `combat.redo`, and `combat.execute`, the stored predicate is `any_of` containing the table's core predicate and this bypass, so non-combat/already-resolved encounters cannot strand the tutorial:

```json
{
  "any_of": [
    {"event": {"kind": "COMBAT", "data_in": {"outcome": ["avoided", "mercy", "fled", "victory"]}}},
    {"all_of": [
      {"value": {"path": "before.phase", "equals": "combat"}},
      {"value": {"path": "after.phase", "equals": "post"}},
      {"event": {"kind": "MSG", "data_in": {"txt_id": ["returned", "hollowed"]}}}
    ]}
  ]
}
```

| Step | Exact core predicate | Guidance requirement |
|---|---|---|
| `muster.open` | `{"menu":{"ident":"chapter","open_generation_at_least":1}}` | Explain roster vs expedition |
| `muster.six` | `{"value":{"path":"after.expedition.members","size_equals":6}}` | Show starter slots 1–6 and column IDs |
| `credit.withdraw` | `{"all_of":[{"command":{"verb":"credit.withdraw"}},{"value":{"path":"after.expedition.treasury","at_least":1}}]}` | Explain member line vs shared treasury |
| `prepare.buy_folio` | `{"event":{"kind":"STATE","data":{"bought":"folio_IV"}}}` | Explain stock/shopper/cost; works with `item_no` |
| `prepare.read_folio` | `{"all_of":[{"command":{"verb":"post.use_item"}},{"value":{"path":"before_derived.used_item_id","equals":"folio_IV"}}]}` | Resolve numeric kit index before dispatch |
| `prepare.buy_equipment` | `{"value":{"path":"after_derived.bought_item_family","in":["armor","weapon","fire","shield"]}}` | Show prerequisites and capacity |
| `prepare.equip` | `{"all_of":[{"command":{"verb":"post.use_item"}},{"value":{"path":"before_derived.used_item_family","in":["armor","weapon","fire","shield"]}}]}` | Distinguish carried from in-use |
| `depart.leave` | `{"all_of":[{"command":{"verb":"post.leave"}},{"value":{"path":"after.phase","equals":"trail"}}]}` | Explain autosave slot 0 |
| `trail.navigate` | `{"value":{"path":"after.world.pos","equals":[34,30]}}` | Suggested route S×6, W×3; accept alternate routes/interruptions |
| `site.enter` | `{"all_of":[{"value":{"path":"after.phase","equals":"site"}},{"value":{"path":"after.world.map_id","equals":"site01"}}]}` | Explain approach and save-state choice |
| `site.look` | `{"command":{"verb":"site.look"}}` | Explain fog/LOS and auto-map |
| `site.inspect` | `{"any_of":[{"command":{"verb":"site.listen_continue"}},{"command":{"verb":"site.choose"}},{"event":{"kind":"MSG"}}]}` | Explain doors, warnings, signs, and scripted inspection |
| `quest.consult` | `{"event":{"kind":"MSG","data":{"txt_id":"DLG-001"}}}` | Consult Filmon if office found; explicit Skip never requires hidden-panel discovery |
| `encounter.resolve` | `{"any_of":[{"command":{"verb":"enc.fight"}},{"event":{"kind":"COMBAT","data_in":{"outcome":["avoided","mercy","fled","victory"]}}}]}` | Explain all five encounter choices |
| `combat.assign` | `{"value":{"path":"after.combat.redo_open","equals":true}}` | Assign every living member; explain tactics/rank/target/wounds |
| `combat.redo` | `{"all_of":[{"command":{"verb":"cmb.redo"}},{"value":{"path":"before.combat.redo_open","equals":true}},{"value":{"path":"after.combat.redo_open","equals":false}},{"value":{"path":"after.combat.assign","is_empty":true}}]}` | Actually use Redo after the initial full assignment |
| `combat.execute` | `{"all_of":[{"command":{"verb":"menu.return"}},{"value":{"path":"before.combat.redo_open","equals":true}}]}` | Reassign every living member after Redo, then execute; if more rounds remain, repeat combat guidance |
| `recovery.return` | `{"value":{"path":"after.phase","equals":"post"}}` | Explain XP division on arrival |
| `recovery.loot` | `{"any_of":[{"command":{"verb":"post.distribute"}},{"command":{"verb":"shop.sell"}},{"value":{"path":"before.expedition.found_items","is_empty":true}}]}` | Distribute/sell when loot exists; empty loot latches automatically |
| `recovery.heal` | `{"any_of":[{"command":{"verb":"post.infirmary"}},{"value":{"path":"before_derived.needs_infirmary","equals":false}}]}` | Heal when needed; full HP/MP and okay body areas latch automatically |
| `recovery.training` | `{"ui":{"action":"open_training"}}` | Inspect training independently of loot/healing observations |
| `save.manual` | `{"value":{"path":"after_derived.manual_save_written","equals":true}}` | Accept direct `session.save` or UI `menu.choose`; contrast autosave/manual/resume |

Each step includes title, one-sentence why, next action, anchor, Help topic, completion predicate, skip behavior, and reconciliation rule. Loot, healing, and training completion latch independently across separate observations; no predicate requires a UI action and gameplay command in the same observation. A combat outcome bypass is evaluated only when its step is active; normal Fight flow reaches assign → Redo → reassignment/execute before recovery.

- [ ] **Step 2: Write a production-command tutorial journey**

Start seed 7, muster using `chr.add` 1–6, withdraw with `credit.withdraw`, buy/read `folio_IV`, buy/equip usable gear, leave with `post.leave`, follow the route using `trail.move`, resolve prompts with production commands, enter/look/explore, and resolve an encounter. On the Fight path, assign all living members, dispatch `cmb.redo`, assert cleared assignments, reassign all living members, then dispatch `menu.return`; repeat encounter/round handling until resolution. Return, recover, emit the presentation action `open_training`, and save through `menu.choose {slot:1}` as well as a separate direct `session.save` test. Reuse golden routing knowledge but do not execute or alter golden files.

- [ ] **Step 3: Write failing tutorial tests**

Assert every step completes from its exact documented predicate, including numeric stock/kit indices and `menu.choose` saves. Prove the Fight path requires initial full assignment → successful Redo → full reassignment → `menu.return`; an Execute attempt while assignments are cleared cannot complete the step. Parley/flee/mercy bypass combat lessons; different usable gear reconciles; empty loot/full health satisfies the recovery alternatives; loot, healing, and `open_training` complete in three consecutive observations; a real total-party defeat producing `returned`/`hollowed` MSGs and a post transition bypasses the active combat step; save-A/advance/save-B/load-A restores A; mid-trail quit restores slot 0's post snapshot; Dismiss suppresses cards; Skip does not disable Help; no tutorial path adds RNG draws.

- [ ] **Step 4: Run the test and confirm RED**

Confirm failure because `first_expedition.json` is absent and validate all step/Help/anchor references.

- [ ] **Step 5: Implement JSON and reconciliation**

Use only Task 12's predicate vocabulary. `recovery.loot`, `recovery.heal`, and noncombat encounter paths use `any_of`; `recovery.training` is an independent UI-observation step; no custom executable GDScript is embedded in JSON. If the current state is already beyond a step, mark it complete and advance to the first unmet applicable step.

- [ ] **Step 6: Verify determinism and tutorial completion**

Run the focused test, full golden campaigns, advanced training, and onboarding tests. Compare RNG/event hashes to unchanged `golden/hashes.json`. Run the guided journey with onboarding enabled and disabled and assert identical simulation transcripts for identical commands.

- [ ] **Step 7: Commit**

Commit tutorial data, tests, and only newly created production-derived transcripts.

---

### Task 15: Final-quality 79-asset vertical-slice batch

**Files:**
- Create: `art_source/vertical_slice/`, `godot/assets/vertical_slice/`, `godot/assets/manifests/vertical_slice.json`, `godot/assets/catalog/vertical_slice.json`, `godot/tests/test_vertical_slice_assets.gd`
- Modify no existing code, canonical content, shared manifest, or shared catalog

**Interfaces:**
- Uses Task 5 camera/render/export contracts and Task 3 catalog/provenance contracts.
- Covers Terminus post, province trail near Terminus, Map Room, starter six, Ratling, Desiccated Sentinel, Renegade Medium, Warden Librarian, Mad Librarian, Storm Brute, Basalt Colossus, Folio IV, core item/status icons, shared UI, and essential VFX.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_vertical_slice_assets`

- [ ] **Step 1: Allocate the exact 79-output budget**

| Category | Outputs | Required coverage |
|---|---:|---|
| Environment | 24 | 8 shared trail/site tiles, 6 Terminus pieces, 8 Map Room pieces, 2 landmarks |
| Party | 12 | 6 profession layers, 5 starter-strain bases (`club_stock`, `lake_folk`, `crag_folk`, `mesa_folk`, `scrub_folk`), 1 shared equipment layer |
| Menaces | 15 | World sheet + combat plate for each of 7 Map Room families, plus one shared wound/status overlay sheet |
| Items/status/UI icons | 16 | Folio IV (1), melee/armor/shield/fire (4), HP/MP (2), Okay/Injured/Broken/Gone (4), Move/Look/Help/Save (4), credit (1) |
| UI | 6 | Panel, header, button set, focus, coach card, modal |
| VFX | 6 | Move, Look, hit, heal, feat, objective complete |
| **Total** | **79** | No duplicate frame counting |

- [ ] **Step 2: Write failing asset coverage tests**

Assert all 79 output IDs exist exactly once, dimensions/pivots match Task 5, every referenced source is approved, every runtime PNG exists, all required vertical-slice symbols resolve without placeholders, and no output is mapped only by an 8×8 Micro Roguelike silhouette. Assert the party set covers the actual starter strains from `starting_tables.json`: Club Stock twice plus Lake-Folk, Crag-Folk, Mesa-Folk, and Scrub-Folk.

- [ ] **Step 3: Produce environment and landmark assets**

Build Terminus as a recognizable expedition post with Club/counter/outfitter landmarks; produce consistent trail/badlands/river/site floor/wall pieces; build Map Room shelves, map table, shrine, plinth, hidden-panel wall, paper piles, and port-and-cheese table. Use approved modular ruins/nature/surface sources and original ornament.

- [ ] **Step 4: Produce party, menace, icon, UI, and VFX assets**

Use modular party sources with readable profession gear and strain physiology. Give each vertical-slice menace a distinct silhouette or equipment attachment; bosses retain unique scale/silhouette. Normalize SVG icon stroke/padding. Author UI and VFX in-house. Do not upscale the old 8×8 sprites.

- [ ] **Step 5: Run provenance and repeat-render checks**

Run the asset tests, regenerate one asset per category, compare decoded output to the committed version, and generate attribution text in memory. Confirm zero unknown/quarantined sources and no paid-tier files.

- [ ] **Step 6: Perform a visual contact-sheet review**

Render all 79 outputs at final display size on light and dark backgrounds. Inspect crops, pivots, contrast, transparent margins, consistent light direction, and text/icon redundancy. Replace failed outputs before proceeding.

- [ ] **Step 7: Commit**

Commit only this batch's source, runtime, catalog, manifest, and test files.

---

### Task 16: Integrate the modern UI, asset catalog, and onboarding

**Files:**
- Modify: `godot/ui/hud.gd`, `godot/ui/hud.tscn`, `godot/ui/menu_panel.gd`, `godot/scenes/main.gd`, phase scenes under `godot/scenes/`, `godot/world/isometric_world.gd`, `entity_factory.gd`, `entity_view.gd`, `member_view.gd`, `menace_view.gd`, `godot/presentation/world_model.gd`, `godot/autoload/config.gd`, `godot/platform/paths.gd`, `godot/presentation/input_map_setup.gd`, `godot/presentation/tile_atlas.gd`, `godot/tools/visual_audit.gd`, `godot/presentation/visual_audit_args.gd`, `godot/project.godot`
- Modify existing presentation/integration/config/input/tile/visual-audit tests as required, including `godot/tests/test_visual_audit.gd`; create `godot/tests/test_modern_integration.gd`
- Preserve and adapt the current root's uncommitted CanvasLayer fix and regression test

**Interfaces:**
- Preserve `Hud.setup(regs, palette, config_service = null, saves_service = null)`, `Hud.apply(projection: Dictionary, events: Array, menu_controller, model: Dictionary, stock_rows: Dictionary = {})`, `handle_token(token, menu_controller)`, `handle_navigation(token) -> bool`, `world_view()`, `active_panel_name()`, and `field_notes_lines()`; add trailing injected services only where required.
- `Config` gains `ui_scale: float = 1.0`, `reduced_motion: bool = false`, `set_ui_scale(value: float) -> Variant`, and `set_reduced_motion(value: bool) -> Variant`; existing config fields/defaults remain unchanged.
- Main constructs `OnboardingStore`, `TutorialObservation`, `SaveWriteObserver`, `TutorialDirector`, `AssetCatalog`, and controllers explicitly; no autoload is added. Tests inject disabled/in-memory onboarding through `injected["tutorial_director"]` and an in-memory store.
- Main holds presentation-only `_pending_guided: bool = false` and `_observation_command`/`_observation_before` fields. `PlatformScreens.new_game_requested(guided)` sets pending mode before dispatch. Only a successful real guided `session.new` allocates/starts a guided campaign; direct test commands default to unguided, and failed/new-demo/tour sessions allocate nothing.
- The same catalog-backed SpriteRegistry is injected into PartyRail, MemberDetail, InventoryGrid, post/exploration/combat screens, and world/entity views. PlatformScreens and HelpCenter receive the merged catalog for narrative/UI/tutorial outputs.
- The merged Dictionary returned by `AssetCatalog.load_all()` is passed to `SpriteRegistry`; TileAtlas consumes its `terrain` index. WorldModel resolves roster rows by `member_id` and extends member entities with `strain`, `strain_kind`, and `profession`; menace entities retain exact `menace_id`/`symbol_id`. MemberView calls `profession_sprite(profession, strain_kind, strain)` and composes `layers`; MenaceView uses world `resolve()`, and CombatScreen uses `resolve_combat()`. Existing model keys remain intact.
- MenuPanel preserves pooled `OptionButton1…N`, `FOCUS_NONE`, and MenuController command routing; add metadata `menu_id`, `option_key`, and `command_verb`. Tutorial menu anchors use `menu_id + option_key`, never paging-sensitive option indices.
- Preserve stable HUD node names `World`, `UiLayer`, `UiRoot`, `MemberPanel`, `MemberScroll`, `MemberCards`, `FieldNotes`, `FiguresPanel`, `CombatView`, `MenuPanel`, `OutfitterPanel`, `DebriefView`, `SaveSlotsPanel`, `UtilitiesPanel`, and `ConfigPanel`, even when their visual children move into new components.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_modern_integration`

- [ ] **Step 1: Write failing phase-routing and preservation tests**

Assert boot/post/trail/site/encounter/combat/tribunal/demo show the intended new screen; all 95 FR mappings remain reachable; overlays block background input; HUD remains fixed while camera moves; party/foe positions are distinct; tutorial and demo cannot write player saves; all current menu commands are unchanged. Separately test New Guided (campaign/coach created), New Unguided (no campaign/coach writes), direct test `session.new` (unguided), failed New (no allocation), and demo/tour isolation.

- [ ] **Step 2: Write failing config/entity/catalog tests**

Round-trip old configs without new fields, persist valid UI scale/reduced motion through both `Config.document()` and `platform/paths.gd::load_config()/save_config()`, reject invalid scales, retain CRADLE_DEBUG behavior, resolve catalog party/item/menace mappings, and fall back safely only for content not yet covered during the vertical slice. Add new config cases in `test_config_service.gd`; leave existing fixture bytes unchanged. Add Main observation tests for direct commands, `menu.choose {slot}`, internal autosaves from New/Leave/arrival/Tribunal, failed saves/loads, neutral manual `_on_events` calls, and demo/tour isolation.

- [ ] **Step 3: Run the tests and confirm RED**

Run new and existing integration/HUD/config/scene tests. Record failures caused by missing wiring separately from any pre-existing baseline defect.

- [ ] **Step 4: Replace Hud composition with focused screens**

Hud becomes a coordinator that owns world + camera-isolated UI layer + current screen + modal/onboarding layers. Remove rectangle placement responsibilities from Hud. Preserve the reviewed user CanvasLayer mechanism and test that the world camera stays on the default canvas while panels use layer 2 and overlays sit above it.

- [ ] **Step 5: Wire Main and input**

Main injects services and routes commands through the existing queue. In `_dispatch_command`, after seed injection and before `game.dispatch(out)`, store `out.duplicate(true)` plus `game.project()` in `_observation_command`/`_observation_before` and begin save-write collection. `_on_events(events)` uses those retained values because its signal carries no command; direct test calls with no retained command use a neutral `{}` command and the current detached projection. After `MenuController.consume(events, game.project())`, build `TutorialObservation` with actual events, before/after projections, menu, drained successful writes, and Content's item definitions, then call `TutorialDirector.observe(observation)` and clear the pending observation.

Wrap the real `Saves.make_sinks()` once with `SaveWriteObserver`; its callback invokes `record_save(slot)` for every successful real manual save and internal autosave, regardless of whether the outer verb was `session.save`, `menu.choose`, `session.new`, `post.leave`, post arrival, or Tribunal. For guided New Game, allocate/start guidance only after dispatch succeeds, then capture the already-written slot-0 snapshot. On Continue, after confirming the loaded events contain no ERROR and before tutorial observation/reconciliation, call `restore_slot(slot)` in `_on_events` so the director evaluates the loaded slot's snapshot. After a successful manual save completes `save.manual`, refresh that manual snapshot only. Failed writes/loads make no onboarding change.

Suspend observation, campaign allocation/snapshots, and onboarding writes while `demo_driver.is_active()` or the interface-tour sandbox is active; DemoDriver continues replacing sinks with its in-memory set. Bind anchors after Hud resolves final panel visibility. A modal tutorial consumes input before `hud.handle_navigation()`; passive cards never intercept input. Tutorial UI actions use `tutorial_action(action: String)`, never unregistered game verbs. F1, input prompts, UI scale, reduced motion, modal stack, and visual-audit states are wired without changing demo/pacing/smoke semantics.

- [ ] **Step 6: Wire assets and eliminate stacked entities**

TileAtlas consumes catalog terrain metadata and consistent pivots; revise its tests for the new source order/dimensions while keeping all twelve terrain keys. WorldModel emits strain/profession identities; MemberView composes catalog party layers; MenaceView uses world sheets; combat/item/member UI uses combat plates and exact item/party lookups. Entity views use formation offsets. MenuPanel adds semantic metadata during `_configure_buttons()` without changing button pooling, names, focus ownership, or command routing. Update only dirty entities/cells instead of rebuilding the whole world/party on every event. Unknown assets produce a development error plus safe fallback; final validation rejects them. Add integration assertions that swapping a test catalog entry changes the actual instantiated MemberView texture/layers and CombatScreen portrait, not just SpriteRegistry's return Dictionary.

- [ ] **Step 7: Verify the integrated vertical slice**

Extend the visual-audit parser/driver from nine baseline states to the 16 core states and six viewport/scale combinations in §8, including good/evil ending capture hooks. Every state uses a fresh engine/home. Use Task 2's P/T/S and encounter prefixes plus:

| New state | Construction and required assertion |
|---|---|
| `post_empty` | `session.new`; phase post, zero expedition members |
| `post_mustered` | `P`; six members |
| `recruit` | `P` + `menu.choose {option_key:"1"}`; menu `chapter` |
| `credit` | `P` + `menu.choose {option_key:"2"}`; menu `credit` |
| `member_inventory` | `P` + `post.inspect {member:1}`; MemberDetail active with member 1 |
| `training` | `P` + presentation action `open_training`; TrainingWorkspace active, no training command required |
| `combat_partial` | encounter prefix + `enc.fight` + one `cmb.attack {actor:1}`; phase combat and `redo_open=false` |
| `combat_ready` | combat prefix + `cmb.attack` for successive living columns 1–6 until all living are assigned; `redo_open=true`, no round executed |
| `help_tutorial` | `P` + presentation action `start_ui_tour`; tutorial overlay visible, simulation transcript unchanged |
| `ending_good` | fresh seed-7 replay of unmodified `golden/golden_good.txt` until `ENDING data.kind=good`; stop and capture that event's frame |
| `ending_evil` | fresh seed-7 replay of unmodified `golden/golden_evil.txt` until `ENDING data.kind=evil`; stop and capture that event's frame |

For all states, a failed command, wrong phase/menu/map/panel, missing expected member, or absent target overlay fails capture. Run the full suite, golden campaigns, advanced training, headless smoke, xvfb smoke, and the complete 96-image visual audit plus ending captures. Capture the entire guided route and inspect it at 1280×720. Confirm zero `SCRIPT ERROR`, leaks, golden drift, or save-schema changes.

- [ ] **Step 8: Commit**

Use targeted staging for the named integration files and tests. Include no unrelated refactor and no user-root changes beyond the deliberately incorporated CanvasLayer behavior.

---

### Task 17: Vertical-slice automated and human acceptance gate

**Files:**
- Create: `docs/playtests/first_expedition_protocol.md`, `docs/playtests/vertical_slice_results.md`, `docs/verification/vertical_slice_visual_audit.md`
- Create screenshot evidence under `docs/verification/vertical_slice/` using the capture harness; commit only approved reference PNGs, not transient caches

**Interfaces:**
- Produces the go/no-go evidence required by Tasks 18–22.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd`

- [ ] **Step 1: Run the complete automated gate**

Run full suite, content audit, golden campaigns ×3, advanced training, headless smoke, 96-image visual matrix from §8, Linux export, packaged smoke, and asset provenance validation with `final=false`. Record commands, counts, elapsed time, failures, and unverified areas.

- [ ] **Step 2: Perform structured visual review**

At each matrix image, record pass/fail for clipping, overlap, contrast, focus visibility, world readability, asset scale/pivot, tutorial spotlight alignment, and action clarity. Fix and recapture every failure before human testing.

- [ ] **Step 3: Administer the UI-tour protocol to five unfamiliar testers**

Without coaching, ask each participant to: change focus using two input methods; inspect a member's wound; identify the next objective; open FieldNotes; find controls; explain autosave versus manual save; change UI scale; resume/replay Help. Record success, time, errors, and hints. A success requires no external explanation.

- [ ] **Step 4: Administer the guided-expedition protocol**

Ask the same or a new five-person unfamiliar cohort to complete muster, funding, folio reading, equipment, departure, Map Room exploration, one resolved encounter, return/recovery, and manual save. Afterward ask them to explain roster/expedition, treasury/credit, carried/equipped/found, HP/wounds, and where to find Help.

- [ ] **Step 5: Apply the stop/go rule**

Go requires ≥4/5 completing both protocols without outside instructions, ≥4/5 correctly explaining each listed concept, zero critical usability defects, and all automated gates green. Otherwise record observed failures, repair the vertical slice through a scoped follow-up, and repeat the affected protocol with a fresh cohort. Do not begin bulk asset production on a failed slice.

- [ ] **Step 6: Commit evidence and the explicit gate decision**

Include dates, tested commit, cohort sizes, actual assistance, and limitations. Human testing not performed means the gate is open and Tasks 18–22 remain blocked; it never means an assumed pass.

---

### Task 18: Party, item, feat, status, and command asset expansion

**Files:**
- Create: `art_source/party_items/`, `godot/assets/party/`, `godot/assets/items/`, `godot/assets/icons/`, `godot/assets/manifests/party_items.json`, `godot/assets/catalog/party_items.json`, `godot/tests/test_party_item_assets.gd`

**Interfaces:**
- Expands Task 3 `party` and `items` catalogs. Reuses Task 15 outputs; adds exactly **89 new unique outputs**: 13 party layers/bases/automata, 51 item icons, and 25 feat/status/command icons.

| Allocation | Final set | Reused vertical-slice outputs | New outputs |
|---|---:|---:|---:|
| Party: 15 strains + 6 profession layers + 3 automata + 1 shared gear layer | 25 | 12 | 13 |
| Item icons: 44 family/tier + 12 quest/unique | 56 | 5 (Folio IV + melee/armor/shield/fire) | 51 |
| Feat/body/command: 12 + 8 + 8 | 28 | 3 (Move/Look/Save) | 25 |
| **Total** | **109** | **20** | **89** |

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_party_item_assets`

- [ ] **Step 1: Write failing full-coverage tests**

Enumerate all 15 strains, six professions, and 50 legal combinations from canonical registries. Assert each resolves to approved modular body/outfit layers, every strain differs by geometry/attachment rather than tint alone, all three automata have unique silhouettes, all 182 item identities resolve, and every quest-critical item below has a unique icon.

- [ ] **Step 2: Complete modular party and automata assets**

Final modular set: 15 strain body/portrait bases, six profession outfit/equipment layers, three automata, and shared gear overlays. Assemble the 50 legal combinations through catalog keys; do not export redundant combination sheets. Include Voss/Wood/Filmon portrait hooks only as narrative references, not party strains.

- [ ] **Step 3: Produce item icons**

| Icon family | Outputs | Variation rule |
|---|---:|---|
| Shields | 5 | Silhouette and rim/profile by tier |
| Armor | 5 | Construction and coverage by tier |
| Fire | 10 | Five bow and five rifle silhouettes |
| Melee | 10 | Knife/cudgel/axe/spear/sword families across tiers |
| Radium tonics | 3 | Bottle geometry plus labeled strength bands |
| Nerve tonics | 3 | Distinct vessel plus labeled strength bands |
| Folios | 4 | Binding families; Roman-numeral overlay comes from content |
| Valuables | 4 | Gem, idol, instrument, jewelry silhouettes |
| Quest/unique | 12 | Crystal Resonator, Sun-Key, Drowned Key, Sun Gem, Obsidian Urn, Old Master-Bow, foul phial, sweet phial, Folios I/IV/XIV, Elder Warbrand |

Map every registry ID to one of these or an approved more-specific icon. Tier cannot be represented by tint alone.

- [ ] **Step 4: Produce feat, body/status, and command icons**

Create 12 feat-effect family icons; eight labeled body/status icons covering head, torso, arms, legs, Sleeping, Down, Unconscious, and Dead/Hollowed variants; and eight command icons for Move, Look, Inspect, Use, Perform, Fight, Parley, and Save. Reuse the vertical-slice Help icon. Keep text labels in the UI.

- [ ] **Step 5: Verify provenance, appearance, and budget**

Run the focused test, asset manifest validation, and content pack audit. Produce a contact sheet of all party combinations and icons at final size. Confirm exactly 89 new outputs according to the allocation table, no unknown license, no generated source, and no duplicate output IDs with Task 15.

- [ ] **Step 6: Commit**

Commit only this batch's files.

---

### Task 19: Complete 78-menace presentation batch

**Files:**
- Create: `art_source/menaces/`, `godot/assets/menaces/`, `godot/assets/manifests/menaces.json`, `godot/assets/catalog/menaces.json`, `godot/tests/test_menace_assets.gd`

**Interfaces:**
- Produces 50 world sprite sheets and 50 matching combat portrait plates, reusing the fourteen vertical-slice menace outputs already approved; at most **86 new outputs**. All 78 canonical menace rows and their symbol IDs in the 325–402 registry map to one base plus documented geometry/equipment/state variants.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_menace_assets`

- [ ] **Step 1: Write failing menace coverage and uniqueness tests**

Enumerate all 78 canonical menaces by table order, including explicit symbol ID 393 for sabre-tooth. Assert every canonical row 1–78 appears **exactly once** in the mapping table below and each has an approved world and combat mapping. Assert correct mummified/dead/sleeping/down/hollowed state treatment and unique source art for Great Beast, Ancient Bull Ape, Great Bull Ape, Tyrant-King Saurid, Sun Priestess, Boo Boo Kitty, Lord Wood, and Doctor Voss (mortal/Hollowed may share a base with a distinct state).

- [ ] **Step 2: Assign the 50 source bases**

| Base | Canonical menace rows | Required distinction |
|---|---|---|
| Scuttler | 1 | Low many-legged silhouette |
| Serpent | 2, 28, 64 | Fen constrictor body/hood plus cave/soot head shapes |
| Leech/flying swarm | 3, 29 | Ground leech arrangement and bloatfly wing attachments |
| Slime | 4 | Amorphous body |
| Scorpion | 5, 70 | Glass shell attachment for 70 |
| Ratling raider | 6 | Rodent body and raider gear |
| Hyena raider | 7 | Hyena head and stance |
| Ape | 8, 20, 42 | Size/armor attachments |
| Cutthroat/fanatic | 9, 36 | Human expedition gear and crag-fanatic armor/weapon attachments |
| Drake | 10, 21, 31, 51 | Age/size/horn geometry |
| Jackal | 11 | Lean canid silhouette |
| Carrion kite | 12 | Scavenger bird wings |
| Tunnel-folk | 13 | Tunnel gear and pale physiology |
| Fen-folk | 14 | Fen gear and physiology |
| Sauroid | 15, 43 | Bull body/horn attachment for 43 |
| Glider-folk | 16 | Membrane silhouette |
| Wing-folk | 17 | Feathered wing silhouette |
| Long-folk | 18 | Elongated proportions |
| Basalt/storm brute | 19, 32 | Storm crest/equipment for 32 |
| Viper-moth | 22 | Serpent body plus moth wings |
| Mire lurker | 23 | Amphibious lurking pose |
| Croc | 24 | Low long jaw/tail |
| Desiccated/acolyte | 25, 26, 55 | Robe/armor attachments |
| Medium/mesmerist/illusionist/prelate/cultists | 27, 34, 35, 37, 38, 56, 57 | Role-specific headgear, robes, devices |
| Basalt colossus | 33 | Massive basalt silhouette |
| Ether/blood/fumarole wraith | 39, 54, 71 | Ether/blood/flame geometry, not tint only |
| Frost-wolf | 40 | Heavy cold-weather canid |
| Deep one | 41 | Aquatic humanoid silhouette |
| Pen horror | 44, 45 | Ripper/mauler limb attachments |
| Stonehorn | 46 | Horned megafauna |
| Cliff sloth | 47 | Long-armed sloth |
| Terror-bird | 48 | Large predator bird |
| Sabre-tooth | 49 | Wild cat base |
| Ridge raptor | 50 | Ridge crest and stance |
| High/deeps fiend | 52, 53 | Horn/wing/device attachments |
| Great Beast | 58 | Unique source art |
| Ancient Bull Ape | 59 | Unique source art |
| Great Bull Ape | 60 | Unique source art |
| Tyrant-King Saurid | 61 | Unique source art |
| Magma newt | 62 | Amphibian plus heat cracks |
| Ember bat | 63 | Bat silhouette and ember membrane |
| Ash/obsidian crawler | 65, 66 | Shell material geometry |
| Crustacean | 30, 67 | Giant crayfish tail/claws and grotto-crab shell attachments |
| Titan toad | 68 | Giant amphibian silhouette |
| Viper swarm | 69 | Multiple serpent bodies |
| Sun Priestess | 72 | Unique source art |
| Boo Boo Kitty | 73 | Unique pampered sabre-tooth art |
| Lord Wood | 74 | Unique source art |
| Doctor Voss | 75, 76 | Unique base; Hollowed device/body state |
| Warden/mad librarian | 77, 78 | Distinct robes, keys/books, posture |

- [ ] **Step 3: Produce modular bases and role attachments**

Use CC0 rigs/meshes where they fit and original geometry/attachments for pulp identity. Render each base's world sheet and combat plate with Task 5 settings. Add attachments as source layers so variants differ in silhouette even in grayscale. Do not rely on palette swaps or enlarge an 8×8 icon.

- [ ] **Step 4: Implement all symbol mappings and state variants**

Map IDs explicitly by canonical row order; never compute a sprite by `(id - 325) % N`. Preserve sabre-tooth 393 and all content IDs. Mummified and vital-state presentation adds ash wraps, posture, wounds, or icon markers alongside tint.

- [ ] **Step 5: Verify visual distinction and provenance**

Run focused tests and manifest validation. Create grayscale and color contact sheets of all 78 world mappings and 78 combat mappings. At final size, every row must be identifiable by its label and silhouette/attachment; unique bosses cannot look like ordinary family variants.

- [ ] **Step 6: Commit**

Commit only this batch; keep under the 86-new-output budget.

---

### Task 20: D1–D5 environment and prop asset expansion

**Files:**
- Create: `art_source/sites_early/`, `godot/assets/sites_early/`, `godot/assets/manifests/sites_early.json`, `godot/assets/catalog/sites_early.json`, `godot/tests/test_sites_early_assets.gd`

**Interfaces:**
- Adds at most **36 new outputs**, reusing Map Room/vertical-slice pieces and shared floor/wall/door/panel bases.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_sites_early_assets`

- [ ] **Step 1: Write failing site-identity tests**

For D1–D5, assert every terrain/feature symbol resolves and each site's required landmarks below have approved output IDs. Test explored/unexplored rendering, hidden panel secrecy before discovery, door/lock/trap readability after discovery, and shared pivots.

- [ ] **Step 2: Complete D1 Map Room and D2 Halls of the Colossi**

D1 retains shelves, map table, shrine, resonator plinth, office/secret panel, paper pit, cupboard, and pantry. D2 adds six pen variants, numbered lever bank, wrestling pit, bones/bloodstain, Kilmor journal location, dark vault, and trapped cache.

- [ ] **Step 3: Produce D3 Burial Vaults and D4 Hidden Enclave**

D3 adds guest seating, named-place markers, casket, intact/charred states, ashes, and sarcophagus. D4 adds feast table, giant-viper nest/egg, foul/sweet bottle props, records, Old Mesmerist area, warrens gate, beast pen, and huntress cage.

- [ ] **Step 4: Produce D5 Funicular Station**

Add wallcard/coordinate plate, dossier shelves, cracked ceiling lens, Sun-Key pedestal, left glyph-coordinate spiral, right engagement lever, Chronos quarters, and drake bed. C2+/C2− states must be readable without changing canonical text.

- [ ] **Step 5: Verify navigation and final-size readability**

Run asset tests plus site traces/reachability. Render each site's actual map and inspect all scripted squares. Decorative props must not obscure doors, hidden-panel routes, traps, exits, or the player marker.

- [ ] **Step 6: Commit**

Commit only the early-site batch; ≤36 new outputs.

---

### Task 21: D6–D11 environment and narrative asset expansion

**Files:**
- Create: `art_source/sites_late/`, `art_source/narrative/`, `godot/assets/sites_late/`, `godot/assets/narrative/`, `godot/assets/manifests/sites_late.json`, `godot/assets/catalog/sites_late.json`, `godot/tests/test_sites_late_assets.gd`

**Interfaces:**
- Adds at most **48 new outputs** across D6–D11 and narrative/key-screen art.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_sites_late_assets`

- [ ] **Step 1: Write failing late-site/narrative tests**

Assert all required landmark mappings and approved provenance for D6–D11, both endings, boot key art, Filmon/Wood/Voss narrative portraits, and tutorial/key-scene plates. Mirror layouts must share geometry but differ in material/landmark treatment without changing maps.

- [ ] **Step 2: Produce D6 Sun-Ziggurat and D7 Drowned Ziggurat**

D6 adds crystal gate, mirror maze accents, warm/scorching arches, three elder/outlander statues, Sun Priestess area, glass table/Sun Gem, and lens pylons. D7 adds drowned mirror materials, three urn-ledger variants, black Voss statue, glyph circle, wrong-arch state, and red-chalk markings. Preserve exact trap/gate readability.

- [ ] **Step 3: Produce D8 War-Camp and D9 Basalt Fastness**

D8 adds command tent, larder, surgery, quarters, munitions, stockade, quartermaster, and matériel cache. D9 adds basalt maze pieces, concealed panel language, cold spot, cracked panel, sanctum, ether gate, and psychic-duel effect plates. The protected hidden-panel route stays visually fair and unobscured.

- [ ] **Step 4: Produce D10 Shack, D11 Drake Hollows, and narrative art**

D10 adds shack, two broth bowls, seating, and Voss-shadow reveal plate. D11 adds sulfur vents, four nest/hoard tiers, drake vault, and Boo Boo Kitty's pampered props. Produce one boot composition, good-ending Sun-Mind plate, evil-ending Drowned Mind plate, and reusable Filmon/Wood/Voss portrait compositions from cleared references.

- [ ] **Step 5: Verify all maps and narrative text**

Run asset tests, site/quest traces, and both ending golden campaigns. Inspect D6/D7 mirrored route, Deeps-adjacent narrative assets, both ending text/reward layouts, and canonical character depiction. No archival identifiable person is presented as a fictional character without separate review.

- [ ] **Step 6: Commit**

Commit only late-site/narrative files; ≤48 new outputs.

---

### Task 22: Advanced contextual lessons and original diagrams

**Files:**
- Create/modify only: `godot/onboarding/contextual_lessons.json`, `godot/assets/tutorial/`, `art_source/tutorial/`, `godot/assets/manifests/tutorial.json`, `godot/assets/catalog/tutorial.json`, `godot/tests/test_contextual_lessons.gd`

**Interfaces:**
- Uses Task 12 one-time lesson storage and Task 13 Help/coach presentation.
- Adds at most **12 original diagrams** and seven lesson families.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_contextual_lessons`

- [ ] **Step 1: Author trigger and copy tables**

| Lesson | Exact trigger predicate | Required explanation |
|---|---|---|
| `wounds.first` | `{"all_of":[{"value":{"path":"before_derived.wounded_member_ids","is_empty":true}},{"value":{"path":"after_derived.wounded_member_ids","size_at_least":1}}]}` | HP vs location, action restrictions, infirmary/tonics |
| `feats.first` | `{"any_of":[{"event":{"kind":"STATE","data_keys":["learned"]}},{"event":{"kind":"STATE","data_keys":["performed"]}},{"event":{"kind":"COMBAT","data_keys":["cast"]}}]}` | MP, domain, active/passive, target, counter; includes observed enemy casting |
| `aging.first` | `{"all_of":[{"value":{"path":"before_derived.declined_member_ids","is_empty":true}},{"value":{"path":"after_derived.declined_member_ids","size_at_least":1}}]}` | Time, lifespan, attribute decline |
| `infamy.first` | `{"transition":{"before_path":"before.expedition.infamy","after_path":"after.expedition.infamy","after_gt_before":true}}` | Pure/stained/blackened, gates, canonical consequences |
| `site_save.first` | `{"command":{"verb":"site.exit"}}` | Saved/original state and one-time events |
| `tribunal.first` | `{"any_of":[{"all_of":[{"value":{"path":"before.phase","equals":"combat"}},{"value":{"path":"after.phase","equals":"post"}},{"event":{"kind":"MSG","data_in":{"txt_id":["returned","hollowed"]}}}]},{"event":{"kind":"STATE","data_keys":["revivification"]}}]}` | Returned vs Hollowed, permanent costs; includes actual total-party defeat |
| `planes_endgame.first` | `{"any_of":[{"value":{"path":"after.world.map_id","in":["ziggurat_sun","ziggurat_drowned","deeps"]}},{"event":{"kind":"ENDING"}}]}` | Coordinates, Calling, Wood/Voss choice, play continues |

- [ ] **Step 2: Write failing trigger tests**

Each lesson fires once on its production event/projection, can be opened later from Help, does not fire during golden/demo playback unless explicitly enabled, persists across restart, and never dispatches or alters simulation state. Include a production enemy `COMBAT data.cast` test, a real total-party-defeat `returned`/`hollowed` test, and a production time-advancement `decline_applied` 0→1 test.

- [ ] **Step 3: Produce twelve diagrams**

Create body locations, equipment slots, found-item flow, credit flow, combat ranks, Look/LOS, save slots, feat domains, aging timeline, infamy tiers, plane route, and ending choice. Use original SVG/vector work, text labels, grayscale-safe patterns, and Task 5 export/provenance rules.

- [ ] **Step 4: Implement data and verify all references**

Link each lesson to its diagram and Help topic. Run focused tests, tutorial tests, golden campaigns, and asset validation. Inspect diagrams at 1280×720/150% and ensure no canonical rule is simplified into a false statement.

- [ ] **Step 5: Commit**

Commit only contextual lessons, diagrams, manifests/catalogs, and tests.

---

### Task 23: Full visual, input, performance, provenance, and export hardening

**Files:**
- Create: `godot/tests/test_visual_layout_matrix.gd`, `test_real_input_smoke.gd`, `test_asset_final_gate.gd`, `test_presentation_performance.gd`
- Modify: `.github/workflows/verify.yml`, `godot/export_presets.cfg`, `godot/project.godot`, `godot/tools/visual_audit.gd`, `godot/tests/test_packaging.gd`, `README.md`
- Create: `docs/verification/presentation_recovery.md`

**Interfaces:**
- `AssetManifest.validate(records, merged_catalog, true)` is the final asset gate.
- Visual audit retains all states and matrix combinations in §8 and adds a JSON summary with tested commit, viewport, scale, state, file, and result.
- CI stores matrix artifacts and fails on script errors, missing images, failed input tests, final asset errors, or export/smoke failures.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd`

- [ ] **Step 1: Add final-coverage failing tests**

Assert all 112 symbol rows, 182 items, 50 legal party combinations, 11 sites, all Help/tutorial illustrations, both endings, and all UI components resolve to approved non-placeholder outputs. Assert every output has provenance and every required attribution/OFL notice is generated. Assert no source URL points to a paid tier and no forbidden operation appears in any recipe.

- [ ] **Step 2: Add structural layout and real-input tests**

Run the §8 matrix; check Control rectangles, text clipping/wrapping, focus order, modal inertness, and anchor alignment. Use `Input.parse_input_event` for keyboard, mouse, and synthetic gamepad paths through boot, new game, muster, forms, outfitter, movement, combat, Help, config, save, and modal close. Real hardware gamepad testing remains a separately recorded manual check.

- [ ] **Step 3: Profile and remove presentation churn**

Measure idle trail, moving trail, fully revealed site, six-member combat, outfitter paging, and opening/closing overlays at 1920×1080. Record frame average/99th percentile, node counts before/after updates, and replay elapsed time. Update only dirty world cells/cards; target 60 fps on the reference hardware and require ≥30 fps in the recorded llvmpipe CI smoke environment. Report hardware separately; do not claim one from the other.

- [ ] **Step 4: Add CI visual and final asset gates**

Run import, full suite with `SCRIPT ERROR` guard, final asset gate, headless smoke, xvfb visual audit, real-input smoke, Linux export, and packaged smoke. Extend `test_packaging.gd` to assert every catalog/manifest JSON, runtime texture/font, and required attribution/OFL notice is included while `art_source/` and quarantine material are absent. Keep the advanced replay ≤5 minutes. Upload summary JSON and failure screenshots; do not commit GPU-specific screenshot differences as new truth without review.

- [ ] **Step 5: Run the complete gate and inspect evidence**

Run every command locally, inspect representative images from every state and every failure artifact, and record actual results. Repeat checks invalidated by fixes. No unresolved Critical/Important presentation, provenance, or input finding may remain open.

- [ ] **Step 6: Commit hardening**

Commit only the named tests, CI/export/project files, capture changes, README instructions, and verification evidence.

---

### Task 24: Attribution, documentation, version, and closeout

**Files:**
- Create: `godot/assets/ATTRIBUTION.md`
- Modify: `godot/assets/ASSETS.md`, `README.md`, `NEXT.md`, `docs/verification_audit.md`, `docs/roadmap.md`, `docs/fr_coverage.md`, `docs/superagent/specs/2027-01-02-modern-presentation-onboarding-assets-design.md`, `CHANGELOG.md`, `godot/project.godot`
- Modify only version stamp: `godot/sim/engine.gd::PACKAGE_VERSION`
- Modify current-version expectations: `godot/tests/test_packaging.gd`, `test_journey_harness.gd`, `test_saveio.gd`; preserve historical Python-fixture `0.2.0` assertions

**Interfaces:**
- Release version **0.4.0**, because public presentation/onboarding capability changes without changing the simulation/save compatibility contract.
- `ASSETS.md` inventory is generated or checked against merged manifests and catalogs; attribution exactly matches shipped records.

**Verify:** `"$GODOT" --headless --path godot -s res://tests/harness/run_tests.gd`

- [ ] **Step 1: Generate and reconcile notices**

Write `ATTRIBUTION.md` from `AssetManifest.attribution_markdown`. Include every CC-BY icon/author/item URL/license/modification and every font copyright/OFL/RFN notice. Verify deleted/unused sources do not leave stale runtime credits and all required shipped assets are credited.

- [ ] **Step 2: Rewrite asset documentation**

Document final inventory/counts/dimensions, retained versus rejected Kenney files, approved sources and free-tier restrictions, non-generative evidence policy, camera/render settings, naming/pivot rules, per-batch manifest/catalog ownership, update recipe, quarantine/rejection policy, and final no-placeholder gate.

- [ ] **Step 3: Update player and developer documentation**

README explains guided/unguided start, interface tour, F1, tooltips, controls, UI scale/reduced motion, saving, visual audit, tests, and exports. NEXT records current branch, changed areas, commits, test evidence, unverified hardware/cross-platform checks, and no further planned work unless a real blocker remains. Roadmap marks the recovery phases with evidence links. FR coverage retains all 95 mappings.

- [ ] **Step 4: Close specification and changelog**

Mark ADR-P11…P15 implemented and record consequences actually observed. Update CHANGELOG with UI, UI tour, guided expedition, Help, accessibility, asset pipeline/coverage, verification, and preserved simulation/save contracts. Set spec/project/package version to 0.4.0 without changing any other sim line. Update current-version expectations in `test_packaging.gd`, `test_journey_harness.gd`, and `test_saveio.gd`; historical `0.2.0` Python-fixture assertions remain unchanged.

- [ ] **Step 5: Run final verification and whole-branch review**

Run import, full suite, golden campaigns, advanced training, final asset audit, visual/input matrix, headless/rendered smoke, Linux export, and packaged smoke. Inspect git diff/status, ensure golden/content/fixtures are unchanged except explicitly added presentation/tutorial transcripts, and request the Superagent whole-branch `code-reviewer` gate before any merge decision.

- [ ] **Step 6: Commit closeout and report handoff**

Commit targeted docs/notices/version files. Report branch, commits, changed files, tests and observed results, human-test evidence, asset count/license status, performance measurements, unverified areas, and push/merge status. Local completion does not authorize publication.

---

## 6. Asset acquisition operating procedure

Apply this procedure in Tasks 5, 15, and 18–22; it is not optional bookkeeping.

1. **Define the output gap first:** write the required output IDs, dimensions, pivot, site/family, and acceptance crop before opening a source site.
2. **Check existing inventory:** mark each current Kenney file `retain`, `restyle`, or `reject` with a visual reason. Do not acquire a duplicate of an approved existing asset.
3. **Select from the approved source table:** use the exact official item/pack page; exclude paid tiers and unrelated bundle downloads.
4. **Quarantine:** download one selected archive/item at a time to `/tmp/opencode/wrath-art-quarantine`; keep the original archive, SHA-256, README, license text, access date, and source-page evidence.
5. **Review non-generative provenance:** inspect editable meshes/vectors/source documentation and ambientCG creation-method metadata. If production method is unclear, request creator evidence or reject the item. “Free” and “CC0” do not answer this question.
6. **Review other rights:** reject trademark/logos, recognizable archival people used as fictional characters, implied endorsement, NC/ND, unapproved share-alike, and conflicting archive/site terms.
7. **Approve and record:** move only selected source files into the batch's `art_source/` area and create the manifest record before editing.
8. **Normalize deterministically:** fixed camera/light/pivot/material palette; documented mesh/vector edits; no AI operation; record the recipe and output hash.
9. **Review at final size:** test silhouette, crop, contrast, map readability, grayscale distinction, and UI text/icon redundancy. Reject failed outputs rather than hiding them with tint.
10. **Integrate through one batch catalog:** run asset/content/integration tests and generate attribution in memory. No parallel task edits another batch's files.

## 7. Playtest scripts and scoring

### 7.1 UI tour

The facilitator says only: “Use the interface tour, then show me how to inspect a wounded member, find your objective, open Help, and explain saving.” Score each required action:

- **2:** completed without facilitator input.
- **1:** completed after one interface-direction hint, not a rule explanation.
- **0:** could not complete or required the answer.

A participant passes with no zeros and at least 12 of 14 possible points across seven tasks. Cohort gate remains ≥4/5 passing and no critical defect.

### 7.2 Guided expedition

The facilitator says only: “Start a guided game and complete your first expedition.” Record time and assistance at muster, credit, purchase, equip, folio, departure, navigation, Look, encounter, return, recovery, and save. After completion ask the participant to explain:

1. Why roster membership does not mean active expedition membership.
2. Why withdrawing credit changes both member and treasury balances.
3. Why carrying an item does not always mean it is equipped/usable.
4. Why found loot may require post distribution.
5. Why 0 HP and a broken body area are different problems.
6. Where autosave and manual saves are stored and when each occurs.

Each explanation is correct, partially correct, or incorrect. Gate: ≥4/5 complete without outside instructions and ≥4/5 correctly explain every concept. Report partial answers; do not convert them into passes.

## 8. Visual and input verification matrix

### 8.1 States (16)

`boot`, `post_empty`, `post_mustered`, `recruit`, `credit`, `outfitter`, `member_inventory`, `training`, `trail`, `site`, `encounter`, `combat_partial`, `combat_ready`, `save`, `config`, `help_tutorial`, plus separate manual review of `ending_good` and `ending_evil` from golden-driven captures.

### 8.2 Automated viewport/scale combinations (6)

1. 1280×720, 100%.
2. 1280×720, 150%.
3. 1920×1080, 100%.
4. 1920×1080, 125%.
5. 1920×1080, 150%.
6. 2560×1440, 100%.

Sixteen core states × six combinations = **96 images**. Capture both endings separately at 1280×720 and 1920×1080/100%. Every image receives structural checks; every distinct state receives human visual inspection at reference 1280×720 and 1920×1080.

### 8.3 Input paths

- Keyboard-only: Tab/arrows, digit/bracket accelerators, Enter, Escape, Backspace, PgUp/PgDn, F1, numpad and 3-E-S-W fallback.
- Mouse-only: buttons, forms, scrolling, item/member selection, camera controls, tooltips, modal close; movement remains available through visible direction controls.
- Gamepad-only: D-pad/stick, A/B, LB/RB, focus tooltips, Help, forms, combat assignment/execution.
- Switch input method mid-screen; prompts and focus remain correct. Synthetic gamepad tests and one physical-controller manual pass are reported separately.

## 9. Final self-check for executors

Before claiming completion, answer with evidence:

- Did every task commit only its owned files and pass its focused verification?
- Are all same-wave write sets disjoint and all dependencies merged before dispatch?
- Are `golden/hashes.json`, canonical content, frozen fixtures, RNG, command semantics, event semantics, and save schema unchanged?
- Were current uncommitted user changes preserved and the CanvasLayer fix deliberately integrated?
- Do both tutorials work with mouse, keyboard, and gamepad, survive save/continue, and avoid all simulation/RNG writes?
- Did at least four of five unfamiliar testers pass both protocols, with actual reports on disk?
- Are all 78 menaces, 182 items, 50 party combinations, 15 strains, 11 sites, unique bosses, quest items, Help diagrams, and endings covered by approved art?
- Is every shipped source licensed, non-generative, reviewed, hashed, and represented in generated notices?
- Were all 96 core matrix images and both endings generated and inspected, with no unresolved overlap/clipping/focus defect?
- Did full suite, golden replays, advanced replay, smoke, final asset gate, export, and packaged smoke run on the delivered commit?
- Are human/hardware/cross-platform limitations reported honestly, and is the branch still unpublished unless separately authorized?

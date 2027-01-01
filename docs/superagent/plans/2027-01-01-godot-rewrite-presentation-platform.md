<!-- Version: 0.3.0-dev | 2027-01-01 -->
# Godot Rewrite Plan 2 — Presentation & Platform Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superagent:subagent-driven-development (recommended) or superagent:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Complete spec §9 phases 4–5: autoload services (`Content`, `Game`, `Saves`, `Config`), isometric `TileMapLayer` presentation with CC0 assets and entity views, the redesigned information-complete UI driven by `menus.json` through a headless-testable `MenuController` + `InputMap`, pacing/demo/smoke/screenshot CLI modes, Linux-first export presets and CI gates, and the documentation/FR-coverage closeout.

**Architecture:** Keep the Plan-1 sim untouched (`godot/sim/**` remains pure `RefCounted`, presentation-blind). Add four thin `Node` autoloads in `godot/autoload/` around plain, synchronously testable services; pure presentation logic in `godot/presentation/` (token translation, menu descriptors/forms, sprite registry, world model, tile atlas, pacing/queue, demo driver, CLI parsing, phase routing, input map setup); scene-tree views in `godot/world/`, `godot/ui/`, and `godot/scenes/` whose scripts expose synchronous `bind()`/`apply()`/`enter()`/`exit()` methods and build their children lazily, so every presentation behaviour is testable from the existing `-s` headless runner.

**Tech Stack:** Godot 4.8-stable (`gl_compatibility`), GDScript only, zero third-party addons, existing custom headless runner (`godot/tests/harness/run_tests.gd`), CC0 Kenney assets, GitHub Actions CI. Python 3.12 oracle stays untouched and green.

**Spec:** `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md` (this plan argues from it; also read `docs/superagent/plans/PLAN2_README.md` and `NEXT.md` §8).

## Global Constraints

- **Engine/toolchain:** Godot 4.8-stable, `renderer/rendering_method="gl_compatibility"`, no third-party addons. Local binary: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64`. Test command: `godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter <substr>` (filter is a substring; without it the full suite runs). Baseline before Plan 2: `28 files, 257 passed, 0 failures`, zero `SCRIPT ERROR` lines.
- **Asset import (required, verified against Godot 4.8):** `load("res://...png")`/`.ttf` fails with "No loader found" until Godot has imported the asset cache. Therefore: (a) T1 adds `*.uid` to `godot/.gitignore` (`.godot/` is already ignored) and commits the generated `*.import` sidecars for every vendored png/ttf; (b) every fresh worktree and CI job runs `godot --headless --path godot --import` once before any test/smoke/screenshot/export that loads assets (the `.godot/imported` cache is gitignored and not shared across worktrees); (c) every task whose tests load textures or fonts runs the import step first in its worktree. `--import` also generates `*.uid` files for scripts; those stay untracked/ignored.
- **Sim purity (AC-2):** no file under `godot/sim/` may extend `Node`/node types or reference the scene tree, autoloads, `Input`, `Engine`, `OS`, `Time`, or scene preloads; no raw int `/` outside `py_div`/`py_floor_div`. `test_audits.gd::test_sim_purity` enforces it. Presentation/autoload/platform code never gets imported by `godot/sim/**`.
- **Headless `-s` compile rule (verified against Godot 4.8):** in `-s` runs (the test runner), autoload singleton **identifiers are not available at compile time** — a script loaded by the runner that writes `Content`, `Game`, `Saves`, or `Config` as a bare identifier fails to compile (`Identifier not found`). Therefore: never reference autoload identifiers in tests, test helpers, presentation, or scene scripts. Tests `preload()` the autoload script path and call `.new()`; the Main scene resolves autoloads at runtime with `get_node_or_null("/root/<Name>")` in `_ready()` and supports injected services in tests.
- **Autoloads (exactly four):** `Content="*res://autoload/content.gd"`, `Game="*res://autoload/game.gd"`, `Saves="*res://autoload/saves.gd"`, `Config="*res://autoload/config.gd"`. `project.godot` `[autoload]` contains these four and only these four; `test_audits.gd` is relaxed from "no autoloads" to exactly these four while keeping the sim-purity scan intact.
- **Headless scene-test rule:** `godot/tests/harness/run_tests.gd` runs tests inside `SceneTree._init()`; `add_child()` there does not deliver `_ready()` before the test method returns. Every new scene/script must therefore expose synchronous `bind()`/`apply()`/`setup()`/`enter()`/`exit()` methods that do the work without `_ready()`, building child nodes lazily via an internal `_built` guard. Tests instantiate scenes, call those methods directly, and `free()` instantiated nodes before returning (avoid `ObjectDB`/RID leak warnings). A scene's `.tscn` is a minimal root node with the script attached; `_ready()` calls `_ensure_built()` and nothing in tests depends on `_ready()`.
- **No rule/content/string changes:** content pack stays 48 JSON files with identical rows, ids, names, strings, counts, and golden data. The only permitted content edit is the presentation-only extension of `godot/content/presentation/symbols.json` rows with `sprite`/`tint` columns (and `tint` inside existing state variants), preserving all 112 rows, ids, names, `glyph`/`fg`/`bg`/`states`. Never edit `golden/hashes.json`, `golden/**`, `godot/tests/fixtures/**`, `src/**`, or Python tests.
- **Saves/config contract:** save schema version 1; slots 0–4 (0 autosave, 1–4 manual); atomic writes; existing validators; Python saves loadable. Config fields exactly `window_scale` (int 1–3, default 1), `time_lag` (int 0–9, default 4), `sound` (bool, default true), `debug` (bool, default false; `CRADLE_DEBUG=1` forces true); home resolution explicit > `CRADLE_HOME` > `user://`.
- **Pacing/demo:** message delay = `time_lag * 0.150 * n_msgs` seconds; default `time_lag` 4; boot idle auto-demo after 60 s. Demo replays `presentation/demo_script.json` (`seed` 7, 21 commands) through normal `engine.dispatch` with in-memory save/read sinks, restores player sinks on completion, interruption, or error (D22), and uses the same adaptive public commands as Python `GameApp.demo_next`.
- **CLI:** `--seed N` (default 7), `--smoke` (exact sequence `session.new {}`, `chr.add {"member": 1}`, `session.save {"slot": 1}`, `session.quit_to_menu {}`, `session.continue {"slot": 1}`; exit 0 when every result has no `ERROR` event, exit 1 otherwise), `--screenshot <path>` (save viewport PNG after the final smoke frame; needs a rendering context, CI uses `xvfb-run`; headless logic smoke runs without `--screenshot`). Parse `OS.get_cmdline_args() + OS.get_cmdline_user_args()`, ignoring unknown engine flags. Interactive `session.new` injects the CLI play seed (args override it); demo playback uses its own script seed and must not overwrite the play seed (`play_seed` preserved for the next new game).
- **Assets (GD-5):** CC0 only; the chosen Kenney packs, provenance commit, licenses, and mapping policy go in `godot/assets/ASSETS.md`; uncovered entities fall back to tinted placeholder shapes; presentation never blocks logic or parity.
- **UI (GD-4):** information-complete six-region layout (member cards, field notes log, menace ranks, map, menu, figures/debrief), data-driven `menus.json` descriptors; every option emits the identical command dict (digit keys remain accelerators; mouse click and gamepad focus navigate); outfitter 12-at-a-time paging preserved as behaviour; semantic input tokens `direction/enter/escape/page/key/text/backspace`; keyboard + mouse + gamepad supported.
- **Test standards:** fresh isolated home under `user://tmp-*` (removed in test) or `CRADLE_HOME` override, seed 7, production commands for game state (Journey), pure helpers where no verb exists. Every `Node` created in a test (autoload service instances via `preload(...).new()`, scene instances, emitters) is `free()`d before the test returns; the suite must print zero `ObjectDB instance was leaked` / RID leak warnings. New files start with `# Version: 0.3.0-dev | 2027-01-01` (GDScript) or `<!-- Version: 0.3.0-dev | 2027-01-01 -->` (Markdown); leave existing headers unchanged. Commit after each task; never push or merge to `main` in a task.
- **Global verification gates (final closeout):** full Godot suite green with zero `SCRIPT ERROR`, `tools/parity.py` 13 scripts `PARITY OK` (Python oracle still green), `ContentAudit.audit` clean, headless `--smoke` exit 0, xvfb `--screenshot` PNG non-empty, CI workflow updated with timeout + `SCRIPT ERROR` grep + screenshot + export/packaged smoke.

## Task Order & Dependencies

| Task | Agent | Depends on | Parallel with | Shared-file note |
|---|---|---|---|---|
| 1 — Assets, palette, sprite registry | implementer | — | 2, 3, 4, 5 | `godot/content/presentation/symbols.json` only writer |
| 2 — Content autoload + typed defs + audit reconciliation | implementer | — | 1, 3, 4, 5 | `godot/autoload/content.gd`; comment-only edit to `contentload.gd` |
| 3 — Config + Saves autoload services | implementer | — | 1, 2, 4, 5 | `godot/autoload/config.gd`, `godot/autoload/saves.gd` |
| 4 — MenuController + input tokens + forms | implementer | — | 1, 2, 3, 5 | `godot/presentation/menu_controller.gd`, `input_tokens.gd` |
| 5 — Game autoload service + PhaseRouter | implementer | — | 1, 2, 3, 4 | `godot/autoload/game.gd`, `godot/presentation/phase_router.gd` |
| 6 — Pacing, event queue, demo driver, CLI parsing | implementer | 3, 5 | 7, 8, 9, 10, 12 | reads Config/Saves/Game APIs; writes none of them |
| 7 — WorldModel + TileAtlas | implementer | 1 | 6, 8, 9, 10, 12 | reads `symbols.json` / assets; writes presentation only |
| 8 — Core UI panels | implementer | 1, 4 | 6, 7, 9, 10, 12 | `godot/ui/member_card*`, `field_notes*`, `figures_panel*`, `menu_panel*`, `ui_style.gd` |
| 9 — Phase panels | implementer | 1, 4 | 6, 7, 8, 10, 12 | `godot/ui/outfitter_panel*`, `debrief_view*`, `combat_view*` |
| 10 — Platform screens | implementer | 1, 3, 4 | 6, 7, 8, 9, 12 | `godot/ui/save_slots_panel*`, `utilities_panel*`, `config_panel*` |
| 11 — Entity views + factory + isometric world scene | implementer | 1, 7 | 12 | `godot/world/**` |
| 12 — Autoload registration + project settings + InputMap setup | implementer | 2, 3, 4, 5 | 11 | `godot/project.godot`, `godot/tests/test_audits.gd`, `godot/presentation/input_map_setup.gd` only writer |
| 13 — HUD scene | implementer | 8, 9, 10, 11 | 14 | `godot/ui/hud.*` |
| 14 — Phase scenes | implementer | 8, 9, 10, 11 | 13 | `godot/scenes/phase_*.gd/.tscn` |
| 15 — Main scene | implementer | 6, 12, 13, 14 | — | modifies `godot/project.godot` (`run/main_scene`) after 12 — serial |
| 16 — Reachability + contract tests | implementer | 15 | 17 | new tests only (`godot/tests/test_ui_reachability.gd`, `test_scene_integration.gd`) |
| 17 — Export presets + CI gates | implementer | 15 | 16 | `godot/export_presets.cfg`, `.github/workflows/verify.yml`, `godot/tests/test_packaging.gd` |
| 18 — Docs, FR mapping, closeout | implementer | 16, 17 | — | `docs/**`, `README.md`, `NEXT.md`, `godot/tests/test_fr_coverage.gd` |

Wave computation: W1 = {1,2,3,4,5}; W2 = {6,7,8,9,10,12}; W3 = {11}; W4 = {13,14}; W5 = {15}; W6 = {16,17}; W7 = {18}. Every wave member has disjoint `Files:` blocks.

---

### Task 1: CC0 assets, palette, sprite registry

**Files:**
- Create: `godot/assets/ASSETS.md`, `godot/assets/kenney/**` (vendored CC0 files + `License.txt` per pack, committed `*.import` sidecars), `godot/presentation/palette.gd`, `godot/presentation/sprite_registry.gd`, `godot/tests/test_sprite_registry.gd`
- Modify: `godot/content/presentation/symbols.json`, `godot/.gitignore` (add `*.uid`)

**Interfaces:**
- Consumes: content `text/color_tokens.json` (28 tokens), `presentation/symbols.json` (112 rows ids 256–402), `ContentLoad.load_all`.
- Produces:
  - `Palette` (`res://presentation/palette.gd`): `_init(regs: Dictionary)`, `has(token: String) -> bool`, `rgb(token: String) -> Variant` (returns `Color` or `Errors.content("color_tokens.json", token, "unknown token")` record), `bytes(token: String) -> Variant` (returns `Array[int]` `[r,g,b]` or the same error record).
  - `SpriteRegistry` (`res://presentation/sprite_registry.gd`): `_init(regs: Dictionary)`, `row(symbol_id: int) -> Variant` (row `Dictionary` or `Errors.content("symbols.json", symbol_id, "unknown symbol")`), `resolve(symbol_id: int, states: Array = []) -> Dictionary` with keys `{id:int, name:String, sprite:String, tint:String, fg:String, bg:String, glyph:Variant, placeholder:bool}`; spec §7 coverage helpers:
    - `func item_sprite(registry_name: String, family: String, tier: int) -> Dictionary` → `{sprite:String, tint:String}`: family icon map uses the vendored `items/` files (`shield→genericItem_color_010.png`, `armor→011`, `weapon→012`, `fire→013`, `tonic→014`, `folio→015`, `valuable→016`, anything else→`017`), tint cycles by `tier` over `["hide","trail","ok","brass","sun_gold","rare"]`; every result's sprite exists and tint is a color token.
    - `func profession_sprite(profession: String, strain_kind: String) -> Dictionary` → `{sprite:String, tint:String, scale:float}` using the profession symbol rows 256–261 (profession→symbol name map: `white_hunter→white_hunter`, `pugilist→pugilist`, `expedition_doctor→exp_doctor`, `scout→scout`, `cat_burglar→cat_burglar`, `antiquarian_mesmerist→antiquarian`); `strain_kind == "strange"` → tint `"rare"` and `scale 1.1`, other kinds keep the profession tint and `scale 1.0` (charter/annex strains).
  - `symbols.json` row schema extended: every row gains string `sprite` (a `res://assets/...png` path that exists) and `tint` (a color token id); every existing state variant object gains `tint` equal to that variant's `fg` token; all existing keys/values/states/count stay unchanged.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), then `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_sprite_registry`, then `-- --filter test_content_pack`.

- [ ] **Step 1: Vendor the CC0 Kenney packs and document provenance**

Use a sparse checkout of `https://github.com/ETdoFresh/kenney.nl` (mirror of kenney.nl packs, each with its CC0 `License.txt`) into a temporary directory, then copy these files into the repo (exclude `Thumbs.db`):

```bash
rm -rf /tmp/opencode/kenney_probe
git clone --depth 1 --filter=blob:none --sparse https://github.com/ETdoFresh/kenney.nl.git /tmp/opencode/kenney_probe
cd /tmp/opencode/kenney_probe
git sparse-checkout set isometriclandscape isometric-buildings kenney_microroguelike_1.2 generic-items-160-assets kenney_fontpackage
git rev-parse HEAD   # record this commit in ASSETS.md
mkdir -p "$REPO/godot/assets/kenney"/{isometriclandscape,isometric_buildings,microroguelike,items,fonts}
cp isometriclandscape/License.txt isometriclandscape/PNG/*.png "$REPO/godot/assets/kenney/isometriclandscape/"
cp isometric-buildings/License.txt isometric-buildings/PNG/*.png "$REPO/godot/assets/kenney/isometric_buildings/"
cp kenney_microroguelike_1.2/License.txt kenney_microroguelike_1.2/Tiles/Colored/tile_000[0-9].png \
   kenney_microroguelike_1.2/Tiles/Colored/tile_001[0-2].png "$REPO/godot/assets/kenney/microroguelike/"
cp generic-items-160-assets/License.txt generic-items-160-assets/PNG/Colored/genericItem_color_0{01,02,03,04,05,06,10,11,12,13,14,15,16,17,18,19,20}.png \
   "$REPO/godot/assets/kenney/items/"
cp kenney_fontpackage/License.txt "kenney_fontpackage/Fonts/Kenney Future.ttf" \
   "kenney_fontpackage/Fonts/Kenney Mini.ttf" "kenney_fontpackage/Fonts/Kenney Pixel.ttf" \
   "$REPO/godot/assets/kenney/fonts/"
```

(Adjust the globs only to copy the exact files listed below; if the mirror layout differs, keep the destination names and record the difference in `ASSETS.md`. Do not copy `Preview.png`, sample images, or non-CC0 files. Verify each of the 112 mapped `sprite` paths below exists and record the actual PNG pixel dimensions per pack in `ASSETS.md` — terrain tiles vary from 132×83 to 133×131; `TileAtlas` uses each texture's own size as its region size.)

Add `*.uid` to `godot/.gitignore`, then run Godot's import once and commit the generated `*.import` sidecars for the vendored assets (`.godot/` stays ignored, `*.uid` stays ignored):

```bash
printf '*.uid\n' >> godot/.gitignore
/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
git add godot/.gitignore godot/assets
```

Write `godot/assets/ASSETS.md` documenting: the five packs selected (Isometric Landscape, Isometric Buildings, Micro Roguelike, Generic Items #1, Kenney Font Package) from kenney.nl via the `ETdoFresh/kenney.nl` mirror commit hash, CC0 1.0 license text location (`License.txt` per pack), vendored file inventory/counts + actual pixel dimensions, the coverage mapping policy (terrain→isometric tiles, features→building sprites, professions→item/person silhouettes, 78 menaces→8 family silhouettes `tile_0000..tile_0007` + palette tint cycle, 15 strains × 6 professions → profession base sprite + strange-strain `rare` tint and 1.1 scale, 182 items → 8 family icon sets + tier tint via `SpriteRegistry.item_sprite`, uncovered→tinted placeholder), and the update recipe (re-run the sparse checkout + `--import`).

- [ ] **Step 2: Extend `symbols.json` with `sprite`/`tint` (deterministic mapping)**

Run this Python 3 script from the repo root (keep the JSON formatting style of the file: 2-space indent, `ensure_ascii=False`, trailing newline; preserve every existing key/value):

```python
import json
p = "godot/content/presentation/symbols.json"
doc = json.load(open(p, encoding="utf-8"))
TERRAIN = {
    300: ("isometriclandscape/landscapeTiles_014.png", "trail"),
    301: ("isometriclandscape/landscapeTiles_081.png", "badlands"),
    302: ("isometriclandscape/landscapeTiles_013.png", "fen"),
    303: ("isometriclandscape/landscapeTiles_041.png", "stone"),
    304: ("isometriclandscape/landscapeTiles_044.png", "water"),
    305: ("isometriclandscape/landscapeTiles_066.png", "water"),
    306: ("isometriclandscape/landscapeTiles_020.png", "lava"),
    307: ("isometriclandscape/landscapeTiles_027.png", "stone"),
    308: ("isometriclandscape/landscapeTiles_003.png", "stone_dark"),
    309: ("isometric_buildings/buildingTiles_005.png", "trail"),
    310: ("isometric_buildings/buildingTiles_007.png", "brass"),
    311: ("isometric_buildings/buildingTiles_016.png", "gunmetal"),
    312: ("isometric_buildings/buildingTiles_001.png", "brass"),
    313: ("isometric_buildings/buildingTiles_008.png", "stone"),
    314: ("isometric_buildings/buildingTiles_015.png", "gunmetal"),
    315: ("isometric_buildings/buildingTiles_011.png", "stone"),
    316: ("isometric_buildings/buildingTiles_012.png", "brass"),
    317: ("isometric_buildings/buildingTiles_017.png", "parchment"),
    318: ("isometric_buildings/buildingTiles_019.png", "warn"),
    319: ("isometric_buildings/buildingTiles_020.png", "gore"),
    320: ("isometric_buildings/buildingTiles_022.png", "sun_gold"),
    321: ("isometric_buildings/buildingTiles_002.png", "brass"),
    322: ("isometric_buildings/buildingTiles_004.png", "ok"),
    323: ("isometric_buildings/buildingTiles_009.png", "lava"),
    324: ("isometric_buildings/buildingTiles_010.png", "rare"),
}
PROF = {256: ("items/genericItem_color_001.png", "trail"),
        257: ("items/genericItem_color_002.png", "blood"),
        258: ("items/genericItem_color_003.png", "ok"),
        259: ("items/genericItem_color_004.png", "jungle"),
        260: ("items/genericItem_color_005.png", "gloom"),
        261: ("items/genericItem_color_006.png", "rare"),
        262: ("microroguelike/tile_0008.png", "badlands"),
        263: ("microroguelike/tile_0009.png", "lens_glow"),
        264: ("microroguelike/tile_0010.png", "ash")}
MENACE_TINTS = ["hide", "jungle", "fen", "basalt", "ember", "lava", "gloom", "hollow", "gore", "rare"]
for row in doc["rows"]:
    sid = row["id"]
    if sid in TERRAIN:
        sprite, tint = TERRAIN[sid]
    elif sid in PROF:
        sprite, tint = PROF[sid]
    else:
        idx = sid - 325
        sprite = "microroguelike/tile_%04d.png" % (idx % 8)
        tint = MENACE_TINTS[idx % len(MENACE_TINTS)]
    row["sprite"] = "res://assets/kenney/" + sprite
    row["tint"] = tint
    for variant in row.get("states", {}).values():
        if isinstance(variant, dict) and "fg" in variant:
            variant["tint"] = variant["fg"]
open(p, "w", encoding="utf-8").write(
    json.dumps(doc, indent=2, ensure_ascii=False) + "\n"
)
```

Note `tile_0008..0010.png` and `tile_0000..0007.png` must be vendored in Step 1 (add `tile_000[0-9].png` + `tile_001[0-2].png` to the microroguelike copy).

- [ ] **Step 3: Write the failing tests**

Create `godot/tests/test_sprite_registry.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Palette := preload("res://presentation/palette.gd")
const SpriteRegistry := preload("res://presentation/sprite_registry.gd")
const STATES := ["sleeping", "down", "unconscious", "dead", "hollowed", "mummified"]


func _regs() -> Dictionary:
	return ContentLoad.load_all("res://content")


func test_every_color_token_resolves_and_unknown_is_content_error() -> void:
	var regs := _regs()
	var palette := Palette.new(regs)
	for row in regs["text/color_tokens.json"]["rows"]:
		var token := str(row["id"])
		t.is_true(palette.has(token), "token " + token)
		var colour = palette.rgb(token)
		t.is_true(colour is Color, token + " is Color")
		var rgb_bytes = palette.bytes(token)
		t.eq(rgb_bytes.size(), 3, token + " has 3 channels")
		t.eq(int(rgb_bytes[0]), int(row["rgb"][0]), token + " r")
		t.is_true(not palette.has("absent"), "absent token unknown")
		var bad = palette.rgb("absent")
		t.eq(bad["__err__"], "ContentError", "unknown token error kind")
		t.eq(bad["file"], "color_tokens.json", "error file")
		t.eq(bad["row"], "absent", "error row")
		t.eq(bad["why"], "unknown token", "error why")


func test_every_symbol_and_state_variant_resolves() -> void:
	var regs := _regs()
	var palette := Palette.new(regs)
	var registry := SpriteRegistry.new(regs)
	var rows: Array = regs["presentation/symbols.json"]["rows"]
	t.eq(rows.size(), 112, "112 symbol rows")
	for row in rows:
		var sid := int(row["id"])
		t.is_true(ResourceLoader.exists(str(row["sprite"])) or FileAccess.file_exists(str(row["sprite"])), "sprite exists for %d: %s" % [sid, row["sprite"]])
		t.is_true(palette.has(str(row["tint"])), "tint token for %d" % sid)
		var base := registry.resolve(sid, [])
		t.is_false(bool(base["placeholder"]), "no placeholder for %d" % sid)
		t.eq(base["sprite"], str(row["sprite"]), "base sprite %d" % sid)
		t.eq(base["tint"], str(row["tint"]), "base tint %d" % sid)
		t.eq(base["glyph"], row["glyph"], "base glyph %d" % sid)
		for state in (row.get("states", {}) as Dictionary).keys():
			var resolved := registry.resolve(sid, [str(state)])
			var variant: Dictionary = row["states"][state]
			t.eq(resolved["glyph"], variant.get("glyph", row["glyph"]), "%d %s glyph" % [sid, state])
			t.eq(resolved["tint"], str(variant.get("tint", row["tint"])), "%d %s tint" % [sid, state])
	for state in STATES:
		# every state name resolves even when a row lacks a variant
		var probe := registry.resolve(256, [state])
		t.is_true(probe.has("sprite"), "state %s resolves" % state)


func test_unknown_symbol_errors_and_low_ids_are_placeholders() -> void:
	var registry := SpriteRegistry.new(_regs())
	var low := registry.resolve(65, [])
	t.is_true(bool(low["placeholder"]), "id < 256 placeholder")
	t.eq(low["glyph"], 65, "low glyph is id")
	t.eq(low["tint"], "parchment", "low tint")
	t.eq(low["fg"], "parchment", "low fg")
	t.eq(low["bg"], "ink", "low bg")
	var bad = registry.resolve(999, [])
	t.eq(bad["__err__"], "ContentError", "unknown symbol kind")
	t.eq(bad["file"], "symbols.json", "unknown symbol file")
	t.eq(bad["row"], 999, "unknown symbol row")
	t.eq(bad["why"], "unknown symbol", "unknown symbol why")


func test_item_families_and_strain_profession_coverage_resolve() -> void:
	var regs := _regs()
	var registry := SpriteRegistry.new(regs)
	var palette := Palette.new(regs)
	for registry_name in ["items", "tonics", "folio_items", "valuables"]:
		var rows: Array = regs["registries/%s.json" % registry_name]["rows"]
		for i in rows.size():
			var tier := i % 5
			var got: Dictionary = registry.item_sprite(registry_name, str(rows[i].get("family", "")), tier)
			t.is_true(FileAccess.file_exists(str(got["sprite"])), "item sprite exists %s/%s" % [registry_name, rows[i]["id"]])
			t.is_true(palette.has(str(got["tint"])), "item tier tint token")
	for row in regs["registries/strains.json"]["rows"]:
		for profession in ["white_hunter", "pugilist", "expedition_doctor", "scout", "cat_burglar", "antiquarian_mesmerist"]:
			var got: Dictionary = registry.profession_sprite(profession, str(row["kind"]))
			t.is_true(FileAccess.file_exists(str(got["sprite"])), "profession sprite %s/%s" % [profession, row["kind"]])
			t.is_true(palette.has(str(got["tint"])), "profession tint token")
			if str(row["kind"]) == "strange":
				t.eq(got["tint"], "rare", "strange strain tint")
				t.eq(got["scale"], 1.1, "strange strain scale")
			else:
				t.eq(got["scale"], 1.0, "charter strain scale")


func test_all_variants_apply_in_sorted_order_and_swap_tint() -> void:
	var registry := SpriteRegistry.new(_regs())
	var dead := registry.resolve(256, ["dead"])
	t.eq(dead["tint"], "gore", "dead swaps tint")
	t.eq(dead["glyph"], "%", "dead swaps glyph")
	var mummified := registry.resolve(331, ["mummified"])
	t.eq(mummified["tint"], "ash", "mummified swaps tint")
	t.eq(mummified["fg"], "ash", "mummified swaps fg")
	# sorted(["dead", "sleeping"]) applies dead then sleeping: sleeping
	# overrides fg/tint while dead's glyph stays (Python symbolmap order).
	var combined := registry.resolve(256, ["dead", "sleeping"])
	t.eq(combined["glyph"], "%", "dead glyph survives sleeping")
	t.eq(combined["fg"], "sleep", "sleeping fg applied last")
	t.eq(combined["tint"], "sleep", "sleeping tint applied last")
```

- [ ] **Step 4: Run the test to verify it fails**

Run: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_sprite_registry`
Expected: failures from missing `res://presentation/palette.gd` / `sprite_registry.gd` or missing `sprite`/`tint` keys.

- [ ] **Step 5: Implement `palette.gd` and `sprite_registry.gd`**

`godot/presentation/palette.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
## Semantic color-token lookup (port of src/cradle/ui/colors.py): tokens from
## text/color_tokens.json; unknown tokens return the ContentError record.
extends RefCounted

const Errors := preload("res://sim/errors.gd")

var tokens: Dictionary = {}


func _init(regs: Dictionary) -> void:
	for row in regs["text/color_tokens.json"]["rows"]:
		tokens[str(row["id"])] = row["rgb"]


func has(token: String) -> bool:
	return tokens.has(token)


func bytes(token: String) -> Variant:
	if not tokens.has(token):
		return Errors.content("color_tokens.json", token, "unknown token")
	var rgb: Array = tokens[token]
	return [int(rgb[0]), int(rgb[1]), int(rgb[2])]


func rgb(token: String) -> Variant:
	var got: Variant = bytes(token)
	if typeof(got) == TYPE_DICTIONARY and (got as Dictionary).has("__err__"):
		return got
	var rgb_bytes: Array = got
	return Color(float(rgb_bytes[0]) / 255.0, float(rgb_bytes[1]) / 255.0, float(rgb_bytes[2]) / 255.0)
```

`godot/presentation/sprite_registry.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
## Presentation-only symbol resolution (spec §6.1): extends symbols.json rows
## with sprite/tint columns and state variants with tint swaps. The sim never
## reads this file. Mirrors src/cradle/ui/symbolmap.py state ordering.
extends RefCounted

const Errors := preload("res://sim/errors.gd")

var rows: Dictionary = {}


func _init(regs: Dictionary) -> void:
	for row in regs["presentation/symbols.json"]["rows"]:
		rows[int(row["id"])] = row


func row(symbol_id: int) -> Variant:
	if not rows.has(symbol_id):
		return Errors.content("symbols.json", symbol_id, "unknown symbol")
	return rows[symbol_id]


func resolve(symbol_id: int, states: Array = []) -> Dictionary:
	if symbol_id < 256:
		return {
			"id": symbol_id, "name": "", "sprite": "", "tint": "parchment",
			"fg": "parchment", "bg": "ink", "glyph": symbol_id, "placeholder": true,
		}
	var found: Variant = row(symbol_id)
	if typeof(found) == TYPE_DICTIONARY and (found as Dictionary).has("__err__"):
		return found
	var source: Dictionary = found
	var glyph: Variant = source["glyph"]
	var fg: String = str(source["fg"])
	var bg: String = str(source.get("bg", "ink"))
	var sprite: String = str(source.get("sprite", ""))
	var tint: String = str(source.get("tint", fg))
	var sorted_states: Array = states.duplicate()
	sorted_states.sort()
	for state in sorted_states:
		var variant: Variant = (source.get("states", {}) as Dictionary).get(str(state), {})
		if typeof(variant) != TYPE_DICTIONARY:
			continue
		glyph = variant.get("glyph", glyph)
		fg = str(variant.get("fg", fg))
		bg = str(variant.get("bg", bg))
		sprite = str(variant.get("sprite", sprite))
		tint = str(variant.get("tint", tint))
	return {
		"id": symbol_id, "name": str(source.get("name", "")),
		"sprite": sprite, "tint": tint, "fg": fg, "bg": bg,
		"glyph": glyph, "placeholder": sprite == "",
	}


const ITEM_FAMILY_ICONS := {
	"shield": "res://assets/kenney/items/genericItem_color_010.png",
	"armor": "res://assets/kenney/items/genericItem_color_011.png",
	"weapon": "res://assets/kenney/items/genericItem_color_012.png",
	"fire": "res://assets/kenney/items/genericItem_color_013.png",
	"tonic": "res://assets/kenney/items/genericItem_color_014.png",
	"folio": "res://assets/kenney/items/genericItem_color_015.png",
	"valuable": "res://assets/kenney/items/genericItem_color_016.png",
}
const ITEM_OTHER_ICON := "res://assets/kenney/items/genericItem_color_017.png"
const TIER_TINTS := ["hide", "trail", "ok", "brass", "sun_gold", "rare"]
const PROFESSION_SYMBOL_IDS := {
	"white_hunter": 256, "pugilist": 257, "expedition_doctor": 258,
	"scout": 259, "cat_burglar": 260, "antiquarian_mesmerist": 261,
}


func item_sprite(_registry_name: String, family: String, tier: int) -> Dictionary:
	var t: int = tier % TIER_TINTS.size()
	if t < 0:
		t += TIER_TINTS.size()
	return {
		"sprite": str(ITEM_FAMILY_ICONS.get(family, ITEM_OTHER_ICON)),
		"tint": TIER_TINTS[t],
	}


func profession_sprite(profession: String, strain_kind: String) -> Dictionary:
	var sid: int = int(PROFESSION_SYMBOL_IDS.get(profession, 256))
	var base: Dictionary = resolve(sid, [])
	var sprite: String = str(base["sprite"]) if typeof(base) == TYPE_DICTIONARY else ""
	var tint: String = str(base.get("tint", "parchment")) if typeof(base) == TYPE_DICTIONARY else "parchment"
	if strain_kind == "strange":
		return {"sprite": sprite, "tint": "rare", "scale": 1.1}
	return {"sprite": sprite, "tint": tint, "scale": 1.0}
```

- [ ] **Step 6: Run tests to verify pass and content audit stays green**

Run: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_sprite_registry`
Expected: `1 files, 5 passed, 0 failures`.
Run: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_content_pack`
Expected: all pass (audit clean; symbol count 112 unchanged).

- [ ] **Step 7: Commit**

```bash
git add godot/.gitignore godot/assets godot/content/presentation/symbols.json godot/presentation/palette.gd godot/presentation/sprite_registry.gd godot/tests/test_sprite_registry.gd
git commit -m "Plan 2 T1: CC0 Kenney assets, palette, sprite registry"
```

---

### Task 2: Content autoload — typed definitions, freeze, audit-on-load

**Files:**
- Create: `godot/platform/defs/locked_def.gd`, `godot/platform/defs/item_def.gd`, `godot/platform/defs/menace_def.gd`, `godot/platform/defs/feat_def.gd`, `godot/platform/defs/strain_def.gd`, `godot/platform/defs/profession_def.gd`, `godot/platform/defs/post_def.gd`, `godot/platform/defs/map_def.gd`, `godot/platform/defs/site_def.gd`, `godot/platform/defs/script_def.gd`, `godot/autoload/content.gd`, `godot/tests/test_content_service.gd`
- Modify: `godot/platform/contentload.gd` (header comment only — record the anchor-suite reconciliation ruling)

**Interfaces:**
- Consumes: `ContentLoad.load_all(content_dir)`, `ContentLoad.lint_strings(regs)`, `ContentLoad.check(content_dir)`, `ContentAudit.audit(regs)`, `CradleEngine.data_from_regs(regs)`.
- Produces `Content` autoload (`res://autoload/content.gd`, `extends Node`, no class_name):
  - `var last_error: String`
  - `func load_content(content_dir: String = "res://content", run_audit: bool = OS.is_debug_build()) -> bool`
  - `func load_regs(regs: Dictionary, run_audit: bool = true) -> bool`
  - `func registries() -> Dictionary` (deep copy of the loaded 48 docs)
  - `func data() -> Dictionary` (deep copy of thawed registry tables keyed by registry name, scripts as `<name>_scripts`; same shape as `CradleEngine.data_from_regs`)
  - `func items() -> Array` (182 `ItemDef` across `items`, `tonics`, `folio_items`, `valuables` in that order)
  - `func menaces() -> Array` (78), `func feats() -> Array` (58), `func strains() -> Array` (15), `func professions() -> Array` (6), `func posts() -> Array` (17), `func maps() -> Array` (4 world maps), `func sites() -> Array` (11), `func scripts() -> Array` (all script rows across the 11 `world/scripts/siteNN.json` files in load order)
  - `func text(ident: String) -> String` (same lookup order as `CradleEngine.text`: `strings`, `dialogue`, `runtime`; missing → ident)
- Typed Resource defs: every def extends `res://platform/defs/locked_def.gd`, has typed public properties with setters that ignore writes after `freeze()`, plus `func freeze() -> void` and `func is_frozen() -> bool`. Exact fields:
  - `ItemDef`: `id: String`, `name: String`, `registry: String`, `family: String`, `value: int`, `cost: int`, `data: Dictionary`
  - `MenaceDef`: `id: int`, `name: String`, `tier: String`, `disp: String`, `hp: int`, `xp: int`, `band_min: int`, `pack_max: int`, `data: Dictionary`
  - `FeatDef`: `id: int`, `name: String`, `mp: int`, `domain: String`, `feat_class: String`, `vacant: bool`, `data: Dictionary`
  - `StrainDef`: `id: String`, `name: String`, `kind: String`, `lifespan_years: int`, `data: Dictionary`
  - `ProfessionDef`: `id: String`, `name: String`, `feat_rate: int`, `data: Dictionary`
  - `PostDef`: `id: int`, `name: String`, `kind: String`, `map_id: String`, `pos: Array`, `data: Dictionary`
  - `MapDef`: `id: String`, `name: String`, `width: int`, `height: int`, `grid: Array`, `features: Array`, `data: Dictionary`
  - `SiteDef`: `id: String`, `name: String`, `width: int`, `height: int`, `grid: Array`, `data: Dictionary`
  - `ScriptDef`: `id: String`, `at: Array`, `on: String`, `data: Dictionary`

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_content_service`

- [ ] **Step 1: Write the failing test**

Create `godot/tests/test_content_service.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Content := preload("res://autoload/content.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const ItemDef := preload("res://platform/defs/item_def.gd")
const MenaceDef := preload("res://platform/defs/menace_def.gd")
const MapDef := preload("res://platform/defs/map_def.gd")
const SiteDef := preload("res://platform/defs/site_def.gd")
const ScriptDef := preload("res://platform/defs/script_def.gd")


func _fresh() -> Variant:
	var svc = Content.new()
	t.is_true(svc.load_content("res://content", true), "pack loads and audits clean: " + str(svc.last_error))
	return svc


func test_loads_all_48_registries_into_typed_defs() -> void:
	var svc = _fresh()
	t.eq(svc.registries().size(), 48, "48 registry documents")
	t.eq(svc.items().size(), 182, "182 item identities (D01)")
	t.is_true(svc.items()[0] is ItemDef, "ItemDef resource")
	t.eq(svc.items()[0].registry, "items", "first item group")
	t.eq(svc.menaces().size(), 78, "78 menaces")
	t.is_true(svc.menaces()[0] is MenaceDef, "MenaceDef")
	t.eq(svc.menaces()[0].id, 1, "menace id thawed to int")
	t.eq(svc.menaces()[0].hp, 6, "menace hp thawed to int")
	t.eq(svc.feats().size(), 58, "58 feats")
	t.eq(svc.strains().size(), 15, "15 strains")
	t.eq(svc.professions().size(), 6, "6 professions")
	t.eq(svc.posts().size(), 17, "17 posts")
	t.eq(svc.maps().size(), 4, "4 world maps")
	t.eq(svc.maps()[0] is MapDef, true, "MapDef")
	t.eq(svc.maps()[0].width, 75, "province width int")
	t.eq(svc.sites().size(), 11, "11 sites")
	t.eq(svc.sites()[0] is SiteDef, true, "SiteDef")
	t.eq(svc.sites()[0].width, 30, "site width int")
	var scripts: Array = svc.scripts()
	t.is_true(scripts.size() > 0, "scripts flattened")
	t.eq(scripts[0] is ScriptDef, true, "ScriptDef")
	t.eq(svc.text("bad_args"), "Invalid command arguments.", "text lookup")
	t.eq(svc.text("no_such_text_id"), "no_such_text_id", "missing text falls back to id")
	svc.free()


func test_typed_defs_are_frozen_and_getters_return_copies() -> void:
	var svc = _fresh()
	var menace = svc.menaces()[0]
	t.is_true(menace.is_frozen(), "defs frozen")
	menace.hp = 999
	t.eq(menace.hp, 6, "frozen def ignores writes")
	var regs: Dictionary = svc.registries()
	regs["registries/menaces.json"]["rows"][0]["hp"] = 999
	t.eq(int(svc.registries()["registries/menaces.json"]["rows"][0]["hp"]), 6, "registries() returns a copy")
	var data: Dictionary = svc.data()
	data["menaces"][0]["hp"] = 999
	t.eq(int(svc.data()["menaces"][0]["hp"]), 6, "data() returns a copy")
	svc.free()


func test_audit_runs_in_dev_and_rejects_violations_only_when_enabled() -> void:
	var svc = _fresh()
	var bad: Dictionary = ContentLoad.load_all("res://content").duplicate(true)
	bad["registries/menaces.json"]["rows"][0]["glyph_symbol_id"] = 999
	t.is_false(svc.load_regs(bad, true), "audit violation rejects when audit enabled")
	t.is_true(svc.last_error != "", "last_error names the violation")
	t.is_true(svc.load_regs(bad, false), "audit skipped when disabled")
	t.eq(svc.menaces().size(), 78, "defs still built without audit")
	svc.free()


func test_check_summary_remains_python_parity() -> void:
	# ContentLoad.check keeps Python's count (ANCHOR_CHECKS empty + rules);
	# the Godot audit runs in Content.load_content/load_regs instead.
	t.is_true(ContentLoad.check("res://content"), "check passes")
```

- [ ] **Step 2: Run test to verify it fails**

Run: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_content_service`
Expected: failure because `res://autoload/content.gd` and defs do not exist. (Every `Content.new()` instance is a `Node`; free it at the end of each test so the run reports no leaked ObjectDB instances.)

- [ ] **Step 3: Implement the locked base and typed defs**

`godot/platform/defs/locked_def.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
## Base Resource for frozen content definitions: subclass property setters
## check _locked and ignore writes after freeze() (read-only discipline).
extends Resource

var _locked := false


func freeze() -> void:
	_locked = true


func is_frozen() -> bool:
	return _locked
```

`item_def.gd` (repeat this exact pattern for the other eight files with their fields from the Interfaces block; cast `int(...)`/`str(...)`/`bool(...)` in the builder):

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://platform/defs/locked_def.gd"

var id: String:
	get: return _id
	set(v):
		if _locked: return
		_id = v
var _id: String = ""
var name: String:
	get: return _name
	set(v):
		if _locked: return
		_name = v
var _name: String = ""
var registry: String:
	get: return _registry
	set(v):
		if _locked: return
		_registry = v
var _registry: String = ""
var family: String:
	get: return _family
	set(v):
		if _locked: return
		_family = v
var _family: String = ""
var value: int:
	get: return _value
	set(v):
		if _locked: return
		_value = v
var _value: int = 0
var cost: int:
	get: return _cost
	set(v):
		if _locked: return
		_cost = v
var _cost: int = 0
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
```

`MapDef` has `id`, `name`, `width`, `height`, `grid`, `features`, `data`; `SiteDef` has `id`, `name`, `width`, `height`, `grid`, `data`. `data` dictionaries are deep copies (`duplicate(true)`), never shared with `_regs`.

- [ ] **Step 4: Implement `godot/autoload/content.gd`**

```gdscript
# Version: 0.3.0-dev | 2027-01-01
## Content autoload (spec §4.3): loads and freezes the 48 JSON registries,
## thaws rows into typed Resource definitions, exposes read-only copies and
## text lookup, and runs ContentAudit.audit in dev/test builds.
##
## RULING (T3 minor reconciliation): ContentLoad.check() keeps Python's
## exact summary line ("<N> registry files; <ANCHOR_CHECKS+1> anchor suites")
## because Python's ANCHOR_CHECKS is empty today and the count is parity
## contract; the Godot content audit is enforced here via ContentAudit.audit
## when OS.is_debug_build() is true (dev/test), and `check()` stays unchanged.
##
## Headless note: autoload identifiers are unavailable in `-s` test runs, so
## tests preload this script and call .new() + load_content(); `_ready()`
## also loads the shipped pack for normal app boot.
extends Node

const ContentLoad := preload("res://platform/contentload.gd")
const ContentAudit := preload("res://platform/contentaudit.gd")
const CradleEngine := preload("res://sim/engine.gd")
const ItemDef := preload("res://platform/defs/item_def.gd")
const MenaceDef := preload("res://platform/defs/menace_def.gd")
const FeatDef := preload("res://platform/defs/feat_def.gd")
const StrainDef := preload("res://platform/defs/strain_def.gd")
const ProfessionDef := preload("res://platform/defs/profession_def.gd")
const PostDef := preload("res://platform/defs/post_def.gd")
const MapDef := preload("res://platform/defs/map_def.gd")
const SiteDef := preload("res://platform/defs/site_def.gd")
const ScriptDef := preload("res://platform/defs/script_def.gd")

const ITEM_REGISTRIES := ["items", "tonics", "folio_items", "valuables"]
const WORLD_MAPS := ["province", "ziggurat_sun", "ziggurat_drowned", "deeps"]

var last_error := ""
var _regs: Dictionary = {}
var _data: Dictionary = {}
var _items: Array = []
var _menaces: Array = []
var _feats: Array = []
var _strains: Array = []
var _professions: Array = []
var _posts: Array = []
var _maps: Array = []
var _sites: Array = []
var _scripts: Array = []


func _ready() -> void:
	if _regs.is_empty():
		load_content()


func load_content(content_dir: String = "res://content", run_audit: bool = OS.is_debug_build()) -> bool:
	last_error = ""
	var regs: Dictionary = ContentLoad.load_all(content_dir)
	if regs.is_empty():
		last_error = ContentLoad.last_error
		return false
	if not ContentLoad.lint_strings(regs):
		last_error = ContentLoad.last_error
		return false
	return load_regs(regs, run_audit)


func load_regs(regs: Dictionary, run_audit: bool = true) -> bool:
	last_error = ""
	if run_audit:
		var violations: Array = ContentAudit.audit(regs)
		if not violations.is_empty():
			last_error = str(violations[0])
			return false
	_regs = regs.duplicate(true)
	_data = CradleEngine.data_from_regs(_regs)
	_build_defs()
	return true


func registries() -> Dictionary:
	return _regs.duplicate(true)


func data() -> Dictionary:
	return _data.duplicate(true)


func items() -> Array:
	return _items.duplicate()
# menaces(), feats(), strains(), professions(), posts(), maps(), sites(), scripts()
# return `_<name>.duplicate()` the same way.


func text(ident: String) -> String:
	for name in ["strings", "dialogue", "runtime"]:
		for r in _data.get(name, []):
			if r.get("id", null) == ident:
				return str(r.get("text", ident))
	return ident


func _build_defs() -> void:
	_items = []
	for registry_name in ITEM_REGISTRIES:
		for row in _data.get(registry_name, []):
			var d = ItemDef.new()
			d.id = str(row.get("id", ""))
			d.name = str(row.get("name", ""))
			d.registry = registry_name
			d.family = str(row.get("family", ""))
			d.value = int(row.get("value", 0))
			d.cost = int(row.get("cost", 0))
			d.data = (row as Dictionary).duplicate(true)
			d.freeze()
			_items.append(d)
	_menaces = []
	for row in _data.get("menaces", []):
		var d = MenaceDef.new()
		d.id = int(row.get("id", 0))
		d.name = str(row.get("name", ""))
		d.tier = str(row.get("tier", ""))
		d.disp = str(row.get("disp", ""))
		d.hp = int(row.get("hp", 0))
		d.xp = int(row.get("xp", 0))
		d.band_min = int(row.get("band_min", 0))
		d.pack_max = int(row.get("pack_max", 0))
		d.data = (row as Dictionary).duplicate(true)
		d.freeze()
		_menaces.append(d)
	# feats: id/name/mp/domain/feat_class(row["class"])/vacant/data
	# strains: id/name/kind/lifespan_years/data
	# professions: id/name/feat_rate/data
	# posts: id/name/kind/map_id/pos/data
	# maps: for id in WORLD_MAPS -> _regs["world/%s.json" % id]["rows"][0] -> MapDef
	# sites: for each sorted path under _regs keys starting "world/sites/" -> rows[0] -> SiteDef
	# scripts: for each sorted path starting "world/scripts/" -> rows -> ScriptDef(id, at, on, data)
```

Implement all eight builder loops exactly per the Interfaces field list (scripts: `d.id = str(row.get("id", ""))`, `d.at = (row.get("at", []) as Array).duplicate(true)`, `d.on = str(row.get("on", ""))`, `d.data = row.duplicate(true)`; maps iterate `WORLD_MAPS` and read `_regs["world/%s.json" % name]["rows"][0]`; sites/scripts iterate `_regs.keys()` filtered by prefix and sorted — `_regs` key insertion order is already sorted per group, use sorted keys for determinism).

Add to the `contentload.gd` header comment (no behaviour change): `check()` keeps Python's summary count (ANCHOR_CHECKS is empty in Python today); the content audit is enforced by the `Content` autoload in dev/test (`ContentAudit.audit`) rather than changing `check()`'s parity output.

- [ ] **Step 5: Run tests and commit**

Run: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_content_service`
Expected: `1 files, 4 passed, 0 failures`, zero leaked-instance warnings.

```bash
git add godot/platform/defs godot/autoload/content.gd godot/platform/contentload.gd godot/tests/test_content_service.gd
git commit -m "Plan 2 T2: Content autoload with typed frozen defs and audit-on-load"
```

---

### Task 3: Config and Saves autoload services

**Files:**
- Create: `godot/autoload/config.gd`, `godot/autoload/saves.gd`, `godot/tests/test_config_service.gd`, `godot/tests/test_saves_service.gd`
- Modify: none

**Interfaces:**
- Consumes: `Paths` (`resolve_paths`, `load_config`, `save_config`), `SaveIO`, `Persistence` (`snapshot`, `validate`, `validate_member`), `State`, `CradleEngine.build_engine` (tests).
- Produces:
  - `Config` autoload (`res://autoload/config.gd`, `extends Node`): vars `paths`, `window_scale: int`, `time_lag: int`, `sound: bool`, `debug: bool`; `func setup(home: String = "", env = null) -> void`; `func document() -> Dictionary` (config dict with `path` for `Paths.save_config`); `func save() -> Variant` (`{}` or error record); `func update_from_echo(echo: Dictionary) -> bool` (if `time_lag` or `sound` differs: update both, call `save()`, return true; else false — matches Python `GameApp.dispatch`); `func set_window_scale(value: int) -> Variant` (validate 1..3, update, `save()`, return `{}` or `{"__err__": "ValueError", "msg": "Invalid configuration"}`); `_ready()` calls `setup()`.
  - `Saves` autoload (`res://autoload/saves.gd`, `extends Node`): vars `paths`; `func setup(regs: Dictionary, home: String = "", env = null) -> void`; `func home_path() -> String`; `func write_slot(slot, doc) -> Variant`; `func read_slot(slot) -> Variant`; `func list_slots() -> Array` (SaveIO list: 5 entries `{slot, exists, label}`); `func slot_summaries() -> Array` (5 entries `{slot:int, label:String, exists:bool, valid:bool, post:int, members:int, days:int, tick:int, error:String}`); `func backup_member(member) -> Variant`; `func restore_member(filename) -> Variant`; `func erase_all(confirm) -> Variant`; `func make_sinks() -> Dictionary` returning `{save_sink, read_sink, backup_sink, restore_sink, erase_sink}` bound to this service's paths/validators (same shapes as `CradleEngine._make_sinks`; used by Main/tests); `_ready()` does nothing (Main calls `setup` once Content is loaded).

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_config_service` and `-- --filter test_saves_service`.

- [ ] **Step 1: Write the failing config test**

Create `godot/tests/test_config_service.gd` (pattern for temp home; remove it at the end):

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Config := preload("res://autoload/config.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t3-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func test_defaults_corrupt_fallback_and_env_override() -> void:
	var home := _home("cfg")
	var svc = Config.new()
	svc.setup(home)
	t.eq(svc.window_scale, 1, "default window_scale")
	t.eq(svc.time_lag, 4, "default time_lag")
	t.eq(svc.sound, true, "default sound")
	t.eq(svc.debug, false, "default debug")
	write_text(home + "/config.json", "{not json")
	svc.setup(home)
	t.eq(svc.time_lag, 4, "corrupt config defaults")
	write_text(home + "/config.json", '{"window_scale": 9, "time_lag": 3, "sound": false, "debug": "yes"}')
	svc.setup(home)
	t.eq(svc.window_scale, 1, "invalid window_scale defaults independently")
	t.eq(svc.time_lag, 3, "valid time_lag kept")
	t.eq(svc.sound, false, "valid sound kept")
	t.eq(svc.debug, false, "invalid debug defaults")
	svc.setup(home, {"CRADLE_HOME": home, "CRADLE_DEBUG": "1"})
	t.eq(svc.debug, true, "CRADLE_DEBUG=1 forces debug")
	svc.free()
	Paths.remove_tree(home)


func test_save_reload_echo_and_window_scale() -> void:
	var home := _home("echo")
	var svc = Config.new()
	svc.setup(home)
	svc.time_lag = 6
	svc.sound = false
	t.eq(svc.save(), {}, "save succeeds")
	var again = Config.new()
	again.setup(home)
	t.eq(again.time_lag, 6, "time_lag persisted")
	t.eq(again.sound, false, "sound persisted")
	t.is_false(again.update_from_echo({"time_lag": 6, "sound": false}), "unchanged echo returns false")
	t.is_true(again.update_from_echo({"time_lag": 7, "sound": false}), "changed echo returns true")
	var third = Config.new()
	third.setup(home)
	t.eq(third.time_lag, 7, "echo change persisted")
	t.eq(third.set_window_scale(2), {}, "valid window_scale")
	t.eq(third.set_window_scale(4)["__err__"], "ValueError", "invalid window_scale rejected")
	var fourth = Config.new()
	fourth.setup(home)
	t.eq(fourth.window_scale, 2, "window_scale persisted")
	svc.free()
	again.free()
	third.free()
	fourth.free()
	Paths.remove_tree(home)
```

- [ ] **Step 2: Write the failing saves test**

Create `godot/tests/test_saves_service.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Saves := preload("res://autoload/saves.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const CradleEngine := preload("res://sim/engine.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t3s-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func _snapshot_doc(home: String, regs: Dictionary) -> Dictionary:
	var engine = CradleEngine.build_engine(7, home)
	t.is_true(engine != null, "engine built")
	var result: Array = engine.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.eq(result[result.size() - 1]["kind"], "MENU", "session.new menu")
	return PersistenceSnapshot.snapshot(engine.s, engine.rng)
```

Use `const Persistence := preload("res://sim/persistence.gd")` for the snapshot call (not a placeholder name). Add these tests:

```gdscript
func test_slot_round_trip_and_summaries() -> void:
	var home := _home("slots")
	var regs := ContentLoad.load_all("res://content")
	var svc = Saves.new()
	svc.setup(regs, home)
	var doc := _snapshot_doc(home, regs)
	var written = svc.write_slot(2, doc)
	t.is_true(typeof(written) == TYPE_STRING, "write returns path string")
	var listed: Array = svc.list_slots()
	t.eq(listed.size(), 5, "five slots")
	t.is_true(bool(listed[2]["exists"]), "slot 2 exists")
	t.is_true(not bool(listed[1]["exists"]), "slot 1 empty")
	var summaries: Array = svc.slot_summaries()
	t.eq(summaries.size(), 5, "five summaries")
	t.is_true(bool(summaries[2]["valid"]), "slot 2 valid")
	t.eq(int(summaries[2]["post"]), 1, "summary post context")
	t.eq(int(summaries[2]["members"]), 0, "summary member count")
	var doc_again = svc.read_slot(2)
	t.eq(doc_again["schema_version"], 1, "read back schema")
	write_text(home + "/saves/slot3.json", "{broken")
	var corrupt: Array = svc.slot_summaries()
	t.is_true(bool(corrupt[3]["exists"]), "corrupt slot exists")
	t.is_false(bool(corrupt[3]["valid"]), "corrupt slot invalid")
	t.is_true(str(corrupt[3]["error"]) != "", "corrupt error text")
	svc.free()
	Paths.remove_tree(home)


func test_member_backup_restore_and_erase_confirmation() -> void:
	var home := _home("erase")
	var regs := ContentLoad.load_all("res://content")
	var svc = Saves.new()
	svc.setup(regs, home)
	var doc := _snapshot_doc(home, regs)
	svc.write_slot(1, doc)
	svc.write_slot(0, doc)
	var member: Dictionary = doc["roster"][0]
	var backup = svc.backup_member(member)
	t.is_true(typeof(backup) == TYPE_STRING, "backup written")
	var restored = svc.restore_member("member1.json")
	t.eq(restored["id"], member["id"], "restored member id")
	t.eq(svc.erase_all(false), null, "confirm false no-op")
	t.is_true(FileAccess.file_exists(home + "/saves/slot1.json"), "slot survives non-confirm")
	t.eq(svc.erase_all(true), null, "confirm true erases")
	t.is_true(not FileAccess.file_exists(home + "/saves/slot1.json"), "slot erased")
	t.is_true(not FileAccess.file_exists(home + "/saves/slot0.json"), "autosave erased")
	t.is_true(FileAccess.file_exists(home + "/backups/member1.json"), "backups separate (FR-SAV-003)")
	svc.free()
	Paths.remove_tree(home)


func test_make_sinks_bind_service_and_engine_round_trips() -> void:
	var home := _home("sinks")
	var regs := ContentLoad.load_all("res://content")
	var svc = Saves.new()
	svc.setup(regs, home)
	var sinks: Dictionary = svc.make_sinks()
	var engine = CradleEngine.build_engine(7, home)
	engine.save_sink = sinks["save_sink"]
	engine.read_sink = sinks["read_sink"]
	engine.dispatch({"verb": "session.new", "actor": null, "args": {}})
	var saved: Array = engine.dispatch({"verb": "session.save", "actor": null, "args": {"slot": 1}})
	t.eq(saved[0]["kind"], "SAVE_WRITTEN", "save event")
	var loaded: Array = engine.dispatch({"verb": "session.continue", "actor": null, "args": {"slot": 1}})
	t.eq(loaded[0]["kind"], "MENU", "continue returns post menu")
	svc.free()
	Paths.remove_tree(home)
```

(All `Config.new()` / `Saves.new()` instances are `Node`s — free every one before the test returns; the run must show zero leaked-instance warnings.)

Add `const Persistence := preload("res://sim/persistence.gd")` at the top and use `Persistence.snapshot(...)` in `_snapshot_doc`.

- [ ] **Step 3: Run tests to verify they fail**

Run both filters; expected compile failures (`res://autoload/config.gd` / `saves.gd` missing).

- [ ] **Step 4: Implement `config.gd` and `saves.gd`**

`godot/autoload/config.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
## Config autoload (spec §4.3): config.json persistence over Paths.
extends Node

const Paths := preload("res://platform/paths.gd")

var paths
var window_scale: int = 1
var time_lag: int = 4
var sound: bool = true
var debug: bool = false


func _ready() -> void:
	if paths == null:
		setup()


func setup(home: String = "", env = null) -> void:
	paths = Paths.resolve_paths(env)
	if home != "":
		paths = Paths.new(home, paths.content)
	var cfg: Dictionary = Paths.load_config(paths.config, env)
	window_scale = int(cfg["window_scale"])
	time_lag = int(cfg["time_lag"])
	sound = bool(cfg["sound"])
	debug = bool(cfg["debug"])


func document() -> Dictionary:
	return {
		"window_scale": window_scale, "time_lag": time_lag,
		"sound": sound, "debug": debug, "path": paths.config,
	}


func save() -> Variant:
	return Paths.save_config(document())


func update_from_echo(echo: Dictionary) -> bool:
	var new_lag: int = int(echo.get("time_lag", time_lag))
	var new_sound: bool = bool(echo.get("sound", sound))
	if new_lag == time_lag and new_sound == sound:
		return false
	time_lag = new_lag
	sound = new_sound
	save()
	return true


func set_window_scale(value: int) -> Variant:
	if value < 1 or value > 3:
		return {"__err__": "ValueError", "msg": "Invalid configuration"}
	window_scale = value
	return save()
```

`godot/autoload/saves.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
## Saves autoload (spec §4.3): slot 0-4 + backup/restore I/O over Paths.
extends Node

const Paths := preload("res://platform/paths.gd")
const SaveIO := preload("res://platform/saveio.gd")
const Persistence := preload("res://sim/persistence.gd")

var paths
var _regs: Dictionary = {}


func setup(regs: Dictionary, home: String = "", env = null) -> void:
	paths = Paths.resolve_paths(env)
	if home != "":
		paths = Paths.new(home, paths.content)
	_regs = regs.duplicate(true)


func home_path() -> String:
	return str(paths.home)


func _save_validator(doc) -> Dictionary:
	return Persistence.validate(doc, _regs)


func write_slot(slot, doc) -> Variant:
	return SaveIO.write_slot(slot, doc, paths, _save_validator)


func read_slot(slot) -> Variant:
	return SaveIO.read_slot(slot, paths, _save_validator)


func list_slots() -> Array:
	return SaveIO.list_slots(paths)


func slot_summaries() -> Array:
	var out: Array = []
	for info in SaveIO.list_slots(paths):
		var row := {
			"slot": int(info["slot"]), "label": str(info["label"]),
			"exists": bool(info["exists"]), "valid": false, "post": -1,
			"members": 0, "days": 0, "tick": 0, "error": "",
		}
		if row["exists"]:
			var doc: Variant = read_slot(row["slot"])
			if typeof(doc) == TYPE_DICTIONARY and (doc as Dictionary).has("__err__"):
				row["error"] = str((doc as Dictionary).get("msg", "invalid save"))
			else:
				var d: Dictionary = doc
				var engine: Dictionary = d.get("engine", {})
				row["valid"] = true
				row["post"] = int(engine.get("post_context", -1))
				row["members"] = (d.get("expedition", {}).get("members", []) as Array).size()
				row["days"] = int(d.get("clock_days", 0))
				row["tick"] = int(d.get("tick", 0))
		out.append(row)
	return out


func backup_member(member) -> Variant:
	return SaveIO.backup_member(member, paths, Persistence.validate_member)


func restore_member(filename) -> Variant:
	return SaveIO.restore_member(filename, paths, Persistence.validate_member)


func erase_all(confirm) -> Variant:
	return SaveIO.erase_all(confirm, paths)


func make_sinks() -> Dictionary:
	return {
		"save_sink": func(slot, doc): return write_slot(slot, doc),
		"read_sink": func(slot): return read_slot(slot),
		"backup_sink": func(member): return backup_member(member),
		"restore_sink": func(filename): return restore_member(filename),
		"erase_sink": func(confirm): return erase_all(confirm),
	}
```

- [ ] **Step 5: Run tests and commit**

Run both filters; expected `1 files, 3 passed, 0 failures` each (adjust passed count if more test methods were added in this task; zero failures required).

```bash
git add godot/autoload/config.gd godot/autoload/saves.gd godot/tests/test_config_service.gd godot/tests/test_saves_service.gd
git commit -m "Plan 2 T3: Config and Saves autoload services"
```

---

### Task 4: MenuController, input tokens, entry forms

**Files:**
- Create: `godot/presentation/input_tokens.gd`, `godot/presentation/menu_controller.gd`, `godot/tests/test_input_tokens.gd`, `godot/tests/test_menu_controller.gd`
- Modify: none

**Interfaces:**
- Consumes: `regs` dictionary (`presentation/menus.json`, `registries/rules.json`), `Commands.VERBS`, `Journey`, `State.project`.
- Produces:
  - `InputTokens` (`res://presentation/input_tokens.gd`): `static func translate_key_name(name: String) -> Variant` (port of `src/cradle/ui/inputmap.py`: `{"kind", "value"}` token or `null`), `static func translate_event(event: InputEvent) -> Variant` (uses `InputMap` actions `game_move_n/e/s/w`, `game_accept`, `game_cancel`, `game_backspace`, `game_page_next/prev` when present, then `InputEventKey` keycode/unicode; returns token or `null`).
  - `MenuController` (`res://presentation/menu_controller.gd`): `_init(regs: Dictionary)` — thaws the `presentation/menus.json` rows before building `descriptors` (`CradleEngine._thaw_json(regs["presentation/menus.json"]["rows"])`) so option args (`slot`, `page`, `option_index`) are ints, not JSON floats; `open(descriptor, ctx, data_rows)` copies the options array (`duplicate(false)`) and `_command` deep-copies `option.args` (`duplicate(true)`) so descriptors are never mutated; public vars `descriptors: Dictionary`, `title: String`, `ident: String`, `options: Array`, `ctx: Dictionary`, `page: int`, `form: Variant`, `buffer: String`, `error: String`, `phase: String`, `member_ids: Array`, `stock_rows: Dictionary`, `post_context: Variant`; methods `open(descriptor: Variant, ctx: Dictionary = {}, data_rows: Array = [])`, `consume(pending: Array, projection: Dictionary)`, `handle_token(tok: Variant) -> Variant` (command dict `{verb, actor, args}` or `null`), `render_rows() -> Array` (exact port of Python `MenuSession.render_rows`), `visible_options() -> Array` (12-option page slice), `_command(option: Dictionary) -> Variant`.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_input_tokens` and `-- --filter test_menu_controller`.

- [ ] **Step 1: Write `test_input_tokens.gd`**

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const InputTokens := preload("res://presentation/input_tokens.gd")


func test_key_name_table_matches_python() -> void:
	var cases := {
		"UP": {"kind": "direction", "value": "N"}, "KP_6": {"kind": "direction", "value": "E"},
		"DOWN": {"kind": "direction", "value": "S"}, "LEFT": {"kind": "direction", "value": "W"},
		"RETURN": {"kind": "enter", "value": "ENTER"}, "ENTER": {"kind": "enter", "value": "ENTER"},
		"ESCAPE": {"kind": "escape", "value": "ESC"}, "BACKSPACE": {"kind": "backspace", "value": ""},
		"TAB": {"kind": "page", "value": 1}, "PAGEUP": {"kind": "page", "value": -1},
		"PAGEDOWN": {"kind": "page", "value": 1}, "N0": {"kind": "key", "value": "0"},
		"n7": {"kind": "key", "value": "7"}, "S": {"kind": "key", "value": "S"},
		"SPACE": {"kind": "text", "value": " "}, "MINUS": {"kind": "key", "value": "-"},
		"EQUALS": {"kind": "key", "value": "="},
	}
	for name in cases:
		t.eq(InputTokens.translate_key_name(name), cases[name], name + " token")
	t.eq(InputTokens.translate_key_name("F1"), null, "unknown key name returns null")


func test_key_event_translation_uses_keycodes() -> void:
	var up := InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	t.eq(InputTokens.translate_event(up), {"kind": "direction", "value": "N"}, "arrow up")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	t.eq(InputTokens.translate_event(enter), {"kind": "enter", "value": "ENTER"}, "enter")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	t.eq(InputTokens.translate_event(esc), {"kind": "escape", "value": "ESC"}, "escape")
	var letter := InputEventKey.new()
	letter.keycode = KEY_A
	letter.pressed = true
	t.eq(InputTokens.translate_event(letter), {"kind": "key", "value": "A"}, "letter key")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	t.eq(InputTokens.translate_event(space), {"kind": "text", "value": " "}, "space")
	var back := InputEventKey.new()
	back.keycode = KEY_BACKSPACE
	back.pressed = true
	t.eq(InputTokens.translate_event(back), {"kind": "backspace", "value": ""}, "backspace")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	t.eq(InputTokens.translate_event(tab), {"kind": "page", "value": 1}, "tab page")
```

- [ ] **Step 2: Write `test_menu_controller.gd`**

Port the Python presentation tests using the Godot `Journey` harness. Required test methods and assertions:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Journey := preload("res://tests/harness/journey.gd")
const State := preload("res://sim/state.gd")
const Commands := preload("res://sim/commands.gd")
const MenuController := preload("res://presentation/menu_controller.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t4-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return ProjectSettings.globalize_path(rel).trim_suffix("/")


func _tok(name: String) -> Variant:
	return InputTokens.translate_key_name(name)


func test_every_descriptor_option_uses_a_registered_verb() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	for row in menu.descriptors.values():
		for option in row["options"]:
			t.is_true(Commands.VERBS.has(str(option["verb"])), "%s option %s verb" % [row["id"], option["verb"]])
			if Commands.VERBS.has(str(option["verb"])):
				t.eq(typeof(option.get("args", {})), TYPE_DICTIONARY, "args dict")
	# thawed numeric args must be ints, never JSON floats
	var slot_option: Dictionary = menu.descriptors["save_slots"]["options"][1]
	t.eq(typeof(slot_option["args"]["slot"]), TYPE_INT, "save_slots slot arg thawed to int")
	t.eq(slot_option["args"]["slot"], 1, "slot value 1")
	var outfit_page: Dictionary = menu.descriptors["outfitter"]["options"][0]
	t.eq(typeof(outfit_page["args"]["page"]), TYPE_INT, "outfitter page arg thawed to int")


func test_menu_forms_produce_command_dicts_and_never_mutate_state() -> void:
	var home := _home("forms")
	var j = Journey.new(home, 7)
	j.muster()
	var menu = MenuController.new(j.e.regs)
	menu.open("chapter")
	menu.phase = "post"
	t.eq(menu.handle_token(_tok("R")), null, "R not a chapter key")
	menu.handle_token(_tok("1"))
	menu.handle_token(_tok("ENTER"))
	for ch in "ALICE":
		menu.handle_token(_tok(ch))
	var cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd, {"verb": "chr.rename", "actor": null, "args": {"member": 1, "name": "ALICE"}}, "rename command")
	var result: Array = j.e.dispatch(cmd)
	t.is_true(result[0]["kind"] != "ERROR", "rename dispatches")
	menu.open("trail")
	menu.phase = "trail"
	t.eq(menu.handle_token(_tok("UP"))["args"], {"dir": "N"}, "arrow movement")
	t.eq(menu.handle_token(_tok("3"))["args"], {"dir": "N"}, "digit 3 movement")
	menu.open("credit")
	t.eq(menu.handle_token(_tok("ESCAPE"))["args"], {"menu_id": "post"}, "escape leaves to post")
	Paths.remove_tree(home)


func test_paged_script_menu_reaches_all_54_and_invalid_form_errors() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	var options: Array = []
	for i in range(1, 55):
		options.append({"key": str(i), "label": "Choice %d" % i, "verb": "site.choose", "args": {"option_index": i}})
	menu.open({"id": "console", "title": "Coordinates", "options": options})
	menu.handle_token(_tok("TAB"))
	var cmd = menu.handle_token(_tok("1"))
	t.eq(cmd["args"]["option_index"], 13, "page 2 first option")
	menu.open("credit")
	menu.handle_token(_tok("D"))
	menu.handle_token(_tok("X"))
	t.eq(menu.handle_token(_tok("ENTER")), null, "invalid int rejected")
	t.is_true(menu.error != "", "form error set")
	menu.handle_token(_tok("ESCAPE"))
	t.eq(menu.form, null, "escape cancels form")
	t.eq(menu.render_rows().size() >= 1, true, "render rows")


func test_consume_updates_menu_from_events_and_projection() -> void:
	var home := _home("consume")
	var j = Journey.new(home, 7)
	j.muster()
	var menu = MenuController.new(j.e.regs)
	t.eq(menu.ident, "boot", "constructor opens boot")
	var pending: Array = j.do("post.inspect", {"member": 1})
	t.eq(pending[0]["kind"], "STATE", "inspect emits STATE")
	t.is_true(pending[0]["data"]["member"]["id"] == 1, "inspect member payload")
	menu.consume(pending, State.project(j.e.s))
	t.eq(menu.phase, "post", "phase from projection")
	t.eq(menu.member_ids, [1, 2, 3, 4, 5, 6], "member ids tracked")
	t.eq(menu.ident, "boot", "STATE events do not change the open menu")
	menu.consume([{"kind": "MENU", "tick": 2, "data": {"menu_id": "post", "ctx": {}, "slots": []}}], State.project(j.e.s))
	t.eq(menu.ident, "post", "MENU event opens the descriptor")
	t.eq(menu.title, "Post services", "descriptor title")
	Paths.remove_tree(home)


func test_service_columns_map_to_roster_ids_and_fire_skin_form() -> void:
	var home := _home("columns")
	var j = Journey.new(home, 7)
	j.muster()
	j.do("chr.drop", {"member": 6})
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "white_hunter"})
	j.do("chr.accept", {"name": "New Hunter"})
	j.do("chr.add", {"member": 7})
	var menu = MenuController.new(j.e.regs)
	menu.consume([], State.project(j.e.s))
	menu.open("post")
	menu.handle_token(_tok("I"))
	menu.handle_token(_tok("6"))
	var cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"]["member"], 7, "column 6 maps to member id 7")
	var res: Array = j.e.dispatch(cmd)
	t.eq(res[0]["data"]["member"]["name"], "New Hunter", "column 6 dispatch")
	menu.open("post")
	menu.handle_token(_tok("9"))
	for digit in ["1", "6", "1"]:
		for ch in digit:
			menu.handle_token(_tok(ch))
		cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"]["dst_member"], 7, "trade column mapping")
	var trade: Array = j.e.dispatch(cmd)
	t.eq(trade[0]["kind"] != "ERROR", true, "trade dispatch")
	# fire skin form
	j.do("credit.withdraw", {"member": 1, "amount": 100})
	var stock: Array = j.e.s["stock"]
	var number := 0
	for i in stock.size():
		if stock[i] == "fire_1":
			number = i + 1
	var page := int(floor(float(number - 1) / 12.0))
	var pending: Array = j.do("shop.list", {"member": 1, "page": page})
	menu.consume(pending, State.project(j.e.s))
	menu.handle_token(_tok("B"))
	menu.handle_token(_tok("1"))
	menu.handle_token(_tok("ENTER"))
	for ch in str(number):
		menu.handle_token(_tok(ch))
	menu.handle_token(_tok("ENTER"))
	t.eq(menu.handle_token(_tok("R")), null, "skin field opened")
	cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"]["skin"], "rifle", "skin mapped R->rifle")
	var bought: Array = j.e.dispatch(cmd)
	t.is_true(bought[0]["kind"] != "ERROR", "buy dispatch")
	Paths.remove_tree(home)
```

Also add a feat-menu test: `j.do("post.use_feat", {"member": 2})`, `menu.consume`, assert first option args `feat == 1`, select key 1 then target column 1, command args `{"member": 2, "feat": 1, "target_member": 1}`, dispatch no ERROR (mirror Python `test_feat_menus_offer_legal_known_and_learnable_choices`). Add a test that the `chapter` "O" append does not mutate the stored `chapter` descriptor's option count (open chapter twice and compare descriptor options length before/after).

- [ ] **Step 3: Run tests to verify fail then implement**

Run both filters (expect missing preload failures). Implement `input_tokens.gd` and `menu_controller.gd` as exact ports of `src/cradle/ui/inputmap.py` and `src/cradle/ui/menukit.py`. `MenuController._init` must preload `CradleEngine` (`res://sim/engine.gd`) and thaw `regs["presentation/menus.json"]["rows"]` with `CradleEngine._thaw_json(...)`; `_command` copies option args with `(option.get("args", {}) as Dictionary).duplicate(true)`:
- Token dicts: `{"kind": ..., "value": ...}`. `translate_key_name` exactly as Python `translate` for strings (uppercase; `N<digit>` normalization; table entries; single-char key; else null).
- `translate_event`: handle `InputEventKey` (`pressed`, `not echo`) mapping keycodes: arrows/KP digits → directions, ENTER/KP_ENTER, ESCAPE, SPACE→text " ", MINUS/EQUAL, BACKSPACE, TAB/PAGEDOWN→page 1, PAGEUP→page -1, KEY_A..Z and KEY_0..9 and punctuation → key uppercase via `OS.get_keycode_string(event.keycode)`; also `InputEventJoypadButton` pressed: BUTTON_A→enter, BUTTON_B→escape, DPAD_UP/DOWN/LEFT/RIGHT→directions, BUTTON_LEFT_SHOULDER→page -1, BUTTON_RIGHT_SHOULDER→page 1; and first check `event.is_action_pressed("game_accept")` etc. when the actions exist in `InputMap` (guard with `InputMap.has_action`).
- MenuController: port `FORMS` table exactly (verb → array of `[field_name, label, type_tag]` with `"int"`/`"str"`/`"bool"`; Python FORMS has no `skin` entry — the `skin` field is appended dynamically for `shop.buy` when the stock row family is `"fire"`; port exactly). Copy `open`, `consume`, `_command`, `handle_key`→`handle_token`, `render_rows`, plus `visible_options`; preserve `profession` filter list (the 10 strange strains), `chapter` "O" option, pending training menu options with skill names `["attack","parry","swim","listen","spot_trap","disarm_trap","find_item","pick_lock","marksman"]`, page size 12, long numeric menu keys `["1","2","3","4","5","6","7","8","9","0","-","="]`, form validation/messages, bool Y/N/YES/NO, str lowercasing except `name`/`filename`, `skin` b/r mapping, `post.trade` dst 7 → `sell=true`, member column remap excluding verbs starting `chr.`/`adv.`/`util.` when `1 <= val <= member_ids.size()`, `shop.buy` fire family skin field, feat target field ranges (`feat in [1,2,3,4,44]` or `args.feat_id`), rank/branch tactics, combat actor column from `ctx.member` or `member_ids[0]`, contextual trail/site movement, ESC leave labels `["leave","refuse","no","turn back"]`, ENTER fallback `menu.return`, `site.choose` ENTER no-op.

- [ ] **Step 4: Run tests to verify pass and commit**

Run both filters; zero failures. Then:
```bash
git add godot/presentation/input_tokens.gd godot/presentation/menu_controller.gd godot/tests/test_input_tokens.gd godot/tests/test_menu_controller.gd
git commit -m "Plan 2 T4: MenuController, input tokens, entry forms"
```

---

### Task 5: Game autoload service and PhaseRouter

**Files:**
- Create: `godot/autoload/game.gd`, `godot/presentation/phase_router.gd`, `godot/tests/test_game_service.gd`, `godot/tests/test_phase_router.gd`
- Modify: none

**Interfaces:**
- Consumes: `CradleEngine.build_engine(seed, home)`, `State.project`, `Persistence.snapshot`, `SimTypes.PHASES`.
- Produces:
  - `Game` autoload (`res://autoload/game.gd`, `extends Node`):
    - signals `events_received(events: Array)`, `phase_changed(phase: String)`, `menu_changed(menu_id: String)`, `config_echo_changed(echo: Dictionary)`
    - vars `engine: Variant`, `seed: int`, `home: String`
    - `func start(seed_value: int = 7, p_home: String = "") -> bool` (builds engine via `CradleEngine.build_engine`; returns `engine != null`)
    - `func attach(p_engine) -> void` (tests/embedding: sets `engine = p_engine`; if engine has `seed`, copy it)
    - `func dispatch(cmd: Variant) -> Array`: if `engine == null` return `[]`; capture pre phase/menu/echo, call `engine.dispatch(cmd)` (note: dispatch returns Array always), emit `events_received(result)`, emit `phase_changed` when `engine.s["phase"]` changed, `menu_changed` when `engine.s["menu_id"]` changed, `config_echo_changed(engine.s["config_echo"].duplicate(true))` only when `time_lag` or `sound` changed; return result.
    - `func project() -> Dictionary` (deep copy via `State.project(engine.s)`, `{}` when no engine)
    - `func snapshot() -> Dictionary` (`Persistence.snapshot(engine.s, engine.rng)`)
    - `func phase() -> String`, `func menu_id() -> String`
  - `PhaseRouter` (`res://presentation/phase_router.gd`): `const SCENES := {"boot": "boot", "post": "post", "trail": "trail", "site": "site", "encounter": "combat", "combat": "combat", "tribunal": "tribunal", "demo": "demo"}`; `static func scene_key(projection: Dictionary) -> String` (returns mapped key or `""` for unknown/missing); `static func scene_path(key: String) -> String` (`"res://scenes/phase_%s.tscn" % key` for known keys, `""` unknown); `static func changed(prev_phase: String, next_phase: String) -> bool`.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_game_service` and `-- --filter test_phase_router`.

- [ ] **Step 1: Write the failing tests**

`test_game_service.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Game := preload("res://autoload/game.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t5-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func test_start_dispatch_signals_and_projection_is_a_copy() -> void:
	var home := _home("signals")
	var svc = Game.new()
	var seen_events: Array = []
	var seen_phases: Array = []
	var seen_menus: Array = []
	var seen_echo: Array = []
	svc.events_received.connect(func(events): seen_events.append(events.size()))
	svc.phase_changed.connect(func(p): seen_phases.append(p))
	svc.menu_changed.connect(func(m): seen_menus.append(m))
	svc.config_echo_changed.connect(func(e): seen_echo.append(e))
	t.is_true(svc.start(7, home), "engine starts")
	t.eq(svc.phase(), "boot", "placeholder phase boot")
	var result: Array = svc.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.is_true(result.size() > 0, "events returned")
	t.eq(seen_events.size(), 1, "events_received emitted")
	t.eq(seen_phases, ["post"], "phase_changed emitted")
	t.is_true(seen_menus.has("post"), "menu_changed emitted")
	t.is_true(seen_echo.size() == 0, "no config echo change on session.new")
	var proj: Dictionary = svc.project()
	proj["phase"] = "mutated"
	t.eq(svc.phase(), "post", "project returns detached copy")
	var cfg: Array = svc.dispatch({"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}})
	t.is_true(cfg[0]["kind"] != "ERROR", "config toggle succeeds")
	t.eq(seen_echo.size(), 1, "config_echo_changed emitted")
	t.eq(seen_echo[0]["sound"], false, "echo carries new sound")
	var snap: Dictionary = svc.snapshot()
	t.eq(snap["schema_version"], 1, "snapshot schema")
	svc.free()
	Paths.remove_tree(home)


func test_engine_null_is_safe() -> void:
	var svc = Game.new()
	t.eq(svc.dispatch({"verb": "session.new", "actor": null, "args": {}}), [], "no engine returns empty")
	t.eq(svc.project(), {}, "no engine project empty")
	svc.free()
```

`test_phase_router.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const PhaseRouter := preload("res://presentation/phase_router.gd")
const SimTypes := preload("res://sim/types.gd")


func test_every_sim_phase_maps_to_a_scene_key() -> void:
	for phase in SimTypes.PHASES:
		var key: String = PhaseRouter.scene_key({"phase": phase})
		t.is_true(key != "", phase + " maps to a scene key")
		t.is_true(PhaseRouter.scene_path(key).begins_with("res://scenes/phase_"), phase + " has a scene path")
	t.eq(PhaseRouter.scene_key({"phase": "encounter"}), "combat", "encounter renders as combat")
	t.eq(PhaseRouter.scene_key({"phase": "combat"}), "combat", "combat scene key")
	t.eq(PhaseRouter.scene_key({}), "", "missing phase returns empty")
	t.eq(PhaseRouter.scene_key({"phase": "bogus"}), "", "unknown phase empty")
	t.eq(PhaseRouter.scene_path("nope"), "", "unknown scene path empty")
	t.is_true(PhaseRouter.changed("post", "trail"), "changed detects transition")
	t.is_false(PhaseRouter.changed("post", "post"), "changed false for same phase")
```

- [ ] **Step 2: Run tests to verify failure, implement, rerun, commit**

Run filters (expect missing preloads). Implement `game.gd` and `phase_router.gd` per Interfaces. `Game.dispatch` must be robust to `cmd` being non-dict (`engine.dispatch` handles Variant and returns an ERROR event array); never index `cmd` before dispatch. The pre/post echo comparison reads `engine.s["config_echo"]` safely via `.get("config_echo", {})` (engine.s always has it after build; placeholder has it too).

Run: filters pass. Then:
```bash
git add godot/autoload/game.gd godot/presentation/phase_router.gd godot/tests/test_game_service.gd godot/tests/test_phase_router.gd
git commit -m "Plan 2 T5: Game autoload service and PhaseRouter"
```

---

### Task 6: Pacing, event queue, demo driver, CLI parsing

**Files:**
- Create: `godot/presentation/pacing.gd`, `godot/presentation/event_queue.gd`, `godot/presentation/demo_driver.gd`, `godot/presentation/cli_modes.gd`, `godot/tests/test_pacing.gd`, `godot/tests/test_event_queue.gd`, `godot/tests/test_demo_driver.gd`, `godot/tests/test_cli_modes.gd`
- Modify: none

**Interfaces:**
- Consumes: `Config` (`time_lag`), `Game`/`CradleEngine` (`dispatch`, `save_sink`, `read_sink`, `s`), `Errors.save` for demo read miss.
- Produces:
  - `Pacing` (`res://presentation/pacing.gd`): `static func delay_seconds(time_lag: int, n_msgs: int) -> float` = `float(time_lag) * 0.150 * float(n_msgs)`; `static func delay_ms(time_lag: int, n_msgs: int) -> int` = `int(round(delay_seconds(...) * 1000.0))`.
  - `EventQueue` (`res://presentation/event_queue.gd`): `_init(time_lag: int = 4)`; public `var time_lag: int`; `func set_time_lag(value: int) -> void` (clamps 0..9; affects subsequently pushed events); `func push(events: Array) -> void` (enqueue copies in order); `func advance(dt_ms: float) -> Array` (pop and return events whose scheduled time has arrived, preserving order); `func pending_count() -> int`; `func is_empty() -> bool`; `func clear() -> void`. Scheduling: every `MSG` event blocks `time_lag * 150` ms after it becomes ready; every `COMBAT` event blocks `time_lag * 75` ms; other events 0 ms. At `time_lag == 0` all events are ready on the first `advance(0.0)` in order. Cumulative schedule: `ready_at` starts at 0; each event is stamped `ready_at` before adding its own block duration to the running cursor (so the first MSG is ready immediately and the next event waits `time_lag*150`).
  - `DemoDriver` (`res://presentation/demo_driver.gd`): `_init(engine, regs: Dictionary)`; vars `demo: Array`, `demo_active: bool`, `demo_sinks: Variant`; `func start_demo() -> void` (calls `stop_demo()` first, then installs in-memory sinks built from `engine.data["demo_script"]` — the thawed rows, so `slot`/`amount` args are ints — and sets `demo[0].args.seed = int(regs["presentation/demo_script.json"]["seed"])`); `func stop_demo() -> void`; `func demo_next() -> Dictionary` (combat with no eligible unassigned living member falls back to `{"verb": "menu.return", "actor": null, "args": {}}` instead of crashing); `func step() -> Array` (dispatch `demo_next()` through `engine.dispatch`; if `demo_active` and `demo` empty and `engine.s["phase"] == "boot"` → `stop_demo()`; returns the dispatch result); `func is_active() -> bool`.
  - `CliModes` (`res://presentation/cli_modes.gd`): `static func parse_args(args: PackedStringArray) -> Dictionary` returning `{ok: bool, seed: int, smoke: bool, screenshot: String, error: String}` (defaults seed 7, smoke false, screenshot ""; supports `--seed N`, `--seed=N`, `--smoke`, `--screenshot PATH`, `--screenshot=PATH`; ignores unknown flags like `--headless`, `--path`, values; missing option value → `ok=false` with a non-empty error); `static func smoke_commands() -> Array` returning the exact 5 command dicts `[{verb:"session.new",actor:null,args:{}}, {verb:"chr.add",actor:null,args:{"member":1}}, {verb:"session.save",actor:null,args:{"slot":1}}, {verb:"session.quit_to_menu",actor:null,args:{}}, {verb:"session.continue",actor:null,args:{"slot":1}}]`.

**Verify:** run `--filter test_pacing`, `test_event_queue`, `test_demo_driver`, `test_cli_modes`.

- [ ] **Step 1: Write failing tests**

`test_pacing.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const Pacing := preload("res://presentation/pacing.gd")

func test_delay_endpoints_match_python() -> void:
	t.eq(Pacing.delay_seconds(0, 2), 0.0, "lag 0 no delay")
	t.eq(Pacing.delay_seconds(4, 2), 1.2, "lag 4 two messages")
	t.is_true(absf(Pacing.delay_seconds(9, 2) - 2.7) < 0.000001, "lag 9 two messages = 2.7")
	t.eq(Pacing.delay_seconds(4, 0), 0.0, "zero messages")
```

`test_event_queue.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const EventQueue := preload("res://presentation/event_queue.gd")

func _ev(kind: String, n: int) -> Dictionary:
	return {"kind": kind, "tick": n, "data": {}}

func test_order_and_pacing() -> void:
	var q = EventQueue.new(4)
	q.push([_ev("MSG", 1), _ev("COMBAT", 2), _ev("STATE", 3)])
	t.eq(q.pending_count(), 3, "queued")
	t.eq(q.advance(0.0).size(), 1, "first event ready at 0")
	t.eq(q.advance(599.0).size(), 0, "msg block is 600ms")
	t.eq(q.advance(1.0).size(), 1, "second ready at 600ms")
	t.eq(q.advance(299.0).size(), 0, "combat block is 300ms at lag 4")
	t.eq(q.advance(1.0).size(), 1, "third ready at 900ms")
	t.is_true(q.is_empty(), "drained")

func test_lag_zero_and_clear() -> void:
	var q = EventQueue.new(0)
	q.push([_ev("MSG", 1), _ev("COMBAT", 2), _ev("STATE", 3)])
	t.eq(q.advance(0.0).size(), 3, "all ready immediately at lag 0")
	q.push([_ev("MSG", 1)])
	q.clear()
	t.is_true(q.is_empty(), "clear empties queue")


func test_set_time_lag_changes_future_pacing() -> void:
	var q = EventQueue.new(4)
	q.set_time_lag(9)
	t.eq(q.time_lag, 9, "time lag updated")
	q.push([_ev("MSG", 1), _ev("STATE", 2)])
	t.eq(q.advance(0.0).size(), 1, "first ready")
	t.eq(q.advance(1349.0).size(), 0, "lag 9 msg block is 1350ms")
	t.eq(q.advance(1.0).size(), 1, "second ready after 1350ms")
	q.set_time_lag(99)
	t.eq(q.time_lag, 9, "clamped to 9")
```

`test_demo_driver.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const DemoDriver := preload("res://presentation/demo_driver.gd")
const CradleEngine := preload("res://sim/engine.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const Paths := preload("res://platform/paths.gd")

func _home(tag: String) -> String:
	var rel := "user://tmp-t6-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel

func _files_under(root: String) -> Dictionary:
	var out := {}
	_walk(root, "", out)
	return out


func _walk(root: String, rel: String, out: Dictionary) -> void:
	var path := root if rel == "" else root.path_join(rel)
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var e := dir.get_next()
	while e != "":
		if dir.current_is_dir():
			_walk(root, e if rel == "" else rel.path_join(e), out)
		else:
			var child := e if rel == "" else rel.path_join(e)
			out[child] = FileAccess.get_file_as_string(root.path_join(child))
		e = dir.get_next()
	dir.list_dir_end()

func test_unattended_demo_reaches_boot_without_touching_player_saves() -> void:
	var home := _home("demo")
	var regs := ContentLoad.load_all("res://content")
	var e = CradleEngine.build_engine(7, home)
	var driver = DemoDriver.new(e, regs)
	var r: Array = e.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.eq(r[r.size() - 1]["kind"], "MENU", "new session")
	e.dispatch({"verb": "session.save", "actor": null, "args": {"slot": 1}})
	var saved_before := _files_under(home)
	var original_sinks := [e.save_sink, e.read_sink]
	e.dispatch({"verb": "session.quit_to_menu", "actor": null, "args": {}})
	e.dispatch({"verb": "session.demo", "actor": null, "args": {}})
	driver.start_demo()
	var steps := 0
	while steps < 500:
		steps += 1
		var result: Array = driver.step()
		for ev in result:
			t.is_true(ev["kind"] != "ERROR", "demo emits no ERROR: " + str(ev))
		if not driver.is_active():
			break
	t.is_true(not driver.is_active(), "demo stopped by 500 steps")
	t.eq(e.s["phase"], "boot", "demo returns to boot")
	t.eq(e.save_sink, original_sinks[0], "save sink restored")
	t.eq(e.read_sink, original_sinks[1], "read sink restored")
	t.eq(_files_under(home), saved_before, "player saves unchanged")
	driver.start_demo()
	driver.step()
	driver.stop_demo()
	t.eq(e.save_sink, original_sinks[0], "interruption restores save sink")
	t.eq(_files_under(home), saved_before, "interruption leaves saves unchanged")
	Paths.remove_tree(home)
```

`_files_under` MUST walk `home` recursively (including `saves/` and `backups/`) so manual/autosave writes are detected: implement it with a recursive `DirAccess` walk collecting `relative_path -> file_text` for every file under `home`; the test asserts equality before/after demo and after interruption.

`test_cli_modes.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const CliModes := preload("res://presentation/cli_modes.gd")

func test_parse_defaults_and_flags() -> void:
	var d: Dictionary = CliModes.parse_args(PackedStringArray([]))
	t.eq(d["ok"], true, "empty ok")
	t.eq(d["seed"], 7, "default seed 7")
	t.eq(d["smoke"], false, "default smoke false")
	t.eq(d["screenshot"], "", "default screenshot empty")
	var a: Dictionary = CliModes.parse_args(PackedStringArray(["--headless", "--path", "godot", "--smoke", "--seed", "11", "--screenshot", "/tmp/x.png"]))
	t.eq(a["ok"], true, "engine flags ignored")
	t.eq(a["smoke"], true, "smoke parsed")
	t.eq(a["seed"], 11, "seed parsed")
	t.eq(a["screenshot"], "/tmp/x.png", "screenshot parsed")
	t.eq(CliModes.parse_args(PackedStringArray(["--seed=3"]))["seed"], 3, "equals form")
	var bad: Dictionary = CliModes.parse_args(PackedStringArray(["--seed"]))
	t.eq(bad["ok"], false, "missing seed value rejected")
	t.is_true(bad["error"] != "", "missing value error text")

func test_smoke_commands_exact_sequence() -> void:
	var cmds: Array = CliModes.smoke_commands()
	t.eq(cmds.size(), 5, "five smoke commands")
	t.eq(cmds[0], {"verb": "session.new", "actor": null, "args": {}}, "1 new")
	t.eq(cmds[1], {"verb": "chr.add", "actor": null, "args": {"member": 1}}, "2 add")
	t.eq(cmds[2], {"verb": "session.save", "actor": null, "args": {"slot": 1}}, "3 save")
	t.eq(cmds[3], {"verb": "session.quit_to_menu", "actor": null, "args": {}}, "4 quit")
	t.eq(cmds[4], {"verb": "session.continue", "actor": null, "args": {"slot": 1}}, "5 continue")
```

- [ ] **Step 2: Run tests to verify failure, implement all four files, rerun and commit**

Implement exact ports:
- `Pacing` from `src/cradle/platform/clock.py`.
- `EventQueue` as specified.
- `DemoDriver` port of `GameApp` demo methods: `start_demo` calls `stop_demo()` first, then saves `(engine.save_sink, engine.read_sink)`; installs in-memory slot lambdas; builds `demo` rows from the thawed `engine.data["demo_script"]` (NOT raw `regs` JSON floats) as `{"verb": row["verb"], "actor": null, "args": row["args"].duplicate(true)}`; sets `demo[0]["args"]["seed"] = int(regs["presentation/demo_script.json"]["seed"])`; `demo_active = true`. `demo_next()` exact Python order: encounter → `enc.fight`; combat → `redo_open` ? `menu.return` : first living expedition member not in `combat.assign` → `cmb.thrust` with `actor = members.find(mid) + 1` (find member in `engine.s["roster"]` by id to check `vital != "dead"`); `script_ctx != null` → clear `demo` and return `session.quit_to_menu`; else pop front if any else `session.quit_to_menu`. `stop_demo()` restores sinks if `demo_sinks != null`, resets `demo_sinks = null`, `demo_active = false`, `demo = []`. `step()` dispatch and stop when finished as specified.
- `CliModes` as specified; `smoke_commands()` exact array with `actor: null` and fresh `args` dictionaries each call.

Run: filters pass. Commit:
```bash
git add godot/presentation/pacing.gd godot/presentation/event_queue.gd godot/presentation/demo_driver.gd godot/presentation/cli_modes.gd godot/tests/test_pacing.gd godot/tests/test_event_queue.gd godot/tests/test_demo_driver.gd godot/tests/test_cli_modes.gd
git commit -m "Plan 2 T6: pacing, event queue, demo driver, CLI parsing"
```

---

### Task 7: WorldModel and TileAtlas

**Files:**
- Create: `godot/presentation/world_model.gd`, `godot/presentation/tile_atlas.gd`, `godot/tests/test_world_model.gd`, `godot/tests/test_tile_atlas.gd`
- Modify: none

**Interfaces:**
- Consumes: `regs` (`world/*.json`, `world/sites/siteNN.json`, `world/scripts/siteNN.json`, `registries/menaces.json`, `presentation/symbols.json`, `text/color_tokens.json`), `Palette` (Task 1), `Errors.content`.
- Produces:
  - `WorldModel` (`res://presentation/world_model.gd`): `_init(regs: Dictionary)`; `func model(projection: Dictionary) -> Dictionary`:
    `{map_id:String, map_kind:"world"|"site", width:int, height:int, tiles:Array (height rows of width tile-key Strings), visible:Array (height rows of bools), features:Array[Dictionary], entities:Array[Dictionary], camera:Vector2i, sector_label:String}`; unknown map returns `Errors.content("world", map_id, "unknown map")`. Raw regs numbers are JSON floats: cast `width`/`height`, feature ids, positions and `glyph_symbol_id` with `int(...)` so returned `width`, `pos`, `symbol_id`, `member_id`, `menace_id`, `rank` are `int`s (strict `t.eq` checks `typeof`).
    - Terrain tile keys: raw grid tokens passed through (`trail,badlands,swamp,escarpment,river,water,lava,floor,wall,door,panel`).
    - World maps: loaded from `regs["world/<id>.json"]["rows"][0]`; all cells `visible = true`; `features` from map `features` rows mapped `{kind:"feature", feature_kind:kind, id:int, name, pos: Vector2i(int(x), int(y)), symbol_id}` with symbol ids `post→321`, `resthouse→322`, `site→323`, `return→311`; `entities` include one party entity per expedition member `{kind:"member", member_id:int, profession, symbol_id (256-261 map by profession), pos: Vector2i(world.pos), index:i, vital}` plus (during encounter/combat) foe entities `{kind:"menace", foe_id:int, menace_id:int, symbol_id:int(menace.glyph_symbol_id), pos: Vector2i(world.pos), rank:int, vital}`.
    - Site maps (`world.map_id` starts with `"site"`): loaded from `regs["world/sites/<id>.json"]["rows"][0]`; fog: `visible[y][x] = true` only when `[x, y]` is in `world.sites[map_id]["explored"]` pairs (missing site state = all false); site features parse the mixed content shapes: `doors` and `traps` are arrays of objects with `"at": [x, y]` (`feature_kind:"door"`/`"trap"`, symbols 309/318), `panels` is an array of `[x, y]` pairs (`feature_kind:"panel"`, symbol 310); positions are `Vector2i(int(x), int(y))`; site entities party members at `world.pos` + encounter/combat foes as above.
    - `camera = Vector2i(int(world.pos[0]), int(world.pos[1]))`; `sector_label`: world map → `static func sector_label(pos: Vector2i) -> String` (columns A–E = 15 cols each `pos.x/15`, rows I–V = 10 rows each `pos.y/10`, concatenated e.g. `(37,24) -> "CIII"`); site → `""`.
    - `static func profession_symbol_id(profession: String) -> int`: exact map `white_hunter:256, pugilist:257, expedition_doctor:258, scout:259, cat_burglar:260, antiquarian_mesmerist:261`; unknown → `-1` (views fall back to a tinted placeholder).
  - `TileAtlas` (`res://presentation/tile_atlas.gd`): `const TILE_SIZE := Vector2i(132, 66)`; `const TILE_SOURCES := { "trail": "res://assets/kenney/isometriclandscape/landscapeTiles_014.png", "badlands": "res://assets/kenney/isometriclandscape/landscapeTiles_081.png", "swamp": "res://assets/kenney/isometriclandscape/landscapeTiles_013.png", "escarpment": "res://assets/kenney/isometriclandscape/landscapeTiles_041.png", "river": "res://assets/kenney/isometriclandscape/landscapeTiles_044.png", "water": "res://assets/kenney/isometriclandscape/landscapeTiles_066.png", "lava": "res://assets/kenney/isometriclandscape/landscapeTiles_020.png", "floor": "res://assets/kenney/isometriclandscape/landscapeTiles_027.png", "wall": "res://assets/kenney/isometriclandscape/landscapeTiles_003.png", "door": "res://assets/kenney/isometric_buildings/buildingTiles_005.png", "panel": "res://assets/kenney/isometric_buildings/buildingTiles_007.png", "trap": "res://assets/kenney/isometric_buildings/buildingTiles_019.png" }`; `func _init(palette) -> void` loads each texture with `load(path)` (requires the asset import step; assert non-null with `push_error`) and builds a `TileSet` (`tile_shape = TileSet.TILE_SHAPE_ISOMETRIC`, `tile_size = TILE_SIZE`) with one `TileSetAtlasSource` per key: `src.texture = tex`, **`src.texture_region_size = tex.get_size()`** (Kenney terrain tiles range from 132×83 to 133×131, so a fixed 132×99 region would fail on shorter textures), `src.create_tile(Vector2i.ZERO)`, source ids `0..N-1` in `TILE_SOURCES` key order; `func tileset() -> TileSet`; `func source_id(key: String) -> int` (`-1` unknown); `func tint(key: String) -> Color` (palette token per key matching symbols.json tint mapping: trail→trail, badlands→badlands, swamp→fen, escarpment→stone, river/water→water, lava→lava, floor→stone, wall→stone_dark, door→trail, panel→brass, trap→warn); `func terrain_keys() -> Array`.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), then `--filter test_world_model` and `--filter test_tile_atlas`.

- [ ] **Step 1: Write failing tests**

`test_world_model.gd` (key assertions):

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const ContentLoad := preload("res://platform/contentload.gd")
const WorldModel := preload("res://presentation/world_model.gd")

func _regs() -> Dictionary:
	return ContentLoad.load_all("res://content")

func test_province_model_dimensions_features_and_sector() -> void:
	var model = WorldModel.new(_regs())
	var proj := {"phase": "trail", "world": {"map_id": "province", "pos": [37, 24], "sites": {}},
		"expedition": {"members": [1, 2]}, "roster": [{"id": 1, "profession": "white_hunter", "vital": "okay"}, {"id": 2, "profession": "scout", "vital": "okay"}],
		"combat": null}
	var m: Dictionary = model.model(proj)
	t.eq(m["map_kind"], "world", "world map kind")
	t.eq(m["width"], 75, "province width")
	t.eq(m["height"], 50, "province height")
	t.eq(m["tiles"].size(), 50, "tile rows")
	t.eq(m["tiles"][0].size(), 75, "tile cols")
	t.eq(m["visible"][0][0], true, "province pre-surveyed")
	t.eq(m["camera"], Vector2i(37, 24), "camera at party")
	t.eq(m["sector_label"], "CIII", "sector label")
	t.is_true(m["features"].size() == 30, "province features")
	var post := m["features"].filter(func(f): return f["feature_kind"] == "post")[0]
	t.eq(post["symbol_id"], 321, "post symbol")
	t.is_true(m["entities"].any(func(e): return e["kind"] == "member" and e["member_id"] == 1 and e["symbol_id"] == 256), "member entity symbol")
	t.eq(WorldModel.profession_symbol_id("antiquarian_mesmerist"), 261, "profession symbol map")
	t.eq(WorldModel.profession_symbol_id("bogus"), -1, "unknown profession returns -1")
	t.eq(typeof(m["width"]), TYPE_INT, "width is int")

func test_site_fog_hides_unexplored_cells_and_overlays_features() -> void:
	var model = WorldModel.new(_regs())
	var proj := {"phase": "site", "world": {"map_id": "site01", "pos": [15, 22],
		"sites": {"site01": {"explored": [[15, 22], [14, 22]]}}},
		"expedition": {"members": []}, "roster": [], "combat": null}
	var m: Dictionary = model.model(proj)
	t.eq(m["map_kind"], "site", "site kind")
	t.eq(m["width"], 30, "site width")
	t.eq(m["height"], 24, "site height")
	t.eq(m["visible"][22][15], true, "explored entry visible")
	t.eq(m["visible"][22][14], true, "explored neighbor visible")
	t.eq(m["visible"][0][0], false, "unexplored hidden")
	t.eq(m["sector_label"], "", "sites have no sector label")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "door"), "door features (object 'at' shape)")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "panel"), "panel features ([x,y] pair shape)")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "trap"), "trap features (object 'at' shape)")
	t.eq(typeof(m["features"][0]["pos"]), TYPE_VECTOR2I, "feature pos Vector2i")

func test_unknown_map_returns_content_error_and_combat_foes_become_entities() -> void:
	var model = WorldModel.new(_regs())
	var bad: Dictionary = model.model({"phase": "trail", "world": {"map_id": "bogus"}})
	t.eq(bad["__err__"], "ContentError", "unknown map error kind")
	t.eq(bad["why"], "unknown map", "unknown map why")
	var proj := {"phase": "combat", "world": {"map_id": "province", "pos": [10, 10], "sites": {}},
		"expedition": {"members": [1]}, "roster": [{"id": 1, "profession": "scout", "vital": "okay"}],
		"combat": {"foes": [{"id": 1, "menace_id": 1, "rank": 1, "vital": "okay"}]}}
	var m: Dictionary = model.model(proj)
	var foe: Array = m["entities"].filter(func(e): return e["kind"] == "menace")
	t.eq(foe.size(), 1, "foe entity present")
	t.eq(foe[0]["symbol_id"], 325, "menace glyph symbol id")
```

Include deeps 30×15, ziggurat 18×9, and all 11 sites model-dimension loops.

`test_tile_atlas.gd` (key assertions):

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const ContentLoad := preload("res://platform/contentload.gd")
const Palette := preload("res://presentation/palette.gd")
const TileAtlas := preload("res://presentation/tile_atlas.gd")
const WorldModel := preload("res://presentation/world_model.gd")

func test_sources_exist_and_grid_tokens_are_all_mapped() -> void:
	var regs := ContentLoad.load_all("res://content")
	var atlas = TileAtlas.new(Palette.new(regs))
	for key in atlas.terrain_keys():
		t.is_true(FileAccess.file_exists(str(TileAtlas.TILE_SOURCES[key])), "asset exists for " + key)
		t.is_true(atlas.source_id(key) >= 0, "source id for " + key)
		var ts: TileSet = atlas.tileset()
		t.is_true(ts.tile_shape == TileSet.TILE_SHAPE_ISOMETRIC, "isometric tile shape")
		t.eq(ts.tile_size, TileAtlas.TILE_SIZE, "tile size")
		t.is_true(atlas.tint(key) is Color, "tint color for " + key)
		var tex: Texture2D = load(str(TileAtlas.TILE_SOURCES[key]))
		t.is_true(tex != null, "texture imported: " + key)
	# every grid token across shipped maps/sites is mapped
	var model = WorldModel.new(regs)
	for map_id in ["province", "deeps", "ziggurat_sun", "ziggurat_drowned"]:
		var m: Dictionary = model.model({"phase": "trail", "world": {"map_id": map_id, "pos": [0, 0], "sites": {}}, "expedition": {"members": []}, "roster": [], "combat": null})
		for row in m["tiles"]:
			for cell in row:
				t.is_true(atlas.source_id(str(cell)) >= 0, map_id + " token " + str(cell))
	for doc_path in regs:
		if not str(doc_path).begins_with("world/sites/"):
			continue
		var row: Dictionary = regs[doc_path]["rows"][0]
		for grid_row in row["grid"]:
			for cell in grid_row:
				t.is_true(atlas.source_id(str(cell)) >= 0, "site token " + str(cell))

func test_tilemap_layer_accepts_atlas_cells() -> void:
	var regs := ContentLoad.load_all("res://content")
	var atlas = TileAtlas.new(Palette.new(regs))
	var layer := TileMapLayer.new()
	layer.tile_set = atlas.tileset()
	layer.set_cell(Vector2i(2, 3), atlas.source_id("trail"), Vector2i.ZERO)
	t.eq(layer.get_cell_source_id(Vector2i(2, 3)), atlas.source_id("trail"), "cell source set")
	layer.free()
```

- [ ] **Step 2: Run tests to verify failure, implement, rerun, commit**

Run filters, implement `world_model.gd` / `tile_atlas.gd` per Interfaces, rerun. Commit:
```bash
git add godot/presentation/world_model.gd godot/presentation/tile_atlas.gd godot/tests/test_world_model.gd godot/tests/test_tile_atlas.gd
git commit -m "Plan 2 T7: WorldModel and TileAtlas"
```

---

### Task 8: Core UI panels — member cards, field notes, figures, menu panel

**Files:**
- Create: `godot/ui/ui_style.gd`, `godot/ui/member_card.gd`, `godot/ui/member_card.tscn`, `godot/ui/field_notes.gd`, `godot/ui/field_notes.tscn`, `godot/ui/figures_panel.gd`, `godot/ui/figures_panel.tscn`, `godot/ui/menu_panel.gd`, `godot/ui/menu_panel.tscn`, `godot/tests/test_ui_core_panels.gd`
- Modify: none

**Interfaces:**
- Consumes: `Palette` (Task 1), `MenuController` + `InputTokens` (Task 4), `Journey`/`State` in tests, `ContentLoad`.
- Produces:
  - `UiStyle` (`res://ui/ui_style.gd`): `static func build_theme(palette) -> Theme` (default font `res://assets/kenney/fonts/Kenney Future.ttf` if loadable, fallback default; colors from palette tokens: `parchment` font, `ink` panel bg, `ui_frame` borders; `Button`/`PanelContainer`/`Label` styleboxes via `StyleBoxFlat`; `focus` border uses `sun_gold`); `static func apply(root: Control, palette) -> void` sets `theme = build_theme(palette)`.
  - `MemberCard` (`res://ui/member_card.gd` + `.tscn`, root `PanelContainer`): `func bind(member: Dictionary, palette) -> void`; builds/updates labels: `name_label`, `prof_label`, `hp_label` text `"HP %d/%d"`, `mp_label` `"MP %d/%d"`, `level_label` (contains level, vital, XP, credit), and six body-area controls named `body_head`, `body_torso`, `body_arm_l`, `body_arm_r`, `body_leg_l`, `body_leg_r` each storing `area_state` metadata (`severity` string) and tint color token by severity: ok→`ok`, injured→`warn`, broken→`bad`, gone→`gore`; `func body_states() -> Dictionary` returns area→severity; `func _ensure_built()`.
  - `FieldNotes` (`res://ui/field_notes.gd` + `.tscn`, root `PanelContainer`): `func append_events(events: Array, text_lookup: Callable) -> void` and `func lines() -> Array`, `func clear() -> void`; handles `_ensure_built()` scroll container (`ScrollContainer` + `VBoxContainer` `log_lines`). Rendering rules (Python composer §6.2 parity, information-complete): `MSG` → template = `text_lookup.call(txt_id)`, append `"  " + ", ".join(fmt entries "k: v")` when `fmt` non-empty; `ERROR` → append `str(event["data"].get("reason", "error"))` (rejected commands must be visible); `COMBAT` with `outcome` → `str(outcome).capitalize()`; `STATE` inspect/summary: when data has `"member"` (dict) append member summary lines (name, profession, `"HP %d/%d MP %d/%d"`, level/vital/XP/credit, attrs joined `k:v`, skills joined, kit item ids with `_`→space, feats joined); when data has `"roster"` append `"Roster: %d members"`; `"stock"` → `"Stock: %d items"`; `"pool"` → `"Found items: %d"`; `"candidate"`/`"assessment"` → compact line with member name if present. Keeps last 12 lines.
  - `FiguresPanel` (`res://ui/figures_panel.gd` + `.tscn`, root `PanelContainer`): `func bind(projection: Dictionary) -> void`: shows treasury `"$%d"`, `"Score %d/100"`, `"Day %d"`, position `"x,y"`, party member names and their in-use kit summary (item ids humanized with `_`→space), like Python composer figures region; `func texts() -> Array` (all visible strings) for tests; `_ensure_built()`.
  - `MenuPanel` (`res://ui/menu_panel.gd` + `.tscn`, root `PanelContainer`): `func bind(menu_controller, palette) -> void` renders title label + option buttons from `menu_controller.render_rows()`/`visible_options()`, digit/accelerator keys; each Button has `focus_mode = Control.FOCUS_ALL` and `focus_neighbor_top/bottom/left/right` wired to adjacent visible buttons (and wrap/self for single option). Pressing a button calls `menu_controller._command(option)` (same path as the accelerator key): if it returns a command dict, emit `command_emitted(cmd)`; if it returns null (a form opened, e.g. name entry) call `refresh()` immediately so the form prompt/error from `menu_controller.render_rows()` is visible (the same applies to typed keystrokes via HUD refresh). Expose `func option_buttons() -> Array`, `func title_text() -> String`, `func row_texts() -> Array`, `func refresh() -> void`, `_ensure_built()`.
  - Test `test_ui_core_panels.gd`: use Journey to obtain projection member/state; instantiate scenes via `load("res://ui/member_card.tscn").instantiate()`, call bind, assert labels/body states; free node. MenuPanel: controller open boot; bind; assert 4 buttons, title "The Cradle Plateau"; press option button for "Start at Terminus" → `command_emitted` emits `{"verb":"session.new","actor":null,"args":{}}`; assert focus neighbors set; pressing digit key path via controller gives identical dict; open "credit" (form verb W) and press button → no command emitted, panel `row_texts()` shows the form prompt/`>` buffer row; free nodes. FieldNotes: feed `Events.msg("bad_args")` + fmt `{"member": 2}`, `Events.error(Errors.domain("site.look", "Invalid command arguments."))`, `Events.combat({"outcome": "victory"})`, `Events.state({"member": member})`; assert lines contain resolved MSG with `"  member: 2"`, the ERROR reason, `"Victory"`, and inspect summary (member name, HP/MP, attrs); cap at 12 lines; free node. FiguresPanel: bind projection after `session.new`+withdraw; assert `$` treasury, score, day, coords present; free node.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), then `--filter test_ui_core_panels`.

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_ui_core_panels.gd` with the assertions above; run the filter and confirm failure (missing scenes/scripts).

- [ ] **Step 2: Implement `ui_style.gd` and the four panels** — lazy `_ensure_built()` construction, `.tscn` files of the form below (one per scene with its script path; `field_notes.tscn` root `FieldNotes`, `figures_panel.tscn` root `FiguresPanel`, `menu_panel.tscn` root `MenuPanel`):

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://ui/member_card.gd" id="1"]

[node name="MemberCard" type="PanelContainer"]
script = ExtResource("1")
```

- [ ] **Step 3: Run the filter to green** — expected zero failures and zero leaked-instance warnings (free every scene instance and any service `Node` in each test).

- [ ] **Step 4: Commit**

```bash
git add godot/ui/ui_style.gd godot/ui/member_card.gd godot/ui/member_card.tscn godot/ui/field_notes.gd godot/ui/field_notes.tscn godot/ui/figures_panel.gd godot/ui/figures_panel.tscn godot/ui/menu_panel.gd godot/ui/menu_panel.tscn godot/tests/test_ui_core_panels.gd
git commit -m "Plan 2 T8: member card, field notes, figures, menu panel"
```

---

### Task 9: Phase panels — outfitter, debrief, combat view

**Files:**
- Create: `godot/ui/outfitter_panel.gd`, `godot/ui/outfitter_panel.tscn`, `godot/ui/debrief_view.gd`, `godot/ui/debrief_view.tscn`, `godot/ui/combat_view.gd`, `godot/ui/combat_view.tscn`, `godot/tests/test_ui_phase_panels.gd`
- Modify: none

**Interfaces:**
- Consumes: `Palette` (T1), `MenuController` (T4), `Journey`/`State` for tests, `ContentLoad`. Panels are plain `PanelContainer` scenes that inherit the theme HUD applies at its root — they do not preload `ui_style.gd` (T8 runs in parallel in its own worktree).
- Produces:
  - `OutfitterPanel` (`res://ui/outfitter_panel.gd` + `.tscn`, root `PanelContainer`): `func configure(regs: Dictionary) -> void` (stores an item-id→name map from `_regs` items/tonics/folio/valuables); `func bind(projection: Dictionary, stock_rows: Dictionary, page: int = 0) -> void`: lists 12 stock rows per page from `projection["stock"]` (item ids) with item names from `configure` (fallback id) and `stock_rows` metadata when present; labels `"[%d] %s"`; page label `"Page %d/%d"`; paging preserves 12-at-a-time behaviour (slice `page*12 .. page*12+12`); `func rows() -> Array`; `func page_info() -> Dictionary` `{page, pages, total}` where `total = projection["stock"].size()`; `_ensure_built()`.
  - `DebriefView` (`res://ui/debrief_view.gd` + `.tscn`, root `PanelContainer`): `func bind(projection: Dictionary) -> void`: shows quest score, milestone, infamy, per-member XP/level summary; `func show_ending(kind: String)` stores the ending; `func texts() -> Array`; displays `"Score %d/100"`, milestone, infamy, ending title (`capitalize()`) when set, per-member `"<name> L<level> XP <xp>"`; `_ensure_built()`.
  - `CombatView` (`res://ui/combat_view.gd` + `.tscn`, root `PanelContainer`): `static func status_marker(vital: String) -> String` (exact Python map: dead→`"K"`, sleeping→`"S"`, unconscious→`"U"`, down→`"D"`, anything else→`""`); `func bind(projection: Dictionary) -> void`: three rank columns `front`/`middle`/`back` from rules ranks (`projection["expedition"]["ranks"]`, default rank when a member has no entry = `"middle"` matching Python composer/combat/roster); lists party members by rank with tactic labels from `projection["combat"]["assign"]` when assigned; lists foes from `projection["combat"]["foes"]` as `"<rank>: <name> <status> HP <hp_cur>"`; `func rank_columns() -> Dictionary` `{front: Array, middle: Array, back: Array}`; `func foe_texts() -> Array`; `func apply_combat_events(events: Array) -> void` appends `COMBAT` outcomes (capitalized) for display; `_ensure_built()`.
  - Test `test_ui_phase_panels.gd`: Outfitter — `j.muster()`, `j.do("credit.withdraw", {"member": 1, "amount": 100})`, `j.do("shop.list", {"member": 1})`, project; configure regs; bind page 0; assert `rows().size() == 12`, `page_info()["total"] == (projection["stock"] as Array).size()`, page 1 rows match the next slice; free node. Debrief — bind projection after `session.new`; `show_ending("good")`; assert texts contain `"Score "`/`"/100"` and `"Good"` and member summary line; free node. Combat — build a real encounter via documented director contract: `j.do("session.new")`, `j.do("chr.add", {"member": 1})`..6 (use `j.muster()`), then `var events = j.e.call_director("encounters", "begin_set", {"foes": [1, 1]})` (sets phase encounter), `j.do("enc.fight")` → phase combat; `State.project(j.e.s)`; bind; assert `rank_columns()` has keys front/middle/back, a member appears in the `"middle"` column when `projection["expedition"]["ranks"]` is empty, and `foe_texts()` contains `"1: marsh scuttler  HP 6"` (exact spacing per format); assert `CombatView.status_marker` for all four literals + `"okay"→""`; free node.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_ui_phase_panels`.

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_ui_phase_panels.gd` with the assertions above; run the filter and confirm failure (missing scenes/scripts).

- [ ] **Step 2: Implement the three panels** — lazy `_ensure_built()` construction, minimal `.tscn` roots (`OutfitterPanel`, `DebriefView`, `CombatView`) with scripts attached, no `ui_style.gd` preload.

- [ ] **Step 3: Run the filter to green** — zero failures, zero leaked-instance warnings (free scenes/services).

- [ ] **Step 4: Commit**

```bash
git add godot/ui/outfitter_panel.gd godot/ui/outfitter_panel.tscn godot/ui/debrief_view.gd godot/ui/debrief_view.tscn godot/ui/combat_view.gd godot/ui/combat_view.tscn godot/tests/test_ui_phase_panels.gd
git commit -m "Plan 2 T9: outfitter, debrief, combat panels"
```

---

### Task 10: Platform screens — save slots, utilities, config

**Files:**
- Create: `godot/ui/save_slots_panel.gd`, `godot/ui/save_slots_panel.tscn`, `godot/ui/utilities_panel.gd`, `godot/ui/utilities_panel.tscn`, `godot/ui/config_panel.gd`, `godot/ui/config_panel.tscn`, `godot/tests/test_ui_platform_screens.gd`
- Modify: none

**Interfaces:**
- Consumes: `Palette` (T1), `MenuController` (T4), `Saves`/`Config` autoload scripts (T3, preloaded and injected in tests), `ContentLoad`; panels inherit the theme HUD applies at its root (no `ui_style.gd` preload — T8 runs in parallel).
- Produces:
  - `SaveSlotsPanel` (`res://ui/save_slots_panel.gd` + `.tscn`, root `PanelContainer`): signal `command_emitted(cmd: Dictionary)`; `func bind(summaries: Array, menu_controller) -> void`: renders 5 slots (`Autosave`, `Slot 1..4`) with label, exists/valid status, post/members/days metadata and buttons; slot option buttons emit command via `menu_controller._command(option)` (options from the `save_slots` descriptor: keys 0..4 `menu.choose` with int `slot`); `func slot_rows() -> Array`; `func label_texts() -> Array`; `_ensure_built()`.
  - `UtilitiesPanel` (`res://ui/utilities_panel.gd` + `.tscn`, root `PanelContainer`): signal `command_emitted(cmd: Dictionary)`; `func bind(menu_controller) -> void`; renders utilities menu options; erase flow requires explicit confirmation (`erase_confirm` descriptor: Y emits `util.new_game_erase {confirm:true}`, N returns boot); backup/restore forms are handled by `menu_controller` forms; exposes `func option_texts() -> Array`; `_ensure_built()`.
  - `ConfigPanel` (`res://ui/config_panel.gd` + `.tscn`, root `PanelContainer`): signals `command_emitted(cmd: Dictionary)`, `window_scale_changed(scale: int)`; `func bind(config_service, menu_controller) -> void`: displays `time_lag`, `sound` (`on`/`off`), `window_scale` (`1`–`3`), `debug` (`true`/`false`); menu option buttons render the `config` descriptor options (`time_lag`, `sound`, `Leave`) and emit identical command dicts; plus a `window_scale_button` that cycles the scale `1→2→3→1` via `config_service.set_window_scale(next)` and emits `window_scale_changed(scale)`; `func texts() -> Array`; `_ensure_built()`. Must not mutate engine state directly; time_lag/sound changes go through the `menu.choose configure` command dispatch.
  - Test `test_ui_platform_screens.gd`: temp home + regs via `ContentLoad.load_all("res://content")`; create `Saves` and `Config` services via preload `.new()` and `.setup(regs, home)` / `.setup(home)`; write slot 1 by building an engine with the same home (`CradleEngine.build_engine(7, home)`), `session.new`, `session.save {"slot": 1}` (engine sinks write under the same home; Saves reads the same files); then `summaries = saves.slot_summaries()`, `menu = MenuController.new(regs)`; `menu.open("save_slots")`; instantiate `save_slots_panel.tscn`, `bind(summaries, menu)`; assert 5 rows, slot 1 row has `exists`/`valid` true and post/members/days; press slot 1 button → `command_emitted` fires `{"verb": "menu.choose", "actor": null, "args": {"slot": 1}}` with `typeof(slot) == TYPE_INT`; free. Utilities: `menu.open("utilities")`; bind; assert 4 option texts; `menu.open("erase_confirm")`; bind; press Yes button → `{"verb": "util.new_game_erase", "actor": null, "args": {"confirm": true}}`; press No button → `{"verb": "menu.choose", "actor": null, "args": {"menu_id": "boot"}}`; assert utilities panel itself never emits `util.new_game_erase` without the confirm descriptor; free. Config: `menu.open("config")`; bind(config, menu); assert texts contain lag/sound/window_scale/debug values; press the time_lag option button → emitted cmd `{"verb": "menu.choose", "actor": null, "args": {"configure": "time_lag"}}`; press `window_scale_button` → `config.window_scale == 2` and `window_scale_changed` emitted 2; a fresh `Config.new().setup(home)` reads 2 (persisted); free both panels/services.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_ui_platform_screens`.

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_ui_platform_screens.gd` with the assertions above; run filter (expect missing scenes/scripts failure).

- [ ] **Step 2: Implement the three screens** — lazy `_ensure_built()` construction, minimal `.tscn` roots (`SaveSlotsPanel`, `UtilitiesPanel`, `ConfigPanel`), no `ui_style.gd` preload.

- [ ] **Step 3: Run filter to green** — zero failures and zero leaked-instance warnings (free services and scenes).

- [ ] **Step 4: Commit**

```bash
git add godot/ui/save_slots_panel.gd godot/ui/save_slots_panel.tscn godot/ui/utilities_panel.gd godot/ui/utilities_panel.tscn godot/ui/config_panel.gd godot/ui/config_panel.tscn godot/tests/test_ui_platform_screens.gd
git commit -m "Plan 2 T10: save slots, utilities, config screens"
```

---

### Task 11: Entity views, EntityFactory, IsometricWorld scene

**Files:**
- Create: `godot/world/entity_factory.gd`, `godot/world/entity_factory.tscn`, `godot/world/member_view.gd`, `godot/world/member_view.tscn`, `godot/world/menace_view.gd`, `godot/world/menace_view.tscn`, `godot/world/automaton_view.gd`, `godot/world/automaton_view.tscn`, `godot/world/isometric_world.gd`, `godot/world/isometric_world.tscn`, `godot/tests/test_world_scene.gd`
- Modify: none

**Interfaces:**
- Consumes: `SpriteRegistry` + `Palette` (T1), `WorldModel` + `TileAtlas` (T7), `ContentLoad`/`Journey` in tests.
- Produces:
  - `MemberView` (`res://world/member_view.gd` + `.tscn`, root `Node2D`): `func bind(entity: Dictionary, registry, palette) -> void`: sets `symbol_id` (unknown `profession_symbol_id` `-1` falls back to placeholder), `sprite` texture loaded with `load(sprite_path)` from `registry.resolve(symbol_id, states)` with `tint` modulate color (palette), state list derived from entity `vital`/`status`; when `texture_loaded` is false or the resolve result is an error/placeholder draws a tinted `Polygon2D`/`ColorRect` placeholder shape; exposes `func visual() -> Dictionary` `{sprite:String, tint:String, glyph, placeholder:bool, texture_loaded:bool, modulate:Color}`; `func set_rank(rank: String)` adds a rank badge label; `_ensure_built()`.
  - `MenaceView` (`res://world/menace_view.gd` + `.tscn`, root `Node2D`): same `bind(entity, registry, palette)` resolving `entity["symbol_id"]` with states from `vital` (`dead`/`sleeping`/`hollowed`/`mummified` flags) and status; `visual()`; `_ensure_built()`.
  - `AutomatonView` (`res://world/automaton_view.gd` + `.tscn`, root `Node2D`): `bind(symbol_id, states, registry, palette)`, `visual()`; `_ensure_built()`.
  - `EntityFactory` (`res://world/entity_factory.gd` + `.tscn`, root `Node2D`): exported/product scenes as constants `const MEMBER_SCENE := preload("res://world/member_view.tscn")` etc.; signal `created(view: Node2D)`; `func set_container(target: Node)`; `func spawn(entity: Dictionary, registry, palette) -> Node2D`: picks `member`/`menace`/`automaton` based on `entity["kind"]`, instantiates product scene, binds, sets `y_sort_enabled` on container, adds child, emits `created`, returns view; `func clear() -> void`; `func spawn_all(entities: Array, registry, palette) -> Array`.
  - `IsometricWorld` (`res://world/isometric_world.gd` + `.tscn`, root `Node2D`): builds `TileMapLayer` child named `Ground` (tile_set from `TileAtlas`), `Node2D` child named `Entities` with `y_sort_enabled = true` and `EntityFactory` child, `Camera2D` child named `Camera`, `Label` child named `SectorLabel`; `func apply(model: Dictionary, registry, palette) -> void` (synchronous, no tree needed): if model has `__err__` return; clears `Ground` and sets cells for visible cells only via `set_cell(Vector2i(x, y), atlas.source_id(tile_key), Vector2i.ZERO)` (hidden cells stay empty; terrain tile sources render with their own art — no per-cell modulate is required, tests assert source ids/counts); sets entities via factory (`clear` then `spawn_all`), sets `Camera.position = ground.map_to_local(model.camera)`, sets `SectorLabel.text = model.sector_label`; `func cell_count() -> int`; `func entity_count() -> int`; `func ground() -> TileMapLayer`; `func camera_position() -> Vector2`; `func sector_text() -> String`; `_ensure_built()` (builds children once; `apply` calls `_ensure_built`); no autoload access.
  - Test `test_world_scene.gd`: use `ContentLoad.load_all`, `Palette`, `SpriteRegistry`, `WorldModel`, `TileAtlas`, `Journey`. Build game state only with production commands: `var j = Journey.new(home, 7); j.muster(); j.do("post.leave")` (phase trail, province map); `var projection = State.project(j.e.s)`; `var model = WorldModel.new(regs).model(projection)`; instantiate `isometric_world.tscn`; `apply(model, registry, palette)`; assert `ground()` cell count equals `75*50` (province fully visible), `entity_count() == 6`, `sector_text() == model["sector_label"]`, `camera_position() == ground().map_to_local(model["camera"])`; free. Fog: feed a presentation model dict directly to a second `IsometricWorld` (presentation input, not game state): `{"map_kind":"site","width":3,"height":2,"tiles":[["wall","floor","door"],["panel","trap","floor"]],"visible":[[true,true,false],[true,false,false]],"features":[],"entities":[],"camera":Vector2i(1,0),"sector_label":""}`; apply a palette/registry/atlas pair; assert cell count `3` (only visible cells) and a hidden cell has `get_cell_source_id == -1`; free. EntityFactory/views: spawn a member entity (symbol 256), menace entity (symbol 325), automaton (symbol 262) with a fake/real factory target; assert `created` fired per spawn, `Entities.y_sort_enabled == true`, `MemberView.visual()["texture_loaded"] == true` after import, placeholder for unknown symbol 999 (`placeholder == true`, `sprite == ""`), free every view/factory/world. Note `Journey.muster()` already dispatches `session.new`; do not dispatch `session.new` a second time.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), then `--filter test_world_scene`.

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_world_scene.gd` with the assertions above; run the filter (expect missing scenes/scripts; after import, textures load).

- [ ] **Step 2: Implement views, factory, world scene** — synchronous `bind`/`apply`/`_ensure_built`; `IsometricWorld.apply` renders only `visible` cells (`cell_count()` equals visible cell count), spawns entity views via `EntityFactory`, sets camera to `ground.map_to_local(model.camera)`, updates sector label; placeholder for unresolved/unknown symbols; `Entities` container has `y_sort_enabled = true`; `MemberView.visual()["texture_loaded"]` is true for resolved symbols after import.

- [ ] **Step 3: Run filter to green** — zero failures, zero leaked-instance warnings (free every scene/view instance; remove temp home).

- [ ] **Step 4: Commit**

```bash
git add godot/world godot/tests/test_world_scene.gd
git commit -m "Plan 2 T11: entity views, entity factory, isometric world scene"
```

---

### Task 12: Autoload registration, project settings, InputMap setup

**Files:**
- Create: `godot/presentation/input_map_setup.gd`, `godot/tests/test_input_map.gd`
- Modify: `godot/project.godot`, `godot/tests/test_audits.gd`, `godot/presentation/input_tokens.gd` (only if Task 4 omitted joypad/mouse event mapping)

**Interfaces:**
- Consumes: `InputTokens` action names (T4), the four autoload scripts from Tasks 2/3/5.
- Produces:
  - `InputMapSetup` (`res://presentation/input_map_setup.gd`): `static func ensure_actions() -> void` idempotently registers and populates actions (only when not already present):
    - `game_move_n`: `KEY_UP`, `KEY_KP_8`, joypad `JOY_BUTTON_DPAD_UP`, joypad motion left stick up (`JOY_AXIS_LEFT_Y` -1)
    - `game_move_s`: `KEY_DOWN`, `KEY_KP_2`, `JOY_BUTTON_DPAD_DOWN`, motion left stick down (`JOY_AXIS_LEFT_Y` +1)
    - `game_move_w`: `KEY_LEFT`, `KEY_KP_4`, `JOY_BUTTON_DPAD_LEFT`, motion left stick left (`JOY_AXIS_LEFT_X` -1)
    - `game_move_e`: `KEY_RIGHT`, `KEY_KP_6`, `JOY_BUTTON_DPAD_RIGHT`, motion left stick right (`JOY_AXIS_LEFT_X` +1)
    - `game_accept`: `KEY_ENTER`, `KEY_KP_ENTER`, `JOY_BUTTON_A`
    - `game_cancel`: `KEY_ESCAPE`, `JOY_BUTTON_B`
    - `game_page_next`: `KEY_TAB`, `KEY_PAGEDOWN`, `JOY_BUTTON_RIGHT_SHOULDER`, mouse wheel down (`MOUSE_BUTTON_WHEEL_DOWN`)
    - `game_page_prev`: `KEY_PAGEUP`, `JOY_BUTTON_LEFT_SHOULDER`, mouse wheel up (`MOUSE_BUTTON_WHEEL_UP`)
    - `game_backspace`: `KEY_BACKSPACE`
    - `static func action_names() -> Array` returning the sorted action name list; `static func describe() -> Dictionary` mapping action→`{keys: [...], joypad_buttons: [...], joypad_axes: [...], mouse_buttons: [...]}` used by tests.
  - `project.godot` `[autoload]` section exact ordering: `Content`, `Game`, `Saves`, `Config` with values `"*res://autoload/content.gd"`, `"*res://autoload/game.gd"`, `"*res://autoload/saves.gd"`, `"*res://autoload/config.gd"`; `[application]` gains `config/version="0.3.0-dev"`; `[display]` section `window/size/viewport_width=1280`, `window/size/viewport_height=720`, `window/stretch/mode="canvas_items"`. Do not add `[input]` (InputMap is registered programmatically by InputMapSetup).
  - `test_audits.gd` `test_sim_purity`: replace the `not project.contains("[autoload]")` assertion with exact-autoload verification: parse `[autoload]` lines, collect keys, assert sorted keys equal `["Config", "Content", "Game", "Saves"]` and each line value equals `"*res://autoload/<lower>.gd"`. Keep every other assertion and the sim-purity scan unchanged.
  - Test `test_input_map.gd`: call `InputMapSetup.ensure_actions()`, assert every action exists in `InputMap`, has at least one event of each documented category where `describe()` lists one, calling `ensure_actions()` twice does not duplicate events (compare counts), and `InputTokens.translate_event` maps a synthetic `InputEventJoypadButton` (BUTTON_A → enter; BUTTON_DPAD_LEFT → direction W; BUTTON_RIGHT_SHOULDER → page 1) and mouse wheel events (wheel down → page 1, wheel up → page -1).

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_input_map`, then `-- --filter test_audits`.

- [ ] **Step 1: Write test_input_map.gd, update `project.godot` and `test_audits.gd`**

`test_input_map.gd`:

```gdscript
# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const InputMapSetup := preload("res://presentation/input_map_setup.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")

func test_actions_registered_with_keyboard_mouse_and_gamepad() -> void:
	InputMapSetup.ensure_actions()
	var described: Dictionary = InputMapSetup.describe()
	for action in InputMapSetup.action_names():
		t.is_true(InputMap.has_action(action), "action " + action)
		t.is_true(InputMap.action_get_events(action).size() > 0, "events for " + action)
		var info: Dictionary = described[action]
		t.is_true(info["keys"].size() > 0, action + " has keyboard events")
	for action in ["game_move_n", "game_move_s", "game_move_w", "game_move_e", "game_accept", "game_cancel", "game_page_next", "game_page_prev"]:
		t.is_true(InputMapSetup.describe()[action]["joypad_buttons"].size() + InputMapSetup.describe()[action]["joypad_axes"].size() > 0, action + " has gamepad input")
	t.is_true(InputMapSetup.describe()["game_page_next"]["mouse_buttons"].size() > 0, "mouse page next")
	t.is_true(InputMapSetup.describe()["game_page_prev"]["mouse_buttons"].size() > 0, "mouse page prev")
	var before := InputMap.action_get_events("game_accept").size()
	InputMapSetup.ensure_actions()
	t.eq(InputMap.action_get_events("game_accept").size(), before, "idempotent")

func test_joypad_and_mouse_events_translate_to_tokens() -> void:
	InputMapSetup.ensure_actions()
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	t.eq(InputTokens.translate_event(a), {"kind": "enter", "value": "ENTER"}, "joypad A")
	var left := InputEventJoypadButton.new()
	left.button_index = JOY_BUTTON_DPAD_LEFT
	left.pressed = true
	t.eq(InputTokens.translate_event(left), {"kind": "direction", "value": "W"}, "dpad left")
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	t.eq(InputTokens.translate_event(rb), {"kind": "page", "value": 1}, "right shoulder page")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	t.eq(InputTokens.translate_event(wheel_down), {"kind": "page", "value": 1}, "wheel down pages forward")
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	t.eq(InputTokens.translate_event(wheel_up), {"kind": "page", "value": -1}, "wheel up pages back")
```

Action→token table that `InputTokens.translate_event` must implement once `InputMapSetup.ensure_actions()` has registered actions (check `InputMap.has_action(action)` before `event.is_action_pressed(action)`; when actions are absent, use direct keycode/joypad/mouse fallbacks): `game_move_n→direction N`, `game_move_s→direction S`, `game_move_w→direction W`, `game_move_e→direction E`, `game_accept→enter ENTER`, `game_cancel→escape ESC`, `game_page_next→page 1`, `game_page_prev→page -1`, `game_backspace→backspace ""`; then keyboard `InputEventKey` handling for letters/digits/minus/equals/space when no navigation action matched; joypad buttons `A→enter`, `B→escape`, `DPAD_*→direction`, shoulders→page; mouse wheel up/down→page -1/+1. If Task 4's `input_tokens.gd` lacks any of these, extend it in this task (it is in the Files Modify list).

- [ ] **Step 2: Implement InputMapSetup and project settings; update audit test; run tests; commit**

`InputMapSetup.ensure_actions()` builds `InputEventKey` with both `keycode` and `physical_keycode` set to the same keycode (e.g. `KEY_UP`) so `InputTokens.translate_event` matches via `event.is_action_pressed(action)` or raw keycode; adds `InputEventJoypadButton` (`button_index`, `pressed = true`), `InputEventJoypadMotion` (`axis`, `axis_value`), and `InputEventMouseButton` (`button_index`, `pressed = true`). If `InputMap.has_action(action)` already exists, skip adding events for that action (idempotency).

Run: `--filter test_input_map` and `--filter test_audits`. Expected pass (test_audits still sees sim purity; autoload assertion exact four).

```bash
git add godot/project.godot godot/tests/test_audits.gd godot/presentation/input_map_setup.gd godot/tests/test_input_map.gd godot/presentation/input_tokens.gd
git commit -m "Plan 2 T12: register autoloads, project settings, InputMap actions"
```

---

### Task 13: HUD scene

**Files:**
- Create: `godot/ui/hud.gd`, `godot/ui/hud.tscn`, `godot/tests/test_hud.gd`
- Modify: none

**Interfaces:**
- Consumes: `UiStyle`, `MemberCard`, `FieldNotes`, `FiguresPanel`, `MenuPanel` (T8), `OutfitterPanel`, `DebriefView`, `CombatView` (T9), `SaveSlotsPanel`, `UtilitiesPanel`, `ConfigPanel` (T10), `IsometricWorld` (T11), `SpriteRegistry` + `Palette` (T1), `InputTokens` + `MenuController` (T4).
- Produces `Hud` (`res://ui/hud.gd` + `.tscn`, root `Control`):
  - signals `command_emitted(cmd: Dictionary)`, `window_scale_changed(scale: int)`.
  - `func setup(regs: Dictionary, palette, config_service = null, saves_service = null) -> void`: builds children (world view `IsometricWorld`, member cards container, field notes, figures panel, menu panel, outfitter panel, debrief view, combat view, save slots panel, utilities panel, config panel), stores `regs`, `palette`, `sprite_registry = SpriteRegistry.new(regs)`, `config_service`, `saves_service`; calls `outfitter_panel.configure(regs)`; applies UiStyle to root; wires child signals to relays (`command_emitted`, `window_scale_changed`). No autoload identifiers; services are injected (nullable for tests that do not open those panels).
  - `func apply(projection: Dictionary, events: Array, menu_controller, model: Dictionary, stock_rows: Dictionary = {}) -> void`: `_ensure_built()`; world view `apply(model, sprite_registry, palette)`; renders member cards for `projection["expedition"]["members"]`; `field_notes.append_events(events, _text_lookup)`; figures `bind(projection)`; `combat_view.apply_combat_events(events)`; menu panel `bind(menu_controller, palette)` (re-renders forms/errors every call); `outfitter_panel.bind(projection, stock_rows, int(menu_controller.ctx.get("page", 0)))` when active (page comes from the MENU outfitter ctx `{"page": page}` emitted by `list_page`); when active panel is `save_slots` bind `save_slots_panel.bind(saves_service.slot_summaries(), menu_controller)` if `saves_service != null`; when active is `config` bind `config_panel.bind(config_service, menu_controller)` if `config_service != null`; when active is `utilities`/`erase_confirm` bind `utilities_panel.bind(menu_controller)`. Tracks `_ending_kind`: set when an `ENDING` event arrives in `events`, cleared when a `session` reset/quit is observed (projection `phase == "boot"` or `tick == 0`). Active panel precedence (explicit, first match wins):
    1. `"combat"` when `projection["phase"]` in `["encounter", "combat"]`;
    2. `"outfitter"` when `menu_controller.ident == "outfitter"`;
    3. `"save_slots"` when `menu_controller.ident == "save_slots"`;
    4. `"utilities"` when `menu_controller.ident` in `["utilities", "erase_confirm"]`;
    5. `"config"` when `menu_controller.ident == "config"`;
    6. `"debrief"` when `_ending_kind != ""`;
    7. `"menu"` otherwise (world + core panels visible).
    Only the active special panel is visible; others hidden; `active_panel_name()` returns the matched name.
  - `func handle_token(token: Variant, menu_controller) -> Variant`: forwards to `menu_controller.handle_token(token)` and returns the command dict or null; does not dispatch or render (Main refreshes the frame).
  - Accessors: `func world_view() -> Node2D`, `func member_card_count() -> int`, `func menu_panel()`, `func active_panel_name() -> String`, `func field_notes_lines() -> Array`.
  - Layout: full-rect root; world view fills; panels anchored/offset in the six regions (member panel left, field notes bottom-left, menace/combat right, menu panel bottom-right, figures right); no autoload references.
  - Test `test_hud.gd`: Journey for projection/events, WorldModel/TileAtlas for model; instantiate `hud.tscn`; inject a Saves service (temp home with a saved slot) and Config service; `setup(regs, palette, config, saves)`; `apply(...)`; assert world view entity count equals model entities, member card count equals expedition members, field notes include an ERROR reason when an error event is passed, active panel switches: boot menu → `"menu"`, `menu_controller.open("outfitter")` → `"outfitter"`, `"save_slots"` → `"save_slots"`, `"config"` → `"config"`, combat projection → `"combat"` (takes precedence); then `menu_controller.open("post")` (so ident is not outfitter/save_slots/config/utilities) and an ending event → `"debrief"`; press a menu panel button → `command_emitted` fires the exact command dict; free hud and services.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), then `--filter test_hud`.

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_hud.gd` with the assertions above; run the filter (expect missing scene/script failure).

- [ ] **Step 2: Implement `hud.gd`/`hud.tscn`** — lazy `_ensure_built()`, signal relays, injection of config/saves, active-panel precedence, `_text_lookup` scanning `strings`/`dialogue`/`runtime` regs.

- [ ] **Step 3: Run filter to green** — zero failures, zero leaked-instance warnings (free hud, panels, and service Nodes).

- [ ] **Step 4: Commit**

```bash
git add godot/ui/hud.gd godot/ui/hud.tscn godot/tests/test_hud.gd
git commit -m "Plan 2 T13: HUD scene composing world and panels"
```

---

### Task 14: Phase scenes

**Files:**
- Create: `godot/scenes/phase_boot.gd`, `phase_boot.tscn`, `phase_post.gd`, `phase_post.tscn`, `phase_trail.gd`, `phase_trail.tscn`, `phase_site.gd`, `phase_site.tscn`, `phase_combat.gd`, `phase_combat.tscn`, `phase_tribunal.gd`, `phase_tribunal.tscn`, `phase_demo.gd`, `phase_demo.tscn`, `godot/tests/test_phase_scenes.gd`
- Modify: none

**Interfaces:**
- Consumes: Phase names from `SimTypes.PHASES`/`PhaseRouter` (T5), `MenuController` (T4), panel/HUD APIs (T8–T11), DemoDriver (T6).
- Produces: each phase scene (`res://scenes/phase_<key>.gd` + `.tscn`, root `Node`) implements the State-pattern contract:
  - `var active: bool`
  - `func enter(ctx: Dictionary) -> void`: activates (`active = true`), connects the signals listed in its `signal_spec()` (each phase connects only its relevant signals; store references for disconnect), enables processing (`set_process(true)`); stores `ctx`.
  - `func exit() -> void`: disconnects everything it connected, `active = false`, disables processing (`set_process(false)`).
  - `func signal_spec() -> Array`: array of `"<object_key>.<signal_name>"` strings, e.g. `["game.events_received", "game.phase_changed", "hud.command_emitted"]`; `enter` splits each entry on `"."`, looks up `ctx[object_key]`, and connects the named signal to the matching handler (method names `_on_events`, `_on_phase_changed`, `_on_command`) only when the object exists and `has_signal(signal_name)`; `func connected_keys() -> Array` returns the sorted list of connected spec strings; `func _on_events(_events: Array)` increments `events_seen`, `_on_phase_changed(_phase: String)` increments `phases_seen`, `_on_command(_cmd: Dictionary)` increments `commands_seen` (test observability).
  - Signal connection rules (minimal, meaningful state discipline):
    - `phase_boot` (boot/main menu): `["game.events_received"]`.
    - `phase_post`: `["game.events_received", "game.phase_changed"]`.
    - `phase_trail`, `phase_site`: `["game.events_received", "game.phase_changed", "hud.command_emitted"]`.
    - `phase_combat` (covers phase `encounter` and `combat`): `["game.events_received", "game.phase_changed", "hud.command_emitted"]`.
    - `phase_tribunal`: `["game.events_received", "game.phase_changed"]`.
    - `phase_demo`: `["game.events_received", "game.phase_changed"]` (Main owns stepping `DemoDriver` in its `process_step`; phase scenes do not call `demo.step()`).
  - No phase scene references autoload identifiers.
  - Test `test_phase_scenes.gd`: define an inner test helper `class FakeEmitter extends Node: signal events_received(events); signal phase_changed(phase); signal command_emitted(cmd)` (freed at test end). For each of the 7 scenes: load/instantiate `.tscn`, call `enter({"game": fake_game, "hud": fake_hud})`, assert `active` and `is_processing()` true and `connected_keys()` equals the expected spec; emit `fake_game.events_received.emit([])` and assert `events_seen == 1`; emit `fake_hud.command_emitted.emit({})` where connected and assert `commands_seen == 1`; call `exit()`, assert `active` false, `is_processing()` false, emitting again does not increment counters. Also assert each unique value of `PhaseRouter.SCENES.values()` has `res://scenes/phase_<value>.tscn` that loads and whose script has `enter`/`exit`. Free scenes and emitters.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd -- --filter test_phase_scenes`.

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_phase_scenes.gd`; run filter (expect missing scenes).

- [ ] **Step 2: Implement the seven phase scenes** — scripts + minimal `.tscn` roots (`Boot`, `Post`, `Trail`, `Site`, `Combat`, `Tribunal`, `Demo`); `enter`/`exit` connection discipline as specified; `set_process` toggled explicitly.

- [ ] **Step 3: Run filter to green** — zero failures and zero leaked instances (free scenes/emitters).

- [ ] **Step 4: Commit**

```bash
git add godot/scenes/phase_*.gd godot/scenes/phase_*.tscn godot/tests/test_phase_scenes.gd
git commit -m "Plan 2 T14: phase scenes with enter/exit state discipline"
```

---

### Task 15: Main scene

**Files:**
- Create: `godot/scenes/main.gd`, `godot/scenes/main.tscn`, `godot/tests/test_main_scene.gd`
- Modify: `godot/project.godot` (add `run/main_scene="res://scenes/main.tscn"` in `[application]`; nothing else)

**Interfaces:**
- Consumes: `Game` (T5), `Content` (T2), `Saves` (T3), `Config` (T3), `MenuController` + `InputTokens` (T4), `DemoDriver` + `CliModes` + `EventQueue` + `Pacing` (T6), `WorldModel` (T7), `PhaseRouter` (T5), `Hud` (T13), phase scenes (T14), `InputMapSetup` (T12), `Palette` (T1), `PhaseRouter.SCENES`.
- Produces `Main` (`res://scenes/main.gd` + `.tscn`, root `Control`):
  - vars: `content`, `game`, `saves`, `config`, `hud`, `menu_controller`, `demo_driver`, `event_queue`, `world_model`, `palette`, `play_seed: int = 7`, `queued_commands: Array = []`, `message_until_ms: float = 0.0`, `frame_events: Array = []`, `demo_accum_ms: float = 0.0`, `current_phase_key: String = ""`, `phase_scene: Node`, `last_input_ms: float = 0.0`, `cli: Dictionary = {}`, `exit_code: int = 0`, `running_smoke: bool = false`.
  - `func boot_services(seed_value: int = 7, home: String = "", injected: Dictionary = {}) -> bool`: composition root callable without tree. Resolve `content`, `game`, `saves`, `config` from `injected` (`injected["content"]`, `...["game"]`, `...["saves"]`, `...["config"]`) when provided; otherwise from `/root/Content`, `/root/Game`, `/root/Saves`, `/root/Config` via `get_node_or_null` (string path — never bare autoload identifiers, so `-s` test compilation is safe). Then: `content.load_content()` if `content.registries().is_empty()`; `config.setup()` if `config.paths == null`; `saves.setup(content.registries(), home)`; `game.start(seed_value, home)` (or attach existing engine in `injected["engine"]` via `game.attach`); replace the engine's five sinks with `saves.make_sinks()` (`save_sink`, `read_sink`, `backup_sink`, `restore_sink`, `erase_sink`); if `game.engine == null` → `exit_code = 1`, return false. Set `play_seed = seed_value`; `palette = Palette.new(regs)`; `world_model = WorldModel.new(regs)`; `menu_controller = MenuController.new(regs)`; `demo_driver = DemoDriver.new(game.engine, regs)`; `event_queue = EventQueue.new(config.time_lag)`; `InputMapSetup.ensure_actions()`; instantiate/`injected["hud"]` Hud; `hud.setup(regs, palette, config, saves)`; connect `hud.command_emitted` → `_on_command`, `hud.window_scale_changed` → `_on_window_scale`, `game.events_received` → `_on_events`, `game.config_echo_changed` → `_on_config_echo`, `game.phase_changed` → `_on_phase_changed`; make the root Control full-rect (`set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)` when `self is Control`, and the Hud child full-rect); apply window size (`if is_inside_tree(): get_window().size = Vector2i(1280, 720) * config.window_scale`); `menu_controller.consume([], game.project())`; `last_input_ms = float(Time.get_ticks_msec())`; `_switch_phase(PhaseRouter.scene_key(game.project()))`; `_apply_frame()`; return true.
  - `func _ready() -> void`: `cli = CliModes.parse_args(OS.get_cmdline_args() + OS.get_cmdline_user_args())`; if `not bool(cli["ok"])`: `push_error(str(cli["error"]))`; `get_tree().quit(1)`; return. `running_smoke = bool(cli["smoke"])`; if not `boot_services(int(cli["seed"]))`: `get_tree().quit(1)`; return. If `running_smoke`: `var code: int = run_smoke()`; if `code == 0 and str(cli["screenshot"]) != ""`: `code = await capture_screenshot(str(cli["screenshot"]))`; `exit_code = code`; `get_tree().quit(code)`; return. Otherwise continue interactive (`last_input_ms = Time.get_ticks_msec()`).
  - `func run_smoke() -> int`: synchronous; for each cmd in `CliModes.smoke_commands()`: `var result: Array = _dispatch_command(cmd, true)` (bypass queue by passing `immediate = true`); if any event kind == `"ERROR"` → `exit_code = 1`, return 1. After all five: `_apply_frame()`; `exit_code = 0`; return 0.
  - `func capture_screenshot(path: String) -> int`: coroutine used only from `_ready`: `await get_tree().process_frame`; `await RenderingServer.frame_post_draw`; `var img: Image = get_viewport().get_texture().get_image()`; if `img == null or img.is_empty()` → return 1; `var err: int = img.save_png(path)`; return 0 if `err == OK` else 1.
  - `func _dispatch_command(cmd: Dictionary, immediate: bool = false) -> Array`: copy cmd; if `not demo_driver.is_active()` and verb == `"session.new"` and args lacks `"seed"`: inject `args["seed"] = play_seed` (matches Python `{"seed": play_seed, **args}` — explicit args override). `var result: Array = game.dispatch(cmd)`; `_apply_frame()` at the end so HUD/menu/active panel reflect the dispatch immediately (same-phase menu changes such as `menu.choose {"menu_id": "outfitter"}` emit no `phase_changed`); `_on_events` sets `message_until_ms` from MSG counts. Return result.
  - `func _on_events(events: Array) -> void`: `event_queue.push(events)`; `menu_controller.consume(events, game.project())`; count MSG events (`n_msgs`); if `n_msgs > 0`: `message_until_ms = float(Time.get_ticks_msec()) + float(Pacing.delay_ms(config.time_lag, n_msgs))`; if `demo_driver.is_active()` and any event kind == `"ERROR"`: `demo_driver.stop_demo()`; `_dispatch_command({"verb": "session.quit_to_menu", "actor": null, "args": {}}, true)`; `last_input_ms = float(Time.get_ticks_msec())`.
  - `func _on_config_echo(echo: Dictionary) -> void`: `config.update_from_echo(echo)`; `event_queue.set_time_lag(config.time_lag)`.
  - `func _on_command(cmd: Dictionary) -> void`: `queued_commands.append(cmd.duplicate(true))`; `last_input_ms = float(Time.get_ticks_msec())`.
  - `func handle_token(token: Variant) -> Variant`: `last_input_ms = float(Time.get_ticks_msec())`; if `demo_driver.is_active()`: `demo_driver.stop_demo()`; `_dispatch_command({"verb": "session.quit_to_menu", "actor": null, "args": {}}, true)`; `_apply_frame()`; return null. `var cmd: Variant = menu_controller.handle_token(token)`; if `cmd != null`: `_on_command(cmd)`; else: `_apply_frame()` (forms, form typing, and validation errors must refresh the HUD even without a command); return cmd.
  - `func _on_phase_changed(phase: String) -> void`: `_switch_phase(PhaseRouter.scene_key({"phase": phase}))`; if `phase == "demo"` and not `demo_driver.is_active()`: `demo_driver.start_demo()`; `_apply_frame()`.
  - `func _switch_phase(key: String) -> void`: if `key == ""` or `key == current_phase_key`: return; if `phase_scene != null`: `phase_scene.exit()`; remove/free it; instantiate `load(PhaseRouter.scene_path(key)).instantiate()`; add as child; `phase_scene.enter({"game": game, "hud": hud, "demo": demo_driver, "main": self})`; `current_phase_key = key`.
  - `var now_override_ms: float = -1.0`; `func _now_ms() -> float`: returns `now_override_ms` when `>= 0.0`, else `float(Time.get_ticks_msec())`; `_on_events`, `_on_command`, `handle_token`, `_process` use `_now_ms()` (tests set `now_override_ms` for deterministic time).
  - `func process_step(now_ms: float, dt_ms: float) -> void`: public, called by `_process(delta)` as `process_step(_now_ms(), delta * 1000.0)` and directly by tests. Steps: (a) `var drained: Array = event_queue.advance(dt_ms)`; if not empty: `frame_events.append_array(drained)`; `_apply_frame()`; (b) if not `demo_driver.is_active()` and `now_ms >= message_until_ms` and not `queued_commands.is_empty()`: `_dispatch_command(queued_commands.pop_front())`; (c) if `demo_driver.is_active()`: `demo_accum_ms += dt_ms`; if `demo_accum_ms >= float(max(1, Pacing.delay_ms(config.time_lag, 1)))`: `demo_accum_ms = 0.0`; `var demo_result: Array = demo_driver.step()`; `_on_events(demo_result)` (routes demo events through menu_controller, event_queue, HUD field notes, and the demo-ERROR stop branch); then re-evaluate the phase scene: `var key: String = PhaseRouter.scene_key(game.project())`; if `key != current_phase_key`: `_switch_phase(key)`; if not `demo_driver.is_active()`: `_apply_frame()`; (d) idle: if not `demo_driver.is_active()` and `game.phase() == "boot"` and `queued_commands.is_empty()` and `now_ms - last_input_ms >= 60000.0`: `_dispatch_command({"verb": "session.demo", "actor": null, "args": {}}, true)`.
  - `func _unhandled_input(event: InputEvent) -> void`: `var token: Variant = InputTokens.translate_event(event)`; if token != null: `handle_token(token)`; `get_viewport().set_input_as_handled()`.
  - `func _on_window_scale(scale: int) -> void`: `if is_inside_tree(): get_window().size = Vector2i(1280, 720) * scale`.
  - `func _apply_frame() -> void`: `var projection: Dictionary = game.project()`; `hud.apply(projection, frame_events, menu_controller, world_model.model(projection), menu_controller.stock_rows)`; `frame_events = []`.
  - Test `test_main_scene.gd`: temp home; instantiate `main.tscn`; create injected services via preload `.new()` (free them at end): `Content` (`load_content`), `Config` (`setup(home)`), `Saves` (`setup(regs, home)`), `Game` (`start(7, home)`); `var injected := {"content": content, "game": game, "saves": saves, "config": config}`; `boot_services(7, home, injected)` → true, `current_phase_key == "boot"`, `menu_controller.ident == "boot"`, `hud != null`, `exit_code == 0`, root anchors full rect. Set `main.now_override_ms = 1000.0` (`_now_ms()` returns the override when `>= 0`) for deterministic time in every step below. Smoke: `t.eq(main.run_smoke(), 0, "smoke exit 0")`; `game.phase() == "post"`; collect no `ERROR` in latest event log; slot 1 file exists under home; `exit_code == 0`. Phase transition: fresh boot, `_dispatch_command({"verb": "session.new", "actor": null, "args": {}})` + `chr.add` for members 1..6 → phase post; `_dispatch_command({"verb": "post.leave", "actor": null, "args": {}})` → `current_phase_key == "trail"` and `phase_scene.active == true`. Input queue: fresh boot, `main.handle_token(InputTokens.translate_key_name("1"))` queues `session.new` (not yet dispatched); `process_step(1000.0, 0.0)` dispatches it → phase post. Form refresh: `menu_controller.open("credit")`; `_apply_frame()`; `t.eq(main.handle_token(InputTokens.translate_key_name("W")), null, "form opens without command")`; assert the HUD menu panel's `row_texts()` now contains the form prompt row from `menu_controller.render_rows()` (refresh happened on null return). Pacing: after `session.new`, call `main._on_events([Events.msg("bad_args")])` with `config.time_lag = 4`; assert `message_until_ms == 1000.0 + Pacing.delay_ms(4, 1)` (600 ms); queue `menu.choose {"configure": "sound"}` via `main._on_command(...)`; `process_step(1200.0, 0.0)` does not dispatch it; `process_step(1600.0, 0.0)` dispatches it (sound toggled / config_echo_changed); repeat with `config.time_lag = 0` and a fresh queued command → dispatched immediately at the same `now_ms`. Play seed: boot fresh with 11; dispatch `session.demo` in boot; step demo via `process_step` until `demo_driver.is_active()` false and `current_phase_key == "boot"`; dispatch `session.new` → `game.engine.seed == 11` (not demo script seed 7). Idle demo: set `last_input_ms = 1000.0 - 61000.0`; `process_step(1000.0, 0.0)` starts demo (`demo_driver.is_active()` true); `handle_token(InputTokens.translate_key_name("X"))` during demo stops it, dispatches `session.quit_to_menu`, and returns to boot. Free main and injected Nodes; remove temp home.
  - `main.tscn`: root `Control` named `Main` with script `res://scenes/main.gd`; full-rect anchors preset in scene (`anchors_preset = 15`, `anchor_right = 1.0`, `anchor_bottom = 1.0`) or applied in `boot_services`/`_ready`.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), `--filter test_main_scene`, then headless smoke with temp `CRADLE_HOME`:
  `CRADLE_HOME=/tmp/opencode/smoke-plan2 /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -- --smoke --seed 7` (exit 0, no ERROR/SCRIPT ERROR; clean `/tmp/opencode/smoke-plan2`).

- [ ] **Step 1: Write the failing test** — create `godot/tests/test_main_scene.gd` with the assertions above; run filter (expect missing scene/script failure).

- [ ] **Step 2: Implement `main.gd` / `main.tscn` and add `run/main_scene`** — composition root, queue+pacing loop, EventQueue drain into HUD/FieldNotes, demo stepping/idle/interruption, play_seed preservation, token handling with HUD refresh on null returns, synchronous `run_smoke`, async `capture_screenshot`, full-rect root layout, autoload resolution via `/root/` strings only.

- [ ] **Step 3: Run filter + headless smoke to green** — zero failures, zero leaked instances; smoke exit 0.

- [ ] **Step 4: Commit**

```bash
git add godot/scenes/main.gd godot/scenes/main.tscn godot/project.godot godot/tests/test_main_scene.gd
git commit -m "Plan 2 T15: Main scene composition root, input loop, idle demo, smoke CLI"
```

---

### Task 16: Presentation reachability and contract tests

**Files:**
- Create: `godot/tests/test_ui_reachability.gd`, `godot/tests/test_scene_integration.gd`
- Modify: none (if a real wiring defect is found in another task's file, report it as a finding for a fix round; do not edit it here)

**Interfaces:**
- Consumes: all prior tasks (menus.json, MenuController, InputTokens, InputMapSetup, Hud, Main, WorldModel, SpriteRegistry, ContentLoad, Commands, SimTypes, Journey).
- Produces tests only:
  - `test_ui_reachability.gd`:
    1. **Descriptor reachability:** use `MenuController.new(regs).descriptors` (thawed); build edge map `descriptor.id -> [args.menu_id for options with verb == "menu.choose"]`; phase/flow seeds: `{"boot": ["boot"], "recruit": ["strain", "profession", "accept"], "post": ["post"], "trail": ["trail"], "site": ["site"], "encounter": ["encounter"], "combat": ["tactic", "tactic_other"]}` (recruit covers the creation-flow menus opened by `chr.begin_recruit`/`chr.pick_strain`/`chr.accept` MENU events, which have no `menu.choose` edge); closure over edges from `boot` plus all seed menu ids must equal all 17 descriptor ids. Assert exactly 17 ids and set equality (failure message lists unreachable ids).
    2. **Option command fidelity:** for every descriptor and every option: instantiate `MenuController`, `open(descriptor.id)` then `open(descriptor)` (or open by id and iterate `controller.options`), call `controller._command(option)`; if result is a Dictionary: assert `result["verb"] == option["verb"]` and all `option["args"]` entries are present unchanged in `result["args"]` (ints compared strictly); otherwise assert `controller.form != null`, form verb/args match, and buffer reset; every option either yields a command dict or opens a form. Every verb is in `Commands.VERBS`.
    3. **Input coverage:** after `InputMapSetup.ensure_actions()`, assert every token kind `direction` (4 values), `enter`, `escape`, `page` (±1), `backspace`, `key`, `text` is producible from an `InputEvent` (keyboard and, for directions/enter/escape/page, joypad) via `InputTokens.translate_event`; assert actions exist for keyboard + mouse + gamepad, including mouse wheel mapping to page ±1. (FR-map validation lives in Task 18's `test_fr_coverage.gd`.)
  - `test_scene_integration.gd`: end-to-end headless composition test: instantiate `main.tscn`, inject services with temp home (same pattern as T15), call `boot_services(7, home, injected)`, `run_smoke()` → 0 (run_smoke leaves the engine in phase `post`). Then a legal command journey via `main._dispatch_command` in phase order: `session.quit_to_menu` (phase boot) → `session.new` → `chr.add` members 1..6 → post commands `credit.withdraw {"member": 1, "amount": 100}` and `menu.choose {"menu_id": "outfitter"}` (assert `hud.active_panel_name() == "outfitter"`) → `post.leave` (phase trail; assert `current_phase_key == "trail"`, world model visible cells > 0, member cards 6) → `session.quit_to_menu` (phase boot) → `session.demo` (phase demo, `demo_driver.is_active()`) → `handle_token` interrupt returns to boot and restores player sinks. Assert no `ERROR` events appear in any dispatch result during the journey (record results and check every event kind). Free main, services, temp home.
  - Ensure tests free all instantiated nodes/services and remove temp homes.

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), then `--filter test_ui_reachability` and `--filter test_scene_integration`.

- [ ] **Step 1: Write the failing tests** — create `godot/tests/test_ui_reachability.gd` and `godot/tests/test_scene_integration.gd`; run both filters and confirm failure (missing behaviour/defects).

- [ ] **Step 2: Run the tests** — if both pass, continue; if a real integration defect appears in another task's file, record the finding with exact file/line in the task report (the controller routes a fix round to the owning task's implementer; do not edit other tasks' files here).

- [ ] **Step 3: Commit**

```bash
git add godot/tests/test_ui_reachability.gd godot/tests/test_scene_integration.gd
git commit -m "Plan 2 T16: UI reachability and scene integration tests"
```

---

### Task 17: Export presets and CI gates

**Files:**
- Create: `godot/export_presets.cfg`, `godot/tests/test_packaging.gd`
- Modify: `.github/workflows/verify.yml`

**Interfaces:**
- Consumes: `godot/project.godot` (`run/main_scene`, `config/name`, `config/version`), Main `--smoke/--screenshot/--seed` CLI (T15), asset `.import` sidecars + `--import` step (T1), existing CI `godot-verify` job.
- Produces:
  - `godot/export_presets.cfg` with three presets in this order:
    - preset 0 `name="Linux"`, `platform="Linux"`, `runnable=true`, `export_filter="all_resources"`, `include_filter="*.json"`, `export_path="build/linux/cradle.x86_64"`, `binary_format/embed_pck=true`, `binary_format/architecture="x86_64"`, options including `custom_template/debug=""`, `custom_template/release=""`.
    - preset 1 `name="Windows Desktop"`, `platform="Windows Desktop"`, `runnable=false`, `export_filter="all_resources"`, `include_filter="*.json"`, `export_path="build/windows/cradle.exe"`, `binary_format/architecture="x86_64"`.
    - preset 2 `name="macOS"`, `platform="macOS"`, `runnable=false`, `export_filter="all_resources"`, `include_filter="*.json"`, `export_path="build/macos/cradle.zip"`.
    Use the Godot 4.8 export preset schema (each preset `[preset.N]` plus `[preset.N.options]`; minimal keys accepted by `--export-release`; `include_filter="*.json"` ensures the 48 content JSON files ship; `all_resources` ships imported png/ttf). The packaged smoke step is the real gate that nested `res://content/**/*.json` and assets are inside the PCK; if it fails on missing content, adjust `include_filter` (e.g. add `content/*.json,content/**/*.json`) and re-verify in the same task.
  - `.github/workflows/verify.yml` `godot-verify` job additions (keep existing verify job and parity step unchanged; add `timeout-minutes: 30` to `godot-verify`):
    - Add an import step before the headless suite (after Godot install):
      ```yaml
            - name: Import Godot assets
              run: ./Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
      ```
    - Replace the headless suite step with a tee + `SCRIPT ERROR` grep guard:
      ```yaml
            - name: Headless test suite
              run: |
                set -o pipefail
                ./Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd 2>&1 | tee godot-tests.log
                if grep -q "SCRIPT ERROR" godot-tests.log; then echo "SCRIPT ERROR detected in Godot suite"; exit 1; fi
      ```
    - Add headless logic smoke and xvfb screenshot smoke steps:
      ```yaml
            - name: Headless logic smoke
              run: CRADLE_HOME="$RUNNER_TEMP/cradle-smoke" ./Godot_v4.8-stable_linux.x86_64 --headless --path godot -- --smoke --seed 7
            - name: Install xvfb
              run: sudo apt-get update && sudo apt-get install -y xvfb
            - name: Screenshot smoke
              run: |
                CRADLE_HOME="$RUNNER_TEMP/cradle-shot" xvfb-run -a ./Godot_v4.8-stable_linux.x86_64 --path godot -- --smoke --seed 7 --screenshot "$RUNNER_TEMP/smoke.png"
                test -s "$RUNNER_TEMP/smoke.png"
      ```
    - Add template install + Linux export + packaged smoke steps after parity:
      ```yaml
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
      (The exporter resolves relative export paths from the project directory; the absolute `$PWD/build/linux/...` avoids writing inside `godot/`. Verify archive member names match; if Godot 4.8's template archive names differ, use the archive's `version.txt` + `linux_release.x86_64` names as shipped.)
  - `test_packaging.gd`: parse `export_presets.cfg` text: assert presets `Linux`, `Windows Desktop`, `macOS` exist with expected platform strings, export paths, `include_filter` contains `*.json`, Linux runnable true and Win/mac runnable false; assert project.godot has `run/main_scene="res://scenes/main.tscn"`; assert the vendored assets include `*.import` sidecars and `godot/.gitignore` contains `*.uid` and `.godot/`; parse `.github/workflows/verify.yml` text: assert `timeout-minutes: 30` appears in the `godot-verify` job, and the text contains `--import`, `SCRIPT ERROR`, `xvfb-run`, `--screenshot`, `--export-release`, `--smoke`, `linux_release.x86_64`; assert `tools/parity.py` and Python `pytest` steps remain present. (Text checks guard the gate wiring; actual export runs in CI.)
  - Local verification (if `~/.local/share/godot/export_templates/4.8.stable/linux_release.x86_64` exists, run `--export-release` + packaged `--smoke`; otherwise record in the task report that export build is CI-gated and templates are absent locally). Otherwise run locally (after import):
    ```
    /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
    CRADLE_HOME=/tmp/opencode/s2 /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -- --smoke --seed 7
    CRADLE_HOME=/tmp/opencode/s2 xvfb-run -a /home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --path godot -- --smoke --seed 7 --screenshot /tmp/opencode/plan2_shot.png
    test -s /tmp/opencode/plan2_shot.png
    ```
    (Expected: exit 0 for both smoke commands, PNG non-empty; clean up `/tmp/opencode/s2`.)

**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), `--filter test_packaging`, plus the two local smoke commands above.

- [ ] **Step 1: Write the failing `test_packaging.gd`** — assert the preset/workflow/import/sidecar conditions listed above; run filter (expect missing `export_presets.cfg` / workflow entries).

- [ ] **Step 2: Add `export_presets.cfg` and update `.github/workflows/verify.yml`** — exact presets and steps in the Interfaces block; keep existing verify/parity/Python jobs intact.

- [ ] **Step 3: Run `test_packaging`, local headless smoke, and xvfb screenshot smoke** — all green; record whether local export templates were available.

- [ ] **Step 4: Commit**

```bash
git add godot/export_presets.cfg godot/tests/test_packaging.gd .github/workflows/verify.yml
git commit -m "Plan 2 T17: export presets and CI gates (timeout, SCRIPT ERROR guard, smoke, screenshot, Linux export)"
```

---

### Task 18: Docs, FR coverage remap, and Plan-2 closeout

**Files:**
- Create: `godot/tests/test_fr_coverage.gd`
- Modify: `docs/fr_coverage.md`, `docs/verification_audit.md`, `README.md`, `docs/roadmap.md`, `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`, `NEXT.md`

**Interfaces:**
- Consumes: all prior tasks' test files and measured results (full suite counts, parity result, screenshot/smoke results, CI workflow).
- Produces:
  - `docs/fr_coverage.md`: same 95 FR rows (preserve FR IDs and order); replace every Python test link with Godot test links using this exact mapping (trace tests live under `godot/tests/traces/`; from `docs/` the link prefix is `../godot/tests/` or `../godot/tests/traces/`):
    - `FR-SES-*` → `../godot/tests/traces/test_sites.gd`, `../godot/tests/test_journey_harness.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-CHR-*` → `../godot/tests/traces/test_creation.gd`, `../godot/tests/traces/test_roster.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-ADV-*` → `../godot/tests/traces/test_training.gd`, `../godot/tests/traces/test_feats.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-TWN-*` → `../godot/tests/traces/test_outfitter.gd`, `../godot/tests/traces/test_training.gd`, `../godot/tests/traces/test_credit.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-WLD-*` → `../godot/tests/traces/test_trail.gd`, `../godot/tests/test_campaigns_gd.gd`, `../godot/tests/test_world_model.gd`
    - `FR-DGN-*` → `../godot/tests/traces/test_sites.gd`, `../godot/tests/traces/test_scripts.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-ENC-*` → `../godot/tests/traces/test_trail.gd`, `../godot/tests/traces/test_combat.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-CMB-*` → `../godot/tests/traces/test_combat.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-BOD-*` → `../godot/tests/test_body.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-MAG-*` → `../godot/tests/traces/test_feats.gd`, `../godot/tests/test_content_pack.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-QST-*` → `../godot/tests/traces/test_quests.gd`, `../godot/tests/traces/test_scripts.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-SAV-*` → `../godot/tests/test_saveio.gd`, `../godot/tests/test_saves_service.gd`, `../godot/tests/test_campaigns_gd.gd`
    - `FR-UIX-001` → `../godot/tests/test_ui_core_panels.gd`, `../godot/tests/test_ui_reachability.gd`, `../godot/tests/test_world_scene.gd`
    - `FR-UIX-002` → `../godot/tests/test_menu_controller.gd`, `../godot/tests/test_input_tokens.gd`, `../godot/tests/test_input_map.gd`, `../godot/tests/test_ui_reachability.gd`
    - `FR-UIX-003` → `../godot/tests/test_config_service.gd`, `../godot/tests/test_game_service.gd`, `../godot/tests/test_ui_platform_screens.gd`
    Update the header note to say the map is to Godot tests (Plan 2) and that Python oracle tests remain until Plan 3.
  - `godot/tests/test_fr_coverage.gd`: normalize the docs path (`ProjectSettings.globalize_path("res://").path_join("../docs/fr_coverage.md").simplify_path()`); parse table rows matching `| FR-`; assert 95 rows and unique FR IDs; for every row extract markdown links; assert at least one link; every link starts with `../godot/tests/` and ends with `.gd`; every link target exists (resolve relative to `docs/`); assert the three FR-UIX rows exist and link presentation tests; assert no row links `../tests/` (Python) or `test_presentation.py`.

  - `docs/verification_audit.md`: append section `## Godot presentation & platform (Plan 2)` with measured evidence captured during this plan: Godot full suite result (files/passed/failures, zero SCRIPT ERROR), parity 13/13 `PARITY OK`, `ContentLoad.check` + `ContentAudit` clean, Python oracle `708 passed` if run (else state not re-run), headless smoke exit 0, xvfb screenshot PNG size, reachability test result (17 descriptors, 95 FR rows mapped), CI gates added, Linux export CI-gated with local export-template status disclosed (not run locally if templates absent), and the 4 autoloads registered (sim purity unchanged). Include commit range of Plan 2 on branch `godot-plan2` and evidence commands.
  - `README.md`: rewrite for the Godot game: what it is (Godot 4.8 rewrite, Plan 2 complete through phases 4–5, Python oracle retained until Plan 3), play instructions (`godot --path godot` or export binary; seed via `-- --seed 7`; controls: keyboard arrows/3 E S W, digits/bracket letters, ENTER/ESC/TAB/PgUp/PgDn, mouse click, gamepad; combat assign-then-ENTER/Redo; saves slots 0–4; `CRADLE_HOME`, config persistence, `CRADLE_DEBUG=1`), verify commands (headless suite, `tools/parity.py` with `GODOT`, Python `cradle-content-check` + pytest, `-- --smoke`, xvfb screenshot), build/export (Linux export presets + CI-gated build, Windows/macOS presets committed but not gated), asset provenance link `godot/assets/ASSETS.md`, docs links, version `0.3.0-dev`.
  - `docs/roadmap.md`: prepend a `## Godot 4 rewrite status` section before the original content noting the original Python roadmap is the historical oracle implementation roadmap (complete), and the Godot rewrite is planned/executed via spec + Plan 1 (engine parity, complete), Plan 2 (presentation/platform, complete), Plan 3 (Python removal, pending); leave the original roadmap body intact below.
  - `docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md`: §9 table: mark phases 4 and 5 ✅ with evidence pointers (Plan 2 tasks/commits, `docs/verification_audit.md`, CI gates, FR map); update the line "Phases 0–3 gates closed..." to "Phases 0–5 gates closed...; phase 6 remains future (Plan 3)". Do not mark phase 6.
  - `NEXT.md`: update TL;DR/next action and status sections to reflect Plan 2 complete on branch `godot-plan2` (PR pending operator action), next action = Plan 3 Python removal, and append Plan 2 deferred minors collected from task reviews; keep the historical Plan-1 details intact. Do not claim PR/merge/push.
  - **Closeout verification (run and record exact output):**
    1. Import + full Godot suite: `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import`, then `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot -s res://tests/harness/run_tests.gd 2>&1 | tee /tmp/opencode/plan2_full.log` → record files/passed/failures and assert `grep -c "SCRIPT ERROR" /tmp/opencode/plan2_full.log` is 0.
    2. `GODOT=/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 python3 tools/parity.py` (or repo `.venv` Python if available) → `PARITY OK` 13 scripts.
    3. Content check via Godot (`ContentLoad.check` tested) and, if a Python environment is available (`/home/daniel/projects/wrath/.worktrees/godot-parity/.venv/bin/python` or a system venv), `.venv/bin/python -m pytest -q` → `708 passed`; record whether Python was re-run or not.
    4. Headless smoke + xvfb screenshot smoke as in Task 17 (with `--import` first).
    5. `--filter test_fr_coverage`.
**Verify:** `/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import` (once per fresh worktree), `--filter test_fr_coverage`, then full suite + parity + smoke/screenshot exactly as listed above.

- [ ] **Step 1: Write the failing FR-coverage test and docs remap** — create `godot/tests/test_fr_coverage.gd`; run `--filter test_fr_coverage` and confirm it fails against the current Python-linked `docs/fr_coverage.md`; rewrite `docs/fr_coverage.md` with the exact Godot links above; rerun to green.

- [ ] **Step 2: Update verification audit, README, roadmap, spec §9, NEXT.md** — record measured results from the closeout verification commands below (never invent results); mark spec phases 4–5 ✅ only; keep phase 6 unmarked; append Plan 2 deferred minors to NEXT.md.

- [ ] **Step 3: Run closeout verification** — the five checks listed above; record exact counts/paths in `docs/verification_audit.md`; rerun `--filter test_fr_coverage` after docs edits.

- [ ] **Step 4: Commit**

```bash
git add godot/tests/test_fr_coverage.gd docs/fr_coverage.md docs/verification_audit.md README.md docs/roadmap.md docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md NEXT.md
git commit -m "Plan 2 T18: FR coverage remap, verification evidence, docs closeout"
```

---

## Self-review notes (author)

- **Spec coverage:** phases 4–5 map to tasks: autoloads (2,3,5,12), isometric `TileMapLayer` + terrain sets + entity views/factory + sprite registry (1,7,11), UI panels + `MenuController`/`InputMap` + six regions + outfitter paging + debrief/score + save/utilities/config screens (4,8,9,10,13), pacing/demo + `--smoke`/`--screenshot` (6,15), CC0 assets + `ASSETS.md` (1), Linux-first export presets + CI gates + screenshot/export/SCRIPT ERROR/timeout (17), docs/verification audit/roadmap/README/fr_coverage remap (18). Test audits relaxed to four autoloads with sim purity preserved (12). `ContentLoad.check()` anchor hardcode reconciled by ruling + audit-on-load (2). Plan-1 deferred minor helper duplication was not in Plan 2's scope (deferred to Plan 3/cleanup). `tribunal` phase key is mapped even though the sim currently resets to `post` after `tribunal.judge` — router test asserts every `SimTypes.PHASES` entry maps.
- **Type consistency:** `MenuController.consume(pending, projection)`, `Hud.setup(regs, palette, config_service, saves_service)` / `Hud.apply(projection, events, menu_controller, model, stock_rows)`, `PhaseRouter.scene_key(projection)`, `WorldModel.model(projection)`, `EntityFactory.spawn(entity, registry, palette)`, `SpriteRegistry.resolve(symbol_id, states)`, `Palette.rgb(token)`, `EventQueue.set_time_lag(value)` are used consistently across tasks 1–16. `MenuController` thaws menu descriptors to ints; `WorldModel` casts content floats; `DemoDriver` uses `engine.data["demo_script"]` (thawed).
- **Headless-run safeguards:** autoload identifiers are never referenced in tests/scenes (resolved via `/root/<Name>` strings only in `Main._ready`/`boot_services`), all scenes expose synchronous bind/apply/enter/exit methods, tests free every Node (services, scenes, emitters) and remove temp homes, and no placeholders/TODOs remain. Asset textures/fonts require `godot --headless --path godot --import` once per fresh worktree and a CI import step; `*.import` sidecars are committed, `.godot/` and `*.uid` are ignored.
- **Review resolutions (plan-reviewer round 1):** asset import pipeline (constraint + T1 + T17 CI); T9/T10 no longer consume T8 `UiStyle`; raw-content float thawing in MenuController/DemoDriver/WorldModel; HUD injects Config/Saves and builds SpriteRegistry; T16 reachability includes creation-flow seeds; `bad_args` text corrected; Main pacing/queue/EventQueue wiring + `set_time_lag`; HUD refresh on form typing/null tokens; smoke quit/screenshot async + full-rect layout; default rank `"middle"`; phase scene signal spec array + unique scene values; FieldNotes ERROR/STATE render + CombatView event wiring; integration command order legal; play_seed preserved after demo; service Node frees; minor cleanups (T1 tile copy/globs, T6 stop-first/fallback/error-stop, T7 site feature shapes/profession -1, T12 action table + mouse wheel, T9/T10 probe removal, T13 precedence, T18 path normalize).

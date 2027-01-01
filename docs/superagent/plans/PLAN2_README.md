<!-- Version: 0.3.0-dev | 2027-01-01 -->
# Plan 2 handoff — as-built engine surface

Plan 1 (28 tasks, engine parity) is merged on branch `godot-parity` through
`bb481f7` plus the T28 docs closeout. Spec §9 phases 0–3 gates are closed;
phases 4–6 (presentation/platform, Python removal) are untouched. Read the
spec (§4–§6, §9), `NEXT.md` and `docs/verification_audit.md` first.

## Sim facade — `godot/sim/engine.gd`

- `CradleEngine.build_engine(seed: int, home := "") -> CradleEngine` resolves
  `Paths` (explicit home > `CRADLE_HOME` > `user://`), loads/lints
  `godot/content/`, seeds `Rng`, builds the boot placeholder, wires real
  `SaveIO`-backed sinks, stamps `s["config_echo"]` (+ version `0.2.0`).
- `dispatch(cmd: Variant) -> Array` is the only mutation path: deep-clones `s`,
  checkpoints RNG, validates via `Commands.validate(cmd, phase)`, routes
  `VERBS[verb].handler` (`"module.function"`) to a core method or
  `call_director(module, handler, args)`, stamps events, updates `s["menu_id"]`
  from emitted `MENU` events, appends the bounded (512) event log, and on any
  error record rolls back and returns one `ERROR` event. Phase transitions are
  assigned inside the routed handlers (e.g. `session.new`,
  `session.quit_to_menu`, `leave_post`, `arrive`), not by `dispatch` itself.
  Malformed envelopes (non-dict) return `runtime_command_must_be_an_object`
  (param is `Variant`).
- Public surface: `s` (live state Dictionary — always read through `e.s`;
  rollback reassigns it), `rng`, `data` (registry tables; scripts as
  `<name>_scripts`), `rules` (first rules row), `items` (id-indexed union of
  items/tonics/folio_items/valuables), `regs` (raw loaded docs by path),
  `seed`, `event_log`, `current_verb`, `home`, sinks
  `save_sink`/`read_sink`/`backup_sink`/`restore_sink`/`erase_sink`; helpers
  `text(id)`, `lookup(name, id)`, `is_error(v)`, `data_from_regs(regs)`,
  `call_director(module, handler, args)`. Directors are scanned once from
  `res://sim/directors/*.gd` by `DIRECTOR_NAME`.
- No autoloads exist yet (`project.godot` has no `[autoload]`); Plan 2 adds
  `Content`, `Game`, `Saves`, `Config` per spec §4.3 wrapping this surface.

## Commands, directors, libraries

- `godot/sim/commands.gd`: 67 verbs, `VERBS[verb] = {phases, handler}`,
  `validate(cmd, phase) -> {} | DomainError record`. Routing: core 12
  (`session.new/continue/demo/save/quit_to_menu`, `util.backup/restore/
  new_game_erase`, `post.leave`, `cmb.config`, `menu.choose/return`);
  creation 5; roster 7 (incl. `post.inspect`); training 3; credit 2;
  outfitter 6 (`shop.*`, `post.use_item/distribute/trade`); quests 1
  (`post.debrief`); infirmary 1; feats 1; trail 5; sites 8; scripts 1
  (`site.choose`); encounters 5; combat 10 (nine verbs routed to
  `combat.assign` — `cmb.thrust/attack/slash/lunge/aim/feat/parry/fire/rank`
  — plus `cmb.redo`). Every verb is routed and live.
- `godot/sim/directors/` (14, each `const DIRECTOR_NAME` + `func handler(e,
  args := {}) -> Variant`):
  - creation: `roll_member`, `starter_six`, `begin_recruit`, `pick_strain`,
    `pick_profession`, `accept`, `reject`
  - roster: `list_members`, `add_to_expedition`, `drop`, `rename`, `purge`,
    `designate_automaton`, `inspect`
  - training: `train`, `train_skill`, `learn_feat`, `divide_xp`; static
    `xp_needed`, `cost_curve`, `cost`, `mp_growth`
  - credit: `withdraw`, `deposit`; static `apportion`, `treasury_within_cap`,
    `credit_within_cap`
  - outfitter: `open_stock`, `list_page`, `buy`, `sell`, `use_item`,
    `distribute`, `trade`, `give`; static `usable`, `kit_item`
  - infirmary: `stay`
  - trail: `step`, `camp_rest`, `perform`, `use_tonic`, `inspect`
  - encounters: `begin_set`, `begin_random`, `begin_ambush`, `fight`,
    `accept_surrender`, `parley`, `beg_mercy`, `flee`, `morale_check`
  - combat: `start`, `assign`, `redo`, `player_attack`, `foe_attack`,
    `run_round`, `foes_free_attacks`, `treasure`, `aftermath`; static `field`,
    `pos_mod`, `dice_string`, `asleep`
  - feats: `can_perform`, `options`, `perform`, `perform_combat`,
    `counter_passive`, `put_field`
  - sites: `enter`, `move`, `look`, `listen_continue`, `pick_lock`,
    `spot_trap`, `disarm`, `leave_trap`, `exit`
  - scripts: `gates`, `run_square`, `prompt`, `execute`, `remove_item`,
    `special_prompt`, `choose`, `broth`, `reveal_hermit`, `climax`
  - quests: `update_score`, `add_infamy`, `infamy_tier`, `filmon_consult`,
    `debrief`, `end_game`
  - tribunal: `judge`; static `return_probability`
- Sim libraries: `body.gd`, `timekeep.gd`, `persistence.gd`, `support.gd`,
  `state.gd`, `py_compat.gd`, `mt19937.gd`, `rng.gd`, `py_json.gd`,
  `events.gd`, `errors.gd`, `types.gd`. Errors are records
  (`{__err__: DomainError|ContentError|SaveError|InvariantBreach, ...}`), no
  exceptions.

## Harness, CLI, parity

- `godot/tests/harness/journey.gd`: `Journey.new(home, seed := 7)` (`j.e`),
  `do(verb, args, actor, allow_error)`, `muster()`, `settle(max_rounds)`,
  `path(destination, avoid)`, `walk(destination, avoid)`.
- `godot/tests/harness/run_tests.gd`: custom headless runner, no addons.
  `Godot_v4.8-stable_linux.x86_64 --headless --path godot -s
  res://tests/harness/run_tests.gd -- --filter <substr>`; discovers
  `res://tests/**/test_*.gd`. Current suite: 28 files, 257 passed.
- `godot/tools/sim_cli.gd`: static `parse_script(path)`,
  `execute(args) -> {exit_code, stdout, stderr}`; process flags `--seed`,
  `--hash`, `--dump-events`, `--home` (`-s res://tools/sim_cli.gd -- ...`).
- `tools/parity.py`: line-diffs Python oracle vs Godot `--dump-events` over
  `golden/parity/*.txt` (13 scripts, 13..26 except 17); Godot binary from
  `$GODOT` (executable file), PATH or repo root. `tools/gen_verb_fixture.py`
  generates `godot/tests/fixtures/verb_table.json` from the Python oracle.

## Content, presentation extension points, platform

- `godot/content/` (48 JSON files) is the single canonical pack:
  `registries/` (13), `world/` root (5: 4 maps + `encounters_tables.json`),
  `world/sites/siteNN.json` (11), `world/scripts/siteNN.json` (11), `text/`
  (5), `presentation/` (3).
  `ContentLoad.load_all(content_dir)` loads in the explicit five-group order
  `registries` → `world` → `scripts` → `text` → `presentation`, path-sorted
  within each group (`world/scripts/**` files sort in the `scripts` group
  right after `world`). Keys are relative paths from `content_dir`; scripts
  keys keep the `world/scripts/` prefix (e.g. `world/scripts/site01.json`).
  Sim never reads `presentation/`.
- Extension points for Plan 2: `presentation/symbols.json` (112 rows, ids
  256–402, `id/name/glyph/fg/bg/states`; add `sprite`/`tint` columns per spec
  §6.1, keep glyph/state variants); `presentation/menus.json` (17 menus +
  `regions` rect map; rows `id/title/region/options[{key,label,verb,args}]` —
  every option must emit its existing command dict); `presentation/
  demo_script.json` (seed + 21 ordered `{id,verb,args}` commands for replay
  through normal dispatch with in-memory sinks).
- Platform: `contentload.gd` (`load_all`, `lint_strings`, `check`),
  `contentaudit.gd` (`ContentAudit.audit(regs) -> Array[String]`), `paths.gd`
  (`resolve_paths` honors `CRADLE_HOME`; config fields `window_scale`,
  `time_lag`, `sound`, `debug`; `remove_tree`; `json_dumps_indent2`),
  `saveio.gd` (`write_slot/read_slot/list_slots/backup_member/restore_member/
  erase_all`, atomic writes, traversal/symlink guards), `Persistence`
  (`snapshot(s, rng)`, `validate(doc, regs)`, `restore(doc)`, `site_snapshot`,
  `site_restore`, `validate_member`). Save schema version 1; Python saves load
  (tested). Engine `home`/sinks are the integration points for Plan 2's
  `Saves`/`Config` autoloads.

## Test standards and known caveats

- Policy: Doc 2 §12a dispatch-only setup, no GameState injection, fresh
  isolated home + seed 7. Internal scenes without a verb use documented
  `e.call_director` contracts or pure helpers. `golden/hashes.json` and
  fixtures are fixed oracle truth — never regenerate to pass.
- `test_audits.gd`: event-payload audit (String/int/bool/Array/Dictionary;
  floats/null/non-String keys/astral banned; content BMP whitelist U+2014,
  U+2026, U+2212), sim-purity scan over `res://sim/**` incl. directors
  (forbidden Node/tree/Input/Time/OS tokens, raw int `/`), verb fixture
  equality, and **asserts `project.godot` has no `[autoload]`** — Plan 2 must
  relax this to the four intended autoloads while keeping sim purity.
  (`engine.gd` preloads `platform/contentload.gd`; existing boundary.)
- `ContentLoad.check()` in `contentload.gd` hardcodes the anchor-suite count
  (`1 if registries/rules.json exists`; Python's `ANCHOR_CHECKS` is empty
  today) and does not call `ContentAudit.audit`; `contentaudit.gd` is
  parity-locked (`COUNTS`, anchors, verb table). Decide whether the `Content`
  autoload runs `ContentAudit.audit` in dev/test and reconcile the hardcode.
- Test runner blind spot: runtime errors inside test methods do not fail the
  run (`passed` counts executed methods; only a `SCRIPT ERROR` line shows),
  and `.github/workflows/verify.yml` `godot-verify` checks only exit code and
  has no `timeout-minutes:`. Add a CI `SCRIPT ERROR` grep guard + timeout.
- Helper duplication across directors (`_is_error`, `_safe_eq`, `_py_truthy`,
  `_py_str`, `_bad_args`, `_missing_args`) — consider `PyCompat`/`Support`
  cleanup. `sim_cli` default summary uses `json_dumps_indent2`
  (`ensure_ascii=False`) vs Python's `ensure_ascii=True` (parity uses
  `--dump-events`, unaffected). Full deferred-minors ledger: `NEXT.md` §6.
- Python oracle (`src/`, `tests/`, `tools/build_*`, 3-OS `verify` job) stays
  present and green through Plan 2; removed in Plan 3. `tools/parity.py` and
  the golden gate stay in CI through Plan 2, retired with the oracle in
  Plan 3. Plan 2 guidance (spec §6–§7, NEXT §8): isometric `TileMapLayer`
  world, entity views + sprite registry, redesigned UI + `MenuController`/
  `InputMap`, pacing/demo, `--smoke`/`--screenshot` via `OS.get_cmdline_args`
  (xvfb-run for screenshot CI), pick a CC0 asset pack (Kenney candidate) and
  document it in `godot/assets/ASSETS.md`, Linux-first export presets (Linux
  CI-gated).

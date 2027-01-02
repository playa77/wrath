<!-- Version: 0.3.0 | 2027-01-01 -->
# The Cradle Plateau: The Wrath of Doctor Voss

A deterministic, isometric expedition CRPG rebuilt in **Godot 4.8** (GDScript)
with a bit-exact port of the original engine. Explore the Plateau, recruit a
six-member expedition, manage credit and equipment, visit eleven sites, and
follow Filmon's investigation to either ending. Play continues after the ending
rewards.

Version **0.3.0**: the Godot 4.8 rewrite is complete through spec phase 6.
The repository is the Godot game, its content pack, golden replay scripts and
documentation; the original Python 3.12 + tcod parity oracle and its tooling
were removed in Plan 3.

## Play

Run from the repository root with Godot 4.8:

```sh
Godot_v4.8-stable_linux.x86_64 --path godot
```

(or `godot --path godot` if your binary is named `godot`). On a fresh checkout
run the asset import once:

```sh
Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
```

An exported Linux binary (`./build/linux/cradle.x86_64`) plays the same way.
Choose the world seed by passing `-- --seed N` after the Godot arguments
(default 7):

```sh
Godot_v4.8-stable_linux.x86_64 --path godot -- --seed 7
```

Start at Terminus, open the Explorers' Club chapter, and add members 1–6 to
your expedition. The starter roster is supplied; it is not automatically
mustered. Withdraw member credit at the counter before shopping. Equip carried
gear through Use Item. Read folios at posts, and distribute found items before
using them.

### Controls

- **Move:** arrow keys or numpad 8/6/2/4; alternate diamond 3/E/S/W; gamepad
  D-pad or left stick.
- **Menus and forms:** the shown digit or bracket letter picks an option; ENTER
  accepts a form or continues; ESC leaves where Leave is offered; TAB/PgUp/PgDn
  page long menus (mouse wheel and LB/RB also page); BACKSPACE edits form text;
  mouse clicks work on buttons and options.
- **Combat:** assign every living member, then ENTER executes the round; Redo
  clears the assignments first.
- **Gamepad:** A accepts, B cancels, D-pad/left stick moves, LB/RB page.

### Saves, configuration and environment

Manual saves are post-only (slots 1–4); slot 0 is the autosave. Continue
resumes at the recorded post. Utilities export/import members and erase active
slots only with explicit confirmation. Configuration and the functional silent
sound toggle persist in `config.json`. Set `CRADLE_HOME` to choose the local
storage directory (otherwise Godot's `user://` directory is used);
`CRADLE_DEBUG=1` overrides the config's debug flag for invariant checks.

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

## Build and export

`godot/export_presets.cfg` commits three Godot 4.8 export presets. Linux
export and the packaged smoke run in the `godot-verify` CI job.

- **Linux** (preset 0, runnable) — built and smoke-tested in the `godot-verify`
  CI job:

  ```sh
  Godot_v4.8-stable_linux.x86_64 --headless --path godot \
    --export-release "Linux" "$PWD/build/linux/cradle.x86_64"
  ./build/linux/cradle.x86_64 --headless -- --smoke --seed 7
  ```

  This requires the Godot 4.8 export templates (installed by CI); templates are
  not required for development or the headless test suite.
- **Windows Desktop** (preset 1) and **macOS** (preset 2) — presets committed,
  not CI-gated yet (ADR-P9).

## Assets, docs and version

- CC0 asset provenance and coverage mapping: [godot/assets/ASSETS.md](godot/assets/ASSETS.md)
- Design specification: [docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md](docs/superagent/specs/2026-12-31-godot-4-rewrite-design.md)
- Plan 3 (Python removal): [docs/superagent/plans/2027-01-01-godot-rewrite-python-removal.md](docs/superagent/plans/2027-01-01-godot-rewrite-python-removal.md)
- Plan 2 (presentation & platform, historical): [docs/superagent/plans/2027-01-01-godot-rewrite-presentation-platform.md](docs/superagent/plans/2027-01-01-godot-rewrite-presentation-platform.md)
- FR traceability map: [docs/fr_coverage.md](docs/fr_coverage.md)
- Verification audit (measured evidence): [docs/verification_audit.md](docs/verification_audit.md)
- Implementation roadmap: [docs/roadmap.md](docs/roadmap.md)
- Source-contradiction resolutions: [docs/implementation_decisions.md](docs/implementation_decisions.md)

Version 0.3.0 is the Godot game release; no v1.0.0 release tag is claimed.

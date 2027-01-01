# Version: 0.2.0 | 2026-12-31
"""Generate the Python VERBS oracle fixture for the GDScript port (Task 27).

Imports cradle.engine.commands.VERBS — the spec §6.1 closed vocabulary with
the FR-MAG-001 (trail.perform/trail.use_tonic -> trail+site) and FR-QST-019
(shop.* -> post+site) amendments already applied — and writes every verb to
its sorted phase list. The fixture is oracle truth: if the Godot table
disagrees, the port is wrong; never hand-edit the fixture.

Usage (repo venv; CPython 3.12 — never the system 3.14):
    .venv/bin/python tools/gen_verb_fixture.py
"""

import json
from pathlib import Path

from cradle.engine.commands import VERBS

OUT_PATH = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "verb_table.json"


def main() -> None:
    table = {
        verb: sorted(phases) for verb, (phases, _handler) in VERBS.items()
    }
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(
        json.dumps(table, sort_keys=True, indent=2) + "\n", encoding="utf-8"
    )
    print(f"wrote {OUT_PATH}: {len(table)} verbs")


if __name__ == "__main__":
    main()

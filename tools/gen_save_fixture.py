# Version: 0.2.0 | 2026-12-31
"""Generate the Python-oracle save fixture for the Godot port (Task 11).

Runs a short journey through the production commands in the pinned CPython
3.12 venv: build_engine(seed=7, home=tmp) -> session.new -> chr.add members
1..6 (muster) -> session.save slot 1. The resulting slot1.json is copied
verbatim to godot/tests/fixtures/python_save.json; it is oracle truth, never
hand-edited.

Usage (repo venv — cradle is installed editable):
    .venv/bin/python tools/gen_save_fixture.py
"""

import shutil
import tempfile
from pathlib import Path

from cradle.main import build_engine


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        home = Path(tmp)
        engine, _paths, _cfg = build_engine(seed=7, home=home)

        def do(verb: str, **args):
            result = engine.dispatch(
                {"verb": verb, "actor": None, "args": dict(args)}
            )
            errors = [e for e in result if e["kind"] == "ERROR"]
            if errors:
                raise SystemExit(f"{verb} failed: {errors}")
            return result

        do("session.new")
        for mid in range(1, 7):
            do("chr.add", member=mid)
        do("session.save", slot=1)
        src = home / "saves" / "slot1.json"
        dest = (
            Path(__file__).resolve().parents[1]
            / "godot"
            / "tests"
            / "fixtures"
            / "python_save.json"
        )
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)
        print(f"wrote {dest} ({dest.stat().st_size} bytes)")


if __name__ == "__main__":
    main()

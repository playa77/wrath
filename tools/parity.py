# Version: 0.2.0 | 2026-12-31
"""Cross-engine event-stream parity driver (Task 12).

For each golden/parity/*.txt script (sorted), replays it through the Python
oracle and the Godot sim_cli with seed 7 and an isolated temporary home each,
then compares the canonical event-stream dumps line by line. The Python side
replicates simcli.run_script's dispatch loop (same SAVE_WRITTEN payload
blanking and canonical json.dumps) because the Python CLI has no --dump-events.

Usage (repo venv):
    .venv/bin/python tools/parity.py
Godot binary resolution: $GODOT, else Godot_v4.8-stable_linux.x86_64 on PATH,
else ./Godot_v4.8-stable_linux.x86_64 in the repo root.
"""

from __future__ import annotations

import difflib
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from cradle.main import build_engine
from cradle.simcli import parse_script

ROOT = Path(__file__).resolve().parents[1]
GODOT_NAME = "Godot_v4.8-stable_linux.x86_64"


def event_hash(stream: list[dict]) -> str:
    return hashlib.sha256(
        json.dumps(stream, sort_keys=True, separators=(",", ":")).encode()
    ).hexdigest()


def event_dump(stream: list[dict]) -> list[str]:
    lines = [
        json.dumps(event, sort_keys=True, separators=(",", ":")) for event in stream
    ]
    lines.append(f"REPLAY_HASH {event_hash(stream)}")
    return lines


def python_dump(script: Path) -> list[str]:
    with tempfile.TemporaryDirectory(prefix="cradle-parity-py-") as home:
        engine, _paths, _cfg = build_engine(seed=7, home=Path(home))
        stream: list[dict] = []
        for lineno, cmd in parse_script(script):
            result = engine.dispatch(cmd)
            if any(ev["kind"] == "ERROR" for ev in result):
                raise ValueError(f"{script}:{lineno}: {result}")
            # simcli.py:41-45: host-specific SAVE_WRITTEN payloads are blanked.
            stream.extend(
                {**ev, "data": {} if ev["kind"] == "SAVE_WRITTEN" else ev["data"]}
                for ev in result
            )
        return event_dump(stream)


def godot_dump(script: Path, godot: str) -> list[str]:
    with tempfile.TemporaryDirectory(prefix="cradle-parity-gd-") as home:
        cmd = [
            godot,
            "--headless",
            "--no-header",
            "--path",
            str(ROOT / "godot"),
            "-s",
            "res://tools/sim_cli.gd",
            "--",
            str(script),
            "--seed",
            "7",
            "--dump-events",
            "--home",
            home,
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout).strip()
            raise RuntimeError(
                f"godot sim_cli exited {proc.returncode} for {script}: {detail}"
            )
        return proc.stdout.splitlines()


def diff_lines(rel: str, expected: list[str], actual: list[str]) -> list[str]:
    return list(
        difflib.unified_diff(
            expected,
            actual,
            fromfile=f"python {rel}",
            tofile=f"godot {rel}",
            lineterm="",
        )
    )


def find_godot() -> str:
    env = os.environ.get("GODOT")
    if env:
        if not (os.path.isfile(env) and os.access(env, os.X_OK)):
            raise SystemExit(f"GODOT={env} is not an executable file")
        return env
    which = shutil.which(GODOT_NAME)
    if which:
        return which
    local = ROOT / GODOT_NAME
    if local.is_file() and os.access(local, os.X_OK):
        return str(local)
    raise SystemExit(
        f"Godot binary not found: set GODOT, add {GODOT_NAME} to PATH, "
        f"or place it at {local}"
    )


def main() -> int:
    scripts = sorted((ROOT / "golden" / "parity").glob("*.txt"))
    if not scripts:
        print("no parity scripts yet")
        return 0
    try:
        godot = find_godot()
    except SystemExit as exc:
        print(exc, file=sys.stderr)
        return 1
    failed = False
    for script in scripts:
        rel = script.relative_to(ROOT).as_posix()
        try:
            expected = python_dump(script)
        except Exception as exc:
            print(f"PARITY FAIL {rel}: Python oracle error: {exc}")
            failed = True
            continue
        try:
            actual = godot_dump(script, godot)
        except Exception as exc:
            print(f"PARITY FAIL {rel}: Godot error: {exc}")
            failed = True
            continue
        if expected == actual:
            print(f"PARITY OK {rel}")
            continue
        failed = True
        diff = diff_lines(rel, expected, actual)
        print(f"PARITY FAIL {rel}")
        print("\n".join(diff))
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())

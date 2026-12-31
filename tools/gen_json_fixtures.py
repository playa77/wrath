# Version: 0.2.0 | 2026-12-31
"""Generate CPython-truth parity fixtures for the PyJson serializer tests.

Every expected value is computed by CPython 3.12's own ``json.dumps`` /
``hashlib`` — the fixture is the oracle. If a Godot test disagrees with it,
the serializer is wrong; never edit the fixture to match the serializer.

Payload rules (enforced by _validate, binding on future edits):
- Numbers are ints only with magnitude <= 2**53, and dict keys are str only.
  Godot's JSON parser types every number as float, so test_py_json.gd
  denormalizes parsed floats back to ints — exact only for int-only
  payloads. Floats are banned from the canonical domain anyway (PyJson.dumps
  push_errors on them).
- No astral (non-BMP) characters: PyJson passes those through raw while
  CPython emits surrogate pairs, so they can never be parity payloads.

Usage (CPython 3.12 only — the parity target):
    .venv/bin/python tools/gen_json_fixtures.py
"""

import hashlib
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = REPO_ROOT / "godot" / "tests" / "fixtures" / "json_canon.json"

# 2**53: exact in both int64 and IEEE double, so the JSON round-trip through
# Godot's float-typed parser loses nothing.
BIG = 9007199254740992


def py_dumps(value):
    """The canonical form under test: sorted keys, compact separators."""
    return json.dumps(value, sort_keys=True, separators=(",", ":"))


def sha256_hex(text):
    return hashlib.sha256(text.encode()).hexdigest()


# Insertion order is deliberately unsorted in every dict below: sort_keys
# must do the work, and the unsorted order survives the JSON round-trip into
# GDScript Dictionaries, keeping the serializer's own key sorting under test.
CASES = [
    {"name": "empty_dict", "payload": {}},
    {"name": "empty_list", "payload": []},
    {"name": "empty_string", "payload": ""},
    {"name": "bare_int", "payload": 7},
    {"name": "bare_negative_int", "payload": -5},
    {"name": "bare_bool_true", "payload": True},
    {"name": "bare_bool_false", "payload": False},
    {"name": "bare_null", "payload": None},
    {"name": "bare_string", "payload": "hi"},
    {
        "name": "sort_order_stress",
        "payload": {
            "zulu": 1,
            "Alpha": 2,
            "Zebra": 3,
            "a": 4,
            "aa": 5,
            "a b": 6,
            "a\nb": 7,
            "a\u0001c": 8,
            "nested": {"yankee": [1, 2], "bravo": {"z": 0, "a": -1, "m": 2}},
        },
    },
    {
        "name": "ints",
        "payload": {
            "zero": 0,
            "one": 1,
            "neg": -5,
            "i32_max": 2147483647,
            "i32_min": -2147483648,
            "big": BIG,
            "neg_big": -BIG,
        },
    },
    {
        "name": "bare_ints_list",
        "payload": [0, 1, -5, 2147483647, -2147483648, BIG, -BIG],
    },
    {
        "name": "bools",
        "payload": {"yes": True, "no": False, "list": [True, False, True]},
    },
    {
        "name": "nulls",
        "payload": {"a": None, "b": [None, 1, None], "c": {"d": None}},
    },
    {
        "name": "lists_of_dicts",
        "payload": [
            {"id": 2, "tag": "beta"},
            {"id": 1, "tag": "alpha"},
            {"id": 3, "tag": "gamma", "extra": None},
        ],
    },
    {
        "name": "quote_backslash_newline_tab",
        "payload": 'a"b\\c\nd\te',
    },
    {"name": "consecutive_quotes", "payload": '"""'},
    {"name": "consecutive_backslashes", "payload": "\\\\\\"},
    {"name": "consecutive_newlines_tabs", "payload": "\n\n\n\t\t"},
    {
        "name": "control_chars",
        # \r \b \f take Python's short escapes; 0x01, 0x1f take \u00xx.
        # (0x00 is untestable here: Godot's JSON parser replaces a decoded
        # NUL with U+FFFD, so it cannot survive the fixture transport. The
        # \u00xx code path stays covered by 0x01 and 0x1f.)
        "payload": "\x01\x1f\r\b\f",
    },
    {
        "name": "del_not_escaped",
        # 0x7f is ASCII and >= 0x20, so CPython passes it through unescaped.
        "payload": "a\x7fb",
    },
    {
        "name": "non_ascii_bmp",
        # Outside the audited ASCII domain but in the PyJson interface: chars
        # >= 0x80 escape as \uxxxx. One case pins the behavior.
        "payload": "caf\u00e9",
    },
    {
        "name": "mixed_escapes",
        "payload": {
            "desc": 'He said "hi"\\bye\n\tthen left',
            "values": [1, True, None, -5, BIG],
            "inner": {"b": ["\t", "\n"], "a": 2},
        },
    },
]

# Synthetic phase-1 event stream: real Event vocabulary from
# src/cradle/engine/events.py ({kind, tick, data}), kinds deliberately mixed,
# keys inserted unsorted, data nested, one ERROR and one SAVE_WRITTEN whose
# data carries a path string (simcli.py zeroes that payload when hashing the
# canonical log, but the serializer must handle it regardless).
STREAM = [
    {"tick": 0, "data": {"txt_id": "intro_1", "fmt": {"name": "Voss"}}, "kind": "MSG"},
    {
        "data": {
            "treasury": 65000,
            "labor": -5,
            "sites": {"z": [1, 2], "a": []},
        },
        "tick": 1,
        "kind": "STATE",
    },
    {
        "kind": "COMBAT",
        "tick": 2,
        "data": {
            "round": 1,
            "hits": [True, False, True],
            "log": 'crit "left"\nmiss\t\\ok',
            "seed": BIG,
        },
    },
    {
        "tick": 3,
        "data": {"verb": "recruit", "reason": 'bad seed "42"\\retry\n'},
        "kind": "ERROR",
    },
    {"data": {"path": "saves/world_42.json"}, "kind": "SAVE_WRITTEN", "tick": 4},
]


def _validate(value, where):
    """Enforce the payload rules from the module docstring."""
    if value is None or isinstance(value, bool):
        return
    if isinstance(value, int):
        if abs(value) > BIG:
            raise ValueError(
                f"{where}: int {value} exceeds 2**53 and would not survive"
                " the JSON float round-trip into Godot"
            )
        return
    if isinstance(value, str):
        if any(ord(ch) > 0xFFFF for ch in value):
            raise ValueError(f"{where}: astral characters can never be parity payloads")
        return
    if isinstance(value, list):
        for i, item in enumerate(value):
            _validate(item, f"{where}[{i}]")
        return
    if isinstance(value, dict):
        for key, item in value.items():
            if not isinstance(key, str):
                raise ValueError(
                    f"{where}: dict keys must be str, got {type(key).__name__}"
                )
            _validate(item, f"{where}[{key!r}]")
        return
    raise ValueError(f"{where}: unsupported payload type {type(value).__name__}")


def build_fixture():
    cases = []
    for case in CASES:
        _validate(case["payload"], f"case {case['name']!r}")
        expect = py_dumps(case["payload"])
        cases.append(
            {
                "name": case["name"],
                "payload": case["payload"],
                "expect": expect,
                "expect_sha256": sha256_hex(expect),
            }
        )
    _validate(STREAM, "stream_case")
    stream_dumps = py_dumps(STREAM)
    return {
        "cases": cases,
        "stream_case": {
            "stream": STREAM,
            "expect_dumps": stream_dumps,
            "expect_hash": sha256_hex(stream_dumps),
        },
    }


def main():
    if sys.version_info[:2] != (3, 12):
        raise SystemExit(
            "parity target is CPython 3.12; refusing to run under"
            f" {sys.version.split()[0]}"
        )
    fixture = build_fixture()
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    # No sort_keys on purpose here: preserving the deliberately unsorted
    # insertion order keeps the serializer's key sorting under test.
    OUT_PATH.write_text(json.dumps(fixture, indent=2) + "\n", encoding="utf-8")

    # Re-read what was written and re-verify every expectation against
    # CPython, so a broken write can never masquerade as truth.
    reread = json.loads(OUT_PATH.read_text(encoding="utf-8"))
    checks = 0
    for case in reread["cases"]:
        if py_dumps(case["payload"]) != case["expect"]:
            raise AssertionError(f"case {case['name']!r}: expect not reproducible")
        if sha256_hex(case["expect"]) != case["expect_sha256"]:
            raise AssertionError(f"case {case['name']!r}: sha256 not reproducible")
        checks += 2
    stream_case = reread["stream_case"]
    if py_dumps(stream_case["stream"]) != stream_case["expect_dumps"]:
        raise AssertionError("stream_case: expect_dumps not reproducible")
    if sha256_hex(stream_case["expect_dumps"]) != stream_case["expect_hash"]:
        raise AssertionError("stream_case: expect_hash not reproducible")
    checks += 2
    print(
        f"wrote {OUT_PATH.relative_to(REPO_ROOT)}: {len(reread['cases'])} cases"
        f" + stream case, {checks} expectations re-verified under"
        f" {sys.version.split()[0]}"
    )


if __name__ == "__main__":
    main()

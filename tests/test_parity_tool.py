# Version: 0.2.0 | 2026-12-31
"""Tests for the cross-engine parity driver (tools/parity.py).

Pure Python + monkeypatch, cross-platform: no Godot binary or real engine
replay is required (except where a monkeypatched fake stands in for them).
"""

import hashlib
import json
from pathlib import Path
from types import SimpleNamespace

import pytest

from tools import parity


def _out(capsys):
    return capsys.readouterr().out.replace("\r\n", "\n")


def test_event_hash_and_dump_are_canonical():
    events = [
        {"kind": "STATE", "tick": 1, "data": {"b": 2, "a": 1}},
        {"kind": "MENU", "tick": 2, "data": {"ok": True}},
    ]
    canonical = json.dumps(events, sort_keys=True, separators=(",", ":")).encode()
    assert parity.event_hash(events) == hashlib.sha256(canonical).hexdigest()
    assert parity.event_hash([]) == hashlib.sha256(b"[]").hexdigest()
    assert parity.event_dump(events) == [
        '{"data":{"a":1,"b":2},"kind":"STATE","tick":1}',
        '{"data":{"ok":true},"kind":"MENU","tick":2}',
        f"REPLAY_HASH {parity.event_hash(events)}",
    ]


def test_diff_lines_unified_diff_and_empty_on_match():
    assert parity.diff_lines("golden/parity/a.txt", ["x", "y"], ["x", "y"]) == []
    lines = parity.diff_lines("golden/parity/a.txt", ["a", "b"], ["a", "c"])
    assert lines[0] == "--- python golden/parity/a.txt"
    assert lines[1] == "+++ godot golden/parity/a.txt"
    assert any(line.startswith("@@") for line in lines)
    assert "-b" in lines
    assert "+c" in lines


def test_find_godot_env(monkeypatch, tmp_path):
    fake = tmp_path / "godot"
    fake.write_text("#!/bin/sh\n", encoding="utf-8")
    monkeypatch.setenv("GODOT", str(fake))
    monkeypatch.setattr(parity.os, "access", lambda path, mode: True)
    assert parity.find_godot() == str(fake)


def test_find_godot_env_missing(monkeypatch, tmp_path):
    monkeypatch.setenv("GODOT", str(tmp_path / "absent"))
    with pytest.raises(SystemExit, match="not an executable file"):
        parity.find_godot()


def test_find_godot_path_and_repo_fallback(monkeypatch, tmp_path):
    monkeypatch.delenv("GODOT", raising=False)
    monkeypatch.setattr(parity.shutil, "which", lambda name: "/fake/bin/" + name)
    assert parity.find_godot() == "/fake/bin/" + parity.GODOT_NAME
    monkeypatch.setattr(parity.shutil, "which", lambda name: None)
    monkeypatch.setattr(parity, "ROOT", tmp_path)
    local = tmp_path / parity.GODOT_NAME
    local.write_text("", encoding="utf-8")
    monkeypatch.setattr(parity.os, "access", lambda path, mode: True)
    assert parity.find_godot() == str(local)
    local.unlink()
    monkeypatch.setattr(parity.os, "access", lambda path, mode: False)
    with pytest.raises(SystemExit, match="Godot binary not found"):
        parity.find_godot()


def test_main_no_scripts_prints_and_skips_godot(monkeypatch, tmp_path, capsys):
    (tmp_path / "golden" / "parity").mkdir(parents=True)
    (tmp_path / "golden" / "parity" / ".gitkeep").write_text("", encoding="utf-8")
    monkeypatch.setattr(parity, "ROOT", tmp_path)
    monkeypatch.setattr(
        parity, "find_godot", lambda: pytest.fail("must not resolve godot")
    )
    assert parity.main() == 0
    assert _out(capsys) == "no parity scripts yet\n"


def test_main_reports_parity_ok_sorted(monkeypatch, tmp_path, capsys):
    scripts = tmp_path / "golden" / "parity"
    scripts.mkdir(parents=True)
    (scripts / "20_b.txt").write_text("b\n", encoding="utf-8")
    (scripts / "10_a.txt").write_text("a\n", encoding="utf-8")
    calls = []

    def fake_python_dump(script):
        return [f"python:{script.name}"]

    def fake_godot_dump(script, godot):
        calls.append((script.name, godot))
        return [f"python:{script.name}"]

    monkeypatch.setattr(parity, "ROOT", tmp_path)
    monkeypatch.setattr(parity, "find_godot", lambda: "godot-bin")
    monkeypatch.setattr(parity, "python_dump", fake_python_dump)
    monkeypatch.setattr(parity, "godot_dump", fake_godot_dump)
    assert parity.main() == 0
    assert _out(capsys) == (
        "PARITY OK golden/parity/10_a.txt\n"
        "PARITY OK golden/parity/20_b.txt\n"
    )
    assert calls == [("10_a.txt", "godot-bin"), ("20_b.txt", "godot-bin")]


def test_main_mismatch_prints_unified_diff(monkeypatch, tmp_path, capsys):
    scripts = tmp_path / "golden" / "parity"
    scripts.mkdir(parents=True)
    script = scripts / "10_a.txt"
    script.write_text("a\n", encoding="utf-8")
    monkeypatch.setattr(parity, "ROOT", tmp_path)
    monkeypatch.setattr(parity, "find_godot", lambda: "godot-bin")
    monkeypatch.setattr(parity, "python_dump", lambda s: ["same", "py-only"])
    monkeypatch.setattr(parity, "godot_dump", lambda s, g: ["same", "gd-only"])
    assert parity.main() == 1
    out = _out(capsys)
    assert out.startswith("PARITY FAIL golden/parity/10_a.txt\n")
    assert "--- python golden/parity/10_a.txt\n" in out
    assert "+++ godot golden/parity/10_a.txt\n" in out
    assert "-py-only\n" in out
    assert "+gd-only\n" in out


def test_main_python_error_reports_without_godot(monkeypatch, tmp_path, capsys):
    scripts = tmp_path / "golden" / "parity"
    scripts.mkdir(parents=True)
    (scripts / "10_a.txt").write_text("a\n", encoding="utf-8")
    monkeypatch.setattr(parity, "ROOT", tmp_path)
    monkeypatch.setattr(parity, "find_godot", lambda: "godot-bin")

    def boom(script):
        raise ValueError("oracle exploded")

    monkeypatch.setattr(parity, "python_dump", boom)
    monkeypatch.setattr(
        parity,
        "godot_dump",
        lambda s, g: pytest.fail("godot must not run after python error"),
    )
    assert parity.main() == 1
    assert _out(capsys) == (
        "PARITY FAIL golden/parity/10_a.txt: Python oracle error: oracle exploded\n"
    )


def test_main_godot_error_reports(monkeypatch, tmp_path, capsys):
    scripts = tmp_path / "golden" / "parity"
    scripts.mkdir(parents=True)
    (scripts / "10_a.txt").write_text("a\n", encoding="utf-8")
    monkeypatch.setattr(parity, "ROOT", tmp_path)
    monkeypatch.setattr(parity, "find_godot", lambda: "godot-bin")
    monkeypatch.setattr(parity, "python_dump", lambda s: ["x"])

    def boom(script, godot):
        raise RuntimeError("godot crashed")

    monkeypatch.setattr(parity, "godot_dump", boom)
    assert parity.main() == 1
    assert _out(capsys) == (
        "PARITY FAIL golden/parity/10_a.txt: Godot error: godot crashed\n"
    )


def test_python_dump_blanks_save_written_and_hashes(monkeypatch, tmp_path):
    seen = {}

    class FakeEngine:
        def dispatch(self, cmd):
            seen["cmd"] = cmd
            return [
                {"kind": "SAVE_WRITTEN", "tick": 1, "data": {"path": "/host/x.json"}},
                {"kind": "STATE", "tick": 1, "data": {"x": 1}},
            ]

    def fake_build_engine(seed=0, home=None):
        seen["seed"] = seed
        seen["home"] = home
        return FakeEngine(), None, None

    monkeypatch.setattr(parity, "build_engine", fake_build_engine)
    monkeypatch.setattr(
        parity,
        "parse_script",
        lambda path: [(1, {"verb": "util.backup", "actor": None, "args": {}})],
    )
    lines = parity.python_dump(tmp_path / "s.txt")
    assert seen["seed"] == 7
    assert isinstance(seen["home"], Path)
    assert seen["cmd"]["verb"] == "util.backup"
    expected_stream = [
        {"kind": "SAVE_WRITTEN", "tick": 1, "data": {}},
        {"kind": "STATE", "tick": 1, "data": {"x": 1}},
    ]
    assert lines == parity.event_dump(expected_stream)


def test_python_dump_raises_on_dispatch_error(monkeypatch, tmp_path):
    class FakeEngine:
        def dispatch(self, cmd):
            return [{"kind": "ERROR", "tick": 0, "data": {"reason": "bad"}}]

    monkeypatch.setattr(
        parity, "build_engine", lambda seed=0, home=None: (FakeEngine(), None, None)
    )
    monkeypatch.setattr(
        parity, "parse_script", lambda path: [(2, {"verb": "menu.choose"})]
    )
    with pytest.raises(ValueError, match=r"s\.txt:2:"):
        parity.python_dump(tmp_path / "s.txt")


def test_godot_dump_invokes_sim_cli(monkeypatch, tmp_path):
    captured = {}

    def fake_run(cmd, capture_output, text):
        captured["cmd"] = cmd
        captured["kwargs"] = {"capture_output": capture_output, "text": text}
        captured["home_is_dir"] = Path(cmd[-1]).is_dir()
        return SimpleNamespace(returncode=0, stdout="line1\nline2\n", stderr="")

    monkeypatch.setattr(parity.subprocess, "run", fake_run)
    script = tmp_path / "s.txt"
    script.write_text("", encoding="utf-8")
    assert parity.godot_dump(script, "/fake/godot") == ["line1", "line2"]
    cmd = captured["cmd"]
    assert cmd[:7] == [
        "/fake/godot",
        "--headless",
        "--no-header",
        "--path",
        str(parity.ROOT / "godot"),
        "-s",
        "res://tools/sim_cli.gd",
    ]
    assert len(cmd) == 14
    assert cmd[7:13] == [
        "--",
        str(script),
        "--seed",
        "7",
        "--dump-events",
        "--home",
    ]
    assert captured["home_is_dir"] is True
    assert captured["kwargs"] == {"capture_output": True, "text": True}


def test_godot_dump_raises_on_nonzero_exit(monkeypatch, tmp_path):
    monkeypatch.setattr(
        parity.subprocess,
        "run",
        lambda *a, **k: SimpleNamespace(returncode=1, stdout="", stderr="bad\n"),
    )
    with pytest.raises(RuntimeError, match=r"exited 1.*bad"):
        parity.godot_dump(tmp_path / "s.txt", "/fake/godot")

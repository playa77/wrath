# Version: 0.2.0 | 2026-12-31
"""Emit the oracle's content-load iteration order for Godot parity tests.

Every expected value is computed by the CPython oracle
(``cradle.platform.contentload.load_all``) — the fixture is the oracle. If a
Godot test disagrees with it, the port's ordering is wrong; never edit the
fixture to match the port.

Usage (repo venv — cradle is installed editable):
    .venv/bin/python tools/gen_content_order.py

Note: the brief's draft used ``regs.keys()`` / ``regs.items()``, but the
oracle's ``Registries`` dataclass exposes its mapping only through the
public ``files`` field (a MappingProxyType), so this script reads
``regs.files`` — same iteration order, the one load_all built.
"""

import json
from pathlib import Path

from cradle.platform.contentload import load_all

regs = load_all(Path(__file__).resolve().parents[1] / "godot" / "content")
out = {
    "file_order": list(regs.files.keys()),
    "registry_orders": {
        key: [row.get("id") for row in value["rows"]]
        for key, value in regs.files.items()
    },
}
dest = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "content_order.json"
dest.write_text(json.dumps(out, indent=1, sort_keys=True) + "\n", encoding="utf-8")
print(f"wrote {dest} ({len(out['file_order'])} files)")

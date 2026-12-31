# Version: 0.2.0 | 2026-12-31
"""Generate CPython 3.12 random.Random vectors for the GDScript MT19937 port."""
import json
import random
from pathlib import Path

SEEDS = [7, 1, 2, 0, 123456789, 4294967295, 2**31 - 1]
# No seed > 2**53: Godot's JSON.parse_string parses every JSON number as
# float64 (verified against 4.8-stable headless), so a seed like 2**63 - 5
# cannot round-trip through the fixture (it would arrive corrupted and
# int() would even wrap it negative). Controller decision 2026-12-31.

def seq(rnd, fn, n):
    return [fn() for _ in range(n)]

cases = []
for seed in SEEDS:
    r = random.Random(seed)
    cases.append({
        "seed": seed,
        "d100": seq(r, lambda: r.randint(1, 100), 250),
        "randint_1_3": seq(r, lambda: r.randint(1, 3), 250),
        "randint_1_6": seq(r, lambda: r.randint(1, 6), 250),
        "randrange_1": seq(r, lambda: r.randrange(1), 50),
        "randrange_16": seq(r, lambda: r.randrange(16), 250),
        "randrange_17": seq(r, lambda: r.randrange(17), 250),
        "randrange_32": seq(r, lambda: r.randrange(32), 250),
        "randrange_100": seq(r, lambda: r.randrange(100), 250),
        "getrandbits_1": seq(r, lambda: r.getrandbits(1), 100),
        "getrandbits_7": seq(r, lambda: r.getrandbits(7), 100),
        "getrandbits_32": seq(r, lambda: r.getrandbits(32), 100),
        "state_mid": None,  # filled below
    })
    st = r.getstate()
    cases[-1]["state_mid"] = {"version": st[0], "internal": list(st[1]), "gauss": st[2]}
    # continue-after-restore sequence
    cases[-1]["after_setstate"] = seq(r, lambda: r.randint(1, 100), 50)

dest = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "rng_vectors.json"
dest.write_text(json.dumps({"cases": cases}) + "\n", encoding="utf-8")
print(f"wrote {dest}")

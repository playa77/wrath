# Version: 0.2.0 | 2026-12-31
"""SeededRng oracle fixture for the GDScript port (Task 7).

Builds cradle.engine.rng.SeededRng(7) under the pinned CPython 3.12 venv
(never the system 3.14) and dumps a caller-tagged draw sequence over three
dispatch-like ticks, the full state()/replay_hash() snapshots, and a
checkpoint/rollback demo proving the two probe draws and their log rows are
erased. The port is debugged to this file, never the reverse; regenerating
must be byte-identical.
"""
import json
from pathlib import Path

from cradle.engine.rng import SeededRng

SEED = 7
PICK4 = ["a", "b", "c", "d"]


def op_row(tick, caller, op, result, **extra):
    row = {"tick": tick, "caller": caller, "op": op, "result": result}
    row.update(extra)
    return row


rng = SeededRng(SEED)
phase1_calls = []
for tick, caller in [(1, "look"), (2, "go"), (3, "camp")]:
    rng.tick, rng.caller = tick, caller
    phase1_calls.append(op_row(tick, caller, "d100", rng.d100()))
    phase1_calls.append(op_row(tick, caller, "dice", rng.dice(3, 6), n=3, d=6))
    phase1_calls.append(op_row(tick, caller, "chance", rng.chance(50), pct=50))
    phase1_calls.append(op_row(tick, caller, "pick", rng.pick(PICK4), seq=PICK4))
phase1_state = rng.state()
phase1_hash = rng.replay_hash()
assert len(rng.log) == 12

cp = rng.checkpoint()
rng.tick, rng.caller = 4, "probe"
checkpoint_draws = [
    op_row(4, "probe", "d100", rng.d100()),
    op_row(4, "probe", "dice", rng.dice(2, 6), n=2, d=6),
]
state_after_draws = rng.state()
assert len(rng.log) == 14

rng.rollback(cp)
assert len(rng.log) == 12
assert (rng.tick, rng.caller) == (3, "camp")
assert rng.state()["internal"] == phase1_state["internal"]
assert rng.replay_hash() == phase1_hash
# Capture the rollback-restored markers NOW, before the post-rollback
# draws move tick/caller forward again.
restored_tick, restored_caller, restored_len = rng.tick, rng.caller, len(rng.log)

post_calls = []
rng.tick, rng.caller = 5, "after"
post_calls.append(op_row(5, "after", "d100", rng.d100()))
post_calls.append(op_row(5, "after", "dice", rng.dice(2, 6), n=2, d=6))
post_calls.append(op_row(5, "after", "pick", rng.pick(["x", "y"]), seq=["x", "y"]))
post_state = rng.state()
assert len(rng.log) == 15

doc = {
    "seed": SEED,
    "phase1": {"calls": phase1_calls, "state": phase1_state, "replay_hash": phase1_hash},
    "checkpoint_draws": checkpoint_draws,
    "state_after_checkpoint_draws": state_after_draws,
    "post_rollback": {
        "tick": restored_tick,
        "caller": restored_caller,
        "log_len": restored_len,
        "calls": post_calls,
        "state": post_state,
        "replay_hash": rng.replay_hash(),
    },
}
dest = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "rng_seeded.json"
dest.write_text(json.dumps(doc) + "\n", encoding="utf-8")
print(f"wrote {dest} (phase1 rows 12, probe rows 2, post rows 3)")

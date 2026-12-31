# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/rng.py (ADR-2 / spec §8.3): the sole randomness
## source and JSON-safe replay state. Field names, dist strings, draw-log
## rows, snapshot shape and checkpoint/rollback semantics match the Python
## source method-for-method.
##
## Error convention: Python raises ValueError for bad seeds/draw arguments
## (programmer errors — the engine never catches them) and for invalid
## snapshots (save-file data, wrapped by persistence.validate into its own
## SaveError). GDScript has no exceptions, so the port asserts programmer
## errors ahead of the first PRNG call (documentation-only in the release
## headless binary, per the Task 6 finding) and keeps snapshot validation
## error-record-free: validate_snapshot returns [random_state, log] or []
## on invalid, restore() leaves the live generator untouched, and the
## persistence layer maps the [] failure to its own SaveError.
class_name Rng
extends RefCounted

const Mt19937 := preload("res://sim/mt19937.gd")
const PyJson := preload("res://sim/py_json.gd")

var mt: Mt19937
## DrawRec rows: {tick: int, caller: String, dist: String, result: int}.
var log: Array = []
var tick := 0
var caller := "root"


func _init(seed: int) -> void:
	assert(typeof(seed) == TYPE_INT, "seed must be an integer")
	mt = Mt19937.new(seed)
	log = []
	tick = 0
	caller = "root"


func reseed(seed: int) -> void:
	assert(typeof(seed) == TYPE_INT, "seed must be an integer")
	mt = Mt19937.new(seed)
	log = []
	tick = 0
	caller = "root"


func _record(dist: String, result: int) -> int:
	log.append({"tick": tick, "caller": caller, "dist": dist, "result": result})
	return result


func d100() -> int:
	return _record("d100", mt.randint(1, 100))


func dice(n: int, d: int) -> int:
	assert(
		typeof(n) == TYPE_INT and typeof(d) == TYPE_INT and n >= 1 and d >= 1,
		"dice require positive integer count and sides"
	)
	# n separate randint(1, d) draws, ONE log row carrying the sum.
	var total := 0
	for _i in n:
		total += mt.randint(1, d)
	return _record("%dd%d" % [n, d], total)


func chance(pct: int) -> bool:
	assert(
		typeof(pct) == TYPE_INT and pct >= 0 and pct <= 100,
		"chance requires an integer percentage in 0..100"
	)
	# ONE randint(1, 100) draw; the row records int(roll <= pct).
	var hit := mt.randint(1, 100) <= pct
	_record("chance(%d)" % [pct], int(hit))
	return hit


func pick(seq: Array) -> Variant:
	assert(not seq.is_empty(), "cannot pick from an empty sequence")
	# The row records the INDEX, dist "pick(len)"; the element is returned.
	var index := mt.randrange(seq.size())
	_record("pick(%d)" % [seq.size()], index)
	return seq[index]


func checkpoint() -> Dictionary:
	## Cheap internal rollback marker; previous draw rows are append-only.
	## log is stored by REFERENCE: rollback truncates the shared list in
	## place, exactly like Python's `del self.log[log_length:]`.
	return {
		"random_state": mt.getstate(),
		"log": log,
		"log_length": log.size(),
		"tick": tick,
		"caller": caller,
	}


func rollback(cp: Dictionary) -> void:
	mt.setstate(cp["random_state"])
	log = cp["log"]
	# Python's `del log[n:]` is a no-op when n >= size; Array.resize would
	# grow with nulls instead, so truncate downward only.
	var n: int = cp["log_length"]
	if log.size() > n:
		log.resize(n)
	tick = cp["tick"]
	caller = cp["caller"]


func state() -> Dictionary:
	## JSON-safe snapshot; identical in shape to Python's SeededRng.state().
	## CPython's getstate() tuple is (3, 625 words, gauss=None) — version 3
	## and a null gauss are constants of this MT19937 state format.
	return {
		"version": 3,
		"internal": mt.getstate(),
		"gauss": null,
		"tick": tick,
		"caller": caller,
		"log": log.duplicate(true),
	}


static func _coerce_int(v: Variant) -> Variant:
	## Godot's JSON parser types every number as float, where Python's
	## json.loads yields ints; snap integral floats back to int so a real
	## save crossing the JSON boundary still validates. Bools are NOT ints
	## here (Python: type(True) is not int); non-integral floats fail.
	if typeof(v) == TYPE_INT:
		return v
	if typeof(v) == TYPE_FLOAT and v == floor(v):
		return int(v)
	return null


static func validate_snapshot(d: Variant) -> Array:
	## Pure structural validation; no secondary generator is constructed.
	## Python raises ValueError on any invalid shape; the port returns []
	## (error-record-free — persistence.validate wraps the failure into
	## its own SaveError) and [random_state, log] on success, where
	## random_state is the port's flat 625-int getstate/setstate form.
	## Check order mirrors the Python source; missing keys (Python's
	## KeyError paths) read back as null via Dictionary.get — Godot 4
	## errors on direct missing-key indexing — and every typeof gate
	## precedes any method call on a non-container.
	if typeof(d) != TYPE_DICTIONARY:
		return []
	var doc: Dictionary = d
	var raw: Variant = doc.get("internal", null)
	if (
		doc.get("version", null) != 3
		or typeof(raw) != TYPE_ARRAY
		or raw.size() != 625
	):
		return []
	var internal: Array = []
	for x in raw:
		var xi: Variant = _coerce_int(x)
		if xi == null:
			return []
		internal.append(xi)
	for i in 624:
		var w: int = internal[i]
		if w < 0 or w > 0xFFFFFFFF:
			return []
	var index: int = internal[624]
	if index < 0 or index > 624:
		return []
	if not doc.has("gauss") or doc["gauss"] != null:
		return []
	var tick_v: Variant = _coerce_int(doc.get("tick", null))
	if tick_v == null or tick_v < 0:
		return []
	if typeof(doc.get("caller", null)) != TYPE_STRING:
		return []
	if typeof(doc.get("log", null)) != TYPE_ARRAY:
		return []
	var rows_src: Array = doc.get("log", null)
	var log_rows: Array = []
	for entry in rows_src:
		if typeof(entry) != TYPE_DICTIONARY:
			return []
		var row: Dictionary = entry
		var row_tick: Variant = _coerce_int(row.get("tick", null))
		if row_tick == null or row_tick < 0:
			return []
		if typeof(row.get("caller", null)) != TYPE_STRING:
			return []
		if typeof(row.get("dist", null)) != TYPE_STRING:
			return []
		var result: Variant = _coerce_int(row.get("result", null))
		if result == null:
			return []
		# Python keeps the whole row via row.copy(); duplicate() preserves
		# any extra keys, with tick/result snapped back to int.
		var copy: Dictionary = row.duplicate()
		copy["tick"] = row_tick
		copy["result"] = result
		log_rows.append(copy)
	return [internal, log_rows]


func restore(d: Variant) -> void:
	var parsed: Array = validate_snapshot(d)
	if parsed.is_empty():
		# Python raises ValueError here; error-record-free in the port —
		# the live generator is left untouched (restore never partially
		# applies) and persistence maps the failure to its own SaveError.
		return
	mt.setstate(parsed[0])
	log = parsed[1]
	tick = int(d["tick"])
	caller = d["caller"]


func replay_hash() -> String:
	## Spec §10: SHA-256 over concatenated decimal draw results.
	var parts := PackedStringArray()
	for row in log:
		parts.append(str(row["result"]))
	return PyJson.sha256_hex("".join(parts))

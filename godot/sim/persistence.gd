# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/persistence.py: lossless JSON DTOs and semantic
## validation; validation completes before any live state is replaced.
## Pure logic — no file I/O, no scene tree (the platform layer owns disk).
##
## Error convention: Python raises SaveError; the port returns the
## Errors.save record (identical messages) and {} when valid. Every lookup on
## a save document is shape-guarded (Python's KeyError/TypeError/ValueError/
## InvariantBreach wrapper becomes the same "Invalid save snapshot" message),
## so validate() is total over arbitrary JSON-shaped input and never raises.
class_name Persistence
extends RefCounted

const Errors := preload("res://sim/errors.gd")
const Rng := preload("res://sim/rng.gd")
const SimTypes := preload("res://sim/types.gd")


## Port of snapshot(s, rng). Deep-copies the aggregate into the SaveDoc
## envelope; expedition rank keys are stringified at the JSON boundary while
## the live state keeps int keys. Key order matches Python's dict(**kwargs)
## literal so SaveIO serialization byte-matches Python save files.
static func snapshot(s: Dictionary, rng) -> Dictionary:
	var payload: Dictionary = s.duplicate(true)
	var ranks: Dictionary = {}
	var payload_expedition: Dictionary = payload["expedition"]
	var live_ranks: Dictionary = payload_expedition["ranks"]
	for k in live_ranks:
		ranks[str(k)] = live_ranks[k]
	payload_expedition["ranks"] = ranks
	return {
		"schema_version": SimTypes.SCHEMA_VERSION,
		"rng_state": rng.state(),
		"tick": s["tick"],
		"clock_days": s["clock_days"],
		"roster": (s["roster"] as Array).duplicate(true),
		"expedition": payload_expedition.duplicate(true),
		"world": {
			"site_states": (s["world"]["sites"] as Dictionary).duplicate(true),
			"one_time_flags": (s["flags"] as Dictionary).duplicate(true),
			"infamy": s["expedition"]["infamy"],
			"milestone": s["milestone"],
			"quest_score": s["quest_score"],
		},
		"treasury": s["expedition"]["treasury"],
		"config_echo": (s["config_echo"] as Dictionary).duplicate(true),
		"engine": payload,
	}


## Port of persistence.validate_member (the strong semantic validator).
## Delegates to SimTypes.validate_member, which owns the byte-exact port.
static func validate_member(m) -> Dictionary:
	return SimTypes.validate_member(m)


## Port of validate(doc, regs=None): returns {} when the complete lossless
## snapshot is self-consistent and semantically valid, else a SaveError
## record with the Python oracle's message. Checks run in the source order:
## counters/config -> saved world -> post snapshot -> invariants -> envelope
## equality -> member validation -> roster references -> map position ->
## registry cross-checks -> automata -> counters -> isolated rng validation.
static func validate(doc, regs = null) -> Dictionary:
	var invalid := Errors.save("Invalid save snapshot")
	if typeof(doc) != TYPE_DICTIONARY:
		return invalid
	var d: Dictionary = doc
	if not d.has("engine") or typeof(d["engine"]) != TYPE_DICTIONARY:
		return invalid
	var s: Dictionary = d["engine"]
	if not s.has("expedition") or typeof(s["expedition"]) != TYPE_DICTIONARY:
		return invalid
	var exp: Dictionary = s["expedition"]

	# Counter / configuration envelope consistency.
	if not d.has("tick"):
		return invalid
	if typeof(d["tick"]) != TYPE_INT or int(d["tick"]) < 0:
		return Errors.save("Contradictory save counters/configuration")
	if not s.has("tick"):
		return invalid
	if not _py_eq(d["tick"], s["tick"]):
		return Errors.save("Contradictory save counters/configuration")
	if not d.has("clock_days") or not s.has("clock_days"):
		return invalid
	if not _py_eq(d["clock_days"], s["clock_days"]):
		return Errors.save("Contradictory save counters/configuration")
	if not d.has("config_echo") or not s.has("config_echo"):
		return invalid
	if not _py_eq(d["config_echo"], s["config_echo"]):
		return Errors.save("Contradictory save counters/configuration")

	# Saved-world envelope consistency.
	if not d.has("world") or typeof(d["world"]) != TYPE_DICTIONARY:
		return invalid
	var dw: Dictionary = d["world"]
	if not dw.has("one_time_flags") or not s.has("flags"):
		return invalid
	if not _py_eq(dw["one_time_flags"], s["flags"]):
		return Errors.save("Contradictory saved world")
	if not dw.has("site_states") or not s.has("world") or typeof(s["world"]) != TYPE_DICTIONARY:
		return invalid
	var sw: Dictionary = s["world"]
	if not sw.has("sites"):
		return invalid
	if not _py_eq(dw["site_states"], sw["sites"]):
		return Errors.save("Contradictory saved world")
	if not dw.has("infamy") or not exp.has("infamy"):
		return invalid
	if not _py_eq(dw["infamy"], exp["infamy"]):
		return Errors.save("Contradictory saved world")
	if not dw.has("quest_score") or not s.has("quest_score"):
		return invalid
	if not _py_eq(dw["quest_score"], s["quest_score"]):
		return Errors.save("Contradictory saved world")
	if not dw.has("milestone") or not s.has("milestone"):
		return invalid
	if not _py_eq(dw["milestone"], s["milestone"]):
		return Errors.save("Contradictory saved world")

	# Engine snapshot identity.
	if not s.has("schema_version"):
		return invalid
	if not _py_eq(s["schema_version"], 1):
		return Errors.save("Continue requires a post snapshot")
	if not s.has("phase"):
		return invalid
	if not _py_eq(s["phase"], "post"):
		return Errors.save("Continue requires a post snapshot")

	# Aggregate invariants (Python: check_invariants(s) raises InvariantBreach
	# or a shape error; both wrap to the same Invalid save snapshot message).
	if not _check_invariants(s):
		return invalid

	# Envelope equality against the engine copy.
	if not s.has("roster") or not d.has("roster"):
		return invalid
	if not _py_eq(s["roster"], d["roster"]):
		return Errors.save("Contradictory save envelope")
	if not d.has("expedition"):
		return invalid
	if not _py_eq(exp, d["expedition"]):
		return Errors.save("Contradictory save envelope")
	if not exp.has("treasury") or not d.has("treasury"):
		return invalid
	if not _py_eq(exp["treasury"], d["treasury"]):
		return Errors.save("Contradictory save envelope")

	# Roster members.
	if typeof(s["roster"]) != TYPE_ARRAY:
		return invalid
	var roster: Array = s["roster"]
	for m in roster:
		var verdict: Dictionary = validate_member(m)
		if not verdict.is_empty():
			return verdict
	var ids: Array = []
	for m in roster:
		var md: Dictionary = m
		if not md.has("id"):
			return invalid
		ids.append(md["id"])
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if _py_eq(ids[i], ids[j]):
				return Errors.save("Invalid roster references")
	if not exp.has("members") or typeof(exp["members"]) != TYPE_ARRAY:
		return invalid
	for mid in (exp["members"] as Array):
		if not _in_list(mid, ids):
			return Errors.save("Invalid roster references")

	# Map position.
	if not sw.has("map_id") or not sw.has("pos"):
		return invalid
	var map_id: Variant = sw["map_id"]
	var pos: Variant = sw["pos"]
	if typeof(map_id) != TYPE_STRING or not SimTypes.MAP_IDS.has(map_id):
		return Errors.save("Invalid map position")
	if typeof(pos) != TYPE_ARRAY or (pos as Array).size() != 2:
		return Errors.save("Invalid map position")
	for v in (pos as Array):
		if typeof(v) != TYPE_INT or int(v) < 0:
			return Errors.save("Invalid map position")

	# Registry cross-checks (only when a loaded content pack is supplied).
	if regs != null:
		if typeof(regs) != TYPE_DICTIONARY:
			return invalid
		var regs_d: Dictionary = regs
		var map_path := (
			"world/sites/%s.json" % str(map_id)
			if str(map_id).begins_with("site")
			else "world/%s.json" % str(map_id)
		)
		if not regs_d.has(map_path):
			return invalid
		var map_doc_v: Variant = regs_d[map_path]
		if typeof(map_doc_v) != TYPE_DICTIONARY or not (map_doc_v as Dictionary).has("rows"):
			return invalid
		var map_rows: Variant = (map_doc_v as Dictionary)["rows"]
		if typeof(map_rows) != TYPE_ARRAY or (map_rows as Array).is_empty():
			return invalid
		if typeof((map_rows as Array)[0]) != TYPE_DICTIONARY:
			return invalid
		var map_doc: Dictionary = (map_rows as Array)[0]
		if not map_doc.has("width") or not map_doc.has("height"):
			return invalid
		if int(pos[0]) >= int(map_doc["width"]) or int(pos[1]) >= int(map_doc["height"]):
			return Errors.save("Map position out of bounds")
		var item_ids: Array = []
		for name in ["items", "tonics", "folio_items", "valuables"]:
			var rpath := "registries/%s.json" % name
			if not regs_d.has(rpath):
				return invalid
			var rdoc: Variant = regs_d[rpath]
			if typeof(rdoc) != TYPE_DICTIONARY or not (rdoc as Dictionary).has("rows"):
				return invalid
			var rrows: Variant = (rdoc as Dictionary)["rows"]
			if typeof(rrows) != TYPE_ARRAY:
				return invalid
			for r in (rrows as Array):
				if typeof(r) != TYPE_DICTIONARY or not (r as Dictionary).has("id"):
					return invalid
				item_ids.append((r as Dictionary)["id"])
		for m in roster:
			var md: Dictionary = m
			var carried: Array = []
			for item in (md["items"] as Array):
				if typeof(item) != TYPE_DICTIONARY or not (item as Dictionary).has("item_id"):
					return invalid
				var item_id: Variant = (item as Dictionary)["item_id"]
				carried.append(item_id)
				if not _in_list(item_id, item_ids):
					return Errors.save("Unknown carried item")
			if not md.has("in_use") or typeof(md["in_use"]) != TYPE_DICTIONARY:
				return invalid
			for used in (md["in_use"] as Dictionary).values():
				if typeof(used) == TYPE_ARRAY or typeof(used) == TYPE_DICTIONARY:
					return invalid
				if not _in_list(used, carried):
					return Errors.save("Equipped item is not carried")
		if not exp.has("found_items") or typeof(exp["found_items"]) != TYPE_ARRAY:
			return invalid
		for item in (exp["found_items"] as Array):
			if typeof(item) != TYPE_DICTIONARY or not (item as Dictionary).has("item_id"):
				return invalid
			if not _in_list((item as Dictionary)["item_id"], item_ids):
				return Errors.save("Unknown found item")

	# Automata and counters.
	if not s.has("automata"):
		return invalid
	var automata_len := _py_len(s["automata"])
	if automata_len == -1:
		return invalid
	if automata_len != 3:
		return Errors.save("Missing automata")
	if not s.has("clock_days") or not _is_num(s["clock_days"]):
		return invalid
	if _num(s["clock_days"]) < 0.0:
		return Errors.save("Invalid counters")
	if not s.has("tick") or not _is_num(s["tick"]):
		return invalid
	if _num(s["tick"]) < 0.0:
		return Errors.save("Invalid counters")
	if not exp.has("infamy") or not _is_num(exp["infamy"]):
		return invalid
	if _num(exp["infamy"]) < 0.0:
		return Errors.save("Invalid counters")

	# Isolated RNG snapshot validation (never touches a live generator).
	if not d.has("rng_state"):
		return invalid
	if (Rng.validate_snapshot(d["rng_state"]) as Array).is_empty():
		return invalid
	return {}


## Port of restore(doc): validates first (no partial apply), returns
## {"state": <deep-copied engine state with int rank keys>,
##  "rng_state": <deep-copied rng state>} or a SaveError record.
static func restore(doc) -> Variant:
	var verdict: Dictionary = validate(doc)
	if not verdict.is_empty():
		return verdict
	var d: Dictionary = doc
	var s: Dictionary = (d["engine"] as Dictionary).duplicate(true)
	var exp: Dictionary = s["expedition"]
	if not exp.has("ranks") or typeof(exp["ranks"]) != TYPE_DICTIONARY:
		return Errors.save("Invalid save snapshot")
	var ranks_in: Dictionary = exp["ranks"]
	var ranks: Dictionary = {}
	for k in ranks_in:
		var key: Variant = _int_key(k)
		if key == null:
			return Errors.save("Invalid save snapshot")
		ranks[key] = ranks_in[k]
	exp["ranks"] = ranks
	return {
		"state": s,
		"rng_state": (d["rng_state"] as Dictionary).duplicate(true),
	}


## Port of site_snapshot(s, site): record the pre-expedition site state under
## "saved" (deep copy excluding the "saved" key itself).
static func site_snapshot(s: Dictionary, site: String) -> void:
	var current: Dictionary = s["world"]["sites"][site]
	var snapshot: Dictionary = {}
	for k in current:
		if k != "saved":
			snapshot[k] = current[k]
	current["saved"] = snapshot.duplicate(true)


## Port of site_restore(s, site, mode): "saved" restores the captured copy
## when present and truthy; "original" resets the expedition-mutable fields.
## s["flags"] deliberately remains separate and monotonic (BR-36).
static func site_restore(s: Dictionary, site: String, mode: String) -> void:
	var current: Dictionary = s["world"]["sites"][site]
	var saved: Variant = current.get("saved", null)
	if mode == "saved" and _truthy(saved):
		s["world"]["sites"][site] = (saved as Dictionary).duplicate(true)
	elif mode == "original":
		current["explored"] = []
		current["flags"] = {}
		current["dead_sets"] = []
		current["open_doors"] = []
		current["disarmed"] = []


# --- internals -----------------------------------------------------------


## CPython's len() for the container shapes that can reach validate():
## arrays, dictionaries and strings; -1 for anything len() would raise on.
static func _py_len(v: Variant) -> int:
	match typeof(v):
		TYPE_ARRAY:
			return (v as Array).size()
		TYPE_DICTIONARY:
			return (v as Dictionary).size()
		TYPE_STRING:
			return (v as String).length()
		_:
			return -1


## Python numeric: int, float and bool (bool subclasses int) all compare
## numerically; other types make Python's comparison raise TypeError.
static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_BOOL


static func _num(v: Variant) -> float:
	if typeof(v) == TYPE_BOOL:
		return 1.0 if bool(v) else 0.0
	return float(v)


## Python == over JSON-shaped values with total (never-crashing) cross-type
## semantics: same-type containers compare recursively, numeric types compare
## numerically (including bool), every other cross-type pair is False.
static func _py_eq(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if ta == tb:
		match ta:
			TYPE_DICTIONARY:
				var da: Dictionary = a
				var db: Dictionary = b
				if da.size() != db.size():
					return false
				for k in da:
					if not db.has(k):
						return false
					if not _py_eq(da[k], db[k]):
						return false
				return true
			TYPE_ARRAY:
				var aa: Array = a
				var ab: Array = b
				if aa.size() != ab.size():
					return false
				for i in aa.size():
					if not _py_eq(aa[i], ab[i]):
						return false
				return true
			_:
				return a == b
	if _is_num(a) and _is_num(b):
		return _num(a) == _num(b)
	return false


static func _in_list(value: Variant, list: Array) -> bool:
	for item in list:
		if _py_eq(value, item):
			return true
	return false


## Port of state.check_invariants returning bool: every failure mode
## (breach or malformed shape -> Python KeyError/TypeError) maps to false,
## which validate() reports as "Invalid save snapshot".
static func _check_invariants(s: Dictionary) -> bool:
	if not s.has("expedition") or typeof(s["expedition"]) != TYPE_DICTIONARY:
		return false
	var exp: Dictionary = s["expedition"]
	if not s.has("roster") or typeof(s["roster"]) != TYPE_ARRAY:
		return false
	var roster: Array = s["roster"]
	if roster.size() > 27:
		return false
	if not exp.has("members") or typeof(exp["members"]) != TYPE_ARRAY:
		return false
	var members: Array = exp["members"]
	if members.size() > 6:
		return false
	for i in members.size():
		if typeof(members[i]) == TYPE_ARRAY or typeof(members[i]) == TYPE_DICTIONARY:
			return false
		for j in range(i + 1, members.size()):
			if _py_eq(members[i], members[j]):
				return false
	if not exp.has("found_items") or typeof(exp["found_items"]) != TYPE_ARRAY:
		return false
	if (exp["found_items"] as Array).size() > 90:
		return false
	if not exp.has("treasury") or not _is_num(exp["treasury"]):
		return false
	if not (_num(exp["treasury"]) >= 0.0 and _num(exp["treasury"]) <= 65000.0):
		return false
	if not s.has("quest_score") or not _is_num(s["quest_score"]):
		return false
	if not (_num(s["quest_score"]) >= 0.0 and _num(s["quest_score"]) <= 100.0):
		return false
	for m in roster:
		if typeof(m) != TYPE_DICTIONARY:
			return false
		var md: Dictionary = m
		if not md.has("items") or typeof(md["items"]) != TYPE_ARRAY:
			return false
		if (md["items"] as Array).size() > 9:
			return false
		for key in ["credit", "level", "hp_cur", "hp_max", "mp_cur", "mp_max"]:
			if not md.has(key) or not _is_num(md[key]):
				return false
		if not (_num(md["credit"]) >= 0.0 and _num(md["credit"]) <= 65000.0):
			return false
		if not (_num(md["level"]) >= 1.0 and _num(md["level"]) <= 20.0):
			return false
		if not (_num(md["hp_cur"]) >= 0.0 and _num(md["hp_cur"]) <= _num(md["hp_max"])):
			return false
		if not (_num(md["mp_cur"]) >= 0.0 and _num(md["mp_cur"]) <= _num(md["mp_max"])):
			return false
	return true


## Python int(key) for restored rank-map keys; null when int() would raise.
static func _int_key(k: Variant) -> Variant:
	if typeof(k) == TYPE_INT:
		return k
	if typeof(k) == TYPE_FLOAT:
		var f := float(k)
		if is_nan(f) or is_inf(f) or f != floor(f):
			return null
		return int(f)
	if typeof(k) == TYPE_STRING:
		var t := str(k).strip_edges()
		if t.is_empty():
			return null
		var start := 0
		if t[0] == "-" or t[0] == "+":
			start = 1
		if start >= t.length():
			return null
		for i in range(start, t.length()):
			var c := t[i]
			if c < "0" or c > "9":
				return null
		return int(t)
	return null


static func _truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return bool(v)
		TYPE_INT, TYPE_FLOAT:
			return _num(v) != 0.0
		TYPE_STRING:
			return str(v) != ""
		TYPE_ARRAY:
			return not (v as Array).is_empty()
		TYPE_DICTIONARY:
			return not (v as Dictionary).is_empty()
		_:
			return true

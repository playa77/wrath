# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/encounters.py: approach, diplomatic exits,
## surrender and random warden (FR-ENC). Handler convention: each verb method
## takes (engine, args Dictionary) and returns an Array of events or a single
## error record (Dictionary carrying __err__).
##
## Internal handlers (no dispatched verbs; called through the engine's
## director bridge): begin_set(e, set_def), begin_random(e, args) reading
## terrain/band, begin_ambush(e, args) reading terrain/band/sleep_start, and
## morale_check(e, args). trail calls
## e.call_director("encounters", "begin_random", {"terrain": id, "band": band})
## and camp_rest calls begin_ambush with the same keys plus sleep_start.
##
## Combat is not ported until T21: fight/accept_surrender-settled/parley/
## beg_mercy/flee/morale_check delegate to combat through
## e.call_director("combat", <handler>, args) with the locked arg contracts
## {"start": {}}, {"aftermath": {"kind": kind}} and
## {"foes_free_attacks": {}}. Until T21 the engine returns the
## runtime_module_not_ported DomainError record, which every branch here
## propagates unchanged; dispatch rolls state and RNG back. Python's RNG draw
## order (parley/beg_mercy/flee chance, then delegation; accept_surrender and
## morale_check gate the dead ratio before drawing) is preserved.
##
## Type safety: malformed args/content never raise GDScript runtime errors;
## a missing/non-dict combat state or non-numeric band becomes a bad_args
## record, matching core.py's TypeError/KeyError/IndexError conversion.
class_name EncountersDirector
extends RefCounted

const DIRECTOR_NAME := "encounters"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Body := preload("res://sim/body.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Engine equality convention: same-type pairs and numeric int/float pairs
## compare like Python; every other cross-type pair is False.
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python `value in list`, safe across Variant types.
static func _contains(list: Array, value: Variant) -> bool:
	for item in list:
		if _safe_eq(item, value):
			return true
	return false


static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if v else "False"
		_:
			return str(v)


static func _py_type_name(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "NoneType"
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "int"
		TYPE_FLOAT:
			return "float"
		TYPE_STRING:
			return "str"
		TYPE_ARRAY:
			return "list"
		TYPE_DICTIONARY:
			return "dict"
		_:
			return "object"


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## Python `del arr[:n]` in place: negative stop counts from the end,
## clamped into [0, size].
static func _del_prefix(arr: Array, n: int) -> void:
	var stop := 0
	if n < 0:
		stop = maxi(0, arr.size() + n)
	else:
		stop = mini(arr.size(), n)
	for _i in stop:
		arr.remove_at(0)


## Coerce an integral content integer/float to int; null when not integral.
static func _int_value(v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT:
			return v
		TYPE_BOOL:
			return 1 if v else 0
		TYPE_FLOAT:
			if v == floor(v):
				return int(v)
			return null
		_:
			return null


## Python `sum(f["vital"] == "dead" for f in c["foes"])`.
static func _dead_count(foes: Array) -> int:
	var dead := 0
	for f_v in foes:
		if typeof(f_v) == TYPE_DICTIONARY:
			if _safe_eq((f_v as Dictionary).get("vital", null), "dead"):
				dead += 1
	return dead


## Port of begin_set(e, set_def): build foe rows from the menaces registry,
## install the combat aggregate in exact field order, switch phase to
## encounter and emit menace MSG + foes STATE + encounter MENU.
func begin_set(e, set_def: Variant) -> Variant:
	if typeof(set_def) != TYPE_DICTIONARY:
		return _bad_args(e, "set_def")
	var sd: Dictionary = set_def
	var foes_src: Variant = sd.get("foes", null)
	if typeof(foes_src) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var foes: Array = []
	for ident in (foes_src as Array):
		var row_v: Variant = e.lookup("menaces", ident)
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "menace row")
		var row: Dictionary = row_v
		var idx: int = foes.size() + 1
		foes.append({
			"id": idx,
			"menace_id": ident,
			"ref": "foe",
			"rank": idx,
			"name": row.get("name", ""),
			"body": Body.fresh(e),
			"vital": "okay",
			"status": "okay",
			"hp_cur": int(row.get("hp", 0)),
			"hp_max": int(row.get("hp", 0)),
			"casts_left": int(row.get("cast_budget", 0)),
			"fields": [],
			"sleep_rounds": 0,
		})
	var combat: Dictionary = {
		"round": 1,
		"foes": foes,
		"allies": [],
		"assign": {},
		"redo_open": false,
		"sleep_start": sd.get("sleep_start", false),
		"treasure": {},
		"fields": [],
		"origin_phase": e.s["phase"],
		"origin_map": (e.s["world"] as Dictionary).get("map_id", null),
		"initial_count": foes.size(),
		"set_id": sd.get("set_id", null),
		"on_win": sd.get("on_win", []),
		"wrestle": sd.get("wrestle", false),
	}
	e.s["combat"] = combat
	e.s["phase"] = "encounter"
	return Support.emit("menace") + [
		Events.state({"foes": foes}),
		Events.menu("encounter", {}, []),
	]


## Port of begin_random(e, terrain, band): filter the terrain pool in table
## order by band_min <= band and no "unique" flag, rng.pick the menace id,
## then rng.pick the pack count in 1..pack_max. Returns [] when no foe is
## eligible (e.g. escarpment band 1, river empty pool).
func begin_random(e, args: Dictionary = {}) -> Variant:
	var terrain: Variant = args.get("terrain", null)
	var band: Variant = args.get("band", null)
	var table_v: Variant = e.lookup("encounters_tables", terrain)
	if _is_error(table_v):
		return table_v
	if typeof(table_v) != TYPE_DICTIONARY:
		return _bad_args(e, "encounters table")
	var table: Dictionary = table_v
	var pool_v: Variant = table.get("pool", null)
	if typeof(pool_v) != TYPE_ARRAY:
		return _bad_args(e, "'pool'")
	var ids: Array = []
	for ident in (pool_v as Array):
		var row_v: Variant = e.lookup("menaces", ident)
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "menace row")
		var row: Dictionary = row_v
		var band_min_v: Variant = row.get("band_min", null)
		var band_is_num: bool = typeof(band) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]
		var band_ok := false
		if typeof(band_min_v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
			if not band_is_num:
				return _bad_args(
					e,
					"'<=' not supported between instances of 'int' and '%s'"
					% _py_type_name(band),
				)
			band_ok = float(band_min_v) <= float(band)
		else:
			return _bad_args(e, "'<=' not supported between instances of 'NoneType' and 'int'")
		var flags_v: Variant = row.get("flags", [])
		var has_unique := false
		if typeof(flags_v) == TYPE_ARRAY:
			has_unique = _contains(flags_v, "unique")
		if band_ok and not has_unique:
			ids.append(ident)
	if ids.is_empty():
		return []
	var picked: Variant = e.rng.pick(ids)
	var row2_v: Variant = e.lookup("menaces", picked)
	if _is_error(row2_v):
		return row2_v
	if typeof(row2_v) != TYPE_DICTIONARY:
		return _bad_args(e, "menace row")
	var row2: Dictionary = row2_v
	var pack_max_v: Variant = row2.get("pack_max", null)
	var pack_max_i: Variant = _int_value(pack_max_v)
	if pack_max_i == null:
		return _bad_args(e, "range() arg must be int")
	var seq: Array = []
	for n in range(1, int(pack_max_i) + 1):
		seq.append(n)
	if seq.is_empty():
		return _bad_args(e, "cannot pick from an empty sequence")
	var count: int = int(e.rng.pick(seq))
	var foe_ids: Array = []
	for _i in count:
		foe_ids.append(row2.get("id", null))
	return begin_set(e, {"foes": foe_ids})


## Port of begin_ambush(e, terrain, band, sleep_start): begin_random, then
## override combat.sleep_start when an encounter was actually built.
func begin_ambush(e, args: Dictionary = {}) -> Variant:
	var terrain: Variant = args.get("terrain", null)
	var band: Variant = args.get("band", null)
	var sleep_start: Variant = args.get("sleep_start", null)
	var result: Variant = begin_random(e, {"terrain": terrain, "band": band})
	if _is_error(result):
		return result
	if typeof(result) == TYPE_ARRAY and not (result as Array).is_empty():
		var c_v: Variant = e.s.get("combat", null)
		if typeof(c_v) == TYPE_DICTIONARY:
			(c_v as Dictionary)["sleep_start"] = sleep_start
	return result


## Port of fight(e, **a): delegate to combat.start (T21 lock).
func fight(e, _args: Dictionary = {}) -> Variant:
	return e.call_director("combat", "start", {})


## Port of accept_surrender(e, **a): dead / initial_count >= surrender or
## refuse; otherwise delegate combat.aftermath "victory".
func accept_surrender(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = e.s.get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	var foes_v: Variant = c.get("foes", null)
	if typeof(foes_v) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var dead: int = _dead_count(foes_v as Array)
	var initial_v: Variant = _int_value(c.get("initial_count", null))
	if initial_v == null:
		return _bad_args(e, "initial_count")
	var initial: int = int(initial_v)
	if initial == 0:
		return _bad_args(e, "division by zero")
	var err: Dictionary = Support.require(
		PyCompat.py_div(dead, initial) >= float(e.rules["surrender"]),
		"runtime_the_menaces_refuse_to_surrender",
	)
	if not err.is_empty():
		return err
	return e.call_director("combat", "aftermath", {"kind": "victory"})


## Port of parley(e, **a): draw rules.parley[disp] before delegating;
## success -> aftermath "avoided", failure -> fight (combat.start).
func parley(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = e.s.get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var foes_v: Variant = (c_v as Dictionary).get("foes", null)
	if typeof(foes_v) != TYPE_ARRAY or (foes_v as Array).is_empty():
		return _bad_args(e, "list index out of range")
	var foe0_v: Variant = (foes_v as Array)[0]
	if typeof(foe0_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'menace_id'")
	var row_v: Variant = e.lookup(
		"menaces", (foe0_v as Dictionary).get("menace_id", null),
	)
	if _is_error(row_v):
		return row_v
	if typeof(row_v) != TYPE_DICTIONARY:
		return _bad_args(e, "menace row")
	var disp: Variant = (row_v as Dictionary).get("disp", null)
	var parley_table_v: Variant = e.rules.get("parley", null)
	if (
		typeof(disp) != TYPE_STRING
		or typeof(parley_table_v) != TYPE_DICTIONARY
		or not (parley_table_v as Dictionary).has(disp)
	):
		return _bad_args(e, "'%s'" % _py_str(disp))
	var chance: int = int((parley_table_v as Dictionary)[disp])
	if e.rng.chance(chance):
		return e.call_director("combat", "aftermath", {"kind": "avoided"})
	return e.call_director("combat", "start", {})


## Port of beg_mercy(e, **a): compare all-party hp_cur with foe hp_cur to
## choose mercy_weak/mercy_strong, draw chance first; on success zero the
## treasury, delete the first mercy_items found_items in place, delegate
## aftermath "mercy"; on failure fight.
func beg_mercy(e, _args: Dictionary = {}) -> Variant:
	var own := 0
	for m_v in Support.party(e):
		if typeof(m_v) == TYPE_DICTIONARY:
			own += int((m_v as Dictionary).get("hp_cur", 0))
	var c_v: Variant = e.s.get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var foes_v: Variant = (c_v as Dictionary).get("foes", null)
	if typeof(foes_v) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var other := 0
	for f_v in (foes_v as Array):
		if typeof(f_v) == TYPE_DICTIONARY:
			other += int((f_v as Dictionary).get("hp_cur", 0))
	var chance_v: Variant = (
		e.rules.get("mercy_weak", null)
		if own <= other
		else e.rules.get("mercy_strong", null)
	)
	var chance: int = int(chance_v)
	if not e.rng.chance(chance):
		return e.call_director("combat", "start", {})
	var exp: Dictionary = e.s["expedition"]
	exp["treasury"] = 0
	var found_v: Variant = exp.get("found_items", null)
	if typeof(found_v) == TYPE_ARRAY:
		_del_prefix(found_v as Array, int(e.rules.get("mercy_items", 0)))
	return e.call_director("combat", "aftermath", {"kind": "mercy"})


## Port of flee(e, **a): draw rules.flee first; success -> aftermath
## "fled", failure -> combat.foes_free_attacks.
func flee(e, _args: Dictionary = {}) -> Variant:
	var chance: int = int(e.rules.get("flee", 0))
	if e.rng.chance(chance):
		return e.call_director("combat", "aftermath", {"kind": "fled"})
	return e.call_director("combat", "foes_free_attacks", {})


## Port of morale_check(e): dead ratio gate, disp-specific chance pick, then
## aftermath "victory" (T21 lock). No dead / below threshold returns [].
func morale_check(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = e.s.get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	var foes_v: Variant = c.get("foes", null)
	if typeof(foes_v) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var foes: Array = foes_v
	var dead: int = _dead_count(foes)
	var initial_v: Variant = _int_value(c.get("initial_count", null))
	if initial_v == null:
		return _bad_args(e, "initial_count")
	var initial: int = int(initial_v)
	if initial == 0:
		return _bad_args(e, "division by zero")
	if PyCompat.py_div(dead, initial) >= float(e.rules["morale_losses"]):
		if foes.is_empty():
			return _bad_args(e, "list index out of range")
		var foe0_v: Variant = foes[0]
		if typeof(foe0_v) != TYPE_DICTIONARY:
			return _bad_args(e, "'menace_id'")
		var row_v: Variant = e.lookup(
			"menaces", (foe0_v as Dictionary).get("menace_id", null),
		)
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "menace row")
		var disp: Variant = (row_v as Dictionary).get("disp", null)
		var chance: int
		if typeof(disp) == TYPE_STRING and disp == "S":
			chance = int(e.rules["morale_savage"])
		else:
			chance = int(e.rules["morale_chance"])
		if e.rng.chance(chance):
			return e.call_director("combat", "aftermath", {"kind": "victory"})
	return []

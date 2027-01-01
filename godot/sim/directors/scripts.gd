# Version: 0.2.0 | 2026-12-31
## Minimal port of src/cradle/engine/scripts.py slice needed by Task 23:
## gates(e, g) and run_square(e, {"site", "x", "y"}) row matching over
## e.data[site + "_scripts"]. Task 24 replaces/expands this file with the
## full interpreter (actions, prompt/special_prompt/choose/climax, the site03
## cold_and_silent pre-gate line in run_square, and transport handling).
##
## T24 contract: transport actions call
## e.call_director("sites", "enter", {"site": target, "mode": "saved"}).
## Until T24, a square with matching rows returns DomainError
## runtime_module_not_ported (testing/parity avoid scripted squares); a
## square with no matching rows calls quests.update_score (Python
## execute(e, []) side effect) and returns []. The remaining externally
## reachable entry points (execute from combat on_win, climax from feats,
## choose from the site.choose verb, prompt from menu_return script ctx)
## keep the pre-T23 module-not-ported lock contract as stubs until T24.
##
## Type safety: malformed args/content never raise GDScript runtime errors;
## row matching uses numeric-aware safe equality and flag/held checks treat
## non-string gate ids as absent.
class_name ScriptsDirector
extends RefCounted

const DIRECTOR_NAME := "scripts"

const Errors := preload("res://sim/errors.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


static func _py_truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0
		TYPE_STRING:
			return (v as String) != ""
		TYPE_ARRAY:
			return not (v as Array).is_empty()
		TYPE_DICTIONARY:
			return not (v as Dictionary).is_empty()
		_:
			return true


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## Python `value in list` with numeric-aware equality.
static func _array_has(list: Variant, value: Variant) -> bool:
	if typeof(list) != TYPE_ARRAY:
		return false
	for item in (list as Array):
		if _safe_eq(item, value):
			return true
	return false


## Flag truthiness for string flag ids (Python flags.get(key) truthiness).
static func _flag_value(flags: Dictionary, key_v: Variant) -> bool:
	if typeof(key_v) != TYPE_STRING:
		return false
	return _py_truthy(flags.get(key_v, null))


## Python `g["dead_set"] in world["sites"][world["map_id"]]["dead_sets"]`.
static func _dead_set_cleared(e, dead_set: Variant) -> bool:
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return false
	var world: Dictionary = world_v
	var map_id_v: Variant = world.get("map_id", null)
	var sites_v: Variant = world.get("sites", null)
	if typeof(map_id_v) != TYPE_STRING or typeof(sites_v) != TYPE_DICTIONARY:
		return false
	var sites: Dictionary = sites_v
	if not sites.has(map_id_v):
		return false
	var st_v: Variant = sites[map_id_v]
	if typeof(st_v) != TYPE_DICTIONARY:
		return false
	var dead_v: Variant = (st_v as Dictionary).get("dead_sets", null)
	if typeof(dead_v) != TYPE_ARRAY:
		return false
	return _array_has(dead_v, dead_set)


## Port of gates(e, g): all predicates must pass.
func gates(e, g) -> bool:
	if typeof(g) != TYPE_DICTIONARY:
		return false
	var gd: Dictionary = g
	var flags_v: Variant = e.s.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return false
	var flags: Dictionary = flags_v
	var flag_v: Variant = gd.get("flag", null)
	if _py_truthy(flag_v) and not _flag_value(flags, flag_v):
		return false
	var not_flag_v: Variant = gd.get("not_flag", null)
	if _py_truthy(not_flag_v) and _flag_value(flags, not_flag_v):
		return false
	var once_v: Variant = gd.get("once", null)
	if _py_truthy(once_v) and _flag_value(flags, once_v):
		return false
	var item_v: Variant = gd.get("item", null)
	if _py_truthy(item_v):
		if typeof(item_v) != TYPE_STRING or not Support.held(e, item_v):
			return false
	var not_item_v: Variant = gd.get("not_item", null)
	if _py_truthy(not_item_v):
		if typeof(not_item_v) == TYPE_STRING and Support.held(e, not_item_v):
			return false
	var dead_v: Variant = gd.get("dead_set", null)
	if _py_truthy(dead_v) and not _dead_set_cleared(e, dead_v):
		return false
	return true


## Port of run_square(e, site, x, y) row-matching half. Matching rows are
## T24-locked (DomainError runtime_module_not_ported); no matches run
## quests.update_score and return [].
func run_square(e, args: Dictionary = {}) -> Variant:
	var site_v: Variant = args.get("site", null)
	if typeof(site_v) != TYPE_STRING:
		return _bad_args(e, "site")
	var site: String = site_v
	var data_v: Variant = e.data
	if typeof(data_v) != TYPE_DICTIONARY:
		return _bad_args(e, "data")
	var rows_v: Variant = (data_v as Dictionary).get(site + "_scripts", null)
	if typeof(rows_v) != TYPE_ARRAY:
		return _bad_args(e, "'%s_scripts'" % site)
	var x_v: Variant = args.get("x", null)
	var y_v: Variant = args.get("y", null)
	var matched := false
	for row_v in (rows_v as Array):
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "script row")
		var row: Dictionary = row_v
		var at_v: Variant = row.get("at", null)
		if typeof(at_v) != TYPE_ARRAY or (at_v as Array).size() != 2:
			return _bad_args(e, "'at'")
		if not (
			_safe_eq((at_v as Array)[0], x_v)
			and _safe_eq((at_v as Array)[1], y_v)
		):
			continue
		if not row.has("if") or typeof(row["if"]) != TYPE_DICTIONARY:
			return _bad_args(e, "'if'")
		if gates(e, row["if"]):
			matched = true
			break
	if matched:
		return Errors.domain(e.current_verb, "runtime_module_not_ported")
	var upd: Variant = e.call_director("quests", "update_score", {})
	if _is_error(upd):
		return upd
	return []


## T24 lock stubs: before T23 existed these callers received the engine's
## module-not-ported DomainError; preserve that contract until T24 fills the
## full interpreter.
static func _not_ported(e) -> Dictionary:
	return Errors.domain(e.current_verb, "runtime_module_not_ported")


func execute(e, _args: Dictionary = {}) -> Variant:
	return _not_ported(e)


func prompt(e, _args: Dictionary = {}) -> Variant:
	return _not_ported(e)


func choose(e, _args: Dictionary = {}) -> Variant:
	return _not_ported(e)


func climax(e, _args: Dictionary = {}) -> Variant:
	return _not_ported(e)

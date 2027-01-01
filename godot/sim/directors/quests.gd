# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/quests.py slice through Task 24: update_score(e),
## infamy_tier(e), add_infamy(e, amount) (T19 score + T24 scripts dependency).
## Task 25 expands this file with filmon_consult, debrief and end_game.
## Handler convention: each verb/internal method takes (engine, args
## Dictionary) and returns an Array of events (or a scalar/int for the
## internal infamy_tier query) or a single error record; update_score mutates
## quest_score and returns [] like Python's None.
class_name QuestsDirector
extends RefCounted

const DIRECTOR_NAME := "quests"

const Errors := preload("res://sim/errors.gd")
const PyCompat := preload("res://sim/py_compat.gd")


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


## Python truthiness for flag values (null, false, 0, "", empty containers).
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


## Port of quests.infamy_tier(e): 0 at zero infamy, 1 below three, else 3.
## Returns an int (internal query) or 0 for malformed state; dispatch never
## routes a verb here.
func infamy_tier(e, _args: Dictionary = {}) -> int:
	var exp_v: Variant = e.s.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return 0
	var inf_v: Variant = (exp_v as Dictionary).get("infamy", null)
	if typeof(inf_v) not in [TYPE_INT, TYPE_FLOAT]:
		return 0
	if inf_v == 0:
		return 0
	if inf_v < 3:
		return 1
	return 3


## Port of quests.add_infamy(e, n): expedition.infamy += amount; returns []
## like Python's None. Malformed arguments return a bad_args record (Python's
## dispatch catches the TypeError and produces the same rejection).
func add_infamy(e, args: Dictionary = {}) -> Variant:
	if not args.has("amount"):
		return _bad_args(e, "add_infamy() missing 1 required positional argument: 'n'")
	var amount_v: Variant = args["amount"]
	var exp_v: Variant = e.s.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'expedition'")
	var exp: Dictionary = exp_v
	if not exp.has("infamy"):
		return _bad_args(e, "'infamy'")
	var inf_v: Variant = exp["infamy"]
	if typeof(amount_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(
			e,
			"unsupported operand type(s) for +=: 'int' and '%s'"
			% _py_type_name(amount_v),
		)
	if typeof(inf_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(
			e,
			"unsupported operand type(s) for +=: '%s' and '%s'"
			% [_py_type_name(inf_v), _py_type_name(amount_v)],
		)
	exp["infamy"] = inf_v + amount_v
	return []


## Port of quests.update_score(e): sum weights whose flag is truthy (the
## special "ending" weight counts when ending_good or ending_evil is set),
## then quest_score = min(100, raw * 100 // sum(weights)) with Python floor
## division.
func update_score(e, _args: Dictionary = {}) -> Array:
	var flags: Dictionary = e.s["flags"]
	var weights: Dictionary = e.rules["score_weights"]
	var raw := 0
	var total := 0
	for k in weights:
		var w: int = int(weights[k])
		total += w
		if _py_truthy(flags.get(k, null)):
			raw += w
		elif (
			typeof(k) == TYPE_STRING
			and k == "ending"
			and (
				_py_truthy(flags.get("ending_good", null))
				or _py_truthy(flags.get("ending_evil", null))
			)
		):
			raw += w
	e.s["quest_score"] = mini(100, PyCompat.py_floor_div(raw * 100, total))
	return []

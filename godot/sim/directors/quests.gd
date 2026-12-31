# Version: 0.2.0 | 2026-12-31
## Minimal port of src/cradle/engine/quests.py slice needed by Task 19:
## update_score(e) (flags -> weighted quest_score, capped at 100). Task 25
## expands this file with the remaining quest handlers. Handler convention:
## each verb method takes (engine, args Dictionary) and returns an Array of
## events or a single error record; update_score mutates quest_score and
## returns [] like Python's None.
class_name QuestsDirector
extends RefCounted

const DIRECTOR_NAME := "quests"

const PyCompat := preload("res://sim/py_compat.gd")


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

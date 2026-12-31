# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/infirmary.py: post and rest-house recovery
## (FR-TWN-004/FR-WLD-004, BR-11). Handler convention: stay(e, args) takes
## the engine and keyword args Dictionary and returns an Array of events or
## a single error record (Dictionary carrying __err__).
##
## Python truthiness applies to resthouse (falsy values stay free; non-bool
## truthy values charge like Python). Training.mp_growth and
## Timekeep.advance are library calls returning {} on success or an error
## record; both propagate unchanged so dispatch rolls the transaction back
## like Python's DomainError.
class_name InfirmaryDirector
extends RefCounted

const DIRECTOR_NAME := "infirmary"

const Body := preload("res://sim/body.gd")
const Events := preload("res://sim/events.gd")
const Support := preload("res://sim/support.gd")
const Timekeep := preload("res://sim/timekeep.gd")
const Training := preload("res://sim/directors/training.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Python truthiness: null, false, 0, "" and empty containers are falsy
## (GDScript bool() errors on null and treats containers as always truthy).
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


func stay(e, args: Dictionary = {}) -> Variant:
	if _py_truthy(args.get("resthouse", false)):
		var exp: Dictionary = e.s["expedition"]
		var cost: int = int(e.rules["rest_cost"])
		var err: Dictionary = Support.require(
			int(exp["treasury"]) >= cost, e.text("afford")
		)
		if not err.is_empty():
			return err
		exp["treasury"] = int(exp["treasury"]) - cost
	for row in Support.party(e, true):
		var m: Dictionary = row
		var growth: Variant = Training.mp_growth(e, m)
		if _is_error(growth):
			return growth
		m["mp_cur"] = m["mp_max"]
		Body.heal(e, m, m["hp_max"], 2)
	var advanced: Variant = Timekeep.advance(e, int(e.rules["rest_days"]))
	if _is_error(advanced):
		return advanced
	return [Events.state({"rested": true})]

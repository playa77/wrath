# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/timekeep.py: calendar day costs and aging
## decline thresholds (OQ-6). Static RefCounted library with no dispatched
## verbs; trail/sites/infirmary call advance() directly like Body.
##
## Python mutates the aggregate in place and raises DomainError from
## e.lookup on a bad strain; the port returns a DomainError record for
## callers to propagate (dispatch rolls the transaction back) and {} on
## success. Mutation order matches Python exactly, so a lookup error stops
## the remaining work at the same point as the Python exception.
##
## Calendar day costs per OQ-6 (trail/swamp/escarpment/river, site
## per-10-moves, infirmary/rest-house 7, camp 1; 30-day months, 360-day
## years) live in rules/callers, not here, matching timekeep.py.
class_name Timekeep
extends RefCounted

const Errors := preload("res://sim/errors.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


static func advance(e, days) -> Variant:
	var span: int = int(days)
	e.s["clock_days"] = int(e.s["clock_days"]) + span
	if e.s["phase"] != "post":
		e.s["expedition"]["time_out_days"] = (
			int(e.s["expedition"]["time_out_days"]) + span
		)
	var year_days: int = int(e.rules["year_days"])
	var physical: Array = e.rules["decline_physical"]
	for row in Support.party(e):
		var m: Dictionary = row
		m["age_days"] = int(m["age_days"]) + span
		var st_v: Variant = e.lookup("strains", m["strain"])
		if _is_error(st_v):
			return st_v
		var st: Dictionary = st_v
		var years: float = PyCompat.py_div(int(m["age_days"]), year_days)
		var marks: Array = st["decline_marks"]
		var lifespan: float = float(st["lifespan_years"])
		var reached := 0
		for mark in marks:
			if years >= lifespan * float(mark):
				reached += 1
		var applied: int = int(m["decline_applied"])
		for stage in range(applied, reached):
			if stage < 0 or stage >= physical.size():
				return Errors.domain(
					"", e.text("bad_args") + " list index out of range"
				)
			var decay: int = int(physical[stage])
			for attr in ["str", "dex", "con"]:
				m["attrs"][attr] = maxi(1, int(m["attrs"][attr]) - decay)
			if stage == marks.size() - 1:
				for attr in ["int", "cha"]:
					m["attrs"][attr] = maxi(1, int(m["attrs"][attr]) - 1)
		m["decline_applied"] = reached
	return {}

# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/body.py (BR-30/31): six-area damage, death,
## vital progression, vital-first cures and ballistics area rolls.
##
## Static RefCounted library with no dispatched verbs and no director entry;
## consumers are combat (T21), feats (T22), infirmary (T18), outfitter,
## scripts (T24), sites, trail and tribunal. Function names, argument order
## and verdicts match the Python source.
##
## Error convention: Python's body.can_act calls require(), which raises
## DomainError("", reason). The port returns that error record (see
## errors.gd) when rejected and {} (falsy) when allowed; callers check
## `not err.is_empty()` and propagate the record unchanged.
##
## Dictionary key order is the save-format contract: fresh() and the area
## updates keep body_areas rule order and sev/dmg_taken field order.
class_name Body
extends RefCounted

const Errors := preload("res://sim/errors.gd")
const PyCompat := preload("res://sim/py_compat.gd")


## Python truthiness for optional Variant fields (null, false, 0, "" and
## empty containers are falsy; GDScript bool() errors on null and treats
## containers as always truthy).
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


## Python `v == s` guarded across types (GDScript cross-type == can raise).
static func _str_is(v: Variant, s: String) -> bool:
	return typeof(v) == TYPE_STRING and (v as String) == s


## Fresh six-area body over rules.body_areas, in rule order; each entry is
## {sev: "ok", dmg_taken: 0} in that key order.
static func fresh(e) -> Dictionary:
	var out: Dictionary = {}
	for area in e.rules["body_areas"]:
		out[area] = {"sev": "ok", "dmg_taken": 0}
	return out


## Damage one member by amount; optional area takes body damage and
## advances sev along ok -> injured -> broken -> gone using fractions of
## hp_max and the rules body_thresholds. Death at hp 0 or head/torso gone;
## foes fall unconscious at the unconscious_threshold, others go down at
## down_threshold; hollowed is preserved above down. status mirrors vital
## when present.
static func apply_damage(e, m, amount, area = null) -> void:
	amount = maxi(0, int(amount))
	m["hp_cur"] = maxi(0, int(m["hp_cur"]) - amount)
	if _py_truthy(area):
		var a: Dictionary = m["body"][area]
		a["dmg_taken"] = int(a["dmg_taken"]) + amount
		var thresholds: Array = e.rules["body_thresholds"]
		var broken: float = float(thresholds[0])
		var gone: float = float(thresholds[1])
		var fraction: float = PyCompat.py_div(int(a["dmg_taken"]), int(m["hp_max"]))
		if fraction >= gone:
			a["sev"] = "gone"
		elif fraction >= broken:
			a["sev"] = "broken"
		elif amount != 0:
			a["sev"] = "injured"
	var body: Dictionary = m["body"]
	if (
		int(m["hp_cur"]) == 0
		or body["head"]["sev"] == "gone"
		or body["torso"]["sev"] == "gone"
	):
		m["vital"] = "dead"
		m["hp_cur"] = 0
	elif (
		_str_is(m.get("ref"), "foe")
		and int(m["hp_cur"])
		<= int(m["hp_max"]) * float(e.rules["unconscious_threshold"])
	):
		m["vital"] = "unconscious"
	elif (
		int(m["hp_cur"])
		<= int(m["hp_max"]) * float(e.rules["down_threshold"])
	):
		m["vital"] = "down"
	elif m["vital"] != "hollowed":
		m["vital"] = "okay"
	if m.has("status"):
		m["status"] = m["vital"]


## Heal amount HP (capped at hp_max) and spend the tier's cure budget
## ([0, 1, 2, 3, 6]) across rules.cure_order, most vital area first. A
## broken area costs 2 and a gone area costs 3; partial cures rewrite
## sev and dmg_taken to the partial state. Dead members are untouched.
## Above down_threshold, vital becomes okay unless frozen is truthy.
static func heal(e, m, amount, tier = 0) -> void:
	if m["vital"] == "dead":
		return
	m["hp_cur"] = mini(int(m["hp_max"]), int(m["hp_cur"]) + int(amount))
	var budget: int = int([0, 1, 2, 3, 6][int(tier)])
	var costs: Dictionary = {"ok": 0, "injured": 1, "broken": 2, "gone": 3}
	var sev_names: Array = ["ok", "injured", "broken", "gone"]
	for area in e.rules["cure_order"]:
		var a: Dictionary = m["body"][area]
		var cost: int = int(costs[a["sev"]])
		if cost != 0 and budget != 0:
			var spent: int = mini(cost, budget)
			var remaining: int = cost - spent
			budget -= spent
			a["sev"] = sev_names[remaining]
			if remaining == 0:
				a["dmg_taken"] = 0
			elif remaining == 1:
				a["dmg_taken"] = 1
			else:
				a["dmg_taken"] = maxi(
					1,
					int(
						int(m["hp_max"])
						* float(e.rules["body_thresholds"][0])
					)
				)
	if (
		int(m["hp_cur"]) > int(m["hp_max"]) * float(e.rules["down_threshold"])
		and not _py_truthy(m.get("frozen", false))
	):
		m["vital"] = "okay"


## Action legality gates in Python order: dead/unconscious; a broken or
## gone right arm forces tactic == "parry"; firing requires all four limbs
## not broken/gone. Returns {} when allowed, else Errors.domain("", reason)
## with reason already mapped through e.text().
static func can_act(e, m, tactic) -> Dictionary:
	var vital: Variant = m["vital"]
	if _str_is(vital, "dead") or _str_is(vital, "unconscious"):
		return Errors.domain("", e.text("dead"))
	var body: Dictionary = m["body"]
	var arm_r_sev: Variant = body["arm_r"]["sev"]
	if _str_is(arm_r_sev, "broken") or _str_is(arm_r_sev, "gone"):
		if not _str_is(tactic, "parry"):
			return Errors.domain("", e.text("parry_only"))
	if _str_is(tactic, "fire"):
		for area in ["arm_l", "arm_r", "leg_l", "leg_r"]:
			var sev: Variant = body[area]["sev"]
			if _str_is(sev, "broken") or _str_is(sev, "gone"):
				return Errors.domain("", e.text("cannot_fire"))
	return {}


## Weighted hit-area roll for a ballistics kind: one d100 draw, then
## zip(rules.body_areas, rules.ballistics[kind]) cumulative weights with
## inclusive <=; weights shorter than body_areas stop at the shorter side,
## and a roll beyond every weight falls back to the last body area.
static func roll_area(e, kind) -> Variant:
	var weights: Array = e.rules["ballistics"][kind]
	var roll: int = int(e.rng.d100())
	var total: float = 0.0
	var areas: Array = e.rules["body_areas"]
	for i in mini(areas.size(), weights.size()):
		total += float(weights[i])
		if roll <= total:
			return areas[i]
	return areas[areas.size() - 1]

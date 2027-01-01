# Version: 0.2.0 | 2026-12-31
## Body library unit tests (Task 17): port of src/cradle/engine/body.py
## (six-area damage, thresholds, vital progression, BR-30 vital-first cures,
## can_act limb/right-arm gates, ballistics area rolls).
##
## Pure helpers are exercised on hand-built member dictionaries under a real
## seed-7 engine (rules/rng/text/data), with engine state and RNG asserted
## untouched outside the explicit roll_area draw tests. Dispatch-level
## behavior is NOT locked here: T21 combat locks attack/fire/parry area rolls
## and can_act rejections through combat traces; T18 infirmary locks the
## stay heal/event flow; T22 feats locks feat heals/damage; T24 scripts locks
## script damage/heal effects.
extends "res://tests/harness/base_test.gd"

const Body := preload("res://sim/body.gd")
const CradleEngine := preload("res://sim/engine.gd")
const Errors := preload("res://sim/errors.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const Rng := preload("res://sim/rng.gd")

## Controlled d100 for boundary/fallback probes (counts calls so tests can
## assert roll_area draws exactly once).
class FixedRng extends RefCounted:
	var value: int
	var calls := 0

	func _init(v: int) -> void:
		value = v

	func d100() -> int:
		calls += 1
		return value


## Minimal engine stand-in for controlled-roll probes; carries the real
## engine's read-only rules dictionary or a duplicated custom copy.
class Probe extends RefCounted:
	var rules: Dictionary
	var rng

	func _init(r: Dictionary, g) -> void:
		rules = r
		rng = g


var _home_seq := 0


func _home(tag: String) -> String:
	_home_seq += 1
	var rel := "user://tmp-t17-%s-%d-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec(), _home_seq
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _engine(tag: String) -> CradleEngine:
	return CradleEngine.build_engine(7, _home(tag))


## Hand-built member with the fields body.py reads (hp_cur/hp_max/body/vital).
func _member(e, hp_max: int = 100, hp_cur: int = -1, vital: String = "okay") -> Dictionary:
	if hp_cur < 0:
		hp_cur = hp_max
	return {
		"hp_cur": hp_cur,
		"hp_max": hp_max,
		"body": Body.fresh(e),
		"vital": vital,
	}


func _set_area(m: Dictionary, area: String, sev: String, dmg: int) -> void:
	m["body"][area]["sev"] = sev
	m["body"][area]["dmg_taken"] = dmg


## Independent ballistics reference: zip(body_areas, weights), first area
## whose cumulative weight reaches roll, otherwise the last body area.
func _expected_area(rules: Dictionary, kind, roll: int) -> String:
	var weights: Array = rules["ballistics"][kind]
	var areas: Array = rules["body_areas"]
	var total := 0.0
	for i in mini(areas.size(), weights.size()):
		total += float(weights[i])
		if roll <= total:
			return areas[i]
	return areas[areas.size() - 1]


# --- fresh -------------------------------------------------------------------


func test_fresh_body_order_and_defaults() -> void:
	var e := _engine("fresh")
	var body: Dictionary = Body.fresh(e)
	t.eq(
		e.rules["body_areas"],
		["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"],
		"shipped rules.body_areas order"
	)
	t.eq(body.keys(), e.rules["body_areas"], "fresh keys follow rules.body_areas order")
	for area in body:
		t.eq(body[area].keys(), ["sev", "dmg_taken"], "area entry key order")
		t.eq(body[area], {"sev": "ok", "dmg_taken": 0}, "fresh defaults for " + str(area))
	var other: Dictionary = Body.fresh(e)
	other["head"]["sev"] = "gone"
	t.eq(body["head"]["sev"], "ok", "fresh returns independent per-call maps")


func test_pure_helpers_leave_engine_state_and_rng_untouched() -> void:
	var e := _engine("pure")
	var s_before := PyJson.dumps(e.s)
	var rng_before := PyJson.dumps(e.rng.state())
	var log_before: int = e.rng.log.size()
	var m := _member(e)
	var _fresh: Dictionary = Body.fresh(e)
	Body.apply_damage(e, m, 10, "head")
	Body.heal(e, m, 5, 1)
	Body.can_act(e, m, "attack")
	Body.can_act(e, m, "fire")
	t.eq(PyJson.dumps(e.s), s_before, "engine state byte-identical")
	t.eq(PyJson.dumps(e.rng.state()), rng_before, "rng state byte-identical")
	t.eq(e.rng.log.size(), log_before, "no draws consumed")


# --- apply_damage ------------------------------------------------------------


func test_apply_damage_amount_clamp() -> void:
	var e := _engine("clamp")
	var m := _member(e, 100, 100)
	Body.apply_damage(e, m, -5, "head")
	t.eq(m["hp_cur"], 100, "negative amount clamps to zero")
	t.eq(m["body"], Body.fresh(e), "negative amount adds no damage")
	t.eq(m["vital"], "okay")
	Body.apply_damage(e, m, 0, "head")
	t.eq(m["hp_cur"], 100, "zero amount leaves hp")
	t.eq(m["body"]["head"], {"sev": "ok", "dmg_taken": 0}, "zero amount leaves body")
	var low := _member(e, 100, 5)
	Body.apply_damage(e, low, 10, "arm_l")
	t.eq(low["hp_cur"], 0, "hp floors at zero")
	t.eq(low["vital"], "dead", "hp zero is dead")
	var over := _member(e, 100, 3)
	Body.apply_damage(e, over, 100)
	t.eq(over["hp_cur"], 0, "overkill floors hp at zero")
	t.eq(over["vital"], "dead")
	var frac := _member(e, 100, 100)
	Body.apply_damage(e, frac, 5.9, "head")
	t.eq(frac["hp_cur"], 95, "non-integral amount truncates via int()")
	t.eq(frac["body"]["head"], {"sev": "injured", "dmg_taken": 5})
	var down := _member(e, 100, 100, "down")
	Body.apply_damage(e, down, 0)
	t.eq(down["vital"], "okay", "zero amount still runs vital progression")


func test_apply_damage_area_thresholds() -> void:
	var e := _engine("thresholds")
	var broken: float = float(e.rules["body_thresholds"][0])
	var gone: float = float(e.rules["body_thresholds"][1])
	t.eq(broken, 0.25, "shipped broken threshold")
	t.eq(gone, 0.5, "shipped gone threshold")
	var m := _member(e, 100, 100)
	Body.apply_damage(e, m, 10, "arm_l")
	t.eq(m["hp_cur"], 90)
	t.eq(m["body"]["arm_l"], {"sev": "injured", "dmg_taken": 10}, "10/100 injured")
	t.eq(m["body"]["head"], {"sev": "ok", "dmg_taken": 0}, "other areas untouched")
	t.eq(m["vital"], "okay")
	Body.apply_damage(e, m, 14, "arm_l")
	t.eq(m["body"]["arm_l"], {"sev": "injured", "dmg_taken": 24}, "24/100 below broken")
	Body.apply_damage(e, m, 0, "arm_l")
	t.eq(m["body"]["arm_l"], {"sev": "injured", "dmg_taken": 24}, "amount 0 keeps prior sev")
	t.eq(m["body"]["arm_l"].keys(), ["sev", "dmg_taken"], "entry key order preserved")
	t.eq(m["hp_cur"], 76)
	Body.apply_damage(e, m, 1, "arm_l")
	t.eq(m["body"]["arm_l"], {"sev": "broken", "dmg_taken": 25}, "25/100 exact broken")
	Body.apply_damage(e, m, 0, "arm_l")
	t.eq(m["body"]["arm_l"], {"sev": "broken", "dmg_taken": 25}, "amount 0 keeps broken")
	Body.apply_damage(e, m, 24, "arm_l")
	t.eq(m["body"]["arm_l"], {"sev": "broken", "dmg_taken": 49}, "49/100 still broken")
	Body.apply_damage(e, m, 1, "arm_l")
	t.eq(m["body"]["arm_l"], {"sev": "gone", "dmg_taken": 50}, "50/100 exact gone")
	t.eq(m["vital"], "okay", "arm_l gone is not lethal")
	# true division (not raw int division): 25/100 == 0.25 and 50/100 == 0.50
	var hurt := _member(e, 100, 30)
	Body.apply_damage(e, hurt, 25, "arm_r")
	t.eq(hurt["hp_cur"], 5)
	t.eq(hurt["body"]["arm_r"], {"sev": "broken", "dmg_taken": 25}, "fraction uses hp_max")
	t.eq(hurt["vital"], "down")
	# per-area independence
	var multi := _member(e, 100, 100)
	Body.apply_damage(e, multi, 10, "head")
	Body.apply_damage(e, multi, 20, "leg_l")
	t.eq(multi["body"]["head"], {"sev": "injured", "dmg_taken": 10})
	t.eq(multi["body"]["leg_l"], {"sev": "injured", "dmg_taken": 20})
	t.eq(multi["body"]["torso"], {"sev": "ok", "dmg_taken": 0})


func test_apply_damage_death_rules() -> void:
	var e := _engine("death")
	var m := _member(e, 100, 10)
	Body.apply_damage(e, m, 10, "arm_l")
	t.eq(m["hp_cur"], 0)
	t.eq(m["vital"], "dead", "hp zero is dead")
	var h := _member(e, 100, 100)
	Body.apply_damage(e, h, 50, "head")
	t.eq(h["body"]["head"], {"sev": "gone", "dmg_taken": 50})
	t.eq(h["hp_cur"], 0, "head gone zeroes hp_cur")
	t.eq(h["vital"], "dead", "head gone is dead")
	var torso_m := _member(e, 100, 100)
	Body.apply_damage(e, torso_m, 50, "torso")
	t.eq(torso_m["body"]["torso"], {"sev": "gone", "dmg_taken": 50})
	t.eq(torso_m["hp_cur"], 0, "torso gone zeroes hp_cur")
	t.eq(torso_m["vital"], "dead", "torso gone is dead")
	var arm := _member(e, 100, 100)
	Body.apply_damage(e, arm, 50, "arm_l")
	t.eq(arm["body"]["arm_l"], {"sev": "gone", "dmg_taken": 50})
	t.eq(arm["hp_cur"], 50)
	t.eq(arm["vital"], "okay", "gone limb does not kill")
	var leg := _member(e, 100, 100)
	Body.apply_damage(e, leg, 50, "leg_r")
	t.eq(leg["vital"], "okay", "gone leg does not kill")
	t.eq(leg["hp_cur"], 50)
	var broken := _member(e, 100, 100)
	Body.apply_damage(e, broken, 25, "head")
	Body.apply_damage(e, broken, 25, "torso")
	t.eq(broken["body"]["head"]["sev"], "broken")
	t.eq(broken["body"]["torso"]["sev"], "broken")
	t.eq(broken["hp_cur"], 50)
	t.eq(broken["vital"], "okay", "broken head/torso are not lethal")


func test_apply_damage_foe_unconscious_and_down() -> void:
	var e := _engine("vital")
	var down: float = float(e.rules["down_threshold"])
	var unc: float = float(e.rules["unconscious_threshold"])
	t.eq(down, 0.25, "shipped down threshold")
	t.eq(unc, 0.05, "shipped unconscious threshold")
	var m := _member(e, 100, 100)
	Body.apply_damage(e, m, 74)
	t.eq(m["hp_cur"], 26)
	t.eq(m["vital"], "okay")
	Body.apply_damage(e, m, 1)
	t.eq(m["hp_cur"], 25)
	t.eq(m["vital"], "down", "25/100 exact down boundary (<=)")
	var non_foe := _member(e, 100, 100)
	Body.apply_damage(e, non_foe, 95)
	t.eq(non_foe["hp_cur"], 5)
	t.eq(non_foe["vital"], "down", "non-foe at 5% never unconscious")
	var friend := _member(e, 100, 100)
	friend["ref"] = "friend"
	Body.apply_damage(e, friend, 95)
	t.eq(friend["vital"], "down", "non-foe ref stays down")
	var foe := _member(e, 100, 100)
	foe["ref"] = "foe"
	Body.apply_damage(e, foe, 100 - 6)
	t.eq(foe["hp_cur"], 6)
	t.eq(foe["vital"], "down", "foe above 5% is down")
	Body.apply_damage(e, foe, 1)
	t.eq(foe["hp_cur"], 5)
	t.eq(foe["vital"], "unconscious", "foe at 5% exact (<=) is unconscious")
	var foe2 := _member(e, 100, 100)
	foe2["ref"] = "foe"
	Body.apply_damage(e, foe2, 10)
	t.eq(foe2["vital"], "okay", "foe above down threshold is okay")
	Body.apply_damage(e, foe2, 90)
	t.eq(foe2["hp_cur"], 0)
	t.eq(foe2["vital"], "dead", "death overrides unconscious")


func test_apply_damage_hollowed_and_status() -> void:
	var e := _engine("hollowed")
	var h := _member(e, 100, 100, "hollowed")
	Body.apply_damage(e, h, 10, "head")
	t.eq(h["hp_cur"], 90)
	t.eq(h["vital"], "hollowed", "hollowed preserved above down threshold")
	h["status"] = "stale"
	Body.apply_damage(e, h, 1, "head")
	t.eq(h["status"], "hollowed", "status mirrors hollowed")
	Body.apply_damage(e, h, 65)
	t.eq(h["hp_cur"], 24)
	t.eq(h["vital"], "down", "down replaces hollowed at threshold")
	t.eq(h["status"], "down")
	var m := _member(e, 100, 100)
	m["status"] = "okay"
	Body.apply_damage(e, m, 10)
	t.eq(m["status"], "okay")
	Body.apply_damage(e, m, 80)
	t.eq(m["status"], "down", "status mirrors down")
	var foe := _member(e, 100, 100)
	foe["ref"] = "foe"
	foe["status"] = "okay"
	Body.apply_damage(e, foe, 95)
	t.eq(foe["status"], "unconscious", "status mirrors unconscious")
	Body.apply_damage(e, foe, 5)
	t.eq(foe["status"], "dead", "status mirrors dead")
	var no_status := _member(e, 100, 100)
	Body.apply_damage(e, no_status, 10)
	t.is_true(not no_status.has("status"), "absent status key is not added")
	# null/empty/falsy area skips body updates but still damages hp
	var skip := _member(e, 100, 100)
	Body.apply_damage(e, skip, 10)
	Body.apply_damage(e, skip, 10, "")
	Body.apply_damage(e, skip, 10, 0)
	t.eq(skip["hp_cur"], 70)
	t.eq(skip["body"], Body.fresh(e), "falsy area leaves body untouched")
	for area in skip["body"]:
		t.eq(skip["body"][area].keys(), ["sev", "dmg_taken"], "key order preserved")


# --- heal --------------------------------------------------------------------


func test_heal_dead_noop_and_hp_cap() -> void:
	var e := _engine("healbasic")
	var dead := _member(e, 100, 0, "dead")
	_set_area(dead, "head", "gone", 50)
	dead["status"] = "dead"
	var before := PyJson.dumps(dead)
	Body.heal(e, dead, 50, 2)
	t.eq(PyJson.dumps(dead), before, "dead member heal is a no-op")
	var m := _member(e, 100, 90)
	Body.heal(e, m, 50, 0)
	t.eq(m["hp_cur"], 100, "hp capped at hp_max")
	t.eq(m["body"], Body.fresh(e), "tier 0 leaves areas untouched")
	var low := _member(e, 100, 10, "down")
	Body.heal(e, low, 5, 0)
	t.eq(low["hp_cur"], 15)
	t.eq(low["vital"], "down", "still not above down threshold")
	var edge := _member(e, 100, 10, "down")
	Body.heal(e, edge, 15, 0)
	t.eq(edge["hp_cur"], 25)
	t.eq(edge["vital"], "down", "strict > down threshold required for okay")


func test_heal_tier_budgets_and_cure_order() -> void:
	var e := _engine("healbudget")
	var broken: float = float(e.rules["body_thresholds"][0])
	t.eq(
		e.rules["cure_order"],
		["head", "torso", "arm_r", "arm_l", "leg_r", "leg_l"],
		"shipped cure_order"
	)
	# tier 0 budget 0
	var m0 := _member(e)
	_set_area(m0, "head", "injured", 1)
	_set_area(m0, "torso", "broken", 2)
	_set_area(m0, "arm_r", "gone", 3)
	var body_before: Dictionary = m0["body"].duplicate(true)
	Body.heal(e, m0, 0, 0)
	t.eq(m0["body"], body_before, "tier 0 budget 0 cures nothing")

	# tier 1 budget 1: head first (most vital cure_order)
	var m1 := _member(e)
	for area in ["head", "torso", "arm_r", "arm_l", "leg_r", "leg_l"]:
		_set_area(m1, area, "injured", 1)
	Body.heal(e, m1, 0, 1)
	t.eq(m1["body"]["head"], {"sev": "ok", "dmg_taken": 0}, "head cured first")
	t.eq(m1["body"]["head"].keys(), ["sev", "dmg_taken"], "healed key order")
	for area in ["torso", "arm_r", "arm_l", "leg_r", "leg_l"]:
		t.eq(m1["body"][area], {"sev": "injured", "dmg_taken": 1}, str(area) + " waits")

	# arm_r precedes arm_l; leg_r precedes leg_l
	var m2 := _member(e)
	_set_area(m2, "arm_r", "injured", 1)
	_set_area(m2, "arm_l", "injured", 1)
	Body.heal(e, m2, 0, 1)
	t.eq(m2["body"]["arm_r"], {"sev": "ok", "dmg_taken": 0}, "arm_r before arm_l")
	t.eq(m2["body"]["arm_l"], {"sev": "injured", "dmg_taken": 1})
	var m3 := _member(e)
	_set_area(m3, "leg_r", "injured", 1)
	_set_area(m3, "leg_l", "injured", 1)
	Body.heal(e, m3, 0, 1)
	t.eq(m3["body"]["leg_r"], {"sev": "ok", "dmg_taken": 0}, "leg_r before leg_l")
	t.eq(m3["body"]["leg_l"], {"sev": "injured", "dmg_taken": 1})
	var m_torso := _member(e)
	_set_area(m_torso, "torso", "injured", 1)
	_set_area(m_torso, "arm_r", "injured", 1)
	Body.heal(e, m_torso, 0, 1)
	t.eq(m_torso["body"]["torso"], {"sev": "ok", "dmg_taken": 0}, "torso before arm_r")
	t.eq(m_torso["body"]["arm_r"], {"sev": "injured", "dmg_taken": 1})
	var m_arm_l := _member(e)
	_set_area(m_arm_l, "arm_l", "injured", 1)
	_set_area(m_arm_l, "leg_r", "injured", 1)
	Body.heal(e, m_arm_l, 0, 1)
	t.eq(m_arm_l["body"]["arm_l"], {"sev": "ok", "dmg_taken": 0}, "arm_l before leg_r")
	t.eq(m_arm_l["body"]["leg_r"], {"sev": "injured", "dmg_taken": 1})

	# tier 2 budget 2
	var m4 := _member(e)
	_set_area(m4, "head", "injured", 1)
	_set_area(m4, "torso", "injured", 1)
	_set_area(m4, "arm_l", "injured", 1)
	Body.heal(e, m4, 0, 2)
	t.eq(m4["body"]["head"], {"sev": "ok", "dmg_taken": 0})
	t.eq(m4["body"]["torso"], {"sev": "ok", "dmg_taken": 0})
	t.eq(m4["body"]["arm_l"], {"sev": "injured", "dmg_taken": 1}, "third injury waits")
	var m5 := _member(e)
	_set_area(m5, "torso", "broken", 25)
	Body.heal(e, m5, 0, 2)
	t.eq(m5["body"]["torso"], {"sev": "ok", "dmg_taken": 0}, "broken cost 2 cured at tier 2")
	var m6 := _member(e)
	_set_area(m6, "arm_r", "gone", 50)
	Body.heal(e, m6, 0, 2)
	t.eq(
		m6["body"]["arm_r"],
		{"sev": "injured", "dmg_taken": 1},
		"gone cost 3 with budget 2 -> injured/1"
	)

	# tier 3 budget 3
	var m7 := _member(e)
	_set_area(m7, "arm_r", "gone", 50)
	Body.heal(e, m7, 0, 3)
	t.eq(m7["body"]["arm_r"], {"sev": "ok", "dmg_taken": 0}, "gone cost 3 cured at tier 3")
	var m8 := _member(e)
	_set_area(m8, "head", "broken", 25)
	_set_area(m8, "torso", "injured", 1)
	_set_area(m8, "arm_l", "injured", 1)
	Body.heal(e, m8, 0, 3)
	t.eq(m8["body"]["head"], {"sev": "ok", "dmg_taken": 0})
	t.eq(m8["body"]["torso"], {"sev": "ok", "dmg_taken": 0})
	t.eq(m8["body"]["arm_l"], {"sev": "injured", "dmg_taken": 1}, "budget exhausted")

	# tier 4 budget 6
	var m9 := _member(e)
	_set_area(m9, "arm_r", "gone", 50)
	_set_area(m9, "arm_l", "injured", 1)
	_set_area(m9, "leg_r", "broken", 25)
	_set_area(m9, "leg_l", "injured", 1)
	Body.heal(e, m9, 0, 4)
	t.eq(m9["body"]["arm_r"], {"sev": "ok", "dmg_taken": 0}, "tier 4 cures gone arm_r")
	t.eq(m9["body"]["arm_l"], {"sev": "ok", "dmg_taken": 0})
	t.eq(m9["body"]["leg_r"], {"sev": "ok", "dmg_taken": 0})
	t.eq(m9["body"]["leg_l"], {"sev": "injured", "dmg_taken": 1}, "leg_l beyond budget 6")

	# partial cures: remaining 2 -> broken + threshold dmg; remaining 1 -> injured/1
	var m10 := _member(e, 100, 100)
	_set_area(m10, "arm_r", "gone", 50)
	Body.heal(e, m10, 0, 1)
	t.eq(
		m10["body"]["arm_r"],
		{"sev": "broken", "dmg_taken": int(100 * broken)},
		"gone with budget 1 -> broken at threshold damage"
	)
	t.eq(m10["body"]["arm_r"].keys(), ["sev", "dmg_taken"], "partial-cure key order")
	var m11 := _member(e, 2, 2)
	_set_area(m11, "arm_r", "gone", 3)
	Body.heal(e, m11, 0, 1)
	t.eq(
		m11["body"]["arm_r"],
		{"sev": "broken", "dmg_taken": 1},
		"max(1, int(hp_max * broken)) floors at 1"
	)
	var m12 := _member(e, 100, 100)
	_set_area(m12, "torso", "broken", 25)
	Body.heal(e, m12, 0, 1)
	t.eq(
		m12["body"]["torso"],
		{"sev": "injured", "dmg_taken": 1},
		"broken with budget 1 -> injured/1"
	)


func test_heal_final_vital_and_frozen() -> void:
	var e := _engine("healvital")
	var m := _member(e, 100, 10, "down")
	Body.heal(e, m, 20, 0)
	t.eq(m["hp_cur"], 30)
	t.eq(m["vital"], "okay", "above down threshold becomes okay")
	var unc := _member(e, 100, 10, "unconscious")
	Body.heal(e, unc, 20, 0)
	t.eq(unc["vital"], "okay", "heal is allowed from unconscious")
	var hol := _member(e, 100, 10, "hollowed")
	Body.heal(e, hol, 20, 0)
	t.eq(hol["vital"], "okay", "heal above down threshold sets okay from hollowed")
	# truthy frozen blocks the vital transition, still heals hp and areas
	for val in [true, 1, "yes", [1]]:
		var f := _member(e, 100, 10, "down")
		f["frozen"] = val
		_set_area(f, "head", "injured", 1)
		Body.heal(e, f, 20, 1)
		t.eq(f["hp_cur"], 30, "frozen still heals hp: " + str(val))
		t.eq(
			f["body"]["head"],
			{"sev": "ok", "dmg_taken": 0},
			"frozen still cures areas: " + str(val)
		)
		t.eq(f["vital"], "down", "frozen blocks vital change: " + str(val))
	# falsy frozen values allow the vital transition
	for val in [null, false, 0, "", []]:
		var u := _member(e, 100, 10, "down")
		u["frozen"] = val
		Body.heal(e, u, 20, 0)
		t.eq(u["vital"], "okay", "falsy frozen allows okay: " + str(val))
	var missing := _member(e, 100, 10, "down")
	Body.heal(e, missing, 20, 0)
	t.eq(missing["vital"], "okay", "missing frozen allows okay")


# --- can_act -----------------------------------------------------------------


func test_can_act_gates_and_reasons() -> void:
	var e := _engine("canact")
	t.eq(e.text("dead"), "This member cannot act.", "dead text")
	t.eq(e.text("parry_only"), "The right arm permits only Parry.", "parry_only text")
	t.eq(e.text("cannot_fire"), "An injured limb prevents firing.", "cannot_fire text")
	var ok := _member(e)
	t.eq(Body.can_act(e, ok, "attack"), {}, "healthy member may attack")
	t.eq(Body.can_act(e, ok, "parry"), {}, "healthy member may parry")
	t.eq(Body.can_act(e, ok, "fire"), {}, "healthy member may fire")
	t.eq(Body.can_act(e, ok, null), {}, "non-string tactic passes when unconstrained")

	# dead / unconscious
	for vital in ["dead", "unconscious"]:
		var m := _member(e)
		m["vital"] = vital
		var rec: Dictionary = Body.can_act(e, m, "attack")
		t.eq(
			rec,
			Errors.domain("", e.text("dead")),
			str(vital) + " rejected with dead record"
		)
		t.eq(rec["__err__"], "DomainError", "error record kind")
		t.eq(rec["verb"], "", "error record verb")
		t.eq(rec["reason"], "This member cannot act.", "error record reason")

	# arm_r broken/gone: parry allowed, everything else parry_only
	for sev in ["broken", "gone"]:
		var m := _member(e)
		_set_area(m, "arm_r", sev, 50)
		t.eq(Body.can_act(e, m, "parry"), {}, str(sev) + " arm_r allows parry")
		var rec: Dictionary = Body.can_act(e, m, "attack")
		t.eq(
			rec,
			Errors.domain("", e.text("parry_only")),
			str(sev) + " arm_r rejects attack"
		)
		t.eq(rec["reason"], "The right arm permits only Parry.", "parry_only reason")
		t.eq(
			Body.can_act(e, m, "fire"),
			Errors.domain("", e.text("parry_only")),
			str(sev) + " arm_r rejects fire with parry_only (gate order)"
		)

	# arm_r injured / arm_l broken do not force parry
	var inj := _member(e)
	_set_area(inj, "arm_r", "injured", 10)
	t.eq(Body.can_act(e, inj, "attack"), {}, "injured arm_r allows attack")
	t.eq(Body.can_act(e, inj, "fire"), {}, "injured arm_r allows fire")
	var arm_l := _member(e)
	_set_area(arm_l, "arm_l", "broken", 25)
	t.eq(Body.can_act(e, arm_l, "attack"), {}, "arm_l broken does not force parry")
	var rec_l: Dictionary = Body.can_act(e, arm_l, "fire")
	t.eq(
		rec_l,
		Errors.domain("", e.text("cannot_fire")),
		"arm_l broken rejects fire"
	)
	t.eq(rec_l["reason"], "An injured limb prevents firing.", "cannot_fire reason")

	# fire: broken/gone limbs reject; arm_r uses parry_only gate first
	for area in ["arm_l", "arm_r", "leg_l", "leg_r"]:
		for sev in ["broken", "gone"]:
			var m := _member(e)
			_set_area(m, area, sev, 50)
			var got: Dictionary = Body.can_act(e, m, "fire")
			if area == "arm_r":
				t.eq(
					got,
					Errors.domain("", e.text("parry_only")),
					str(area) + " " + str(sev) + " fire -> parry_only first"
				)
			else:
				t.eq(
					got,
					Errors.domain("", e.text("cannot_fire")),
					str(area) + " " + str(sev) + " rejects fire"
				)
	for area in ["arm_l", "leg_l", "leg_r"]:
		var m := _member(e)
		_set_area(m, area, "broken", 25)
		t.eq(Body.can_act(e, m, "attack"), {}, str(area) + " does not restrict attack")
	# fire ignores head/torso and injured limbs
	var ht := _member(e)
	_set_area(ht, "head", "broken", 25)
	_set_area(ht, "torso", "injured", 10)
	t.eq(Body.can_act(e, ht, "attack"), {}, "head/torso injury allows attack")
	t.eq(Body.can_act(e, ht, "fire"), {}, "head/torso injury allows fire")
	var inj_limbs := _member(e)
	for area in ["arm_l", "arm_r", "leg_l", "leg_r"]:
		_set_area(inj_limbs, area, "injured", 10)
	t.eq(Body.can_act(e, inj_limbs, "fire"), {}, "injured limbs allow fire")
	# dead gate checked before limb gates
	var dead := _member(e)
	dead["vital"] = "dead"
	_set_area(dead, "arm_r", "broken", 25)
	_set_area(dead, "leg_l", "gone", 50)
	t.eq(
		Body.can_act(e, dead, "fire"),
		Errors.domain("", e.text("dead")),
		"dead gate precedes arm_r/fire gates"
	)


# --- roll_area ---------------------------------------------------------------


func test_roll_area_boundaries_for_rule_kinds() -> void:
	var e := _engine("rollbounds")
	var kinds: Array = e.rules["ballistics"].keys()
	t.is_true(kinds.size() >= 5, "rules.ballistics kinds present")
	for kind in kinds:
		for roll in range(1, 101):
			var fr := FixedRng.new(roll)
			var got = Body.roll_area(Probe.new(e.rules, fr), kind)
			t.eq(
				got,
				_expected_area(e.rules, kind, roll),
				"%s roll %d" % [str(kind), roll]
			)
			t.eq(fr.calls, 1, "%s roll %d draws exactly once" % [str(kind), roll])
	# explicit shipped-rule boundary literals (<= is inclusive)
	var cases := [
		["fire", 15, "head"], ["fire", 16, "torso"],
		["fire", 50, "torso"], ["fire", 51, "arm_l"],
		["fire", 62, "arm_l"], ["fire", 63, "arm_r"],
		["fire", 75, "arm_r"], ["fire", 76, "leg_l"],
		["fire", 87, "leg_l"], ["fire", 88, "leg_r"],
		["fire", 100, "leg_r"],
		["hand", 5, "head"], ["hand", 6, "torso"],
		["hand", 25, "torso"], ["hand", 26, "arm_l"],
		["hand", 40, "arm_l"], ["hand", 41, "arm_r"],
		["hand", 55, "arm_r"], ["hand", 56, "leg_l"],
		["hand", 77, "leg_l"], ["hand", 78, "leg_r"],
	]
	for case in cases:
		var fr := FixedRng.new(int(case[1]))
		t.eq(
			Body.roll_area(Probe.new(e.rules, fr), case[0]),
			case[2],
			"%s roll %d literal boundary" % [str(case[0]), int(case[1])]
		)
		t.eq(fr.calls, 1, "literal boundary draws exactly once")
	# aim exact 25 boundary
	var fr_aim := FixedRng.new(25)
	t.eq(Body.roll_area(Probe.new(e.rules, fr_aim), "aim"), "head", "aim 25 head")
	fr_aim = FixedRng.new(26)
	t.eq(Body.roll_area(Probe.new(e.rules, fr_aim), "aim"), "torso", "aim 26 torso")


func test_roll_area_real_rng_sequence() -> void:
	var e := _engine("rollseq")
	var oracle := Rng.new(7)
	var kinds: Array = e.rules["ballistics"].keys()
	var s_before := PyJson.dumps(e.s)
	for kind in kinds:
		for i in 100:
			var before: int = e.rng.log.size()
			var got = Body.roll_area(e, kind)
			t.eq(
				e.rng.log.size(),
				before + 1,
				"%s draw %d logs exactly one row" % [str(kind), i]
			)
			var row: Dictionary = e.rng.log[before]
			t.eq(row["dist"], "d100", "draw is d100")
			var roll: int = oracle.d100()
			t.eq(int(row["result"]), roll, "roll follows seed-7 d100 sequence")
			t.eq(
				got,
				_expected_area(e.rules, kind, roll),
				"%s roll %d maps to expected area" % [str(kind), roll]
			)
	t.eq(PyJson.dumps(e.s), s_before, "roll_area never mutates engine state")
	t.eq(e.rng.log.size(), kinds.size() * 100, "one draw per roll_area call")


func test_roll_area_fallback_custom_weights() -> void:
	var e := _engine("rollfallback")
	var rules: Dictionary = e.rules.duplicate(true)
	rules["ballistics"]["short"] = [10, 20, 30]
	t.is_true(not e.rules["ballistics"].has("short"), "engine rules untouched")
	var cases := [
		[10, "head"], [11, "torso"], [30, "torso"], [31, "arm_l"],
		[60, "arm_l"], [61, "leg_r"], [100, "leg_r"],
	]
	for case in cases:
		var fr := FixedRng.new(int(case[0]))
		t.eq(
			Body.roll_area(Probe.new(rules, fr), "short"),
			case[1],
			"short roll " + str(int(case[0]))
		)
		t.eq(fr.calls, 1, "short roll consumes one draw")
	# weights shorter than body_areas: zip stops and fallback is last area
	var short_rules: Dictionary = rules.duplicate(true)
	short_rules["ballistics"]["tiny"] = [50]
	var fr_tiny := FixedRng.new(50)
	t.eq(Body.roll_area(Probe.new(short_rules, fr_tiny), "tiny"), "head", "tiny 50 head")
	var fr_over := FixedRng.new(51)
	t.eq(
		Body.roll_area(Probe.new(short_rules, fr_over), "tiny"),
		"leg_r",
		"tiny over-weight falls back to last body area"
	)


# --- creation regression -----------------------------------------------------


func test_creation_uses_body_fresh() -> void:
	var src: String = FileAccess.get_file_as_string("res://sim/directors/creation.gd")
	t.is_true(
		src.contains('const Body := preload("res://sim/body.gd")'),
		"creation preloads body.gd"
	)
	t.is_true(src.contains("Body.fresh(e)"), "creation calls Body.fresh(e)")
	t.is_true(
		not src.contains('body[area_v] = {"sev": "ok", "dmg_taken": 0}'),
		"inline body.fresh loop removed"
	)
	var e := _engine("creation")
	var evs: Array = e.dispatch({"verb": "session.new", "actor": null, "args": {}})
	var has_error := false
	for ev in evs:
		if ev["kind"] == "ERROR":
			has_error = true
	t.is_true(not has_error, "session.new succeeds")
	t.eq(e.s["roster"].size(), 6, "starter six mustered")
	var expected: Dictionary = Body.fresh(e)
	for m in e.s["roster"]:
		t.eq(m["body"].keys(), e.rules["body_areas"], "roster body areas follow rules order")
		t.eq(m["body"], expected, "roster body equals Body.fresh(e)")
		for area in m["body"]:
			t.eq(m["body"][area].keys(), ["sev", "dmg_taken"], "roster entry key order")

# Version: 0.2.0 | 2026-12-31
## Port of tests/properties/test_economy.py (Task 27): pure deposit formula
## and rounding properties, cost_curve anchors, the rejected-command
## atomicity battery, and malformed-envelope rejection at the dispatch
## facade. No GameState injection; every command goes through dispatch.
##
## Binding ruling: the rejection battery uses one fresh isolated home at
## seed 7 (Python parametrizes seeds 0..9; the atomicity invariant holds for
## any seed, and the task ruling fixes seed 7 for these fresh-home ports).
extends "res://tests/harness/base_test.gd"

const Credit := preload("res://sim/directors/credit.gd")
const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const State := preload("res://sim/state.gd")
const Training := preload("res://sim/directors/training.gd")

const SEED := 7

## tests/properties/test_economy.py invalid battery, verbatim.
const INVALID_COMMANDS := [
	["credit.withdraw", {"member": 1, "amount": 65001}],
	["credit.deposit", {"amount": -1}],
	["shop.buy", {"member": 1, "item_no": 99999}],
	["adv.learn_feat", {"member": 1, "feat_id": 53}],
	["chr.purge", {"member": 1, "confirm": false}],
	["session.save", {"slot": "../evil"}],
]

## tests/properties/test_economy.py cost_curve anchors.
const COST_CURVE_ANCHORS := [
	[8, 11, 24, 3520],
	[15, 3, 45, 17550],
]

## tests/properties/test_economy.py malformed dispatch envelopes.
const MALFORMED_ENVELOPES := [
	null,
	[],
	{},
	{"verb": "bogus", "args": {}, "actor": null},
]


func _home(tag: String) -> String:
	var rel := "user://tmp-t27-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


## Canonical snapshot string: PyJson over a key-stringified deep copy.
func _snapshot(v) -> String:
	return PyJson.dumps(_string_keys(v))


func _string_keys(v):
	match typeof(v):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				out[str(k)] = _string_keys(v[k])
			return out
		TYPE_ARRAY:
			var out: Array = []
			for item in v:
				out.append(_string_keys(item))
			return out
		_:
			return v


func test_deposit_exemplar_and_rounding() -> void:
	# BR-7 exemplar; pure arithmetic inputs do not fabricate gameplay state.
	var home := _home("economy_deposit")
	var j = Journey.new(home, SEED)
	var fee: int = int(j.e.rules["deposit_fee"])
	t.eq(
		Credit.apportion(6000, [1, 1, 1, 1, 1, 1], fee),
		[999, 999, 999, 999, 999, 999],
		"BR-7 exemplar: apportion(6000, [1]*6, deposit_fee) == [999]*6"
	)
	for amount in range(6, 2000, 37):
		var lots_v: Variant = Credit.apportion(amount, [1, 2, 3, 1, 2, 3], 1)
		t.is_true(
			typeof(lots_v) == TYPE_ARRAY,
			"apportion %d returns an array" % amount
		)
		if typeof(lots_v) != TYPE_ARRAY:
			continue
		var lots: Array = lots_v
		var total := 0
		for lot in lots:
			t.eq(typeof(lot), TYPE_INT, "apportion %d: integer lot" % amount)
			total += int(lot)
		t.is_true(total <= amount - 6, "apportion %d: sum <= amount - 6" % amount)
		t.is_true(
			amount - 6 - total < 6,
			"apportion %d: remainder < number of shares" % amount
		)
	Paths.remove_tree(home)


func test_cost_curve_anchors() -> void:
	# OQ-4 explicit mid/tail examples use the same scalar function as adv.train.
	var home := _home("economy_cost_curve")
	var j = Journey.new(home, SEED)
	for anchor in COST_CURVE_ANCHORS:
		var level: int = int(anchor[0])
		var cha: int = int(anchor[1])
		var trainings: int = int(anchor[2])
		var expected: int = int(anchor[3])
		t.eq(
			Training.cost_curve(level, cha, trainings, j.e.rules),
			expected,
			"cost_curve(%d, %d, %d) anchor" % [level, cha, trainings]
		)
	Paths.remove_tree(home)


func test_rejected_commands_preserve_state_and_rng() -> void:
	# BR-7/8 / §11: invalid operations never consume a roll or partly mutate state.
	var home := _home("economy_rejects")
	var j = Journey.new(home, SEED).muster()
	for pair in INVALID_COMMANDS:
		var verb: String = str(pair[0])
		var args: Dictionary = pair[1]
		var before := _snapshot(j.e.s)
		var rng_before := PyJson.dumps(j.e.rng.state())
		var res: Array = j.do(verb, args, null, true)
		t.eq(res.size(), 1, verb + ": exactly one ERROR event")
		if res.size() > 0:
			t.eq(res[0]["kind"], "ERROR", verb + ": ERROR kind")
		t.eq(_snapshot(j.e.s), before, verb + ": state byte-identical after rollback")
		t.eq(
			PyJson.dumps(j.e.rng.state()),
			rng_before,
			verb + ": rng byte-identical after rollback (no draws consumed)"
		)
		t.eq(State.check_invariants(j.e.s), {}, verb + ": invariants hold")
	Paths.remove_tree(home)


func test_dispatch_rejects_malformed_envelopes() -> void:
	# §11 / C-3: the facade, not just validate(), rejects malformed commands.
	var home := _home("economy_malformed")
	var j = Journey.new(home, SEED).muster()
	for command in MALFORMED_ENVELOPES:
		var before := _snapshot(j.e.s)
		var rng_before := PyJson.dumps(j.e.rng.state())
		# Dynamic call so null/list envelopes reach dispatch as values; the
		# facade must return an ERROR event, never fail a parameter type check.
		var result_v: Variant = j.e.call("dispatch", command)
		var result: Array = result_v if typeof(result_v) == TYPE_ARRAY else []
		var note := "malformed envelope " + var_to_str(command)
		t.eq(result.size(), 1, note + ": exactly one ERROR event")
		if result.size() > 0 and typeof(result[0]) == TYPE_DICTIONARY:
			t.eq(result[0]["kind"], "ERROR", note + ": ERROR kind")
		t.eq(_snapshot(j.e.s), before, note + ": state byte-identical after rollback")
		t.eq(
			PyJson.dumps(j.e.rng.state()),
			rng_before,
			note + ": rng byte-identical after rollback"
		)
		t.eq(State.check_invariants(j.e.s), {}, note + ": invariants hold")
	Paths.remove_tree(home)

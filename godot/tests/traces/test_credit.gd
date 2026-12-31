# Version: 0.2.0 | 2026-12-31
## Credit director tests (Task 16): ported from tests/traces/
## test_post_domain.py trace04_05 credit flow (withdraw all member credits,
## deposit 6000, invalid withdraw 65001 with rollback), tests/properties/
## test_economy.py deposit exemplar/rounding and invalid deposit -1, plus
## the T15 funded adv.learn_feat gap (treasury-funded feat payment).
##
## Reachability: the withdrawal overflow cap and deposit credit-ceiling
## branches cannot be reached through currently ported production verbs
## (starter wealth is 9000 against 65000 caps; XP awards are not sourced
## yet). Those tests set a synthetic near-cap pre-state and dispatch the
## real command, matching the repo's unit-level contract style. The deposit
## zero-share-sum error is unreachable from shipped content
## (share_by_standing is 1/2/3) and is exercised through pure apportion.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const Credit := preload("res://sim/directors/credit.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t16-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _fresh(tag: String) -> Array:
	var home := _home(tag)
	var j = Journey.new(home, 7)
	return [j, home]


## Dispatch through Journey with allow_error so failures record through t
## (no script-error assertion abort).
func _do(j, verb: String, args: Dictionary = {}, note: String = "") -> Array:
	var res: Array = j.do(verb, args, null, true)
	var errors: Array = []
	for ev in res:
		if ev["kind"] == "ERROR":
			errors.append(ev)
	t.eq(errors, [], note + ": no ERROR on " + verb)
	return res


func _muster(j, note: String = "muster") -> void:
	_do(j, "session.new", {}, note + " session.new")
	for mid in range(1, 7):
		_do(j, "chr.add", {"member": mid}, note + " add " + str(mid))


func _expect_error(
	j, verb: String, args: Dictionary, expected_reason: String, note: String
) -> void:
	var before_state := _snapshot(j.e.s)
	var before_rng := PyJson.dumps(j.e.rng.state())
	var res: Array = j.do(verb, args, null, true)
	t.eq(res.size(), 1, note + ": one ERROR event")
	if res.size() > 0:
		t.eq(res[0]["kind"], "ERROR", note + ": ERROR kind")
		t.eq(res[0]["data"]["verb"], verb, note + ": dispatch verb stamped")
		t.eq(res[0]["data"]["reason"], expected_reason, note + ": reason")
		t.eq(res[0]["tick"], j.e.s["tick"], note + ": pre-failure tick")
	t.eq(_snapshot(j.e.s), before_state, note + ": state rolled back")
	t.eq(PyJson.dumps(j.e.rng.state()), before_rng, note + ": rng rolled back")


## Canonical snapshot: PyJson refuses non-string dict keys and
## expedition.ranks is int-keyed once mustered, so stringify keys.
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


func _ev(res: Array, index: int = 0) -> Dictionary:
	if res.size() > index and typeof(res[index]) == TYPE_DICTIONARY:
		return res[index]
	return {}


func _is_err(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _err_reason(v) -> String:
	if not _is_err(v):
		return ""
	return str((v as Dictionary).get("reason", ""))


func _credits(e) -> Array:
	var out: Array = []
	for m in e.s["roster"]:
		out.append(int(m["credit"]))
	return out


# --- pure apportion: exemplar, rounding, error record convention ------------


func test_apportion_exemplar_rounding_and_errors() -> void:
	var pair := _fresh("apportion")
	var j = pair[0]
	var home: String = pair[1]
	t.eq(Credit.DIRECTOR_NAME, "credit", "director name")
	var state_before := _snapshot(j.e.s)
	var fee: int = int(j.e.rules["deposit_fee"])
	t.eq(fee, 1, "seed 7 deposit_fee oracle")
	t.eq(
		Credit.apportion(6000, [1, 1, 1, 1, 1, 1], fee),
		[999, 999, 999, 999, 999, 999],
		"BR-7 exemplar 6000 / [1]*6 / fee 1 -> [999]*6",
	)
	for amount in range(6, 2000, 37):
		var lots_v: Variant = Credit.apportion(amount, [1, 2, 3, 1, 2, 3], 1)
		t.is_true(not _is_err(lots_v), "apportion %d returns array" % amount)
		var lots: Array = lots_v if typeof(lots_v) == TYPE_ARRAY else []
		t.eq(lots.size(), 6, "apportion %d six lots" % amount)
		var total := 0
		for lot in lots:
			t.eq(typeof(lot), TYPE_INT, "apportion %d lot is int" % amount)
			total += int(lot)
		t.is_true(total <= amount - 6, "apportion %d sum <= net" % amount)
		t.is_true(amount - 6 - total < 6, "apportion %d remainder < 6" % amount)
	t.eq(
		Credit.apportion(6000, [2, 2, 2, 3, 3, 2], 1),
		[856, 856, 856, 1284, 1284, 856],
		"standing-weighted lots oracle",
	)
	t.eq(
		Credit.apportion(6, [2, 2, 2, 3, 3, 2], 1),
		[0, 0, 0, 0, 0, 0],
		"net zero yields zero lots",
	)
	var short_v: Variant = Credit.apportion(5, [1, 1, 1, 1, 1, 1], 1)
	t.is_true(_is_err(short_v), "net below zero returns error record")
	t.eq(
		(short_v as Dictionary).get("__err__", "") if _is_err(short_v) else "",
		"DomainError",
		"error record carries __err__ DomainError",
	)
	t.eq(
		_err_reason(short_v), "runtime_deposit_does_not_cover_fees",
		"fees reason id",
	)
	var zero_v: Variant = Credit.apportion(6, [0, 0], 1)
	t.is_true(_is_err(zero_v), "zero share sum returns error record")
	t.eq(_err_reason(zero_v), "runtime_no_deposit_shares", "shares reason id")
	t.eq(
		_err_reason(Credit.apportion(0, [], 1)),
		"runtime_no_deposit_shares",
		"empty shares reason id",
	)
	t.eq(
		_err_reason(Credit.apportion(1, [0, 0], 1)),
		"runtime_deposit_does_not_cover_fees",
		"fee gate precedes share-sum gate",
	)
	t.eq(_snapshot(j.e.s), state_before, "apportion never mutates engine state")
	Paths.remove_tree(home)


# --- trace04_05 credit flow -------------------------------------------------


func test_trace04_05_withdraw_all_deposit_6000_and_rollback() -> void:
	# TRACE-04/05; FR-TWN-001/002; BR-7/8: withdraw every member's credit,
	# deposit 6000 with share-by-standing lots, then reject 65001 atomically.
	var pair := _fresh("trace0405")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var expected_credits := [1000, 1000, 1000, 2500, 2500, 1000]
	var treasury := 0
	for i in expected_credits.size():
		var m: Dictionary = e.s["roster"][i]
		t.eq(
			m["credit"], expected_credits[i],
			"starter credit member %d oracle" % (i + 1),
		)
		var res := _do(
			j, "credit.withdraw",
			{"member": m["id"], "amount": m["credit"]},
			"withdraw member %d" % (i + 1),
		)
		t.eq(res.size(), 1, "withdraw member %d one event" % (i + 1))
		var ev := _ev(res)
		t.eq(ev.get("kind", ""), "STATE", "withdraw member %d STATE" % (i + 1))
		treasury += expected_credits[i]
		t.eq(
			ev.get("data", {}), {"treasury": treasury},
			"withdraw member %d treasury delta" % (i + 1),
		)
		t.eq(
			ev.get("data", {}).keys(), ["treasury"],
			"withdraw member %d key order" % (i + 1),
		)
		t.eq(
			ev.get("tick", -1), e.s["tick"],
			"withdraw member %d tick stamped" % (i + 1),
		)
		t.eq(
			e.s["roster"][i]["credit"], 0,
			"withdraw member %d credit zeroed" % (i + 1),
		)
	t.eq(e.s["expedition"]["treasury"], 9000, "total withdrawn treasury 9000")
	var dep_res := _do(j, "credit.deposit", {"amount": 6000}, "deposit 6000")
	t.eq(dep_res.size(), 1, "deposit one event")
	var dep := _ev(dep_res)
	t.eq(dep.get("kind", ""), "STATE", "deposit STATE")
	t.eq(dep.get("tick", -1), e.s["tick"], "deposit tick stamped")
	var data: Dictionary = dep.get("data", {})
	t.eq(data.keys(), ["deposited", "lots"], "deposited then lots key order")
	t.eq(data.get("deposited", null), 6000, "deposited 6000")
	t.eq(
		data.get("lots", []), [856, 856, 856, 1284, 1284, 856],
		"seed 7 deposit lots oracle",
	)
	for lot in data.get("lots", []):
		t.eq(typeof(lot), TYPE_INT, "event lots contain ints only")
	t.eq(e.s["expedition"]["treasury"], 3000, "treasury total - 6000")
	t.eq(
		_credits(e), [856, 856, 856, 1284, 1284, 856],
		"member credits after deposit",
	)
	_expect_error(
		j, "credit.withdraw", {"member": 1, "amount": 65001},
		"Insufficient credit.", "trace04_05 invalid withdraw 65001",
	)
	Paths.remove_tree(home)


# --- withdraw gates ---------------------------------------------------------


func test_withdraw_amount_member_gates_and_zero_amount() -> void:
	var pair := _fresh("withdraw_gates")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	for bad in [true, false, 1.0, 2.5, "10", null, [], {}, -1, -250]:
		_expect_error(
			j, "credit.withdraw", {"member": 1, "amount": bad},
			"Invalid amount.", "withdraw bad amount " + var_to_str(bad),
		)
	_expect_error(
		j, "credit.withdraw", {"member": 999, "amount": -1},
		"Unknown member.", "member lookup precedes amount gate",
	)
	for bad_member in [true, false, "1", [1], {"id": 1}, 999, 0, -1, 3.5]:
		_expect_error(
			j, "credit.withdraw", {"member": bad_member, "amount": 1},
			"Unknown member.",
			"withdraw bad member " + var_to_str(bad_member),
		)
	_expect_error(
		j, "credit.withdraw", {"member": 1, "amount": 1001},
		"Insufficient credit.", "withdraw above member credit",
	)
	var res := _do(
		j, "credit.withdraw", {"member": 1, "amount": 1000},
		"withdraw exact credit",
	)
	t.eq(_ev(res).get("data", {}), {"treasury": 1000}, "exact credit delta")
	t.eq(e.s["roster"][0]["credit"], 0, "member 1 credit zero")
	# Python numeric equality: 2.0 matches int member id 2.
	res = _do(
		j, "credit.withdraw", {"member": 2.0, "amount": 1},
		"float member id matches int",
	)
	t.eq(_ev(res).get("data", {}), {"treasury": 1001}, "float member delta")
	t.eq(e.s["roster"][1]["credit"], 999, "member 2 credit debited")
	# Explicit null member defaults to the first expedition member (id 1,
	# now at zero credit), so the credit gate rejects.
	_expect_error(
		j, "credit.withdraw", {"member": null, "amount": 1},
		"Insufficient credit.", "null member resolves to first expedition member",
	)
	# Zero is an allowed amount: state delta emitted, credit untouched.
	res = _do(
		j, "credit.withdraw", {"member": 2, "amount": 0},
		"zero withdrawal",
	)
	t.eq(_ev(res).get("data", {}), {"treasury": 1001}, "zero withdraw delta")
	t.eq(e.s["roster"][1]["credit"], 999, "zero withdraw leaves credit")
	Paths.remove_tree(home)


func test_withdraw_overflow_cap_gate_synthetic_state() -> void:
	# Synthetic near-cap pre-state: currently ported verbs cannot raise the
	# treasury near 65000 (starter wealth is 9000); the dispatch path is real.
	var pair := _fresh("overflow")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	e.s["expedition"]["treasury"] = 64500
	var res := _do(
		j, "credit.withdraw", {"member": 1, "amount": 500},
		"withdraw to exact cap",
	)
	t.eq(_ev(res).get("data", {}), {"treasury": 65000}, "inclusive cap reached")
	t.eq(e.s["roster"][0]["credit"], 500, "credit debited at cap")
	_expect_error(
		j, "credit.withdraw", {"member": 1, "amount": 1},
		"The treasury limit would be exceeded.", "withdraw above cap rejected",
	)
	t.eq(e.s["expedition"]["treasury"], 65000, "treasury unchanged after rollback")
	t.eq(e.s["roster"][0]["credit"], 500, "credit restored after rollback")
	Paths.remove_tree(home)


# --- deposit gates ----------------------------------------------------------


func test_deposit_validates_amount_fee_floor_and_noops() -> void:
	var pair := _fresh("deposit_gates")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	# Deposit 0 on an empty treasury still dispatches (tick advances) but
	# returns no events and mutates nothing.
	var tick_before: int = e.s["tick"]
	var no_events: Array = j.do("credit.deposit", {"amount": 0}, null, true)
	t.eq(no_events, [], "deposit 0 at empty treasury returns no events")
	t.eq(e.s["tick"], tick_before + 1, "deposit 0 advances dispatch tick")
	t.eq(e.s["expedition"]["treasury"], 0, "deposit 0 leaves treasury")
	_expect_error(
		j, "credit.deposit", {"amount": 1},
		"Invalid amount.", "deposit above empty treasury",
	)
	_expect_error(
		j, "credit.deposit", {"amount": -1},
		"Invalid amount.", "deposit -1 rejected (test_economy)",
	)
	for bad in [true, false, 1.0, 2.5, "1", null, [], {}]:
		_expect_error(
			j, "credit.deposit", {"amount": bad},
			"Invalid amount.", "deposit bad amount " + var_to_str(bad),
		)
	_do(j, "credit.withdraw", {"member": 1, "amount": 6}, "fund treasury 6")
	var no_events2: Array = j.do("credit.deposit", {"amount": 0}, null, true)
	t.eq(no_events2, [], "deposit 0 with funds returns no events")
	t.eq(e.s["expedition"]["treasury"], 6, "deposit 0 with funds leaves treasury")
	t.eq(e.s["roster"][0]["credit"], 994, "deposit 0 with funds leaves credits")
	_expect_error(
		j, "credit.deposit", {"amount": 7},
		"Invalid amount.", "deposit above treasury",
	)
	_expect_error(
		j, "credit.deposit", {"amount": 5},
		"Deposit does not cover fees.", "deposit below six-member fee floor",
	)
	var res := _do(j, "credit.deposit", {"amount": 6}, "deposit exactly fees")
	t.eq(res.size(), 1, "deposit 6 one event")
	var ev := _ev(res)
	t.eq(ev.get("kind", ""), "STATE", "deposit 6 STATE")
	t.eq(ev.get("data", {}), {"deposited": 6, "lots": [0, 0, 0, 0, 0, 0]}, "deposit 6 zero lots")
	t.eq(ev.get("data", {}).keys(), ["deposited", "lots"], "deposit key order")
	t.eq(e.s["expedition"]["treasury"], 0, "deposit 6 treasury zeroed")
	t.eq(
		_credits(e), [994, 1000, 1000, 2500, 2500, 1000],
		"deposit 6 leaves credits unchanged",
	)
	Paths.remove_tree(home)


func test_deposit_empty_party_no_party_precedes_amount_gates() -> void:
	var pair := _fresh("no_party")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	for mid in range(1, 7):
		_do(j, "chr.purge", {"member": mid, "confirm": true}, "purge %d" % mid)
	t.eq(j.e.s["roster"].size(), 0, "roster purged empty")
	t.eq(j.e.s["expedition"]["members"], [], "expedition empty")
	_expect_error(
		j, "credit.deposit", {"amount": 0},
		"Muster an expedition first.", "empty party deposit 0 rejected",
	)
	_expect_error(
		j, "credit.deposit", {"amount": -1},
		"Muster an expedition first.", "no_party precedes amount gate",
	)
	_expect_error(
		j, "credit.deposit", {"amount": 1},
		"Muster an expedition first.", "empty party deposit 1 rejected",
	)
	_expect_error(
		j, "credit.deposit", {},
		"Invalid command arguments. deposit() missing 1 required positional argument: 'amount'",
		"missing amount precedes no_party gate",
	)
	Paths.remove_tree(home)


func test_deposit_credit_ceiling_exceeded_synthetic_state() -> void:
	# Synthetic near-cap pre-state: total wealth through ported verbs is
	# 9000, so the 65000 credit ceiling is currently unreachable.
	var pair := _fresh("ceiling")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	e.s["expedition"]["treasury"] = 6000
	e.s["roster"][0]["credit"] = 64145
	_expect_error(
		j, "credit.deposit", {"amount": 6000},
		"Credit ceiling exceeded.", "credit ceiling +1 rejected",
	)
	t.eq(e.s["roster"][0]["credit"], 64145, "credit restored after rollback")
	t.eq(e.s["expedition"]["treasury"], 6000, "treasury restored after rollback")
	# Inclusive boundary: 64144 + 856 == 65000 succeeds.
	e.s["roster"][0]["credit"] = 64144
	var res := _do(j, "credit.deposit", {"amount": 6000}, "deposit to exact ceiling")
	t.eq(
		_ev(res).get("data", {}).get("lots", []),
		[856, 856, 856, 1284, 1284, 856],
		"ceiling boundary lots",
	)
	t.eq(e.s["roster"][0]["credit"], 65000, "member 1 at exact credit cap")
	t.eq(e.s["expedition"]["treasury"], 0, "treasury debited at boundary")
	Paths.remove_tree(home)


func test_deposit_includes_dead_expedition_members() -> void:
	# Python deposit uses party(e) without the living filter; the only death
	# source (infirmary) is not ported yet, so mark a member dead directly.
	var pair := _fresh("dead_party")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	for m in e.s["roster"]:
		_do(
			j, "credit.withdraw", {"member": m["id"], "amount": m["credit"]},
			"fund treasury from member %d" % m["id"],
		)
	e.s["roster"][1]["vital"] = "dead"
	var res := _do(j, "credit.deposit", {"amount": 6000}, "deposit with dead member")
	t.eq(
		_ev(res).get("data", {}).get("lots", []),
		[856, 856, 856, 1284, 1284, 856],
		"dead member still receives a share",
	)
	t.eq(e.s["roster"][1]["credit"], 856, "dead member credit credited")
	t.eq(_credits(e), [856, 856, 856, 1284, 1284, 856], "all six members credited")
	Paths.remove_tree(home)


# --- T15 funded learn_feat gap ----------------------------------------------


func test_funded_learn_feat_pays_from_treasury() -> void:
	# T15 gap lock: adv.learn_feat payment path was runtime-locked at T15
	# (treasury 0). Withdrawing 150 from member 2 funds feat 22 exactly.
	var pair := _fresh("funded_feat")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var m: Dictionary = e.s["roster"][1]
	var feat: Dictionary = e.lookup("feats", 22)
	var strain: Dictionary = e.lookup("strains", m["strain"])
	var ratio := float(
		int(e.rules["training_cha_base"]) - int(m["attrs"]["cha"])
	) / float(int(e.rules["training_cha_divisor"]))
	var payment := int(
		floor(
			float(e.rules["feat_cost"]) * float(int(feat["mp"])) * ratio
			* float(strain["fee_multiplier"])
		)
	)
	t.eq(payment, 150, "member 2 feat 22 payment oracle")
	t.eq(m["slots_left"], 3, "member 2 slots_left before")
	t.eq(m["feats"], [1], "member 2 feats before")
	var rng_before := PyJson.dumps(e.rng.log)
	_do(j, "credit.withdraw", {"member": 2, "amount": payment}, "fund feat payment")
	t.eq(e.s["expedition"]["treasury"], payment, "treasury equals exact payment")
	t.eq(
		e.s["roster"][1]["credit"], 1000 - payment,
		"member 2 credit reduced by withdrawal",
	)
	var res := _do(j, "adv.learn_feat", {"member": 2, "feat_id": 22}, "funded learn_feat")
	t.eq(res.size(), 1, "learn_feat funded one event")
	var ev := _ev(res)
	t.eq(ev.get("kind", ""), "STATE", "learned STATE")
	t.eq(ev.get("data", {}), {"learned": 22}, "learned delta")
	t.eq(ev.get("data", {}).keys(), ["learned"], "learned key order")
	t.eq(e.s["expedition"]["treasury"], 0, "treasury debited by exact payment")
	t.eq(e.s["roster"][1]["credit"], 1000 - payment, "learn_feat leaves credit")
	t.eq(e.s["roster"][1]["feats"], [1, 22], "feat appended")
	t.eq(e.s["roster"][1]["slots_left"], 2, "slots_left decremented")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "learn_feat consumes no rng draw")
	Paths.remove_tree(home)


# --- malformed args ---------------------------------------------------------


func test_malformed_args_reject_without_script_error() -> void:
	var pair := _fresh("malformed")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_expect_error(
		j, "credit.withdraw", {},
		"Invalid command arguments. withdraw() missing 2 required positional arguments: 'member' and 'amount'",
		"withdraw missing both args",
	)
	_expect_error(
		j, "credit.withdraw", {"member": 1},
		"Invalid command arguments. withdraw() missing 1 required positional argument: 'amount'",
		"withdraw missing amount",
	)
	_expect_error(
		j, "credit.withdraw", {"amount": 1},
		"Invalid command arguments. withdraw() missing 1 required positional argument: 'member'",
		"withdraw missing member",
	)
	_expect_error(
		j, "credit.withdraw", {"amount": -1},
		"Invalid command arguments. withdraw() missing 1 required positional argument: 'member'",
		"withdraw missing member precedes amount gate",
	)
	_expect_error(
		j, "credit.deposit", {},
		"Invalid command arguments. deposit() missing 1 required positional argument: 'amount'",
		"deposit missing amount",
	)
	t.eq(j.e.s["expedition"]["treasury"], 0, "malformed args never mutate treasury")
	t.eq(
		_credits(j.e),
		[1000, 1000, 1000, 2500, 2500, 1000],
		"malformed args never mutate credits",
	)
	Paths.remove_tree(home)

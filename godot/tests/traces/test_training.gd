# Version: 0.2.0 | 2026-12-31
## Training director tests (Task 15): ported from tests/traces/
## test_post_domain.py trace09 (rejected advancement + cost formula),
## tests/properties/test_economy.py cost-curve anchors, and
## tests/test_presentation.py learn_feat menu (member 2, feat 22), plus
## static-helper checks (xp_needed oracle values, mp_growth / divide_xp).
##
## Pure-helper unit tests (T17 ruling): hand-built member dicts exercise
## static mp_growth branches without injecting GameState; the engine's real
## RNG/content tables are used and engine state is never mutated. Positive
## train/train_skill flows are unreachable until XP/treasury sources land
## (T16 credit, T20+ campaigns) and are documented in the report.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const Training := preload("res://sim/directors/training.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t15-%s-%d-%d" % [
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


# --- pure helpers: cost curve anchors + xp_needed oracle --------------------


func test_cost_curve_anchors_and_xp_needed_oracle() -> void:
	var pair := _fresh("cost")
	var j = pair[0]
	var home: String = pair[1]
	var rules: Dictionary = j.e.rules
	# tests/properties/test_economy.py anchors (OQ-4).
	t.eq(Training.cost_curve(8, 11, 24, rules), 3520, "cost_curve anchor 8/11/24")
	t.eq(
		Training.cost_curve(15, 3, 45, rules), 17550,
		"cost_curve anchor 15/3/45"
	)
	t.eq(
		Training.cost_curve(8, 11, 24, rules, 1.5), 5280,
		"cost_curve multiplier scales the floor result"
	)
	_do(j, "session.new", {}, "cost session")
	var expected_xp := [695, 704, 1021, 671, 638, 594]
	for i in expected_xp.size():
		var m: Dictionary = j.e.s["roster"][i]
		t.eq(
			Training.xp_needed(j.e, m), expected_xp[i],
			"xp_needed starter %d oracle" % (i + 1)
		)
	# OQ-4 spot values via the static cost helper on dispatched members.
	var expected_cost := [720, 400, 440, 200, 400, 360]
	for i in expected_cost.size():
		var m: Dictionary = j.e.s["roster"][i]
		t.eq(
			Training.cost(j.e, m, 2), expected_cost[i],
			"cost starter %d at level 2 oracle" % (i + 1)
		)
	Paths.remove_tree(home)


# --- trace09 rejected advancement + cost formula -----------------------------


func test_trace09_rejected_advancement_rolls_back() -> void:
	# TRACE-09; FR-ADV-001/003/004; OQ-4 spot values (infirmary is Task 18,
	# so the post.infirmary leg is deferred; the rejected advancement trio
	# and cost formula match tests/traces/test_post_domain.py).
	var pair := _fresh("trace09")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_expect_error(
		j, "adv.train", {"member": 1}, "XP still needed: 695",
		"trace09 train rejected at xp gate"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 1, "feat_id": 53},
		"can learn no new feats at this time",
		"trace09 learn_feat vacant feat 53 rejected"
	)
	_expect_error(
		j, "adv.train_skill", {"member": 1, "skill": "attack"},
		"No training session.",
		"trace09 train_skill without pending session rejected"
	)
	# Python's null default resolves to the first expedition member and 1.0
	# matches member id 1 numerically; both hit the same XP gate.
	_expect_error(
		j, "adv.train", {"member": null}, "XP still needed: 695",
		"train null member resolves to first expedition member"
	)
	_expect_error(
		j, "adv.train", {"member": 1.0}, "XP still needed: 695",
		"train float member matches int id"
	)
	# OQ-4 formula tested on the actual dispatch-produced member.
	var m: Dictionary = e.s["roster"][0]
	var expected := int(
		floor(
			200.0 * 2.0
			* (float(21 - int(m["attrs"]["cha"])) / 10.0)
			* (1.0 + 0.05 * int(m["trainings_taken"]))
		)
	)
	t.eq(Training.cost(e, m, 2), expected, "trace09 cost formula on member 1")
	t.eq(Training.cost(e, m, 2), 720, "member 1 cost level 2 oracle")
	t.eq(e.s["pending_training"], null, "no pending session after rejections")
	Paths.remove_tree(home)


# --- learn_feat menu path ---------------------------------------------------


func test_learn_feat_menu_member2_matches_presentation() -> void:
	# tests/test_presentation.py: players select offerings, not IDs.
	var pair := _fresh("menu")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var rng_before := PyJson.dumps(e.rng.log)
	var roster_before := _snapshot(e.s["roster"])
	var res := _do(j, "adv.learn_feat", {"member": 2}, "learn_feat member 2")
	t.eq(res.size(), 1, "member 2 menu one event")
	var ev := _ev(res)
	t.eq(ev.get("kind", ""), "MENU", "learn_feat menu kind")
	t.eq(ev.get("tick", -1), e.s["tick"], "menu tick stamped after dispatch")
	var data: Dictionary = ev.get("data", {})
	t.eq(data.keys(), ["menu_id", "ctx", "slots"], "menu data key order")
	t.eq(data.get("menu_id", ""), "learn_feats", "menu_id learn_feats")
	t.eq(data.get("ctx", {}), {"member": 2}, "menu ctx member 2")
	t.eq(data.get("ctx", {}).keys(), ["member"], "ctx key order")
	var slots: Array = data.get("slots", [])
	t.eq(slots.size(), 1, "member 2 offers one learnable feat")
	var opt: Dictionary = slots[0] if slots.size() > 0 else {}
	t.eq(opt.keys(), ["key", "label", "verb", "args"], "option key order")
	t.eq(opt.get("key", ""), "1", "option key is 1-based string")
	t.eq(opt.get("label", ""), "Nerve-Hardening 1 (1 MP)", "option label exact")
	t.eq(opt.get("verb", ""), "adv.learn_feat", "option verb")
	t.eq(
		opt.get("args", {}), {"member": 2, "feat_id": 22},
		"option args member then feat_id"
	)
	t.eq(
		opt.get("args", {}).keys(), ["member", "feat_id"],
		"option args key order"
	)
	var feat_ids: Array = []
	for option in slots:
		if typeof(option) == TYPE_DICTIONARY:
			feat_ids.append(
				(option as Dictionary).get("args", {}).get("feat_id", null)
			)
	t.is_true(feat_ids.has(22), "menu includes feat 22")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "menu consumes no rng draw")
	t.eq(_snapshot(e.s["roster"]), roster_before, "menu leaves roster unchanged")
	t.eq(e.s["menu_id"], "learn_feats", "menu_id tracked")
	# Explicit null feat_id takes the same offering branch.
	var res_null := _do(
		j, "adv.learn_feat", {"member": 2, "feat_id": null},
		"learn_feat explicit null feat_id"
	)
	t.eq(_ev(res_null).get("data", {}), data, "explicit null renders same menu")
	# Member 3 (antiquarian_mesmerist) offers its second level-1 feat.
	var res3 := _do(j, "adv.learn_feat", {"member": 3}, "learn_feat member 3")
	var slots3: Array = _ev(res3).get("data", {}).get("slots", [])
	t.eq(slots3.size(), 1, "member 3 offers one learnable feat")
	if slots3.size() > 0:
		t.eq(
			slots3[0].get("label", ""), "Incendiary Loads (1 MP)",
			"member 3 option label exact"
		)
		t.eq(
			slots3[0].get("args", {}), {"member": 3, "feat_id": 13},
			"member 3 option args"
		)
	Paths.remove_tree(home)


func test_learn_feat_invalid_feats_rejected_with_rollback() -> void:
	var pair := _fresh("feat_errors")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_expect_error(
		j, "adv.learn_feat", {"member": 1, "feat_id": 53},
		"can learn no new feats at this time", "vacant feat 53"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": 1},
		"can learn no new feats at this time", "owned feat 1"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": 12},
		"can learn no new feats at this time", "unoffered non-vacant feat 12"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": 22},
		"You can't afford that", "offered feat with empty treasury"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": 22.0},
		"You can't afford that", "float feat id matches int id"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": 9999},
		"Unknown feats identity: 9999", "unknown feat id"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": "22"},
		"Unknown feats identity: 22", "string feat id"
	)
	_expect_error(
		j, "adv.learn_feat", {"member": 2, "feat_id": [22]},
		"Unknown feats identity: [22]", "list feat id"
	)
	for mid in [1, 4, 5, 6]:
		_expect_error(
			j, "adv.learn_feat", {"member": mid},
			"can learn no new feats at this time",
			"member %d has no legal offering" % mid
		)
	t.eq(e.s["pending_training"], null, "pending training stays null")
	t.eq(e.s["expedition"]["treasury"], 0, "treasury stays zero")
	Paths.remove_tree(home)


func test_train_skill_without_pending_session_rejected() -> void:
	var pair := _fresh("skill")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_expect_error(
		j, "adv.train_skill", {"member": 1, "skill": "attack"},
		"No training session.", "train_skill member 1 attack"
	)
	_expect_error(
		j, "adv.train_skill", {"member": 2, "skill": "marksman"},
		"No training session.", "train_skill member 2 marksman"
	)
	_expect_error(
		j, "adv.train_skill", {"member": 1, "skill": "bogus"},
		"No training session.", "context gate precedes skill membership"
	)
	_expect_error(
		j, "adv.train_skill", {"member": 999, "skill": "attack"},
		"No training session.", "context gate precedes member lookup"
	)
	_expect_error(
		j, "adv.train_skill", {"member": 1, "skill": 123},
		"No training session.", "context gate precedes skill type check"
	)
	t.eq(e.s["pending_training"], null, "no pending training created")
	Paths.remove_tree(home)


# --- malformed args ---------------------------------------------------------


func test_malformed_args_reject_without_script_error() -> void:
	var pair := _fresh("malformed")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_expect_error(
		j, "adv.train", {},
		"Invalid command arguments. train() missing 1 required positional argument: 'member'",
		"train missing member"
	)
	_expect_error(
		j, "adv.train_skill", {},
		"Invalid command arguments. train_skill() missing 2 required positional arguments: 'member' and 'skill'",
		"train_skill missing both args"
	)
	_expect_error(
		j, "adv.train_skill", {"member": 1},
		"Invalid command arguments. train_skill() missing 1 required positional argument: 'skill'",
		"train_skill missing skill"
	)
	_expect_error(
		j, "adv.train_skill", {"skill": "attack"},
		"Invalid command arguments. train_skill() missing 1 required positional argument: 'member'",
		"train_skill missing member"
	)
	_expect_error(
		j, "adv.learn_feat", {},
		"Invalid command arguments. learn_feat() missing 1 required positional argument: 'member'",
		"learn_feat missing member"
	)
	for bad in ["1", true, [1], {"id": 1}, 999, 0, -1, 3.5]:
		var tag := var_to_str(bad)
		_expect_error(
			j, "adv.train", {"member": bad}, "Unknown member.",
			"train bad member " + tag
		)
		_expect_error(
			j, "adv.learn_feat", {"member": bad}, "Unknown member.",
			"learn_feat bad member " + tag
		)
		_expect_error(
			j, "adv.learn_feat", {"member": bad, "feat_id": 22},
			"Unknown member.", "learn_feat bad member with feat " + tag
		)
		_expect_error(
			j, "adv.train_skill", {"member": bad, "skill": "attack"},
			"No training session.",
			"train_skill session gate precedes bad member " + tag
		)
	for bad_skill in [123, true, null, ["attack"], {"skill": "attack"}]:
		_expect_error(
			j, "adv.train_skill", {"member": 1, "skill": bad_skill},
			"No training session.",
			"train_skill non-string skill " + var_to_str(bad_skill)
		)
	t.eq(e.s["roster"].size(), 6, "malformed args never mutated roster")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "party intact")
	Paths.remove_tree(home)


# --- static/helper behavior: mp_growth + divide_xp --------------------------


func test_mp_growth_short_circuit_and_divide_xp_empty_party() -> void:
	var pair := _fresh("helpers")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	var state_before := _snapshot(e.s)
	# Hand-built member dict (T17 pure-helper ruling): no GameState injection.
	var m: Dictionary = {
		"profession": "white_hunter",
		"level": 1,
		"spent_mp": false,
		"frozen": false,
		"mp_max": 7,
	}
	var draws: int = e.rng.log.size()
	Training.mp_growth(e, m)
	t.eq(m["mp_max"], 7, "spent_mp false: no growth")
	t.eq(m["spent_mp"], false, "spent_mp false: flag stays false")
	t.eq(e.rng.log.size(), draws, "spent_mp false: no chance draw")
	# frozen short-circuits before the ceiling comparison and RNG draw.
	m["spent_mp"] = true
	m["frozen"] = true
	draws = e.rng.log.size()
	Training.mp_growth(e, m)
	t.eq(m["mp_max"], 7, "frozen: no growth")
	t.eq(m["spent_mp"], false, "frozen: flag cleared")
	t.eq(e.rng.log.size(), draws, "frozen: no chance draw")
	# mp_max at the profession ceiling short-circuits before chance().
	m["frozen"] = false
	m["spent_mp"] = true
	m["mp_max"] = 7
	draws = e.rng.log.size()
	Training.mp_growth(e, m)
	t.eq(m["mp_max"], 7, "at ceiling: no growth")
	t.eq(m["spent_mp"], false, "at ceiling: flag cleared")
	t.eq(e.rng.log.size(), draws, "at ceiling: no chance draw")
	# All three conditions hold: one chance(25) draw, growth follows its hit.
	m["spent_mp"] = true
	m["mp_max"] = 6
	draws = e.rng.log.size()
	Training.mp_growth(e, m)
	t.eq(e.rng.log.size(), draws + 1, "growth branch draws chance once")
	var row: Dictionary = {}
	if e.rng.log.size() > draws:
		row = e.rng.log[draws]
	t.eq(row.get("dist", ""), "chance(25)", "chance percentage draw")
	t.eq(m["mp_max"], 6 + int(row.get("result", 0)), "mp_max grows on hit")
	t.eq(m["spent_mp"], false, "flag cleared after growth branch")
	t.eq(_snapshot(e.s), state_before, "mp_growth never mutates engine state")
	# Engine-callable divide_xp: empty party reports share 0 and zeroes legs.
	var res: Variant = e.call_director("training", "divide_xp", {})
	t.eq(typeof(res), TYPE_ARRAY, "divide_xp returns an Array")
	var evs: Array = res if typeof(res) == TYPE_ARRAY else []
	t.eq(evs.size(), 1, "divide_xp one event")
	t.eq(_ev(evs).get("kind", ""), "STATE", "divide_xp STATE")
	t.eq(
		_ev(evs).get("data", {}), {"xp_share": 0},
		"empty party xp_share 0"
	)
	t.eq(
		_ev(evs).get("data", {}).keys(), ["xp_share"],
		"xp_share key order"
	)
	var exp: Dictionary = e.s["expedition"]
	t.eq(
		[exp["leg_xp"], exp["leg_dollars"], exp["leg_items"], exp["time_out_days"]],
		[0, 0, 0, 0],
		"leg fields zero after divide_xp"
	)
	Paths.remove_tree(home)

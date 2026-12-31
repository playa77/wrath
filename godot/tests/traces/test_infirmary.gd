# Version: 0.2.0 | 2026-12-31
## Timekeep library + infirmary director tests (Task 18): port of
## tests/traces/test_post_domain.py trace09 post.infirmary leg and the
## rest-house gate (FR-TWN-004/FR-WLD-004, BR-11), plus Timekeep.advance
## calendar/aging/decline unit tests (OQ-6) driven on dispatched state.
##
## Reachability: fresh members are at full HP/MP with spent_mp false, so the
## damaged-member Body.heal tier-2 cure and spent_mp MP-growth draw branches
## stay runtime-locked until combat/feats land (T21/T22). This file locks the
## fresh full-heal no-op and rest-house flow; the damaged-member infirmary
## path is locked by T21's parity script. All game state is established
## through dispatched production commands (Doc 2 §12a); Timekeep.advance
## unit tests call the static library directly on engine state produced by
## dispatched commands. The int/cha floor (max(1, attr - 1) at the final
## mark) is unreachable from production members because creation floors all
## attrs at 3; the str/dex/con floor is exercised via seed-7 member 2 (str 4).
extends "res://tests/harness/base_test.gd"

const Infirmary := preload("res://sim/directors/infirmary.gd")
const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const Timekeep := preload("res://sim/timekeep.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t18-%s-%d-%d" % [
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
	var before_rng := PyJson.dumps(j.e.rng.log)
	var res: Array = j.do(verb, args, null, true)
	t.eq(res.size(), 1, note + ": one ERROR event")
	if res.size() > 0:
		t.eq(res[0]["kind"], "ERROR", note + ": ERROR kind")
		t.eq(res[0]["data"]["verb"], verb, note + ": dispatch verb stamped")
		t.eq(res[0]["data"]["reason"], expected_reason, note + ": reason")
		t.eq(res[0]["tick"], j.e.s["tick"], note + ": pre-failure tick")
	t.eq(_snapshot(j.e.s), before_state, note + ": state rolled back")
	t.eq(PyJson.dumps(j.e.rng.log), before_rng, note + ": rng rolled back")


## Canonical snapshot: PyJson now handles int-keyed ranks natively.
func _snapshot(v) -> String:
	return PyJson.dumps(v)


func _ev(res: Array, index: int = 0) -> Dictionary:
	if res.size() > index and typeof(res[index]) == TYPE_DICTIONARY:
		return res[index]
	return {}


func _member(e, mid: int) -> Dictionary:
	for row in e.s["roster"]:
		if row["id"] == mid:
			return row
	return {}


func _age_days(e) -> Array:
	var out: Array = []
	for m in e.s["roster"]:
		out.append(int(m["age_days"]))
	return out


func _member_state(m: Dictionary) -> Dictionary:
	return {
		"hp_cur": m["hp_cur"],
		"hp_max": m["hp_max"],
		"mp_cur": m["mp_cur"],
		"mp_max": m["mp_max"],
		"spent_mp": m["spent_mp"],
		"age_days": m["age_days"],
		"decline_applied": m["decline_applied"],
		"attrs": (m["attrs"] as Dictionary).duplicate(true),
		"body": (m["body"] as Dictionary).duplicate(true),
		"vital": m["vital"],
	}


## Expected attrs after crossing `stages` decline marks (0..mark_count):
## str/dex/con lose decline_physical[stage] per stage floored at 1; the
## final mark also drops int/cha by 1 floored at 1 (timekeep.py:18-25).
func _declined_attrs(
	initial: Dictionary, physical: Array, stages: int, mark_count: int
) -> Dictionary:
	var out: Dictionary = initial.duplicate(true)
	var loss := 0
	for stage in stages:
		loss += int(physical[stage])
	for attr in ["str", "dex", "con"]:
		out[attr] = maxi(1, int(initial[attr]) - loss)
	if stages >= mark_count:
		for attr in ["int", "cha"]:
			out[attr] = maxi(1, int(initial[attr]) - 1)
	return out


func _threshold_age(st: Dictionary, mark: Variant, year_days: int) -> int:
	return int(
		floor(
			float(st["lifespan_years"]) * float(mark) * float(year_days)
		)
	)


# --- trace09 post.infirmary + rest-house flow -------------------------------


func test_trace09_post_infirmary_rests_seven_days() -> void:
	# tests/traces/test_post_domain.py trace09: muster, post.infirmary,
	# clock_days == 7. Fresh members are full HP/MP with spent_mp false, so
	# mp_growth draws no RNG and Body.heal tier 2 is a full-heal no-op.
	var pair := _fresh("trace09_infirmary")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	t.eq(Infirmary.DIRECTOR_NAME, "infirmary", "director name")
	var before: Array = []
	for m in e.s["roster"]:
		before.append(_member_state(m))
	var rng_before := PyJson.dumps(e.rng.log)
	var res := _do(j, "post.infirmary", {}, "trace09 post.infirmary")
	t.eq(res.size(), 1, "post.infirmary emits one event")
	var ev := _ev(res)
	t.eq(ev.get("kind", ""), "STATE", "rested STATE event")
	t.eq(ev.get("data", {}), {"rested": true}, "rested delta")
	t.eq(ev.get("data", {}).keys(), ["rested"], "rested key order")
	t.eq(ev.get("tick", -1), e.s["tick"], "tick stamped")
	t.eq(e.s["clock_days"], 7, "clock_days 7 after stay")
	t.eq(e.s["expedition"]["time_out_days"], 0, "post stay leaves time_out_days")
	t.eq(e.s["phase"], "post", "phase stays post")
	t.eq(e.s["script_ctx"], null, "script_ctx stays null")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "fresh stay consumes no rng draws")
	for i in e.s["roster"].size():
		var m: Dictionary = e.s["roster"][i]
		var old: Dictionary = before[i]
		t.eq(m["hp_cur"], old["hp_cur"], "member %d hp_cur unchanged" % (i + 1))
		t.eq(m["hp_cur"], m["hp_max"], "member %d hp full" % (i + 1))
		t.eq(m["mp_cur"], old["mp_cur"], "member %d mp_cur unchanged" % (i + 1))
		t.eq(m["mp_cur"], m["mp_max"], "member %d mp full" % (i + 1))
		t.eq(m["mp_max"], old["mp_max"], "member %d mp_max unchanged" % (i + 1))
		t.eq(m["spent_mp"], false, "member %d spent_mp stays false" % (i + 1))
		t.eq(m["age_days"], old["age_days"] + 7, "member %d ages 7" % (i + 1))
		t.eq(m["decline_applied"], 0, "member %d undeclined" % (i + 1))
		t.eq(m["attrs"], old["attrs"], "member %d attrs unchanged" % (i + 1))
		t.eq(m["body"], old["body"], "member %d body unchanged" % (i + 1))
		t.eq(m["vital"], old["vital"], "member %d vital unchanged" % (i + 1))
	# Second stay advances another rest_days and ages every member again.
	var res2 := _do(j, "post.infirmary", {}, "second post.infirmary")
	var ev2 := _ev(res2)
	t.eq(ev2.get("kind", ""), "STATE", "second stay STATE event")
	t.eq(ev2.get("data", {}), {"rested": true}, "second stay rested delta")
	t.eq(e.s["clock_days"], 14, "double stay clock_days 14")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "second stay still no rng draws")
	for i in e.s["roster"].size():
		var m2: Dictionary = e.s["roster"][i]
		var old2: Dictionary = before[i]
		t.eq(m2["age_days"], old2["age_days"] + 14, "member %d ages 14 total" % (i + 1))
	Paths.remove_tree(home)


func test_resthouse_requires_funds_and_clears_script_ctx() -> void:
	# FR-WLD-004 / BR-11: menu.choose(resthouse=True) charges rest_cost
	# (275), clears script_ctx, advances rest_days (7); unfunded rejected
	# with rollback. chr.begin_recruit is a production command that sets a
	# non-null script_ctx so clearing/rollback is observable.
	var pair := _fresh("resthouse")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	t.eq(e.rules["rest_cost"], 275, "rest_cost oracle 275")
	t.eq(e.rules["rest_days"], 7, "rest_days oracle 7")
	_do(j, "chr.begin_recruit", {}, "begin_recruit sets script_ctx")
	t.is_true(e.s["script_ctx"] != null, "script_ctx non-null before resthouse")
	_expect_error(
		j, "menu.choose", {"resthouse": true}, "You can't afford that",
		"unfunded resthouse rejected"
	)
	t.is_true(e.s["script_ctx"] != null, "rollback restores script_ctx")
	t.eq(e.s["clock_days"], 0, "rollback restores clock_days")
	_do(j, "credit.withdraw", {"member": 1, "amount": 300}, "fund 300")
	t.eq(e.s["expedition"]["treasury"], 300, "treasury funded 300")
	var ages_before := _age_days(e)
	var rng_before := PyJson.dumps(e.rng.log)
	var res := _do(j, "menu.choose", {"resthouse": true}, "funded resthouse")
	t.eq(res.size(), 1, "funded resthouse emits one event")
	var ev := _ev(res)
	t.eq(ev.get("kind", ""), "STATE", "resthouse STATE event")
	t.eq(ev.get("data", {}), {"rested": true}, "resthouse rested delta")
	t.eq(ev.get("data", {}).keys(), ["rested"], "resthouse key order")
	t.eq(ev.get("tick", -1), e.s["tick"], "resthouse tick stamped")
	t.eq(e.s["expedition"]["treasury"], 25, "rest_cost 275 debited from 300")
	t.eq(e.s["clock_days"], 7, "resthouse advances rest_days 7")
	t.eq(e.s["script_ctx"], null, "resthouse clears script_ctx")
	t.eq(e.s["phase"], "post", "resthouse stays in post")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "resthouse consumes no rng draws")
	var ages_after := _age_days(e)
	for i in ages_after.size():
		t.eq(ages_after[i], int(ages_before[i]) + 7, "member %d ages 7" % (i + 1))
	# Remaining 25 cannot pay the 275 fee.
	_expect_error(
		j, "menu.choose", {"resthouse": true}, "You can't afford that",
		"remaining 25 rejected"
	)
	# Top up to exactly rest_cost: inclusive >= gate passes, treasury zeroed.
	_do(j, "credit.withdraw", {"member": 1, "amount": 250}, "top up 250")
	t.eq(e.s["expedition"]["treasury"], 275, "treasury exactly rest_cost")
	rng_before = PyJson.dumps(e.rng.log)
	ages_before = _age_days(e)
	res = _do(j, "menu.choose", {"resthouse": true}, "exact-cost resthouse")
	t.eq(res.size(), 1, "exact-cost resthouse one event")
	t.eq(_ev(res).get("data", {}), {"rested": true}, "exact-cost rested delta")
	t.eq(e.s["expedition"]["treasury"], 0, "exact cost leaves zero treasury")
	t.eq(e.s["clock_days"], 14, "second resthouse advances another 7")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "second resthouse no draws")
	ages_after = _age_days(e)
	for i in ages_after.size():
		t.eq(ages_after[i], int(ages_before[i]) + 7, "member %d ages another 7" % (i + 1))
	Paths.remove_tree(home)


func test_infirmary_resthouse_truthiness_and_extra_args() -> void:
	# Python `if resthouse:` truthiness: falsy values stay free, truthy
	# non-bools charge. Extra keyword args are ignored like Python's **a.
	var pair := _fresh("truthiness")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var days := 0
	for falsy in [false, null, 0, "", [], {}]:
		var res := _do(
			j, "post.infirmary", {"resthouse": falsy},
			"post.infirmary falsy " + var_to_str(falsy)
		)
		t.eq(res.size(), 1, "falsy %s one event" % var_to_str(falsy))
		t.eq(
			_ev(res).get("data", {}), {"rested": true},
			"falsy %s rested delta" % var_to_str(falsy)
		)
		days += 7
		t.eq(
			e.s["clock_days"], days,
			"falsy %s advances without charge" % var_to_str(falsy)
		)
		t.eq(
			e.s["expedition"]["treasury"], 0,
			"falsy %s leaves treasury zero" % var_to_str(falsy)
		)
	for truthy in [true, 1, "yes", [1], {"a": 1}]:
		_expect_error(
			j, "post.infirmary", {"resthouse": truthy},
			"You can't afford that",
			"post.infirmary truthy " + var_to_str(truthy) + " charges"
		)
	# menu.choose falsy resthouse does not take the resthouse branch.
	for falsy in [false, ""]:
		_expect_error(
			j, "menu.choose", {"resthouse": falsy}, "Unknown option.",
			"menu.choose falsy resthouse " + var_to_str(falsy)
		)
	t.eq(e.s["clock_days"], days, "falsy menu.choose leaves clock unchanged")
	var res_extra := _do(
		j, "post.infirmary", {"ignored": 1}, "post.infirmary extra args"
	)
	t.eq(
		_ev(res_extra).get("data", {}), {"rested": true},
		"extra args ignored and stay succeeds"
	)
	t.eq(e.s["clock_days"], days + 7, "extra args stay advances rest_days")
	Paths.remove_tree(home)


# --- Timekeep.advance (OQ-6 calendar/aging/decline) -------------------------


func test_timekeep_advance_post_clock_ages_mustered_only() -> void:
	var pair := _fresh("timekeep_post")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "session.new")
	for mid in [1, 2, 3]:
		_do(j, "chr.add", {"member": mid}, "add %d" % mid)
	_do(j, "chr.drop", {"member": 3}, "drop 3")
	var e = j.e
	t.eq(e.s["expedition"]["members"], [1, 2], "party members 1 and 2")
	var ages_before := _age_days(e)
	var rng_before := PyJson.dumps(e.rng.log)
	var out: Variant = Timekeep.advance(e, 5)
	t.eq(typeof(out), TYPE_DICTIONARY, "advance returns Dictionary")
	t.eq(out, {}, "advance returns {} on success")
	t.eq(e.s["clock_days"], 5, "post clock_days +5")
	t.eq(typeof(e.s["clock_days"]), TYPE_INT, "clock_days stays int")
	t.eq(e.s["expedition"]["time_out_days"], 0, "post leaves time_out_days 0")
	var ages_after := _age_days(e)
	t.eq(typeof(ages_after[0]), TYPE_INT, "age_days stays int")
	t.eq(ages_after[0], int(ages_before[0]) + 5, "mustered member 1 ages 5")
	t.eq(ages_after[1], int(ages_before[1]) + 5, "mustered member 2 ages 5")
	t.eq(ages_after[2], ages_before[2], "dropped member 3 does not age")
	for i in range(3, 6):
		t.eq(
			ages_after[i], ages_before[i],
			"unmustered member %d does not age" % (i + 1)
		)
	t.eq(PyJson.dumps(e.rng.log), rng_before, "advance consumes no rng draws")
	Paths.remove_tree(home)


func test_timekeep_advance_non_post_updates_time_out_days() -> void:
	var pair := _fresh("timekeep_non_post")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "session.new")
	_do(j, "chr.add", {"member": 1}, "add 1")
	_do(j, "chr.add", {"member": 2}, "add 2")
	_do(j, "session.quit_to_menu", {}, "quit to menu")
	_do(j, "session.demo", {}, "session.demo")
	var e = j.e
	t.eq(e.s["phase"], "demo", "phase demo entered via commands")
	var ages_before := _age_days(e)
	var out: Variant = Timekeep.advance(e, 3)
	t.eq(out, {}, "advance returns {} in demo phase")
	t.eq(e.s["phase"], "demo", "phase unchanged")
	t.eq(e.s["clock_days"], 3, "clock_days +3")
	t.eq(e.s["expedition"]["time_out_days"], 3, "non-post time_out_days +3")
	var ages_after := _age_days(e)
	t.eq(ages_after[0], int(ages_before[0]) + 3, "member 1 ages in demo")
	t.eq(ages_after[1], int(ages_before[1]) + 3, "member 2 ages in demo")
	t.eq(ages_after[2], ages_before[2], "unmustered member 3 unchanged")
	# A second non-post advance accumulates both counters.
	out = Timekeep.advance(e, 2)
	t.eq(out, {}, "second demo advance returns {}")
	t.eq(e.s["clock_days"], 5, "clock_days 5 cumulative")
	t.eq(e.s["expedition"]["time_out_days"], 5, "time_out_days 5 cumulative")
	Paths.remove_tree(home)


func test_timekeep_decline_stages_boundary_and_idempotence() -> void:
	var pair := _fresh("timekeep_decline")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "session.new")
	_do(j, "chr.add", {"member": 1}, "add 1")
	var e = j.e
	var m := _member(e, 1)
	var st: Dictionary = e.lookup("strains", m["strain"])
	t.eq(m["strain"], "club_stock", "seed-7 member 1 strain")
	t.eq(int(st["lifespan_years"]), 80, "club_stock lifespan oracle")
	t.eq(st["decline_marks"], [0.5, 0.7, 0.9], "decline marks oracle")
	var physical: Array = e.rules["decline_physical"]
	t.eq(physical, [1, 2, 3], "decline_physical oracle")
	var year_days := int(e.rules["year_days"])
	t.eq(year_days, 360, "year_days oracle")
	var marks: Array = st["decline_marks"]
	var bounds: Array = []
	for mark in marks:
		bounds.append(_threshold_age(st, mark, year_days))
	t.eq(bounds, [14400, 20160, 25920], "club_stock threshold ages")
	t.eq(int(m["decline_applied"]), 0, "member starts undeclined")
	t.eq(int(m["age_days"]), 7200, "starter age 20 years")
	var attrs_initial: Dictionary = (m["attrs"] as Dictionary).duplicate(true)
	var keys_initial: Array = (m["attrs"] as Dictionary).keys()
	var age_other_before: int = int(_member(e, 2)["age_days"])
	var total_days := 0
	# One day short of the first threshold: still undeclined.
	var delta: int = int(bounds[0]) - int(m["age_days"]) - 1
	t.eq(Timekeep.advance(e, delta), {}, "advance below threshold returns {}")
	total_days += delta
	t.eq(int(m["age_days"]), int(bounds[0]) - 1, "age one day below threshold")
	t.eq(int(m["decline_applied"]), 0, "no decline below threshold")
	t.eq(m["attrs"], attrs_initial, "attrs unchanged below threshold")
	t.eq(e.s["clock_days"], total_days, "clock tracks first advance")
	# Exact threshold day: years >= lifespan*mark triggers stage 0.
	t.eq(Timekeep.advance(e, 1), {}, "advance to boundary returns {}")
	total_days += 1
	t.eq(int(m["age_days"]), int(bounds[0]), "age lands exactly on threshold")
	t.eq(int(m["decline_applied"]), 1, "boundary is inclusive (>=)")
	t.eq(
		m["attrs"], _declined_attrs(attrs_initial, physical, 1, marks.size()),
		"stage 0 decays str/dex/con by decline_physical[0]"
	)
	t.eq(m["attrs"].keys(), keys_initial, "attrs key order preserved after stage 0")
	# One day short of second threshold, then exact boundary.
	delta = int(bounds[1]) - int(m["age_days"]) - 1
	Timekeep.advance(e, delta)
	total_days += delta
	t.eq(int(m["decline_applied"]), 1, "still one stage below second threshold")
	t.eq(
		m["attrs"], _declined_attrs(attrs_initial, physical, 1, marks.size()),
		"attrs unchanged below second threshold"
	)
	Timekeep.advance(e, 1)
	total_days += 1
	t.eq(int(m["age_days"]), int(bounds[1]), "age at second threshold")
	t.eq(int(m["decline_applied"]), 2, "second threshold reached")
	t.eq(
		m["attrs"], _declined_attrs(attrs_initial, physical, 2, marks.size()),
		"stages 0+1 applied"
	)
	# Cross the final mark: stage 2 plus int/cha -1.
	delta = int(bounds[2]) - int(m["age_days"]) + 30
	Timekeep.advance(e, delta)
	total_days += delta
	t.eq(int(m["decline_applied"]), 3, "all three marks reached")
	t.eq(
		m["attrs"], _declined_attrs(attrs_initial, physical, 3, marks.size()),
		"stages 0+1+2 applied including int/cha -1"
	)
	t.eq(m["attrs"].keys(), keys_initial, "attrs key order preserved after all stages")
	t.eq(e.s["clock_days"], total_days, "clock_days accumulates every advance")
	# Re-advancing past the final mark never re-applies decay.
	var attrs_final: Dictionary = (m["attrs"] as Dictionary).duplicate(true)
	var age_at_final: int = int(m["age_days"])
	Timekeep.advance(e, 5000)
	t.eq(int(m["age_days"]), age_at_final + 5000, "age keeps advancing")
	t.eq(int(m["decline_applied"]), 3, "decline_applied stays 3")
	t.eq(m["attrs"], attrs_final, "decay applied once per stage")
	t.eq(
		int(_member(e, 2)["age_days"]), age_other_before,
		"unmustered member 2 did not age"
	)
	Paths.remove_tree(home)


func test_timekeep_decline_jump_and_floor_clamp() -> void:
	# Seed-7 member 2 starts with str 4: crossing all three marks in one
	# advance applies 1 + 2 + 3 physical decay, clamping str at 1.
	var pair := _fresh("timekeep_floor")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "session.new")
	_do(j, "chr.add", {"member": 2}, "add 2")
	var e = j.e
	var m := _member(e, 2)
	var st: Dictionary = e.lookup("strains", m["strain"])
	var initial: Dictionary = (m["attrs"] as Dictionary).duplicate(true)
	t.eq(m["strain"], "club_stock", "seed-7 member 2 strain")
	t.eq(int(initial["str"]), 4, "member 2 str 4 oracle (floor case)")
	t.eq(int(initial["int"]), 12, "member 2 int 12 oracle")
	t.eq(int(initial["dex"]), 8, "member 2 dex 8 oracle")
	t.eq(int(initial["con"]), 17, "member 2 con 17 oracle")
	t.eq(int(initial["cha"]), 11, "member 2 cha 11 oracle")
	var keys_initial: Array = (m["attrs"] as Dictionary).keys()
	var year_days := int(e.rules["year_days"])
	var final_bound: int = _threshold_age(
		st, st["decline_marks"][st["decline_marks"].size() - 1], year_days
	)
	var delta: int = final_bound - int(m["age_days"]) + 100
	var out: Variant = Timekeep.advance(e, delta)
	t.eq(out, {}, "multi-stage advance returns {}")
	t.eq(int(m["decline_applied"]), 3, "one advance crosses all three marks")
	t.eq(int(m["attrs"]["str"]), 1, "str floors at 1 (4 - 1 - 2 - 3)")
	t.eq(int(m["attrs"]["dex"]), 2, "dex 8 - 6 = 2")
	t.eq(int(m["attrs"]["con"]), 11, "con 17 - 6 = 11")
	t.eq(int(m["attrs"]["int"]), 11, "int 12 - 1 = 11")
	t.eq(int(m["attrs"]["cha"]), 10, "cha 11 - 1 = 10")
	t.eq(m["attrs"].keys(), keys_initial, "attrs key order preserved")
	t.eq((m["attrs"] as Dictionary).size(), 5, "no extra attrs keys")
	t.eq(e.s["clock_days"], delta, "clock_days equals jump delta")
	var attrs_final: Dictionary = (m["attrs"] as Dictionary).duplicate(true)
	t.eq(Timekeep.advance(e, 1000), {}, "repeat advance returns {}")
	t.eq(m["attrs"], attrs_final, "repeat advance does not re-apply decay")
	t.eq(int(m["decline_applied"]), 3, "decline_applied stays 3 after repeat")
	t.eq(e.s["clock_days"], delta + 1000, "clock continues after repeat")
	Paths.remove_tree(home)

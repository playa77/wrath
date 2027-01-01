# Version: 0.2.0 | 2026-12-31
## Trail + encounters director tests (Task 20): ported from
## tests/traces/test_sites_and_encounters.py (contact alternatives,
## resthouse stay/leave), test_post_domain.py trace12 (trail.move S),
## test_all_feats.py (trail moves) and the Python trail/encounter sources.
##
## All game state is established through production commands (Doc 2 §12a);
## no direct e.s writes. Internal helpers that have no dispatched verb
## (encounters.begin_set/begin_random/begin_ambush/morale_check) and the
## runtime-locked no_party guard are exercised through the documented
## e.call_director internal-handler convention, from states built by
## production commands.
##
## Runtime-locked branches (implemented exactly, unreachable via currently
## ported production verbs):
## - trail.step wall/solid and out-of-bounds guards: province has no
##   wall/solid cells and its entire map border is escarpment (blocked by the
##   escarpment border rule before out-of-bounds can be reached); wall/solid/
##   walkable-edge maps arrive with sites/funicular (T23/T24).
## - lava hazard: province has no lava cells; lava lives on the deeps/
##   ziggurat maps behind the funicular/sites (T23/T24).
## - feature kind "return": not in province features; funicular return path
##   lands at [58,22] (T23/T24).
## - site approach "O" (original site) option: requires feature.id in
##   world.sites, only populated after entering a site (T23).
## - accept_surrender success and morale_check dead-ratio branch: require
##   dead foes, covered by the combat director tests/parity (T21).
## - trail.perform is live since feats T22 (forwards args unchanged to
##   feats.perform); dispatch maps its raw can_perform rejection through
##   e.text and direct call_director calls return the raw error record.
##   trail.step dead-party judge is live since tribunal T26 (judge events +
##   autosave in the same dispatch).
##   Encounter combat delegations are live since Task 21: these tests assert
##   the seed-7 combat start / free-attack outcomes and RNG draw order.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t20-%s-%d-%d" % [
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


func _walk(j, route: String, note: String = "walk") -> Array:
	var out: Array = []
	for i in route.length():
		out.append(
			_do(j, "trail.move", {"dir": route[i]}, note + " move " + str(i + 1))
		)
	return out


func _trigger_encounter(j, note: String = "enc trigger") -> Array:
	# Python test_contact_alternative_paths loop: leave, step S, step N back
	# onto Terminus (post arrival); seed 7 triggers on the 7th S move.
	var final_res: Array = []
	for i in range(7):
		_do(j, "post.leave", {}, note + " leave " + str(i))
		final_res = _do(j, "trail.move", {"dir": "S"}, note + " S " + str(i))
		if i < 6:
			_do(j, "trail.move", {"dir": "N"}, note + " N " + str(i))
	return final_res


func _kit_ids(e, member_id: int) -> Array:
	for m in e.s["roster"]:
		if m["id"] == member_id:
			var out: Array = []
			for item in m["items"]:
				out.append(item["item_id"])
			return out
	return []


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


func _ev_data(res: Array, index: int = 0) -> Dictionary:
	var ev := _ev(res, index)
	var data: Variant = ev.get("data", null)
	return data if typeof(data) == TYPE_DICTIONARY else {}


func _is_err(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _err_reason(v) -> String:
	if not _is_err(v):
		return ""
	return str((v as Dictionary).get("reason", ""))


func _rng_draws_since(e, start: int) -> Array:
	var out: Array = []
	for i in range(start, e.rng.log.size()):
		var row: Dictionary = e.rng.log[i]
		out.append([row["dist"], row["result"]])
	return out


# --- directions, day costs, invalid dir, no_party ---------------------------


func test_step_directions_clock_invalid_and_no_party() -> void:
	for case in [
		["N", [37, 23]],
		["S", [37, 25]],
		["E", [38, 24]],
		["W", [36, 24]],
	]:
		var pair := _fresh("dir_" + str(case[0]))
		var j = pair[0]
		var home: String = pair[1]
		_muster(j)
		_do(j, "post.leave", {}, "dir " + str(case[0]) + " leave")
		var e = j.e
		t.eq(e.s["phase"], "trail", "phase trail " + str(case[0]))
		t.eq(e.s["world"]["pos"], [37, 24], "start pos " + str(case[0]))
		var res := _do(
			j, "trail.move", {"dir": case[0]}, "step " + str(case[0]),
		)
		t.eq(res.size(), 1, "step one event " + str(case[0]))
		t.eq(_ev(res).get("kind", ""), "MAP", "step MAP " + str(case[0]))
		t.eq(
			_ev_data(res).get("cells", null), [case[1]],
			"step cells " + str(case[0]),
		)
		t.eq(e.s["world"]["pos"], case[1], "pos " + str(case[0]))
		t.eq(e.s["moves"], 1, "moves " + str(case[0]))
		t.eq(e.s["clock_days"], 1, "trail day cost 1 " + str(case[0]))
		Paths.remove_tree(home)

	# Invalid/missing/malformed direction rejects and rolls back.
	var pair2 := _fresh("dir_bad")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "bad dir leave")
	_expect_error(
		j2, "trail.move", {}, "Invalid direction.", "missing dir",
	)
	for bad in [null, "X", "north", "", 1, true, [], {}]:
		_expect_error(
			j2, "trail.move", {"dir": bad}, "Invalid direction.",
			"bad dir " + var_to_str(bad),
		)
	Paths.remove_tree(home2)

	# no_party guards are unreachable through dispatch (post.leave requires a
	# party); lock them through the documented direct-handler convention on a
	# fresh engine.
	var pair3 := _fresh("no_party")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	var no_party_step: Variant = j3.e.call_director(
		"trail", "step", {"dir": "N"},
	)
	t.is_true(_is_err(no_party_step), "step no_party error record")
	t.eq(
		_err_reason(no_party_step), "Muster an expedition first.",
		"step no_party text",
	)
	var no_party_camp: Variant = j3.e.call_director("trail", "camp_rest", {})
	t.is_true(_is_err(no_party_camp), "camp_rest no_party error record")
	t.eq(
		_err_reason(no_party_camp), "Muster an expedition first.",
		"camp_rest no_party text",
	)
	var bad_dir_direct: Variant = j3.e.call_director(
		"trail", "step", {"dir": "X"},
	)
	t.is_true(_is_err(bad_dir_direct), "direct invalid dir error record")
	t.eq(
		_err_reason(bad_dir_direct), "runtime_invalid_direction",
		"direction gate precedes party gate (raw reason)",
	)
	Paths.remove_tree(home3)

	# Explicit trail.camp_rest verb: non-ambush camp returns STATE camped,
	# advances one camp day and consumes the pick(3) draw (seed 7 -> 2).
	var pair4 := _fresh("camp_verb")
	var j4 = pair4[0]
	var home4: String = pair4[1]
	_muster(j4)
	_do(j4, "post.leave", {}, "camp verb leave")
	var e4 = j4.e
	var log_before: int = e4.rng.log.size()
	var camp_res := _do(j4, "trail.camp_rest", {}, "camp verb")
	t.eq(camp_res.size(), 1, "camp one event")
	t.eq(_ev(camp_res).get("kind", ""), "STATE", "camp STATE")
	t.eq(_ev_data(camp_res), {"camped": true}, "camped delta")
	t.eq(_ev_data(camp_res).keys(), ["camped"], "camped key order")
	t.eq(e4.s["clock_days"], 1, "camp adds camp_days 1")
	t.eq(e4.s["moves"], 0, "camp does not move")
	t.eq(e4.s["world"]["pos"], [37, 24], "camp position unchanged")
	t.eq(
		_rng_draws_since(e4, log_before), [["pick(3)", 2]],
		"camp ambush roll single pick(3)",
	)
	Paths.remove_tree(home4)


# --- blocked terrain: water, border escarpment, interior escarpment --------


func test_blocked_terrain_and_escarpment_border() -> void:
	# Water block: A* seed-7 safe route to (55,24), adjacent to water (56,24).
	var pair := _fresh("blocked_water")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "water leave")
	var e = j.e
	_walk(j, "EEESSSSSESESEEEEEEESNNNNNNNNEEEEEE", "water route")
	t.eq(e.s["phase"], "trail", "water route ends in trail")
	t.eq(e.s["world"]["pos"], [55, 24], "water route endpoint")
	t.eq(e.s["moves"], 34, "water route moves")
	t.eq(e.s["clock_days"], 41, "water route clock")
	_expect_error(
		j, "trail.move", {"dir": "E"}, "The way is blocked.",
		"water destination blocked",
	)
	Paths.remove_tree(home)

	# Escarpment interior is passable (FR-WLD) and costs 3 days.
	var pair2 := _fresh("escarp_int")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "escarp leave")
	var e2 = j2.e
	var escarp_route := "NNNWWWWWWWWWWWNWNNNNNNNNNNNNWWWWW"
	_walk(j2, escarp_route.substr(0, 32), "escarp prefix")
	t.eq(e2.s["world"]["pos"], [21, 8], "escarp prefix endpoint")
	t.eq(e2.s["clock_days"], 38, "escarp prefix clock")
	t.eq(e2.s["moves"], 32, "escarp prefix moves")
	var inside := _do(j2, "trail.move", {"dir": "W"}, "escarp interior step")
	t.eq(e2.s["world"]["pos"], [20, 8], "entered interior escarpment")
	t.eq(e2.s["moves"], 33, "escarp interior moves")
	t.eq(e2.s["clock_days"], 41, "escarpment day cost 3")
	t.eq(e2.s["phase"], "trail", "escarpment interior passable")
	t.eq(_ev(inside).get("kind", ""), "MAP", "escarpment step MAP")
	t.eq(_ev_data(inside).get("cells", null), [[20, 8]], "escarp cells")
	Paths.remove_tree(home2)

	# Border escarpment is blocked. The 10th move lands on river: table
	# denominator 0 skips the encounter roll, then the camp ambush roll hits
	# (pick(3)=0) but the empty river pool means begin_ambush returns [] (no
	# STATE camped, no encounter) while the camp day still advances.
	var pair3 := _fresh("escarp_border")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "border leave")
	var e3 = j3.e
	var border_route := "SSSSSSSNNNSSSSSSSSSSSSSSSSSSSS"
	t.eq(border_route.length(), 30, "border route length oracle")
	var first10 := _walk(j3, border_route.substr(0, 10), "border first 10")
	t.eq(e3.s["world"]["pos"], [37, 28], "border step 10 pos")
	t.eq(e3.s["moves"], 10, "border step 10 moves")
	t.eq(e3.s["clock_days"], 13, "border step 10 clock (river 2 + camp 1)")
	t.eq(e3.s["phase"], "trail", "empty-pool river ambush stays in trail")
	t.eq(first10[9].size(), 1, "empty-pool ambush emits no STATE")
	t.eq(_ev(first10[9]).get("kind", ""), "MAP", "step 10 only MAP")
	_walk(j3, border_route.substr(10), "border remaining")
	t.eq(e3.s["world"]["pos"], [37, 48], "border endpoint")
	t.eq(e3.s["moves"], 30, "border moves")
	t.eq(e3.s["clock_days"], 35, "border clock")
	t.eq(e3.s["phase"], "trail", "border route still trail")
	_expect_error(
		j3, "trail.move", {"dir": "S"}, "The way is blocked.",
		"border escarpment blocked",
	)
	Paths.remove_tree(home3)


# --- river hazard, river day cost, dead-party tribunal delegation ----------


func test_river_hazard_and_dead_party_judge_delegation() -> void:
	var pair := _fresh("river")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "river leave")
	var e = j.e
	_do(j, "trail.move", {"dir": "W"}, "river W1")
	_do(j, "trail.move", {"dir": "W"}, "river W2")
	t.eq(e.s["world"]["pos"], [35, 24], "two trail steps")
	t.eq(e.s["clock_days"], 2, "trail day cost")
	var log_before: int = e.rng.log.size()
	var third := _do(j, "trail.move", {"dir": "W"}, "river W3")
	t.eq(e.s["world"]["pos"], [34, 24], "entered river cell")
	t.eq(e.s["moves"], 3, "river move count")
	t.eq(e.s["clock_days"], 4, "river day cost 2")
	t.eq(_ev(third).get("kind", ""), "MAP", "river step MAP only")
	t.eq(_ev_data(third).get("cells", null), [[34, 24]], "river cells")
	var expected_hp := [0, 4, 0, 8, 0, 0]
	var expected_vital := ["dead", "okay", "dead", "okay", "dead", "dead"]
	for i in 6:
		var m: Dictionary = e.s["roster"][i]
		t.eq(m["hp_cur"], expected_hp[i], "river member %d hp" % (i + 1))
		t.eq(m["vital"], expected_vital[i], "river member %d vital" % (i + 1))
	t.eq(
		_rng_draws_since(e, log_before),
		[
			["d100", 77], ["2d10", 18], ["d100", 59], ["2d10", 4],
			["d100", 35], ["2d10", 10], ["d100", 8], ["d100", 94],
			["2d10", 15], ["d100", 88], ["2d10", 13],
		],
		"river swim d100-then-2d10 order; <=swim skips dice",
	)

	# Fourth W kills member 2; only member 4 remains alive.
	var log_before4: int = e.rng.log.size()
	_do(j, "trail.move", {"dir": "W"}, "river W4")
	t.eq(e.s["world"]["pos"], [33, 24], "second river cell")
	t.eq(e.s["moves"], 4, "river move 4")
	t.eq(e.s["clock_days"], 6, "river cost 2 again")
	t.eq(e.s["roster"][1]["vital"], "dead", "member 2 dies")
	t.eq(e.s["roster"][3]["hp_cur"], 8, "member 4 unharmed (d100 <= swim)")
	t.eq(e.s["roster"][3]["vital"], "okay", "member 4 alive")
	t.eq(
		_rng_draws_since(e, log_before4),
		[["d100", 92], ["2d10", 13], ["d100", 3]],
		"second river step draws",
	)

	# Fifth W kills member 4 on the river and leaves no living party: step
	# delegates to tribunal.judge (live since T26), which judges every
	# mustered member in roster order and autosaves at post 1.
	var fifth := _do(
		j, "trail.move", {"dir": "W"}, "dead party delegates to tribunal judge"
	)
	t.eq(fifth.size(), 8, "fifth W MAP + six judge MSGs + autosave")
	t.eq(_ev(fifth, 0).get("kind", ""), "MAP", "fifth W MAP first")
	t.eq(
		_ev_data(fifth, 0).get("cells", []), [[32, 24]], "fifth W cells"
	)
	var judge_msgs := [
		["hollowed", 1], ["returned", 2], ["hollowed", 3],
		["returned", 4], ["returned", 5], ["hollowed", 6],
	]
	for i in judge_msgs.size():
		t.eq(
			_ev(fifth, i + 1).get("kind", ""), "MSG",
			"judge MSG %d kind" % (i + 1)
		)
		t.eq(
			_ev_data(fifth, i + 1),
			{
				"txt_id": judge_msgs[i][0],
				"fmt": {"member": judge_msgs[i][1]},
			},
			"judge MSG %d payload" % (i + 1)
		)
	t.eq(_ev(fifth, 7).get("kind", ""), "SAVE_WRITTEN", "judge autosave last")
	t.eq(e.s["phase"], "post", "dead party returns to post phase")
	t.eq(e.s["world"]["pos"], [37, 24], "dead party returns to post pos")
	t.eq(e.s["moves"], 5, "dead party keeps move 5")
	t.eq(e.s["clock_days"], 8, "dead party keeps clock 8")
	t.eq(e.s["expedition"]["treasury"], 0, "dead party zeros treasury")
	t.eq(e.s["roster"][0]["vital"], "hollowed", "member1 hollowed")
	t.eq(e.s["roster"][0]["frozen"], true, "member1 frozen")
	t.eq(e.s["roster"][3]["vital"], "okay", "member4 returned")
	t.eq(e.s["roster"][3]["hp_cur"], 4, "member4 returned hp 4")
	Paths.remove_tree(home)


# --- site approach prompt ---------------------------------------------------


func test_site_approach_menu_and_script_ctx() -> void:
	var pair := _fresh("site")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "site leave")
	var e = j.e
	var first := _walk(j, "SSSS", "site first four")
	t.eq(e.s["world"]["pos"], [37, 28], "site step 4 pos")
	t.eq(e.s["clock_days"], 5, "river step costs 2 days")
	t.eq(first[3].size(), 1, "river step only MAP")
	var rest := _walk(j, "SSWWW", "site rest")
	t.eq(e.s["world"]["pos"], [34, 30], "site approach endpoint")
	t.eq(e.s["moves"], 9, "site approach moves")
	t.eq(e.s["clock_days"], 10, "site approach clock")
	t.eq(e.s["phase"], "trail", "site approach stays trail")
	var last: Array = rest[4]
	t.eq(last.size(), 2, "site approach MAP + MENU")
	t.eq(_ev(last, 0).get("kind", ""), "MAP", "site approach MAP first")
	t.eq(
		_ev_data(last, 0).get("cells", null), [[34, 30]],
		"site approach cells",
	)
	var menu := _ev(last, 1)
	t.eq(menu.get("kind", ""), "MENU", "site approach MENU second")
	var mdata := _ev_data(last, 1)
	t.eq(
		mdata.keys(), ["menu_id", "ctx", "slots"], "site menu key order",
	)
	t.eq(mdata.get("menu_id", ""), "enter_site", "site menu id")
	t.eq(mdata.get("ctx", null), {}, "site menu ctx empty")
	var slots: Array = mdata.get("slots", [])
	t.eq(slots.size(), 2, "Y/N slots without world.sites entry")
	if slots.size() > 0:
		t.eq(
			slots[0],
			{
				"key": "Y",
				"label": "Enter The Map Room",
				"verb": "menu.choose",
				"args": {"option_key": "Y"},
			},
			"site Y slot oracle",
		)
		if typeof(slots[0]) == TYPE_DICTIONARY:
			t.eq(
				(slots[0] as Dictionary).keys(),
				["key", "label", "verb", "args"], "slot key order",
			)
	if slots.size() > 1:
		t.eq(
			slots[1],
			{
				"key": "N",
				"label": "Leave",
				"verb": "menu.choose",
				"args": {"option_key": "N"},
			},
			"site N slot oracle",
		)
	var ctx_v: Variant = e.s.get("script_ctx", null)
	t.eq(
		ctx_v, {"kind": "site_approach", "site": "site01"},
		"site approach script_ctx",
	)
	if typeof(ctx_v) == TYPE_DICTIONARY:
		t.eq(
			(ctx_v as Dictionary).keys(), ["kind", "site"],
			"site script_ctx key order",
		)
	var ret := _do(
		j, "menu.choose", {"option_key": "N"}, "site approach leave",
	)
	t.eq(ret.size(), 1, "site leave one event")
	t.eq(_ev(ret).get("kind", ""), "MENU", "site leave MENU")
	t.eq(_ev_data(ret).get("menu_id", ""), "trail", "site leave trail menu")
	t.is_null(e.s.get("script_ctx", "missing"), "site ctx cleared")
	t.eq(e.s["phase"], "trail", "site leave back in trail")
	Paths.remove_tree(home)


# --- resthouse prompt, unfunded stay, leave, funded stay -------------------


func test_resthouse_route_camp_script_ctx_and_unfunded_stay() -> void:
	var pair := _fresh("rest_unfunded")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "resthouse leave")
	var route := "NNNNWWWWWWWWWNNSSNNNNNNEEEEE"
	var results := _walk(j, route, "resthouse route")
	# Camps on the 10th and 20th moves: MAP + STATE camped.
	for step_idx in [9, 19]:
		var r: Array = results[step_idx]
		t.eq(r.size(), 2, "camp step %d events" % (step_idx + 1))
		t.eq(_ev(r, 0).get("kind", ""), "MAP", "camp MAP first")
		t.eq(_ev(r, 1).get("kind", ""), "STATE", "camp STATE second")
		t.eq(_ev_data(r, 1), {"camped": true}, "camped delta")
		t.eq(_ev_data(r, 1).keys(), ["camped"], "camped key order")
	var e = j.e
	t.eq(e.s["world"]["pos"], [33, 14], "resthouse endpoint")
	t.eq(e.s["moves"], 28, "resthouse route moves")
	t.eq(e.s["clock_days"], 32, "resthouse route clock")
	t.eq(e.s["phase"], "trail", "resthouse feature stays trail")
	var last: Array = results[27]
	t.eq(last.size(), 2, "resthouse MAP + MENU")
	var menu_data := _ev_data(last, 1)
	t.eq(menu_data.get("menu_id", ""), "resthouse", "resthouse menu id")
	t.eq(menu_data.get("ctx", null), {}, "resthouse menu ctx")
	var slots: Array = menu_data.get("slots", [])
	t.eq(
		slots,
		[
			{
				"key": "1",
				"label": "Stay ($275)",
				"verb": "menu.choose",
				"args": {"resthouse": true},
			},
			{
				"key": "2",
				"label": "Leave",
				"verb": "menu.return",
				"args": {},
			},
		],
		"resthouse menu slots oracle",
	)
	if slots.size() > 0 and typeof(slots[0]) == TYPE_DICTIONARY:
		t.eq(
			(slots[0] as Dictionary).keys(),
			["key", "label", "verb", "args"], "resthouse slot key order",
		)
	var ctx_v: Variant = e.s.get("script_ctx", null)
	t.eq(ctx_v, {
		"kind": "script",
		"id": "resthouse",
		"special": null,
		"tail": [],
		"options": [
			{"label": "Stay ($275)", "then": []},
			{"label": "Leave", "then": []},
		],
	}, "resthouse script_ctx")
	if typeof(ctx_v) == TYPE_DICTIONARY:
		t.eq(
			(ctx_v as Dictionary).keys(),
			["kind", "id", "special", "tail", "options"],
			"resthouse ctx key order",
		)
		var opts: Array = (ctx_v as Dictionary).get("options", [])
		if opts.size() > 0 and typeof(opts[0]) == TYPE_DICTIONARY:
			t.eq(
				(opts[0] as Dictionary).keys(), ["label", "then"],
				"resthouse option key order",
			)
	# A script-kind prompt blocks movement until answered.
	_expect_error(
		j, "trail.move", {"dir": "W"},
		"Answer the current prompt first.", "resthouse prompt guard",
	)
	# Unfunded stay rejects and rolls back.
	_expect_error(
		j, "menu.choose", {"resthouse": true},
		"You can't afford that", "unfunded resthouse stay",
	)
	var ret := _do(j, "menu.return", {}, "resthouse menu.return")
	t.eq(ret.size(), 1, "menu.return one event")
	t.eq(_ev(ret).get("kind", ""), "MENU", "menu.return MENU")
	t.eq(_ev_data(ret).get("menu_id", ""), "trail", "menu.return trail menu")
	t.is_null(e.s.get("script_ctx", "missing"), "resthouse ctx cleared")
	t.eq(e.s["phase"], "trail", "resthouse leave stays trail")
	var mv := _do(j, "trail.move", {"dir": "W"}, "move after resthouse leave")
	t.eq(mv.size(), 1, "move after leave one event")
	t.eq(e.s["world"]["pos"], [32, 14], "move after leave pos")
	t.eq(e.s["clock_days"], 33, "move after leave clock")
	Paths.remove_tree(home)


func test_resthouse_funded_stay_clock_and_treasury() -> void:
	var pair := _fresh("rest_funded")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(
		j, "credit.withdraw", {"member": 1, "amount": 275},
		"resthouse withdraw 275",
	)
	var e = j.e
	t.eq(e.s["expedition"]["treasury"], 275, "treasury funded 275")
	_do(j, "post.leave", {}, "funded resthouse leave")
	_walk(j, "NNNNWWWWWWWWWNNSSNNNNNNEEEEE", "funded resthouse route")
	t.eq(e.s["world"]["pos"], [33, 14], "funded resthouse endpoint")
	t.eq(e.s["expedition"]["treasury"], 275, "route spends nothing")
	t.eq(e.s["clock_days"], 32, "funded route clock")
	var log_before := PyJson.dumps(e.rng.log)
	var res := _do(
		j, "menu.choose", {"resthouse": true}, "funded resthouse stay",
	)
	t.eq(res.size(), 2, "stay STATE + MENU")
	t.eq(_ev(res, 0).get("kind", ""), "STATE", "stay STATE first")
	t.eq(_ev_data(res, 0), {"rested": true}, "rested delta")
	t.eq(_ev_data(res, 0).keys(), ["rested"], "rested key order")
	t.eq(_ev(res, 1).get("kind", ""), "MENU", "stay MENU second")
	t.eq(_ev_data(res, 1).get("menu_id", ""), "trail", "stay trail menu")
	t.eq(e.s["clock_days"], 39, "stay advances rest_days 7")
	t.eq(e.s["expedition"]["treasury"], 0, "stay charges 275")
	t.is_null(e.s.get("script_ctx", "missing"), "stay clears ctx")
	t.eq(e.s["phase"], "trail", "stay returns to trail")
	t.eq(PyJson.dumps(e.rng.log), log_before, "stay consumes no rng")
	Paths.remove_tree(home)


# --- post feature arrival + trail.inspect -----------------------------------


func test_post_arrival_events_and_trail_inspect() -> void:
	var pair := _fresh("post_arrive")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "post arrival leave")
	var e = j.e
	_do(j, "trail.move", {"dir": "N"}, "north of post")
	t.eq(e.s["world"]["pos"], [37, 23], "north of post pos")
	var log_before: int = e.rng.log.size()
	var res := _do(j, "trail.move", {"dir": "S"}, "step onto post")
	t.eq(e.s["phase"], "post", "arrive sets phase post")
	t.eq(e.s["post_context"], 1, "arrive post_context 1")
	t.eq(e.s["world"]["pos"], [37, 24], "arrive pos")
	t.is_null(e.s.get("script_ctx", "missing"), "arrive clears script_ctx")
	t.is_null(e.s.get("combat", "missing"), "arrive clears combat")
	t.eq(res.size(), 4, "arrive MAP + STATE + SAVE + MENU")
	t.eq(_ev(res, 0).get("kind", ""), "MAP", "arrive MAP first")
	t.eq(
		_ev_data(res, 0).get("cells", null), [[37, 24]], "arrive cells",
	)
	t.eq(_ev(res, 1).get("kind", ""), "STATE", "arrive STATE second")
	t.eq(_ev_data(res, 1), {"xp_share": 0}, "arrive xp_share 0")
	t.eq(_ev_data(res, 1).keys(), ["xp_share"], "xp_share key order")
	t.eq(_ev(res, 2).get("kind", ""), "SAVE_WRITTEN", "arrive SAVE third")
	t.eq(_ev(res, 3).get("kind", ""), "MENU", "arrive MENU fourth")
	t.eq(_ev_data(res, 3).get("menu_id", ""), "post", "arrive post menu")
	t.eq(_ev_data(res, 3).get("slots", null), [], "arrive post slots")
	t.eq(e.s["world"]["visited_posts"], [1], "already visited post stays 1")
	t.eq(e.s["shop_page"], 0, "arrive refreshes shop_page")
	t.eq(e.s["stock"].size(), 47, "arrive refreshes stock 47")
	t.eq(e.s["expedition"]["leg_xp"], 0, "arrive resets leg_xp")
	t.eq(
		_rng_draws_since(e, log_before), [["pick(40)", 22]],
		"arrive open_stock single pick(40)",
	)
	Paths.remove_tree(home)

	# trail.inspect STATE shape, key order and live values.
	var pair2 := _fresh("inspect")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "inspect leave")
	var e2 = j2.e
	var ires := _do(j2, "trail.inspect", {}, "trail inspect")
	t.eq(ires.size(), 1, "inspect one event")
	t.eq(_ev(ires).get("kind", ""), "STATE", "inspect STATE")
	var data := _ev_data(ires)
	t.eq(
		data.keys(), ["expedition", "members", "clock_days"],
		"inspect key order",
	)
	t.eq(data.get("clock_days", -1), 0, "inspect clock 0")
	t.eq(
		(data.get("expedition", {}) as Dictionary).get("members", []),
		[1, 2, 3, 4, 5, 6], "inspect expedition members",
	)
	t.eq(
		(data.get("expedition", {}) as Dictionary).get("treasury", -1), 0,
		"inspect treasury 0",
	)
	var members: Array = data.get("members", [])
	t.eq(members.size(), 6, "inspect six party members")
	if members.size() > 0:
		var m0: Dictionary = members[0]
		t.eq(m0.get("id", -1), 1, "inspect first member id")
		t.eq(m0.get("name", ""), "Arden", "inspect seed-7 first name")
	_do(j2, "trail.move", {"dir": "N"}, "inspect move")
	var ires2 := _do(j2, "trail.inspect", {}, "trail inspect after move")
	t.eq(
		_ev_data(ires2).get("clock_days", -1), 1,
		"inspect clock updates after move",
	)
	Paths.remove_tree(home2)


# --- trail.use_tonic + trail.perform delegation -----------------------------


func test_use_tonic_and_perform_delegation() -> void:
	var pair := _fresh("tonic")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(
		j, "credit.withdraw", {"member": 1, "amount": 1000},
		"tonic withdraw",
	)
	_do(
		j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"},
		"buy nerve",
	)
	_do(
		j, "shop.buy", {"member": 1, "item_id": "radium_tonic_1"},
		"buy radium",
	)
	_do(
		j, "shop.buy", {"member": 1, "item_id": "folio_IV"},
		"buy folio",
	)
	_do(j, "post.leave", {}, "tonic leave")
	var e = j.e
	t.eq(
		_kit_ids(e, 1),
		[
			"melee_1", "shield_1", "armor_1", "fire_1",
			"nerve_tonic_1", "radium_tonic_1", "folio_IV",
		],
		"kit before tonics",
	)
	var res := _do(
		j, "trail.use_tonic", {"member": 1, "item": "nerve_tonic_1"},
		"trail use nerve item",
	)
	t.eq(res.size(), 1, "nerve use one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "nerve use STATE")
	t.eq(
		_ev_data(res), {"used": "nerve_tonic_1", "target": 1},
		"nerve used/target",
	)
	t.eq(
		_ev_data(res).keys(), ["used", "target"],
		"used/target key order",
	)
	t.eq(
		_kit_ids(e, 1).has("nerve_tonic_1"), false, "nerve consumed",
	)
	res = _do(
		j, "trail.use_tonic",
		{"member": 1, "tonic": "radium_tonic_1", "target_member": 2},
		"trail use radium tonic key",
	)
	t.eq(
		_ev_data(res), {"used": "radium_tonic_1", "target": 2},
		"radium used/target via tonic arg",
	)
	t.eq(
		e.s["roster"][1]["mp_cur"], e.s["roster"][1]["mp_max"],
		"radium target full mp capped",
	)
	t.eq(
		_kit_ids(e, 1).has("radium_tonic_1"), false, "radium consumed",
	)
	t.eq(
		_kit_ids(e, 2).has("radium_tonic_1"), false, "target kit untouched",
	)
	# Truthy tonic takes precedence over item; tonic erased before outfitter.
	_expect_error(
		j, "trail.use_tonic",
		{"member": 1, "tonic": "nope", "item": "folio_IV"},
		"Item is not carried.", "truthy tonic precedence",
	)
	# Falsy tonic falls back to item (Python `tonic or item`).
	_expect_error(
		j, "trail.use_tonic", {"member": 1, "tonic": null, "item": "nope"},
		"Item is not carried.", "falsy tonic falls back to item",
	)
	# Missing item passes item=None to outfitter -> not carried.
	_expect_error(
		j, "trail.use_tonic", {"member": 1},
		"Item is not carried.", "missing tonic/item",
	)
	# Folio phase gate reachable now through the trail verb.
	_expect_error(
		j, "trail.use_tonic", {"member": 1, "item": "folio_IV"},
		"Read folios at a post.", "folio on trail",
	)
	# perform delegates the args dict unchanged to live feats.perform (T22):
	# member 1 knows feat 5, not 58; dispatch maps the raw can_perform
	# rejection through e.text, while direct call_director keeps the raw id.
	_expect_error(
		j, "trail.perform", {"member": 1, "feat": 58},
		"Feat is not known.", "trail.perform T22 delegation",
	)
	var direct_perform: Variant = e.call_director(
		"trail", "perform", {"member": 1, "feat": 58},
	)
	t.is_true(_is_err(direct_perform), "direct perform error record")
	t.eq(
		_err_reason(direct_perform), "runtime_feat_is_not_known",
		"direct perform raw can_perform rejection reason",
	)
	Paths.remove_tree(home)


# --- encounter trigger, shapes, refusal, combat delegations -----------------


func test_encounter_trigger_shape_and_refusals() -> void:
	var pair := _fresh("enc_trigger")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var final_res := _trigger_encounter(j, "enc")
	t.eq(e.s["phase"], "encounter", "encounter phase")
	t.eq(e.s["world"]["pos"], [37, 25], "encounter pos")
	t.eq(e.s["moves"], 13, "encounter moves")
	t.eq(e.s["clock_days"], 13, "encounter clock")
	t.eq(e.s.get("menu_id", ""), "encounter", "encounter menu_id")
	t.eq(final_res.size(), 4, "encounter MAP + MSG + STATE + MENU")
	t.eq(_ev(final_res, 0).get("kind", ""), "MAP", "encounter MAP")
	t.eq(
		_ev_data(final_res, 0).get("cells", null), [[37, 25]],
		"encounter cell",
	)
	t.eq(_ev(final_res, 1).get("kind", ""), "MSG", "encounter MSG")
	t.eq(
		_ev_data(final_res, 1), {"txt_id": "menace", "fmt": {}},
		"menace MSG payload",
	)
	t.eq(
		_ev_data(final_res, 1).keys(), ["txt_id", "fmt"], "MSG key order",
	)
	t.eq(_ev(final_res, 2).get("kind", ""), "STATE", "encounter STATE")
	t.eq(
		_ev_data(final_res, 2).keys(), ["foes"], "encounter STATE keys",
	)
	t.eq(_ev(final_res, 3).get("kind", ""), "MENU", "encounter MENU")
	t.eq(
		_ev_data(final_res, 3),
		{"menu_id": "encounter", "ctx": {}, "slots": []},
		"encounter menu event",
	)
	# RNG order: encounter roll pick(12)=0, pool pick(4)=2 (id 8), count
	# pick(6)=5 -> 6 feral ape-men.
	var log_size: int = e.rng.log.size()
	var tail: Array = []
	for idx in range(log_size - 3, log_size):
		var row: Dictionary = e.rng.log[idx]
		tail.append([row["dist"], row["result"], row["caller"], row["tick"]])
	t.eq(
		tail,
		[
			["pick(12)", 0, "trail.move", 27],
			["pick(4)", 2, "trail.move", 27],
			["pick(6)", 5, "trail.move", 27],
		],
		"encounter rng draws order",
	)

	var c_v: Variant = e.s.get("combat", null)
	t.is_true(typeof(c_v) == TYPE_DICTIONARY, "combat dict installed")
	var c: Dictionary = c_v if typeof(c_v) == TYPE_DICTIONARY else {}
	t.eq(
		c.keys(),
		[
			"round", "foes", "allies", "assign", "redo_open", "sleep_start",
			"treasure", "fields", "origin_phase", "origin_map",
			"initial_count", "set_id", "on_win", "wrestle",
		],
		"combat dict key order",
	)
	t.eq(c.get("round", -1), 1, "combat round 1")
	t.eq(c.get("allies", null), [], "combat allies empty")
	t.eq(c.get("assign", null), {}, "combat assign empty")
	t.eq(c.get("redo_open", true), false, "combat redo_open false")
	t.eq(c.get("sleep_start", true), false, "combat sleep_start false")
	t.eq(c.get("treasure", null), {}, "combat treasure empty")
	t.eq(c.get("fields", null), [], "combat fields empty")
	t.eq(c.get("origin_phase", ""), "trail", "combat origin_phase trail")
	t.eq(c.get("origin_map", ""), "province", "combat origin_map province")
	t.eq(c.get("initial_count", -1), 6, "combat initial_count 6")
	t.is_null(c.get("set_id", "x"), "combat set_id null")
	t.eq(c.get("on_win", null), [], "combat on_win empty")
	t.eq(c.get("wrestle", true), false, "combat wrestle false")

	var foes: Array = c.get("foes", [])
	t.eq(foes.size(), 6, "six foes")
	var foe_keys := [
		"id", "menace_id", "ref", "rank", "name", "body", "vital", "status",
		"hp_cur", "hp_max", "casts_left", "fields", "sleep_rounds",
	]
	var body_expected := {
		"head": {"sev": "ok", "dmg_taken": 0},
		"torso": {"sev": "ok", "dmg_taken": 0},
		"arm_l": {"sev": "ok", "dmg_taken": 0},
		"arm_r": {"sev": "ok", "dmg_taken": 0},
		"leg_l": {"sev": "ok", "dmg_taken": 0},
		"leg_r": {"sev": "ok", "dmg_taken": 0},
	}
	for i in foes.size():
		var f: Dictionary = foes[i]
		t.eq(f.keys(), foe_keys, "foe %d key order" % i)
		t.eq(f.get("id", -1), i + 1, "foe %d id" % i)
		t.eq(f.get("rank", -1), i + 1, "foe %d rank" % i)
		t.eq(f.get("menace_id", -1), 8, "foe %d menace_id" % i)
		t.eq(f.get("ref", ""), "foe", "foe %d ref" % i)
		t.eq(f.get("name", ""), "feral ape-man", "foe %d name" % i)
		t.eq(f.get("vital", ""), "okay", "foe %d vital" % i)
		t.eq(f.get("status", ""), "okay", "foe %d status" % i)
		t.eq(f.get("hp_cur", -1), 20, "foe %d hp_cur" % i)
		t.eq(f.get("hp_max", -1), 20, "foe %d hp_max" % i)
		t.eq(f.get("casts_left", -1), 0, "foe %d casts_left" % i)
		t.eq(f.get("fields", null), [], "foe %d fields" % i)
		t.eq(f.get("sleep_rounds", -1), 0, "foe %d sleep_rounds" % i)
		t.eq(f.get("body", {}), body_expected, "foe %d fresh body" % i)
		t.eq(
			(f.get("body", {}) as Dictionary).keys(),
			["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"],
			"foe %d body area order" % i,
		)
	t.eq(
		_ev_data(final_res, 2).get("foes", []), foes,
		"STATE foes mirror combat foes",
	)

	# accept_surrender refuses with 0 dead of 6 and rolls back.
	_expect_error(
		j, "enc.accept_surrender", {},
		"The menaces refuse to surrender.", "accept_surrender refusal",
	)
	var log_before := PyJson.dumps(e.rng.log)
	var direct_surrender: Variant = e.call_director(
		"encounters", "accept_surrender", {},
	)
	t.is_true(_is_err(direct_surrender), "direct surrender error record")
	t.eq(
		_err_reason(direct_surrender),
		"runtime_the_menaces_refuse_to_surrender",
		"raw refusal reason id",
	)
	t.eq(PyJson.dumps(e.rng.log), log_before, "surrenders draw no rng")

	# Encounter combat delegations are live since Task 21. Fresh seed-7
	# encounters verify each verb's dispatch outcome and RNG draw order
	# against the Python oracle: fight starts combat with no draws; parley
	# (chance(0)) and beg_mercy (chance(60)) fail into start; flee fails
	# chance(50) and resolves free attacks before start.
	for verb in ["enc.fight", "enc.parley", "enc.beg_mercy", "enc.flee"]:
		var pair_live := _fresh("enc_live_" + str(verb))
		var jl = pair_live[0]
		var home_live: String = pair_live[1]
		_muster(jl, "live " + str(verb))
		_trigger_encounter(jl, "live " + str(verb))
		var el = jl.e
		var log_start: int = el.rng.log.size()
		var res_live := _do(jl, verb, {}, "live " + str(verb))
		t.eq(el.s["phase"], "combat", verb + " enters combat")
		t.eq(el.s["menu_id"], "tactic", verb + " tactic menu tracked")
		t.eq(el.s["combat"]["round"], 1, verb + " round 1")
		t.eq(el.s["combat"]["assign"], {}, verb + " assign empty")
		var expected_draws: Array = []
		if verb == "enc.parley":
			expected_draws = [["chance(0)", 0]]
		elif verb == "enc.beg_mercy":
			expected_draws = [["chance(60)", 0]]
		elif verb == "enc.flee":
			expected_draws = [
				["chance(50)", 0], ["pick(6)", 5], ["d100", 58],
				["pick(6)", 2], ["d100", 92], ["pick(6)", 3], ["d100", 86],
				["pick(6)", 2], ["d100", 3], ["1d8", 8], ["d100", 46],
				["pick(5)", 1], ["d100", 79], ["pick(5)", 0], ["d100", 64],
			]
			t.eq(res_live.size(), 2, "flee free attack event count")
			t.eq(
				_ev_data(res_live, 0),
				{"foe": 4, "target": 3, "damage": 7},
				"flee free attack hit payload",
			)
			t.eq(
				_ev_data(res_live, 1),
				{"menu_id": "tactic", "ctx": {"member": 1}, "slots": []},
				"flee failure start menu",
			)
			t.eq(el.s["roster"][2]["vital"], "dead", "flee kills member 3")
			t.eq(el.s["roster"][2]["hp_cur"], 0, "member 3 hp 0")
		else:
			t.eq(res_live.size(), 1, verb + " single menu event")
			t.eq(
				_ev_data(res_live, 0),
				{"menu_id": "tactic", "ctx": {"member": 1}, "slots": []},
				verb + " start menu payload",
			)
		t.eq(
			_rng_draws_since(el, log_start), expected_draws,
			verb + " draw order oracle",
		)
		Paths.remove_tree(home_live)
	Paths.remove_tree(home)


func test_encounter_direct_draw_order_morale_and_helpers() -> void:
	# Direct handler calls (no dispatch rollback) prove parley/beg_mercy/flee
	# draw their chance BEFORE delegating to live combat (Python RNG order).
	var chance_cases := [
		["parley", "chance(0)", 0],
		["beg_mercy", "chance(60)", 0],
		["flee", "chance(50)", 0],
	]
	for case in chance_cases:
		var pair := _fresh("enc_direct_" + str(case[0]))
		var j = pair[0]
		var home: String = pair[1]
		_muster(j)
		_trigger_encounter(j, "direct " + str(case[0]))
		var e = j.e
		var verb_name: String = case[0]
		var log_size: int = e.rng.log.size()
		var res: Variant = e.call_director("encounters", verb_name, {})
		t.is_true(typeof(res) == TYPE_ARRAY, verb_name + " returns events")
		t.eq(e.s["phase"], "combat", verb_name + " enters combat")
		t.eq(
			e.s["menu_id"], "encounter",
			verb_name + " direct call leaves menu_id",
		)
		t.is_true(
			e.rng.log.size() > log_size,
			verb_name + " draws before delegation",
		)
		if e.rng.log.size() > log_size:
			var row: Dictionary = e.rng.log[log_size]
			t.eq(row["dist"], case[1], verb_name + " first draw dist")
			t.eq(row["result"], case[2], verb_name + " first draw result")
		if verb_name == "flee":
			var flee_events: Array = res if typeof(res) == TYPE_ARRAY else []
			t.eq(flee_events.size(), 2, "flee free attack event count")
			t.eq(
				_ev_data(flee_events, 0),
				{"foe": 4, "target": 3, "damage": 7},
				"flee free attack hit payload",
			)
			t.eq(
				_ev_data(flee_events, 1),
				{"menu_id": "tactic", "ctx": {"member": 1}, "slots": []},
				"flee failure start menu",
			)
			t.eq(
				_rng_draws_since(e, log_size),
				[
					["chance(50)", 0], ["pick(6)", 5], ["d100", 58],
					["pick(6)", 2], ["d100", 92], ["pick(6)", 3],
					["d100", 86], ["pick(6)", 2], ["d100", 3],
					["1d8", 8], ["d100", 46], ["pick(5)", 1],
					["d100", 79], ["pick(5)", 0], ["d100", 64],
				],
				"flee chance + free attacks draw oracle",
			)
			t.eq(
				e.s["roster"][2]["vital"], "dead",
				"flee free attack kills member 3",
			)
		else:
			var menu_events: Array = res if typeof(res) == TYPE_ARRAY else []
			t.eq(menu_events.size(), 1, verb_name + " single menu event")
			t.eq(
				_ev_data(menu_events, 0),
				{"menu_id": "tactic", "ctx": {"member": 1}, "slots": []},
				verb_name + " start menu payload",
			)
			t.eq(
				e.rng.log.size(), log_size + 1,
				verb_name + " draws once before delegation",
			)
		Paths.remove_tree(home)

	# fight starts combat directly without drawing.
	var pair2 := _fresh("enc_direct_fight")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_trigger_encounter(j2, "direct fight")
	var e2 = j2.e
	var log_before := PyJson.dumps(e2.rng.log)
	var before_state := _snapshot(e2.s)
	var fight_res: Variant = e2.call_director("encounters", "fight", {})
	t.is_true(typeof(fight_res) == TYPE_ARRAY, "direct fight returns events")
	var fight_events: Array = fight_res if typeof(fight_res) == TYPE_ARRAY else []
	t.eq(fight_events.size(), 1, "direct fight single menu event")
	t.eq(
		_ev_data(fight_events, 0),
		{"menu_id": "tactic", "ctx": {"member": 1}, "slots": []},
		"direct fight start menu payload",
	)
	t.eq(PyJson.dumps(e2.rng.log), log_before, "fight draws no rng")
	t.eq(e2.s["phase"], "combat", "direct fight sets phase combat")
	t.eq(
		e2.s["menu_id"], "encounter",
		"direct fight leaves menu_id untouched",
	)
	t.eq(e2.s["combat"]["round"], 1, "direct fight round 1")
	t.eq(
		e2.s["combat"]["sleep_start"], false, "direct fight no sleep_start",
	)
	t.is_true(
		_snapshot(e2.s) != before_state, "direct fight mutates phase",
	)
	Paths.remove_tree(home2)

	# morale_check with no dead foes returns [] without drawing.
	var pair3 := _fresh("morale")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_trigger_encounter(j3, "morale")
	var e3 = j3.e
	var morale_log := PyJson.dumps(e3.rng.log)
	var morale_state := _snapshot(e3.s)
	var morale_res: Variant = e3.call_director("encounters", "morale_check", {})
	t.eq(morale_res, [], "morale_check no losses returns []")
	t.eq(PyJson.dumps(e3.rng.log), morale_log, "morale no-loss draws none")
	t.eq(_snapshot(e3.s), morale_state, "morale no-loss no mutation")
	Paths.remove_tree(home3)

	# begin_set custom set_def extras + lookup error propagation (no partial
	# mutation when a menace lookup fails).
	var pair4 := _fresh("begin_set")
	var j4 = pair4[0]
	var home4: String = pair4[1]
	_muster(j4)
	_do(j4, "post.leave", {}, "begin_set leave")
	var e4 = j4.e
	var set_res: Variant = e4.call_director(
		"encounters", "begin_set",
		{
			"foes": [1, 1],
			"sleep_start": true,
			"set_id": "site_x",
			"on_win": ["flag"],
			"wrestle": true,
		},
	)
	t.is_true(typeof(set_res) == TYPE_ARRAY, "begin_set returns events")
	var set_events: Array = set_res if typeof(set_res) == TYPE_ARRAY else []
	t.eq(set_events.size(), 3, "begin_set MSG + STATE + MENU")
	t.eq(_ev(set_events, 0).get("kind", ""), "MSG", "begin_set MSG")
	t.eq(
		_ev_data(set_events, 0), {"txt_id": "menace", "fmt": {}},
		"begin_set menace payload",
	)
	t.eq(_ev(set_events, 1).get("kind", ""), "STATE", "begin_set STATE")
	t.eq(
		_ev_data(set_events, 1).keys(), ["foes"], "begin_set STATE keys",
	)
	t.eq(_ev(set_events, 2).get("kind", ""), "MENU", "begin_set MENU")
	t.eq(
		_ev_data(set_events, 2),
		{"menu_id": "encounter", "ctx": {}, "slots": []},
		"begin_set encounter menu",
	)
	t.eq(e4.s["phase"], "encounter", "begin_set phase encounter")
	var c4_v: Variant = e4.s.get("combat", null)
	var c4: Dictionary = c4_v if typeof(c4_v) == TYPE_DICTIONARY else {}
	t.eq(c4.get("sleep_start", false), true, "set_def sleep_start")
	t.eq(c4.get("set_id", null), "site_x", "set_def set_id")
	t.eq(c4.get("on_win", null), ["flag"], "set_def on_win")
	t.eq(c4.get("wrestle", false), true, "set_def wrestle")
	t.eq(c4.get("origin_phase", ""), "trail", "begin_set origin_phase")
	t.eq(c4.get("origin_map", ""), "province", "begin_set origin_map")
	t.eq(c4.get("initial_count", -1), 2, "begin_set initial_count")
	var set_foes: Array = c4.get("foes", [])
	t.eq(set_foes.size(), 2, "begin_set two foes")
	if set_foes.size() == 2:
		var f0: Dictionary = set_foes[0]
		var f1: Dictionary = set_foes[1]
		t.eq(f0.get("menace_id", -1), 1, "marsh scuttler menace id")
		t.eq(f0.get("name", ""), "marsh scuttler", "marsh scuttler name")
		t.eq(f0.get("hp_cur", -1), 6, "marsh scuttler hp_cur")
		t.eq(f0.get("hp_max", -1), 6, "marsh scuttler hp_max")
		t.eq(f0.get("casts_left", -1), 0, "marsh scuttler casts_left")
		t.eq(f1.get("id", -1), 2, "second foe id 2")
		t.eq(f1.get("rank", -1), 2, "second foe rank 2")
	var before_bad := _snapshot(e4.s)
	var bad_set: Variant = e4.call_director(
		"encounters", "begin_set", {"foes": [999]},
	)
	t.is_true(_is_err(bad_set), "begin_set unknown menace error")
	t.eq(
		_err_reason(bad_set), "Unknown menaces identity: 999",
		"begin_set lookup error propagated",
	)
	t.eq(
		_snapshot(e4.s), before_bad,
		"failed begin_set leaves state untouched",
	)
	Paths.remove_tree(home4)

	# begin_random terrain pools, band gate, unique exclusion, empty pools.
	var cases := [
		["trail", 1, 8, 5, [["pick(4)", 2], ["pick(6)", 4]]],
		["trail", 3, 48, 3, [["pick(6)", 5], ["pick(4)", 2]]],
		["badlands", 2, 19, 2, [["pick(6)", 5], ["pick(3)", 1]]],
		["swamp", 2, 28, 2, [["pick(8)", 5], ["pick(2)", 1]]],
		["escarpment", 1, null, 0, []],
		["escarpment", 4, 47, 2, [["pick(7)", 5], ["pick(2)", 1]]],
		["river", 4, null, 0, []],
		["floor", 4, 67, 3, [["pick(10)", 5], ["pick(3)", 2]]],
	]
	for case in cases:
		var terrain: String = case[0]
		var band: int = case[1]
		var pair5 := _fresh("rand_%s_%d" % [terrain, band])
		var j5 = pair5[0]
		var home5: String = pair5[1]
		_muster(j5)
		_do(j5, "post.leave", {}, "begin_random leave")
		var e5 = j5.e
		var log_start: int = e5.rng.log.size()
		var rnd: Variant = e5.call_director(
			"encounters", "begin_random",
			{"terrain": terrain, "band": band},
		)
		if case[2] == null:
			t.eq(rnd, [], "%s band %d empty pool" % [terrain, band])
			t.eq(e5.s["phase"], "trail", "empty pool stays trail")
			t.eq(
				_rng_draws_since(e5, log_start), [],
				"empty pool draws nothing",
			)
		else:
			t.is_true(
				typeof(rnd) == TYPE_ARRAY and not (rnd as Array).is_empty(),
				"%s band %d returns events" % [terrain, band],
			)
			t.eq(
				e5.s["phase"], "encounter",
				"%s band %d enters encounter" % [terrain, band],
			)
			var c5_v: Variant = e5.s.get("combat", null)
			var c5: Dictionary = c5_v if typeof(c5_v) == TYPE_DICTIONARY else {}
			var foes5: Array = c5.get("foes", [])
			t.eq(
				foes5.size(), case[3],
				"%s band %d pack count" % [terrain, band],
			)
			if foes5.size() > 0:
				for f in foes5:
					t.eq(
						(f as Dictionary).get("menace_id", -1), case[2],
						"%s band %d chosen menace" % [terrain, band],
					)
			t.eq(
				_rng_draws_since(e5, log_start), case[4],
				"%s band %d draws" % [terrain, band],
			)
		Paths.remove_tree(home5)

	# Camp ambush through dispatch: seed-7 route NNSWSSWWNN reaches the 10th
	# move camp roll with pick(3)=0, asleep d100=64 > sentry listen 20, and
	# begin_random trail band 1 picks ratling reavers x2.
	var pair6 := _fresh("camp_ambush")
	var j6 = pair6[0]
	var home6: String = pair6[1]
	_muster(j6)
	_do(j6, "post.leave", {}, "ambush leave")
	var e6 = j6.e
	_walk(j6, "NNSWSSWWN", "ambush first 9")
	t.eq(e6.s["phase"], "trail", "ambush not yet triggered")
	t.eq(e6.s["moves"], 9, "ambush first 9 moves")
	var ambush_log: int = e6.rng.log.size()
	var ambush_res := _do(
		j6, "trail.move", {"dir": "N"}, "ambush 10th move",
	)
	t.eq(e6.s["phase"], "encounter", "camp ambush enters encounter")
	t.eq(e6.s["world"]["pos"], [34, 23], "camp ambush pos")
	t.eq(e6.s["moves"], 10, "camp ambush moves")
	t.eq(e6.s["clock_days"], 13, "camp ambush clock")
	t.eq(ambush_res.size(), 4, "ambush MAP + MSG + STATE + MENU")
	t.eq(_ev(ambush_res, 0).get("kind", ""), "MAP", "ambush MAP")
	t.eq(
		_ev_data(ambush_res, 0).get("cells", null), [[34, 23]],
		"ambush cells",
	)
	t.eq(_ev(ambush_res, 1).get("kind", ""), "MSG", "ambush MSG")
	t.eq(
		_ev_data(ambush_res, 1), {"txt_id": "menace", "fmt": {}},
		"ambush menace payload",
	)
	t.eq(_ev(ambush_res, 2).get("kind", ""), "STATE", "ambush STATE")
	t.eq(_ev(ambush_res, 3).get("kind", ""), "MENU", "ambush MENU")
	t.eq(
		_ev_data(ambush_res, 3),
		{"menu_id": "encounter", "ctx": {}, "slots": []},
		"ambush menu event",
	)
	var c6_v: Variant = e6.s.get("combat", null)
	var c6: Dictionary = c6_v if typeof(c6_v) == TYPE_DICTIONARY else {}
	t.eq(c6.get("sleep_start", false), true, "ambush sleep_start asleep")
	t.eq(c6.get("initial_count", -1), 2, "ambush initial_count 2")
	t.eq(c6.get("origin_phase", ""), "trail", "ambush origin_phase")
	t.eq(c6.get("origin_map", ""), "province", "ambush origin_map")
	var foes6: Array = c6.get("foes", [])
	t.eq(foes6.size(), 2, "ambush two foes")
	if foes6.size() == 2:
		var af0: Dictionary = foes6[0]
		var af1: Dictionary = foes6[1]
		t.eq(af0.get("menace_id", -1), 6, "ratling reaver menace id")
		t.eq(
			af0.get("name", ""), "ratling reavers",
			"ratling reaver name",
		)
		t.eq(af0.get("hp_cur", -1), 15, "ratling reaver hp")
		t.eq(af1.get("id", -1), 2, "second reaver id")
		t.eq(af1.get("menace_id", -1), 6, "second reaver menace id")
	t.eq(
		_rng_draws_since(e6, ambush_log),
		[
			["pick(12)", 9], ["pick(3)", 0], ["d100", 64],
			["pick(4)", 0], ["pick(6)", 1],
		],
		"ambush draw order: encounter roll, camp roll, sleep roll, "
		+ "begin_random picks",
	)
	Paths.remove_tree(home6)

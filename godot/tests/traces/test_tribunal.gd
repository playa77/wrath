# Version: 0.2.0 | 2026-12-31
## Tribunal director tests (Task 26): port of src/cradle/engine/tribunal.py —
## wipe-only judgement (OQ-11), returned/hollowed branches, frozen no-draw
## short-circuit, treasury reset, return to post_context and autosave.
## All expectations are Python-oracle verified (seed 7 plus boundary seeds
## 15 and 30). State is established and wipes are triggered through
## production dispatch only (golden_tribunal replay, river routes); no e.s
## writes and no call_director state shortcuts.
##
## Production luck is rolled 7+d6 (8..13) and quest_score is 0..100, so the
## rules clamp bounds (0.1/0.9) are unreachable through shipped state; the
## pure OQ-11 formula helper is unit-tested for those bounds and for the
## quest_score factor alongside production draw boundaries.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const SimCli := preload("res://tools/sim_cli.gd")
const Tribunal := preload("res://sim/directors/tribunal.gd")

## golden/hashes.json tribunal entries (seed 7 golden_tribunal.txt replay).
const GOLDEN_RNG_HASH := "eb4a18b96943bb191b3f58f64f93a7f415ea7fd7bdb198a0969f9c83467a89cc"
const GOLDEN_EVENT_HASH := "b5a6631fc4e247f913c0fb7c9fec6e99b26fd2316f9a10e7f509088524873cbd"


func _home(tag: String) -> String:
	var rel := "user://tmp-t26-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _fresh(tag: String, seed: int = 7) -> Array:
	var home := _home(tag)
	var j = Journey.new(home, seed)
	return [j, home]


func _do(
	j, verb: String, args: Dictionary = {}, note: String = "", actor = null
) -> Array:
	var res: Array = j.do(verb, args, actor, true)
	var errors: Array = []
	for ev in res:
		if ev["kind"] == "ERROR":
			errors.append(ev)
	t.eq(errors, [], note + ": no ERROR on " + verb)
	return res


func _muster(j, count: int = 6, note: String = "muster") -> void:
	_do(j, "session.new", {}, note + " session.new")
	for mid in range(1, count + 1):
		_do(j, "chr.add", {"member": mid}, note + " add " + str(mid))


## Production settle matching Journey.settle (encounters flee, combat parry).
func _settle(j, note: String = "settle") -> void:
	var e = j.e
	for _round in range(100):
		var phase: String = e.s["phase"]
		if phase == "encounter":
			_do(j, "enc.flee", {}, note + " flee")
			continue
		if phase == "combat":
			var c: Dictionary = e.s["combat"]
			if c["redo_open"]:
				_do(j, "menu.return", {}, note + " execute")
				continue
			var members: Array = e.s["expedition"]["members"]
			for i in members.size():
				var mid = members[i]
				var m: Dictionary = _member(e, int(mid))
				if m.get("vital", "") != "dead" and not (c["assign"] as Dictionary).has(mid):
					_do(j, "cmb.parry", {}, note + " parry", i + 1)
			continue
		return
	t.eq(false, true, note + ": encounter did not settle")


func _ev(res: Array, index: int = 0) -> Dictionary:
	if res.size() > index and typeof(res[index]) == TYPE_DICTIONARY:
		return res[index]
	return {}


func _ev_data(res: Array, index: int = 0) -> Dictionary:
	var ev := _ev(res, index)
	var data: Variant = ev.get("data", null)
	return data if typeof(data) == TYPE_DICTIONARY else {}


func _rng_draws_since(e, start: int) -> Array:
	var out: Array = []
	for i in range(start, e.rng.log.size()):
		var row: Dictionary = e.rng.log[i]
		out.append([row["dist"], row["result"]])
	return out


func _member(e, mid: int) -> Dictionary:
	for row in e.s["roster"]:
		if row["id"] == mid:
			return row
	return {}


func _is_err(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _assert_msgs_at(
	res: Array, start: int, expected: Array, note: String
) -> void:
	for i in expected.size():
		t.eq(
			_ev(res, start + i).get("kind", ""), "MSG",
			"%s: MSG %d kind" % [note, i]
		)
		t.eq(
			_ev_data(res, start + i),
			{
				"txt_id": expected[i][0],
				"fmt": {"member": expected[i][1]},
			},
			"%s: MSG %d payload" % [note, i]
		)
		t.eq(
			_ev_data(res, start + i).keys(), ["txt_id", "fmt"],
			"%s: MSG %d data key order" % [note, i]
		)


func _assert_body_fresh(m: Dictionary, note: String) -> void:
	var body: Variant = m.get("body", null)
	t.is_true(typeof(body) == TYPE_DICTIONARY, note + ": body dict")
	if typeof(body) != TYPE_DICTIONARY:
		return
	var b: Dictionary = body
	t.eq(
		b.keys(),
		["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"],
		note + ": body area key order"
	)
	for area in ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]:
		var a: Dictionary = b.get(area, {})
		t.eq(a.keys(), ["sev", "dmg_taken"], note + ": " + area + " key order")
		t.eq(a.get("sev", ""), "ok", note + ": " + area + " sev ok")
		t.eq(a.get("dmg_taken", -1), 0, note + ": " + area + " dmg_taken 0")


func _assert_post_state(e, res: Array, home: String, note: String) -> void:
	t.eq(e.s["phase"], "post", note + ": phase post")
	var post: Dictionary = e.lookup("posts", e.s["post_context"])
	t.eq(e.s["world"]["map_id"], post["map_id"], note + ": map_id matches post")
	t.eq(e.s["world"]["pos"], post["pos"], note + ": pos matches post")
	t.is_null(e.s["combat"], note + ": combat null")
	t.is_null(e.s["script_ctx"], note + ": script_ctx null")
	t.eq(e.s["expedition"]["treasury"], 0, note + ": treasury 0")
	_assert_autosave(e, res, home, note)


func _assert_autosave(e, res: Array, home: String, note: String) -> void:
	var last: Dictionary = _ev(res, res.size() - 1)
	t.eq(last.get("kind", ""), "SAVE_WRITTEN", note + ": SAVE_WRITTEN last")
	t.eq(
		_ev_data(res, res.size() - 1).keys(), ["path"],
		note + ": SAVE_WRITTEN data keys"
	)
	var slot_path := home.path_join("saves").path_join("slot0.json")
	t.eq(
		_ev_data(res, res.size() - 1).get("path", ""), slot_path,
		note + ": SAVE_WRITTEN slot0 path"
	)
	t.is_true(FileAccess.file_exists(slot_path), note + ": slot0 file exists")
	var doc: Variant = e.read_sink.call(0)
	t.is_true(typeof(doc) == TYPE_DICTIONARY, note + ": slot0 reads a doc")
	t.is_true(not _is_err(doc), note + ": slot0 validates")
	if typeof(doc) == TYPE_DICTIONARY and not _is_err(doc):
		t.eq(
			(doc as Dictionary)["engine"]["phase"], "post",
			note + ": saved snapshot phase post"
		)


## Replay parsed SimCli commands [start, end) through production dispatch,
## returning per-command results and appending SAVE_WRITTEN-blanked events to
## the canonical stream.
func _replay_commands(
	j, commands: Array, start: int, end: int, stream: Array
) -> Array:
	var results: Array = []
	for index in range(start, end):
		var entry: Dictionary = commands[index]
		var cmd: Dictionary = entry["cmd"]
		var res := _do(
			j, str(cmd["verb"]), cmd["args"],
			"golden line %d" % int(entry["lineno"]), cmd["actor"]
		)
		results.append(res)
		for ev in res:
			var masked: Dictionary = ev.duplicate(false)
			masked["data"] = {} if ev["kind"] == "SAVE_WRITTEN" else ev["data"]
			stream.append(masked)
	return results


# --- 1. golden_tribunal production replay + returned/hollowed wipes --------


func test_metadata_and_golden_tribunal_wipe_replay() -> void:
	t.eq(Tribunal.DIRECTOR_NAME, "tribunal", "tribunal DIRECTOR_NAME")
	var pair := _fresh("golden")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	var golden_path: String = (
		ProjectSettings.globalize_path("res://")
		.path_join("../golden/golden_tribunal.txt")
		.simplify_path()
	)
	var parsed: Dictionary = SimCli.parse_script(golden_path)
	t.is_true(bool(parsed.get("ok", false)), "golden_tribunal parses")
	var commands: Array = parsed.get("commands", [])
	t.eq(commands.size(), 13, "golden_tribunal command count")
	var stream: Array = []
	# Commands through line 9 (index 6): first river wipe returns member 1.
	var first_results: Array = _replay_commands(j, commands, 0, 7, stream)
	var first_wipe: Array = first_results[6]
	t.eq(first_wipe.size(), 3, "first wipe MAP + returned MSG + autosave")
	t.eq(_ev(first_wipe, 0).get("kind", ""), "MAP", "first wipe MAP first")
	t.eq(
		_ev_data(first_wipe, 0).get("cells", []), [[37, 28]],
		"first wipe step cells"
	)
	_assert_msgs_at(first_wipe, 1, [["returned", 1]], "first wipe")
	_assert_post_state(e, first_wipe, home, "first wipe")
	var m1_first: Dictionary = _member(e, 1)
	t.eq(m1_first["vital"], "okay", "first wipe member1 okay")
	t.eq(m1_first["hp_max"], 10, "first wipe member1 hp_max unchanged")
	t.eq(m1_first["hp_cur"], 5, "first wipe member1 half hp")
	t.eq(m1_first["attrs"]["con"], 10, "first wipe member1 con -1")
	t.eq(m1_first["level"], 1, "first wipe member1 level 1")
	t.eq(m1_first["frozen"], false, "first wipe member1 not frozen")
	_assert_body_fresh(m1_first, "first wipe member1")

	# Remaining commands through line 15 (index 12): second wipe hollows them.
	var second_results: Array = _replay_commands(j, commands, 7, 13, stream)
	var second_wipe: Array = second_results[5]
	t.eq(second_wipe.size(), 3, "second wipe MAP + hollowed MSG + autosave")
	t.eq(_ev(second_wipe, 0).get("kind", ""), "MAP", "second wipe MAP first")
	t.eq(
		_ev_data(second_wipe, 0).get("cells", []), [[36, 28]],
		"second wipe step cells"
	)
	_assert_msgs_at(second_wipe, 1, [["hollowed", 1]], "second wipe")
	_assert_post_state(e, second_wipe, home, "second wipe")
	var m1: Dictionary = _member(e, 1)
	t.eq(m1["vital"], "hollowed", "second wipe member1 hollowed")
	t.eq(m1["level"], 20, "second wipe member1 level cap")
	t.eq(m1["frozen"], true, "second wipe member1 frozen")
	t.eq(m1["hp_max"], 220, "second wipe member1 hp_max formula")
	t.eq(m1["hp_cur"], 220, "second wipe member1 hp_cur full")
	t.eq(m1["attrs"]["con"], 10, "second wipe member1 con unchanged")
	_assert_body_fresh(m1, "second wipe member1")
	# Mini-golden: Godot replay hashes equal golden/hashes.json tribunal.
	t.eq(e.rng.replay_hash(), GOLDEN_RNG_HASH, "golden tribunal rng replay hash")
	t.eq(
		PyJson.event_stream_hash(stream), GOLDEN_EVENT_HASH,
		"golden tribunal event stream hash"
	)

	# Post phase menu shape via a production menu.return.
	var draws: int = e.rng.log.size()
	var menu_res := _do(j, "menu.return", {}, "post menu after wipe")
	t.eq(menu_res.size(), 1, "post menu one event")
	t.eq(_ev(menu_res, 0).get("kind", ""), "MENU", "post menu kind")
	t.eq(
		_ev_data(menu_res, 0).keys(), ["menu_id", "ctx", "slots"],
		"post menu data key order"
	)
	t.eq(
		_ev_data(menu_res, 0), {"menu_id": "post", "ctx": {}, "slots": []},
		"post menu shape"
	)
	t.eq(e.s["menu_id"], "post", "post menu id tracked")
	t.eq(e.rng.log.size(), draws, "post menu consumes no rng")
	Paths.remove_tree(home)


# --- 2. seed-7 six-member wipe: returned/hollowed branches + body --------


func test_seed7_six_member_wipe_branches_and_body_order() -> void:
	var pair := _fresh("six")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_muster(j)
	_do(j, "post.leave", {}, "leave")
	for i in range(4):
		_do(j, "trail.move", {"dir": "W"}, "river approach %d" % (i + 1))
	t.eq(e.s["world"]["pos"], [33, 24], "at fourth river cell")
	var draws: int = e.rng.log.size()
	var wipe := _do(j, "trail.move", {"dir": "W"}, "fifth W wipes")
	t.eq(wipe.size(), 8, "five wipe events: MAP + six MSGs + autosave")
	t.eq(_ev(wipe, 0).get("kind", ""), "MAP", "wipe MAP first")
	t.eq(
		_ev_data(wipe, 0).get("cells", []), [[32, 24]], "wipe MAP cells"
	)
	_assert_msgs_at(
		wipe, 1,
		[
			["hollowed", 1], ["returned", 2], ["hollowed", 3],
			["returned", 4], ["returned", 5], ["hollowed", 6],
		],
		"six-member wipe"
	)
	t.eq(_ev(wipe, 7).get("kind", ""), "SAVE_WRITTEN", "wipe autosave last")
	t.eq(
		_rng_draws_since(e, draws),
		[
			["d100", 60], ["2d10", 9],
			["d100", 79], ["d100", 15], ["d100", 64],
			["d100", 8], ["d100", 28], ["d100", 99],
		],
		"fifth W hazard + roster-order judge draws"
	)
	_assert_post_state(e, wipe, home, "six-member wipe")

	# Returned branch: hp_cur = max(1, int(hp_max * 0.5)), con - 1, body fresh.
	var expected_returned := [
		[2, 8, 4, 16], [4, 8, 4, 10], [5, 6, 3, 8],
	]
	for row in expected_returned:
		var mid: int = row[0]
		var m: Dictionary = _member(e, mid)
		t.eq(m["vital"], "okay", "returned member %d vital" % mid)
		t.eq(m["frozen"], false, "returned member %d not frozen" % mid)
		t.eq(m["level"], 1, "returned member %d level kept" % mid)
		t.eq(m["hp_max"], row[1], "returned member %d hp_max kept" % mid)
		t.eq(m["hp_cur"], row[2], "returned member %d half hp" % mid)
		t.eq(m["attrs"]["con"], row[3], "returned member %d con -1" % mid)
		_assert_body_fresh(m, "returned member %d" % mid)

	# Hollowed branch: hp_table[-1] * (1 + 0.05 * (con - 10)), level cap, frozen.
	var expected_hollowed := [
		[1, 231, 11], [3, 126, 13], [6, 152, 9],
	]
	for row in expected_hollowed:
		var mid: int = row[0]
		var m: Dictionary = _member(e, mid)
		t.eq(m["vital"], "hollowed", "hollowed member %d vital" % mid)
		t.eq(m["frozen"], true, "hollowed member %d frozen" % mid)
		t.eq(m["level"], 20, "hollowed member %d level cap" % mid)
		t.eq(m["hp_max"], row[1], "hollowed member %d hp_max formula" % mid)
		t.eq(m["hp_cur"], row[1], "hollowed member %d hp_cur full" % mid)
		t.eq(m["attrs"]["con"], row[2], "hollowed member %d con unchanged" % mid)
		_assert_body_fresh(m, "hollowed member %d" % mid)
	Paths.remove_tree(home)


# --- 3. frozen member consumes no draw on a second wipe --------------------


func test_frozen_members_skip_draw_on_second_wipe() -> void:
	var pair := _fresh("frozen")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_muster(j, 2, "two-member")
	t.eq(e.s["expedition"]["members"], [1, 2], "two mustered members")
	_do(j, "post.leave", {}, "leave")
	for d in ["S", "S", "S", "S"]:
		_do(j, "trail.move", {"dir": d}, "river S")
	t.eq(e.s["world"]["pos"], [37, 28], "first river cell")
	t.eq(e.s["phase"], "trail", "member 2 still alive")
	_do(j, "trail.move", {"dir": "N"}, "back to trail")
	var draws1: int = e.rng.log.size()
	var first_wipe := _do(j, "trail.move", {"dir": "S"}, "first wipe")
	t.eq(first_wipe.size(), 4, "first wipe MAP + 2 MSG + autosave")
	t.eq(
		_rng_draws_since(e, draws1),
		[["d100", 35], ["2d10", 10], ["d100", 8], ["d100", 94]],
		"first wipe hazard + judge draws"
	)
	_assert_msgs_at(
		first_wipe, 1, [["returned", 1], ["hollowed", 2]], "first wipe"
	)
	_assert_post_state(e, first_wipe, home, "first wipe")
	var m1_first: Dictionary = _member(e, 1)
	var m2_first: Dictionary = _member(e, 2)
	t.eq(m1_first["vital"], "okay", "first wipe member1 returned")
	t.eq(m1_first["hp_cur"], 5, "first wipe member1 hp 5")
	t.eq(m1_first["attrs"]["con"], 10, "first wipe member1 con 10")
	t.eq(m1_first["frozen"], false, "first wipe member1 not frozen")
	t.eq(m2_first["vital"], "hollowed", "first wipe member2 hollowed")
	t.eq(m2_first["frozen"], true, "first wipe member2 frozen")
	t.eq(m2_first["level"], 20, "first wipe member2 level cap")
	t.eq(m2_first["hp_max"], 229, "first wipe member2 hp_max formula")
	t.eq(m2_first["hp_cur"], 229, "first wipe member2 hp full")

	# Second wipe: bounce across the [37,27]/[37,28] river edge, settling
	# seed-7 encounters/camps through production commands, until every
	# member (including the frozen hollowed member 2) dies at the river.
	_do(j, "post.leave", {}, "leave again")
	var steps := 0
	var last_res: Array = []
	var last_draws: Array = []
	while e.s["phase"] == "trail" and steps < 200:
		var pos: Array = e.s["world"]["pos"]
		var dir := "S"
		if int(pos[1]) >= 28:
			dir = "N"
		var before: int = e.rng.log.size()
		last_res = _do(
			j, "trail.move", {"dir": dir}, "bounce %d %s" % [steps, dir]
		)
		last_draws = _rng_draws_since(e, before)
		if e.s["phase"] in ["encounter", "combat"]:
			_settle(j, "bounce %d settle" % steps)
			last_res = []
			last_draws = []
		steps += 1
	t.eq(steps, 70, "second wipe bounce iterations oracle")
	t.eq(e.s["phase"], "post", "second wipe phase post")
	t.eq(e.s["moves"], 76, "second wipe total moves oracle")
	t.eq(e.s["clock_days"], 119, "second wipe clock oracle")
	t.eq(last_res.size(), 4, "second wipe MAP + 2 MSG + autosave")
	t.eq(_ev(last_res, 0).get("kind", ""), "MAP", "second wipe MAP first")
	t.eq(
		_ev_data(last_res, 0).get("cells", []), [[37, 28]],
		"second wipe step cells"
	)
	_assert_msgs_at(
		last_res, 1, [["hollowed", 1], ["hollowed", 2]], "second wipe"
	)
	# Only member 1 (returned, non-frozen) draws 89; frozen member 2 draws
	# nothing: the hazard pair then one judge d100.
	t.eq(
		last_draws,
		[["d100", 68], ["2d10", 9], ["d100", 89]],
		"frozen member skips judge draw"
	)
	_assert_post_state(e, last_res, home, "second wipe")
	var m1: Dictionary = _member(e, 1)
	var m2: Dictionary = _member(e, 2)
	t.eq(m1["vital"], "hollowed", "second wipe member1 hollowed")
	t.eq(m1["frozen"], true, "second wipe member1 frozen")
	t.eq(m1["level"], 20, "second wipe member1 level cap")
	t.eq(m1["hp_max"], 220, "second wipe member1 hp_max formula")
	t.eq(m1["hp_cur"], 220, "second wipe member1 hp full")
	t.eq(m1["attrs"]["con"], 10, "second wipe member1 con unchanged")
	t.eq(m2["vital"], "hollowed", "second wipe member2 stays hollowed")
	t.eq(m2["frozen"], true, "second wipe member2 stays frozen")
	t.eq(m2["level"], 20, "second wipe member2 level cap")
	t.eq(m2["hp_max"], 229, "second wipe member2 hp_max formula")
	t.eq(m2["hp_cur"], 229, "second wipe member2 hp full")
	t.eq(m2["attrs"]["con"], 17, "second wipe member2 con unchanged")
	_assert_body_fresh(m1, "second wipe member1")
	_assert_body_fresh(m2, "second wipe member2")
	Paths.remove_tree(home)


# --- 4. OQ-11 probability clamp bounds + quest_score factor ----------------


func test_return_probability_clamps_and_score_factor() -> void:
	var pair := _fresh("prob")
	var j = pair[0]
	var home: String = pair[1]
	var r: Dictionary = j.e.rules["defeat_return"]
	t.eq(r["base"], 0.5, "rules base")
	t.eq(r["luck_center"], 10, "rules luck_center")
	t.eq(r["luck_factor"], 0.02, "rules luck_factor")
	t.eq(r["score_factor"], 0.002, "rules score_factor")
	t.eq(r["min"], 0.1, "rules min")
	t.eq(r["max"], 0.9, "rules max")
	t.eq(r["hp_fraction"], 0.5, "rules hp_fraction")
	# Interior values match the Python oracle formula.
	t.eq(Tribunal.return_probability(r, 10.0, 0.0), 0.5, "p luck 10 score 0")
	t.eq(Tribunal.return_probability(r, 8.0, 0.0), 0.46, "p luck 8 score 0")
	t.eq(Tribunal.return_probability(r, 11.0, 0.0), 0.52, "p luck 11 score 0")
	t.eq(Tribunal.return_probability(r, 12.0, 0.0), 0.54, "p luck 12 score 0")
	t.eq(Tribunal.return_probability(r, 13.0, 0.0), 0.56, "p luck 13 score 0")
	t.eq(Tribunal.return_probability(r, 0.0, 0.0), 0.3, "p luck 0 score 0")
	# quest_score factor at the 0..100 invariant limits.
	t.eq(Tribunal.return_probability(r, 13.0, 100.0), 0.76, "p luck 13 score 100")
	t.eq(Tribunal.return_probability(r, 8.0, 100.0), 0.66, "p luck 8 score 100")
	# Min clamp 0.1 (raw 0.08 / negative) and max clamp 0.9 (raw 0.92 / 2.5).
	t.eq(Tribunal.return_probability(r, -10.0, 0.0), 0.1, "min clamp boundary")
	t.eq(Tribunal.return_probability(r, -11.0, 0.0), 0.1, "min clamp below")
	t.eq(Tribunal.return_probability(r, -100.0, 100.0), 0.1, "min clamp far below")
	t.eq(Tribunal.return_probability(r, 30.0, 0.0), 0.9, "max clamp boundary")
	t.eq(Tribunal.return_probability(r, 31.0, 0.0), 0.9, "max clamp above")
	t.eq(Tribunal.return_probability(r, 100.0, 100.0), 0.9, "max clamp far above")
	Paths.remove_tree(home)


# --- 5. d100 <= p*100 production boundaries across seeds -------------------


func test_d100_boundary_equality_and_strict_above() -> void:
	# Seed 15: member 5 luck 13 -> p*100 = 56.00000000000001, judge draw 56
	# is inclusive (returned); member 4 luck 8 -> threshold 46, draw 49 > 46
	# is hollowed.
	var pair := _fresh("boundary15", 15)
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_muster(j, 6, "seed15")
	_do(j, "post.leave", {}, "seed15 leave")
	var draws := 0
	var wipe: Array = []
	for i in range(5):
		draws = e.rng.log.size()
		wipe = _do(j, "trail.move", {"dir": "W"}, "seed15 W %d" % (i + 1))
		if e.s["phase"] == "post":
			break
	t.eq(e.s["phase"], "post", "seed15 wipe reached")
	t.eq(wipe.size(), 8, "seed15 wipe events")
	t.eq(
		_rng_draws_since(e, draws),
		[
			["d100", 79], ["2d10", 2], ["d100", 43], ["d100", 97],
			["d100", 84], ["d100", 49], ["d100", 56], ["d100", 45],
		],
		"seed15 wipe draw oracle"
	)
	var r: Dictionary = e.rules["defeat_return"]
	var p5: float = Tribunal.return_probability(
		r, float(_member(e, 5)["luck"]), float(e.s["quest_score"])
	)
	var p4: float = Tribunal.return_probability(
		r, float(_member(e, 4)["luck"]), float(e.s["quest_score"])
	)
	t.eq(p5 * 100.0, 56.00000000000001, "seed15 member5 threshold")
	t.is_true(56.0 <= p5 * 100.0, "seed15 equality draw inclusive")
	t.is_true(49.0 > p4 * 100.0, "seed15 member4 draw strictly above")
	var vitals15: Array = []
	for m in e.s["roster"]:
		vitals15.append(m["vital"])
	t.eq(
		vitals15,
		["okay", "hollowed", "hollowed", "hollowed", "okay", "okay"],
		"seed15 outcomes"
	)
	t.eq(_member(e, 5)["vital"], "okay", "seed15 member5 equality returned")
	t.eq(_member(e, 5)["frozen"], false, "seed15 member5 not frozen")
	t.eq(_member(e, 4)["vital"], "hollowed", "seed15 member4 above hollowed")
	t.eq(_member(e, 4)["frozen"], true, "seed15 member4 frozen")
	Paths.remove_tree(home)

	# Seed 30: member 5 luck 10 -> threshold 50.0, draw 51 = threshold + 1 is
	# strictly above and hollowed; member 4 same threshold with draw 33 returns.
	var pair2 := _fresh("boundary30", 30)
	var j2 = pair2[0]
	var home2: String = pair2[1]
	var e2 = j2.e
	_muster(j2, 6, "seed30")
	_do(j2, "post.leave", {}, "seed30 leave")
	var wipe2: Array = []
	for i in range(4):
		draws = e2.rng.log.size()
		wipe2 = _do(j2, "trail.move", {"dir": "W"}, "seed30 W %d" % (i + 1))
		if e2.s["phase"] == "post":
			break
	t.eq(e2.s["phase"], "post", "seed30 wipe reached")
	t.eq(wipe2.size(), 8, "seed30 wipe events")
	t.eq(
		_rng_draws_since(e2, draws),
		[
			["d100", 99], ["2d10", 15], ["d100", 5], ["d100", 75],
			["d100", 71], ["d100", 33], ["d100", 51], ["d100", 93],
		],
		"seed30 wipe draw oracle"
	)
	var p5b: float = Tribunal.return_probability(
		r, float(_member(e2, 5)["luck"]), float(e2.s["quest_score"])
	)
	t.eq(p5b * 100.0, 50.0, "seed30 member5 threshold")
	t.is_true(51.0 > p5b * 100.0, "seed30 draw threshold + 1 strictly above")
	t.eq(_member(e2, 5)["vital"], "hollowed", "seed30 member5 hollowed")
	t.eq(_member(e2, 4)["vital"], "okay", "seed30 member4 returned")
	Paths.remove_tree(home2)

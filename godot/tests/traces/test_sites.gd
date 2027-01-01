# Version: 0.2.0 | 2026-12-31
## Sites director tests (Task 23): port of src/cradle/engine/sites.py and the
## minimal scripts.gd slice (gates + run_square row matching) against the
## Python engine oracle (seed 7).
##
## All game state is established through production commands (Doc 2 §12a);
## no direct e.s writes. Two documented internal-handler exceptions, matching
## the Task 20 precedent (test_trail):
## - sites.enter is invoked through e.call_director("sites", "enter", ...)
##   from production post.leave states for maps whose expedition route crosses
##   the early T24/T26 locks (now live): site10 (empty pool for the day-move clock),
##   site04/site06/site09 (gates and site09's fastness flag), and site07
##   (entry drowned_gate menu, T24-locked). Prod trail routes to those sites
##   pass through random encounters/camps whose full Campaign.goto harness
##   belongs to later integration tasks.
## - sites.trigger is invoked through e.call_director("sites", "trigger",
##   trap_row) for rarer trap specs (slab rear target, fume area None) that
##   live only on T24-locked maps (site02), from a direct-enter site01 state.
## scripts.gates is queried through the same internal-handler convention.
##
## Runtime-locked branches as of Task 23 (T24/T26 now live):
## - Scripted squares/menus: scripts.gd is a minimal T23 slice; squares with
##   matching gates return DomainError runtime_module_not_ported (T24).
##   site03's pre-gate "cold and silent" message also lands in T24.
## - site04/site06/site07 interior gates (sun_key/gate_open) and the
##   site07 drowned_gate entry menu are behind T24 script transports.
## - solid terrain: no site map contains "solid" cells (wall blocking is
##   asserted; ['wall','solid'] check is shared code).
## - script_ctx kind "script" prompt guard in sites.move: script menus are
##   T24. listen_continue turn-back is tested through production dispatch.
## - exit missing plane_return: enter always captures plane_return from the
##   non-site map; only T24 cross-site transports can reach it otherwise.
## - panel LOS blocking cannot be isolated from the entry reveal history on
##   site01 (walls assert LOS in test 1; panel passability is asserted).
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t23-%s-%d-%d" % [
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


## Dispatch through Journey with allow_error so failures record through t.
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
		out.append(_do(j, "trail.move", {"dir": route[i]}, note + " move " + str(i + 1)))
	return out


## Production site01 entry: muster, post.leave, 9 trail moves to the Map Room
## feature at [34,30], then menu.choose Y. Returns the enter event array.
func _enter_site01(j, note: String = "site01") -> Array:
	_muster(j, note)
	_do(j, "post.leave", {}, note + " post.leave")
	_walk(j, "SSSSSSWWW", note + " trail")
	var res := _do(j, "menu.choose", {"option_key": "Y"}, note + " enter")
	return res


## Move site squares on a scripted-safe route, settling seed-7 random site
## encounters by fleeing (production enc.flee). Fails if an ERROR appears.
func _site_steps(j, route: String, note: String = "site route") -> Array:
	var results: Array = []
	for i in route.length():
		var res := _do(
			j, "site.move", {"dir": route[i]},
			note + " " + str(i + 1) + " " + route[i]
		)
		results.append(res)
		if j.e.s["phase"] == "encounter":
			var flee := _do(j, "enc.flee", {}, note + " flee " + str(i + 1))
			results.append(flee)
			t.eq(_ev(flee, 0).get("kind", ""), "COMBAT", note + " flee COMBAT")
			t.eq(
				_ev_data(flee, 0).get("outcome", ""), "fled",
				note + " flee outcome"
			)
		t.eq(j.e.s["phase"], "site", note + " stays site at " + str(i + 1))
	return results


func _expect_error(
	j, verb: String, args: Dictionary, expected_reason: String, note: String
) -> Array:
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
	return res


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


func _director(e, name: String) -> Variant:
	if e._directors.has(name):
		return e._directors[name]
	return null


func _assert_sorted_cells(cells: Array, note: String) -> void:
	for i in range(0, cells.size() - 1):
		var a: Array = cells[i]
		var b: Array = cells[i + 1]
		var ordered: bool = (
			int(a[0]) < int(b[0])
			or (int(a[0]) == int(b[0]) and int(a[1]) < int(b[1]))
		)
		t.is_true(ordered, note + " sorted at " + str(i))


func _direct_enter(j, site: String, mode = null) -> Variant:
	var args: Dictionary = {"site": site}
	if mode != null:
		args["mode"] = mode
	return j.e.call_director("sites", "enter", args)


func _assert_gave(j, ident: String, note: String) -> void:
	var out: Variant = j.e.call_director("outfitter", "give", {"ident": ident})
	t.eq(typeof(out), TYPE_ARRAY, note + ": give returns events")
	if typeof(out) == TYPE_ARRAY and not (out as Array).is_empty():
		t.eq(_ev_data(out, 0).get("found", ""), ident, note + ": found delta")


# --- 1. directors, entry state, look, LOS -----------------------------------


func test_directors_enter_state_look_and_los() -> void:
	var pair := _fresh("enter")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	t.is_true(_director(e, "sites") != null, "sites director registered")
	t.eq(
		(_director(e, "sites") as Object).get("DIRECTOR_NAME"), "sites",
		"sites DIRECTOR_NAME"
	)
	t.is_true(_director(e, "scripts") != null, "scripts director registered")
	t.eq(
		(_director(e, "scripts") as Object).get("DIRECTOR_NAME"), "scripts",
		"scripts DIRECTOR_NAME"
	)
	_muster(j)
	_do(j, "post.leave", {}, "post.leave")
	_walk(j, "SSSSSSWWW", "trail")
	t.eq(e.s["world"]["pos"], [34, 30], "approach feature pos")
	t.eq(e.s["clock_days"], 10, "trail clock_days 10")
	# 7.5: two members drown on the seed-7 river crossing; four stay living.
	t.eq(
		[m0(e, 1), m0(e, 2), m0(e, 3), m0(e, 4), m0(e, 5), m0(e, 6)],
		[0, 8, 6, 8, 3, 0], "seed-7 trail hp after river"
	)
	t.eq(
		[
			e.s["roster"][0]["vital"], e.s["roster"][1]["vital"],
			e.s["roster"][2]["vital"], e.s["roster"][3]["vital"],
			e.s["roster"][4]["vital"], e.s["roster"][5]["vital"],
		],
		["dead", "okay", "okay", "okay", "okay", "dead"],
		"seed-7 trail vitals"
	)
	var enter_res: Array = _do(
		j, "menu.choose", {"option_key": "Y"}, "enter Map Room"
	)
	t.eq(enter_res.size(), 2, "enter emits MAP + MENU")
	t.eq(_ev(enter_res, 0).get("kind", ""), "MAP", "enter MAP first")
	t.eq(_ev(enter_res, 1).get("kind", ""), "MENU", "enter MENU second")
	var mdata := _ev_data(enter_res, 1)
	t.eq(mdata.keys(), ["menu_id", "ctx", "slots"], "enter menu key order")
	t.eq(mdata.get("menu_id", ""), "site", "enter menu id")
	t.eq(mdata.get("ctx", null), {}, "enter menu ctx empty")
	t.eq(mdata.get("slots", null), [], "enter menu slots empty")
	t.eq(_ev(enter_res, 0).get("tick", -1), e.s["tick"], "MAP tick stamped")
	t.eq(e.s["phase"], "site", "phase site")
	t.eq(e.s["world"]["map_id"], "site01", "map site01")
	t.eq(e.s["world"]["pos"], [15, 22], "entry pos")
	t.eq(
		e.s["world"]["plane_return"], ["province", 34, 30],
		"plane_return captures prior map+pos"
	)
	t.is_null(e.s.get("script_ctx", "missing"), "script_ctx cleared")
	t.eq(e.s["flags"], {}, "global flags empty")
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	t.eq(
		st.keys(),
		[
			"visited", "explored", "flags", "dead_sets", "original_snapshot",
			"open_doors", "disarmed", "revealed_traps", "gate_open", "moves",
		],
		"site state key order"
	)
	t.eq(st["visited"], true, "visited true")
	t.eq(st["flags"], {}, "site flags empty")
	t.eq(st["dead_sets"], [], "dead_sets empty")
	t.is_null(st["original_snapshot"], "original_snapshot null")
	t.eq(st["open_doors"], [], "open_doors empty")
	t.eq(st["disarmed"], [], "disarmed empty")
	t.eq(st["revealed_traps"], [], "revealed_traps empty")
	t.eq(st["gate_open"], false, "gate_open false")
	t.eq(st["moves"], 0, "moves 0")
	t.is_true(not st.has("saved"), "no saved snapshot before exit")
	var cells: Array = _ev_data(enter_res, 0).get("cells", [])
	t.eq(cells.size(), 35, "entry look reveals 35 cells")
	t.eq(cells, st["explored"], "MAP cells equal state explored")
	t.eq(cells[0], [12, 19], "entry explored first cell")
	t.eq(cells[cells.size() - 1], [18, 23], "entry explored last cell")
	_assert_sorted_cells(cells, "entry explored")
	# look: same MAP payload, no RNG draws
	var draws: int = e.rng.log.size()
	var look_res := _do(j, "site.look", {}, "look")
	t.eq(look_res.size(), 1, "look one MAP")
	t.eq(_ev(look_res, 0).get("kind", ""), "MAP", "look MAP kind")
	t.eq(_ev_data(look_res, 0).keys(), ["cells"], "look data keys")
	t.eq(_ev_data(look_res, 0).get("cells", []), st["explored"], "look cells")
	t.eq(e.rng.log.size(), draws, "look consumes no rng")
	# Move N once: progressive map; walls block cells behind them.
	var n_res := _do(j, "site.move", {"dir": "N"}, "move N")
	t.eq(n_res.size(), 1, "first N MAP only")
	t.eq(_ev(n_res, 0).get("kind", ""), "MAP", "first N MAP")
	var ex: Array = st["explored"]
	t.eq(ex.size(), 39, "explored grows to 39 after N")
	t.eq(st["moves"], 1, "moves 1")
	t.eq(e.s["world"]["pos"], [15, 21], "pos [15,21]")
	_assert_sorted_cells(ex, "after N explored")
	t.is_true(ex.has([12, 18]), "new row cell [12,18] visible")
	t.is_true(ex.has([15, 18]), "new row cell [15,18] visible")
	t.is_true(not ex.has([16, 18]), "wall blocks [16,18]")
	t.is_true(not ex.has([17, 18]), "wall blocks [17,18]")
	t.is_true(not ex.has([18, 18]), "wall blocks [18,18]")
	t.eq(_ev_data(n_res, 0).get("cells", []), ex, "MAP cells equal explored")
	_do(j, "site.move", {"dir": "N"}, "move N2")
	t.eq(st["explored"].size(), 44, "explored 44 after N2")
	_do(j, "site.move", {"dir": "N"}, "move N3")
	t.eq(st["explored"].size(), 50, "explored 50 after N3")
	Paths.remove_tree(home)


func m0(e, mid: int) -> int:
	for row in e.s["roster"]:
		if row["id"] == mid:
			return int(row["hp_cur"])
	return -1


# --- 2. move guards, bounds, walls -----------------------------------------


func test_site01_move_blocks_invalid_bounds_walls() -> void:
	var pair := _fresh("blocks")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	_expect_error(
		j, "site.move", {"dir": "X"}, "Invalid direction.",
		"unknown direction rejected"
	)
	_expect_error(
		j, "site.move", {"dir": 5}, "Invalid direction.",
		"non-string direction rejected"
	)
	_expect_error(
		j, "site.move", {}, "Invalid direction.",
		"missing direction rejected"
	)
	st = e.s["world"]["sites"]["site01"]
	# S to [15,23] then S out of bounds (y=24).
	_do(j, "site.move", {"dir": "S"}, "move S to row 23")
	t.eq(e.s["world"]["pos"], [15, 23], "pos row 23")
	t.eq(st["moves"], 1, "moves 1")
	_expect_error(
		j, "site.move", {"dir": "S"}, "The way is blocked.",
		"south out of bounds"
	)
	t.eq(e.s["world"]["pos"], [15, 23], "rollback keeps pos")
	_do(j, "site.move", {"dir": "W"}, "move W 1")
	_do(j, "site.move", {"dir": "W"}, "move W 2")
	t.eq(e.s["world"]["pos"], [13, 23], "pos [13,23]")
	_expect_error(
		j, "site.move", {"dir": "W"}, "The way is blocked.",
		"wall at [12,23]"
	)
	st = e.s["world"]["sites"]["site01"]
	t.eq(e.s["world"]["pos"], [13, 23], "rollback keeps pos after wall")
	t.eq(st["moves"], 3, "rollback keeps moves 3")
	# East from [15,22] reaches [17,22], then wall at [18,22].
	Paths.remove_tree(home)


func test_site01_wall_east_blocked() -> void:
	var pair := _fresh("wall_east")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	_do(j, "site.move", {"dir": "E"}, "E1")
	_do(j, "site.move", {"dir": "E"}, "E2")
	t.eq(e.s["world"]["pos"], [17, 22], "pos [17,22]")
	_expect_error(
		j, "site.move", {"dir": "E"}, "The way is blocked.",
		"wall at [18,22]"
	)
	Paths.remove_tree(home)


# --- 3. doors: auto-open, listen prompt continue, persistence --------------


func test_site01_door_auto_open_listen_continue_and_persistence() -> void:
	var pair := _fresh("door_auto")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	# Route to [13,16]: NNNNWW + one spot_trap (draws d100=64) + NN.
	_site_steps(j, "NNNNWW", "to 13,18")
	_do(j, "site.spot_trap", {}, "shift roll")
	_site_steps(j, "NN", "to 13,16")
	t.eq(e.s["world"]["pos"], [13, 16], "at [13,16]")
	t.eq(st["moves"], 8, "moves 8")
	t.eq(e.s["clock_days"], 10, "site clock still 10")
	# Door listener roll d100=32 <= 35 -> listen prompt.
	var draws: int = e.rng.log.size()
	var prompt_res := _do(j, "site.move", {"dir": "E"}, "door listen prompt")
	t.eq(prompt_res.size(), 1, "listen prompt one MENU")
	t.eq(_ev(prompt_res, 0).get("kind", ""), "MENU", "listen MENU kind")
	var mdata := _ev_data(prompt_res, 0)
	t.eq(mdata.keys(), ["menu_id", "ctx", "slots"], "listen menu key order")
	t.eq(mdata.get("menu_id", ""), "listen", "listen menu id")
	t.eq(mdata.get("ctx", null), {}, "listen ctx")
	t.eq(
		mdata.get("slots", null),
		[
			{
				"key": "Y",
				"label": "Proceed",
				"verb": "site.listen_continue",
				"args": {"proceed": true},
			},
			{
				"key": "N",
				"label": "Turn back",
				"verb": "site.listen_continue",
				"args": {"proceed": false},
			},
		],
		"listen slots oracle"
	)
	t.eq(_rng_draws_since(e, draws), [["d100", 32]], "listener d100 draw")
	t.eq(e.s["world"]["pos"], [13, 16], "prompt does not move")
	t.eq(st["moves"], 8, "prompt does not increment moves")
	t.eq(st.get("pending_door", null), [14, 16], "pending_door set")
	t.eq(st.get("door_continue", null), [14, 16], "door_continue set")
	t.eq(st["open_doors"], [], "door not open yet")
	# Proceed true: opens door and finishes the move into [14,16].
	draws = e.rng.log.size()
	var cont_res := _do(
		j, "site.listen_continue", {"proceed": true}, "listen proceed"
	)
	t.eq(cont_res.size(), 1, "proceed MAP only")
	t.eq(_ev(cont_res, 0).get("kind", ""), "MAP", "proceed MAP kind")
	t.eq(_ev_data(cont_res, 0).get("cells", []).size(), 84, "proceed MAP cells")
	t.eq(_rng_draws_since(e, draws), [["pick(12)", 6]], "proceed random check")
	t.eq(e.s["world"]["pos"], [14, 16], "moved onto open door")
	t.eq(st["moves"], 9, "moves 9")
	t.eq(st["open_doors"], ["14,16"], "open_doors records key")
	t.is_true(not st.has("door_continue"), "door_continue popped")
	t.eq(st.get("pending_door", null), [14, 16], "pending_door retained")
	t.is_null(e.s.get("script_ctx", "missing"), "no script ctx")
	# Walk back W through the open door: no listener roll, day 10 advances.
	draws = e.rng.log.size()
	var w_res := _do(j, "site.move", {"dir": "W"}, "back through open door")
	t.eq(w_res.size(), 1, "W open door MAP only")
	t.eq(_ev(w_res, 0).get("kind", ""), "MAP", "W open door MAP")
	t.eq(_rng_draws_since(e, draws), [["pick(12)", 6]], "no listener d100")
	t.eq(e.s["world"]["pos"], [13, 16], "back at [13,16]")
	t.eq(st["moves"], 10, "moves 10")
	t.eq(e.s["clock_days"], 11, "10th site move advances a day")
	t.eq(e.s["expedition"]["time_out_days"], 11, "time_out_days advanced")
	t.eq(int(e.s["roster"][0]["age_days"]), 7211, "members age at move 10")
	t.eq(st["open_doors"], ["14,16"], "open_doors kept")
	# Move E again: door already open, no prompt, still moves.
	draws = e.rng.log.size()
	var e_res := _do(j, "site.move", {"dir": "E"}, "through open door again")
	t.eq(e_res.size(), 1, "second pass MAP only")
	t.eq(_ev(e_res, 0).get("kind", ""), "MAP", "second pass MAP")
	t.eq(_rng_draws_since(e, draws), [["pick(12)", 7]], "second pass draw")
	t.eq(e.s["world"]["pos"], [14, 16], "second pass pos")
	t.eq(st["moves"], 11, "moves 11")
	t.eq(e.s["clock_days"], 11, "no extra day at move 11")
	_expect_error(
		j, "site.listen_continue", {"proceed": true}, "No listening prompt.",
		"listen_continue without prompt"
	)
	Paths.remove_tree(home)


func test_site01_door_listen_turn_back_and_second_roll() -> void:
	var pair := _fresh("door_turnback")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	_site_steps(j, "NNNNWW", "to 13,18")
	_do(j, "site.spot_trap", {}, "shift roll")
	_site_steps(j, "NN", "to 13,16")
	var prompt_res := _do(j, "site.move", {"dir": "E"}, "listen prompt")
	t.eq(_ev_data(prompt_res, 0).get("menu_id", ""), "listen", "listen prompt")
	t.eq(st.get("door_continue", null), [14, 16], "door_continue set")
	# Turn back: pop prompt, leave door closed, emit site menu.
	var draws: int = e.rng.log.size()
	var back_res := _do(
		j, "site.listen_continue", {"proceed": false}, "turn back"
	)
	t.eq(back_res.size(), 1, "turn back one event")
	t.eq(_ev(back_res, 0).get("kind", ""), "MENU", "turn back MENU")
	var mdata := _ev_data(back_res, 0)
	t.eq(mdata.get("menu_id", ""), "site", "turn back site menu")
	t.eq(mdata.get("ctx", null), {}, "turn back ctx empty")
	t.eq(mdata.get("slots", null), [], "turn back slots empty")
	t.eq(e.rng.log.size(), draws, "turn back consumes no rng")
	t.eq(e.s["world"]["pos"], [13, 16], "turn back stays put")
	t.eq(st["moves"], 8, "turn back keeps moves 8")
	t.eq(st["open_doors"], [], "turn back keeps door closed")
	t.is_true(not st.has("door_continue"), "door_continue cleared")
	t.eq(st.get("pending_door", null), [14, 16], "pending_door remains")
	_expect_error(
		j, "site.listen_continue", {"proceed": true}, "No listening prompt.",
		"second listen_continue after turn back"
	)
	st = e.s["world"]["sites"]["site01"]
	# Second approach rolls listener again: d100=51 > 35 auto-opens.
	draws = e.rng.log.size()
	var retry := _do(j, "site.move", {"dir": "E"}, "door retry")
	t.eq(retry.size(), 1, "retry MAP only")
	t.eq(_ev(retry, 0).get("kind", ""), "MAP", "retry MAP")
	t.eq(
		_rng_draws_since(e, draws),
		[["d100", 51], ["pick(12)", 6]], "retry listen then random check"
	)
	t.eq(st["open_doors"], ["14,16"], "retry auto-opens door")
	t.eq(e.s["world"]["pos"], [14, 16], "retry moves onto door")
	t.eq(st["moves"], 9, "retry moves 9")
	Paths.remove_tree(home)


# --- 4. locked door + pick_lock --------------------------------------------


func test_site01_locked_door_pick_lock_failure_success_and_errors() -> void:
	var pair := _fresh("locked")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	_expect_error(
		j, "site.pick_lock", {"member": 5}, "No adjacent lock.",
		"pick_lock without pending door"
	)
	st = e.s["world"]["sites"]["site01"]
	# Door-free route to [4,4]: NNNNWWNNNNWWWWWWNNNNNNNNNNWWW.
	_site_steps(j, "NNNNWWNNNNWWWWWWNNNNNNNNNNWWW", "to locked door")
	t.eq(e.s["world"]["pos"], [4, 4], "at [4,4]")
	t.eq(st["moves"], 29, "moves 29")
	t.eq(st["open_doors"], [], "no doors open")
	# Step into locked door [4,3]: pending_door + message, no move.
	var draws: int = e.rng.log.size()
	var bump := _do(j, "site.move", {"dir": "N"}, "bump locked door")
	t.eq(bump.size(), 1, "locked bump one MSG")
	t.eq(_ev(bump, 0).get("kind", ""), "MSG", "locked bump MSG")
	t.eq(
		_ev_data(bump, 0), {"txt_id": "runtime_pick_the_lock_to_proceed", "fmt": {}},
		"locked bump text"
	)
	t.eq(e.rng.log.size(), draws, "locked bump no rng")
	t.eq(e.s["world"]["pos"], [4, 4], "locked bump no move")
	t.eq(st["moves"], 29, "locked bump no move count")
	t.eq(st.get("pending_door", null), [4, 3], "pending_door [4,3]")
	_expect_error(
		j, "site.pick_lock", {"member": 1}, "This member cannot act.",
		"dead member cannot pick lock"
	)
	st = e.s["world"]["sites"]["site01"]
	# Member 2 (pick_lock 10) fails twice: d100 20, 11.
	draws = e.rng.log.size()
	var fail1 := _do(j, "site.pick_lock", {"member": 2}, "lock fail 1")
	t.eq(_ev_data(fail1, 0), {"txt_id": "runtime_the_lock_holds", "fmt": {}}, "holds 1")
	t.eq(_rng_draws_since(e, draws), [["d100", 20]], "lock fail 1 draw")
	draws = e.rng.log.size()
	var fail2 := _do(j, "site.pick_lock", {"member": 2}, "lock fail 2")
	t.eq(_ev_data(fail2, 0), {"txt_id": "runtime_the_lock_holds", "fmt": {}}, "holds 2")
	t.eq(_rng_draws_since(e, draws), [["d100", 11]], "lock fail 2 draw")
	t.eq(st["open_doors"], [], "failed picks leave door closed")
	t.eq(st.get("pending_door", null), [4, 3], "pending_door kept on fail")
	# Member 5 (pick_lock 45) succeeds on d100 23.
	draws = e.rng.log.size()
	var opened := _do(j, "site.pick_lock", {"member": 5}, "lock success")
	t.eq(_ev_data(opened, 0), {"txt_id": "runtime_the_lock_opens", "fmt": {}}, "opens")
	t.eq(_rng_draws_since(e, draws), [["d100", 23]], "lock success draw")
	t.eq(st["open_doors"], ["4,3"], "open_doors records 4,3")
	t.eq(st["moves"], 29, "pick_lock does not move")
	# Walk through the opened door: moves 30 also triggers the day tick.
	draws = e.rng.log.size()
	var through := _do(j, "site.move", {"dir": "N"}, "through locked door")
	t.eq(through.size(), 1, "through door MAP")
	t.eq(_ev(through, 0).get("kind", ""), "MAP", "through door MAP kind")
	t.eq(
		_rng_draws_since(e, draws), [["pick(12)", 2]],
		"open door skips listener and draws random check only"
	)
	t.eq(e.s["world"]["pos"], [4, 3], "pos [4,3]")
	t.eq(st["moves"], 30, "moves 30")
	t.eq(e.s["clock_days"], 13, "moves 10/20/30 advance days (10+3)")
	t.eq(st["open_doors"], ["4,3"], "open_doors persists")
	# Walk south out again through the open door.
	_do(j, "site.move", {"dir": "S"}, "south through open door")
	t.eq(e.s["world"]["pos"], [4, 4], "back at [4,4]")
	t.eq(st["moves"], 31, "moves 31")
	Paths.remove_tree(home)


# --- 5. hidden panel passage ----------------------------------------------


func test_site01_panel_passage() -> void:
	var pair := _fresh("panel")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	var doc: Dictionary = e.lookup("site01", "site01")
	t.eq(doc["grid"][16][8], "panel", "content panel at [8,16]")
	# Route to the panel from the east side: NNNNWWNWWWWNW.
	_site_steps(j, "NNNNWWNWWWWNW", "to panel")
	t.eq(e.s["world"]["pos"], [8, 16], "standing on panel [8,16]")
	t.eq(st["moves"], 13, "moves 13")
	t.eq(st["explored"].size(), 118, "explored 118 at panel")
	# Step off the panel to the east and back on; panel is passable.
	var east := _do(j, "site.move", {"dir": "E"}, "east off panel")
	t.eq(_ev(east, 0).get("kind", ""), "MAP", "east MAP")
	t.eq(e.s["world"]["pos"], [9, 16], "pos [9,16]")
	t.eq(st["moves"], 14, "moves 14")
	t.eq(st["explored"].size(), 118, "no new cells east of panel")
	var back := _do(j, "site.move", {"dir": "W"}, "west onto panel")
	t.eq(_ev(back, 0).get("kind", ""), "MAP", "west MAP")
	t.eq(e.s["world"]["pos"], [8, 16], "back on panel")
	t.eq(st["moves"], 15, "moves 15")
	var west := _do(j, "site.move", {"dir": "W"}, "west off panel")
	t.eq(_ev(west, 0).get("kind", ""), "MAP", "west off MAP")
	t.eq(e.s["world"]["pos"], [7, 16], "pos [7,16]")
	t.eq(st["moves"], 16, "moves 16")
	t.eq(st["explored"].size(), 125, "explored 125 after leaving panel")
	Paths.remove_tree(home)


# --- 6. traps: spot, disarm success/failure, leave -------------------------


func test_site01_traps_spot_disarm_leave_and_failure_trigger() -> void:
	# Success scenario: spot twice, disarm member 5, leave, cross disarmed.
	var pair := _fresh("trap_ok")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	var draws: int = e.rng.log.size()
	var out := _do(j, "site.spot_trap", {}, "spot out of range")
	t.eq(out.size(), 1, "out of range spot one event")
	t.eq(_ev_data(out, 0), {"traps": []}, "out of range traps empty")
	t.eq(_ev_data(out, 0).keys(), ["traps"], "spot STATE key")
	t.eq(e.rng.log.size(), draws, "out of range spot consumes no rng")
	t.is_true(not st.has("pending_trap"), "no pending trap")
	_expect_error(
		j, "site.disarm", {"member": 5}, "No detected trap.",
		"disarm without pending trap"
	)
	st = e.s["world"]["sites"]["site01"]
	# Route WWNNNN: encounter at 4th move handled by _site_steps flee.
	_site_steps(j, "WWNNNN", "to 13,18")
	t.eq(e.s["world"]["pos"], [13, 18], "at [13,18]")
	t.eq(st["moves"], 6, "moves 6")
	draws = e.rng.log.size()
	var miss := _do(j, "site.spot_trap", {}, "spot miss")
	t.eq(_ev_data(miss, 0), {"traps": []}, "first spot misses")
	t.eq(_rng_draws_since(e, draws), [["d100", 64]], "spot miss draw")
	t.is_true(not st.has("pending_trap"), "no pending after miss")
	draws = e.rng.log.size()
	var hit := _do(j, "site.spot_trap", {}, "spot hit")
	t.eq(
		_ev_data(hit, 0),
		{"traps": [{"at": [12, 18], "kind": "dart"}]},
		"second spot finds dart trap"
	)
	t.eq(
		(_ev_data(hit, 0)["traps"][0] as Dictionary).keys(),
		["at", "kind"], "trap row key order"
	)
	t.eq(_rng_draws_since(e, draws), [["d100", 8]], "spot hit draw")
	t.eq(st["pending_trap"], {"at": [12, 18], "kind": "dart"}, "pending_trap set")
	t.eq(st["revealed_traps"], ["12,18"], "revealed_traps records key")
	var hp_before := [m0(e, 2), m0(e, 3), m0(e, 4), m0(e, 5)]
	draws = e.rng.log.size()
	var disarmed := _do(j, "site.disarm", {"member": 5}, "disarm success")
	t.eq(disarmed.size(), 1, "disarm success one event")
	t.eq(_ev(disarmed, 0).get("kind", ""), "MSG", "disarm MSG")
	t.eq(
		_ev_data(disarmed, 0), {"txt_id": "runtime_trap_disarmed", "fmt": {}},
		"disarm message"
	)
	t.eq(_rng_draws_since(e, draws), [["d100", 28]], "disarm draw")
	t.eq(st["disarmed"], ["12,18"], "disarmed records trap key")
	t.eq(st["pending_trap"], {"at": [12, 18], "kind": "dart"}, "pending stays")
	t.eq([m0(e, 2), m0(e, 3), m0(e, 4), m0(e, 5)], hp_before, "no damage")
	var leave := _do(j, "site.leave_trap", {}, "leave trap")
	t.eq(leave.size(), 1, "leave_trap one MENU")
	t.eq(_ev_data(leave, 0).get("menu_id", ""), "site", "leave_trap site menu")
	t.eq(_ev_data(leave, 0).get("slots", null), [], "leave_trap slots empty")
	t.is_true(not st.has("pending_trap"), "leave_trap pops pending")
	t.eq(st["revealed_traps"], ["12,18"], "revealed_traps kept")
	# Step onto the disarmed trap square: no trigger.
	draws = e.rng.log.size()
	var cross := _do(j, "site.move", {"dir": "W"}, "cross disarmed trap")
	t.eq(cross.size(), 1, "disarmed trap MAP only")
	t.eq(_ev(cross, 0).get("kind", ""), "MAP", "disarmed trap MAP")
	t.eq(_rng_draws_since(e, draws), [["pick(12)", 4]], "disarmed trap draw")
	t.eq(e.s["world"]["pos"], [12, 18], "on trap square")
	t.eq([m0(e, 2), m0(e, 3), m0(e, 4), m0(e, 5)], hp_before, "still no damage")
	Paths.remove_tree(home)

	# Failure scenario: member 2 fails disarm -> trap fires.
	var pair2 := _fresh("trap_fail")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_enter_site01(j2)
	var e2 = j2.e
	var st2: Dictionary = e2.s["world"]["sites"]["site01"]
	_site_steps(j2, "WWNNNN", "fail route")
	_do(j2, "site.spot_trap", {}, "spot miss")
	_do(j2, "site.spot_trap", {}, "spot hit")
	draws = e2.rng.log.size()
	var failed := _do(j2, "site.disarm", {"member": 2}, "disarm fail")
	t.eq(failed.size(), 1, "failed disarm one STATE")
	t.eq(_ev(failed, 0).get("kind", ""), "STATE", "failed disarm STATE")
	t.eq(_ev_data(failed, 0), {"trap_triggered": "dart"}, "trap_triggered delta")
	t.eq(_ev_data(failed, 0).keys(), ["trap_triggered"], "trigger key order")
	t.eq(
		_rng_draws_since(e2, draws),
		[["d100", 28], ["2d6", 5], ["2d6", 8]], "disarm fail then dart dice"
	)
	t.eq(st2["disarmed"], [], "failed disarm not recorded")
	t.eq(st2["pending_trap"], {"at": [12, 18], "kind": "dart"}, "pending kept")
	var m2 := _member(e2, 2)
	var m3 := _member(e2, 3)
	t.eq(m2["hp_cur"], 3, "member2 hp 8-5=3")
	t.eq(m2["vital"], "okay", "member2 vital okay")
	t.eq(m2["body"]["arm_l"]["dmg_taken"], 5, "member2 arm_l dmg 5")
	t.eq(m2["body"]["arm_l"]["sev"], "gone", "member2 arm_l gone")
	t.eq(m3["hp_cur"], 0, "member3 hp 0")
	t.eq(m3["vital"], "dead", "member3 dead")
	t.eq(m3["body"]["arm_l"]["dmg_taken"], 8, "member3 arm_l dmg 8")
	t.eq(m3["body"]["arm_l"]["sev"], "gone", "member3 arm_l gone")
	t.eq(m0(e2, 4), 8, "member4 untouched")
	t.eq(m0(e2, 5), 3, "member5 untouched")
	var leave2 := _do(j2, "site.leave_trap", {}, "leave fail trap")
	t.eq(_ev_data(leave2, 0).get("menu_id", ""), "site", "leave fail menu")
	t.is_true(not st2.has("pending_trap"), "leave clears pending")
	# Spotting an already-revealed trap keeps revealed_traps unique.
	var attempts := 0
	var found_again: Array = []
	for _i in range(100):
		attempts += 1
		var res := _do(j2, "site.spot_trap", {}, "respot " + str(attempts))
		var traps: Array = _ev_data(res, 0).get("traps", [])
		if not traps.is_empty():
			found_again = traps
			break
	t.is_true(not found_again.is_empty(), "respot finds within 100 attempts")
	t.eq(attempts, 4, "respot attempt count")
	t.eq(st2["revealed_traps"], ["12,18"], "no duplicate revealed key")
	t.eq(
		st2["pending_trap"], {"at": [12, 18], "kind": "dart"},
		"pending_trap reset by respot"
	)
	Paths.remove_tree(home2)


# --- 7. trap move damage, day advance, death -> tribunal judge -------------


func test_site01_trap_move_damage_death_tribunal_and_day_advance() -> void:
	var pair := _fresh("trap_death")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	_site_steps(j, "WWNNNN", "route to trap")
	t.eq(e.s["world"]["pos"], [13, 18], "at [13,18]")
	t.eq(st["moves"], 6, "moves 6")
	# First W onto [12,18]: dart hits first two living (2, 3).
	var draws: int = e.rng.log.size()
	var trap1 := _do(j, "site.move", {"dir": "W"}, "trap 1")
	t.eq(trap1.size(), 2, "trap1 MAP + STATE")
	t.eq(_ev(trap1, 0).get("kind", ""), "MAP", "trap1 MAP")
	t.eq(_ev(trap1, 1).get("kind", ""), "STATE", "trap1 STATE")
	t.eq(_ev_data(trap1, 1), {"trap_triggered": "dart"}, "trap1 delta")
	t.eq(
		_rng_draws_since(e, draws),
		[["2d6", 5], ["2d6", 5], ["pick(12)", 2]], "trap1 draws"
	)
	t.eq(e.s["world"]["pos"], [12, 18], "trap1 pos")
	t.eq(st["moves"], 7, "trap1 moves 7")
	var m2 := _member(e, 2)
	var m3 := _member(e, 3)
	t.eq(m2["hp_cur"], 3, "trap1 member2 hp 3")
	t.eq(m2["body"]["arm_l"]["dmg_taken"], 5, "trap1 member2 arm_l 5")
	t.eq(m2["body"]["arm_l"]["sev"], "gone", "trap1 member2 arm_l gone")
	t.eq(m3["hp_cur"], 1, "trap1 member3 hp 1")
	t.eq(m3["vital"], "down", "trap1 member3 down")
	t.eq(m3["body"]["arm_l"]["dmg_taken"], 5, "trap1 member3 arm_l 5")
	t.eq(m3["body"]["arm_l"]["sev"], "gone", "trap1 member3 arm_l gone")
	# Back E, then W again: dart kills members 2 and 3.
	_do(j, "site.move", {"dir": "E"}, "leave trap 1")
	t.eq(e.s["world"]["pos"], [13, 18], "back to [13,18]")
	t.eq(st["moves"], 8, "moves 8")
	draws = e.rng.log.size()
	var trap2 := _do(j, "site.move", {"dir": "W"}, "trap 2")
	t.eq(trap2.size(), 2, "trap2 MAP + STATE")
	t.eq(
		_rng_draws_since(e, draws),
		[["2d6", 6], ["2d6", 8], ["pick(12)", 1]], "trap2 draws"
	)
	t.eq(m2["hp_cur"], 0, "member2 dies hp 0")
	t.eq(m2["vital"], "dead", "member2 dead")
	t.eq(m2["body"]["arm_l"]["dmg_taken"], 11, "member2 arm_l 11")
	t.eq(m3["hp_cur"], 0, "member3 dies hp 0")
	t.eq(m3["vital"], "dead", "member3 dead")
	t.eq(m3["body"]["arm_l"]["dmg_taken"], 13, "member3 arm_l 13")
	t.eq(m0(e, 4), 8, "member4 still 8")
	t.eq(m0(e, 5), 3, "member5 still 3")
	t.eq(st["moves"], 9, "moves 9")
	# E back: 10th move advances the calendar day.
	draws = e.rng.log.size()
	var step10 := _do(j, "site.move", {"dir": "E"}, "move 10")
	t.eq(_ev(step10, 0).get("kind", ""), "MAP", "move10 MAP")
	t.eq(_rng_draws_since(e, draws), [["pick(12)", 2]], "move10 draw")
	t.eq(st["moves"], 10, "moves 10")
	t.eq(e.s["clock_days"], 11, "move 10 advances clock to 11")
	t.eq(e.s["expedition"]["time_out_days"], 11, "move 10 advances time_out")
	# Third trap kills members 4 and 5 -> tribunal.judge (live since T26)
	# judges every mustered member in roster order and autosaves at post 1.
	draws = e.rng.log.size()
	var trap3 := _do(j, "site.move", {"dir": "W"}, "trap wiping party")
	t.eq(trap3.size(), 8, "trap3 MAP + six judge MSGs + autosave")
	t.eq(_ev(trap3, 0).get("kind", ""), "MAP", "trap3 MAP first")
	var trap_msgs := [
		["returned", 1], ["hollowed", 2], ["hollowed", 3],
		["returned", 4], ["hollowed", 5], ["hollowed", 6],
	]
	for i in trap_msgs.size():
		t.eq(
			_ev(trap3, i + 1).get("kind", ""), "MSG",
			"trap3 MSG %d kind" % (i + 1)
		)
		t.eq(
			_ev_data(trap3, i + 1),
			{
				"txt_id": trap_msgs[i][0],
				"fmt": {"member": trap_msgs[i][1]},
			},
			"trap3 MSG %d payload" % (i + 1)
		)
	t.eq(_ev(trap3, 7).get("kind", ""), "SAVE_WRITTEN", "trap3 autosave last")
	t.eq(
		_rng_draws_since(e, draws),
		[
			["2d6", 8], ["2d6", 8],
			["d100", 18], ["d100", 56], ["d100", 71],
			["d100", 36], ["d100", 91], ["d100", 54],
		],
		"trap3 trap + judge draw oracle"
	)
	st = e.s["world"]["sites"]["site01"]
	t.eq(e.s["phase"], "post", "trap wipe returns to post")
	t.eq(e.s["world"]["map_id"], "province", "trap wipe returns to province")
	t.eq(e.s["world"]["pos"], [37, 24], "trap wipe returns to post 1 pos")
	t.eq(st["moves"], 11, "trap move counted before judge")
	t.eq(e.s["clock_days"], 11, "trap wipe keeps clock 11")
	t.eq(e.s["expedition"]["time_out_days"], 11, "trap wipe keeps time_out 11")
	t.eq(e.s["expedition"]["treasury"], 0, "trap wipe zeros treasury")
	t.is_null(e.s["script_ctx"], "trap wipe clears script_ctx")
	t.is_null(e.s["combat"], "trap wipe clears combat")
	t.eq(m0(e, 4), 4, "member4 returned hp 4")
	t.eq(_member(e, 4)["vital"], "okay", "member4 returned okay")
	t.eq(m0(e, 5), 142, "member5 hollowed hp 142")
	t.eq(_member(e, 5)["vital"], "hollowed", "member5 hollowed")
	t.eq(_member(e, 5)["frozen"], true, "member5 frozen")
	t.eq(_member(e, 2)["hp_max"], 229, "member2 hollowed hp_max 229")
	t.eq(_member(e, 2)["level"], 20, "member2 level cap")
	Paths.remove_tree(home)


# --- 8. exit, save snapshot, saved/original re-entry, BR-36 flags ----------


func test_site01_exit_save_reenter_saved_original_and_flags() -> void:
	# Saved re-entry path.
	var pair := _fresh("exit_saved")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var st: Dictionary = e.s["world"]["sites"]["site01"]
	_site_steps(j, "NNN", "three moves")
	t.eq(st["moves"], 3, "moves 3")
	t.eq(st["explored"].size(), 50, "explored 50")
	t.eq(e.s["clock_days"], 10, "clock 10 before exit")
	var exit_res := _do(j, "site.exit", {"save_state": true}, "exit saved")
	t.eq(exit_res.size(), 1, "exit one MENU")
	t.eq(_ev(exit_res, 0).get("kind", ""), "MENU", "exit MENU kind")
	t.eq(_ev_data(exit_res, 0).get("menu_id", ""), "trail", "exit trail menu")
	t.eq(_ev_data(exit_res, 0).get("slots", null), [], "exit slots empty")
	t.eq(e.s["world"]["map_id"], "province", "exit returns to province")
	t.eq(e.s["world"]["pos"], [34, 30], "exit restores feature pos")
	t.eq(e.s["phase"], "trail", "exit phase trail")
	t.is_null(e.s.get("script_ctx", "missing"), "exit clears script_ctx")
	t.eq(e.s["clock_days"], 11, "exit advances a day before 10 moves")
	t.eq(int(e.s["roster"][0]["age_days"]), 7211, "exit ages party")
	t.eq(
		st.keys(),
		[
			"visited", "explored", "flags", "dead_sets", "original_snapshot",
			"open_doors", "disarmed", "revealed_traps", "gate_open", "moves",
			"saved",
		],
		"snapshot adds saved key last"
	)
	t.eq(
		(st["saved"] as Dictionary).keys(),
		[
			"visited", "explored", "flags", "dead_sets", "original_snapshot",
			"open_doors", "disarmed", "revealed_traps", "gate_open", "moves",
		],
		"saved snapshot key order excludes saved"
	)
	t.eq(st["saved"]["moves"], 3, "saved moves 3")
	t.eq(st["saved"]["explored"].size(), 50, "saved explored 50")
	t.eq(st["saved"], _sans_saved(st), "saved snapshot equals live fields")
	# Leave the feature and return: N encounters seed-7 foes; flee; S menu.
	var away := _do(j, "trail.move", {"dir": "N"}, "away from feature")
	t.eq(e.s["phase"], "encounter", "away move triggers terrain encounter")
	t.eq(_ev(away, 1).get("kind", ""), "MSG", "encounter MSG")
	t.eq(_ev_data(away, 1).get("txt_id", ""), "menace", "menace msg")
	var flee := _do(j, "enc.flee", {}, "flee terrain encounter")
	t.eq(_ev(flee, 0).get("kind", ""), "COMBAT", "flee COMBAT")
	t.eq(_ev_data(flee, 0).get("outcome", ""), "fled", "fled outcome")
	t.eq(e.s["phase"], "trail", "flee returns trail")
	t.eq(e.s["clock_days"], 12, "away move clock 12")
	var back := _do(j, "trail.move", {"dir": "S"}, "back to feature")
	t.eq(back.size(), 2, "feature return MAP + MENU")
	t.eq(_ev(back, 1).get("kind", ""), "MENU", "feature MENU")
	var bmenu := _ev_data(back, 1)
	t.eq(bmenu.get("menu_id", ""), "enter_site", "feature enter_site menu")
	t.eq(
		bmenu.get("slots", null),
		[
			{
				"key": "Y",
				"label": "Enter The Map Room",
				"verb": "menu.choose",
				"args": {"option_key": "Y"},
			},
			{
				"key": "O",
				"label": "Enter original site",
				"verb": "menu.choose",
				"args": {"option_key": "Y", "mode": "original"},
			},
			{
				"key": "N",
				"label": "Leave",
				"verb": "menu.choose",
				"args": {"option_key": "N"},
			},
		],
		"visited site adds O slot"
	)
	t.eq(
		e.s["script_ctx"], {"kind": "site_approach", "site": "site01"},
		"approach ctx"
	)
	t.eq(e.s["clock_days"], 13, "return move clock 13")
	var re_res := _do(j, "menu.choose", {"option_key": "Y"}, "re-enter saved")
	t.eq(re_res.size(), 2, "re-enter MAP + MENU")
	t.eq(_ev(re_res, 0).get("kind", ""), "MAP", "re-enter MAP")
	t.eq(_ev_data(re_res, 0).get("cells", []).size(), 50, "re-enter cells 50")
	t.eq(_ev_data(re_res, 1).get("menu_id", ""), "site", "re-enter site menu")
	t.eq(e.s["world"]["map_id"], "site01", "re-entered map")
	t.eq(e.s["world"]["pos"], [15, 22], "re-entered entry pos")
	st = e.s["world"]["sites"]["site01"]
	t.eq(st["moves"], 3, "saved restore keeps moves 3")
	t.eq(st["explored"].size(), 50, "saved restore keeps explored 50")
	t.is_true(not st.has("saved"), "saved restore consumes saved key")
	# Exit without saving: no fresh snapshot key, day cost still applies.
	var exit_false := _do(j, "site.exit", {"save_state": false}, "exit no save")
	t.eq(_ev_data(exit_false, 0).get("menu_id", ""), "trail", "exit false trail")
	t.eq(e.s["world"]["map_id"], "province", "exit false map")
	t.is_true(not st.has("saved"), "save_state false leaves no saved key")
	t.eq(st["moves"], 3, "live moves kept")
	t.eq(e.s["clock_days"], 14, "exit false still advances day")
	Paths.remove_tree(home)

	# Original reset path: resets explored to entry radius, keeps moves+flags.
	var pair2 := _fresh("exit_original")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_enter_site01(j2)
	var e2 = j2.e
	var st2: Dictionary = e2.s["world"]["sites"]["site01"]
	var entry_cells: Array = (st2["explored"] as Array).duplicate(true)
	_site_steps(j2, "NNN", "three moves")
	_do(j2, "site.exit", {"save_state": true}, "exit saved")
	_do(j2, "trail.move", {"dir": "N"}, "away")
	_do(j2, "enc.flee", {}, "flee")
	_do(j2, "trail.move", {"dir": "S"}, "back")
	var orig_res := _do(
		j2, "menu.choose", {"option_key": "Y", "mode": "original"},
		"re-enter original"
	)
	t.eq(orig_res.size(), 2, "original re-enter MAP + MENU")
	t.eq(_ev_data(orig_res, 0).get("cells", []).size(), 35, "original cells 35")
	t.eq(st2["explored"], entry_cells, "original explored reset to entry look")
	t.eq(st2["flags"], {}, "original flags reset")
	t.eq(st2["dead_sets"], [], "original dead_sets reset")
	t.eq(st2["open_doors"], [], "original open_doors reset")
	t.eq(st2["disarmed"], [], "original disarmed reset")
	t.eq(st2["moves"], 3, "original keeps moves")
	t.is_true(st2.has("saved"), "original keeps saved snapshot key")
	t.eq(e2.s["flags"], {}, "global flags stay separate")
	Paths.remove_tree(home2)

	# BR-36 global flags survive site restore: site09 enter sets fastness.
	var pair3 := _fresh("br36")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_do(j3, "session.new", {}, "br36 session")
	for mid in [1, 2]:
		_do(j3, "chr.add", {"member": mid}, "br36 add " + str(mid))
	_do(j3, "post.leave", {}, "br36 leave")
	var e3 = j3.e
	var res09: Variant = _direct_enter(j3, "site09")
	t.eq(typeof(res09), TYPE_ARRAY, "site09 enter events")
	t.eq(e3.s["world"]["map_id"], "site09", "site09 entered")
	t.eq(e3.s["flags"].get("fastness_reached", false), true, "site09 sets flag")
	t.eq(e3.s["phase"], "site", "site09 phase site")
	t.eq(e3.s["world"]["pos"], [2, 12], "site09 entry pos")
	# Exit (save) then enter site01 original mode: global flag survives.
	_do(j3, "site.exit", {"save_state": true}, "site09 exit")
	t.eq(e3.s["phase"], "trail", "site09 exit phase trail")
	t.eq(e3.s["world"]["pos"], [37, 24], "site09 exit plane_return pos")
	var res01: Variant = _direct_enter(j3, "site01", "original")
	t.eq(typeof(res01), TYPE_ARRAY, "site01 direct enter")
	t.eq(e3.s["flags"].get("fastness_reached", false), true, "flag survives reset")
	t.eq(e3.s["world"]["sites"]["site01"]["explored"].size(), 35, "fresh site01")
	Paths.remove_tree(home3)


func _sans_saved(st: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in st:
		if k != "saved":
			out[k] = st[k]
	return out


# --- 9. direct-enter site10: day-move clock, exit cost, default save --------


func test_direct_enter_site10_day_moves_exit_cost_and_default_save() -> void:
	var pair := _fresh("site10_day")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave")
	var e = j.e
	var enter: Variant = _direct_enter(j, "site10")
	t.eq(typeof(enter), TYPE_ARRAY, "site10 enter events")
	t.eq((enter as Array).size(), 2, "site10 enter MAP + MENU")
	t.eq(_ev(enter, 0).get("kind", ""), "MAP", "site10 enter MAP")
	t.eq(_ev_data(enter, 0).get("cells", []).size(), 8, "site10 entry cells 8")
	t.eq(e.s["phase"], "site", "site10 phase site")
	t.eq(e.s["world"]["map_id"], "site10", "site10 map")
	t.eq(e.s["world"]["pos"], [15, 23], "site10 entry pos")
	t.eq(
		e.s["world"]["plane_return"], ["province", 37, 24],
		"site10 plane_return"
	)
	var st: Dictionary = e.s["world"]["sites"]["site10"]
	for i in range(1, 10):
		t.eq(e.s["clock_days"], 0, "clock 0 before move 10 at " + str(i))
		_do(j, "site.move", {"dir": "N"}, "move " + str(i))
		t.eq(st["moves"], i, "moves " + str(i))
		t.eq(e.s["clock_days"], 0, "clock still 0 after move " + str(i))
		t.eq(int(e.s["roster"][0]["age_days"]), 7200, "age unchanged " + str(i))
	_do(j, "site.move", {"dir": "N"}, "move 10")
	t.eq(st["moves"], 10, "moves 10")
	t.eq(e.s["world"]["pos"], [15, 13], "pos [15,13]")
	t.eq(e.s["clock_days"], 1, "move 10 advances clock to 1")
	t.eq(e.s["expedition"]["time_out_days"], 1, "move 10 advances time_out")
	t.eq(int(e.s["roster"][0]["age_days"]), 7201, "move 10 ages member 1")
	# 11th move to [15,12] triggers the live scripted hermit menu (T24).
	var herm := _do(j, "site.move", {"dir": "N"}, "11th move hermit menu")
	t.eq(herm.size(), 2, "11th move MAP + MENU")
	t.eq(_ev(herm, 0).get("kind", ""), "MAP", "11th move MAP first")
	t.eq(_ev(herm, 1).get("kind", ""), "MENU", "11th move MENU second")
	t.eq(_ev_data(herm, 1).get("menu_id", ""), "hermit", "11th move hermit menu")
	st = e.s["world"]["sites"]["site10"]
	t.eq(st["moves"], 11, "11th move increments moves 11")
	t.eq(e.s["world"]["pos"], [15, 12], "11th move pos [15,12]")
	t.eq(e.s["script_ctx"]["id"], "hermit", "11th move hermit script_ctx")
	# Exit at moves 11: no extra exit day cost.
	var exit_res := _do(j, "site.exit", {"save_state": true}, "exit at moves 11")
	t.eq(_ev_data(exit_res, 0).get("menu_id", ""), "trail", "exit trail menu")
	t.eq(e.s["clock_days"], 1, "exit at moves 11 does not add a day")
	t.eq(e.s["expedition"]["time_out_days"], 1, "time_out stays 1")
	t.eq(e.s["world"]["map_id"], "province", "exit map province")
	t.eq(e.s["world"]["pos"], [37, 24], "exit pos")
	t.eq(e.s["phase"], "trail", "exit phase trail")
	t.eq(st["saved"]["moves"], 11, "saved snapshot moves 11")
	Paths.remove_tree(home)

	# Early exit: save_state false skips snapshot; omitted defaults true.
	var pair2 := _fresh("site10_early")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "early leave")
	var e2 = j2.e
	var enter2: Variant = _direct_enter(j2, "site10")
	t.eq(typeof(enter2), TYPE_ARRAY, "early enter events")
	for i in range(3):
		_do(j2, "site.move", {"dir": "N"}, "early move " + str(i + 1))
	var st2: Dictionary = e2.s["world"]["sites"]["site10"]
	t.eq(st2["moves"], 3, "early moves 3")
	t.eq(e2.s["clock_days"], 0, "early clock 0 before exit")
	_do(j2, "site.exit", {"save_state": false}, "early exit no save")
	t.eq(e2.s["clock_days"], 1, "early exit adds one day")
	t.eq(e2.s["expedition"]["time_out_days"], 1, "early exit time_out 1")
	t.eq(e2.s["world"]["map_id"], "province", "early exit map")
	t.eq(e2.s["world"]["pos"], [37, 24], "early exit pos")
	t.is_true(not st2.has("saved"), "save_state false skips snapshot")
	# Re-enter and exit with omitted save_state (default true).
	var enter3: Variant = _direct_enter(j2, "site10")
	t.eq(typeof(enter3), TYPE_ARRAY, "default enter events")
	t.is_true(not st2.has("saved"), "no saved key before default exit")
	_do(j2, "site.exit", {}, "default save exit")
	t.is_true(st2.has("saved"), "omitted save_state defaults true")
	t.eq(st2["saved"]["moves"], 3, "default saved moves 3")
	t.eq(e2.s["clock_days"], 2, "second early exit adds another day")
	Paths.remove_tree(home2)


# --- 10. gates: site04 enclave, site06 sun gate, site07 T24 lock -----------


func test_site04_enclave_strain_gate_and_unpickable_lock() -> void:
	# Non crag/mesa party (members 1,2,3,6) rejected atomically.
	var pair := _fresh("site04_nocrag")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_do(j, "session.new", {}, "session")
	for mid in [1, 2, 3, 6]:
		_do(j, "chr.add", {"member": mid}, "add " + str(mid))
	var enter: Variant = _direct_enter(j, "site04")
	t.eq(typeof(enter), TYPE_ARRAY, "site04 enter events")
	t.eq((enter as Array).size(), 2, "site04 enter MAP + MENU")
	t.eq(_ev_data(enter, 0).get("cells", []).size(), 6, "site04 entry cells 6")
	t.eq(e.s["phase"], "site", "site04 phase site")
	t.eq(e.s["world"]["map_id"], "site04", "site04 map")
	t.eq(e.s["world"]["pos"], [15, 23], "site04 entry pos")
	t.eq(
		e.s["world"]["sites"]["site04"]["explored"],
		[[14, 22], [14, 23], [15, 22], [15, 23], [16, 22], [16, 23]],
		"site04 entry explored oracle"
	)
	_expect_error(
		j, "site.move", {"dir": "N"},
		"Only crag-folk and mesa-folk are welcome below.",
		"site04 enclave strain gate"
	)
	t.eq(e.s["world"]["pos"], [15, 23], "gate rejection keeps pos")
	t.eq(e.s["world"]["sites"]["site04"]["moves"], 0, "gate rejection keeps moves")
	Paths.remove_tree(home)

	# Full party has crag_folk + mesa_folk: enclave door opens; pick_lock refuses.
	var pair2 := _fresh("site04_full")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	var e2 = j2.e
	_do(j2, "session.new", {}, "session2")
	for mid in range(1, 7):
		_do(j2, "chr.add", {"member": mid}, "add2 " + str(mid))
	var enter2: Variant = _direct_enter(j2, "site04")
	t.eq(typeof(enter2), TYPE_ARRAY, "site04 full enter events")
	var st2: Dictionary = e2.s["world"]["sites"]["site04"]
	var draws: int = e2.rng.log.size()
	var north := _do(j2, "site.move", {"dir": "N"}, "site04 N")
	t.eq(north.size(), 1, "site04 N one MAP")
	t.eq(_ev(north, 0).get("kind", ""), "MAP", "site04 N MAP")
	t.eq(
		_rng_draws_since(e2, draws),
		[["d100", 89], ["pick(12)", 5]],
		"enclave listener fails (89>35), then random check"
	)
	t.eq(e2.s["world"]["pos"], [15, 22], "site04 moved onto door")
	t.eq(st2["moves"], 1, "site04 moves 1")
	t.eq(st2["open_doors"], ["15,22"], "enclave door opened")
	t.eq(st2.get("pending_door", null), [15, 22], "pending_door enclave")
	t.eq(st2["explored"].size(), 18, "site04 explored 18")
	_expect_error(
		j2, "site.pick_lock", {"member": 2},
		"The lock will not yield to any pick.",
		"enclave lock rejects pick_lock"
	)
	st2 = e2.s["world"]["sites"]["site04"]
	t.eq(st2.get("pending_door", null), [15, 22], "pending kept after reject")
	# Second N crosses y=22 into the y<22 interior strain barrier (full party passes).
	draws = e2.rng.log.size()
	var north2 := _do(j2, "site.move", {"dir": "N"}, "site04 N2")
	t.eq(_ev(north2, 0).get("kind", ""), "MAP", "site04 N2 MAP")
	t.eq(
		_rng_draws_since(e2, draws), [["pick(12)", 9]], "site04 N2 draw"
	)
	t.eq(e2.s["world"]["pos"], [15, 21], "site04 interior pos")
	t.eq(st2["moves"], 2, "site04 moves 2")
	t.eq(st2["explored"].size(), 25, "site04 explored 25")
	Paths.remove_tree(home2)


func test_site06_sun_gate_and_sun_door_unpickable_lock() -> void:
	var pair := _fresh("site06")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_do(j, "session.new", {}, "session")
	for mid in range(1, 7):
		_do(j, "chr.add", {"member": mid}, "add " + str(mid))
	var enter: Variant = _direct_enter(j, "site06")
	t.eq(typeof(enter), TYPE_ARRAY, "site06 enter events")
	t.eq((enter as Array).size(), 2, "site06 enter MAP + MENU")
	t.eq(_ev_data(enter, 0).get("cells", []).size(), 31, "site06 entry cells 31")
	t.eq(e.s["phase"], "site", "site06 phase site")
	t.eq(e.s["world"]["pos"], [15, 22], "site06 entry pos")
	var st: Dictionary = e.s["world"]["sites"]["site06"]
	_expect_error(
		j, "site.move", {"dir": "N"},
		"The crystalline sun-gate will open only to the Sun-Key.",
		"site06 sun_key gate"
	)
	st = e.s["world"]["sites"]["site06"]
	t.eq(e.s["world"]["pos"], [15, 22], "sun gate keeps pos")
	t.eq(st["moves"], 0, "sun gate keeps moves")
	_assert_gave(j, "sun_key", "give sun_key")
	var draws: int = e.rng.log.size()
	var north := _do(j, "site.move", {"dir": "N"}, "sun door open")
	t.eq(north.size(), 1, "sun door MAP only")
	t.eq(_ev(north, 0).get("kind", ""), "MAP", "sun door MAP")
	t.eq(
		_rng_draws_since(e, draws),
		[["d100", 89]], "sun door listener fail (89>35)"
	)
	t.eq(e.s["world"]["pos"], [15, 21], "sun door moved onto door square")
	t.eq(st["moves"], 1, "sun door moves 1")
	t.eq(st["open_doors"], ["15,21"], "sun door open recorded")
	t.eq(st.get("pending_door", null), [15, 21], "sun door pending")
	t.eq(st["explored"].size(), 37, "site06 explored 37")
	_expect_error(
		j, "site.pick_lock", {"member": 2},
		"The lock will not yield to any pick.",
		"sun kind rejects pick_lock"
	)
	Paths.remove_tree(home)


# --- 11. scripts minimal slice: gates and run_square -----------------------


func test_scripts_gates_and_run_square_minimal_slice() -> void:
	var pair := _fresh("scripts")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	var calls := [
		[{"flag": "fastness_reached"}, false, "flag unset"],
		[{"not_flag": "fastness_reached"}, true, "not_flag unset"],
		[{"once": "o"}, true, "once unset"],
		[{"dead_set": "site01.set1"}, true, "dead_set absent passes"],
		[{"dead_set": "other"}, true, "dead_set other passes"],
		[{}, true, "empty gate"],
	]
	for row in calls:
		t.eq(
			e.call_director("scripts", "gates", row[0]), row[1],
			"gate " + str(row[2])
		)
	_assert_gave(j, "sun_key", "give for gates")
	for row in [
		[{"item": "sun_key"}, true, "item held"],
		[{"not_item": "sun_key"}, false, "not_item held"],
		[{"item": "missing_item"}, false, "item missing"],
		[{"not_item": "missing_item"}, true, "not_item missing"],
	]:
		t.eq(
			e.call_director("scripts", "gates", row[0]), row[1],
			"gate " + str(row[2])
		)
	# run_square on a square with no matching rows returns [].
	var empty_sq: Variant = e.call_director(
		"scripts", "run_square", {"site": "site01", "x": 15, "y": 21}
	)
	t.eq(typeof(empty_sq), TYPE_ARRAY, "run_square no rows returns Array")
	t.eq(empty_sq, [], "run_square no rows returns empty")
	# dead_set-gated row is active while dead_sets is empty (Python oracle):
	# combat begins on the square.
	var gated_sq: Variant = e.call_director(
		"scripts", "run_square", {"site": "site01", "x": 5, "y": 18}
	)
	t.is_true(typeof(gated_sq) == TYPE_ARRAY, "run_square dead_set row returns events")
	t.eq(e.s["phase"], "encounter", "run_square dead_set row begins encounter")
	# Wrong-typed coordinates match nothing (type-safe equality).
	var typed_sq: Variant = e.call_director(
		"scripts", "run_square", {"site": "site01", "x": "15", "y": 21}
	)
	t.eq(typed_sq, [], "run_square string x matches nothing")
	# Matching msg row executes live (T24): literal message event.
	var msg_sq: Variant = e.call_director(
		"scripts", "run_square", {"site": "site01", "x": 6, "y": 19}
	)
	t.is_true(typeof(msg_sq) == TYPE_ARRAY, "run_square matching row returns events")
	if typeof(msg_sq) == TYPE_ARRAY:
		t.eq((msg_sq as Array).size(), 1, "msg row one event")
		t.eq(
			_ev_data(msg_sq, 0),
			{"txt_id": "Warning — Danger lies beyond.", "fmt": {}},
			"msg row literal payload"
		)
	# Unknown site / missing args -> error record, never a crash.
	var unknown_site: Variant = e.call_director(
		"scripts", "run_square", {"site": "site99", "x": 1, "y": 1}
	)
	t.is_true(
		typeof(unknown_site) == TYPE_DICTIONARY
		and (unknown_site as Dictionary).has("__err__"),
		"run_square unknown site bad_args"
	)
	var missing_args: Variant = e.call_director("scripts", "run_square", {})
	t.is_true(
		typeof(missing_args) == TYPE_DICTIONARY
		and (missing_args as Dictionary).has("__err__"),
		"run_square missing args bad_args"
	)
	# Flag gates after site09 sets fastness_reached (global flags).
	var res09: Variant = _direct_enter(j, "site09")
	t.eq(typeof(res09), TYPE_ARRAY, "site09 direct enter ok")
	t.eq(e.s["flags"].get("fastness_reached", false), true, "fastness flag set")
	t.eq(
		e.call_director("scripts", "gates", {"flag": "fastness_reached"}), true,
		"flag gate now true"
	)
	t.eq(
		e.call_director("scripts", "gates", {"not_flag": "fastness_reached"}),
		false, "not_flag gate now false"
	)
	t.eq(
		e.call_director("scripts", "gates", {"once": "fastness_reached"}),
		false, "once gate now false"
	)
	Paths.remove_tree(home)


# --- 12. internal trigger: rear, area None, hp floor -----------------------


func test_trigger_internal_rear_area_none_and_hp_floor() -> void:
	var pair := _fresh("trigger")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_do(j, "session.new", {}, "session")
	for mid in range(1, 7):
		_do(j, "chr.add", {"member": mid}, "add " + str(mid))
	_do(j, "post.leave", {}, "leave")
	var enter: Variant = _direct_enter(j, "site01")
	t.eq(typeof(enter), TYPE_ARRAY, "direct enter site01")
	t.eq(e.s["phase"], "site", "direct enter phase site")
	# slab: rear=True targets 1, dice 3d10 area torso -> last living member 6.
	var draws: int = e.rng.log.size()
	var slab: Variant = e.call_director(
		"sites", "trigger", {"at": [9, 9], "kind": "slab"}
	)
	t.eq(typeof(slab), TYPE_ARRAY, "slab returns events")
	t.eq((slab as Array).size(), 1, "slab one STATE")
	t.eq(_ev(slab, 0).get("kind", ""), "STATE", "slab STATE kind")
	t.eq(_ev_data(slab, 0), {"trap_triggered": "slab"}, "slab delta")
	t.eq(_rng_draws_since(e, draws), [["3d10", 24]], "slab draw")
	var m6 := _member(e, 6)
	t.eq(m6["hp_cur"], 0, "member6 hp floors at 0")
	t.eq(m6["hp_max"], 8, "member6 hp_max 8")
	t.eq(m6["vital"], "dead", "member6 dead from slab")
	t.eq(m6["body"]["torso"]["dmg_taken"], 24, "member6 torso dmg 24")
	t.eq(m6["body"]["torso"]["sev"], "gone", "member6 torso gone")
	for mid in range(1, 6):
		var m := _member(e, mid)
		t.eq(m["hp_cur"], m["hp_max"], "member %d untouched by rear slab" % mid)
		t.eq(m["vital"], "okay", "member %d vital okay" % mid)
	# fume: targets 6 (slice covers all 5 living), dice 1d12, area None.
	draws = e.rng.log.size()
	var fume: Variant = e.call_director(
		"sites", "trigger", {"at": [5, 5], "kind": "fume"}
	)
	t.eq(typeof(fume), TYPE_ARRAY, "fume returns events")
	t.eq(_ev_data(fume, 0), {"trap_triggered": "fume"}, "fume delta")
	t.eq(
		_rng_draws_since(e, draws),
		[["1d12", 10], ["1d12", 8], ["1d12", 2], ["1d12", 2], ["1d12", 5]],
		"fume draws once per living member"
	)
	var m1 := _member(e, 1)
	var m2 := _member(e, 2)
	var m3 := _member(e, 3)
	var m4 := _member(e, 4)
	var m5 := _member(e, 5)
	t.eq(m1["hp_cur"], 0, "member1 hp 10-10=0")
	t.eq(m1["vital"], "dead", "member1 dead")
	t.eq(m2["hp_cur"], 0, "member2 hp 8-8=0")
	t.eq(m2["vital"], "dead", "member2 dead")
	t.eq(m3["hp_cur"], 4, "member3 hp 6-2=4")
	t.eq(m3["vital"], "okay", "member3 okay")
	t.eq(m4["hp_cur"], 6, "member4 hp 8-2=6")
	t.eq(m4["vital"], "okay", "member4 okay")
	t.eq(m5["hp_cur"], 1, "member5 hp 6-5=1")
	t.eq(m5["vital"], "down", "member5 down")
	for mid in [1, 2, 3, 4, 5]:
		var m := _member(e, mid)
		t.eq(m["body"]["torso"]["dmg_taken"], 0, "fume area None member %d torso" % mid)
		t.eq(m["body"]["torso"]["sev"], "ok", "fume area None member %d sev" % mid)
	t.eq(m6["body"]["torso"]["sev"], "gone", "dead member6 untouched by fume")
	Paths.remove_tree(home)


# --- 13. approach slots, exit prompt, enter guards, T24 propagation --------


func test_site_approach_slots_after_visit_and_exit_prompt() -> void:
	var pair := _fresh("approach")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	# site_exit_prompt synthetic leave_site menu.
	var prompt := _do(
		j, "menu.choose", {"site_exit_prompt": true}, "site exit prompt"
	)
	t.eq(prompt.size(), 1, "exit prompt one MENU")
	var pdata := _ev_data(prompt, 0)
	t.eq(pdata.get("menu_id", ""), "leave_site", "leave_site menu id")
	t.eq(
		pdata.get("slots", null),
		[
			{
				"key": "S",
				"label": "Save site state and leave",
				"verb": "site.exit",
				"args": {"save_state": true},
			},
			{
				"key": "R",
				"label": "Leave without saving",
				"verb": "site.exit",
				"args": {"save_state": false},
			},
			{
				"key": "N",
				"label": "Stay here",
				"verb": "menu.return",
				"args": {},
			},
		],
		"leave_site slots oracle"
	)
	var stay := _do(j, "menu.return", {}, "stay in site")
	t.eq(_ev_data(stay, 0).get("menu_id", ""), "site", "menu.return site")
	Paths.remove_tree(home)


func test_site_enter_guards_and_script_error_propagation() -> void:
	# Fresh engine (no party) enter guard and unknown-site lookup.
	var pair := _fresh("guards")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	var no_party: Variant = _direct_enter(j, "site01")
	t.is_true(
		typeof(no_party) == TYPE_DICTIONARY
		and (no_party as Dictionary).has("__err__"),
		"enter without party error record"
	)
	if typeof(no_party) == TYPE_DICTIONARY:
		t.eq(
			(no_party as Dictionary).get("reason", ""),
			"Muster an expedition first.", "no_party reason"
		)
	var unknown: Variant = _direct_enter(j, "site99")
	t.is_true(
		typeof(unknown) == TYPE_DICTIONARY
		and (unknown as Dictionary).has("__err__"),
		"enter unknown site error record"
	)
	if typeof(unknown) == TYPE_DICTIONARY:
		t.eq(
			(unknown as Dictionary).get("reason", ""),
			"Unknown site99 identity: site99", "unknown site reason"
		)
	var bad_site: Variant = j.e.call_director("sites", "enter", {"site": 5})
	t.is_true(
		typeof(bad_site) == TYPE_DICTIONARY
		and (bad_site as Dictionary).has("__err__"),
		"enter non-string site error record"
	)
	Paths.remove_tree(home)

	# site02 entry is safe; moving S onto [15,2] executes the live script row
	# (once-gated treasure t5 row) through sites.move.
	var pair2 := _fresh("site02_lock")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	var e2 = j2.e
	_do(j2, "session.new", {}, "site02 session")
	for mid in range(1, 7):
		_do(j2, "chr.add", {"member": mid}, "site02 add " + str(mid))
	var enter02: Variant = _direct_enter(j2, "site02")
	t.eq(typeof(enter02), TYPE_ARRAY, "site02 direct enter events")
	t.eq((enter02 as Array).size(), 2, "site02 MAP + MENU")
	t.eq(e2.s["phase"], "site", "site02 phase site")
	var moved02 := _do(j2, "site.move", {"dir": "S"}, "site02 scripted square")
	t.eq(_ev(moved02, 0).get("kind", ""), "MAP", "site02 move MAP first")
	t.eq(e2.s["world"]["pos"], [15, 2], "site02 move advances to [15,2]")
	t.eq(e2.s["world"]["sites"]["site02"]["moves"], 1, "site02 move increments moves")
	t.eq(e2.s["flags"].get("site02.stash.15.2", false), true, "site02 once flag set live")
	Paths.remove_tree(home2)

	# site07 entry itself is a live drowned_gate scripted menu.
	var pair3 := _fresh("site07_lock")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_do(j3, "session.new", {}, "site07 session")
	for mid in range(1, 7):
		_do(j3, "chr.add", {"member": mid}, "site07 add " + str(mid))
	var enter07: Variant = _direct_enter(j3, "site07")
	t.is_true(typeof(enter07) == TYPE_ARRAY, "site07 scripted entry returns events")
	if typeof(enter07) == TYPE_ARRAY:
		t.eq((enter07 as Array).size(), 2, "site07 MAP + drowned_gate MENU")
		t.eq(_ev_data(enter07, 1).get("menu_id", ""), "drowned_gate", "site07 entry menu")
		t.eq(j3.e.s["script_ctx"]["id"], "drowned_gate", "site07 entry script_ctx")
	Paths.remove_tree(home3)

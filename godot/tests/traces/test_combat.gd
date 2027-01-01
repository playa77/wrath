# Version: 0.2.0 | 2026-12-31
## Combat director tests (Task 21): ported from tests/traces/
## test_combat_rules.py (tactic fallback chain, lunge conversion, reach,
## rank setting and relative pos_mod), plus oracle-locked round resolution,
## sleeping, start branches, victory/treasure/on_win, defeat lock, live cast
## round, and static helper coverage (dice_string anchoring, PyCompat.parse_dice,
## field, asleep).
##
## Reachability / runtime-locked branches (implemented exactly, unreachable
## through currently ported production verbs):
## - feats delegation is live since Task 22 (assign options/can_perform,
##   player_attack perform_combat, foe_attack counter_passive/put_field):
##   live menu/rejection assertions cover options and can_perform, and the
##   renegade-medium cast round exercises counter_passive plus sleep.
## - aftermath defeat delegates to tribunal.judge (live since Task 26): the
##   fatal all-parry round ends with mixed returned/hollowed outcomes,
##   treasury reset, phase post and autosave; pinned by the fixed sequence.
## - aftermath victory with non-empty on_win delegates to scripts.execute
##   (Task 24): pinned via the documented call_director internal-handler
##   convention (no production combat set carries on_win until sites T23).
## - site origin_map branch and set_id dead_sets append (Task 23): no site
##   combat can start until sites exist.
## - the renegade-medium cast fixture (foe 27) exercises live counter_passive
##   plus the sleep branch (pick target, chance 50, chance 0, pick feat 27,
##   1d4 rounds); other cast branches are covered by feats tests/fixtures.
## - actual slash tactic (min_skill 60) cannot be assigned by the starter
##   party (attack <= 50 falls back); slash swing/crit behavior is exercised
##   through the internal player_attack helper on production combat state.
## - non-zero combat fields are populated by the live feats director (T22)
##   and covered in test_feats/parity; the field helper is unit-tested with a
##   local duck-typed stub (no GameState writes).
## - wrestle and sleep_start encounter shapes are reached through the
##   documented call_director("encounters", "begin_set", {...}) internal
##   helper from production post.leave state (test_trail precedent).
##
## All game state setup uses production commands; no direct e.s writes.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Rng := preload("res://sim/rng.gd")
const State := preload("res://sim/state.gd")
const EngineScript := preload("res://sim/engine.gd")
const Combat := preload("res://sim/directors/combat.gd")


class _FieldStub:
	extends RefCounted
	var s: Dictionary = {}

	func _init(fields: Array) -> void:
		s = {"combat": {"fields": fields}}


func _home(tag: String) -> String:
	var rel := "user://tmp-t21-%s-%d-%d" % [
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


func _muster(j, note: String = "muster") -> void:
	_do(j, "session.new", {}, note + " session.new")
	for mid in range(1, 7):
		_do(j, "chr.add", {"member": mid}, note + " add " + str(mid))


## Seed-7 encounter route: post.leave, then alternating S/N with leave after
## each post arrival; the 13th move triggers the trail encounter.
func _trigger_encounter(j, note: String = "encounter") -> void:
	var e = j.e
	_do(j, "post.leave", {}, note + " leave")
	for _i in range(100):
		if e.s["phase"] == "post":
			_do(j, "post.leave", {}, note + " leave again")
		var d := "N" if int(e.s["world"]["pos"][1]) > 24 else "S"
		_do(j, "trail.move", {"dir": d}, note + " move " + d)
		if e.s["phase"] == "encounter":
			return


func _expect_error(
	j, verb: String, args: Dictionary, expected_reason: String,
	note: String, actor = null
) -> void:
	var before_state := _snapshot(j.e.s)
	var before_rng := PyJson.dumps(j.e.rng.state())
	var res: Array = j.do(verb, args, actor, true)
	t.eq(res.size(), 1, note + ": one ERROR event")
	if res.size() > 0:
		t.eq(res[0]["kind"], "ERROR", note + ": ERROR kind")
		t.eq(res[0]["data"]["verb"], verb, note + ": dispatch verb stamped")
		t.eq(res[0]["data"]["reason"], expected_reason, note + ": reason")
		t.eq(res[0]["tick"], j.e.s["tick"], note + ": pre-failure tick")
	t.eq(_snapshot(j.e.s), before_state, note + ": state rolled back")
	t.eq(PyJson.dumps(j.e.rng.state()), before_rng, note + ": rng rolled back")


## Canonical snapshot: PyJson refuses non-string dict keys and
## expedition.ranks/combat.assign are int-keyed, so stringify keys.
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


func _pairs(res: Array) -> Array:
	var out: Array = []
	for ev in res:
		out.append([ev["kind"], ev["data"]])
	return out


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


func _living_actors(e) -> Array:
	var out: Array = []
	for i in range(6):
		var m: Dictionary = e.s["roster"][i]
		if m["vital"] != "dead":
			out.append(m["id"])
	return out


# --- metadata, engine.regs foundation ---------------------------------------


func test_director_metadata_and_engine_regs() -> void:
	var pair := _fresh("meta")
	var j = pair[0]
	var home: String = pair[1]
	t.eq(Combat.DIRECTOR_NAME, "combat", "director name")
	var e = j.e
	t.is_true(
		e.regs.has("world/encounters_tables.json"),
		"build_engine regs carries raw encounters_tables doc",
	)
	var doc: Dictionary = e.regs["world/encounters_tables.json"]
	t.eq(doc.get("registry", ""), "encounters_tables", "regs doc registry")
	var treasure_rows: Array = doc.get("treasure", [])
	t.eq(treasure_rows.size(), 8, "regs treasure rows count")
	t.eq(treasure_rows[0].get("id", ""), "t1", "first treasure tier")
	# Low-level _init callers keep empty regs (foundation ruling).
	var low = EngineScript.new(
		State.new_game(7, e.rules), Rng.new(7), e.data, {}
	)
	t.eq(low.regs, {}, "low-level Engine._init keeps regs empty")
	Paths.remove_tree(home)


# --- test_combat_rules.py: fallbacks, reach, ranks, redo --------------------


func test_tactic_fallbacks_reach_and_relative_ranks() -> void:
	var pair := _fresh("fallbacks")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j)
	var e = j.e
	t.eq(e.s["phase"], "encounter", "encounter reached")
	var fight_res := _do(j, "enc.fight", {}, "enc.fight")
	t.eq(
		_pairs(fight_res),
		[["MENU", {"menu_id": "tactic", "ctx": {"member": 1}, "slots": []}]],
		"basic start tactic menu for first living member",
	)
	t.eq(e.s["phase"], "combat", "combat phase")
	for m in e.s["roster"].slice(0, 6):
		t.eq(Combat.pos_mod(e, m), 0, "initial pos_mod 0 member %d" % m["id"])

	var res := _do(j, "cmb.slash", {}, "slash fallback", 1)
	t.eq(
		e.s["combat"]["assign"][1], {"tactic": "attack"},
		"slash below 60 falls to attack",
	)
	t.eq(
		e.s["combat"]["assign"][1].keys(), ["tactic"],
		"assign entry tactic-first key order",
	)
	t.eq(
		_pairs(res),
		[
			["STATE", {"assigned": 1, "tactic": "attack"}],
			["MENU", {"menu_id": "tactic", "ctx": {"member": 2}, "slots": []}],
		],
		"assign events + next member ctx",
	)

	_do(j, "cmb.attack", {}, "attack fallback", 2)
	t.eq(
		e.s["combat"]["assign"][2], {"tactic": "thrust"},
		"attack below 30 falls to thrust",
	)
	_do(j, "cmb.aim", {}, "aim fallback", 3)
	t.eq(
		e.s["combat"]["assign"][3], {"tactic": "thrust"},
		"aim below 40 falls to thrust",
	)
	res = _do(j, "cmb.lunge", {"target_rank": 2}, "lunge non-white-hunter", 4)
	t.eq(
		e.s["combat"]["assign"][4],
		{"tactic": "thrust", "target_rank": 1},
		"non-white-hunter lunge converts to thrust rank 1",
	)
	t.eq(
		e.s["combat"]["assign"][4].keys(), ["tactic", "target_rank"],
		"lunge assign key order",
	)
	t.eq(_ev_data(res, 0).get("tactic", ""), "thrust", "lunge event tactic")
	_do(j, "cmb.thrust", {"target_rank": 3}, "cat burglar reaches rank 3", 5)
	t.eq(
		e.s["combat"]["assign"][5],
		{"tactic": "thrust", "target_rank": 3},
		"cat burglar melee reaches rank 3",
	)
	res = _do(j, "cmb.parry", {}, "parry column", 6)
	t.eq(e.s["combat"]["assign"][6], {"tactic": "parry"}, "parry assignment")
	t.eq(e.s["combat"]["redo_open"], true, "redo_open after full column")
	t.eq(e.s["menu_id"], "round_ready", "menu_id round_ready tracked")
	var ready := _ev_data(res, 1)
	t.eq(ready.get("menu_id", ""), "round_ready", "round_ready menu")
	t.eq(ready.get("ctx", {}), {"member": 6}, "round_ready ctx last member")
	var slots: Array = ready.get("slots", [])
	t.eq(
		slots,
		[
			{
				"key": "D", "label": "Redo", "verb": "cmb.redo", "args": {},
			},
			{
				"key": "ENTER",
				"label": "Execute round",
				"verb": "menu.return",
				"args": {},
			},
		],
		"round_ready slots oracle",
	)
	if slots.size() > 0:
		t.eq(
			(slots[0] as Dictionary).keys(),
			["key", "label", "verb", "args"],
			"slot key order",
		)
	_do(j, "cmb.redo", {}, "redo column")
	t.eq(e.s["combat"]["assign"], {}, "redo clears assign")
	t.eq(e.s["combat"]["redo_open"], false, "redo clears redo_open")
	t.eq(e.s["menu_id"], "tactic", "redo returns tactic menu")

	res = _do(j, "cmb.lunge", {"target_rank": 2}, "white hunter lunge rank 2", 1)
	t.eq(
		e.s["combat"]["assign"][1],
		{"tactic": "lunge", "target_rank": 2},
		"white hunter lunge stays lunge rank 2",
	)
	t.eq(_ev_data(res, 0).get("tactic", ""), "lunge", "lunge event tactic")
	_expect_error(
		j, "cmb.thrust", {"target_rank": 2},
		"Melee cannot reach that rank.", "non-cat-burglar rank 2", 2,
	)
	_do(j, "cmb.rank", {"rank": "front"}, "rank front", 1)
	t.eq(e.s["expedition"]["ranks"][1], "front", "rank stored front")
	t.eq(
		e.s["combat"]["assign"][1],
		{"tactic": "parry", "rank": "front"},
		"rank assignment carries rank key (Python **a)",
	)
	t.eq(
		e.s["combat"]["assign"][1].keys(), ["tactic", "rank"],
		"rank assign key order",
	)
	t.eq(Combat.pos_mod(e, e.s["roster"][0]), 15, "front pos_mod +15")
	t.eq(Combat.pos_mod(e, e.s["roster"][1]), -3, "middle pos_mod -3")
	for actor in range(2, 7):
		_do(j, "cmb.rank", {"rank": "front"}, "rank front %d" % actor, actor)
	for i in range(6):
		t.eq(Combat.pos_mod(e, e.s["roster"][i]), 0, "all-front pos_mod 0")
	t.eq(e.s["combat"]["redo_open"], true, "ranks fill column")
	_do(j, "cmb.redo", {}, "redo after ranks")
	t.eq(e.s["combat"]["assign"], {}, "redo clears rank column")
	Paths.remove_tree(home)


# --- assign validation, member/column/reach/fire/feat/wrestle errors --------


func test_assign_errors_member_rank_reach_redo_fire_feat_and_wrestle() -> void:
	var pair := _fresh("assign_err")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j)
	var e = j.e
	_do(j, "enc.fight", {}, "fight")

	# Default member is the first expedition member; column menu next id.
	var res := _do(j, "cmb.parry", {}, "default member")
	t.eq(e.s["combat"]["assign"].has(1), true, "default member is 1")
	t.eq(_ev_data(res, 0).get("assigned", -1), 1, "assigned event member 1")
	t.eq(_ev_data(res, 1).get("ctx", {}), {"member": 2}, "next member 2")

	# Valid cumulative assignments for 3,4,5,6 (leaving 2 unassigned).
	_do(j, "cmb.thrust", {"target_rank": 3}, "cat rank 3", 5)
	t.eq(
		e.s["combat"]["assign"][5],
		{"tactic": "thrust", "target_rank": 3},
		"cat burglar rank 3 accepted",
	)
	_do(j, "cmb.lunge", {"target_rank": 2}, "scout lunge converts", 4)
	t.eq(
		e.s["combat"]["assign"][4],
		{"tactic": "thrust", "target_rank": 1},
		"non-white-hunter lunge converts to thrust rank 1",
	)
	_do(j, "cmb.fire", {}, "reed usable fire", 6)
	t.eq(
		e.s["combat"]["assign"][6], {"tactic": "fire"},
		"usable fire assignment",
	)
	_do(j, "cmb.parry", {}, "vale parry", 3)
	t.eq(e.s["combat"]["assign"].has(3), true, "member 3 assigned")
	t.eq(e.s["combat"]["redo_open"], false, "column incomplete")

	# Invalid rank values reject and roll back.
	for bad_rank in [null, "sideways", 1, true, false, [], {}]:
		_expect_error(
			j, "cmb.rank", {"rank": bad_rank}, "Invalid rank.",
			"bad rank " + var_to_str(bad_rank), 2,
		)
	_expect_error(
		j, "cmb.rank", {}, "Invalid rank.", "missing rank", 2,
	)
	# Invalid target_rank values reject (type(rank) == int and rank >= 1).
	for bad_rank in [0, -1, 1.0, "1", true, false, null, [], {}]:
		_expect_error(
			j, "cmb.thrust", {"target_rank": bad_rank},
			"Invalid target rank.",
			"bad target_rank " + var_to_str(bad_rank), 2,
		)
	# Melee reach for non-cat-burglar on rank 2; slash/aim fallback first.
	for verb in ["cmb.thrust", "cmb.attack", "cmb.slash", "cmb.aim"]:
		_expect_error(
			j, verb, {"target_rank": 2},
			"Melee cannot reach that rank.", verb + " rank 2", 2,
		)
	# White hunter lunge rank rules.
	_expect_error(
		j, "cmb.lunge", {"target_rank": 3},
		"Lunge reaches only rank two.", "lunge rank 3", 1,
	)
	_expect_error(
		j, "cmb.lunge", {"target_rank": 0},
		"Invalid target rank.", "lunge rank 0", 1,
	)
	_do(j, "cmb.lunge", {"target_rank": 2}, "lunge rank 2", 1)
	t.eq(
		e.s["combat"]["assign"][1],
		{"tactic": "lunge", "target_rank": 2},
		"white hunter lunge rank 2 stays",
	)

	# Fire usability gate: Rowan's fire_1 fails str prereq.
	_expect_error(
		j, "cmb.fire", {}, "No usable fire piece.", "unusable fire rowan", 2,
	)
	# Feat tactic listing/assignment are live since T22: options returns the
	# perform_feats MENU (before any assignment); can_perform rejects member
	# 2's unknown feat 5 through dispatch.
	var feat_menu := _do(
		j, "cmb.feat", {}, "feat options delegation", 2,
	)
	t.eq(
		_pairs(feat_menu),
		[["MENU", {
			"menu_id": "perform_feats",
			"ctx": {"member": 2},
			"slots": [{
				"key": "1",
				"label": "Suture 1 (1 MP)",
				"verb": "cmb.feat",
				"args": {"feat_id": 1},
			}],
		}]],
		"feat options delegation menu oracle",
	)
	t.eq(e.s["combat"]["assign"].has(2), false, "feat options does not assign")
	t.eq(e.s["combat"]["redo_open"], false, "feat options keeps redo closed")
	_expect_error(
		j, "cmb.feat", {"feat_id": 5}, "Feat is not known.",
		"feat can_perform delegation", 2,
	)
	# Duplicate tactic keyword emulates dict(tactic=..., **a) TypeError.
	_expect_error(
		j, "cmb.parry", {"tactic": "x"},
		"Invalid command arguments. dict() got multiple values for keyword argument 'tactic'",
		"duplicate tactic keyword", 2,
	)
	# Member type/value rejections (no cross-type GDScript errors).
	for bad_member in [999, "1", [], {}, true, false]:
		_expect_error(
			j, "cmb.parry", {"member": bad_member}, "Unknown member.",
			"bad member " + var_to_str(bad_member),
		)

	# Complete column with actor 2; extra assign now hits the redo guard.
	_do(j, "cmb.thrust", {"target_rank": 1}, "rowan rank 1", 2)
	t.eq(e.s["combat"]["redo_open"], true, "column complete")
	_expect_error(
		j, "cmb.parry", {}, "Use RETURN to execute or Redo.",
		"assign while redo_open", 1,
	)
	_do(j, "cmb.redo", {}, "redo complete column")
	t.eq(e.s["combat"]["assign"], {}, "redo clears assign")
	t.eq(e.s["combat"]["redo_open"], false, "redo clears redo_open")
	_expect_error(
		j, "cmb.redo", {}, "Assign the whole column first.",
		"redo with empty column",
	)
	Paths.remove_tree(home)

	# Dropped member: lookup finds row but expedition membership gate rejects.
	var pair2 := _fresh("assign_dropped")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "chr.drop", {"member": 2}, "drop member 2")
	_trigger_encounter(j2, "dropped encounter")
	var e2 = j2.e
	_do(j2, "enc.fight", {}, "dropped fight")
	_expect_error(
		j2, "cmb.parry", {"member": 2},
		"Member is not in the expedition.", "dropped member assign",
	)
	var res2 := _do(j2, "cmb.parry", {}, "actor column maps second member", 2)
	t.eq(_ev_data(res2, 0).get("assigned", -1), 3, "actor 2 maps member 3")
	Paths.remove_tree(home2)

	# Wrestle branch gates (internal begin_set fixture from post.leave state).
	var pair3 := _fresh("assign_wrestle")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "wrestle leave")
	var begin3: Variant = j3.e.call_director(
		"encounters", "begin_set", {"foes": [1], "wrestle": true},
	)
	t.is_true(typeof(begin3) == TYPE_ARRAY, "wrestle begin_set events")
	_do(j3, "enc.fight", {}, "wrestle fight")
	_expect_error(
		j3, "cmb.feat", {"feat_id": 5},
		"No feats in the wrestling pit.", "feat blocked in wrestle", 1,
	)
	_expect_error(
		j3, "cmb.fire", {}, "Bare hands only.", "fire blocked in wrestle", 1,
	)
	# feat with no feat_id still delegates live options before the wrestle gate.
	var wrestle_menu := _do(
		j3, "cmb.feat", {}, "wrestle feat options delegation", 1,
	)
	t.eq(
		_pairs(wrestle_menu),
		[["MENU", {
			"menu_id": "perform_feats",
			"ctx": {"member": 1},
			"slots": [{
				"key": "1",
				"label": "Thermal Lancet 1 (1 MP)",
				"verb": "cmb.feat",
				"args": {"feat_id": 5},
			}],
		}]],
		"wrestle feat options menu oracle",
	)
	t.eq(j3.e.s["combat"]["assign"].has(1), false, "wrestle options does not assign")
	t.eq(j3.e.s["combat"]["redo_open"], false, "wrestle options keeps redo closed")
	Paths.remove_tree(home3)


# --- pos_mod banker-rounding edges + field static helper --------------------


func test_pos_mod_banker_round_edges_and_field() -> void:
	var pair := _fresh("posmod3")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "chr.drop", {"member": 4}, "drop 4")
	_do(j, "chr.drop", {"member": 5}, "drop 5")
	_do(j, "chr.drop", {"member": 6}, "drop 6")
	_trigger_encounter(j, "posmod encounter")
	var e = j.e
	t.eq(e.s["expedition"]["members"], [1, 2, 3], "three member party")
	_do(j, "enc.fight", {}, "posmod fight")
	for i in range(3):
		t.eq(Combat.pos_mod(e, e.s["roster"][i]), 0, "initial middle 0")

	# Assign all three (middle) then redo to keep rank changes legal.
	for actor in [1, 2, 3]:
		_do(j, "cmb.rank", {"rank": "middle"}, "middle %d" % actor, actor)
	_do(j, "cmb.redo", {}, "redo before rank cycles")
	# A: front, middle, middle -> own middle ties at -7.5 -> banker -8.
	_do(j, "cmb.rank", {"rank": "front"}, "A1 front", 1)
	_do(j, "cmb.rank", {"rank": "middle"}, "A2 middle", 2)
	_do(j, "cmb.rank", {"rank": "middle"}, "A3 middle", 3)
	t.eq(
		[
			Combat.pos_mod(e, e.s["roster"][0]),
			Combat.pos_mod(e, e.s["roster"][1]),
			Combat.pos_mod(e, e.s["roster"][2]),
		],
		[15, -8, -8],
		"front/middle/middle pos_mod ties -7.5 -> -8",
	)
	_do(j, "cmb.redo", {}, "redo A")
	# B: middle, middle, back -> +7.5 -> banker +8; back capped -15.
	_do(j, "cmb.rank", {"rank": "middle"}, "B1 middle", 1)
	_do(j, "cmb.rank", {"rank": "middle"}, "B2 middle", 2)
	_do(j, "cmb.rank", {"rank": "back"}, "B3 back", 3)
	t.eq(
		[
			Combat.pos_mod(e, e.s["roster"][0]),
			Combat.pos_mod(e, e.s["roster"][1]),
			Combat.pos_mod(e, e.s["roster"][2]),
		],
		[8, 8, -15],
		"middle/middle/back pos_mod ties +7.5 -> +8",
	)
	_do(j, "cmb.redo", {}, "redo B")
	# C: front, back, back -> front 30 caps 15; backs -15.
	_do(j, "cmb.rank", {"rank": "front"}, "C1 front", 1)
	_do(j, "cmb.rank", {"rank": "back"}, "C2 back", 2)
	_do(j, "cmb.rank", {"rank": "back"}, "C3 back", 3)
	t.eq(
		[
			Combat.pos_mod(e, e.s["roster"][0]),
			Combat.pos_mod(e, e.s["roster"][1]),
			Combat.pos_mod(e, e.s["roster"][2]),
		],
		[15, -15, -15],
		"front/back/back pos_mod caps at +/-15",
	)
	_do(j, "cmb.redo", {}, "redo C")
	_do(j, "cmb.rank", {"rank": "middle"}, "D1 middle", 1)
	_do(j, "cmb.rank", {"rank": "middle"}, "D2 middle", 2)
	_do(j, "cmb.rank", {"rank": "middle"}, "D3 middle", 3)
	for i in range(3):
		t.eq(Combat.pos_mod(e, e.s["roster"][i]), 0, "all-middle back to 0")
	Paths.remove_tree(home)

	# field(): max over matching family/side/member in {None, mid}; default 0
	# only when no field matches (negative matches are returned as Python max).
	var stub = _FieldStub.new([
		{"feat": 1, "family": "surge", "value": 10, "side": "allies", "member": 1},
		{"feat": 2, "family": "surge", "value": 25, "side": "allies", "member": 2},
		{"feat": 1, "family": "surge", "value": 15, "side": "allies", "member": null},
		{"feat": 3, "family": "dread", "value": 5, "side": "foes", "member": null},
		{"feat": 4, "family": "surge", "value": 40, "side": "foes", "member": 1},
	])
	t.eq(Combat.field(stub, "surge"), 15, "field all-allies default mid null")
	t.eq(Combat.field(stub, "surge", "allies", 1), 15, "field mid 1 includes global")
	t.eq(Combat.field(stub, "surge", "allies", 2), 25, "field mid 2 max")
	t.eq(Combat.field(stub, "surge", "allies", 3), 15, "field mid 3 global only")
	t.eq(Combat.field(stub, "dread", "foes"), 5, "field dread foes")
	t.eq(Combat.field(stub, "missing"), 0, "field no match default 0")
	var neg_stub = _FieldStub.new([
		{"family": "x", "value": -5, "side": "allies", "member": null},
	])
	t.eq(Combat.field(neg_stub, "x"), -5, "field negative max keeps value")


# --- dice_string anchoring, parse_dice sentinels, asleep --------------------


func test_dice_string_parse_and_asleep_helper() -> void:
	var pair := _fresh("dice")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	# parse_dice: Python re.match(r"(\d+)d(\d+)") anchored start, prefix only.
	t.eq(PyCompat.parse_dice("2d6junk"), [2, 6], "parse_dice ignores suffix")
	t.eq(PyCompat.parse_dice("1d10+poison"), [1, 10], "parse_dice poison")
	t.eq(PyCompat.parse_dice("junk"), ["ERR", "junk"], "parse_dice junk")
	t.eq(PyCompat.parse_dice("d6"), ["ERR", "d6"], "parse_dice missing n")
	t.eq(PyCompat.parse_dice(""), ["ERR", ""], "parse_dice empty")
	t.eq(PyCompat.parse_dice("0d6"), [0, 6], "parse_dice accepts 0d6 (T5)")

	# dice_string bridges parse_dice: non-matches return 1 without drawing.
	t.eq(Combat.dice_string(e, "2d6junk"), 5, "seed-7 2d6junk roll 5")
	t.eq(_rng_draws_since(e, 0), [["2d6", 5]], "2d6 draw logged once")
	var start: int = e.rng.log.size()
	t.eq(Combat.dice_string(e, "1d10+poison"), 7, "seed-7 1d10+poison roll 7")
	t.eq(
		_rng_draws_since(e, start), [["1d10", 7]],
		"1d10 draw logged once",
	)
	var after: int = e.rng.log.size()
	for spec in ["junk", "d6", "", "—"]:
		t.eq(Combat.dice_string(e, spec), 1, "dice_string %s -> 1" % spec)
	t.eq(e.rng.log.size(), after, "non-matching dice strings draw nothing")

	# 0d6: regex matches; Godot release rng.dice(0,6) logs 0d6 and rolls 0
	# (pinned release-inert guard, test_rng T5). Python raises ValueError only
	# for malformed content; shipped menaces never use 0dN.
	if not OS.is_debug_build():
		var pair_t5 := _fresh("dice0")
		var j5 = pair_t5[0]
		var home5: String = pair_t5[1]
		t.eq(
			Combat.dice_string(j5.e, "0d6"), 0,
			"parse_dice 0d6 -> rng.dice(0,6) release 0",
		)
		t.eq(_rng_draws_since(j5.e, 0), [["0d6", 0]], "0d6 draw row")
		Paths.remove_tree(home5)
	Paths.remove_tree(home)

	# asleep(): sleeping vital only; decrements and wakes at <= 0; no draws.
	var pair2 := _fresh("asleep")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2, "asleep")
	_do(j2, "post.leave", {}, "asleep leave")
	var begin: Variant = j2.e.call_director(
		"encounters", "begin_set",
		{"foes": [6, 6], "sleep_start": true},
	)
	t.is_true(typeof(begin) == TYPE_ARRAY, "asleep begin_set events")
	_do(j2, "enc.fight", {}, "asleep fight")
	var e2 = j2.e
	var m1: Dictionary = e2.s["roster"][0]
	var m2: Dictionary = e2.s["roster"][1]
	t.eq(m1["vital"], "sleeping", "member 1 sleeping")
	t.eq(m1["sleep_rounds"], 3, "member 1 sleep_rounds 3")
	t.eq(m2["sleep_rounds"], 4, "member 2 sleep_rounds 4")
	var log_before := PyJson.dumps(e2.rng.log)
	t.eq(Combat.asleep(e2, m1), true, "asleep true at 3")
	t.eq(m1["sleep_rounds"], 2, "sleep_rounds 3 -> 2")
	t.eq(Combat.asleep(e2, m1), true, "asleep true at 2")
	t.eq(Combat.asleep(e2, m1), true, "asleep true at 1 (wakes)")
	t.eq(m1["sleep_rounds"], 0, "sleep_rounds 1 -> 0")
	t.eq(m1["vital"], "okay", "vital okay at 0")
	t.eq(Combat.asleep(e2, m1), false, "asleep false once awake")
	t.eq(m1["sleep_rounds"], 0, "awake sleep_rounds untouched")
	t.eq(PyJson.dumps(e2.rng.log), log_before, "asleep consumes no rng")
	Paths.remove_tree(home2)


# --- start sleep_start branch + full sleeping round oracle ------------------


func test_start_sleep_start_and_round_sleeping_oracle() -> void:
	var pair := _fresh("sleep_round")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "sleep leave")
	var begin: Variant = j.e.call_director(
		"encounters", "begin_set",
		{"foes": [6, 6], "sleep_start": true},
	)
	t.is_true(typeof(begin) == TYPE_ARRAY, "sleep begin_set events")
	var e = j.e
	t.eq(e.s["combat"]["sleep_start"], true, "sleep_start armed")
	var log0: int = e.rng.log.size()
	var res := _do(j, "enc.fight", {}, "sleep fight")
	t.eq(
		_pairs(res),
		[["MENU", {"menu_id": "tactic", "ctx": {"member": 1}, "slots": []}]],
		"start returns tactic menu for first living member",
	)
	t.eq(e.s["phase"], "combat", "start sets phase combat")
	t.eq(e.s["combat"]["sleep_start"], false, "sleep_start cleared")
	t.eq(
		_rng_draws_since(e, log0),
		[["1d4", 3], ["1d4", 4], ["1d4", 4], ["1d4", 1], ["1d4", 1], ["1d4", 3]],
		"start sleeps each living member 1d4",
	)
	var expected_rounds := [3, 4, 4, 1, 1, 3]
	for i in range(6):
		var m: Dictionary = e.s["roster"][i]
		t.eq(m["vital"], "sleeping", "member %d sleeping" % (i + 1))
		t.eq(
			m["sleep_rounds"], expected_rounds[i],
			"member %d sleep_rounds" % (i + 1),
		)
	for actor in range(1, 7):
		_do(j, "cmb.parry", {}, "sleep parry %d" % actor, actor)
	t.eq(e.s["combat"]["redo_open"], true, "sleep round column ready")
	var round_log0: int = e.rng.log.size()
	res = _do(j, "menu.return", {}, "sleep round execute")
	t.eq(
		_pairs(res),
		[
			["COMBAT", {"foe": 2, "target": 6, "damage": 1}],
			["MSG", {"txt_id": "menace", "fmt": {}}],
			["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
		],
		"sleeping round oracle: auto-hit wakes target, rest wake/miss",
	)
	t.eq(e.s["phase"], "encounter", "round returns to encounter phase")
	t.eq(e.s["combat"]["round"], 2, "round incremented")
	t.eq(e.s["combat"]["assign"], {}, "assign cleared")
	t.eq(e.s["combat"]["redo_open"], false, "redo_open cleared")
	var expected_after := [
		[1, "sleeping", 10, 2],
		[2, "sleeping", 8, 3],
		[3, "sleeping", 6, 3],
		[4, "okay", 8, 0],
		[5, "okay", 6, 0],
		[6, "okay", 7, 2],
	]
	for i in range(6):
		var m2: Dictionary = e.s["roster"][i]
		t.eq(
			[m2["id"], m2["vital"], m2["hp_cur"], m2["sleep_rounds"]],
			expected_after[i],
			"post-round member %d state" % (i + 1),
		)
	var foes: Array = e.s["combat"]["foes"]
	for f in foes:
		t.eq(f["vital"], "okay", "foe vital okay")
		t.eq(f["hp_cur"], 15, "foe hp untouched")
	t.eq(
		_rng_draws_since(e, round_log0),
		[
			["pick(6)", 3], ["d100", 90], ["pick(6)", 5],
			["1d6", 1], ["d100", 8],
		],
		"sleeping round draw order oracle",
	)
	Paths.remove_tree(home)


# --- full ungeared round oracle + direct slash/thrust helpers ---------------


func test_full_round_tactics_oracle_and_direct_player_attack() -> void:
	var pair := _fresh("round")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j)
	var e = j.e
	_do(j, "enc.fight", {}, "round fight")
	_do(j, "cmb.fire", {"target_rank": 1}, "fire", 1)
	_do(j, "cmb.parry", {}, "parry", 2)
	_do(j, "cmb.aim", {"target_rank": 1}, "aim fallback", 3)
	_do(j, "cmb.aim", {"target_rank": 1}, "aim kit", 4)
	_do(j, "cmb.attack", {"target_rank": 1}, "attack", 5)
	_do(j, "cmb.slash", {"target_rank": 1}, "slash fallback", 6)
	t.eq(
		e.s["combat"]["assign"],
		{
			1: {"tactic": "fire", "target_rank": 1},
			2: {"tactic": "parry"},
			3: {"tactic": "thrust", "target_rank": 1},
			4: {"tactic": "aim", "target_rank": 1},
			5: {"tactic": "attack", "target_rank": 1},
			6: {"tactic": "attack", "target_rank": 1},
		},
		"mixed tactic assignment oracle",
	)
	t.eq(e.s["combat"]["redo_open"], true, "mixed column ready")
	var log0: int = e.rng.log.size()
	var res := _do(j, "menu.return", {}, "mixed round")
	t.eq(
		_pairs(res),
		[
			["COMBAT", {"hits": []}],
			["COMBAT", {"hits": []}],
			["COMBAT", {"hits": []}],
			["COMBAT", {"hits": []}],
			["COMBAT", {"hits": []}],
			["COMBAT", {"foe": 1, "target": 3, "damage": 7}],
			["COMBAT", {"foe": 4, "target": 1, "damage": 4}],
			["MSG", {"txt_id": "menace", "fmt": {}}],
			["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
		],
		"mixed round event stream oracle",
	)
	if res.size() >= 7:
		t.eq(
			_ev_data(res, 5).keys(), ["foe", "target", "damage"],
			"foe hit record key order",
		)
	t.eq(
		_rng_draws_since(e, log0),
		[
			["d100", 74], ["d100", 88], ["d100", 58], ["d100", 37],
			["d100", 92], ["d100", 50], ["d100", 86], ["pick(6)", 2],
			["d100", 3], ["1d8", 8], ["d100", 46], ["pick(5)", 1],
			["d100", 79], ["pick(5)", 0], ["d100", 64], ["pick(5)", 0],
			["d100", 28], ["1d8", 5], ["d100", 17], ["pick(5)", 1],
			["d100", 51], ["pick(5)", 3], ["d100", 64],
		],
		"mixed round draw order oracle",
	)
	var expected_roster := [
		[1, "okay", 6],
		[2, "okay", 8],
		[3, "dead", 0],
		[4, "okay", 8],
		[5, "okay", 6],
		[6, "okay", 8],
	]
	for i in range(6):
		var m: Dictionary = e.s["roster"][i]
		t.eq(
			[m["id"], m["vital"], m["hp_cur"]], expected_roster[i],
			"mixed round member %d" % (i + 1),
		)
	t.eq(e.s["roster"][2]["body"]["arm_r"]["sev"], "gone", "member 3 arm_r gone")
	t.eq(e.s["roster"][0]["body"]["torso"]["sev"], "broken", "member 1 torso broken")
	t.eq(e.s["combat"]["round"], 2, "mixed round round 2")
	t.eq(e.s["combat"]["assign"], {}, "mixed round assign cleared")
	for f in e.s["combat"]["foes"]:
		t.eq(f["hp_cur"], 20, "foe undamaged")
		t.eq(f["vital"], "okay", "foe vital okay")
	Paths.remove_tree(home)

	# Direct internal player_attack: slash swings chance + crit -1 damage.
	var pair2 := _fresh("slash_direct")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2, "slash")
	_do(j2, "post.leave", {}, "slash leave")
	var begin: Variant = j2.e.call_director(
		"encounters", "begin_set", {"foes": [8, 8]},
	)
	t.is_true(typeof(begin) == TYPE_ARRAY, "slash begin_set events")
	_do(j2, "enc.fight", {}, "slash fight")
	var e2 = j2.e
	var combat = Combat.new()
	var m1: Dictionary = e2.s["roster"][0]
	var log_start: int = e2.rng.log.size()
	var first: Variant = combat.player_attack(
		e2, m1, {"tactic": "slash", "target_rank": 1},
	)
	t.is_true(typeof(first) == TYPE_ARRAY, "slash first returns events")
	t.eq(
		_pairs(first),
		[["COMBAT", {"hits": []}]],
		"slash first call three misses",
	)
	t.eq(
		_rng_draws_since(e2, log_start),
		[
			["chance(50)", 0], ["d100", 45], ["d100", 77], ["d100", 64],
		],
		"slash first call draws: swing chance false + 3 misses",
	)
	var second: Variant = combat.player_attack(
		e2, m1, {"tactic": "slash", "target_rank": 1},
	)
	t.is_true(typeof(second) == TYPE_ARRAY, "slash second returns events")
	var second_hits: Array = (
		_ev_data(second, 0).get("hits", []) if typeof(second) == TYPE_ARRAY else []
	)
	t.eq(
		second_hits,
		[{"member": 1, "foe": 1, "damage": 1, "area": "arm_l"}],
		"slash hit damage 1 (crit -1) area arm_l",
	)
	if second_hits.size() > 0:
		t.eq(
			(second_hits[0] as Dictionary).keys(),
			["member", "foe", "damage", "area"],
			"hit record key order",
		)
	var foe1: Dictionary = e2.s["combat"]["foes"][0]
	t.eq(foe1["hp_cur"], 19, "slash foe hp 19")
	t.eq(foe1["vital"], "okay", "slash foe okay")
	t.eq(foe1["body"]["arm_l"]["sev"], "injured", "slash arm_l injured")
	t.eq(foe1["body"]["arm_l"]["dmg_taken"], 1, "slash arm_l dmg_taken 1")
	t.eq(
		_rng_draws_since(e2, log_start + 4),
		[
			["chance(50)", 0], ["d100", 59], ["d100", 9],
			["chance(50)", 1], ["d100", 35], ["d100", 61],
		],
		"slash second call draws: swing false, hit, crit true, area, miss",
	)
	Paths.remove_tree(home2)

	# Direct thrust: spec damage +1, crit chance false, area leg_l.
	var pair3 := _fresh("thrust_direct")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3, "thrust")
	_do(j3, "post.leave", {}, "thrust leave")
	var begin3: Variant = j3.e.call_director(
		"encounters", "begin_set", {"foes": [8, 8]},
	)
	t.is_true(typeof(begin3) == TYPE_ARRAY, "thrust begin_set events")
	_do(j3, "enc.fight", {}, "thrust fight")
	var e3 = j3.e
	var m3: Dictionary = e3.s["roster"][0]
	var log3: int = e3.rng.log.size()
	var t1: Variant = combat.player_attack(
		e3, m3, {"tactic": "thrust", "target_rank": 1},
	)
	t.eq(
		_pairs(t1), [["COMBAT", {"hits": []}]], "thrust first miss",
	)
	var t2: Variant = combat.player_attack(
		e3, m3, {"tactic": "thrust", "target_rank": 1},
	)
	t.eq(
		_ev_data(t2, 0).get("hits", []),
		[{"member": 1, "foe": 1, "damage": 4, "area": "leg_l"}],
		"thrust spec damage 4 (weapon 1 + str 2 + spec 1)",
	)
	t.eq(
		_rng_draws_since(e3, log3),
		[
			["d100", 89], ["d100", 45], ["chance(50)", 0], ["d100", 64],
		],
		"thrust direct draw order oracle",
	)
	Paths.remove_tree(home3)


# --- encounter handoffs: flee free attacks, parley, beg_mercy, aftermath ---


func test_foes_free_attacks_parley_mercy_and_aftermath_outcomes() -> void:
	# enc.flee seed 7 draws chance(50)=0 -> foes_free_attacks then start.
	var pair := _fresh("flee_free")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j)
	var e = j.e
	var log0: int = e.rng.log.size()
	var res := _do(j, "enc.flee", {}, "flee failure")
	t.eq(
		_pairs(res),
		[
			["COMBAT", {"foe": 4, "target": 3, "damage": 7}],
			["MENU", {"menu_id": "tactic", "ctx": {"member": 1}, "slots": []}],
		],
		"flee failure free attacks + start menu",
	)
	t.eq(e.s["phase"], "combat", "flee failure enters combat")
	t.eq(e.s["combat"]["round"], 1, "free attacks do not advance round")
	t.eq(e.s["combat"]["assign"], {}, "combat assign empty")
	t.eq(e.s["roster"][2]["vital"], "dead", "member 3 killed by free attacks")
	t.eq(e.s["roster"][2]["hp_cur"], 0, "member 3 hp 0")
	t.eq(
		_rng_draws_since(e, log0),
		[
			["chance(50)", 0], ["pick(6)", 5], ["d100", 58],
			["pick(6)", 2], ["d100", 92], ["pick(6)", 3], ["d100", 86],
			["pick(6)", 2], ["d100", 3], ["1d8", 8], ["d100", 46],
			["pick(5)", 1], ["d100", 79], ["pick(5)", 0], ["d100", 64],
		],
		"flee failure draw order oracle",
	)
	Paths.remove_tree(home)

	# enc.parley at disp S draws chance(0) then fails into combat.start.
	var pair2 := _fresh("parley")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2, "parley")
	_trigger_encounter(j2, "parley encounter")
	var e2 = j2.e
	var log2: int = e2.rng.log.size()
	res = _do(j2, "enc.parley", {}, "parley fail")
	t.eq(
		_pairs(res),
		[["MENU", {"menu_id": "tactic", "ctx": {"member": 1}, "slots": []}]],
		"parley failure starts combat",
	)
	t.eq(e2.s["phase"], "combat", "parley failure phase combat")
	t.eq(_rng_draws_since(e2, log2), [["chance(0)", 0]], "parley draw")
	Paths.remove_tree(home2)

	# enc.beg_mercy (weaker party -> mercy_weak 60) draws chance(60) then start.
	var pair3 := _fresh("mercy")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3, "mercy")
	_trigger_encounter(j3, "mercy encounter")
	var e3 = j3.e
	var log3: int = e3.rng.log.size()
	res = _do(j3, "enc.beg_mercy", {}, "mercy fail")
	t.eq(
		_pairs(res),
		[["MENU", {"menu_id": "tactic", "ctx": {"member": 1}, "slots": []}]],
		"beg_mercy failure starts combat",
	)
	t.eq(e3.s["phase"], "combat", "beg_mercy failure phase combat")
	t.eq(_rng_draws_since(e3, log3), [["chance(60)", 0]], "mercy draw")
	Paths.remove_tree(home3)

	# aftermath non-victory outcomes clear combat and return phase menu.
	for kind in ["avoided", "mercy", "fled"]:
		var pair4 := _fresh("after_" + str(kind))
		var j4 = pair4[0]
		var home4: String = pair4[1]
		_muster(j4, "after " + str(kind))
		_do(j4, "post.leave", {}, "after leave " + str(kind))
		var begin4: Variant = j4.e.call_director(
			"encounters", "begin_set", {"foes": [1]},
		)
		t.is_true(typeof(begin4) == TYPE_ARRAY, "after begin_set " + str(kind))
		var log4: int = j4.e.rng.log.size()
		var out: Variant = j4.e.call_director(
			"combat", "aftermath", {"kind": kind},
		)
		t.is_true(typeof(out) == TYPE_ARRAY, "aftermath %s events" % kind)
		if typeof(out) == TYPE_ARRAY:
			t.eq(
				_pairs(out),
				[
					["COMBAT", {"outcome": kind}],
					["MENU", {"menu_id": "trail", "ctx": {}, "slots": []}],
				],
				"aftermath %s event oracle" % kind,
			)
		t.eq(j4.e.s["phase"], "trail", "aftermath %s phase trail" % kind)
		t.is_null(j4.e.s["combat"], "aftermath %s clears combat" % kind)
		t.eq(j4.e.rng.log.size(), log4, "aftermath %s draws none" % kind)
		Paths.remove_tree(home4)


# --- victory, treasure give, return to post, infirmary ----------------------


func test_victory_treasure_found_item_return_and_infirmary() -> void:
	var pair := _fresh("victory")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "victory leave")
	var begin: Variant = j.e.call_director(
		"encounters", "begin_set", {"foes": [8, 8]},
	)
	t.is_true(typeof(begin) == TYPE_ARRAY, "victory begin_set events")
	var e = j.e
	_do(j, "enc.fight", {}, "victory fight")
	# Oracle-locked all-attack sequence: member 5 dies round 2, member 3
	# round 3; victory + treasure t2 give shield_6 on round 5.
	var round_actors := [
		[1, 2, 3, 4, 5, 6],
		[1, 2, 3, 4, 5, 6],
		[1, 2, 3, 4, 6],
		[1, 2, 4, 6],
		[1, 2, 4, 6],
	]
	var res: Array = []
	for r in range(round_actors.size()):
		if r > 0:
			_do(j, "enc.fight", {}, "victory round %d fight" % (r + 1))
		for actor in round_actors[r]:
			res = _do(
				j, "cmb.attack", {"target_rank": 1},
				"victory round %d actor %d" % [r + 1, actor], actor,
			)
		res = _do(j, "menu.return", {}, "victory round %d execute" % (r + 1))
		if r == 0:
			t.eq(
				_pairs(res),
				[
					["COMBAT", {"hits": [{"member": 1, "foe": 1, "damage": 3, "area": "leg_l"}]}],
					["COMBAT", {"hits": []}],
					["COMBAT", {"hits": []}],
					["COMBAT", {"hits": [{"member": 4, "foe": 1, "damage": 3, "area": "torso"}]}],
					["COMBAT", {"hits": [{"member": 5, "foe": 1, "damage": 3, "area": "leg_l"}]}],
					["COMBAT", {"hits": [{"member": 6, "foe": 1, "damage": 3, "area": "torso"}]}],
					["MSG", {"txt_id": "menace", "fmt": {}}],
					["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
				],
				"victory round 1 event oracle",
			)
		if r < round_actors.size() - 1:
			t.eq(e.s["phase"], "encounter", "round %d back in encounter" % (r + 1))
	t.eq(
		_pairs(res),
		[
			["COMBAT", {"hits": [
				{"member": 1, "foe": 2, "damage": 3, "area": "leg_l"},
				{"member": 1, "foe": 2, "damage": 3, "area": "arm_l"},
			]}],
			["COMBAT", {"hits": []}],
			["COMBAT", {"hits": []}],
			["COMBAT", {"hits": []}],
			["STATE", {"found": "shield_6"}],
			["COMBAT", {"outcome": "victory"}],
			["MENU", {"menu_id": "trail", "ctx": {}, "slots": []}],
		],
		"victory round 5 aftermath oracle",
	)
	if res.size() >= 5:
		t.eq(
			_ev_data(res, 4).keys(), ["found"], "treasure give STATE key order",
		)
	t.eq(e.s["phase"], "trail", "victory phase trail")
	t.is_null(e.s["combat"], "victory clears combat")
	t.eq(e.s["menu_id"], "trail", "victory menu_id trail")
	t.eq(e.s["expedition"]["leg_xp"], 80, "leg_xp 2 ape-men xp 40")
	t.eq(e.s["expedition"]["leg_dollars"], 56, "leg_dollars 56")
	t.eq(e.s["expedition"]["treasury"], 56, "treasury credited 56")
	t.eq(
		e.s["expedition"]["found_items"],
		[{"item_id": "shield_6", "skin": null, "bound": false}],
		"found_items shield_6 instance",
	)
	t.eq(e.s["quest_score"], 0, "quest_score recalculated 0")
	t.eq(e.s["flags"], {}, "flags untouched by treasure")
	var expected_roster := [
		[1, "okay", 10],
		[2, "okay", 5],
		[3, "dead", 0],
		[4, "okay", 8],
		[5, "dead", 0],
		[6, "okay", 8],
	]
	for i in range(6):
		var m: Dictionary = e.s["roster"][i]
		t.eq(
			[m["id"], m["vital"], m["hp_cur"]], expected_roster[i],
			"victory member %d state" % (i + 1),
		)

	# Return to post: N then S onto Terminus; divide_xp splits leg_xp across
	# the four living members (80 // 4 == 20) and resets leg accumulators.
	var n_res := _do(j, "trail.move", {"dir": "N"}, "victory move N")
	t.eq(e.s["world"]["pos"], [37, 23], "move N pos")
	t.eq(
		_pairs(n_res), [["MAP", {"cells": [[37, 23]]}]],
		"move N only MAP",
	)
	var arrival := _do(j, "trail.move", {"dir": "S"}, "victory arrival")
	t.eq(e.s["phase"], "post", "arrival phase post")
	t.eq(e.s["world"]["pos"], [37, 24], "arrival pos")
	t.eq(arrival.size(), 4, "arrival MAP+STATE+SAVE+MENU")
	t.eq(_ev(arrival, 0).get("kind", ""), "MAP", "arrival MAP")
	t.eq(_ev_data(arrival, 1), {"xp_share": 20}, "xp share 20 across 4 living")
	t.eq(_ev(arrival, 2).get("kind", ""), "SAVE_WRITTEN", "arrival autosave")
	t.eq(
		_ev_data(arrival, 3).get("menu_id", ""), "post", "arrival post menu",
	)
	t.eq(e.s["expedition"]["leg_xp"], 0, "leg_xp reset on arrival")
	t.eq(e.s["expedition"]["leg_dollars"], 0, "leg_dollars reset on arrival")
	t.eq(e.s["expedition"]["leg_items"], 0, "leg_items reset on arrival")
	t.eq(e.s["expedition"]["time_out_days"], 0, "time_out_days reset")
	t.eq(e.s["expedition"]["treasury"], 56, "treasury kept 56")
	t.eq(e.s["clock_days"], 2, "two trail days before infirmary")
	var expected_xp := [20, 20, 0, 20, 0, 20]
	for i in range(6):
		t.eq(e.s["roster"][i]["xp"], expected_xp[i], "xp member %d" % (i + 1))

	# Infirmary heals living members and advances rest_days 7.
	var rest := _do(j, "post.infirmary", {}, "victory infirmary")
	t.eq(_pairs(rest), [["STATE", {"rested": true}]], "infirmary event")
	t.eq(e.s["clock_days"], 9, "infirmary advances 7 days")
	t.eq(e.s["roster"][1]["hp_cur"], 8, "member 2 healed to 8")
	t.eq(e.s["roster"][0]["hp_cur"], 10, "member 1 stays full")
	t.eq(e.s["roster"][2]["vital"], "dead", "member 3 stays dead")
	t.eq(e.s["roster"][2]["hp_cur"], 0, "dead hp untouched")
	Paths.remove_tree(home)


# --- defeat -> tribunal judge; live cast round; on_win non-empty lock -------


func test_defeat_tribunal_and_delegation_contracts() -> void:
	# Fixed all-parry sequence: party dies on round 6; aftermath "defeat"
	# delegates tribunal.judge (live since T26) and the fatal round resolves
	# as a post-phase judge with mixed returned/hollowed outcomes.
	var pair := _fresh("defeat")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j, "defeat encounter")
	var e = j.e
	var round_actors := [
		[1, 2, 3, 4, 5, 6],
		[1, 2, 3, 4, 5, 6],
		[1, 2, 4, 5, 6],
		[1, 4, 5, 6],
		[1, 4, 5, 6],
		[1, 5],
	]
	var fatal: Array = []
	for r in range(round_actors.size()):
		_do(j, "enc.fight", {}, "defeat round %d fight" % (r + 1))
		for actor in round_actors[r]:
			_do(
				j, "cmb.parry", {},
				"defeat round %d parry %d" % [r + 1, actor], actor,
			)
		if r < round_actors.size() - 1:
			var res := _do(
				j, "menu.return", {}, "defeat round %d execute" % (r + 1),
			)
			t.eq(e.s["phase"], "encounter", "non-fatal round phase encounter")
			t.eq(_ev_data(res, res.size() - 1).get("menu_id", ""), "encounter", "encounter menu")
		else:
			fatal = _do(
				j, "menu.return", {}, "defeat tribunal judge delegation"
			)
	t.eq(
		fatal.size(), 10,
		"fatal round COMBAT x3 + six judge MSGs + autosave"
	)
	t.eq(
		_pairs(fatal).slice(0, 9),
		[
			["COMBAT", {"foe": 1, "target": 5, "damage": 3}],
			["COMBAT", {"foe": 3, "target": 1, "damage": 6}],
			["COMBAT", {"foe": 5, "target": 5, "damage": 1}],
			["MSG", {"txt_id": "hollowed", "fmt": {"member": 1}}],
			["MSG", {"txt_id": "returned", "fmt": {"member": 2}}],
			["MSG", {"txt_id": "hollowed", "fmt": {"member": 3}}],
			["MSG", {"txt_id": "returned", "fmt": {"member": 4}}],
			["MSG", {"txt_id": "hollowed", "fmt": {"member": 5}}],
			["MSG", {"txt_id": "hollowed", "fmt": {"member": 6}}],
		],
		"fatal defeat events oracle"
	)
	t.eq(_ev(fatal, 9).get("kind", ""), "SAVE_WRITTEN", "defeat autosave last")
	t.eq(
		_ev_data(fatal, 9).get("path", ""),
		home.path_join("saves").path_join("slot0.json"),
		"defeat autosave slot0 path"
	)
	t.eq(e.s["phase"], "post", "defeat returns to post")
	t.is_null(e.s["combat"], "defeat clears combat")
	t.is_null(e.s["script_ctx"], "defeat clears script_ctx")
	t.eq(e.s["world"]["map_id"], "province", "defeat returns to province")
	t.eq(e.s["world"]["pos"], [37, 24], "defeat returns to post 1")
	t.eq(e.s["expedition"]["treasury"], 0, "defeat zeros treasury")
	t.eq(e.s["tick"], 66, "fatal dispatch tick 66")
	t.eq(
		_living_actors(e), [1, 2, 3, 4, 5, 6],
		"judge restores all mustered members non-dead"
	)
	for row in [[0, 231], [2, 126], [4, 142], [5, 152]]:
		var hm: Dictionary = e.s["roster"][row[0]]
		var mid: int = row[0] + 1
		t.eq(hm["vital"], "hollowed", "defeat member %d hollowed" % mid)
		t.eq(hm["frozen"], true, "defeat member %d frozen" % mid)
		t.eq(hm["level"], 20, "defeat member %d level cap" % mid)
		t.eq(hm["hp_max"], row[1], "defeat member %d hp_max" % mid)
		t.eq(hm["hp_cur"], row[1], "defeat member %d hp_cur" % mid)
	for row in [[1, 4, 16], [3, 4, 10]]:
		var rm: Dictionary = e.s["roster"][row[0]]
		var mid: int = row[0] + 1
		t.eq(rm["vital"], "okay", "defeat member %d returned" % mid)
		t.eq(rm["hp_cur"], row[1], "defeat member %d hp_cur" % mid)
		t.eq(rm["attrs"]["con"], row[2], "defeat member %d con" % mid)
	Paths.remove_tree(home)

	# Non-empty on_win delegates scripts.execute (T24 live) after clearing
	# combat; direct internal handler call (no production set carries on_win).
	var pair2 := _fresh("on_win")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2, "on_win")
	_do(j2, "post.leave", {}, "on_win leave")
	var begin2: Variant = j2.e.call_director(
		"encounters", "begin_set",
		{"foes": [1], "on_win": [{"verb": "set_flag", "name": "x"}]},
	)
	t.is_true(typeof(begin2) == TYPE_ARRAY, "on_win begin_set events")
	var out2: Variant = j2.e.call_director(
		"combat", "aftermath", {"kind": "victory"},
	)
	t.is_true(typeof(out2) == TYPE_ARRAY, "on_win scripts executes live")
	if typeof(out2) == TYPE_ARRAY:
		t.eq((out2 as Array).size(), 2, "on_win victory emits COMBAT + MENU")
		t.eq(_ev(out2, 0).get("kind", ""), "COMBAT", "on_win victory COMBAT first")
		t.eq(_ev_data(out2, 0).get("outcome", ""), "victory", "on_win victory outcome")
		t.eq(_ev_data(out2, 1).get("menu_id", ""), "trail", "on_win victory trail menu")
	t.is_null(j2.e.s["combat"], "on_win clears combat before scripts")
	t.eq(j2.e.s["phase"], "trail", "on_win phase trail before scripts")
	t.eq(j2.e.s["flags"].get("x", false), true, "on_win set_flag executed")
	Paths.remove_tree(home2)

	# Caster encounters reach counter_passive via foe_attack; live since T22.
	# Seed-7 round 1 draws pick target 6, chance(50)=1, chance(0)=0, pick
	# feat 27, 1d4=4: member 6 sleeps, the cast budget decrements, and the
	# round rolls to encounter.
	var pair3 := _fresh("cast_round")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3, "cast")
	_do(j3, "post.leave", {}, "cast leave")
	var begin3: Variant = j3.e.call_director(
		"encounters", "begin_set", {"foes": [27]},
	)
	t.is_true(typeof(begin3) == TYPE_ARRAY, "cast begin_set events")
	var e3 = j3.e
	t.eq(e3.s["phase"], "encounter", "cast encounter phase")
	t.eq(e3.s["combat"]["foes"][0]["casts_left"], 2, "renegade casts_left 2")
	_do(j3, "enc.fight", {}, "cast fight")
	for actor in range(1, 7):
		_do(j3, "cmb.parry", {}, "cast parry %d" % actor, actor)
	var cast_log0: int = e3.rng.log.size()
	var cast_res := _do(j3, "menu.return", {}, "cast round execute")
	t.eq(
		_pairs(cast_res),
		[
			["COMBAT", {"cast": 27, "foe": 1, "target": 6}],
			["MSG", {"txt_id": "menace", "fmt": {}}],
			["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
		],
		"cast round events oracle",
	)
	t.eq(
		_rng_draws_since(e3, cast_log0),
		[
			["pick(6)", 5], ["chance(50)", 1],
			["chance(0)", 0], ["pick(2)", 1], ["1d4", 4],
		],
		"cast round draw order oracle",
	)
	t.eq(e3.s["phase"], "encounter", "cast round phase encounter")
	t.eq(e3.s["combat"]["round"], 2, "cast round round 2")
	t.eq(e3.s["combat"]["foes"][0]["casts_left"], 1, "cast budget decremented")
	t.eq(e3.s["combat"]["foes"][0]["hp_cur"], 24, "renegade caster hp unchanged")
	t.eq(e3.s["combat"]["assign"], {}, "cast round clears assign")
	t.eq(e3.s["combat"]["redo_open"], false, "cast round clears redo_open")
	t.eq(e3.s["combat"]["fields"], [], "cast round fields empty (slow not drawn)")
	t.eq(
		[e3.s["roster"][5]["vital"], e3.s["roster"][5]["sleep_rounds"]],
		["sleeping", 4], "member 6 slept 4 rounds",
	)
	for i in [0, 1, 2, 3, 4]:
		t.eq(e3.s["roster"][i]["vital"], "okay", "member %d stays okay" % (i + 1))
	Paths.remove_tree(home3)

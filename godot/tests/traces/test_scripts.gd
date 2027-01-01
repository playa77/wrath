# Version: 0.2.0 | 2026-12-31
## Scripts director tests (Task 24): port of src/cradle/engine/scripts.py —
## gates, run_square, prompt/choose, execute DSL, special scenes, climax —
## plus the quests contracts scripts drives (filmon_consult/update_score/
## add_infamy/infamy_tier/end_game; live since T25). All expectations are
## Python-oracle verified (seed 7) and match tests/traces/test_sites_and_encounters.py.
##
## All state changes use production commands (Doc 2 §12a) except documented
## internal-handler setup matching the Task 20/23 precedent:
## - sites.enter via e.call_director("sites", "enter", {"site": ...}) to reach
##   sites whose trail route crosses random encounters/other scripted systems
##   (site02/03/04/05/06/07/09/10) without obscuring the script contract.
## - scripts.run_square / scripts.execute / scripts.prompt / scripts.climax /
##   scripts.broth via e.call_director to invoke specific content rows and DSL
##   payloads directly; resulting menus are then settled through production
##   site.choose / menu.choose / menu.return dispatch.
##
## Runtime-locked / unreachable branches (implemented exactly, no production
## path before later tasks):
## - damage/trigger wiping the party delegates tribunal.judge (live since
##   T26: returned/hollowed MSGs + autosave).
## - site04 sweet-phial scent branch: sweet_phial is a valuable found in
##   site04, and no production command moves found_item pool entries into a
##   member kit for use_item during site phase; the branch is implemented
##   exactly from scripts.py but unreachable through shipped verbs.
## - cross-site transport branch (target starting "site") is exercised
##   directly because no shipped script row transports to another site.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const Support := preload("res://sim/support.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t24-%s-%d-%d" % [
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


func _do(j, verb: String, args: Dictionary = {}, note: String = "", actor = null) -> Array:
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


func _enter_site01(j, note: String = "site01") -> Array:
	_muster(j, note)
	_do(j, "post.leave", {}, note + " post.leave")
	for i in 9:
		var dir: String = "SSSSSSWWW"[i]
		_do(j, "trail.move", {"dir": dir}, note + " trail " + str(i + 1))
	return _do(j, "menu.choose", {"option_key": "Y"}, note + " enter")


func _direct_enter(j, site: String, note: String = "direct enter") -> Array:
	var res: Variant = j.e.call_director("sites", "enter", {"site": site})
	t.is_true(typeof(res) == TYPE_ARRAY, note + " " + site + " returns events")
	return res if typeof(res) == TYPE_ARRAY else []


func _rsq(j, site: String, x, y, note: String = "run_square") -> Array:
	var res: Variant = j.e.call_director(
		"scripts", "run_square", {"site": site, "x": x, "y": y}
	)
	t.is_true(typeof(res) == TYPE_ARRAY, note + " " + site + " returns events")
	return res if typeof(res) == TYPE_ARRAY else []


func _exec(j, actions: Array, note: String = "execute") -> Array:
	var res: Variant = j.e.call_director("scripts", "execute", {"actions": actions})
	t.is_true(typeof(res) == TYPE_ARRAY, note + " returns events")
	return res if typeof(res) == TYPE_ARRAY else []


func _choose(j, n: int, note: String = "choose") -> Array:
	return _do(j, "site.choose", {"option_index": n}, note)


func _is_err(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _err_reason(v: Variant) -> String:
	if typeof(v) != TYPE_DICTIONARY:
		return ""
	return str((v as Dictionary).get("reason", ""))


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


func _last_data(res: Array) -> Dictionary:
	if res.is_empty():
		return {}
	return _ev_data(res, res.size() - 1)


func _msgs(res: Array) -> Array:
	var out: Array = []
	for ev in res:
		if typeof(ev) == TYPE_DICTIONARY and ev.get("kind", "") == "MSG":
			out.append(ev["data"].get("txt_id", ""))
	return out


func _menu_ids(res: Array) -> Array:
	var out: Array = []
	for ev in res:
		if typeof(ev) == TYPE_DICTIONARY and ev.get("kind", "") == "MENU":
			out.append(ev["data"].get("menu_id", ""))
	return out


func _menu_to(res: Array, menu_id: String) -> Dictionary:
	for ev in res:
		if (
			typeof(ev) == TYPE_DICTIONARY
			and ev.get("kind", "") == "MENU"
			and _ev_data([ev], 0).get("menu_id", "") == menu_id
		):
			return ev["data"]
	return {}


func _labels(options: Array) -> Array:
	var out: Array = []
	for o in options:
		out.append(o.get("label", null))
	return out


func _menace_ids(foes: Array) -> Array:
	var out: Array = []
	for fo in foes:
		out.append(fo.get("menace_id", null))
	return out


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


func _site_move_flee(j, dir: String, note: String = "site move") -> Array:
	var res := _do(j, "site.move", {"dir": dir}, note)
	if j.e.s["phase"] == "encounter":
		var flee := _do(j, "enc.flee", {}, note + " flee")
		t.eq(_ev_data(flee, 0).get("outcome", ""), "fled", note + " flee outcome")
		t.eq(j.e.s["phase"], "site", note + " after flee phase site")
	return res


# --- 1. execute DSL actions, quests slice, errors -------------------------


func test_execute_dsl_actions_and_error_records() -> void:
	var pair := _fresh("dsl")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave")
	var e = j.e
	_direct_enter(j, "site01")
	t.eq(e.s["quest_score"], 0, "fresh quest_score 0")

	# msg + journal_hint emit literals; set_flag default True and update_score.
	var res := _exec(j, [
		{"verb": "msg", "text": "hello world"},
		{"verb": "journal_hint", "text": "hint"},
		{"verb": "set_flag", "name": "shrine_boon"},
		{"verb": "set_flag", "name": "off_flag", "value": false},
	], "literals and set_flag")
	t.eq(_msgs(res), ["hello world", "hint"], "msg + journal_hint txt ids")
	t.eq(_ev_data(res, 0), {"txt_id": "hello world", "fmt": {}}, "MSG data shape")
	t.eq(e.s["flags"]["shrine_boon"], true, "set_flag defaults true")
	t.eq(e.s["flags"]["off_flag"], false, "set_flag false value")
	t.eq(e.s["quest_score"], 1, "set_flag updates score 2*100//112")
	var res2 := _exec(j, [{"verb": "set_flag", "name": "shrine_boon", "value": false}])
	t.eq(res2, [], "set_flag false returns no events")
	t.eq(e.s["quest_score"], 0, "score falls back to 0")

	# mp_zero zeroes every party member.
	for m in e.s["roster"]:
		t.is_true(int(m["mp_cur"]) > 0, "starter mp > 0")
	t.eq(_exec(j, [{"verb": "mp_zero"}]), [], "mp_zero returns []")
	for m in e.s["roster"]:
		t.eq(m["mp_cur"], 0, "mp_zero member " + str(m["id"]))

	# award_xp adds to living party.
	t.eq(_exec(j, [{"verb": "award_xp", "amount": 105}]), [], "award_xp returns []")
	for m in e.s["roster"]:
		t.eq(m["xp"], 105, "award_xp member " + str(m["id"]))

	# award_con caps each member at their strain cap.
	t.eq(_exec(j, [{"verb": "award_con", "amount": 100}]), [], "award_con returns []")
	for m in e.s["roster"]:
		var strain_row: Dictionary = e.lookup("strains", m["strain"])
		t.eq(m["attrs"]["con"], strain_row["caps"]["con"], "award_con cap " + str(m["id"]))

	# give_item valuable + take_item removes it from found_items.
	var g1 := _exec(j, [{"verb": "give_item", "id": "diamond"}])
	t.eq(g1, [{"kind": "STATE", "tick": 0, "data": {"found": "diamond"}}], "give diamond")
	t.is_true(Support.held(e, "diamond"), "diamond held after give")
	t.eq(_exec(j, [{"verb": "take_item", "id": "diamond"}]), [], "take_item no events")
	t.is_true(not Support.held(e, "diamond"), "diamond removed")
	t.eq(_exec(j, [{"verb": "take_item", "id": "not_there"}]), [], "take missing is no-op")

	# give_item treasure delegates to combat.treasure (T21 contract).
	var draws: int = e.rng.log.size()
	var tr := _exec(j, [{"verb": "give_item", "treasure": "t4"}])
	t.eq(tr, [], "treasure give with chance miss returns []")
	t.eq(
		_rng_draws_since(e, draws),
		[["1d401", 356], ["chance(25)", 0]], "treasure t4 draws"
	)
	t.eq(e.s["expedition"]["treasury"], 455, "treasure t4 dollars")
	t.eq(e.s["expedition"]["leg_dollars"], 455, "leg_dollars 455")

	# give_item bound unique places in party kit; take_item removes from kit.
	var g2 := _exec(j, [{"verb": "give_item", "id": "crystal_resonator"}])
	t.eq(g2, [{"kind": "STATE", "tick": 0, "data": {"found": "crystal_resonator"}}], "give resonator")
	t.is_true(Support.held(e, "crystal_resonator"), "resonator held")
	t.eq(e.s["flags"].get("resonator_held", false), true, "resonator_held flag")
	t.eq(_exec(j, [{"verb": "take_item", "id": "crystal_resonator"}]), [], "take resonator")
	t.is_true(not Support.held(e, "crystal_resonator"), "resonator removed from kit")
	t.eq(e.s["flags"].get("resonator_held", false), true, "resonator flag stays")

	# transport same map updates pos and emits one wrapped MAP event.
	var t1 := _exec(j, [{"verb": "transport", "map_id": "site01", "pos": [17, 13]}])
	t.eq(t1, [{"kind": "MAP", "tick": 0, "data": {"cells": [[17, 13]]}}], "same-map transport MAP")
	t.eq(e.s["world"]["pos"], [17, 13], "same-map transport pos")
	t.eq(e.s["world"]["map_id"], "site01", "same-map transport map kept")
	t.eq(e.s["phase"], "site", "same-map transport phase kept")

	# transport to non-site map switches to trail and clears script_ctx.
	var t2 := _exec(j, [{"verb": "transport", "map_id": "deeps", "pos": [15, 7]}])
	t.eq(t2, [{"kind": "MAP", "tick": 0, "data": {"cells": [[15, 7]]}}], "deeps transport MAP")
	t.eq(e.s["world"]["map_id"], "deeps", "deeps transport map")
	t.eq(e.s["world"]["pos"], [15, 7], "deeps transport pos")
	t.eq(e.s["phase"], "trail", "deeps transport phase trail")
	t.is_null(e.s.get("script_ctx", "missing"), "deeps transport clears script_ctx")

	# transport to site target delegates sites.enter(saved) then overrides pos.
	var t3 := _exec(j, [{"verb": "transport", "map_id": "site10", "pos": [15, 12]}])
	t.eq(e.s["world"]["map_id"], "site10", "site transport map")
	t.eq(e.s["world"]["pos"], [15, 12], "site transport pos override")
	t.eq(e.s["phase"], "site", "site transport phase")
	t.eq(t3.size(), 3, "site transport: enter MAP, MENU, transport MAP")
	t.eq(_ev(t3, 1).get("kind", ""), "MENU", "site transport enter menu")
	t.eq(_ev_data(t3, 2), {"cells": [[15, 12]]}, "site transport final MAP data")

	# DSL infamy + quests infamy_tier slice thresholds 0/1/3.
	t.eq(e.call_director("quests", "infamy_tier", {}), 0, "tier 0")
	t.eq(_exec(j, [{"verb": "infamy", "amount": 1}]), [], "infamy 1")
	t.eq(e.call_director("quests", "infamy_tier", {}), 1, "tier 1 at infamy 1")
	t.eq(_exec(j, [{"verb": "infamy", "amount": 2}]), [], "infamy +2")
	t.eq(e.s["expedition"]["infamy"], 3, "infamy 3")
	t.eq(e.call_director("quests", "infamy_tier", {}), 3, "tier 3 at infamy 3")
	t.eq(e.call_director("quests", "add_infamy", {"amount": 0}), [], "quests.add_infamy []")
	t.eq(e.s["expedition"]["infamy"], 3, "add_infamy 0 keeps 3")

	# Unknown action: ValueError("Unknown script action ...") -> bad_args record.
	var unknown: Variant = j.e.call_director(
		"scripts", "execute", {"actions": [{"verb": "bogus"}]}
	)
	t.is_true(_is_err(unknown), "unknown action error record")
	t.eq(_err_reason(unknown), "Invalid command arguments. Unknown script action bogus", "unknown action reason")
	# Missing action args.
	var missing: Variant = j.e.call_director("scripts", "execute", {})
	t.is_true(_is_err(missing), "execute missing args error")
	t.eq(
		_err_reason(missing),
		"Invalid command arguments. execute() missing 1 required positional argument: 'actions'",
		"execute missing args reason"
	)
	# ending is live since T25: good ending gives 6 weapons + DLG-086 + ENDING.
	var ending: Variant = j.e.call_director(
		"scripts", "execute", {"actions": [{"verb": "ending", "kind": "good"}]}
	)
	t.is_true(typeof(ending) == TYPE_ARRAY, "ending returns events")
	if typeof(ending) == TYPE_ARRAY:
		t.eq(ending.size(), 8, "ending event count")
		t.eq(_msgs(ending), ["DLG-086"], "ending DLG-086")
		t.eq(_ev(ending, 7).get("kind", ""), "ENDING", "ending final ENDING")
		t.eq(_ev_data(ending, 7).get("kind", ""), "good", "ending kind good")
	t.eq(e.s["flags"].get("ending_good", false), true, "ending_good flag")
	t.eq(e.s["quest_score"], 21, "ending score 21")
	Paths.remove_tree(home)


# --- 1b. site.choose rejects option_key; menu.choose still converts ---------


func test_site_choose_rejects_option_key_regression() -> void:
	var pair := _fresh("option_key_gate")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave option key")
	var e = j.e
	_direct_enter(j, "site01")
	_rsq(j, "site01", 15, 15, "open shrine prompt")
	t.eq(e.s["script_ctx"]["id"], "shrine", "shrine ctx open")
	var missing_reason := (
		"Invalid command arguments. choose() missing 1 required positional argument: 'option_index'"
	)
	for args in [
		{"option_key": 1}, {"option_key": "1"}, {"option_key": "abc"},
		{"option_key": null}, {"option_key": []},
	]:
		_expect_error(
			j, "site.choose", args, missing_reason,
			"site.choose rejects " + str(args)
		)
		t.eq(e.s["script_ctx"]["id"], "shrine", "rollback keeps shrine ctx")
	# menu.choose option_key conversion path still works and executes inspect.
	var inspected := _do(
		j, "menu.choose", {"option_key": "1"}, "menu.choose conversion"
	)
	t.eq(
		_msgs(inspected),
		["runtime_an_elder_shrine_intellect_waits_within_the_stone"],
		"menu.choose string 1 executes inspect"
	)
	t.eq(_menu_ids(inspected), ["shrine"], "menu.choose re-prompts shrine")
	t.eq(e.s["script_ctx"]["id"], "shrine", "menu.choose ctx stays shrine")
	Paths.remove_tree(home)


# --- 2. damage / heal / dice / wipe tribunal judge -------------------------


func test_damage_heal_dice_wipe_and_tribunal() -> void:
	var pair := _fresh("damage")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave")
	var e = j.e
	_direct_enter(j, "site01")
	var hp_before: Array = []
	for m in e.s["roster"]:
		hp_before.append(m["hp_cur"])
	var draws: int = e.rng.log.size()
	t.eq(_exec(j, [{"verb": "damage", "dice": [1, 4]}]), [], "damage dice returns []")
	var since := _rng_draws_since(e, draws)
	t.eq(since.size(), 6, "damage draws once per living member")
	for i in since.size():
		t.eq(since[i][0], "1d4", "damage draw dist " + str(i))
		t.eq(
			int(_member(e, i + 1)["hp_cur"]),
			maxi(0, int(hp_before[i]) - int(since[i][1])),
			"member %d hp after dice" % (i + 1)
		)
	# heal action heals every living member by amount (tier 1 body cure).
	var hp_mid: Array = []
	for m in e.s["roster"]:
		hp_mid.append(int(m["hp_cur"]))
	t.eq(_exec(j, [{"verb": "damage", "heal": 2}]), [], "heal returns []")
	for m in e.s["roster"]:
		t.eq(
			int(m["hp_cur"]),
			mini(int(m["hp_max"]), int(hp_mid[int(m["id"]) - 1]) + 2),
			"heal member " + str(m["id"])
		)
	# area damage marks torso damaged; amount form uses dice [0, amount].
	var hp_area: Array = []
	for m in e.s["roster"]:
		hp_area.append(int(m["hp_cur"]))
	t.eq(
		_exec(j, [{"verb": "damage", "amount": 2, "area": "torso"}]),
		[], "area damage returns []"
	)
	var m1 := _member(e, 1)
	t.eq(m1["body"]["torso"]["dmg_taken"], 2, "member1 torso dmg")
	t.eq(m1["body"]["torso"]["sev"], "injured", "member1 torso injured")
	for mid in range(2, 7):
		var mm := _member(e, mid)
		t.eq(mm["body"]["torso"]["dmg_taken"], 2, "member %d torso dmg" % mid)
		t.eq(mm["body"]["torso"]["sev"], "broken", "member %d torso broken" % mid)
		t.eq(
			int(mm["hp_cur"]),
			maxi(0, int(hp_area[mid - 1]) - 2),
			"member %d hp after area" % mid
		)
	Paths.remove_tree(home)

	# Wipe: damage kills all living; judge (live since T26) judges every
	# mustered member in roster order and autosaves at post 1.
	var pair2 := _fresh("wipe")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave wipe")
	var e2 = j2.e
	_direct_enter(j2, "site01")
	var draws2: int = e2.rng.log.size()
	var wipe: Variant = j2.e.call_director(
		"scripts", "execute", {"actions": [{"verb": "damage", "amount": 999}]}
	)
	t.is_true(typeof(wipe) == TYPE_ARRAY, "wipe returns events array")
	var wipe_events: Array = wipe if typeof(wipe) == TYPE_ARRAY else []
	t.eq(wipe_events.size(), 7, "wipe emits six judge MSGs + autosave")
	var wipe_msgs := [
		["hollowed", 1], ["returned", 2], ["hollowed", 3],
		["hollowed", 4], ["hollowed", 5], ["hollowed", 6],
	]
	for i in wipe_msgs.size():
		t.eq(
			_ev(wipe_events, i).get("kind", ""), "MSG",
			"wipe MSG %d kind" % (i + 1)
		)
		t.eq(
			_ev_data(wipe_events, i),
			{
				"txt_id": wipe_msgs[i][0],
				"fmt": {"member": wipe_msgs[i][1]},
			},
			"wipe MSG %d payload" % (i + 1)
		)
	t.eq(_ev(wipe_events, 6).get("kind", ""), "SAVE_WRITTEN", "wipe autosave last")
	t.eq(
		_rng_draws_since(e2, draws2),
		[
			["d100", 89], ["d100", 45], ["d100", 77],
			["d100", 64], ["d100", 75], ["d100", 59],
		],
		"wipe judge draw oracle"
	)
	t.eq(e2.s["phase"], "post", "wipe returns to post")
	t.eq(e2.s["world"]["map_id"], "province", "wipe world map province")
	t.eq(e2.s["world"]["pos"], [37, 24], "wipe world pos post 1")
	t.is_null(e2.s["script_ctx"], "wipe clears script_ctx")
	t.eq(e2.s["expedition"]["treasury"], 0, "wipe zeros treasury")
	t.eq(_member(e2, 2)["vital"], "okay", "member2 returned okay")
	t.eq(_member(e2, 2)["hp_cur"], 4, "member2 returned hp 4")
	t.eq(_member(e2, 2)["attrs"]["con"], 16, "member2 con -1")
	t.eq(_member(e2, 1)["vital"], "hollowed", "member1 hollowed")
	t.eq(_member(e2, 1)["frozen"], true, "member1 frozen")
	t.eq(_member(e2, 1)["level"], 20, "member1 level cap")
	t.eq(_member(e2, 1)["hp_max"], 231, "member1 hp_max 231")
	t.is_true(
		not Support.party(e2, true).is_empty(),
		"judge leaves returned members alive"
	)
	Paths.remove_tree(home2)


# --- 2b. damage area validation --------------------------------------------


func test_damage_invalid_area_returns_error_and_leaves_state() -> void:
	var pair := _fresh("damage_area")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave damage area")
	var e = j.e
	_direct_enter(j, "site01")
	for entry in [["bogus", "'bogus'"], [5, "5"]]:
		var area_v: Variant = entry[0]
		var expected_reason := "Invalid command arguments. " + str(entry[1])
		var before_state := _snapshot(e.s)
		var before_rng := PyJson.dumps(e.rng.state())
		var res: Variant = e.call_director(
			"scripts", "execute",
			{"actions": [
				{"verb": "damage", "amount": 1, "area": area_v},
				{"verb": "msg", "text": "after"},
			]}
		)
		t.is_true(_is_err(res), "invalid area returns error record: " + str(area_v))
		t.eq((res as Dictionary).get("__err__", ""), "DomainError", "area error kind")
		t.eq(_err_reason(res), expected_reason, "area error reason " + str(area_v))
		t.eq(_snapshot(e.s), before_state, "area error leaves state " + str(area_v))
		t.eq(PyJson.dumps(e.rng.state()), before_rng, "area error leaves rng " + str(area_v))
		t.is_null(e.s.get("script_ctx", "missing"), "area error no ctx " + str(area_v))
	# Null / empty falsy area is allowed and behaves as un-targeted damage.
	var hp_before: Array = []
	for m in e.s["roster"]:
		hp_before.append(int(m["hp_cur"]))
	t.eq(
		_exec(j, [{"verb": "damage", "amount": 1, "area": ""}]),
		[], "empty area allowed"
	)
	t.eq(
		_exec(j, [{"verb": "damage", "amount": 1, "area": null}]),
		[], "null area allowed"
	)
	for m in e.s["roster"]:
		t.eq(
			int(m["hp_cur"]),
			int(hp_before[int(m["id"]) - 1]) - 2,
			"falsy area damages hp member " + str(m["id"])
		)
		t.eq(m["body"]["torso"]["dmg_taken"], 0, "falsy area leaves torso " + str(m["id"]))
	Paths.remove_tree(home)


# --- 3. site01 shrine: prompt/choose/menu_return/errors --------------------


func test_site01_shrine_flow_prompt_choose_and_errors() -> void:
	var pair := _fresh("shrine")
	var j = pair[0]
	var home: String = pair[1]
	_enter_site01(j)
	var e = j.e
	# Walk NNNNNNN to [15,15]: 4th N triggers a site encounter, flee returns.
	for i in 4:
		var step := _do(j, "site.move", {"dir": "N"}, "N " + str(i + 1))
		if i == 3:
			t.eq(_menu_ids(step), ["encounter"], "4th N encounter menu")
	t.eq(e.s["phase"], "encounter", "encounter phase after 4th N")
	var fled := _do(j, "enc.flee", {}, "flee site encounter")
	t.eq(_ev_data(fled, 0).get("outcome", ""), "fled", "site flee outcome")
	t.eq(e.s["phase"], "site", "site phase after flee")
	_do(j, "site.move", {"dir": "N"}, "N 5")
	_do(j, "site.move", {"dir": "N"}, "N 6")
	var arrive := _do(j, "site.move", {"dir": "N"}, "N 7 shrine")
	t.eq(e.s["world"]["pos"], [15, 15], "at shrine square")
	t.eq(_menu_ids(arrive), ["shrine"], "shrine MENU served on arrival")
	var menu := _menu_to(arrive, "shrine")
	t.eq(menu.get("ctx", null), {}, "shrine menu ctx empty")
	t.eq(
		menu.get("slots", null),
		[
			{"key": "1", "label": "Inspect", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Destroy", "verb": "site.choose", "args": {"option_index": 2}},
			{"key": "3", "label": "Pray", "verb": "site.choose", "args": {"option_index": 3}},
			{"key": "4", "label": "Leave", "verb": "site.choose", "args": {"option_index": 4}},
		],
		"shrine slots oracle"
	)
	var ctx: Dictionary = e.s["script_ctx"]
	t.eq(ctx.keys(), ["kind", "id", "options", "tail", "special"], "script_ctx key order")
	t.eq(ctx["kind"], "script", "ctx kind")
	t.eq(ctx["id"], "shrine", "ctx id")
	t.eq(ctx["tail"], [], "ctx tail empty")
	t.eq(ctx["special"], "shrine", "ctx special")
	t.eq(
		ctx["options"],
		[
			{"label": "Inspect", "choice": {"action": "inspect"}},
			{"label": "Destroy", "choice": {"action": "destroy"}},
			{"label": "Pray", "choice": {"action": "pray"}},
			{"label": "Leave", "choice": {"action": "leave"}},
		],
		"shrine options oracle"
	)

	# menu.return re-serves the script prompt via scripts.prompt.
	var ret := _do(j, "menu.return", {}, "menu.return shrine")
	t.eq(ret.size(), 1, "menu.return one MENU")
	t.eq(_ev_data(ret, 0).get("menu_id", ""), "shrine", "menu.return shrine menu")
	t.eq(_ev_data(ret, 0).get("slots", null), menu.get("slots", null), "menu.return slots same")
	t.eq(e.s["script_ctx"]["id"], "shrine", "menu.return restores ctx")

	# Inspect emits the elder-shrine line and re-prompts.
	var inspect := _choose(j, 1, "inspect")
	t.eq(
		_msgs(inspect),
		["runtime_an_elder_shrine_intellect_waits_within_the_stone"],
		"inspect message"
	)
	t.eq(_menu_ids(inspect), ["shrine"], "inspect re-prompts shrine")
	t.eq(e.s["flags"], {}, "inspect sets no flags")

	# First pray grants rite 58 to leader + DLG-021 and re-prompts.
	var pray1 := _choose(j, 3, "pray 1")
	t.eq(_msgs(pray1), ["DLG-021"], "pray first DLG-021")
	t.eq(_menu_ids(pray1), ["shrine"], "pray first re-prompts")
	t.eq(e.s["flags"]["shrine_boon"], true, "shrine_boon set")
	t.eq(_member(e, 1)["rites"], [58], "leader gains rite 58")
	for mid in range(2, 7):
		t.eq(_member(e, mid)["rites"], [], "member %d no rite" % mid)
	t.eq(e.s["expedition"]["treasury"], 0, "first pray no money")
	t.eq(e.s["quest_score"], 1, "shrine_boon score 1")

	# Second pray credits 50 * party size (no events) and re-prompts.
	var pray2 := _choose(j, 3, "pray 2")
	t.eq(pray2.size(), 1, "second pray one MENU")
	t.eq(_ev_data(pray2, 0).get("menu_id", ""), "shrine", "second pray re-prompts")
	t.eq(e.s["expedition"]["treasury"], 300, "second pray 50*6=300")

	# site.choose validation errors: non-int, out of range, bool, missing.
	for bad_args in [
		{"option_index": 0}, {"option_index": 5}, {"option_index": "1"},
		{"option_index": 1.0}, {"option_index": true},
	]:
		_expect_error(
			j, "site.choose", bad_args, "Invalid menu option.",
			"site.choose invalid " + str(bad_args)
		)
	_expect_error(
		j, "site.choose", {},
		"Invalid command arguments. choose() missing 1 required positional argument: 'option_index'",
		"site.choose missing option_index"
	)

	# menu.choose script ctx owns Python int(option_key) conversion.
	_expect_error(
		j, "menu.choose", {"option_key": "abc"},
		"Invalid command arguments. invalid literal for int() with base 10: 'abc'",
		"menu.choose bad int string"
	)
	_expect_error(
		j, "menu.choose", {"option_key": null},
		"Invalid command arguments. int() argument must be a string, a bytes-like object or a real number, not 'NoneType'",
		"menu.choose None option_key"
	)
	_expect_error(
		j, "menu.choose", {"option_key": []},
		"Invalid command arguments. int() argument must be a string, a bytes-like object or a real number, not 'list'",
		"menu.choose list option_key"
	)

	# Valid conversions: "1", 1.5 -> int(1), true -> int(1) all inspect.
	var conv1 := _do(j, "menu.choose", {"option_key": "1"}, "menu.choose '1'")
	t.eq(
		_msgs(conv1),
		["runtime_an_elder_shrine_intellect_waits_within_the_stone"],
		"menu.choose string 1 inspects"
	)
	t.eq(_menu_ids(conv1), ["shrine"], "menu.choose string re-prompts")
	var conv2 := _do(j, "menu.choose", {"option_key": 1.5}, "menu.choose 1.5")
	t.eq(_menu_ids(conv2), ["shrine"], "menu.choose float truncates to 1")
	var conv3 := _do(j, "menu.choose", {"option_key": true}, "menu.choose true")
	t.eq(_menu_ids(conv3), ["shrine"], "menu.choose bool converts to 1")

	# Destroy sets flag, adds 2 infamy, closes prompt and injects site menu.
	var destroy := _choose(j, 2, "destroy shrine")
	t.eq(destroy, [{"kind": "MENU", "tick": e.s["tick"], "data": {"menu_id": "site", "ctx": {}, "slots": []}}], "destroy returns site menu")
	t.eq(e.s["flags"]["shrine_destroyed"], true, "shrine_destroyed flag")
	t.eq(e.s["expedition"]["infamy"], 2, "destroy infamy 2")
	t.is_null(e.s.get("script_ctx", "missing"), "destroy clears script_ctx")

	# No pending script menu -> runtime_no_pending_script_menu.
	_expect_error(
		j, "site.choose", {"option_index": 1}, "No pending script menu.",
		"site.choose without ctx"
	)
	Paths.remove_tree(home)


# --- 4. site01 resonator non-special menu + prompt handler -----------------


func test_site01_resonator_once_tail_filter_and_prompt_handler() -> void:
	var pair := _fresh("resonator")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave")
	var e = j.e
	_direct_enter(j, "site01")

	# run_square validation errors (T23 contract preserved).
	var missing: Variant = e.call_director("scripts", "run_square", {})
	t.is_true(_is_err(missing), "run_square missing args error")
	var unknown: Variant = e.call_director(
		"scripts", "run_square", {"site": "site99", "x": 1, "y": 1}
	)
	t.is_true(_is_err(unknown), "run_square unknown site error")
	var wrong_type := _rsq(j, "site01", "15", 21, "run_square string x")
	t.eq(wrong_type, [], "run_square string x matches nothing")

	# Resonator content row: menu with options + once tail set_flag.
	var open := _rsq(j, "site01", 2, 2, "resonator row")
	t.eq(_menu_ids(open), ["resonator"], "resonator menu event")
	var ctx: Dictionary = e.s["script_ctx"]
	t.eq(ctx["id"], "resonator", "resonator ctx id")
	t.eq(ctx["special"], null, "resonator ctx no special")
	t.eq(
		ctx["tail"],
		[{"verb": "set_flag", "name": "site01.resonator", "value": true}],
		"resonator once tail set_flag"
	)
	t.eq(
		ctx["options"],
		[
			{
				"label": "Take",
				"then": [
					{"verb": "give_item", "id": "crystal_resonator"},
					{"verb": "msg", "text": "DLG-020"},
				],
			},
			{"label": "Leave", "then": []},
		],
		"resonator options oracle"
	)
	t.eq(
		_menu_to(open, "resonator").get("slots", null),
		[
			{"key": "1", "label": "Take", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Leave", "verb": "site.choose", "args": {"option_index": 2}},
		],
		"resonator slots"
	)

	# Declining filters set_flag from tail and does not claim the once flag.
	var leave := _choose(j, 2, "resonator leave")
	t.eq(leave, [{"kind": "MENU", "tick": e.s["tick"], "data": {"menu_id": "site", "ctx": {}, "slots": []}}], "decline returns site menu")
	t.is_true(not e.s["flags"].has("site01.resonator"), "decline leaves once flag unset")
	t.is_true(not Support.held(e, "crystal_resonator"), "decline no resonator")

	# Re-enter: menu still available; Take gives bound resonator + once flag.
	_rsq(j, "site01", 2, 2, "resonator reopen")
	var take := _choose(j, 1, "resonator take")
	t.eq(_states_data(take), [{"found": "crystal_resonator"}], "take found state")
	t.eq(_msgs(take), ["DLG-020"], "take DLG-020")
	t.eq(_menu_ids(take), ["site"], "take returns site menu")
	t.eq(e.s["flags"]["site01.resonator"], true, "once flag set after take")
	t.eq(e.s["flags"]["resonator_held"], true, "resonator_held flag")
	t.eq(e.s["flags"]["collected.crystal_resonator"], true, "collected flag")
	t.is_true(Support.held(e, "crystal_resonator"), "resonator bound to kit")

	# Once gated row stays silent on revisit.
	t.eq(_rsq(j, "site01", 2, 2, "resonator revisit"), [], "once row silent")
	t.is_null(e.s.get("script_ctx", "missing"), "revisit leaves no ctx")

	# prompt handler contract: id/options/tail/special; tail filtering.
	var opts: Array = [
		{"label": "One", "then": [{"verb": "msg", "text": "one"}]},
		{"label": "Two", "then": []},
	]
	var tail: Array = [
		{"verb": "set_flag", "name": "tail.flag", "value": true},
		{"verb": "msg", "text": "tail"},
	]
	var pres: Variant = e.call_director(
		"scripts", "prompt",
		{"id": "custom", "options": opts, "tail": tail, "special": null}
	)
	t.is_true(typeof(pres) == TYPE_ARRAY, "prompt returns events")
	if typeof(pres) == TYPE_ARRAY:
		t.eq(_menu_ids(pres), ["custom"], "prompt menu id")
		t.eq(
			_ev_data(pres, 0).get("slots", null),
			[
				{"key": "1", "label": "One", "verb": "site.choose", "args": {"option_index": 1}},
				{"key": "2", "label": "Two", "verb": "site.choose", "args": {"option_index": 2}},
			],
			"prompt slots"
		)
	var pctx: Dictionary = e.s["script_ctx"]
	t.eq(pctx.keys(), ["kind", "id", "options", "tail", "special"], "prompt ctx key order")
	t.eq(pctx["id"], "custom", "prompt ctx id")
	t.eq(pctx["special"], null, "prompt ctx special null")
	t.eq(pctx["tail"], tail, "prompt ctx tail")
	var ret := _do(j, "menu.return", {}, "menu.return prompt")
	t.eq(_menu_ids(ret), ["custom"], "menu.return re-prompts custom")
	# Option Two has empty then: tail set_flag is filtered, tail msg kept.
	var two := _choose(j, 2, "prompt choose two")
	t.eq(_msgs(two), ["tail"], "empty then filters tail set_flag only")
	t.is_true(not e.s["flags"].has("tail.flag"), "filtered tail flag absent")
	t.eq(_menu_ids(two), ["site"], "prompt then closes to site menu")

	# Reopen prompt; non-empty then keeps full tail (msg then tail msg).
	e.call_director(
		"scripts", "prompt",
		{"id": "custom", "options": opts, "tail": tail, "special": null}
	)
	var one := _choose(j, 1, "prompt choose one")
	t.eq(_msgs(one), ["one", "tail"], "non-empty then runs then + tail")
	t.eq(e.s["flags"]["tail.flag"], true, "tail set_flag preserved")
	t.eq(_menu_ids(one), ["site"], "prompt one closes to site menu")
	Paths.remove_tree(home)


func _states_data(res: Array) -> Array:
	var out: Array = []
	for ev in res:
		if typeof(ev) == TYPE_DICTIONARY and ev.get("kind", "") == "STATE":
			out.append(ev["data"])
	return out


# --- 5. site01 stash/pantry + site06 damage/heal rows ----------------------


func test_site01_stash_pantry_and_site06_rows() -> void:
	var pair := _fresh("stash")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave")
	var e = j.e
	_direct_enter(j, "site01")

	var pit := _rsq(j, "site01", 17, 13, "msg row")
	t.eq(_msgs(pit), ["A waste-paper pit."], "literal msg row")
	t.eq(_ev_data(pit, 0), {"txt_id": "A waste-paper pit.", "fmt": {}}, "literal msg shape")
	var stash := _rsq(j, "site01", 17, 8, "stash row")
	t.eq(
		_states_data(stash),
		[{"found": "melee_7"}, {"found": "melee_11"}],
		"stash give_item state events"
	)
	t.eq(e.s["flags"]["site01.stash.17.8"], true, "stash once flag")
	t.is_true(Support.held(e, "melee_7"), "melee_7 held")
	t.is_true(Support.held(e, "melee_11"), "melee_11 held")
	t.eq(_rsq(j, "site01", 17, 8, "stash revisit"), [], "stash once gated off")

	var draws: int = e.rng.log.size()
	var pantry := _rsq(j, "site01", 21, 3, "pantry row")
	t.eq(_states_data(pantry), [{"found": "diamond"}], "pantry gives diamond")
	t.eq(
		_rng_draws_since(e, draws),
		[["1d401", 356], ["chance(25)", 0]], "pantry treasure t4 draws"
	)
	t.eq(e.s["expedition"]["treasury"], 455, "pantry treasury")
	t.eq(e.s["expedition"]["leg_dollars"], 455, "pantry leg_dollars")
	t.eq(e.s["flags"]["site01.stash.21.3"], true, "pantry once flag")
	t.is_true(Support.held(e, "diamond"), "diamond held after pantry")
	t.eq(_rsq(j, "site01", 21, 3, "pantry revisit"), [], "pantry once gated off")

	var folio := _rsq(j, "site01", 26, 18, "folio stash")
	t.eq(_states_data(folio), [{"found": "folio_II"}], "folio_II state")
	t.eq(e.s["flags"]["site01.stash.26.18"], true, "folio once flag")
	Paths.remove_tree(home)

	# site06 heal row emits message with no rng draw.
	var pair2 := _fresh("site06_heal")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave heal")
	var e2 = j2.e
	_direct_enter(j2, "site06")
	var draws2: int = e2.rng.log.size()
	var warm := _rsq(j2, "site06", 10, 10, "heal row")
	t.eq(_msgs(warm), ["The arch is warm."], "heal arch message")
	t.eq(e2.rng.log.size(), draws2, "heal row consumes no rng")
	Paths.remove_tree(home2)

	# site06 lens row: 2d8 kills every living member; judge (live since T26)
	# judges all mustered members and autosaves at post 1.
	var pair3 := _fresh("site06_lens")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "leave lens")
	var e3 = j3.e
	_direct_enter(j3, "site06")
	var draws3: int = e3.rng.log.size()
	var lens: Variant = e3.call_director(
		"scripts", "run_square", {"site": "site06", "x": 12, "y": 8}
	)
	t.is_true(typeof(lens) == TYPE_ARRAY, "lens wipe returns events array")
	var lens_events: Array = lens if typeof(lens) == TYPE_ARRAY else []
	t.eq(lens_events.size(), 7, "lens wipe emits six judge MSGs + autosave")
	var lens_msgs := [
		["hollowed", 1], ["hollowed", 2], ["hollowed", 3],
		["returned", 4], ["returned", 5], ["hollowed", 6],
	]
	for i in lens_msgs.size():
		t.eq(
			_ev(lens_events, i).get("kind", ""), "MSG",
			"lens MSG %d kind" % (i + 1)
		)
		t.eq(
			_ev_data(lens_events, i),
			{
				"txt_id": lens_msgs[i][0],
				"fmt": {"member": lens_msgs[i][1]},
			},
			"lens MSG %d payload" % (i + 1)
		)
	t.eq(_ev(lens_events, 6).get("kind", ""), "SAVE_WRITTEN", "lens autosave last")
	t.eq(
		_rng_draws_since(e3, draws3),
		[
			["2d8", 14], ["2d8", 10], ["2d8", 7],
			["2d8", 10], ["2d8", 6], ["2d8", 13],
			["d100", 92], ["d100", 50], ["d100", 86],
			["d100", 45], ["d100", 3], ["d100", 60],
		],
		"lens wipe 2d8 + judge draw oracle"
	)
	t.eq(e3.s["phase"], "post", "lens wipe phase post")
	t.eq(e3.s["world"]["map_id"], "province", "lens wipe province")
	t.eq(e3.s["world"]["pos"], [37, 24], "lens wipe post 1 pos")
	t.is_null(e3.s["script_ctx"], "lens wipe clears script_ctx")
	t.eq(_member(e3, 4)["vital"], "okay", "lens member4 returned")
	t.eq(_member(e3, 4)["hp_cur"], 4, "lens member4 hp 4")
	t.eq(_member(e3, 5)["vital"], "okay", "lens member5 returned")
	t.eq(_member(e3, 5)["hp_cur"], 3, "lens member5 hp 3")
	t.eq(_member(e3, 1)["vital"], "hollowed", "lens member1 hollowed")
	t.eq(_member(e3, 1)["frozen"], true, "lens member1 frozen")
	Paths.remove_tree(home3)


# --- 6. site03 pre-gate, kilmor flag, funeral rows -------------------------


func test_site03_pregate_kilmor_and_funeral_rows() -> void:
	# Cold and silent pre-gate before kilmor_found.
	var pair := _fresh("site03_cold")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave cold")
	var e = j.e
	var cold_enter := _direct_enter(j, "site03", "cold enter")
	t.eq(cold_enter.size(), 3, "site03 cold enter 3 events")
	t.eq(_ev(cold_enter, 0).get("kind", ""), "MAP", "cold enter MAP first")
	t.eq(_ev(cold_enter, 1).get("kind", ""), "MSG", "cold enter MSG second")
	t.eq(_ev_data(cold_enter, 1), {"txt_id": "runtime_cold_and_silent", "fmt": {}}, "cold enter msg")
	t.eq(_ev(cold_enter, 2).get("kind", ""), "MENU", "cold enter MENU third")
	t.is_null(e.s.get("script_ctx", "missing"), "cold enter no script_ctx")
	t.eq(e.s["quest_score"], 0, "cold enter no score update")
	Paths.remove_tree(home)

	# kilmor_found via site02 row; site03 rows + funeral once.
	var pair2 := _fresh("site03_funeral")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave funeral")
	var e2 = j2.e
	_direct_enter(j2, "site02")
	var kilmor := _rsq(j2, "site02", 25, 21, "kilmor row")
	t.eq(
		_msgs(kilmor),
		["Kilmor's starved body lies beside a blood-written journal."],
		"kilmor message"
	)
	t.eq(_states_data(kilmor), [{"found": "folio_I"}], "kilmor folio_I state")
	t.eq(e2.s["flags"]["kilmor_found"], true, "kilmor_found flag")
	t.eq(e2.s["quest_score"], 7, "kilmor score 8*100//112")
	t.is_true(Support.held(e2, "folio_I"), "folio_I held")
	var warm_enter := _direct_enter(j2, "site03", "warm enter")
	t.eq(warm_enter.size(), 2, "site03 warm enter MAP + MENU")
	t.eq(_msgs(warm_enter), [], "no cold message after kilmor_found")
	var row152 := _rsq(j2, "site03", 15, 2, "DLG-030 row")
	t.eq(_msgs(row152), ["DLG-030"], "site03 DLG-030 row")
	var before_funeral := _rsq(j2, "site03", 9, 5, "guests row")
	t.eq(_msgs(before_funeral), ["Lord Wood and Lady Katherine"], "guest name row")
	var funeral := _rsq(j2, "site03", 15, 6, "funeral row")
	t.eq(
		_msgs(funeral),
		["DLG-031", "DLG-032", "DLG-033", "DLG-034", "DLG-035"],
		"funeral messages"
	)
	t.eq(e2.s["flags"]["funeral_done"], true, "funeral_done flag")
	t.eq(e2.s["quest_score"], 14, "funeral score 16*100//112")
	t.eq(_rsq(j2, "site03", 15, 6, "funeral revisit"), [], "funeral once gated off")
	var charred := _rsq(j2, "site03", 9, 5, "charred row")
	t.eq(_msgs(charred), ["Charred bodies and empty chairs."], "charred message")
	# dead_set gate: passes while dead set is absent (Python oracle).
	t.eq(
		e2.call_director("scripts", "gates", {"dead_set": "site02.set1"}),
		true, "dead_set absent passes gate"
	)
	Paths.remove_tree(home2)


# --- 7. site02 wrestle, levers, cache menus ---------------------------------


func test_site02_wrestle_levers_cache_and_kilmor_row() -> void:
	# Wrestle accept: mp_zero + combat action with wrestle/on_win.
	var pair := _fresh("wrestle")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave wrestle")
	var e = j.e
	_direct_enter(j, "site02")
	var wrestle_open := _rsq(j, "site02", 13, 8, "wrestle row")
	t.eq(_menu_ids(wrestle_open), ["wrestle"], "wrestle menu")
	var wctx: Dictionary = e.s["script_ctx"]
	t.eq(wctx["id"], "wrestle", "wrestle ctx id")
	t.eq(wctx["special"], null, "wrestle no special")
	t.eq(wctx["tail"], [], "wrestle tail empty")
	t.eq(
		_menu_to(wrestle_open, "wrestle").get("slots", null),
		[
			{"key": "1", "label": "Accept", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Refuse", "verb": "site.choose", "args": {"option_index": 2}},
		],
		"wrestle slots"
	)
	var accept := _choose(j, 1, "wrestle accept")
	t.eq(_menu_ids(accept), ["encounter"], "wrestle accept encounter menu")
	t.eq(e.s["phase"], "encounter", "wrestle phase encounter")
	for m in e.s["roster"]:
		t.eq(m["mp_cur"], 0, "wrestle mp_zero member " + str(m["id"]))
	var c: Dictionary = e.s["combat"]
	t.eq(c["wrestle"], true, "combat wrestle flag")
	t.eq((c["foes"] as Array).size(), 1, "wrestle one foe")
	t.eq(c["foes"][0]["menace_id"], 59, "wrestle foe 59")
	t.eq(
		c["on_win"],
		[
			{"verb": "award_con", "amount": 1},
			{"verb": "set_flag", "name": "wrestled", "value": true},
		],
		"wrestle on_win actions"
	)
	t.is_null(e.s.get("script_ctx", "missing"), "wrestle ctx cleared")
	Paths.remove_tree(home)

	# Wrestle refuse + levers (flag/msg and combat branches).
	var pair2 := _fresh("levers")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave levers")
	var e2 = j2.e
	_direct_enter(j2, "site02")
	_rsq(j2, "site02", 13, 8, "wrestle refuse open")
	var refuse := _choose(j2, 2, "wrestle refuse")
	t.eq(refuse, [{"kind": "MENU", "tick": e2.s["tick"], "data": {"menu_id": "site", "ctx": {}, "slots": []}}], "wrestle refuse site menu")
	t.is_true(not e2.s["flags"].has("wrestled"), "refuse sets no wrestled")
	var levers := _rsq(j2, "site02", 26, 5, "levers row")
	t.eq(_menu_ids(levers), ["levers"], "levers menu")
	t.eq(
		_labels(e2.s["script_ctx"]["options"]),
		["1", "2", "3", "4", "5", "6", "Leave"], "lever labels"
	)
	var lever4 := _choose(j2, 4, "lever 4")
	t.eq(_msgs(lever4), ["Both penned horrors die."], "lever 4 message")
	t.eq(_menu_ids(lever4), ["site"], "lever 4 returns site menu")
	t.eq(e2.s["flags"]["beasts_dead"], true, "beasts_dead flag")
	_rsq(j2, "site02", 26, 5, "levers reopen")
	var lever3 := _choose(j2, 3, "lever 3")
	t.eq(_menu_ids(lever3), ["encounter"], "lever 3 encounter")
	t.eq(e2.s["phase"], "encounter", "lever 3 phase")
	t.eq(e2.s["combat"]["foes"][0]["menace_id"], 44, "lever 3 foe 44")
	Paths.remove_tree(home2)

	# Cache Ease: 1d12 per living member then two fine gems; once flag set.
	var pair3 := _fresh("cache")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "leave cache")
	var e3 = j3.e
	_direct_enter(j3, "site02")
	var cache := _rsq(j3, "site02", 25, 11, "cache row")
	t.eq(_menu_ids(cache), ["cache"], "cache menu")
	var cctx: Dictionary = e3.s["script_ctx"]
	t.eq(cctx["special"], null, "cache no special")
	t.eq(
		cctx["tail"], [{"verb": "set_flag", "name": "site02.cache", "value": true}],
		"cache once tail"
	)
	var draws: int = e3.rng.log.size()
	var ease := _choose(j3, 2, "cache ease")
	t.eq(
		_rng_draws_since(e3, draws),
		[
			["1d12", 12], ["1d12", 6], ["1d12", 10],
			["1d12", 8], ["1d12", 10], ["1d12", 8],
		],
		"cache ease 1d12 per member"
	)
	t.eq(
		_states_data(ease),
		[{"found": "fine_gem"}, {"found": "fine_gem"}],
		"cache ease fine gems"
	)
	t.eq(_menu_ids(ease), ["site"], "cache ease returns site menu")
	t.eq(e3.s["flags"]["site02.cache"], true, "cache once flag")
	t.eq(_member(e3, 2)["hp_cur"], 2, "member2 survives at 2")
	t.eq(_member(e3, 2)["vital"], "down", "member2 down")
	for mid in [1, 3, 4, 5, 6]:
		t.eq(_member(e3, mid)["vital"], "dead", "cache member %d dead" % mid)
	t.eq(_rsq(j3, "site02", 25, 11, "cache revisit"), [], "cache once gated off")
	Paths.remove_tree(home3)


# --- 8. site05 console, funicular, chronos, drake --------------------------


func test_site05_console_funicular_chronos_and_drake() -> void:
	var minus := "\u2212"
	# Console C2+ then lever Engage transports to ziggurat_sun.
	var pair := _fresh("funicular_sun")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave sun")
	var e = j.e
	_direct_enter(j, "site05")
	var console := _rsq(j, "site05", 4, 13, "console row")
	t.eq(_menu_ids(console), ["console"], "console menu")
	var cctx: Dictionary = e.s["script_ctx"]
	t.eq(cctx["id"], "console", "console ctx id")
	t.eq(cctx["special"], "console", "console special")
	t.eq((cctx["options"] as Array).size(), 54, "console 54 options")
	t.eq(
		cctx["options"][0],
		{"label": "A1+", "choice": {"coords": ["A", 1, "+"]}},
		"console first option"
	)
	t.eq(
		cctx["options"][1],
		{"label": "A1" + minus, "choice": {"coords": ["A", 1, minus]}},
		"console second option unicode minus"
	)
	t.eq(
		cctx["options"][38],
		{"label": "C2+", "choice": {"coords": ["C", 2, "+"]}},
		"console C2+ option 39"
	)
	t.eq(
		cctx["options"][39],
		{"label": "C2" + minus, "choice": {"coords": ["C", 2, minus]}},
		"console C2- option 40"
	)
	t.eq(
		cctx["options"][53],
		{"label": "C9" + minus, "choice": {"coords": ["C", 9, minus]}},
		"console last option"
	)
	t.eq(
		_menu_to(console, "console").get("slots", [])[0],
		{"key": "1", "label": "A1+", "verb": "site.choose", "args": {"option_index": 1}},
		"console first slot"
	)
	t.eq(
		_menu_to(console, "console").get("slots", [])[53],
		{"key": "54", "label": "C9" + minus, "verb": "site.choose", "args": {"option_index": 54}},
		"console last slot"
	)
	var pick39 := _choose(j, 39, "console C2+")
	t.eq(_msgs(pick39), ["C 2 +"], "console emits joined coords")
	t.eq(_menu_ids(pick39), ["site"], "console returns site menu")
	t.eq(e.s["world"]["funicular"], ["C", 2, "+"], "funicular set C2+")
	var lever := _rsq(j, "site05", 26, 13, "lever row")
	t.eq(_menu_ids(lever), ["funicular"], "funicular prompt menu")
	t.eq(
		e.s["script_ctx"]["options"],
		[
			{"label": "Engage", "choice": {"action": "engage"}},
			{"label": "Leave", "choice": {"action": "leave"}},
		],
		"lever options"
	)
	t.eq(
		_menu_to(lever, "funicular").get("slots", null),
		[
			{"key": "1", "label": "Engage", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Leave", "verb": "site.choose", "args": {"option_index": 2}},
		],
		"lever slots"
	)
	var engage := _choose(j, 1, "engage sun")
	t.eq(
		engage,
		[
			{"kind": "MAP", "tick": e.s["tick"], "data": {"cells": [[9, 7]]}},
			{"kind": "MENU", "tick": e.s["tick"], "data": {"menu_id": "trail", "ctx": {}, "slots": []}},
		],
		"funicular sun events"
	)
	t.eq(e.s["world"]["map_id"], "ziggurat_sun", "sun map")
	t.eq(e.s["world"]["pos"], [9, 7], "sun pos")
	t.eq(e.s["phase"], "trail", "sun phase trail")
	t.eq(e.s["flags"]["sun_seen"], true, "sun_seen flag")
	t.is_null(e.s.get("script_ctx", "missing"), "sun ctx cleared")
	Paths.remove_tree(home)

	# Console C2- then lever Engage transports to ziggurat_drowned.
	var pair2 := _fresh("funicular_drowned")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave drowned")
	var e2 = j2.e
	_direct_enter(j2, "site05")
	_rsq(j2, "site05", 4, 13, "console row 2")
	var pick40 := _choose(j2, 40, "console C2-")
	t.eq(_msgs(pick40), ["C 2 " + minus], "console emits C 2 minus")
	t.eq(e2.s["world"]["funicular"], ["C", 2, minus], "funicular set C2-")
	_rsq(j2, "site05", 26, 13, "lever row 2")
	var engage2 := _choose(j2, 1, "engage drowned")
	t.eq(_menu_ids(engage2), ["trail"], "drowned trail menu")
	t.eq(e2.s["world"]["map_id"], "ziggurat_drowned", "drowned map")
	t.eq(e2.s["world"]["pos"], [9, 7], "drowned pos")
	t.eq(e2.s["flags"]["drowned_seen"], true, "drowned_seen flag")
	Paths.remove_tree(home2)

	# Console A1+ then engage -> thrumming, stays on site; lever leave.
	var pair3 := _fresh("funicular_wrong")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "leave wrong")
	var e3 = j3.e
	_direct_enter(j3, "site05")
	_rsq(j3, "site05", 4, 13, "console row 3")
	var pick1 := _choose(j3, 1, "console A1+")
	t.eq(_msgs(pick1), ["A 1 +"], "console A 1 +")
	t.eq(e3.s["world"]["funicular"], ["A", 1, "+"], "funicular A1+")
	_rsq(j3, "site05", 26, 13, "lever row 3")
	var engage3 := _choose(j3, 1, "engage wrong")
	t.eq(_msgs(engage3), ["thrumming"], "wrong coords thrumming")
	t.eq(_menu_ids(engage3), ["site"], "wrong coords site menu")
	t.eq(e3.s["world"]["map_id"], "site05", "wrong coords map kept")
	t.eq(e3.s["world"]["pos"], [15, 23], "wrong coords pos kept")
	t.is_true(not e3.s["flags"].has("sun_seen"), "no sun_seen")
	t.is_true(not e3.s["flags"].has("drowned_seen"), "no drowned_seen")
	_rsq(j3, "site05", 26, 13, "lever row leave")
	var leave3 := _choose(j3, 2, "lever leave")
	t.eq(_menu_ids(leave3), ["site"], "lever leave site menu")
	t.is_null(e3.s.get("script_ctx", "missing"), "lever leave clears ctx")
	Paths.remove_tree(home3)

	# Chronos: first/second/sun/drowned priority messages.
	var pair4 := _fresh("chronos")
	var j4 = pair4[0]
	var home4: String = pair4[1]
	_muster(j4)
	_do(j4, "post.leave", {}, "leave chronos")
	var e4 = j4.e
	_direct_enter(j4, "site05")
	var ch1 := _rsq(j4, "site05", 22, 4, "chronos first")
	t.eq(_msgs(ch1), ["Dossier: Destruction", "DLG-051"], "chronos first messages")
	t.eq(e4.s["flags"]["chronos_met"], true, "chronos_met flag")
	t.is_null(e4.s.get("script_ctx", "missing"), "chronos no prompt ctx")
	var ch2 := _rsq(j4, "site05", 22, 4, "chronos second")
	t.eq(_msgs(ch2), ["Dossier: Destruction", "DLG-052"], "chronos second messages")
	_exec(j4, [{"verb": "set_flag", "name": "sun_seen", "value": true}])
	var ch3 := _rsq(j4, "site05", 22, 4, "chronos sun")
	t.eq(_msgs(ch3), ["Dossier: Destruction", "DLG-053"], "chronos sun_seen messages")
	_exec(j4, [{"verb": "set_flag", "name": "drowned_seen", "value": true}])
	var ch4 := _rsq(j4, "site05", 22, 4, "chronos drowned")
	t.eq(_msgs(ch4), ["Dossier: Destruction", "DLG-054"], "chronos drowned_seen priority")
	Paths.remove_tree(home4)

	# Drake: rng.pick purr string + nap; leave consumes no draw.
	var pair5 := _fresh("drake")
	var j5 = pair5[0]
	var home5: String = pair5[1]
	_muster(j5)
	_do(j5, "post.leave", {}, "leave drake")
	var e5 = j5.e
	_direct_enter(j5, "site05")
	var drake := _rsq(j5, "site05", 21, 6, "drake row")
	t.eq(_menu_ids(drake), ["drake"], "drake menu")
	t.eq(
		e5.s["script_ctx"]["options"],
		[
			{"label": "Talk", "choice": {"action": "talk"}},
			{"label": "Treat", "choice": {"action": "treat"}},
			{"label": "Scratch", "choice": {"action": "scratch"}},
			{"label": "Leave", "choice": {"action": "leave"}},
		],
		"drake options"
	)
	var draws5: int = e5.rng.log.size()
	var talk := _choose(j5, 1, "drake talk")
	t.eq(_rng_draws_since(e5, draws5), [["pick(6)", 5]], "drake pick draw")
	t.eq(_msgs(talk), ["purr5", "nap"], "drake talk messages")
	t.eq(_menu_ids(talk), ["site"], "drake talk site menu")
	_rsq(j5, "site05", 21, 6, "drake reopen")
	draws5 = e5.rng.log.size()
	var dl := _choose(j5, 4, "drake leave")
	t.eq(_menu_ids(dl), ["site"], "drake leave site menu")
	t.eq(_rng_draws_since(e5, draws5), [], "drake leave no draw")
	Paths.remove_tree(home5)


# --- 9. site07 drowned gate tiers and key --------------------------------


func test_site07_drowned_gate_tiers_and_keys() -> void:
	var pair := _fresh("drowned_gate")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave gate")
	var e = j.e
	var enter := _direct_enter(j, "site07", "gate enter")
	t.eq(enter.size(), 2, "site07 entry [MAP, MENU drowned_gate]")
	t.eq(_ev(enter, 0).get("kind", ""), "MAP", "gate enter MAP first")
	t.eq(_ev_data(enter, 1).get("menu_id", ""), "drowned_gate", "gate enter menu")
	var gctx: Dictionary = e.s["script_ctx"]
	t.eq(gctx["id"], "drowned_gate", "gate ctx id")
	t.eq(gctx["special"], "drowned_gate", "gate ctx special")
	t.eq(gctx["tail"], [], "gate ctx tail")
	t.eq(
		gctx["options"],
		[
			{"label": "Leave", "choice": {"action": "leave"}},
			{"label": "Knock", "choice": {"action": "knock"}},
			{"label": "Try the lock", "choice": {"action": "try the lock"}},
		],
		"gate options"
	)
	t.eq(
		_menu_to(enter, "drowned_gate").get("slots", null),
		[
			{"key": "1", "label": "Leave", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Knock", "verb": "site.choose", "args": {"option_index": 2}},
			{"key": "3", "label": "Try the lock", "verb": "site.choose", "args": {"option_index": 3}},
		],
		"gate slots"
	)
	# Tier 0 knock / lock refused with DLG-062; no gate opened.
	var knock0 := _choose(j, 2, "knock tier0")
	t.eq(_msgs(knock0), ["DLG-062"], "tier0 knock DLG-062")
	t.eq(_menu_ids(knock0), ["site"], "tier0 knock site menu")
	t.is_true(not e.s["flags"].has("drowned_gate_entered"), "tier0 no entry flag")
	t.eq(e.s["world"]["sites"]["site07"]["gate_open"], false, "tier0 gate closed")
	_rsq(j, "site07", 15, 22, "gate reopen tier0")
	var lock0 := _choose(j, 3, "lock tier0")
	t.eq(_msgs(lock0), ["DLG-062"], "tier0 lock DLG-062")
	t.eq(e.s["world"]["sites"]["site07"]["gate_open"], false, "tier0 lock gate closed")
	_rsq(j, "site07", 15, 22, "gate reopen leave")
	var leave := _choose(j, 1, "gate leave")
	t.eq(leave, [{"kind": "MENU", "tick": e.s["tick"], "data": {"menu_id": "site", "ctx": {}, "slots": []}}], "gate leave site menu")
	t.is_null(e.s.get("script_ctx", "missing"), "gate leave clears ctx")
	t.eq(e.s["world"]["sites"]["site07"]["gate_open"], false, "gate leave closed")

	# Tier 1 (infamy 1 -> 1) knock refused with DLG-063.
	_exec(j, [{"verb": "infamy", "amount": 1}])
	t.eq(e.call_director("quests", "infamy_tier", {}), 1, "tier 1")
	_rsq(j, "site07", 15, 22, "gate reopen tier1")
	var knock1 := _choose(j, 2, "knock tier1")
	t.eq(_msgs(knock1), ["DLG-063"], "tier1 knock DLG-063")
	t.is_true(not e.s["flags"].has("drowned_gate_entered"), "tier1 no entry")
	t.eq(e.s["world"]["sites"]["site07"]["gate_open"], false, "tier1 gate closed")

	# Tier 3 (infamy 3) knock opens gate with DLG-064.
	_exec(j, [{"verb": "infamy", "amount": 2}])
	_rsq(j, "site07", 15, 22, "gate reopen tier3")
	var knock3 := _choose(j, 2, "knock tier3")
	t.eq(_msgs(knock3), ["DLG-064"], "tier3 knock DLG-064")
	t.eq(_menu_ids(knock3), ["site"], "tier3 site menu")
	t.eq(e.s["flags"]["drowned_gate_entered"], true, "tier3 entry flag")
	t.eq(e.s["world"]["sites"]["site07"]["gate_open"], true, "tier3 gate open")
	# Tier 3 lock without key still refused DLG-063.
	_rsq(j, "site07", 15, 22, "gate reopen tier3 lock")
	var lock3 := _choose(j, 3, "lock tier3 no key")
	t.eq(_msgs(lock3), ["DLG-063"], "tier3 no-key lock DLG-063")
	Paths.remove_tree(home)

	# Key bypass: sun_key -> drowned_key chain opens at infamy 0 (DLG-065).
	var pair2 := _fresh("drowned_key")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave key")
	var e2 = j2.e
	_direct_enter(j2, "site05")
	var sun := _rsq(j2, "site05", 6, 3, "sun key stash")
	t.eq(_states_data(sun), [{"found": "sun_key"}], "sun key given")
	t.eq(e2.s["flags"]["sun_key"], true, "sun_key flag")
	_direct_enter(j2, "site02")
	var drowned := _rsq(j2, "site02", 3, 21, "drowned key stash")
	t.eq(_states_data(drowned), [{"found": "drowned_key"}], "drowned key given")
	t.eq(e2.s["flags"]["drowned_key"], true, "drowned_key flag")
	var key_enter := _direct_enter(j2, "site07", "key enter")
	t.eq(_menu_to(key_enter, "drowned_gate").get("menu_id", ""), "drowned_gate", "key enter menu")
	var key_lock := _choose(j2, 3, "try lock with key")
	t.eq(_msgs(key_lock), ["DLG-065"], "key opens with DLG-065")
	t.eq(e2.s["expedition"]["infamy"], 0, "key path infamy 0")
	t.eq(e2.s["flags"]["drowned_gate_entered"], true, "key entry flag")
	t.eq(e2.s["world"]["sites"]["site07"]["gate_open"], true, "key gate open")
	t.is_null(e2.s.get("script_ctx", "missing"), "key ctx cleared")
	Paths.remove_tree(home2)


# --- 10. site07 urn and black statue ---------------------------------------


func test_site07_urn_break_invitation_and_black_statue() -> void:
	var pair := _fresh("urn")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave urn")
	var e = j.e
	_direct_enter(j, "site07")
	var leave := _choose(j, 1, "leave gate for urn")
	t.eq(_menu_ids(leave), ["site"], "gate leave site menu")

	var urn := _rsq(j, "site07", 10, 12, "urn row")
	t.eq(_menu_ids(urn), ["urn"], "urn prompt menu")
	var uctx: Dictionary = e.s["script_ctx"]
	t.eq(uctx["id"], "urn", "urn ctx id")
	t.eq(uctx["special"], "urn", "urn special")
	t.eq(
		uctx["options"],
		[
			{"label": "Leave", "choice": {"action": "leave"}},
			{"label": "Take", "choice": {"action": "take"}},
			{"label": "Break", "choice": {"action": "break"}},
		],
		"urn options"
	)
	var urn_leave := _choose(j, 1, "urn leave")
	t.eq(_menu_ids(urn_leave), ["site"], "urn leave site menu")
	t.is_true(not e.s["flags"].has("invitation_known"), "urn leave no invitation")
	_rsq(j, "site07", 10, 12, "urn reopen take")
	var take := _choose(j, 2, "urn take")
	t.eq(_states_data(take), [{"found": "obsidian_urn"}], "urn take found state")
	t.eq(_menu_ids(take), ["site"], "urn take site menu")
	t.eq(e.s["flags"]["collected.obsidian_urn"], true, "obsidian urn collected")
	t.is_true(Support.held(e, "obsidian_urn"), "obsidian urn held")

	_rsq(j, "site07", 10, 12, "urn reopen break")
	var dlg_text: String = e.text("DLG-066")
	var words: Array = dlg_text.split(" ", false)
	var filler_row: Dictionary = e.lookup("strings", "STR-C1")
	var filler: Array = filler_row["words"]
	var draws: int = e.rng.log.size()
	var broke := _choose(j, 3, "urn break")
	t.eq(_msgs(broke), [broke[0]["data"]["txt_id"], "DLG-066"], "urn break message order")
	var scrambled: Array = str(broke[0]["data"]["txt_id"]).split(" ", false)
	t.eq(scrambled.size(), words.size() * 4, "urn break tokens 4 per word")
	for i in words.size():
		t.eq(scrambled[i * 4 + 3], words[i], "urn break word %d placed" % i)
		for j2 in 3:
			t.is_true((filler as Array).has(scrambled[i * 4 + j2]), "urn break filler token")
	var urn_draws := _rng_draws_since(e, draws)
	t.eq(urn_draws.size(), words.size() * 3, "urn break 3 picks per word")
	for row in urn_draws:
		t.eq(row[0], "pick(24)", "urn break pick dist")
	t.eq(_menu_ids(broke), ["site"], "urn break site menu")
	t.eq(e.s["flags"]["invitation_known"], true, "invitation_known flag")

	# black_statue content row: non-special menu option with combat on_win.
	var statue := _rsq(j, "site07", 15, 3, "black statue row")
	t.eq(_menu_ids(statue), ["black_statue"], "black statue menu")
	var sctx: Dictionary = e.s["script_ctx"]
	t.eq(sctx["id"], "black_statue", "statue ctx id")
	t.eq(sctx["special"], null, "statue no special")
	var s_take: Array = sctx["options"][0]["then"]
	t.eq(s_take[0]["verb"], "combat", "statue Take combat action")
	t.eq(s_take[0]["foes"], [54, 55, 55], "statue combat foes")
	t.eq(
		s_take[0]["on_win"],
		[
			{"verb": "give_item", "id": "crystal_resonator"},
			{"verb": "msg", "text": "DLG-067"},
		],
		"statue combat on_win"
	)
	var st := _choose(j, 1, "statue take")
	t.eq(_menu_ids(st), ["encounter"], "statue take encounter")
	t.eq(e.s["phase"], "encounter", "statue phase encounter")
	var c: Dictionary = e.s["combat"]
	t.eq((c["foes"] as Array).size(), 3, "statue three foes")
	t.eq(c["foes"][0]["menace_id"], 54, "statue foe 54")
	t.eq(c["foes"][1]["menace_id"], 55, "statue foe 55")
	t.eq(c["foes"][2]["menace_id"], 55, "statue foe 55 second")
	t.eq(c["on_win"], s_take[0]["on_win"], "statue combat carries on_win")
	t.is_null(e.s.get("script_ctx", "missing"), "statue ctx cleared")
	Paths.remove_tree(home)


# --- 11. site07 circle branches + deeps transport --------------------------


func test_site07_circle_branches_and_deeps_transport() -> void:
	var pair := _fresh("circle")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave circle")
	var e = j.e
	_direct_enter(j, "site07")
	_choose(j, 1, "leave gate for circle")
	var circle := _rsq(j, "site07", 15, 9, "circle row")
	t.eq(_menu_ids(circle), ["circle"], "circle menu")
	var cctx: Dictionary = e.s["script_ctx"]
	t.eq(cctx["id"], "circle", "circle ctx id")
	t.eq(cctx["special"], "circle", "circle special")
	t.eq(
		cctx["options"],
		[
			{"label": "Leave", "choice": {"action": "leave"}},
			{"label": "Place", "choice": {"action": "place"}},
			{"label": "Turn thrice and wave", "choice": {"action": "turn thrice and wave"}},
			{"label": "Break", "choice": {"action": "break"}},
			{"label": "Throw", "choice": {"action": "throw"}},
			{"label": "Wave and incant", "choice": {"action": "wave and incant"}},
			{"label": "Wait", "choice": {"action": "wait"}},
		],
		"circle options"
	)
	t.eq(
		_menu_to(circle, "circle").get("slots", []).size(), 7, "circle 7 slots"
	)
	var place := _choose(j, 2, "circle place")
	t.eq(_msgs(place), ["bound"], "circle place emits bound")
	t.eq(_menu_ids(place), ["site"], "circle place site menu")
	_rsq(j, "site07", 15, 9, "circle throw")
	var thrown := _choose(j, 5, "circle throw")
	t.eq(_msgs(thrown), ["bound"], "circle throw emits bound")
	_rsq(j, "site07", 15, 9, "circle wait")
	var wait := _choose(j, 7, "circle wait")
	t.eq(wait, [{"kind": "MENU", "tick": e.s["tick"], "data": {"menu_id": "site", "ctx": {}, "slots": []}}], "circle wait site menu")
	# Move to [10,12] via same-map transport so the return position is visible.
	_exec(j, [{"verb": "transport", "map_id": "site07", "pos": [10, 12]}])
	t.eq(e.s["world"]["pos"], [10, 12], "pre-circle pos")
	_rsq(j, "site07", 15, 9, "circle turn")
	var turned := _choose(j, 3, "circle turn")
	t.eq(
		_msgs(turned),
		["runtime_a_concussion_hurls_the_column_back_to_the_gate"],
		"circle turn message"
	)
	t.eq(e.s["world"]["pos"], [15, 22], "circle turn returns to gate")
	t.eq(_menu_ids(turned), ["site"], "circle turn site menu")
	_exec(j, [{"verb": "transport", "map_id": "site07", "pos": [10, 12]}])
	_rsq(j, "site07", 15, 9, "circle wave")
	var waved := _choose(j, 6, "circle wave")
	t.eq(
		_msgs(waved),
		["runtime_a_concussion_hurls_the_column_back_to_the_gate"],
		"circle wave message"
	)
	t.eq(e.s["world"]["pos"], [15, 22], "circle wave returns to gate")

	# Break without resonator: dispatch error + full rollback (ctx preserved).
	_rsq(j, "site07", 15, 9, "circle break open")
	_expect_error(
		j, "site.choose", {"option_index": 4}, "The Resonator is required.",
		"circle break without resonator"
	)
	# Dispatch rolled back -> circle ctx still active; leave cleanly.
	var leave_err := _choose(j, 1, "circle leave after error")
	t.eq(_menu_ids(leave_err), ["site"], "circle leave after error")
	t.is_true(not e.s["flags"].has("deeps_open"), "deeps_open not set on error")

	# Acquire resonator at site01 [2,2] then break opens Deeps.
	_direct_enter(j, "site01")
	_rsq(j, "site01", 2, 2, "resonator row")
	var res_take := _choose(j, 1, "resonator take for circle")
	t.eq(_msgs(res_take), ["DLG-020"], "resonator take message")
	t.is_true(Support.held(e, "crystal_resonator"), "crystal_resonator held")
	_direct_enter(j, "site07")
	_choose(j, 1, "leave gate second time")
	# Holding resonator blocks not_item black_statue row.
	t.eq(_rsq(j, "site07", 15, 3, "statue blocked"), [], "not_item gate blocks statue")
	_rsq(j, "site07", 15, 9, "circle break with resonator")
	var broke := _choose(j, 4, "circle break transport")
	t.eq(
		broke,
		[
			{"kind": "MAP", "tick": e.s["tick"], "data": {"cells": [[15, 7]]}},
			{"kind": "MENU", "tick": e.s["tick"], "data": {"menu_id": "trail", "ctx": {}, "slots": []}},
		],
		"circle break events"
	)
	t.eq(e.s["world"]["map_id"], "deeps", "circle break map deeps")
	t.eq(e.s["world"]["pos"], [15, 7], "circle break pos [15,7]")
	t.eq(e.s["phase"], "trail", "circle break phase trail")
	t.eq(e.s["flags"]["deeps_open"], true, "deeps_open flag")
	t.is_true(not Support.held(e, "crystal_resonator"), "resonator consumed")
	t.eq(e.s["flags"].get("resonator_held", false), true, "resonator_held flag kept")
	t.is_null(e.s.get("script_ctx", "missing"), "circle break ctx cleared")
	Paths.remove_tree(home)


# --- 12. site04 brood and mesmerist ----------------------------------------


func test_site04_brood_and_mesmerist() -> void:
	var pair := _fresh("brood")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave brood")
	var e = j.e
	_direct_enter(j, "site04")
	var brood := _rsq(j, "site04", 6, 14, "brood row")
	t.eq(_menu_ids(brood), ["brood"], "brood menu")
	var bctx: Dictionary = e.s["script_ctx"]
	t.eq(bctx["id"], "brood", "brood ctx id")
	t.eq(bctx["special"], "brood", "brood special")
	t.eq(
		bctx["options"],
		[
			{"label": "Snatch", "choice": {"action": "snatch"}},
			{"label": "Distract", "choice": {"action": "distract"}},
			{"label": "Ask", "choice": {"action": "ask"}},
			{"label": "Leave", "choice": {"action": "leave"}},
		],
		"brood options"
	)
	var snatch := _choose(j, 1, "brood snatch no phial")
	t.eq(_msgs(snatch), ["DLG-044"], "brood snatch no phial DLG-044")
	t.eq(_menu_ids(snatch), ["site"], "brood snatch site menu")
	_rsq(j, "site04", 6, 14, "brood distract open")
	var distract := _choose(j, 2, "brood distract no phial")
	t.eq(_msgs(distract), ["DLG-044"], "brood distract no phial DLG-044")
	_rsq(j, "site04", 6, 14, "brood ask open")
	var ask := _choose(j, 3, "brood ask")
	t.eq(_msgs(ask), ["runtime_silence"], "brood ask silence")
	t.eq(_menu_ids(ask), ["site"], "brood ask site menu")
	_rsq(j, "site04", 6, 14, "brood leave open")
	var bleave := _choose(j, 4, "brood leave")
	t.eq(_menu_ids(bleave), ["site"], "brood leave site menu")
	# Foul phial stash at [25,14] unlocks Old Master Bow + DLG-043.
	var stash := _rsq(j, "site04", 25, 14, "foul phial stash")
	t.eq(_states_data(stash), [{"found": "foul_phial"}], "foul phial state")
	t.eq(e.s["flags"]["site04.stash.25.14"], true, "foul stash once flag")
	t.is_true(Support.held(e, "foul_phial"), "foul phial held")
	_rsq(j, "site04", 6, 14, "brood foul open")
	var foul := _choose(j, 1, "brood snatch foul")
	t.eq(
		_states_data(foul), [{"found": "old_master_bow"}],
		"foul branch gives old_master_bow"
	)
	t.eq(_msgs(foul), ["DLG-043"], "foul branch DLG-043")
	t.eq(_menu_ids(foul), ["site"], "foul branch site menu")
	t.is_true(Support.held(e, "old_master_bow"), "old_master_bow held")

	# Award xp then mesmerist talk: tithe 10%, 57 to leader + slots>0.
	t.eq(_exec(j, [{"verb": "award_xp", "amount": 105}]), [], "award xp 105")
	var mes := _rsq(j, "site04", 26, 5, "mesmerist row")
	t.eq(_menu_ids(mes), ["mesmerist"], "mesmerist menu")
	var mctx: Dictionary = e.s["script_ctx"]
	t.eq(mctx["special"], "mesmerist", "mesmerist special")
	t.eq(
		mctx["options"],
		[
			{"label": "Talk: pay the price", "choice": {"action": "talk"}},
			{"label": "Attack", "choice": {"action": "attack"}},
			{"label": "Leave", "choice": {"action": "leave"}},
		],
		"mesmerist options"
	)
	var talk := _choose(j, 1, "mesmerist talk")
	t.eq(_msgs(talk), ["DLG-047"], "mesmerist talk DLG-047")
	t.eq(_menu_ids(talk), ["site"], "mesmerist talk site menu")
	for m in e.s["roster"]:
		t.eq(m["xp"], 95, "mesmerist tithe xp member " + str(m["id"]))
	t.eq(_member(e, 1)["rites"], [57], "leader gets rite 57")
	t.eq(_member(e, 1)["slots_left"], 0, "leader slots unchanged")
	for mid in [2, 3, 4]:
		t.eq(_member(e, mid)["rites"], [57], "member %d gets rite 57" % mid)
		t.eq(_member(e, mid)["slots_left"], 2, "member %d slot spent" % mid)
	for mid in [5, 6]:
		t.eq(_member(e, mid)["rites"], [], "member %d no rite 57" % mid)
		t.eq(_member(e, mid)["slots_left"], 0, "member %d no slots" % mid)
	t.eq(e.s["flags"]["rite57_held"], true, "rite57_held flag")
	t.eq(e.s["expedition"]["treasury"], 0, "mesmerist zeroes treasury")
	t.eq(e.s["quest_score"], 5, "rite57_held score 6*100//112")
	# Revisit: any member knows 57 -> immediate DLG-047, no prompt.
	var revisit := _rsq(j, "site04", 26, 5, "mesmerist revisit")
	t.eq(_msgs(revisit), ["DLG-047"], "mesmerist revisit message")
	t.eq(revisit.size(), 1, "mesmerist revisit no menu")
	t.is_null(e.s.get("script_ctx", "missing"), "mesmerist revisit no ctx")
	Paths.remove_tree(home)

	# Mesmerist attack starts combat with four foes.
	var pair2 := _fresh("mesmerist_attack")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave attack")
	var e2 = j2.e
	_direct_enter(j2, "site04")
	_rsq(j2, "site04", 26, 5, "mesmerist attack open")
	var attack := _choose(j2, 2, "mesmerist attack")
	t.eq(_menu_ids(attack), ["encounter"], "mesmerist attack encounter")
	t.eq(e2.s["phase"], "encounter", "mesmerist attack phase")
	var foes: Array = e2.s["combat"]["foes"]
	t.eq(foes.size(), 4, "mesmerist attack four foes")
	t.eq(
		_menace_ids(foes),
		[19, 19, 34, 34], "mesmerist attack foes"
	)
	t.eq(e2.s["combat"]["on_win"], [], "mesmerist attack no on_win")
	t.is_null(e2.s.get("script_ctx", "missing"), "mesmerist attack ctx cleared")
	Paths.remove_tree(home2)


# --- 12b. site08 wood + vendor, filmon live --------------------------------


func test_site08_wood_vendor_and_filmon_live() -> void:
	var pair := _fresh("wood_vendor")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave wood")
	var e = j.e
	_direct_enter(j, "site08")
	var wood1 := _rsq(j, "site08", 15, 3, "wood first")
	t.eq(
		_states_data(wood1),
		[{"found": "folio_V"}, {"found": "folio_XIV"}],
		"wood first gives folios V + XIV"
	)
	t.eq(_msgs(wood1), ["DLG-070", "DLG-071"], "wood first messages")
	t.eq(e.s["flags"]["wood_met"], true, "wood_met flag")
	t.is_true(Support.held(e, "folio_V"), "folio_V held")
	t.is_true(Support.held(e, "folio_XIV"), "folio_XIV held")
	t.is_null(e.s.get("script_ctx", "missing"), "wood opens no prompt")
	t.eq(e.s["quest_score"], 7, "wood_met score 8*100//112")
	var wood2 := _rsq(j, "site08", 15, 3, "wood second")
	t.eq(_msgs(wood2), ["DLG-072", "DLG-071"], "wood second messages")
	_exec(j, [{"verb": "set_flag", "name": "rite57_held", "value": true}])
	var wood3 := _rsq(j, "site08", 15, 3, "wood with rite57")
	t.eq(_msgs(wood3), ["DLG-072"], "wood with rite57 suppresses DLG-071")
	_exec(j, [{"verb": "infamy", "amount": 1}])
	var wood4 := _rsq(j, "site08", 15, 3, "wood with infamy")
	t.eq(_msgs(wood4), ["absent"], "wood with infamy emits absent")
	t.eq(wood4.size(), 1, "wood absent emits only message")

	# Vendor: open_stock(vendor) + list_page page 0 + outfitter menu.
	var draws: int = e.rng.log.size()
	var vendor := _rsq(j, "site08", 24, 20, "vendor row")
	t.eq(_rng_draws_since(e, draws), [["pick(66)", 44]], "vendor stock rotation draw")
	t.eq(vendor.size(), 2, "vendor STATE + MENU")
	t.eq(_ev(vendor, 0).get("kind", ""), "STATE", "vendor STATE first")
	t.eq(_menu_ids(vendor), ["outfitter"], "vendor outfitter menu")
	var vrows: Array = _ev_data(vendor, 0).get("stock", [])
	t.eq(vrows.size(), 12, "vendor first page 12 rows")
	t.eq(
		vrows[0],
		{
			"no": 1, "item_id": "melee_27", "family": "weapon",
			"name": "Cudgel +2", "cost": 5250, "value": 14,
			"unusable": false,
		},
		"vendor first stock row"
	)
	t.eq(e.s["stock"].size(), 73, "vendor stock size 73")
	t.eq(e.s["shop_page"], 0, "vendor page 0")
	t.is_null(e.s.get("script_ctx", "missing"), "vendor opens no script prompt")

	# filmon special is live since T25: stage0 emits the fixed intro trio.
	_direct_enter(j, "site01")
	var filmon: Variant = e.call_director(
		"scripts", "run_square", {"site": "site01", "x": 10, "y": 16}
	)
	t.is_true(typeof(filmon) == TYPE_ARRAY, "filmon special returns events")
	if typeof(filmon) == TYPE_ARRAY:
		t.eq(filmon.size(), 3, "filmon special three messages")
		t.eq(_msgs(filmon), ["DLG-001", "DLG-002", "DLG-010"], "filmon messages")
	t.eq(e.s["milestone"], 1, "filmon milestone 1")
	t.is_null(e.s.get("script_ctx", "missing"), "filmon leaves no script_ctx")
	Paths.remove_tree(home)


# --- 12c. focused wood / vendor / filmon branch coverage --------------------


func test_wood_special_branch_scenarios() -> void:
	var pair := _fresh("wood_tdd")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave wood tdd")
	var e = j.e
	_direct_enter(j, "site08")
	var first: Variant = e.call_director(
		"scripts", "run_square", {"site": "site08", "x": 15, "y": 3}
	)
	t.eq(
		first,
		[
			{"kind": "STATE", "tick": 0, "data": {"found": "folio_V"}},
			{"kind": "STATE", "tick": 0, "data": {"found": "folio_XIV"}},
			{"kind": "MSG", "tick": 0, "data": {"txt_id": "DLG-070", "fmt": {}}},
			{"kind": "MSG", "tick": 0, "data": {"txt_id": "DLG-071", "fmt": {}}},
		],
		"wood first event stream"
	)
	t.eq(e.s["flags"].get("wood_met", false), true, "wood first sets wood_met")
	t.is_true(Support.held(e, "folio_V"), "wood first gives folio_V")
	t.is_true(Support.held(e, "folio_XIV"), "wood first gives folio_XIV")
	t.is_null(e.s.get("script_ctx", "missing"), "wood first opens no prompt")
	var second: Variant = e.call_director(
		"scripts", "run_square", {"site": "site08", "x": 15, "y": 3}
	)
	t.eq(
		second,
		[
			{"kind": "MSG", "tick": 0, "data": {"txt_id": "DLG-072", "fmt": {}}},
			{"kind": "MSG", "tick": 0, "data": {"txt_id": "DLG-071", "fmt": {}}},
		],
		"wood second event stream"
	)
	_exec(j, [{"verb": "set_flag", "name": "rite57_held", "value": true}])
	var with_rite: Variant = e.call_director(
		"scripts", "run_square", {"site": "site08", "x": 15, "y": 3}
	)
	t.eq(
		with_rite,
		[{"kind": "MSG", "tick": 0, "data": {"txt_id": "DLG-072", "fmt": {}}}],
		"wood with rite57 suppresses DLG-071"
	)
	_exec(j, [{"verb": "infamy", "amount": 1}])
	var absent: Variant = e.call_director(
		"scripts", "run_square", {"site": "site08", "x": 15, "y": 3}
	)
	t.eq(
		absent,
		[{"kind": "MSG", "tick": 0, "data": {"txt_id": "absent", "fmt": {}}}],
		"wood with infamy emits only absent"
	)
	# Infamy branch executes the menu action's tail after the message.
	var tailed: Variant = e.call_director(
		"scripts", "execute",
		{"actions": [
			{"verb": "menu", "id": "wood", "special": "wood"},
			{"verb": "set_flag", "name": "wood.tail", "value": true},
		]}
	)
	t.eq(
		tailed,
		[{"kind": "MSG", "tick": 0, "data": {"txt_id": "absent", "fmt": {}}}],
		"wood absent executes tail"
	)
	t.eq(e.s["flags"].get("wood.tail", false), true, "wood tail set_flag ran")
	Paths.remove_tree(home)


func test_vendor_special_stock_and_tail() -> void:
	var pair := _fresh("vendor_tdd")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave vendor tdd")
	var e = j.e
	_direct_enter(j, "site08")
	var draws: int = e.rng.log.size()
	var res: Variant = e.call_director(
		"scripts", "run_square", {"site": "site08", "x": 24, "y": 20}
	)
	if _is_err(res):
		t.is_true(false, "vendor returned error record: " + str(res))
	else:
		t.is_true(typeof(res) == TYPE_ARRAY, "vendor returns events array")
	if typeof(res) == TYPE_ARRAY:
		var arr: Array = res
		t.eq(arr.size(), 2, "vendor STATE + MENU")
		t.eq(_ev(arr, 0).get("kind", ""), "STATE", "vendor STATE first")
		t.eq(_menu_ids(arr), ["outfitter"], "vendor outfitter menu")
		var rows: Array = _ev_data(arr, 0).get("stock", [])
		t.eq(rows.size(), 12, "vendor 12 stock rows")
		t.eq(
			rows[0],
			{
				"no": 1, "item_id": "melee_27", "family": "weapon",
				"name": "Cudgel +2", "cost": 5250, "value": 14,
				"unusable": false,
			},
			"vendor first stock row"
		)
		t.eq(e.s["stock"].size(), 73, "vendor stock size 73")
		t.eq(e.s["shop_page"], 0, "vendor page 0")
		t.is_null(e.s.get("script_ctx", "missing"), "vendor opens no prompt")
	t.eq(_rng_draws_since(e, draws), [["pick(66)", 44]], "vendor rotation draw")
	# Menu action tail runs after list_page's STATE + MENU.
	var draws2: int = e.rng.log.size()
	var tailed: Variant = e.call_director(
		"scripts", "execute",
		{"actions": [
			{"verb": "menu", "id": "quartermaster", "special": "vendor"},
			{"verb": "msg", "text": "after-vendor"},
		]}
	)
	if _is_err(tailed):
		t.is_true(false, "vendor tail returned error record: " + str(tailed))
	else:
		t.is_true(typeof(tailed) == TYPE_ARRAY, "vendor tail returns events array")
		if typeof(tailed) == TYPE_ARRAY:
			var tarr: Array = tailed
			t.eq(tarr.size(), 3, "vendor tail: STATE + MENU + MSG")
			t.eq(_msgs(tarr), ["after-vendor"], "vendor tail message")
			t.eq(_menu_ids(tarr), ["outfitter"], "vendor tail menu")
	t.eq(_rng_draws_since(e, draws2).size(), 1, "vendor tail stock draw")
	Paths.remove_tree(home)


func test_filmon_special_live_and_tail() -> void:
	var pair := _fresh("filmon_tdd")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave filmon tdd")
	var e = j.e
	_direct_enter(j, "site01")
	var res: Variant = e.call_director(
		"scripts", "run_square", {"site": "site01", "x": 10, "y": 16}
	)
	t.is_true(typeof(res) == TYPE_ARRAY, "filmon run_square returns events")
	if typeof(res) == TYPE_ARRAY:
		t.eq(res.size(), 3, "filmon run_square three events")
		t.eq(_msgs(res), ["DLG-001", "DLG-002", "DLG-010"], "filmon messages")
	t.eq(e.s["flags"], {}, "filmon leaves flags empty")
	t.is_null(e.s.get("script_ctx", "missing"), "filmon leaves no script_ctx")
	t.eq(e.s["milestone"], 1, "filmon milestone 1")
	var with_tail: Variant = e.call_director(
		"scripts", "execute",
		{"actions": [
			{"verb": "menu", "id": "filmon", "special": "filmon"},
			{"verb": "set_flag", "name": "filmon.tail", "value": true},
		]}
	)
	t.is_true(typeof(with_tail) == TYPE_ARRAY, "filmon execute returns events")
	if typeof(with_tail) == TYPE_ARRAY:
		t.eq(with_tail.size(), 3, "filmon tail three events")
		t.eq(
			_msgs(with_tail), ["DLG-001", "DLG-002", "DLG-010"],
			"filmon tail messages"
		)
	t.eq(e.s["flags"].get("filmon.tail", false), true, "filmon tail set_flag ran")
	t.eq(e.s["milestone"], 1, "filmon tail milestone stays 1")
	Paths.remove_tree(home)


# --- 13. voss menu, voss_feat, climax --------------------------------------


func test_voss_menu_feat_and_climax() -> void:
	# Tier 0 talk -> DLG-080 combats Doctor Voss (75) with ending good on_win.
	var pair := _fresh("voss")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave voss")
	var e = j.e
	var enter := _direct_enter(j, "site09", "site09 enter")
	t.eq(_ev_data(enter, 1).get("menu_id", ""), "site", "site09 enter menu")
	t.eq(e.s["flags"]["fastness_reached"], true, "site09 fastness flag")
	t.eq(e.s["quest_score"], 7, "fastness score 8*100//112")
	var voss := _rsq(j, "site09", 27, 12, "voss row")
	t.eq(_menu_ids(voss), ["voss"], "voss menu")
	var vctx: Dictionary = e.s["script_ctx"]
	t.eq(vctx["id"], "voss", "voss ctx id")
	t.eq(vctx["special"], "voss", "voss special")
	t.eq(
		vctx["options"],
		[
			{"label": "Fight", "choice": {"action": "fight"}},
			{"label": "Talk", "choice": {"action": "talk"}},
			{"label": "Perform a feat", "choice": {"action": "perform a feat"}},
		],
		"voss options"
	)
	var talk0 := _choose(j, 2, "voss talk tier0")
	t.eq(_msgs(talk0), ["DLG-080", "menace"], "voss talk tier0 messages")
	t.eq(_menu_ids(talk0), ["encounter"], "voss talk tier0 encounter menu")
	t.eq(e.s["phase"], "encounter", "voss talk tier0 phase")
	var c: Dictionary = e.s["combat"]
	t.eq(c["foes"].size(), 1, "voss talk one foe")
	t.eq(c["foes"][0]["menace_id"], 75, "voss talk foe 75")
	t.eq(c["on_win"], [{"verb": "ending", "kind": "good"}], "voss talk on_win")
	t.is_null(e.s.get("script_ctx", "missing"), "voss talk ctx cleared")
	Paths.remove_tree(home)

	# Tier 1 and tier 3 talk messages (no combat).
	var pair2 := _fresh("voss_tiers")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave voss tiers")
	var e2 = j2.e
	_direct_enter(j2, "site09")
	_exec(j2, [{"verb": "infamy", "amount": 1}])
	_rsq(j2, "site09", 27, 12, "voss tier1 open")
	var talk1 := _choose(j2, 2, "voss talk tier1")
	t.eq(_msgs(talk1), ["DLG-081"], "tier1 talk DLG-081")
	t.eq(_menu_ids(talk1), ["site"], "tier1 talk site menu")
	_exec(j2, [{"verb": "infamy", "amount": 2}])
	_rsq(j2, "site09", 27, 12, "voss tier3 open")
	var talk3 := _choose(j2, 2, "voss talk tier3")
	t.eq(_msgs(talk3), ["DLG-082"], "tier3 talk DLG-082")
	t.eq(_menu_ids(talk3), ["site"], "tier3 talk site menu")
	Paths.remove_tree(home2)

	# Fight option -> encounter foe 75 ending good; leave action falls through.
	var pair3 := _fresh("voss_fight")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "leave voss fight")
	var e3 = j3.e
	_direct_enter(j3, "site09")
	_rsq(j3, "site09", 27, 12, "voss fight open")
	var fight := _choose(j3, 1, "voss fight")
	t.eq(_msgs(fight), ["menace"], "voss fight menace")
	t.eq(_menu_ids(fight), ["encounter"], "voss fight encounter")
	t.eq(e3.s["phase"], "encounter", "voss fight phase")
	t.eq(e3.s["combat"]["foes"][0]["menace_id"], 75, "voss fight foe 75")
	t.eq(e3.s["combat"]["on_win"], [{"verb": "ending", "kind": "good"}], "voss fight on_win")
	Paths.remove_tree(home3)

	# voss_feat menu labels/choices; feat 57 without rite -> DLG-083; other feat -> DLG-084.
	var pair4 := _fresh("voss_feat_none")
	var j4 = pair4[0]
	var home4: String = pair4[1]
	_muster(j4)
	_do(j4, "post.leave", {}, "leave voss feat")
	var e4 = j4.e
	_direct_enter(j4, "site09")
	_rsq(j4, "site09", 27, 12, "voss feat open")
	var feat_menu := _choose(j4, 3, "voss perform feat")
	t.eq(_menu_ids(feat_menu), ["voss_feat"], "voss_feat menu")
	var fctx: Dictionary = e4.s["script_ctx"]
	t.eq(fctx["id"], "voss_feat", "voss_feat ctx id")
	t.eq(fctx["special"], "voss_feat", "voss_feat special")
	t.eq(
		fctx["options"],
		[
			{"label": "Thermal Lancet 1", "choice": {"feat": 5}},
			{"label": "Revivification", "choice": {"feat": 44}},
			{"label": "Counter-Talisman Rites", "choice": {"feat": 49}},
			{"label": "Supply-Line Recall", "choice": {"feat": 54}},
			{"label": "The Calling", "choice": {"feat": 57}},
		],
		"voss_feat options"
	)
	t.eq(
		_menu_to(feat_menu, "voss_feat").get("slots", []).size(), 5, "voss_feat 5 slots"
	)
	var feat57_no := _choose(j4, 5, "voss feat 57 no rite")
	t.eq(_msgs(feat57_no), ["DLG-083"], "feat 57 without rite DLG-083")
	t.eq(_menu_ids(feat57_no), ["site"], "feat 57 no rite site menu")
	_rsq(j4, "site09", 27, 12, "voss feat reopen")
	_choose(j4, 3, "voss perform feat again")
	var feat5 := _choose(j4, 1, "voss feat 5")
	t.eq(_msgs(feat5), ["DLG-084"], "other feat DLG-084")
	t.eq(_menu_ids(feat5), ["site"], "other feat site menu")
	Paths.remove_tree(home4)

	# Mesmerist grants rite 57 -> voss_feat 57 --> climax menu -> ending combat.
	var pair5 := _fresh("voss_climax")
	var j5 = pair5[0]
	var home5: String = pair5[1]
	_muster(j5)
	_do(j5, "post.leave", {}, "leave climax")
	var e5 = j5.e
	_direct_enter(j5, "site04")
	_rsq(j5, "site04", 26, 5, "mesmerist row for climax")
	var m_talk := _choose(j5, 1, "mesmerist talk for climax")
	t.eq(_msgs(m_talk), ["DLG-047"], "mesmerist talk message")
	t.eq(e5.s["flags"]["rite57_held"], true, "rite57 held")
	_direct_enter(j5, "site09")
	_rsq(j5, "site09", 27, 12, "voss row for climax")
	_choose(j5, 3, "voss perform feat for climax")
	var mp_before: int = e5.s["roster"][0]["mp_cur"]
	var feat57 := _choose(j5, 5, "voss feat 57 success")
	t.eq(_msgs(feat57), ["DLG-085"], "feat 57 emits DLG-085")
	t.eq(_menu_ids(feat57), ["climax"], "feat 57 serves climax menu")
	var clctx: Dictionary = e5.s["script_ctx"]
	t.eq(clctx["id"], "climax", "climax ctx id")
	t.eq(clctx["special"], "climax", "climax special")
	t.eq(clctx["tail"], [], "climax tail empty")
	t.eq(
		clctx["options"],
		[
			{"label": "Fight Doctor Voss", "choice": {"ending": "good", "foes": [76]}},
			{"label": "Fight Lord Wood", "choice": {"ending": "evil", "foes": [74]}},
		],
		"climax options"
	)
	t.eq(e5.s["flags"]["climax"], true, "climax flag")
	t.eq(e5.s["roster"][0]["mp_cur"], mp_before - 4, "feat 57 deducts 4 mp")
	t.eq(e5.s["roster"][0]["spent_mp"], true, "feat 57 sets spent_mp")
	var good := _choose(j5, 1, "climax fight doctor voss")
	t.eq(_msgs(good), ["menace"], "climax good menace")
	t.eq(_menu_ids(good), ["encounter"], "climax good encounter")
	t.eq(e5.s["phase"], "encounter", "climax good phase")
	t.eq(e5.s["combat"]["foes"][0]["menace_id"], 76, "climax good foe 76")
	t.eq(e5.s["combat"]["on_win"], [{"verb": "ending", "kind": "good"}], "climax good on_win")
	t.is_null(e5.s.get("script_ctx", "missing"), "climax good ctx cleared")
	Paths.remove_tree(home5)

	# climax handler direct: clears active combat, returns prompt, option 2 evil;
	# non-site09 require fails.
	var pair6 := _fresh("climax_handler")
	var j6 = pair6[0]
	var home6: String = pair6[1]
	_muster(j6)
	_do(j6, "post.leave", {}, "leave climax handler")
	var e6 = j6.e
	_direct_enter(j6, "site09")
	_rsq(j6, "site09", 27, 12, "voss row for climax handler")
	_choose(j6, 2, "voss talk tier0 for climax handler")
	t.is_true(e6.s["combat"] != null, "combat active before climax")
	t.eq(e6.s["phase"], "encounter", "phase encounter before climax")
	var cl_res: Variant = e6.call_director("scripts", "climax", {})
	t.is_true(typeof(cl_res) == TYPE_ARRAY, "climax returns events")
	if typeof(cl_res) == TYPE_ARRAY:
		t.eq(_msgs(cl_res), ["DLG-085"], "climax emits DLG-085")
		t.eq(_menu_ids(cl_res), ["climax"], "climax prompt menu")
	t.is_null(e6.s["combat"], "climax clears combat")
	t.eq(e6.s["phase"], "site", "climax resets phase site")
	t.eq(e6.s["flags"]["climax"], true, "climax flag set")
	var evil := _choose(j6, 2, "climax fight lord wood")
	t.eq(_menu_ids(evil), ["encounter"], "climax evil encounter")
	t.eq(e6.s["combat"]["foes"][0]["menace_id"], 74, "climax evil foe 74")
	t.eq(e6.s["combat"]["on_win"], [{"verb": "ending", "kind": "evil"}], "climax evil on_win")
	Paths.remove_tree(home6)

	var pair7 := _fresh("climax_distance")
	var j7 = pair7[0]
	var home7: String = pair7[1]
	_muster(j7)
	_do(j7, "post.leave", {}, "leave distance")
	var e7 = j7.e
	var far: Variant = e7.call_director("scripts", "climax", {})
	t.is_true(_is_err(far), "climax outside site09 error")
	t.eq(_err_reason(far), "runtime_no_noticeable_effect_at_this_distance", "climax distance reason")
	t.is_true(not e7.s["flags"].has("climax"), "climax flag not set on error")
	t.is_null(e7.s.get("script_ctx", "missing"), "climax error leaves ctx null")
	Paths.remove_tree(home7)


# --- 14. site10 hermit broth second bowl reveal ----------------------------


func test_site10_hermit_broth_second_bowl_and_no_broth_error() -> void:
	var pair := _fresh("hermit")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave hermit")
	var e = j.e
	_direct_enter(j, "site10")
	for i in 11:
		var step := _do(j, "site.move", {"dir": "N"}, "hermit N " + str(i + 1))
		if i == 10:
			t.eq(_menu_ids(step), ["hermit"], "11th N hermit menu")
	t.eq(e.s["world"]["pos"], [15, 12], "at hermit square")
	var hctx: Dictionary = e.s["script_ctx"]
	t.eq(hctx["id"], "hermit", "hermit ctx id")
	t.eq(hctx["special"], "hermit", "hermit special")
	t.eq(
		hctx["options"],
		[
			{"label": "Sit", "choice": {"action": "sit"}},
			{"label": "Leave", "choice": {"action": "leave"}},
		],
		"hermit options"
	)
	t.eq(
		_menu_ids(_do(j, "menu.return", {}, "menu.return hermit")),
		["hermit"], "menu.return re-serves hermit"
	)
	var sit := _choose(j, 1, "hermit sit")
	t.eq(_menu_ids(sit), ["broth"], "sit serves broth menu")
	var bctx: Dictionary = e.s["script_ctx"]
	t.eq(bctx["id"], "broth", "broth ctx id")
	t.eq(bctx["special"], "broth", "broth special")
	t.eq(
		bctx["options"],
		[
			{"label": "Brawn", "choice": {"attr": "str"}},
			{"label": "Wit", "choice": {"attr": "int"}},
			{"label": "Nerve", "choice": {"attr": "dex"}},
			{"label": "Vigor", "choice": {"attr": "con"}},
			{"label": "Charm", "choice": {"attr": "cha"}},
		],
		"broth options"
	)
	var str_before: Array = []
	for m in e.s["roster"]:
		str_before.append(int(m["attrs"]["str"]))
	var broth1 := _choose(j, 1, "broth brawn")
	t.eq(_states_data(broth1), [{"broth": "str"}], "broth state delta")
	t.eq(_menu_ids(broth1), ["second_bowl"], "broth serves second_bowl menu")
	t.eq(e.s["flags"]["bowls_used"], 1, "bowls_used 1")
	t.eq(e.s["flags"]["hermit_done"], true, "hermit_done flag")
	t.is_true(not e.s["flags"].has("hermit_revealed"), "not revealed yet")
	for m in e.s["roster"]:
		t.eq(
			int(m["attrs"]["str"]),
			int(str_before[int(m["id"]) - 1]) + 1,
			"broth str +1 member " + str(m["id"])
		)
	var sbctx: Dictionary = e.s["script_ctx"]
	t.eq(sbctx["id"], "second_bowl", "second_bowl ctx id")
	t.eq(sbctx["special"], "second_bowl", "second_bowl special")
	t.eq(
		sbctx["options"],
		[
			{"label": "Another bowl of the same broth", "choice": {"action": "another"}},
			{"label": "Later", "choice": {"action": "later"}},
		],
		"second_bowl options"
	)
	var another := _choose(j, 1, "second bowl another")
	t.eq(
		_states_data(another), [{"broth": "str"}], "another bowl state delta"
	)
	t.eq(_msgs(another), ["DLG-090"], "another bowl reveals hermit DLG-090")
	t.eq(_menu_ids(another), ["site"], "another bowl site menu")
	t.eq(e.s["flags"]["bowls_used"], 2, "bowls_used 2")
	t.eq(e.s["flags"]["hermit_revealed"], true, "hermit_revealed flag")
	for m in e.s["roster"]:
		t.eq(
			int(m["attrs"]["str"]),
			int(str_before[int(m["id"]) - 1]) + 2,
			"second broth str +2 member " + str(m["id"])
		)
	# Revisit exhausted hermit square: emits DLG-090, no menu.
	_do(j, "site.move", {"dir": "S"}, "step off hermit")
	var back := _do(j, "site.move", {"dir": "N"}, "step back hermit")
	t.eq(back.size(), 2, "exhausted hermit MAP + MSG only")
	t.eq(_ev(back, 0).get("kind", ""), "MAP", "exhausted hermit MAP first")
	t.eq(_msgs(back), ["DLG-090"], "exhausted hermit DLG-090")
	t.is_null(e.s.get("script_ctx", "missing"), "exhausted hermit no ctx")
	Paths.remove_tree(home)

	# Later path: one bowl, leave, revisit; second bowl exhausts without repeat DLG.
	var pair2 := _fresh("hermit_later")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	_do(j2, "post.leave", {}, "leave hermit later")
	var e2 = j2.e
	_direct_enter(j2, "site10")
	for _i in 11:
		_do(j2, "site.move", {"dir": "N"}, "hermit later N")
	_choose(j2, 1, "hermit later sit")
	_choose(j2, 1, "hermit later brawn")
	var later := _choose(j2, 2, "second bowl later")
	t.eq(_msgs(later), ["DLG-090"], "later reveals DLG-090")
	t.eq(_menu_ids(later), ["site"], "later site menu")
	t.eq(e2.s["flags"]["hermit_revealed"], true, "later reveals flag")
	t.eq(e2.s["flags"]["bowls_used"], 1, "later keeps bowls_used 1")
	t.is_null(e2.s.get("script_ctx", "missing"), "later clears ctx")
	# Revisit hermit menu (bowls remain), choose Leave.
	_do(j2, "site.move", {"dir": "S"}, "later step off")
	var revisit := _do(j2, "site.move", {"dir": "N"}, "later step back")
	t.eq(_menu_ids(revisit), ["hermit"], "revisit hermit menu still open")
	var hleave := _choose(j2, 2, "hermit leave")
	t.eq(_menu_ids(hleave), ["site"], "hermit leave site menu")
	t.eq(e2.s["flags"]["bowls_used"], 1, "leave keeps bowls_used 1")
	# Second sitting: broth exhausts; already-revealed => no second DLG-090.
	_do(j2, "site.move", {"dir": "S"}, "exhaust step off")
	_do(j2, "site.move", {"dir": "N"}, "exhaust step back")
	_choose(j2, 1, "exhaust sit")
	var con_second := _choose(j2, 4, "broth vigor second")
	t.eq(
		_states_data(con_second), [{"broth": "con"}], "second sitting con delta"
	)
	t.eq(_msgs(con_second), [], "reveal once emits no repeat DLG-090")
	t.eq(_menu_ids(con_second), ["site"], "exhausted broth site menu")
	t.eq(e2.s["flags"]["bowls_used"], 2, "bowls_used 2 after second sitting")
	# Direct helper: broth beyond bowls -> error record; reveal_hermit no-op [].
	var over: Variant = e2.call_director("scripts", "broth", {"attr": "str"})
	t.is_true(_is_err(over), "broth over limit error record")
	t.eq(_err_reason(over), "runtime_no_broth_remains", "broth over limit reason")
	var reveal_again: Variant = e2.call_director("scripts", "reveal_hermit", {})
	t.eq(reveal_again, [], "reveal_hermit already revealed returns []")
	Paths.remove_tree(home2)

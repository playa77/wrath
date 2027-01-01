# Version: 0.2.0 | 2026-12-31
## Quests director tests (Task 25): port of src/cradle/engine/quests.py —
## filmon_consult staging/milestone, debrief ratings, update_score formula,
## infamy tiers/gate matrix (shrine +2, statues +1 ×3, key bypass), Wood
## absence, Voss talk tiers, and good/evil endings (rewards, labels,
## idempotence, malformed kinds, forfeit, living-party filter).
## All expectations are Python-oracle verified (seed 7).
##
## All game state is established through production commands (Doc 2 §12a) and
## the documented script-action contract: no direct e.s writes. Internal
## non-verb handlers are called through e.call_director matching the Task 24
## precedent:
## - sites.enter via e.call_director("sites","enter", {"site": ...}) to reach
##   sites whose trail routes cross random encounters/T26 wipe paths without
##   obscuring the quest contracts.
## - scripts.run_square / scripts.execute via e.call_director to invoke
##   specific content rows and DSL actions (filmon, shrine, statues, wood,
##   voss, ending, set_flag, give_item, damage, infamy, treasure); resulting
##   menus are settled through production site.choose / menu.choose dispatch.
## - post.debrief / post.distribute / post.infirmary remain dispatched verbs.
##
## Runtime-locked branches (implemented exactly, no production path in T25):
## - ending via combat victory over Doctor Voss/Lord Wood delegates tone/foe
##   combat (T21) and calls the `ending` DSL action; the combat route itself is
##   exercised structurally in Task 24's voss/climax tests, and end_game is
##   driven directly here through the same scripts.execute contract.
## - tribunal.judge after a party wipe in a script damage action is T26-locked
##   (returns runtime_module_not_ported); damage tests keep a living member.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const PyJson := preload("res://sim/py_json.gd")
const Quests := preload("res://sim/directors/quests.gd")
const Support := preload("res://sim/support.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t25-%s-%d-%d" % [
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


func _states_data(res: Array) -> Array:
	var out: Array = []
	for ev in res:
		if typeof(ev) == TYPE_DICTIONARY and ev.get("kind", "") == "STATE":
			out.append(ev["data"])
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


func _expected_score(e) -> int:
	var flags: Dictionary = e.s["flags"]
	var weights: Dictionary = e.rules["score_weights"]
	var raw := 0
	var total := 0
	for k in weights:
		var w: int = int(weights[k])
		total += w
		if (
			bool(flags.get(k, false))
			or (
				k == "ending"
				and (
					bool(flags.get("ending_good", false))
					or bool(flags.get("ending_evil", false))
				)
			)
		):
			raw += w
	return mini(100, PyCompat.py_floor_div(raw * 100, total))


# --- 1. Director identity + filmon staging order and milestone max --------


func test_filmon_consult_staging_order_and_milestone_max() -> void:
	var pair := _fresh("filmon")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	t.eq(Quests.DIRECTOR_NAME, "quests", "quests DIRECTOR_NAME")
	_muster(j)
	_do(j, "post.leave", {}, "leave filmon")
	_direct_enter(j, "site01")
	t.eq(e.s.get("milestone", -1), 0, "fresh milestone 0")
	var f0 := _rsq(j, "site01", 10, 16, "filmon stage0")
	t.eq(f0.size(), 3, "filmon stage0 three messages")
	t.eq(_msgs(f0), ["DLG-001", "DLG-002", "DLG-010"], "filmon stage0 ids")
	t.eq(
		_ev_data(f0, 0),
		{"txt_id": "DLG-001", "fmt": {}},
		"filmon first MSG shape"
	)
	t.eq(
		_ev_data(f0, 2),
		{"txt_id": "DLG-010", "fmt": {}},
		"filmon third MSG shape"
	)
	t.eq(e.s["milestone"], 1, "filmon stage0 milestone 1")
	t.is_null(e.s.get("script_ctx", "missing"), "filmon opens no prompt")

	var keys := [
		"kilmor_found", "funeral_done", "met_priestess",
		"drowned_gate_entered", "wood_met",
	]
	var dlg := ["DLG-011", "DLG-012", "DLG-013", "DLG-014", "DLG-015"]
	for i in keys.size():
		_exec(j, [{"verb": "set_flag", "name": keys[i]}], "set " + keys[i])
		var res := _rsq(j, "site01", 10, 16, "filmon " + keys[i])
		t.eq(
			_msgs(res), ["DLG-001", "DLG-002", dlg[i]],
			"filmon stage %d ids" % [i + 1]
		)
		t.eq(e.s["milestone"], i + 2, "filmon stage %d milestone" % [i + 1])

	# Clearing a flag lowers the stage but milestone stays at its maximum.
	_exec(j, [{"verb": "set_flag", "name": "wood_met", "value": false}], "clear wood")
	var back := _rsq(j, "site01", 10, 16, "filmon wood cleared")
	t.eq(_msgs(back), ["DLG-001", "DLG-002", "DLG-014"], "filmon stage4 after clear")
	t.eq(e.s["milestone"], 6, "milestone max keeps 6")

	# Direct handler returns the same three-message contract (tick 0).
	var direct: Variant = e.call_director("quests", "filmon_consult", {})
	t.is_true(typeof(direct) == TYPE_ARRAY, "filmon_consult returns array")
	if typeof(direct) == TYPE_ARRAY:
		t.eq(_msgs(direct), ["DLG-001", "DLG-002", "DLG-014"], "direct filmon ids")
	Paths.remove_tree(home)


# --- 2. update_score formula, anchors and debrief rating bands ------------


func test_score_anchors_and_debrief_ratings() -> void:
	# Production site scripts: shrine pray, resonator take, wood special.
	var pair := _fresh("score_prod")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave score")
	var e = j.e
	_direct_enter(j, "site01")
	_rsq(j, "site01", 15, 15, "shrine open")
	_choose(j, 3, "shrine pray")
	t.eq(e.s["flags"].get("shrine_boon", false), true, "shrine_boon flag")
	t.eq(e.s["quest_score"], 1, "score anchor 2*100//112 == 1")
	_rsq(j, "site01", 2, 2, "resonator open")
	_choose(j, 1, "resonator take")
	t.eq(e.s["flags"].get("resonator_held", false), true, "resonator_held flag")
	t.eq(e.s["quest_score"], 5, "score anchor 6*100//112 == 5")
	_direct_enter(j, "site08")
	var wood := _rsq(j, "site08", 15, 3, "wood score row")
	t.eq(_msgs(wood), ["DLG-070", "DLG-071"], "wood row messages")
	t.eq(e.s["flags"].get("wood_met", false), true, "wood_met flag")
	t.eq(e.s["quest_score"], 12, "score anchor 14*100//112 == 12")
	t.eq(e.s["quest_score"], _expected_score(e), "formula matches anchor")
	Paths.remove_tree(home)

	# Debrief ratings at every band plus the exact 19/20 boundary and fmt.
	var cases := [
		[[], 0, "raw volunteers", 0],
		[["shrine_boon"], 1, "raw volunteers", 1],
		[
			["kilmor_found", "funeral_done", "met_priestess"],
			21, "promising column", 21
		],
		[
			[
				"kilmor_found", "funeral_done", "met_priestess",
				"drowned_gate_entered", "wood_met", "shrine_boon", "sun_key",
			],
			41, "average — an adequate column, so far", 41
		],
		[
			[
				"kilmor_found", "funeral_done", "met_priestess",
				"drowned_gate_entered", "wood_met", "fastness_reached",
				"ending_good",
			],
			60, "seasoned explorers", 60
		],
		[
			[
				"kilmor_found", "funeral_done", "met_priestess",
				"drowned_gate_entered", "wood_met", "fastness_reached",
				"ending_good", "shrine_boon", "resonator_held", "sun_key",
				"drowned_key", "sun_gem", "sun_seen",
			],
			80, "plateau-famous", 80
		],
		[
			[
				"kilmor_found", "funeral_done", "met_priestess",
				"drowned_gate_entered", "wood_met", "fastness_reached",
				"ending_good", "shrine_boon", "resonator_held", "sun_key",
				"drowned_key", "sun_gem", "sun_seen", "hermit_done",
				"drake_apex", "rite57_held", "wrestled",
			],
			100, "legend of the Cradle", 100
		],
	]
	for c in cases:
		var pair_b := _fresh("debrief_%d" % [c[3]])
		var jb = pair_b[0]
		var home_b: String = pair_b[1]
		_muster(jb, "debrief muster")
		var eb = jb.e
		if not (c[0] as Array).is_empty():
			var acts: Array = []
			for flag in c[0]:
				acts.append({"verb": "set_flag", "name": flag})
			_exec(jb, acts, "debrief flags")
		var draws: int = eb.rng.log.size()
		var res := _do(jb, "post.debrief", {}, "debrief score " + str(c[3]))
		t.eq(res.size(), 1, "debrief one event")
		t.eq(_ev(res, 0).get("kind", ""), "MSG", "debrief MSG kind")
		t.eq(
			_ev_data(res, 0),
			{"txt_id": c[2], "fmt": {"score": c[3]}},
			"debrief data score " + str(c[3])
		)
		t.eq(eb.s["quest_score"], c[1], "debrief updated score " + str(c[3]))
		t.eq(eb.s["quest_score"], _expected_score(eb), "formula " + str(c[3]))
		t.eq(_rng_draws_since(eb, draws), [], "debrief consumes no RNG")
		# Repeated debrief is identical (same data, no RNG).
		var res2 := _do(jb, "post.debrief", {}, "debrief repeat " + str(c[3]))
		t.eq(_ev_data(res2, 0), _ev_data(res, 0), "debrief repeat data")
		t.eq(_rng_draws_since(eb, draws), [], "debrief repeat no RNG")
		# Direct handler accepts arbitrary kwargs like Python def debrief(**a).
		var direct: Variant = eb.call_director(
			"quests", "debrief", {"ignored": 1}
		)
		t.is_true(typeof(direct) == TYPE_ARRAY, "direct debrief array")
		if typeof(direct) == TYPE_ARRAY:
			t.eq(_ev_data(direct, 0), _ev_data(res, 0), "direct debrief data")
		Paths.remove_tree(home_b)


# --- 3. Infamy gates: shrine +2, statues +1 ×3, key bypass ---------------


func test_shrine_and_statue_infamy_tiers_and_gate_matrix() -> void:
	# Tier 0: gate refused, knock DLG-062, move N rejected with DLG-062 text.
	var pair := _fresh("gate_t0")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave gate t0")
	var e = j.e
	var enter0 := _direct_enter(j, "site07")
	t.eq(_menu_ids(enter0), ["drowned_gate"], "tier0 gate menu")
	_rsq(j, "site07", 15, 22, "reopen gate t0")
	var knock0 := _choose(j, 2, "knock tier0")
	t.eq(_msgs(knock0), ["DLG-062"], "tier0 knock DLG-062")
	t.eq(_menu_ids(knock0), ["site"], "tier0 returns site menu")
	t.eq(e.s["expedition"]["infamy"], 0, "tier0 infamy 0")
	t.eq(
		e.call_director("quests", "infamy_tier", {}), 0, "tier0 infamy_tier 0"
	)
	t.is_true(not e.s["flags"].has("drowned_gate_entered"), "tier0 no entry flag")
	t.eq(e.s["world"]["sites"]["site07"]["gate_open"], false, "tier0 gate closed")
	_expect_error(
		j, "site.move", {"dir": "N"}, e.text("DLG-062"), "tier0 move N gate gate"
	)
	Paths.remove_tree(home)

	# Tier 1: shrine Destroy adds +2 infamy (infamy 2 -> tier 1), knock DLG-063.
	var pair1 := _fresh("gate_t1")
	var j1 = pair1[0]
	var home1: String = pair1[1]
	_muster(j1)
	_do(j1, "post.leave", {}, "leave gate t1")
	var e1 = j1.e
	_direct_enter(j1, "site01")
	_rsq(j1, "site01", 15, 15, "shrine open t1")
	var destroy1 := _choose(j1, 2, "shrine destroy")
	t.eq(_menu_ids(destroy1), ["site"], "shrine destroy returns site menu")
	t.eq(e1.s["flags"]["shrine_destroyed"], true, "shrine_destroyed flag")
	t.eq(e1.s["expedition"]["infamy"], 2, "shrine destroy +2 infamy")
	t.eq(e1.call_director("quests", "infamy_tier", {}), 1, "infamy 2 tier 1")
	# Revisiting the shrine after destruction adds no further infamy.
	_rsq(j1, "site01", 15, 15, "shrine reopen t1")
	_choose(j1, 2, "shrine destroy again")
	t.eq(e1.s["expedition"]["infamy"], 2, "shrine destroy once only")
	_direct_enter(j1, "site07")
	var knock1 := _choose(j1, 2, "knock tier1")
	t.eq(_msgs(knock1), ["DLG-063"], "tier1 knock DLG-063")
	t.is_true(not e1.s["flags"].has("drowned_gate_entered"), "tier1 no entry")
	t.eq(e1.s["world"]["sites"]["site07"]["gate_open"], false, "tier1 gate closed")
	Paths.remove_tree(home1)

	# Tier 3: +1 statue break reaches infamy 3; re-break is once-gated.
	var pair3 := _fresh("gate_t3")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "leave gate t3")
	var e3 = j3.e
	_direct_enter(j3, "site01")
	_rsq(j3, "site01", 15, 15, "shrine open t3")
	_choose(j3, 2, "shrine destroy t3")
	t.eq(e3.s["expedition"]["infamy"], 2, "t3 infamy 2")
	_direct_enter(j3, "site06")
	var statue := _rsq(j3, "site06", 8, 12, "statue row")
	t.eq(_menu_ids(statue), ["statue"], "statue menu")
	var broke := _choose(j3, 2, "statue break")
	t.eq(_menu_ids(broke), ["site"], "statue break returns site menu")
	t.eq(e3.s["expedition"]["infamy"], 3, "statue break +1 infamy")
	t.eq(e3.call_director("quests", "infamy_tier", {}), 3, "infamy 3 tier 3")
	t.eq(e3.s["flags"]["statue_8"], true, "statue_8 once flag")
	var revisit := _rsq(j3, "site06", 8, 12, "statue revisit")
	t.eq(revisit, [], "statue once-gated")
	t.eq(e3.s["expedition"]["infamy"], 3, "revisit no infamy")
	_direct_enter(j3, "site07")
	var knock3 := _choose(j3, 2, "knock tier3")
	t.eq(_msgs(knock3), ["DLG-064"], "tier3 knock DLG-064")
	t.eq(_menu_ids(knock3), ["site"], "tier3 site menu")
	t.eq(e3.s["flags"]["drowned_gate_entered"], true, "tier3 entry flag")
	t.eq(e3.s["world"]["sites"]["site07"]["gate_open"], true, "tier3 gate open")
	Paths.remove_tree(home3)

	# Key bypass: sun_key + drowned_key opens at infamy 0 with DLG-065.
	var pairk := _fresh("gate_key")
	var jk = pairk[0]
	var homek: String = pairk[1]
	_muster(jk)
	_do(jk, "post.leave", {}, "leave gate key")
	var ek = jk.e
	_direct_enter(jk, "site05")
	var sun := _rsq(jk, "site05", 6, 3, "sun key stash")
	t.eq(_states_data(sun), [{"found": "sun_key"}], "sun_key given")
	t.eq(ek.s["flags"].get("sun_key", false), true, "sun_key flag")
	_direct_enter(jk, "site02")
	var drowned := _rsq(jk, "site02", 3, 21, "drowned key stash")
	t.eq(_states_data(drowned), [{"found": "drowned_key"}], "drowned_key given")
	t.eq(ek.s["flags"].get("drowned_key", false), true, "drowned_key flag")
	_direct_enter(jk, "site07")
	var lockk := _choose(jk, 3, "try lock with key")
	t.eq(_msgs(lockk), ["DLG-065"], "key lock DLG-065")
	t.eq(ek.s["flags"]["drowned_gate_entered"], true, "key entry flag")
	t.eq(ek.s["world"]["sites"]["site07"]["gate_open"], true, "key gate open")
	t.eq(ek.s["expedition"]["infamy"], 0, "key path infamy 0")
	t.eq(ek.call_director("quests", "infamy_tier", {}), 0, "key path tier 0")
	Paths.remove_tree(homek)


# --- 4. Wood special dialogue state and infamy absence --------------------


func test_wood_absence_and_dialogue_tiers() -> void:
	var pair := _fresh("wood")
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
		"wood first gives folios"
	)
	t.eq(_msgs(wood1), ["DLG-070", "DLG-071"], "wood first messages")
	t.eq(e.s["flags"].get("wood_met", false), true, "wood_met flag")
	t.is_true(Support.held(e, "folio_V"), "folio V held")
	t.is_true(Support.held(e, "folio_XIV"), "folio XIV held")
	t.eq(e.s["quest_score"], 7, "wood_met score 8*100//112")
	var wood2 := _rsq(j, "site08", 15, 3, "wood second")
	t.eq(_msgs(wood2), ["DLG-072", "DLG-071"], "wood second messages")
	_exec(j, [{"verb": "set_flag", "name": "rite57_held"}], "set rite57")
	var wood3 := _rsq(j, "site08", 15, 3, "wood third")
	t.eq(_msgs(wood3), ["DLG-072"], "wood third suppresses DLG-071")
	_exec(j, [{"verb": "infamy", "amount": 1}], "wood infamy")
	t.eq(e.s["expedition"]["infamy"], 1, "wood infamy 1")
	var wood4 := _rsq(j, "site08", 15, 3, "wood absent")
	t.eq(wood4.size(), 1, "wood absent one message")
	t.eq(_msgs(wood4), ["absent"], "wood absent emits only absent")
	Paths.remove_tree(home)


# --- 5. Voss talk tiers 0/1/3 ---------------------------------------------


func test_voss_talk_tiers_dialogue_and_combat() -> void:
	# Tier 0: DLG-080 then combat with Doctor Voss (75), ending good on_win.
	var pair0 := _fresh("voss_t0")
	var j0 = pair0[0]
	var home0: String = pair0[1]
	_muster(j0)
	_do(j0, "post.leave", {}, "leave voss t0")
	var e0 = j0.e
	_direct_enter(j0, "site09")
	t.eq(e0.s["flags"].get("fastness_reached", false), true, "fastness flag")
	t.eq(e0.s["quest_score"], 7, "fastness score 7")
	_rsq(j0, "site09", 27, 12, "voss row t0")
	var talk0 := _choose(j0, 2, "voss talk tier0")
	t.eq(_msgs(talk0), ["DLG-080", "menace"], "tier0 talk messages")
	t.eq(_menu_ids(talk0), ["encounter"], "tier0 talk encounter menu")
	t.eq(e0.s["phase"], "encounter", "tier0 phase encounter")
	var c0: Dictionary = e0.s["combat"]
	t.eq(c0["foes"].size(), 1, "tier0 one foe")
	t.eq(c0["foes"][0]["menace_id"], 75, "tier0 foe 75")
	t.eq(c0["on_win"], [{"verb": "ending", "kind": "good"}], "tier0 on_win good")
	t.is_null(e0.s.get("script_ctx", "missing"), "tier0 ctx cleared")
	Paths.remove_tree(home0)

	# Tier 1: DLG-081 only, no combat, returns site menu.
	var pair1 := _fresh("voss_t1")
	var j1 = pair1[0]
	var home1: String = pair1[1]
	_muster(j1)
	_do(j1, "post.leave", {}, "leave voss t1")
	var e1 = j1.e
	_direct_enter(j1, "site09")
	_exec(j1, [{"verb": "infamy", "amount": 1}], "voss infamy 1")
	t.eq(e1.call_director("quests", "infamy_tier", {}), 1, "tier1 value")
	_rsq(j1, "site09", 27, 12, "voss row t1")
	var talk1 := _choose(j1, 2, "voss talk tier1")
	t.eq(_msgs(talk1), ["DLG-081"], "tier1 talk DLG-081")
	t.eq(_menu_ids(talk1), ["site"], "tier1 returns site menu")
	t.eq(e1.s["phase"], "site", "tier1 stays site")
	t.eq(e1.s["combat"], null, "tier1 no combat")
	t.is_null(e1.s.get("script_ctx", "missing"), "tier1 ctx cleared")
	Paths.remove_tree(home1)

	# Tier 3: DLG-082 only, no combat; infamy 3 is the tier boundary.
	var pair3 := _fresh("voss_t3")
	var j3 = pair3[0]
	var home3: String = pair3[1]
	_muster(j3)
	_do(j3, "post.leave", {}, "leave voss t3")
	var e3 = j3.e
	_direct_enter(j3, "site09")
	_exec(j3, [{"verb": "infamy", "amount": 3}], "voss infamy 3")
	t.eq(e3.call_director("quests", "infamy_tier", {}), 3, "tier3 value")
	_rsq(j3, "site09", 27, 12, "voss row t3")
	var talk3 := _choose(j3, 2, "voss talk tier3")
	t.eq(_msgs(talk3), ["DLG-082"], "tier3 talk DLG-082")
	t.eq(_menu_ids(talk3), ["site"], "tier3 returns site menu")
	t.eq(e3.s["phase"], "site", "tier3 stays site")
	t.eq(e3.s["combat"], null, "tier3 no combat")
	Paths.remove_tree(home3)


# --- 6. end_game good branch ----------------------------------------------


func test_end_game_good_rewards_elder_labels_and_idempotence() -> void:
	var pair := _fresh("end_good")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_exec(j, [
		{"verb": "set_flag", "name": "wood_met"},
		{"verb": "give_item", "id": "diamond"},
	], "good setup")
	t.eq(e.s["quest_score"], 7, "good setup score 7")
	var draws: int = e.rng.log.size()
	var res := _exec(j, [{"verb": "ending", "kind": "good"}], "good ending")
	t.eq(res.size(), 8, "good ending 6 states + msg + ending")
	t.eq(
		_states_data(res),
		[
			{"found": "melee_41"}, {"found": "melee_38"},
			{"found": "melee_40"}, {"found": "melee_39"},
			{"found": "melee_40"}, {"found": "melee_39"},
		],
		"good ending six weapon gives"
	)
	t.eq(_msgs(res), ["DLG-086"], "good ending DLG-086")
	t.eq(
		_ev(res, 7),
		{"kind": "ENDING", "tick": 0, "data": {"kind": "good"}},
		"good ending final ENDING event"
	)
	t.eq(
		_rng_draws_since(e, draws),
		[
			["pick(6)", 5], ["pick(6)", 2], ["pick(6)", 4],
			["pick(6)", 3], ["pick(6)", 4], ["pick(6)", 3],
		],
		"good ending per-member pick(6) draws"
	)
	t.eq(e.s["flags"].get("ending_good", false), true, "ending_good flag")
	t.is_true(not e.s["flags"].has("ending_evil"), "no ending_evil flag")
	t.eq(e.s["expedition"]["treasury"], 20000, "good ending credits 20000")
	for m in e.s["roster"]:
		t.eq(m["xp"], 50000, "good ending xp member " + str(m["id"]))
	t.eq(e.s["quest_score"], 25, "good ending score 28*100//112")
	t.eq(e.s["quest_score"], _expected_score(e), "good ending score formula")
	var found: Array = e.s["expedition"]["found_items"]
	t.eq(found.size(), 7, "good ending found items count")
	t.eq(
		found[0],
		{"item_id": "diamond", "skin": null, "bound": false},
		"pre-existing found item untouched"
	)
	t.eq(
		found[0].keys(), ["item_id", "skin", "bound"], "pre-existing key order"
	)
	var names := {
		"melee_41": "Elder Warbrand",
		"melee_38": "Sun-Metal Mace",
		"melee_40": "Elder Falchion",
		"melee_39": "Sun-Metal Sabre",
	}
	for i in range(1, found.size()):
		var inst: Dictionary = found[i]
		t.eq(
			inst,
			{
				"item_id": inst["item_id"],
				"skin": null,
				"bound": false,
				"elder": true,
				"label": "Elder-work " + names[inst["item_id"]],
			},
			"elder-work item %d" % i
		)
		t.eq(
			inst.keys(),
			["item_id", "skin", "bound", "elder", "label"],
			"elder-work key order %d" % i
		)

	# Idempotence: any ending call after an ending returns [] with no change.
	var snap := _snapshot(e.s)
	t.eq(_exec(j, [{"verb": "ending", "kind": "good"}], "good again"), [], "good ending idempotent")
	t.eq(_exec(j, [{"verb": "ending", "kind": "evil"}], "evil after good"), [], "evil after good idempotent")
	t.eq(_snapshot(e.s), snap, "idempotent endings leave state unchanged")
	Paths.remove_tree(home)


# --- 7. end_game evil branch: armor, urn labels ---------------------------


func test_end_game_evil_armor_urn_labels_and_idempotence() -> void:
	# Urn distributed to a member kit: member-pool urn label + curio.
	var pair := _fresh("end_evil_member")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_exec(j, [
		{"verb": "set_flag", "name": "wood_met"},
		{"verb": "give_item", "id": "obsidian_urn"},
	], "evil setup")
	_do(j, "post.distribute", {"item": 1}, "distribute urn")
	_exec(j, [{"verb": "give_item", "id": "diamond"}], "diamond")
	t.is_true(Support.held(e, "obsidian_urn"), "urn moved to kit")
	var m1 := _member(e, 1)
	t.eq(m1["items"][m1["items"].size() - 1]["item_id"], "obsidian_urn", "urn is last in kit")
	t.eq(e.s["expedition"]["found_items"].size(), 1, "only diamond remains found")
	var draws: int = e.rng.log.size()
	var res := _exec(j, [{"verb": "ending", "kind": "evil"}], "evil ending")
	t.eq(res.size(), 8, "evil ending 6 states + msg + ending")
	t.eq(
		_states_data(res),
		[
			{"found": "armor_20"}, {"found": "armor_20"},
			{"found": "armor_20"}, {"found": "armor_20"},
			{"found": "armor_20"}, {"found": "armor_20"},
		],
		"evil ending six armor_20 gives"
	)
	t.eq(_msgs(res), ["DLG-087"], "evil ending DLG-087")
	t.eq(
		_ev(res, 7),
		{"kind": "ENDING", "tick": 0, "data": {"kind": "evil"}},
		"evil ending final ENDING event"
	)
	t.eq(
		_rng_draws_since(e, draws),
		[
			["pick(1)", 0], ["pick(1)", 0], ["pick(1)", 0],
			["pick(1)", 0], ["pick(1)", 0], ["pick(1)", 0],
		],
		"evil ending six pick(1) draws"
	)
	t.eq(e.s["flags"].get("ending_evil", false), true, "ending_evil flag")
	t.is_true(not e.s["flags"].has("ending_good"), "no ending_good flag")
	t.eq(e.s["expedition"]["treasury"], 20000, "evil ending credits 20000")
	for m in e.s["roster"]:
		t.eq(m["xp"], 50000, "evil ending xp member " + str(m["id"]))
	t.eq(e.s["quest_score"], 25, "evil ending score 28*100//112")
	var urn: Dictionary = m1["items"][m1["items"].size() - 1]
	t.eq(
		urn,
		{
			"item_id": "obsidian_urn", "skin": null, "bound": false,
			"label": "Obsidian Urn shards", "curio": true,
		},
		"member urn relabelled shards"
	)
	t.eq(
		urn.keys(),
		["item_id", "skin", "bound", "label", "curio"],
		"member urn key order"
	)
	var found: Array = e.s["expedition"]["found_items"]
	t.eq(found.size(), 7, "found items diamond + 6 armor")
	t.eq(
		found[0],
		{"item_id": "diamond", "skin": null, "bound": false},
		"diamond untouched"
	)
	for i in range(1, found.size()):
		t.eq(
			found[i],
			{
				"item_id": "armor_20", "skin": null, "bound": false,
				"label": "Obsidian Regalia",
			},
			"armor regalia %d" % i
		)
		t.eq(
			found[i].keys(),
			["item_id", "skin", "bound", "label"],
			"armor key order %d" % i
		)
	var snap := _snapshot(e.s)
	t.eq(_exec(j, [{"verb": "ending", "kind": "evil"}], "evil again"), [], "evil ending idempotent")
	t.eq(_snapshot(e.s), snap, "evil idempotent state unchanged")
	Paths.remove_tree(home)

	# Urn still in found_items: found-pool loop sets shards + curio.
	var pair2 := _fresh("end_evil_found")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2)
	var e2 = j2.e
	_exec(j2, [
		{"verb": "set_flag", "name": "wood_met"},
		{"verb": "give_item", "id": "obsidian_urn"},
	], "evil found setup")
	var res2 := _exec(j2, [{"verb": "ending", "kind": "evil"}], "evil found ending")
	t.eq(res2.size(), 8, "found-urn evil ending 8 events")
	var found2: Array = e2.s["expedition"]["found_items"]
	t.eq(found2.size(), 7, "found-urn pool urn + 6 armor")
	t.eq(
		found2[0],
		{
			"item_id": "obsidian_urn", "skin": null, "bound": false,
			"label": "Obsidian Urn shards", "curio": true,
		},
		"found-pool urn shards"
	)
	for i in range(1, found2.size()):
		t.eq(found2[i]["label"], "Obsidian Regalia", "found armor regalia %d" % i)
		t.eq(found2[i]["item_id"], "armor_20", "found armor id %d" % i)
	t.eq(e2.s["quest_score"], 25, "evil found score 25")
	Paths.remove_tree(home2)


# --- 8. end_game living filter and malformed kinds ------------------------


func test_end_game_living_filter_and_unknown_kind_errors() -> void:
	var pair := _fresh("end_living")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_exec(j, [
		{"verb": "set_flag", "name": "wood_met"},
		{"verb": "damage", "amount": 8},
	], "living setup damage")
	t.eq(_member(e, 1)["vital"], "down", "member1 survives down")
	for mid in range(2, 7):
		t.eq(_member(e, mid)["vital"], "dead", "member %d dead" % mid)
	t.eq(e.s["quest_score"], 7, "damage setup score 7")
	var res := _exec(j, [{"verb": "ending", "kind": "evil"}], "living evil ending")
	t.eq(res.size(), 3, "living evil ending one state + msg + ending")
	t.eq(_states_data(res), [{"found": "armor_20"}], "one armor given")
	t.eq(_msgs(res), ["DLG-087"], "living evil DLG-087")
	t.eq(
		_ev(res, 2),
		{"kind": "ENDING", "tick": 0, "data": {"kind": "evil"}},
		"living evil ENDING"
	)
	t.eq(
		_member(e, 1)["xp"], 50000, "living member xp awarded"
	)
	for mid in range(2, 7):
		t.eq(_member(e, mid)["xp"], 0, "dead member %d xp unchanged" % mid)
	t.eq(e.s["expedition"]["found_items"].size(), 1, "one found armor only")
	if e.s["expedition"]["found_items"].size() == 1:
		t.eq(
			e.s["expedition"]["found_items"][0],
			{
				"item_id": "armor_20", "skin": null, "bound": false,
				"label": "Obsidian Regalia",
			},
			"living evil armor label"
		)
	t.eq(e.s["quest_score"], 25, "living evil score 25")
	Paths.remove_tree(home)

	# Malformed ending kinds never raise and always roll back unchanged.
	var pair_e := _fresh("end_errors")
	var je = pair_e[0]
	var home_e: String = pair_e[1]
	_muster(je)
	var ee = je.e
	var snap := _snapshot(ee.s)
	var rng_snap := PyJson.dumps(ee.rng.state())
	var bad_kind: Variant = ee.call_director(
		"scripts", "execute",
		{"actions": [{"verb": "ending", "kind": "bogus"}]}
	)
	t.is_true(_is_err(bad_kind), "ending bogus is error record")
	t.eq((bad_kind as Dictionary).get("__err__", ""), "DomainError", "bogus kind")
	t.eq(_err_reason(bad_kind), "runtime_unknown_ending", "bogus reason")
	t.eq(_snapshot(ee.s), snap, "bogus state unchanged")
	t.eq(PyJson.dumps(ee.rng.state()), rng_snap, "bogus rng unchanged")
	var missing_kind: Variant = ee.call_director(
		"scripts", "execute", {"actions": [{"verb": "ending"}]}
	)
	t.is_true(_is_err(missing_kind), "ending missing kind error record")
	t.eq(
		_err_reason(missing_kind), "Invalid command arguments. 'kind'",
		"script ending missing kind reason"
	)
	var direct_missing: Variant = ee.call_director("quests", "end_game", {})
	t.is_true(_is_err(direct_missing), "end_game missing args error record")
	t.eq(
		_err_reason(direct_missing),
		"Invalid command arguments. end_game() missing 1 required positional argument: 'kind'",
		"end_game missing arg reason"
	)
	for kind in [0, 1.5, null, [], {}, "Good", ""]:
		var res_k: Variant = ee.call_director(
			"quests", "end_game", {"kind": kind}
		)
		t.is_true(_is_err(res_k), "end_game bad kind err " + str(kind))
		t.eq(_err_reason(res_k), "runtime_unknown_ending", "bad kind reason " + str(kind))
		t.eq(_snapshot(ee.s), snap, "bad kind state unchanged " + str(kind))
		t.eq(PyJson.dumps(ee.rng.state()), rng_snap, "bad kind rng unchanged " + str(kind))
	Paths.remove_tree(home_e)


# --- 9. end_game forfeit branch when treasury is at cap -------------------


func test_end_game_forfeit_credit_and_treasury_cap() -> void:
	var pair := _fresh("end_forfeit")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_exec(j, [{"verb": "set_flag", "name": "wood_met"}], "forfeit setup")
	var calls := 0
	while e.s["expedition"]["treasury"] < int(e.rules["treasury_cap"]) and calls < 100:
		_exec(j, [{"verb": "give_item", "treasure": "t8"}], "treasure fill " + str(calls))
		calls += 1
	t.eq(
		e.s["expedition"]["treasury"], int(e.rules["treasury_cap"]),
		"treasury filled to cap"
	)
	t.is_true(calls < 100, "treasure fill bounded")
	var res := _exec(j, [{"verb": "ending", "kind": "good"}], "forfeit ending")
	t.eq(res.size(), 9, "forfeit ending one extra MSG")
	t.eq(
		_ev(res, 0),
		{
			"kind": "MSG", "tick": 0,
			"data": {"txt_id": "forfeit", "fmt": {"amount": 20000}},
		},
		"forfeit event first"
	)
	t.eq(_msgs(res), ["forfeit", "DLG-086"], "forfeit + DLG-086 messages")
	t.eq(
		_ev(res, 8),
		{"kind": "ENDING", "tick": 0, "data": {"kind": "good"}},
		"forfeit ending final event"
	)
	t.eq(
		e.s["expedition"]["treasury"], int(e.rules["treasury_cap"]),
		"treasury stays at cap"
	)
	t.eq(e.s["quest_score"], 25, "forfeit ending score 25")
	t.eq(e.s["flags"].get("ending_good", false), true, "forfeit ending_good flag")
	Paths.remove_tree(home)

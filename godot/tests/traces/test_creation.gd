# Version: 0.2.0 | 2026-12-31
## Creation director + core session.new starter roster tests (Task 13):
## ported from tests/traces/test_post_domain.py (trace01/03) and the recruit
## usage in tests/test_presentation.py, plus unit-level assertions on
## roll_member output fields through dispatched Journey commands (no state
## injection) and the Task 13 open_stock dependency. Error reasons compare
## the text ids Python's dispatch maps through e.text().
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")

const MEMBER_KEYS := [
	"id", "name", "strain", "profession", "standing", "attrs", "luck",
	"age_days", "level", "xp", "hp_cur", "hp_max", "mp_cur", "mp_max",
	"spent_mp", "skills", "feats", "rites", "slots_left", "items", "in_use",
	"credit", "trainings_taken", "resident_post", "body", "vital", "frozen",
	"creation_attr_sum", "decline_applied",
]
const ATTR_KEYS := ["str", "int", "dex", "con", "cha"]
const SKILL_KEYS := [
	"attack", "parry", "swim", "listen", "spot_trap", "disarm_trap",
	"find_item", "pick_lock", "marksman",
]
const BODY_KEYS := ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]
const ITEM_KEYS := ["item_id", "skin", "bound"]
const KIT_IDS := ["melee_1", "shield_1", "armor_1", "fire_1"]

## Python oracle (build_engine seed 7 -> session.new): name, strain,
## profession, standing, attrs [str,int,dex,con,cha], luck, age_days,
## credit, feat id, slots_left, creation_attr_sum.
const EXPECTED_STARTER := [
	["Arden", "club_stock", "white_hunter", "artisan",
		[11, 6, 10, 11, 3], 11, 7200, 1000, 5, 0, 41],
	["Rowan", "club_stock", "expedition_doctor", "artisan",
		[4, 12, 8, 17, 11], 8, 7200, 1000, 1, 3, 52],
	["Vale", "lake_folk", "antiquarian_mesmerist", "artisan",
		[4, 12, 10, 13, 10], 12, 270000, 1000, 5, 3, 49],
	["Kit", "crag_folk", "scout", "patrician",
		[11, 13, 7, 11, 16], 10, 18000, 2500, 52, 3, 58],
	["Morgan", "mesa_folk", "cat_burglar", "patrician",
		[11, 8, 12, 9, 11], 11, 18000, 2500, 26, 0, 51],
	["Reed", "scrub_folk", "pugilist", "artisan",
		[9, 10, 8, 9, 12], 10, 7200, 1000, 55, 0, 48],
]

const EXPECTED_STOCK := [
	"melee_2", "melee_3", "melee_4", "melee_5", "melee_6", "melee_7",
	"melee_8", "melee_9", "melee_10", "radium_tonic_1", "nerve_tonic_1",
	"radium_tonic_2", "nerve_tonic_2", "radium_tonic_3", "nerve_tonic_3",
	"radium_tonic_4", "nerve_tonic_4", "radium_tonic_5", "nerve_tonic_5",
	"shield_1", "shield_2", "shield_3", "shield_4", "shield_5",
	"armor_1", "armor_2", "armor_3", "armor_4", "armor_5", "armor_6",
	"armor_7", "armor_8", "armor_9", "armor_10", "fire_1", "fire_2",
	"fire_3", "fire_4", "fire_5", "melee_1", "folio_IV", "folio_VIII",
	"folio_XVI", "club_gazette_1929", "club_gazette_1930",
	"club_gazette_1931", "club_gazette_1932",
]

const SESSION_NEW_REPLAY_HASH := \
	"a392cb8ae0ddac8142f07de490d78a3def204696947831ad1a1ddbbd238f50d8"
const RECRUIT_REPLAY_HASH := \
	"c667100f5e6b79a5a56b3ef35f81c6358e69fad127e537df1088e2f268e5a48c"


func _home(tag: String) -> String:
	var rel := "user://tmp-t13-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _fresh_engine(tag: String) -> Array:
	var home := _home(tag)
	var j = Journey.new(home, 7)
	return [j, home]


func _new_session(tag: String) -> Array:
	var pair := _fresh_engine(tag)
	var j = pair[0]
	j.do("session.new")
	return pair


func _expect_error(
	j, verb: String, args: Dictionary, expected_reason: String, note: String
) -> void:
	var before_state := PyJson.dumps(j.e.s)
	var before_rng := PyJson.dumps(j.e.rng.state())
	var res: Array = j.do(verb, args, null, true)
	t.eq(res.size(), 1, note + ": one ERROR event")
	t.eq(res[0]["kind"], "ERROR", note + ": ERROR kind")
	t.eq(res[0]["data"]["verb"], verb, note + ": dispatch verb stamped")
	t.eq(res[0]["data"]["reason"], expected_reason, note + ": reason")
	t.eq(res[0]["tick"], j.e.s["tick"], note + ": pre-failure tick")
	t.eq(PyJson.dumps(j.e.s), before_state, note + ": state rolled back")
	t.eq(PyJson.dumps(j.e.rng.state()), before_rng, note + ": rng rolled back")


func _assert_fresh_body(body: Dictionary, note: String) -> void:
	t.eq(body.keys(), BODY_KEYS, note + ": body area order")
	for area in BODY_KEYS:
		t.eq(body[area].keys(), ["sev", "dmg_taken"], note + ": body entry order")
		t.eq(body[area], {"sev": "ok", "dmg_taken": 0}, note + ": fresh " + area)


func _assert_kit(m: Dictionary, note: String) -> void:
	t.eq(m["items"].size(), 4, note + ": four kit items")
	for i in KIT_IDS.size():
		var item: Dictionary = m["items"][i]
		t.eq(item.keys(), ITEM_KEYS, note + ": item key order")
		t.eq(item["item_id"], KIT_IDS[i], note + ": kit item " + str(i))
		t.eq(item["skin"], "bow" if KIT_IDS[i] == "fire_1" else null, note + ": skin")
		t.is_true(item["bound"] == false, note + ": unbound")
	t.eq(
		m["in_use"],
		{"weapon": "melee_1", "shield": "shield_1", "armor": "armor_1", "fire": "fire_1"},
		note + ": in_use map",
	)
	t.eq(
		m["in_use"].keys(),
		["weapon", "shield", "armor", "fire"],
		note + ": in_use key order",
	)


func _assert_member_contract(j, m: Dictionary, note: String) -> void:
	t.eq(m.keys(), MEMBER_KEYS, note + ": member key order")
	t.eq(m["attrs"].keys(), ATTR_KEYS, note + ": attrs key order")
	t.eq(m["skills"].keys(), SKILL_KEYS, note + ": skills key order")
	var st: Dictionary = j.e.lookup("strains", m["strain"])
	var p: Dictionary = j.e.lookup("professions", m["profession"])
	var start: Dictionary = j.e.data["starting_tables"][0]
	var attr_sum := 0
	for k in ATTR_KEYS:
		var v: int = int(m["attrs"][k])
		attr_sum += v
		t.is_true(
			v >= 3 and v <= int(st["caps"][k]),
			note + ": attr " + k + " within [3, cap]",
		)
	t.eq(m["creation_attr_sum"], attr_sum, note + ": creation_attr_sum")
	t.eq(m["hp_max"], int(p["hp_table"][0]), note + ": hp_max")
	t.eq(m["hp_cur"], m["hp_max"], note + ": hp_cur full")
	t.eq(m["mp_max"], int(p["mp_table"][0]), note + ": mp_max")
	t.eq(m["mp_cur"], m["mp_max"], note + ": mp_cur full")
	var expected_slots: int = max(
		0,
		int(p["feat_rate"]) + max(0, int(m["attrs"]["int"]) - 10) - 1,
	)
	t.eq(m["slots_left"], expected_slots, note + ": slots_left formula")
	var matrix: Dictionary = j.e.lookup("feat_matrix", m["profession"])
	t.eq(m["feats"], [matrix["levels"][0][0]], note + ": starting feat")
	t.eq(m["age_days"], int(
		int(st["lifespan_years"]) * int(j.e.rules["year_days"])
		* float(start["age_lifespan_fraction"])
	), note + ": age_days")
	t.eq(
		m["credit"],
		int(start["credit_by_standing"][m["standing"]]),
		note + ": credit by standing",
	)
	t.eq(m["level"], 1, note + ": level")
	t.eq(m["xp"], 0, note + ": xp")
	t.is_true(m["spent_mp"] == false, note + ": spent_mp")
	t.eq(m["rites"], [], note + ": rites")
	t.eq(m["trainings_taken"], 0, note + ": trainings_taken")
	t.eq(m["resident_post"], j.e.s["post_context"], note + ": resident_post")
	t.eq(m["vital"], "okay", note + ": vital")
	t.is_true(m["frozen"] == false, note + ": frozen")
	t.eq(m["decline_applied"], 0, note + ": decline_applied")
	_assert_kit(m, note)
	_assert_fresh_body(m["body"], note)


func _assert_starter_skills(j, m: Dictionary, note: String) -> void:
	var start: Dictionary = j.e.data["starting_tables"][0]
	var expected: Dictionary = (start["starting_skills"][m["profession"]] as Dictionary).duplicate(true)
	for adds in [
		(start["strain_skill_adds"] as Dictionary).get(m["strain"], {}),
		(start["profession_skill_adds"] as Dictionary).get(m["profession"], {}),
	]:
		for k in adds:
			expected[k] = int(expected[k]) + int(adds[k])
	t.eq(m["skills"], expected, note + ": skills composition")


# --- session.new / starter six ---------------------------------------------


func test_session_new_starter_six_matches_python_oracle() -> void:
	var pair := _fresh_engine("session_new")
	var j = pair[0]
	var home: String = pair[1]
	var evs: Array = j.do("session.new")
	t.eq(evs.size(), 2, "session.new emits SAVE_WRITTEN + MENU")
	t.eq(evs[0]["kind"], "SAVE_WRITTEN", "autosave event first")
	t.eq(evs[0]["tick"], 1, "autosave stamped tick 1")
	t.eq(evs[1]["kind"], "MENU", "menu event second")
	t.eq(evs[1]["tick"], 1, "menu stamped tick 1")
	t.eq(evs[1]["data"], {"menu_id": "post", "ctx": {}, "slots": []}, "post menu")
	t.eq(j.e.s["phase"], "post", "phase post")
	t.eq(j.e.s["tick"], 1, "state tick 1")
	t.eq(j.e.s["menu_id"], "post", "menu_id tracked")
	t.eq(j.e.s["post_context"], 1, "Terminus post context")
	t.eq(j.e.s["shop_page"], 0, "shop page reset")
	t.eq(j.e.s["stock"], EXPECTED_STOCK, "stock order matches Python oracle")
	t.is_true(
		FileAccess.file_exists(home.path_join("saves/slot0.json")),
		"session.new autosaved slot0",
	)
	t.eq(j.e.s["roster"].size(), 6, "starter six in roster")
	t.eq(j.e.s["expedition"]["members"], [], "starter six not auto-mustered")
	# Draw order: each member 5 x 3d6, d100, 1d6; then one pick(40).
	t.eq(j.e.rng.log.size(), 43, "43 draws for starter six + stock rotation")
	t.eq(j.e.rng.log[0], {"tick": 1, "caller": "session.new", "dist": "3d6", "result": 9}, "first draw")
	t.eq(j.e.rng.log[5], {"tick": 1, "caller": "session.new", "dist": "d100", "result": 56}, "first d100")
	t.eq(j.e.rng.log[6], {"tick": 1, "caller": "session.new", "dist": "1d6", "result": 4}, "first luck")
	t.eq(
		j.e.rng.log[42],
		{"tick": 1, "caller": "session.new", "dist": "pick(40)", "result": 21},
		"stock rotation draw",
	)
	t.eq(j.e.rng.replay_hash(), SESSION_NEW_REPLAY_HASH, "replay hash matches Python")
	for i in EXPECTED_STARTER.size():
		var row: Array = EXPECTED_STARTER[i]
		var m: Dictionary = j.e.s["roster"][i]
		var note := "starter " + str(i + 1)
		t.eq(m["id"], i + 1, note + ": id")
		t.eq(m["name"], row[0], note + ": name")
		t.eq(m["strain"], row[1], note + ": strain")
		t.eq(m["profession"], row[2], note + ": profession")
		t.eq(m["standing"], row[3], note + ": standing")
		t.eq(
			m["attrs"],
			{
				"str": row[4][0], "int": row[4][1], "dex": row[4][2],
				"con": row[4][3], "cha": row[4][4],
			},
			note + ": attrs oracle",
		)
		t.eq(m["luck"], row[5], note + ": luck oracle")
		t.eq(m["age_days"], row[6], note + ": age oracle")
		t.eq(m["credit"], row[7], note + ": credit oracle")
		t.eq(m["feats"], [row[8]], note + ": feat oracle")
		t.eq(m["slots_left"], row[9], note + ": slots oracle")
		t.eq(m["creation_attr_sum"], row[10], note + ": attr sum oracle")
		_assert_member_contract(j, m, note)
		_assert_starter_skills(j, m, note)
	# Crag-Folk scout (component additions), lake/mesa marksman, scrub traps.
	var kit_member: Dictionary = j.e.s["roster"][3]
	t.eq(kit_member["name"], "Kit", "Crag-Folk scout name")
	t.eq(kit_member["strain"], "crag_folk", "Crag-Folk scout strain")
	t.eq(kit_member["profession"], "scout", "Crag-Folk scout profession")
	t.eq(kit_member["skills"]["parry"], 30, "crag_folk +5 parry on scout base 25")
	t.eq(kit_member["standing"], "patrician", "Crag-Folk scout standing")
	t.eq(kit_member["credit"], 2500, "patrician credit")
	t.eq(kit_member["age_days"], 18000, "200y lifespan quarter age")
	t.eq(j.e.s["roster"][2]["skills"]["marksman"], 30, "lake_folk +15 marksman")
	t.eq(j.e.s["roster"][4]["skills"]["marksman"], 50, "mesa +5 and cat_burglar +30")
	t.eq(j.e.s["roster"][5]["skills"]["spot_trap"], 10, "scrub_folk +5 spot_trap")
	t.eq(j.e.s["roster"][5]["skills"]["disarm_trap"], 10, "scrub_folk +5 disarm_trap")
	Paths.remove_tree(home)


# --- recruit flow -----------------------------------------------------------


func test_recruit_strange_accept_flow() -> void:
	var pair := _new_session("recruit_flow")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	var before_roster: int = e.s["roster"].size()
	var r0: Array = j.do("chr.begin_recruit")
	t.eq(r0.size(), 1, "begin_recruit one event")
	t.eq(r0[0]["kind"], "MENU", "begin_recruit menu")
	t.eq(r0[0]["data"], {"menu_id": "strain", "ctx": {}, "slots": []}, "strain menu")
	t.eq(e.s["script_ctx"], {"recruit": {}}, "recruit context initialised")
	var r1: Array = j.do("chr.pick_strain", {"strain": "STRANGE"})
	t.eq(r1.size(), 1, "pick_strain one event")
	t.eq(r1[0]["kind"], "MENU", "pick_strain menu")
	t.eq(
		r1[0]["data"],
		{"menu_id": "profession", "ctx": {"strain": "hyena_man"}, "slots": []},
		"profession menu carries strain",
	)
	t.eq(e.s["script_ctx"], {"recruit": {"strain": "hyena_man"}}, "recruit strain stored")
	t.eq(
		e.rng.log[-1],
		{"tick": 3, "caller": "chr.pick_strain", "dist": "pick(10)", "result": 5},
		"STRANGE picks from the ten strange strains in content order",
	)
	var r2: Array = j.do("chr.pick_profession", {"prof": "white_hunter"})
	t.eq(r2.size(), 2, "pick_profession STATE + MENU")
	t.eq(r2[0]["kind"], "STATE", "candidate STATE")
	t.eq(r2[0]["data"].keys(), ["candidate"], "STATE delta is candidate only")
	t.eq(r2[1]["kind"], "MENU", "accept menu")
	t.eq(r2[1]["data"], {"menu_id": "accept", "ctx": {}, "slots": []}, "accept menu")
	var cand: Dictionary = r2[0]["data"]["candidate"]
	t.eq(cand["id"], 7, "first free recruit id")
	t.eq(cand["name"], "", "candidate name blank until accept")
	t.eq(cand["strain"], "hyena_man", "candidate strange strain")
	t.eq(cand["profession"], "white_hunter", "candidate profession")
	t.eq(cand["standing"], "artisan", "candidate standing oracle")
	t.eq(
		cand["attrs"],
		{"str": 16, "int": 4, "dex": 14, "con": 8, "cha": 9},
		"candidate attrs oracle (strange weights + -2 cha)",
	)
	t.eq(cand["luck"], 12, "candidate luck oracle")
	t.eq(cand["age_days"], 4500, "hyena_man 50y lifespan quarter age")
	t.eq(cand["credit"], 1000, "artisan credit")
	t.eq(cand["slots_left"], 0, "candidate slots_left")
	t.eq(cand["creation_attr_sum"], 51, "candidate attr sum")
	t.eq(e.s["script_ctx"]["recruit"]["candidate"], cand, "candidate stored in ctx")
	_assert_member_contract(j, cand, "candidate")
	_assert_starter_skills(j, cand, "candidate")
	t.eq(
		e.rng.log[-3],
		{"tick": 4, "caller": "chr.pick_profession", "dist": "3d6", "result": 15},
		"candidate attrs draw 1",
	)
	t.eq(
		e.rng.log[-2],
		{"tick": 4, "caller": "chr.pick_profession", "dist": "d100", "result": 83},
		"candidate standing draw",
	)
	t.eq(
		e.rng.log[-1],
		{"tick": 4, "caller": "chr.pick_profession", "dist": "1d6", "result": 5},
		"candidate luck draw",
	)
	t.eq(e.rng.replay_hash(), RECRUIT_REPLAY_HASH, "recruit draw hash matches Python")
	var log_before: Array = e.rng.log.duplicate(true)
	var r3: Array = j.do("chr.accept", {"name": "New Explorer"})
	t.eq(r3.size(), 2, "accept STATE + MENU")
	t.eq(r3[0]["kind"], "STATE", "recruited STATE")
	t.eq(r3[0]["data"], {"recruited": 7}, "recruited id delta")
	t.eq(r3[1]["kind"], "MENU", "chapter menu")
	t.eq(r3[1]["data"], {"menu_id": "chapter", "ctx": {}, "slots": []}, "chapter menu")
	t.eq(e.s["roster"].size(), before_roster + 1, "member added")
	var recruited: Dictionary = e.s["roster"][-1]
	t.eq(recruited["id"], 7, "recruited id")
	t.eq(recruited["name"], "New Explorer", "recruited name")
	t.eq(recruited["strain"], "hyena_man", "recruited strain")
	t.eq(recruited.keys(), MEMBER_KEYS, "accepted member key order preserved")
	t.eq(e.s["script_ctx"], null, "context cleared after accept")
	t.eq(e.rng.log, log_before, "accept consumes no draws")
	t.eq(e.s["menu_id"], "chapter", "menu_id chapter")
	t.eq(e.s["tick"], 5, "accept dispatched at tick 5")
	Paths.remove_tree(home)


func test_recruit_reject_default_and_trimmed_names() -> void:
	var pair := _new_session("recruit_names")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	# Reject discards the candidate and consumes no draws.
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	var cand_res: Array = j.do("chr.pick_profession", {"prof": "white_hunter"})
	t.eq(cand_res[0]["data"]["candidate"]["id"], 7, "candidate id 7 before reject")
	t.eq(
		cand_res[0]["data"]["candidate"]["attrs"],
		{"str": 16, "int": 11, "dex": 6, "con": 16, "cha": 7},
		"club_stock white_hunter attrs oracle",
	)
	var log_before: Array = e.rng.log.duplicate(true)
	var rej: Array = j.do("chr.reject")
	t.eq(rej.size(), 1, "reject one event")
	t.eq(rej[0]["kind"], "MENU", "reject menu")
	t.eq(rej[0]["data"], {"menu_id": "chapter", "ctx": {}, "slots": []}, "chapter menu")
	t.eq(e.s["script_ctx"], null, "reject clears context")
	t.eq(e.s["roster"].size(), 6, "reject adds nobody")
	t.eq(e.rng.log, log_before, "reject consumes no draws")
	# Accept with omitted name defaults to Explorer and reuses id 7.
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "white_hunter"})
	j.do("chr.accept")
	t.eq(e.s["roster"].size(), 7, "default-name accept adds member")
	t.eq(e.s["roster"][-1]["id"], 7, "rejected id 7 reused")
	t.eq(e.s["roster"][-1]["name"], "Explorer", "default accept name")
	# Whitespace is stripped before storage.
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "scout"})
	j.do("chr.accept", {"name": "  Spaced Name  "})
	t.eq(e.s["roster"].size(), 8, "second accept adds member")
	t.eq(e.s["roster"][-1]["id"], 8, "next free id 8")
	t.eq(e.s["roster"][-1]["name"], "Spaced Name", "name stripped")
	t.eq(e.s["roster"][-1]["profession"], "scout", "scout profession recorded")
	# Exactly 40 characters is the inclusive upper bound.
	var name40 := "L".repeat(40)
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "scout"})
	j.do("chr.accept", {"name": name40})
	t.eq(e.s["roster"].size(), 9, "40-char name accepted")
	t.eq(e.s["roster"][-1]["id"], 9, "id 9")
	t.eq(e.s["roster"][-1]["name"], name40, "40-char name stored")
	# Reject without any context is still a harmless chapter menu.
	var rej2: Array = j.do("chr.reject")
	t.eq(rej2[0]["kind"], "MENU", "contextless reject menu")
	t.eq(rej2[0]["data"]["menu_id"], "chapter", "contextless reject chapter")
	Paths.remove_tree(home)


func test_recruit_ratling_cat_burglar_fields() -> void:
	var pair := _new_session("recruit_ratling")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "ratling"})
	var res: Array = j.do("chr.pick_profession", {"prof": "cat_burglar"})
	var cand: Dictionary = res[0]["data"]["candidate"]
	t.eq(cand["id"], 7, "id 7")
	t.eq(cand["strain"], "ratling", "ratling strain")
	t.eq(cand["profession"], "cat_burglar", "cat_burglar profession")
	t.eq(cand["standing"], "artisan", "strange weights standing oracle")
	t.eq(
		cand["attrs"],
		{"str": 12, "int": 13, "dex": 7, "con": 16, "cha": 5},
		"ratling cat_burglar attrs oracle",
	)
	t.eq(cand["luck"], 10, "luck oracle")
	t.eq(cand["age_days"], 4500, "ratling age oracle")
	t.eq(cand["hp_max"], 6, "cat_burglar hp oracle")
	t.eq(cand["mp_max"], 6, "cat_burglar mp oracle")
	t.eq(cand["feats"], [26], "cat_burglar feat oracle")
	t.eq(cand["slots_left"], 3, "slots oracle")
	t.eq(cand["creation_attr_sum"], 53, "attr sum oracle")
	t.eq(cand["skills"]["marksman"], 45, "cat_burglar +30 marksman")
	t.eq(cand["credit"], 1000, "artisan credit")
	_assert_member_contract(j, cand, "ratling candidate")
	_assert_starter_skills(j, cand, "ratling candidate")
	# Ratling caps: attrs within ratling caps (cha 13 cap incl. -2 delta).
	var st: Dictionary = e.lookup("strains", "ratling")
	for k in ATTR_KEYS:
		t.is_true(int(cand["attrs"][k]) <= int(st["caps"][k]), "ratling cap " + k)
	Paths.remove_tree(home)


# --- error branches ---------------------------------------------------------


func test_recruit_order_and_arg_errors_roll_back() -> void:
	var pair := _new_session("recruit_errors")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	_expect_error(
		j, "chr.pick_strain", {"strain": "club_stock"},
		"Begin recruitment first.", "pick_strain before begin_recruit",
	)
	_expect_error(
		j, "chr.pick_profession", {"prof": "white_hunter"},
		"Choose a strain first.", "pick_profession before begin_recruit",
	)
	_expect_error(
		j, "chr.accept", {"name": "X"}, "No candidate.", "accept before candidate"
	)
	_expect_error(
		j, "chr.pick_strain", {},
		"Invalid command arguments. pick_strain() missing 1 required positional argument: 'strain'",
		"pick_strain missing strain",
	)
	_expect_error(
		j, "chr.pick_profession", {},
		"Invalid command arguments. pick_profession() missing 1 required positional argument: 'prof'",
		"pick_profession missing prof",
	)
	# Present but non-string strain: the context require runs before .upper().
	_expect_error(
		j, "chr.pick_strain", {"strain": 123},
		"Begin recruitment first.", "int strain before begin_recruit",
	)
	j.do("chr.begin_recruit")
	t.eq(e.s["script_ctx"], {"recruit": {}}, "ctx ready after begin_recruit")
	_expect_error(
		j, "chr.pick_strain", {"strain": 123},
		"Invalid command arguments. 'int' object has no attribute 'upper'",
		"int strain after begin_recruit",
	)
	_expect_error(
		j, "chr.pick_strain", {"strain": "nope"},
		"Unknown strains identity: nope", "unknown strain",
	)
	_expect_error(
		j, "chr.pick_strain", {"strain": "CLUB_STOCK"},
		"Unknown strains identity: CLUB_STOCK", "strain ids are case-sensitive",
	)
	_expect_error(
		j, "chr.pick_profession", {"prof": "white_hunter"},
		"Choose a strain first.", "pick_profession before strain",
	)
	j.do("chr.pick_strain", {"strain": "club_stock"})
	t.eq(e.s["script_ctx"], {"recruit": {"strain": "club_stock"}}, "strain stored")
	_expect_error(
		j, "chr.pick_profession", {"prof": "nope"},
		"Unknown professions identity: nope", "unknown profession",
	)
	_expect_error(
		j, "chr.pick_profession", {"prof": 123},
		"Unknown professions identity: 123", "non-string profession lookup",
	)
	# Strain/profession compatibility gate before any RNG draw.
	j.do("chr.pick_strain", {"strain": "ratling"})
	_expect_error(
		j, "chr.pick_profession", {"prof": "scout"},
		"Profession unavailable for this strain.", "ratling disallows scout",
	)
	t.eq(e.s["script_ctx"], {"recruit": {"strain": "ratling"}}, "no candidate stored")
	# The same strain accepts an allowed profession afterwards.
	var ok: Array = j.do("chr.pick_profession", {"prof": "cat_burglar"})
	t.eq(ok[0]["data"]["candidate"]["id"], 7, "allowed profession succeeds")
	Paths.remove_tree(home)


func test_accept_name_errors_roll_back() -> void:
	var pair := _new_session("recruit_name_errors")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "white_hunter"})
	for bad in ["", "   ", "x".repeat(41), 123, null]:
		_expect_error(
			j, "chr.accept", {"name": bad},
			"Name must contain 1..40 characters.", "bad name " + str(bad),
		)
	t.eq(e.s["roster"].size(), 6, "roster unchanged after bad names")
	t.eq(e.s["script_ctx"]["recruit"]["candidate"]["id"], 7, "candidate preserved")
	# A good name still accepts the preserved candidate.
	var res: Array = j.do("chr.accept", {"name": "  Trimmed  "})
	t.eq(res[0]["data"], {"recruited": 7}, "recruited after recovery")
	t.eq(e.s["roster"][-1]["name"], "Trimmed", "trimmed on accept")
	_expect_error(
		j, "chr.accept", {"name": ""}, "No candidate.",
		"candidate check precedes name validation",
	)
	Paths.remove_tree(home)


func test_roster_full_rejects_begin_recruit() -> void:
	var pair := _new_session("roster_full")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	for n in range(21):
		j.do("chr.begin_recruit")
		j.do("chr.pick_strain", {"strain": "club_stock"})
		j.do("chr.pick_profession", {"prof": "white_hunter"})
		j.do("chr.accept", {"name": "Recruit %d" % (n + 7)})
	t.eq(e.s["roster"].size(), 27, "roster filled to cap")
	t.eq(e.s["roster"][-1]["id"], 27, "last recruit id 27")
	_expect_error(
		j, "chr.begin_recruit", {}, "Roster full.", "begin_recruit at cap"
	)
	t.eq(e.s["script_ctx"], null, "failed begin_recruit left context null")
	# The roster remains usable after the rejection.
	t.eq(j.do("chr.reject")[0]["data"]["menu_id"], "chapter", "post-rejection reject")
	Paths.remove_tree(home)


# --- outfitter.open_stock dependency ---------------------------------------


func test_outfitter_open_stock_bands_vendor_and_posts() -> void:
	# Province band 1 (post 1 Terminus, pos 37,24): cap max(3, 1*5) = 5.
	var pair := _fresh_engine("open_post1")
	var j = pair[0]
	var home: String = pair[1]
	var res: Variant = j.e.call_director("outfitter", "open_stock", {})
	t.eq(typeof(res), TYPE_ARRAY, "open_stock returns an Array")
	t.eq((res as Array).size(), 0, "open_stock returns no events")
	t.eq(j.e.s["stock"].size(), 47, "Terminus stock: 40 choices + 7 folios")
	t.eq(j.e.s["stock"][0], "melee_1", "band-1 rotation index 20 starts melee_1")
	t.eq(j.e.s["stock"][39], "fire_5", "last band-1 choice")
	t.eq(
		j.e.s["stock"].slice(40),
		["folio_IV", "folio_VIII", "folio_XVI", "club_gazette_1929",
			"club_gazette_1930", "club_gazette_1931", "club_gazette_1932"],
		"Terminus folios in content order",
	)
	t.eq(j.e.s["shop_page"], 0, "shop_page reset")
	t.eq(
		j.e.rng.log,
		[{"tick": 0, "caller": "root", "dist": "pick(40)", "result": 20}],
		"fresh-engine open_stock draw",
	)
	Paths.remove_tree(home)
	# Falsy explicit post falls back to post_context (Python `post or ...`).
	pair = _fresh_engine("open_fallback")
	j = pair[0]
	home = pair[1]
	res = j.e.call_director("outfitter", "open_stock", {"post": 0})
	t.eq(typeof(res), TYPE_ARRAY, "falsy post fallback ok")
	t.eq(j.e.s["stock"].size(), 47, "post=0 falls back to post_context 1")
	t.eq(j.e.rng.log[0]["dist"], "pick(40)", "fallback band-1 draw")
	Paths.remove_tree(home)
	# Province band 2 (post 5, pos 20,18): cap max(3, 2*5) = 10.
	pair = _fresh_engine("open_post5")
	j = pair[0]
	home = pair[1]
	res = j.e.call_director("outfitter", "open_stock", {"post": 5})
	t.eq(typeof(res), TYPE_ARRAY, "post 5 open_stock ok")
	t.eq(j.e.s["stock"].size(), 85, "Pendry's Ferry stock: 79 choices + 6 folios")
	t.eq(j.e.s["stock"][0], "melee_3", "band-2 rotation starts melee_3")
	t.eq(
		j.e.s["stock"].slice(79),
		["folio_X", "folio_XVI", "club_gazette_1929", "club_gazette_1930",
			"club_gazette_1931", "club_gazette_1932"],
		"Pendry's Ferry folios",
	)
	t.eq(
		j.e.rng.log,
		[{"tick": 0, "caller": "root", "dist": "pick(79)", "result": 41}],
		"band-2 draw",
	)
	Paths.remove_tree(home)
	# Vendor=true switches the filter to value >= 8.
	pair = _fresh_engine("open_vendor")
	j = pair[0]
	home = pair[1]
	res = j.e.call_director("outfitter", "open_stock", {"post": 5, "vendor": true})
	t.eq(typeof(res), TYPE_ARRAY, "vendor open_stock ok")
	t.eq(j.e.s["stock"].size(), 72, "vendor stock: 66 choices + 6 folios")
	t.eq(j.e.s["stock"][0], "melee_24", "vendor rotation starts melee_24")
	t.eq(
		j.e.rng.log,
		[{"tick": 0, "caller": "root", "dist": "pick(66)", "result": 41}],
		"vendor draw",
	)
	var all_vendor_high := true
	for ident in j.e.s["stock"].slice(0, 66):
		var row: Dictionary = j.e.items[ident]
		if int(row["value"]) < 8:
			all_vendor_high = false
			break
	t.is_true(all_vendor_high, "every vendor choice value >= 8")
	var all_vendor_low := true
	for ident in j.e.s["stock"].slice(66):
		var row: Dictionary = j.e.items[ident]
		if int(row["value"]) >= 8:
			all_vendor_low = false
			break
	t.is_true(all_vendor_low, "vendor folios appended after choices")
	Paths.remove_tree(home)
	# Non-province posts use band 3: cap 15, no Terminus-only folios.
	pair = _fresh_engine("open_nonprovince")
	j = pair[0]
	home = pair[1]
	res = j.e.call_director("outfitter", "open_stock", {"post": 15})
	t.eq(typeof(res), TYPE_ARRAY, "non-province open_stock ok")
	t.eq(j.e.s["stock"].size(), 105, "band-3 stock: 100 choices + 5 folios")
	t.eq(j.e.s["stock"][0], "fire_7", "band-3 rotation starts fire_7")
	t.eq(
		j.e.s["stock"].slice(100),
		["folio_XVI", "club_gazette_1929", "club_gazette_1930",
			"club_gazette_1931", "club_gazette_1932"],
		"non-Terminus folios (sealed + gazettes)",
	)
	t.eq(
		j.e.rng.log,
		[{"tick": 0, "caller": "root", "dist": "pick(100)", "result": 41}],
		"band-3 draw",
	)
	Paths.remove_tree(home)
	# Unknown post surfaces the lookup error record and never mutates state.
	pair = _fresh_engine("open_badpost")
	j = pair[0]
	home = pair[1]
	var before_state := PyJson.dumps(j.e.s)
	var err: Variant = j.e.call_director("outfitter", "open_stock", {"post": 999})
	t.eq(typeof(err), TYPE_DICTIONARY, "bad post returns an error record")
	t.eq(str((err as Dictionary).get("__err__", "")), "DomainError", "error kind")
	t.eq(
		str((err as Dictionary).get("reason", "")),
		"Unknown posts identity: 999",
		"unknown post reason",
	)
	t.eq(PyJson.dumps(j.e.s), before_state, "state untouched")
	t.eq(j.e.rng.log, [], "no draw on bad post")
	Paths.remove_tree(home)


# --- save / continue round trip (parity script companion) -------------------


func test_session_save_continue_round_trip() -> void:
	var pair := _new_session("save_continue")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "white_hunter"})
	j.do("chr.accept", {"name": "New Explorer"})
	t.eq(e.s["roster"].size(), 7, "recruited before save")
	var save_evs: Array = j.do("session.save", {"slot": 1})
	t.eq(save_evs.size(), 1, "session.save one event")
	t.eq(save_evs[0]["kind"], "SAVE_WRITTEN", "SAVE_WRITTEN event")
	var slot_path: String = home.path_join("saves/slot1.json")
	t.eq(save_evs[0]["data"]["path"], slot_path, "slot path")
	t.is_true(FileAccess.file_exists(slot_path), "slot1 written")
	var saved_text := FileAccess.get_file_as_string(slot_path)
	t.is_true(
		saved_text.contains('"name": "New Explorer"'),
		"recruited member persisted in slot1",
	)
	var quit_evs: Array = j.do("session.quit_to_menu")
	t.eq(quit_evs[0]["kind"], "MENU", "quit_to_menu menu")
	t.eq(quit_evs[0]["data"]["menu_id"], "boot", "boot menu")
	t.eq(e.s["phase"], "boot", "boot phase")
	var cont: Array = j.do("session.continue", {"slot": 1})
	t.eq(cont.size(), 2, "continue MENU + STATE")
	t.eq(cont[0]["kind"], "MENU", "continue menu")
	t.eq(cont[0]["data"]["menu_id"], "post", "resumed post menu")
	t.eq(cont[1]["kind"], "STATE", "continue STATE")
	t.eq(cont[1]["data"], {"continued": 1}, "continued slot state")
	t.eq(e.s["phase"], "post", "restored phase post")
	t.eq(e.s["roster"].size(), 7, "roster restored")
	t.eq(e.s["roster"][-1]["name"], "New Explorer", "recruit restored")
	t.eq(e.s["roster"][-1].keys(), MEMBER_KEYS, "restored member key order")
	t.eq(e.s["script_ctx"], null, "restored context null")
	t.eq(e.s["stock"], EXPECTED_STOCK, "stock restored with the saved state")
	Paths.remove_tree(home)

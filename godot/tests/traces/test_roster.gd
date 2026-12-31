# Version: 0.2.0 | 2026-12-31
## Roster director tests (Task 14): ported from tests/traces/test_post_domain.py
## trace01_03 and the service-column roster flow of tests/test_presentation.py,
## plus unit-level types-of-args and rollback checks through dispatched
## production commands only (no GameState injection).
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
const CHARTER_STRAINS := [
	"club_stock", "crag_folk", "lake_folk", "mesa_folk", "scrub_folk",
]


func _home(tag: String) -> String:
	var rel := "user://tmp-t14-%s-%d-%d" % [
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


## Dispatch through Journey with allow_error so even a pre-implementation RED
## run records failures through t (no script-error assertion abort).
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


func _recruit(j, strain: String, prof: String, name: String, note: String) -> void:
	_do(j, "chr.begin_recruit", {}, note + " begin_recruit")
	_do(j, "chr.pick_strain", {"strain": strain}, note + " pick_strain")
	_do(j, "chr.pick_profession", {"prof": prof}, note + " pick_profession")
	_do(j, "chr.accept", {"name": name}, note + " accept")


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


## Canonical snapshot for deep state comparison: PyJson refuses non-string
## dict keys and expedition.ranks is int-keyed once mustered, so stringify
## keys on a copy before dumping.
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


func _roster_ids(roster: Array) -> Array:
	var out: Array = []
	for m in roster:
		out.append(m["id"])
	return out


func _ev(res: Array, index: int = 0) -> Dictionary:
	if res.size() > index and typeof(res[index]) == TYPE_DICTIONARY:
		return res[index]
	return {}


# --- muster / add / list ----------------------------------------------------


func test_muster_populates_roster_expedition_and_ranks() -> void:
	var pair := _fresh("muster")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	t.eq(e.s["roster"].size(), 6, "starter six stay in roster")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "members 1..6 in order")
	var ranks: Dictionary = e.s["expedition"]["ranks"]
	t.eq(ranks.keys(), [1, 2, 3, 4, 5, 6], "ranks keyed by int member ids")
	for mid in range(1, 7):
		t.eq(ranks.get(mid, null), "middle", "rank %d middle" % mid)
	t.eq(e.s["expedition"]["automaton"], null, "no automaton designated by muster")
	Paths.remove_tree(home)


func test_add_state_event_and_rejections_roll_back() -> void:
	var pair := _fresh("add_errors")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "add_errors")
	var e = j.e
	var res := _do(j, "chr.add", {"member": 1}, "add 1")
	t.eq(res.size(), 1, "add emits one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "add STATE event")
	t.eq(_ev(res).get("data", {}), {"added": 1}, "added delta")
	t.eq(_ev(res).get("data", {}).keys(), ["added"], "added key order")
	_expect_error(
		j, "chr.add", {"member": 1}, "Already in expedition.",
		"duplicate add 1",
	)
	t.eq(e.s["expedition"]["members"], [1], "member 1 remains after rejected add")
	_expect_error(
		j, "chr.add", {"member": null}, "Already in expedition.",
		"explicit null defaults to first expedition member",
	)
	_expect_error(
		j, "chr.add", {}, "Already in expedition.",
		"omitted member defaults to first expedition member",
	)
	for mid in [2, 3, 4, 5, 6]:
		_do(j, "chr.add", {"member": mid}, "add " + str(mid))
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "six mustered")
	_recruit(j, "club_stock", "white_hunter", "Seventh", "recruit seventh")
	t.eq(e.s["roster"].size(), 7, "seventh recruited")
	t.eq(e.s["roster"][-1]["id"], 7, "recruit id 7")
	_expect_error(
		j, "chr.add", {"member": 7}, "Expedition full.",
		"seventh member rejected at party cap",
	)
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "party unchanged at cap")
	Paths.remove_tree(home)


func test_list_members_payload_order_and_detachment() -> void:
	var pair := _fresh("list")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "list")
	var e = j.e
	var res := _do(j, "chr.list", {}, "list fresh")
	t.eq(res.size(), 1, "chr.list one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "chr.list STATE")
	var data: Dictionary = _ev(res).get("data", {})
	t.eq(data.keys(), ["roster", "automata"], "roster then automata key order")
	t.eq(data.get("roster", []).size(), 6, "six roster rows")
	t.eq(data.get("automata", []).size(), 3, "three automata rows")
	t.eq(
		PyJson.dumps(data.get("roster", [])),
		PyJson.dumps(e.s["roster"]),
		"roster payload matches engine state",
	)
	t.eq(
		PyJson.dumps(data.get("automata", [])),
		PyJson.dumps(e.s["automata"]),
		"automata payload matches engine state",
	)
	_do(j, "chr.rename", {"member": 1, "name": "Renamed"}, "rename before list")
	_do(j, "chr.add", {"member": 1}, "add before list")
	res = _do(j, "chr.list", {}, "list after changes")
	var roster_after: Array = _ev(res).get("data", {}).get("roster", [])
	if roster_after.size() > 0:
		t.eq(
			roster_after[0].get("name", ""),
			"Renamed",
			"list reflects renamed member",
		)
	t.eq(
		PyJson.dumps(_ev(res).get("data", {}).get("roster", [])),
		PyJson.dumps(e.s["roster"]),
		"updated roster payload matches state",
	)
	if roster_after.size() > 0:
		roster_after[0]["name"] = "Mutated"
	t.eq(e.s["roster"][0]["name"], "Renamed", "event payload detached from state")
	t.eq(res.size() > 0 and res[0].get("tick", -1) == e.s["tick"], true, "event stamped with post-tick")
	Paths.remove_tree(home)


# --- rename -----------------------------------------------------------------


func test_rename_updates_name_trims_and_validates() -> void:
	var pair := _fresh("rename")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var res := _do(j, "chr.rename", {"member": 1, "name": "Test Hunter"}, "rename")
	t.eq(res.size(), 1, "rename one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "rename STATE")
	t.eq(_ev(res).get("data", {}), {"renamed": 1}, "renamed delta")
	t.eq(_ev(res).get("data", {}).keys(), ["renamed"], "renamed key order")
	t.eq(e.s["roster"][0]["name"], "Test Hunter", "name updated")
	_do(j, "chr.rename", {"member": 2, "name": "  Spaced Name  "}, "trim rename")
	t.eq(e.s["roster"][1]["name"], "Spaced Name", "name stripped before storage")
	var name40 := "L".repeat(40)
	_do(j, "chr.rename", {"member": 3, "name": name40}, "40-char rename")
	t.eq(e.s["roster"][2]["name"], name40, "40-char name accepted")
	for bad in ["", "   ", "x".repeat(41), 123, null, true, ["x"], {"n": "x"}]:
		_expect_error(
			j, "chr.rename", {"member": 1, "name": bad},
			"Name must contain 1..40 characters.",
			"bad name " + var_to_str(bad),
		)
	t.eq(e.s["roster"][0]["name"], "Test Hunter", "name unchanged after bad names")
	_expect_error(
		j, "chr.rename", {"member": 999, "name": ""},
		"Name must contain 1..40 characters.",
		"name validation precedes member lookup",
	)
	_expect_error(
		j, "chr.rename", {"member": 999, "name": "Valid"}, "Unknown member.",
		"rename unknown member",
	)
	_expect_error(
		j, "chr.rename", {"member": "1", "name": "Valid"}, "Unknown member.",
		"rename non-int member",
	)
	_expect_error(
		j, "chr.rename", {},
		"Invalid command arguments. rename() missing 2 required positional arguments: 'member' and 'name'",
		"rename missing both args",
	)
	_expect_error(
		j, "chr.rename", {"member": 1},
		"Invalid command arguments. rename() missing 1 required positional argument: 'name'",
		"rename missing name",
	)
	_expect_error(
		j, "chr.rename", {"name": "X"},
		"Invalid command arguments. rename() missing 1 required positional argument: 'member'",
		"rename missing member",
	)
	Paths.remove_tree(home)


# --- drop -------------------------------------------------------------------


func test_drop_removes_rank_sets_resident_and_rejects() -> void:
	var pair := _fresh("drop")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var res := _do(j, "chr.drop", {"member": 6}, "drop 6")
	t.eq(res.size(), 1, "drop one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "drop STATE")
	t.eq(_ev(res).get("data", {}), {"dropped": 6}, "dropped delta")
	t.eq(_ev(res).get("data", {}).keys(), ["dropped"], "dropped key order")
	var ranks: Dictionary = e.s["expedition"]["ranks"]
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5], "member 6 removed")
	t.is_true(not ranks.has(6), "rank 6 removed")
	t.is_true(not ranks.has("6"), "no string-keyed rank left behind")
	t.eq(e.s["roster"].size(), 6, "dropped member remains in roster")
	var m6: Dictionary = e.s["roster"][5]
	t.eq(m6["id"], 6, "roster row 6 intact")
	t.eq(m6["resident_post"], e.s["post_context"], "resident_post pinned on drop")
	_expect_error(
		j, "chr.drop", {"member": 6}, "Not in expedition.",
		"drop non-expedition member",
	)
	_expect_error(j, "chr.drop", {"member": 999}, "Unknown member.", "drop unknown member")
	_expect_error(j, "chr.drop", {"member": "6"}, "Unknown member.", "drop string member")
	_expect_error(
		j, "chr.drop", {},
		"Invalid command arguments. drop() missing 1 required positional argument: 'member'",
		"drop missing member",
	)
	res = _do(j, "chr.drop", {"member": 1}, "drop 1")
	t.eq(_ev(res).get("data", {}), {"dropped": 1}, "drop 1 delta")
	t.eq(e.s["expedition"]["members"], [2, 3, 4, 5], "member 1 removed")
	# Rollback reassigns e.s, so re-fetch the live ranks dictionary.
	ranks = e.s["expedition"]["ranks"]
	t.is_true(not ranks.has(1), "rank 1 removed")
	_expect_error(
		j, "chr.drop", {"member": null}, "Not in expedition.",
		"null member resolves to first expedition member and fails membership",
	)
	res = _do(j, "chr.add", {"member": 1}, "re-add 1")
	t.eq(_ev(res).get("data", {}), {"added": 1}, "re-add delta")
	t.eq(e.s["expedition"]["members"], [2, 3, 4, 5, 1], "re-added at end")
	t.eq(
		e.s["expedition"]["ranks"].get(1, null), "middle",
		"rank reset middle on re-add",
	)
	_expect_error(
		j, "chr.add", {"member": null}, "Already in expedition.",
		"add default resolves to first expedition member",
	)
	Paths.remove_tree(home)


# --- purge ------------------------------------------------------------------


func test_purge_requires_bool_true_confirm_and_removes_permanently() -> void:
	var pair := _fresh("purge")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	for confirm in [false, 1, 0, "true", null, [], {}]:
		_expect_error(
			j, "chr.purge", {"member": 1, "confirm": confirm},
			"Confirm permanent purge.",
			"purge confirm " + var_to_str(confirm),
		)
	_expect_error(
		j, "chr.purge", {"member": 1}, "Confirm permanent purge.",
		"purge missing confirm defaults false",
	)
	_expect_error(
		j, "chr.purge", {"confirm": true},
		"Invalid command arguments. purge() missing 1 required positional argument: 'member'",
		"purge missing member",
	)
	t.eq(e.s["roster"].size(), 6, "roster unchanged after rejected purges")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "party unchanged")
	var res := _do(j, "chr.purge", {"member": 1, "confirm": true}, "purge 1")
	t.eq(res.size(), 1, "purge one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "purge STATE")
	t.eq(_ev(res).get("data", {}), {"purged": 1}, "purged delta")
	t.eq(_ev(res).get("data", {}).keys(), ["purged"], "purged key order")
	t.eq(e.s["roster"].size(), 5, "roster reduced by one")
	t.eq(_roster_ids(e.s["roster"]), [2, 3, 4, 5, 6], "member 1 gone from roster")
	t.eq(e.s["expedition"]["members"], [2, 3, 4, 5, 6], "member 1 dropped from party")
	t.is_true(not e.s["expedition"]["ranks"].has(1), "member 1 rank gone")
	_do(j, "chr.drop", {"member": 2}, "drop 2 before purge")
	res = _do(j, "chr.purge", {"member": 2, "confirm": true}, "purge non-party member")
	t.eq(_ev(res).get("data", {}), {"purged": 2}, "purged non-party member")
	t.eq(_roster_ids(e.s["roster"]), [3, 4, 5, 6], "member 2 permanently gone")
	t.eq(e.s["expedition"]["members"], [3, 4, 5, 6], "party unchanged by non-party purge")
	_expect_error(
		j, "chr.purge", {"member": 99, "confirm": true}, "Unknown member.",
		"purge unknown member",
	)
	_recruit(j, "club_stock", "white_hunter", "Reuse", "recruit after purge")
	t.eq(e.s["roster"].size(), 5, "recruit added to reduced roster")
	t.eq(e.s["roster"][-1]["id"], 1, "lowest free id 1 reused")
	t.eq(e.s["roster"][-1]["name"], "Reuse", "new recruit name")
	Paths.remove_tree(home)


# --- designate automaton ----------------------------------------------------


func test_designate_automaton_forms_and_rejections() -> void:
	var pair := _fresh("designate")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "designate")
	var e = j.e
	t.eq(e.s["automata"].size(), 3, "three automata loaded")
	t.eq(e.s["automata"][0].get("id", null), 28, "first automaton id 28")
	t.eq(e.s["automata"][1].get("name", ""), "Mist", "second automaton Mist")
	t.eq(e.s["expedition"]["automaton"], null, "no automaton at start")
	var res := _do(j, "chr.designate_auto", {"automaton": "air"}, "air")
	t.eq(res.size(), 1, "designate one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "designate STATE")
	t.eq(_ev(res).get("data", {}), {"automaton": 30}, "automaton delta")
	t.eq(_ev(res).get("data", {}).keys(), ["automaton"], "automaton key order")
	t.eq(e.s["expedition"]["automaton"], 30, "air is id 30")
	t.eq(e.s["expedition"]["members"], [], "designation consumes no party slot")
	t.eq(e.s["roster"].size(), 6, "designation leaves roster untouched")
	_do(j, "chr.designate_auto", {"automaton": 29}, "by id")
	t.eq(e.s["expedition"]["automaton"], 29, "id 29 designated")
	_do(j, "chr.designate_auto", {"automaton": "MIST"}, "case-insensitive name")
	t.eq(e.s["expedition"]["automaton"], 29, "MIST matches Mist")
	_do(j, "chr.designate_auto", {"kind": "mud"}, "by kind")
	t.eq(e.s["expedition"]["automaton"], 28, "kind mud matches Mud")
	_do(j, "chr.designate_auto", {"name": "AIR"}, "by name")
	t.eq(e.s["expedition"]["automaton"], 30, "name AIR matches Air")
	_do(
		j, "chr.designate_auto", {"automaton": "", "kind": "Mist", "name": "Air"},
		"falsy automaton falls back to kind",
	)
	t.eq(e.s["expedition"]["automaton"], 29, "kind wins over name")
	_do(
		j, "chr.designate_auto", {"automaton": null, "kind": "", "name": "air"},
		"falsy kind falls back to name",
	)
	t.eq(e.s["expedition"]["automaton"], 30, "name fallback")
	_do(j, "chr.designate_auto", {"automaton": 28.0}, "float id matches int")
	t.eq(e.s["expedition"]["automaton"], 28, "numeric float id designated")
	_do(j, "chr.designate_auto", {"automaton": "air"}, "restore air")
	t.eq(e.s["expedition"]["automaton"], 30, "air restored")
	for bad in [
		{"automaton": "smoke"}, {}, {"automaton": "30"}, {"automaton": [30]},
		{"automaton": 999}, {"automaton": true}, {"kind": "smoke"},
		{"automaton": "", "kind": "", "name": ""},
	]:
		_expect_error(
			j, "chr.designate_auto", bad, "Unknown automaton.",
			"bad designation " + var_to_str(bad),
		)
	t.eq(e.s["expedition"]["automaton"], 30, "last good designation intact")
	Paths.remove_tree(home)


# --- inspect ----------------------------------------------------------------


func test_inspect_default_member_and_full_sheet() -> void:
	var pair := _fresh("inspect")
	var j = pair[0]
	var home: String = pair[1]
	_do(j, "session.new", {}, "inspect")
	var e = j.e
	_expect_error(
		j, "post.inspect", {}, "Unknown member.",
		"inspect default with empty expedition",
	)
	for mid in range(1, 7):
		_do(j, "chr.add", {"member": mid}, "inspect add " + str(mid))
	var res := _do(j, "post.inspect", {}, "inspect default")
	t.eq(res.size(), 1, "inspect one event")
	t.eq(_ev(res).get("kind", ""), "STATE", "inspect STATE")
	var data: Dictionary = _ev(res).get("data", {})
	t.eq(data.keys(), ["member"], "member key order")
	var sheet: Dictionary = data.get("member", {})
	t.eq(sheet.keys(), MEMBER_KEYS, "full sheet member keys")
	t.eq(sheet, e.s["roster"][0], "inspect returns roster row 1")
	t.eq(sheet.get("id", null), 1, "default member id 1")
	t.eq(sheet.get("name", ""), "Arden", "default member Arden")
	t.eq(sheet.get("strain", ""), "club_stock", "sheet strain")
	t.eq(sheet.get("profession", ""), "white_hunter", "sheet profession")
	t.eq(sheet.get("standing", ""), "artisan", "sheet standing")
	t.eq(
		sheet.get("attrs", {}),
		{"str": 11, "int": 6, "dex": 10, "con": 11, "cha": 3},
		"sheet attrs oracle",
	)
	t.eq(sheet.get("luck", null), 11, "sheet luck oracle")
	t.eq(sheet.get("age_days", null), 7200, "sheet age_days oracle")
	t.eq(sheet.get("credit", null), 1000, "sheet credit oracle")
	t.eq(sheet.get("feats", []), [5], "sheet feat oracle")
	t.eq(sheet.get("slots_left", null), 0, "sheet slots oracle")
	t.eq(sheet.get("creation_attr_sum", null), 41, "sheet attr sum oracle")
	t.eq(sheet.get("resident_post", null), 1, "sheet resident_post")
	t.eq(sheet.get("vital", ""), "okay", "sheet vital")
	t.eq(sheet.get("items", []).size(), 4, "sheet carries four kit items")
	res = _do(j, "post.inspect", {"member": 2}, "inspect explicit 2")
	t.eq(
		_ev(res).get("data", {}).get("member", {}).get("id", null),
		2,
		"explicit member 2",
	)
	# Python numeric equality: 1.0 matches int member id 1.
	res = _do(j, "post.inspect", {"member": 1.0}, "inspect float member")
	t.eq(
		_ev(res).get("data", {}).get("member", {}).get("id", null),
		1,
		"float member matches int id",
	)
	_do(j, "chr.drop", {"member": 1}, "drop 1 for default shift")
	res = _do(j, "post.inspect", {}, "inspect default after drop")
	t.eq(
		_ev(res).get("data", {}).get("member", {}).get("id", null),
		2,
		"default is new first expedition member",
	)
	for mid in [2, 3, 4, 5, 6]:
		_do(j, "chr.drop", {"member": mid}, "drop %d" % mid)
	_expect_error(
		j, "post.inspect", {}, "Unknown member.",
		"inspect default with empty party after drops",
	)
	_expect_error(j, "post.inspect", {"member": 99}, "Unknown member.", "inspect 99")
	_expect_error(j, "post.inspect", {"member": 0}, "Unknown member.", "inspect 0")
	_expect_error(j, "post.inspect", {"member": -1}, "Unknown member.", "inspect -1")
	_expect_error(j, "post.inspect", {"member": "1"}, "Unknown member.", "inspect str")
	_expect_error(j, "post.inspect", {"member": true}, "Unknown member.", "inspect bool")
	_expect_error(
		j, "post.inspect", {"member": [1]}, "Unknown member.", "inspect list"
	)
	Paths.remove_tree(home)


# --- trace01_03 port + presentation service-column flow ----------------------


func test_trace01_03_muster_residence_and_recruit() -> void:
	# TRACE-01/02/03; FR-CHR-001–008; BR-3/8 (roster sections).
	var pair := _fresh("trace0103")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	t.eq(e.s["roster"].size(), 6, "six starter members")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "expedition 1..6")
	var before := _snapshot(e.s)
	var rng := PyJson.dumps(e.rng.state())
	var dup: Array = j.do("chr.add", {"member": 1}, null, true)
	t.eq(dup.size(), 1, "duplicate add emits one event")
	t.eq(_ev(dup).get("kind", ""), "ERROR", "duplicate add is ERROR")
	t.eq(_snapshot(e.s), before, "duplicate add rolls back full state")
	t.eq(PyJson.dumps(e.rng.state()), rng, "duplicate add consumes no draws")
	_do(j, "chr.rename", {"member": 1, "name": "Test Hunter"}, "trace rename")
	t.eq(e.s["roster"][0]["name"], "Test Hunter", "trace rename applied")
	_do(j, "chr.drop", {"member": 6}, "trace drop 6")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5], "trace drop removed 6")
	_recruit(j, "STRANGE", "white_hunter", "New Explorer", "trace recruit")
	t.eq(e.s["roster"].size(), 7, "recruit added")
	var recruit: Dictionary = e.s["roster"][-1]
	t.eq(recruit["id"], 7, "recruit id 7")
	t.eq(recruit["name"], "New Explorer", "recruit name")
	t.is_true(
		not CHARTER_STRAINS.has(recruit["strain"]),
		"STRANGE recruit is not a charter strain",
	)
	var caps: Dictionary = e.lookup("strains", recruit["strain"])["caps"]
	var within_caps := true
	for k in recruit["attrs"]:
		if int(recruit["attrs"][k]) > int(caps[k]):
			within_caps = false
	t.is_true(within_caps, "recruit attrs within strain caps")
	t.eq(
		recruit["resident_post"], e.s["post_context"],
		"recruit resident at current post",
	)
	_do(j, "chr.add", {"member": recruit["id"]}, "trace add recruit")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 7], "recruit mustered")
	t.eq(e.s["expedition"]["ranks"].get(7, null), "middle", "recruit rank middle")
	_do(j, "chr.designate_auto", {"automaton": "air"}, "trace designate air")
	t.eq(e.s["expedition"]["automaton"], 30, "air automaton 30")
	_do(
		j, "chr.purge", {"member": recruit["id"], "confirm": true},
		"trace purge recruit",
	)
	t.eq(e.s["roster"].size(), 6, "purge restores roster to six")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5], "purge drops from party")
	t.is_true(not e.s["expedition"]["ranks"].has(7), "purge drops rank")
	var list_res := _do(j, "chr.list", {}, "trace list")
	t.eq(
		_ev(list_res).get("data", {}).keys(),
		["roster", "automata"],
		"list key order",
	)
	t.eq(
		PyJson.dumps(_ev(list_res).get("data", {}).get("roster", [])),
		PyJson.dumps(e.s["roster"]),
		"list roster matches state",
	)
	var insp := _do(j, "post.inspect", {"member": 1}, "trace inspect")
	var sheet: Dictionary = _ev(insp).get("data", {}).get("member", {})
	t.eq(sheet.get("name", ""), "Test Hunter", "inspect sees renamed member")
	t.eq(sheet.keys(), MEMBER_KEYS, "inspect full sheet keys")
	t.eq(sheet, e.s["roster"][0], "inspect equals full roster sheet")
	Paths.remove_tree(home)


func test_presentation_service_columns_after_recruitment() -> void:
	# FR-UIX-002 / FR-CHR-001: column 6 can contain roster member 7.
	var pair := _fresh("presentation")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_do(j, "chr.drop", {"member": 6}, "presentation drop 6")
	_recruit(j, "club_stock", "white_hunter", "New Hunter", "presentation recruit")
	t.eq(e.s["roster"][-1]["id"], 7, "new recruit id 7")
	_do(j, "chr.add", {"member": 7}, "presentation add 7")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 7], "column 6 holds member 7")
	var insp: Array = j.do("post.inspect", {}, 6, true)
	t.eq(insp.size(), 1, "column 6 inspect one event")
	t.eq(_ev(insp).get("kind", ""), "STATE", "column 6 inspect STATE")
	t.eq(
		_ev(insp).get("data", {}).get("member", {}).get("id", null),
		7,
		"column 6 maps to member 7",
	)
	t.eq(
		_ev(insp).get("data", {}).get("member", {}).get("name", ""),
		"New Hunter",
		"column 6 sheet name",
	)
	var first: Array = j.do("post.inspect", {}, 1, true)
	t.eq(
		_ev(first).get("data", {}).get("member", {}).get("id", null),
		1,
		"column 1 maps to member 1",
	)
	var before := _snapshot(e.s)
	var bad: Array = j.do("post.inspect", {}, 7, true)
	t.eq(bad.size(), 1, "column 7 rejected one event")
	t.eq(_ev(bad).get("kind", ""), "ERROR", "column 7 ERROR")
	t.eq(
		_ev(bad).get("data", {}).get("reason", ""),
		"actor must be a column index in 1..6",
		"column 7 reason",
	)
	t.eq(_snapshot(e.s), before, "column 7 rejection rolls back")
	Paths.remove_tree(home)


# --- malformed member args --------------------------------------------------


func test_malformed_member_args_reject_without_crash() -> void:
	var pair := _fresh("malformed")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	for bad in [true, false, "1", [1], {"id": 1}, 3.5, 0, -1, 999]:
		var tag := var_to_str(bad)
		_expect_error(
			j, "chr.drop", {"member": bad}, "Unknown member.",
			"drop bad member " + tag,
		)
		_expect_error(
			j, "chr.rename", {"member": bad, "name": "Valid"}, "Unknown member.",
			"rename bad member " + tag,
		)
		_expect_error(
			j, "chr.purge", {"member": bad, "confirm": true}, "Unknown member.",
			"purge bad member " + tag,
		)
		_expect_error(
			j, "post.inspect", {"member": bad}, "Unknown member.",
			"inspect bad member " + tag,
		)
		_expect_error(
			j, "chr.add", {"member": bad}, "Unknown member.",
			"add bad member " + tag,
		)
	t.eq(j.e.s["roster"].size(), 6, "malformed args never mutated roster")
	t.eq(j.e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "party intact")
	Paths.remove_tree(home)

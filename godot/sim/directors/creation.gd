# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/creation.py: production recruitment and the
## starter roster (FR-CHR-001/002; BR-3). Handler convention (all director
## tasks): each verb method takes (engine, args Dictionary) and returns an
## Array of events or a single error record (Dictionary carrying __err__).
## body.fresh is inlined here as a fresh six-area body over
## rules.body_areas (Task 17 replaces it with the body director's fresh).
class_name CreationDirector
extends RefCounted

const DIRECTOR_NAME := "creation"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Python truthiness for argument values: null, false, 0, "" and empty
## containers are falsy (GDScript bool() errors on null and treats
## containers as always truthy).
static func _py_truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0
		TYPE_STRING:
			return (v as String) != ""
		TYPE_ARRAY:
			return not (v as Array).is_empty()
		TYPE_DICTIONARY:
			return not (v as Dictionary).is_empty()
		_:
			return true


## CPython type(v).__name__ for the argument-binding style messages.
static func _py_type_name(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "NoneType"
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "int"
		TYPE_FLOAT:
			return "float"
		TYPE_STRING:
			return "str"
		TYPE_ARRAY:
			return "list"
		TYPE_DICTIONARY:
			return "dict"
		_:
			return "object"


## Python's second dispatch except branch: TypeError/KeyError/ValueError and
## friends become a bad_args rejection whose reason is text("bad_args") plus
## the exception text. The port builds the same record from explicit guards.
static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## Port of roll_member(e, strain, prof, mid): returns the member Dictionary
## or an error record. Dictionary key order is the save-format contract.
func roll_member(e, strain, prof, mid: int) -> Variant:
	var st_v: Variant = e.lookup("strains", strain)
	if _is_error(st_v):
		return st_v
	var st: Dictionary = st_v
	var p_v: Variant = e.lookup("professions", prof)
	if _is_error(p_v):
		return p_v
	var p: Dictionary = p_v
	var start: Dictionary = e.data["starting_tables"][0]
	var allowed: bool = st["kind"] == "charter" or (st["professions_allowed"] as Array).has(prof)
	var err: Dictionary = Support.require(
		allowed, "runtime_profession_unavailable_for_this_strain"
	)
	if not err.is_empty():
		return err
	# attrs: zip(st["caps"], p["attr_mods"]) in dictionary insertion order,
	# one 3d6 draw per ability in that same order.
	var caps: Dictionary = st["caps"]
	var mods: Array = p["attr_mods"]
	var dice: Array = start["creation_dice"]
	var attrs: Dictionary = {}
	var cap_keys: Array = caps.keys()
	var attr_count: int = mini(cap_keys.size(), mods.size())
	for idx in attr_count:
		var k: Variant = cap_keys[idx]
		var rolled: int = e.rng.dice(int(dice[0]), int(dice[1]))
		var value: int = maxi(3, rolled + int(mods[idx]))
		attrs[k] = mini(int(caps[k]), value)
	# standing: strange strains use the shared strange_weights, charter
	# strains use the profession's standing_weights; default is the last.
	var weights: Array = (
		start["strange_weights"] if st["kind"] == "strange" else p["standing_weights"]
	)
	var roll100: int = e.rng.d100()
	var cumulative := 0
	var standings: Array = start["standings"]
	var standing: Variant = standings[standings.size() - 1]
	var standing_count: int = mini(standings.size(), weights.size())
	for idx in standing_count:
		cumulative += int(weights[idx])
		if roll100 <= cumulative:
			standing = standings[idx]
			break
	attrs["cha"] = maxi(3, int(attrs["cha"]) + int(st["impression_cha_delta"]))
	# skills: fresh copy of the profession base, then strain and profession
	# additions in that order.
	var starting_skills: Dictionary = start["starting_skills"]
	if not starting_skills.has(prof):
		return _bad_args(e, "'%s'" % [str(prof)])
	var skills: Dictionary = Support.thaw(starting_skills[prof])
	var adds_list: Array = [
		(start["strain_skill_adds"] as Dictionary).get(strain, {}),
		(start["profession_skill_adds"] as Dictionary).get(prof, {}),
	]
	for adds_v in adds_list:
		var adds: Dictionary = adds_v
		for k in adds:
			if not skills.has(k):
				return _bad_args(e, "'%s'" % [str(k)])
			skills[k] = int(skills[k]) + int(adds[k])
	var hp_table: Array = p["hp_table"]
	var mp_table: Array = p["mp_table"]
	var hp: int = int(hp_table[0])
	var mp: int = int(mp_table[0])
	# starting kit and in_use map (skip without skin; fire family gets the
	# default bow skin). The kit order is the content start_kit order.
	var kit: Array = []
	var in_use: Dictionary = {}
	var start_kit: Array = p["start_kit"]
	var item_table: Dictionary = e.items
	for item_v in start_kit:
		if not item_table.has(item_v):
			return _bad_args(e, "'%s'" % [str(item_v)])
		var item_row: Dictionary = item_table[item_v]
		var skin: Variant = "bow" if item_row["family"] == "fire" else null
		kit.append({"item_id": item_v, "skin": skin, "bound": false})
		in_use[item_row["family"]] = item_v
	var matrix_v: Variant = e.lookup("feat_matrix", prof)
	if _is_error(matrix_v):
		return matrix_v
	var matrix: Dictionary = matrix_v
	var feats: Array = [matrix["levels"][0][0]]
	var luck_roll: int = e.rng.dice(1, 6)
	var age_days: int = int(
		float(st["lifespan_years"]) * float(e.rules["year_days"])
		* float(start["age_lifespan_fraction"])
	)
	var slots_left: int = maxi(
		0, int(p["feat_rate"]) + maxi(0, int(attrs["int"]) - 10) - 1
	)
	var credit: Variant = (start["credit_by_standing"] as Dictionary)[standing]
	# body.fresh (Task 17 owns the body director): fresh areas in rules order.
	var body: Dictionary = {}
	for area_v in e.rules["body_areas"]:
		body[area_v] = {"sev": "ok", "dmg_taken": 0}
	var attr_sum := 0
	for k in attrs:
		attr_sum += int(attrs[k])
	return {
		"id": mid,
		"name": "",
		"strain": strain,
		"profession": prof,
		"standing": standing,
		"attrs": attrs,
		"luck": 7 + luck_roll,
		"age_days": age_days,
		"level": 1,
		"xp": 0,
		"hp_cur": hp,
		"hp_max": hp,
		"mp_cur": mp,
		"mp_max": mp,
		"spent_mp": false,
		"skills": skills,
		"feats": feats,
		"rites": [],
		"slots_left": slots_left,
		"items": kit,
		"in_use": in_use,
		"credit": credit,
		"trainings_taken": 0,
		"resident_post": e.s["post_context"],
		"body": body,
		"vital": "okay",
		"frozen": false,
		"creation_attr_sum": attr_sum,
		"decline_applied": 0,
	}


## Called by core's session_new: roll the starter six in table order and
## append them to the roster. Returns [] on success or the error record.
func starter_six(e, _args: Dictionary = {}) -> Variant:
	var start: Dictionary = e.data["starting_tables"][0]
	var strains: Array = start["starter_strains"]
	var professions: Array = start["starter_professions"]
	var names: Array = start["starter_names"]
	var count: int = mini(mini(strains.size(), professions.size()), names.size())
	for idx in count:
		var mid: int = idx + 1
		var m_v: Variant = roll_member(e, strains[idx], professions[idx], mid)
		if _is_error(m_v):
			return m_v
		var m: Dictionary = m_v
		m["name"] = names[idx]
		(e.s["roster"] as Array).append(m)
	return []


func begin_recruit(e, _args: Dictionary = {}) -> Variant:
	var err: Dictionary = Support.require(
		(e.s["roster"] as Array).size() < int(e.rules["roster_cap"]),
		"runtime_roster_full",
	)
	if not err.is_empty():
		return err
	e.s["script_ctx"] = {"recruit": {}}
	return [Events.menu("strain", {}, [])]


func pick_strain(e, args: Dictionary = {}) -> Variant:
	if not args.has("strain"):
		return _bad_args(
			e, "pick_strain() missing 1 required positional argument: 'strain'"
		)
	var ctx: Variant = e.s.get("script_ctx", null)
	var has_recruit := false
	if typeof(ctx) == TYPE_DICTIONARY:
		has_recruit = (ctx as Dictionary).has("recruit")
	var err: Dictionary = Support.require(
		has_recruit, "runtime_begin_recruitment_first"
	)
	if not err.is_empty():
		return err
	var strain_v: Variant = args.get("strain", null)
	if typeof(strain_v) != TYPE_STRING:
		return _bad_args(
			e, "'%s' object has no attribute 'upper'" % _py_type_name(strain_v)
		)
	var strain: String = strain_v
	if strain.to_upper() == "STRANGE":
		var ids: Array = []
		for s in e.data["strains"]:
			if s["kind"] == "strange":
				ids.append(s["id"])
		strain = e.rng.pick(ids)
	var st_v: Variant = e.lookup("strains", strain)
	if _is_error(st_v):
		return st_v
	e.s["script_ctx"]["recruit"]["strain"] = strain
	return [Events.menu("profession", {"strain": strain}, [])]


func pick_profession(e, args: Dictionary = {}) -> Variant:
	if not args.has("prof"):
		return _bad_args(
			e, "pick_profession() missing 1 required positional argument: 'prof'"
		)
	var prof: Variant = args.get("prof", null)
	var ctx_v: Variant = e.s.get("script_ctx", null)
	var strain: Variant = null
	var has_strain := false
	if typeof(ctx_v) == TYPE_DICTIONARY and not (ctx_v as Dictionary).is_empty():
		var recruit_v: Variant = (ctx_v as Dictionary).get("recruit", {})
		if (
			typeof(recruit_v) == TYPE_DICTIONARY
			and not (recruit_v as Dictionary).is_empty()
		):
			strain = (recruit_v as Dictionary).get("strain", null)
			has_strain = _py_truthy(strain)
	var err: Dictionary = Support.require(
		has_strain, "runtime_choose_a_strain_first"
	)
	if not err.is_empty():
		return err
	# First free id in 1..roster_cap (roster ids are unique).
	var ids: Dictionary = {}
	for row in e.s["roster"]:
		ids[row["id"]] = true
	var cap: int = int(e.rules["roster_cap"])
	var mid := 0
	for i in range(1, cap + 1):
		if not ids.has(i):
			mid = i
			break
	if mid == 0:
		return Errors.domain("", "runtime_roster_full")
	var cand_v: Variant = roll_member(e, strain, prof, mid)
	if _is_error(cand_v):
		return cand_v
	var candidate: Dictionary = cand_v
	e.s["script_ctx"]["recruit"]["candidate"] = candidate
	return [
		Events.state({"candidate": candidate}),
		Events.menu("accept", {}, []),
	]


func accept(e, args: Dictionary = {}) -> Variant:
	var ctx_v: Variant = e.s.get("script_ctx", null)
	var candidate_v: Variant = null
	if typeof(ctx_v) == TYPE_DICTIONARY and not (ctx_v as Dictionary).is_empty():
		var recruit_v: Variant = (ctx_v as Dictionary).get("recruit", {})
		if typeof(recruit_v) == TYPE_DICTIONARY:
			candidate_v = (recruit_v as Dictionary).get("candidate", null)
	var err: Dictionary = Support.require(
		_py_truthy(candidate_v), "runtime_no_candidate"
	)
	if not err.is_empty():
		return err
	var name: Variant = args.get("name", "Explorer")
	var valid_name := false
	if typeof(name) == TYPE_STRING:
		var nm: String = name
		valid_name = nm.strip_edges() != "" and nm.length() <= 40
	err = Support.require(
		valid_name, "runtime_name_must_contain_1_40_characters"
	)
	if not err.is_empty():
		return err
	var m: Dictionary = candidate_v
	m["name"] = (name as String).strip_edges()
	(e.s["roster"] as Array).append(m)
	e.s["script_ctx"] = null
	return [Events.state({"recruited": m["id"]}), Events.menu("chapter", {}, [])]


func reject(e, _args: Dictionary = {}) -> Variant:
	e.s["script_ctx"] = null
	return [Events.menu("chapter", {}, [])]

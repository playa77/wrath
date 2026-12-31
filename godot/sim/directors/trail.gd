# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/trail.py: terrain traversal, hazards, camps and
## approach prompts (FR-WLD). Handler convention: each verb method takes
## (engine, args Dictionary) and returns an Array of events or a single
## error record (Dictionary carrying __err__).
##
## Direct cross-director calls (locked contracts): dead-party step delegates
## to e.call_director("tribunal", "judge", {}) (T26); perform forwards the
## args dict unchanged to feats.perform (T22); use_tonic builds a copy with
## item = tonic or item and tonic erased for outfitter.use_item (live);
## camp_rest's ambush delegates to encounters.begin_ambush, and step's
## encounter roll to encounters.begin_random with {"terrain": table_id,
## "band": band}.
##
## Day costs come from rules.travel_days (OQ-6); swim/lava hazards use
## Body.apply_damage with rules.drowning / rules.lava_burn; Timekeep.advance
## may return a DomainError record which is propagated unchanged.
##
## Type safety: malformed args/content never raise GDScript runtime errors;
## invalid direction is checked before party, a non-string dir is rejected,
## feature pos comparison is type-gated, and malformed map/travel data
## becomes bad_args instead of a crash.
class_name TrailDirector
extends RefCounted

const DIRECTOR_NAME := "trail"

const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")
const Timekeep := preload("res://sim/timekeep.gd")

const DIRECTIONS := {"N": [0, -1], "S": [0, 1], "E": [1, 0], "W": [-1, 0]}
const ENCOUNTER_TERRAINS := ["trail", "badlands", "swamp", "escarpment", "river"]


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Python truthiness (null, false, 0, "" and empty containers are falsy).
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


## Engine equality convention: same-type pairs and numeric int/float pairs
## compare like Python; every other cross-type pair is False.
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## Python `f["pos"] == [x, y]` type-safely: two-element numeric array.
static func _point_eq(pos_v: Variant, x: int, y: int) -> bool:
	if typeof(pos_v) != TYPE_ARRAY:
		return false
	var pos: Array = pos_v
	if pos.size() != 2:
		return false
	return _safe_eq(pos[0], x) and _safe_eq(pos[1], y)


## Python `feature["id"] in world["sites"]`: a dict key lookup; unhashable
## ids are simply not members (the shipped state always has a dict).
static func _sites_has(sites_v: Variant, ident: Variant) -> bool:
	if typeof(sites_v) != TYPE_DICTIONARY:
		return false
	if typeof(ident) in [TYPE_ARRAY, TYPE_DICTIONARY]:
		return false
	return (sites_v as Dictionary).has(ident)


## Port of step(e, dir, **a): validate direction/party/prompt, move on the
## current map (border escarpment blocked, interiors passable), advance
## calendar days, apply river/lava hazards, delegate a dead party to
## tribunal.judge, then resolve post/resthouse/site/return features before
## the OQ-19 per-terrain encounter roll and every-10th-move camp.
func step(e, args: Dictionary = {}) -> Variant:
	var dir: Variant = args.get("dir", null)
	var err: Dictionary = Support.require(
		typeof(dir) == TYPE_STRING and DIRECTIONS.has(dir),
		"runtime_invalid_direction",
	)
	if not err.is_empty():
		return err
	err = Support.require(not Support.party(e).is_empty(), e.text("no_party"))
	if not err.is_empty():
		return err
	var ctx_v: Variant = e.s.get("script_ctx", null)
	var is_script := false
	if typeof(ctx_v) == TYPE_DICTIONARY:
		is_script = _safe_eq((ctx_v as Dictionary).get("kind", null), "script")
	err = Support.require(
		not is_script, "runtime_answer_the_current_prompt_first",
	)
	if not err.is_empty():
		return err
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var world: Dictionary = world_v
	var map_id: Variant = world.get("map_id", null)
	if typeof(map_id) != TYPE_STRING:
		return _bad_args(e, "'map_id'")
	var doc_v: Variant = e.lookup(map_id, map_id)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "map document")
	var doc: Dictionary = doc_v
	var delta: Array = DIRECTIONS[dir]
	var pos_v: Variant = world.get("pos", null)
	if typeof(pos_v) != TYPE_ARRAY or (pos_v as Array).size() < 2:
		return _bad_args(e, "pos")
	var x: int = int((pos_v as Array)[0]) + int(delta[0])
	var y: int = int((pos_v as Array)[1]) + int(delta[1])
	var width: int = int(doc.get("width", 0))
	var height: int = int(doc.get("height", 0))
	err = Support.require(
		0 <= x and x < width and 0 <= y and y < height, e.text("blocked"),
	)
	if not err.is_empty():
		return err
	var grid_v: Variant = doc.get("grid", null)
	if typeof(grid_v) != TYPE_ARRAY or y >= (grid_v as Array).size():
		return _bad_args(e, "'grid'")
	var row_v: Variant = (grid_v as Array)[y]
	if typeof(row_v) != TYPE_ARRAY or x >= (row_v as Array).size():
		return _bad_args(e, "'grid'")
	var terrain_v: Variant = (row_v as Array)[x]
	if typeof(terrain_v) != TYPE_STRING:
		return _bad_args(e, "'terrain'")
	var terrain: String = terrain_v
	# Escarpment interiors are difficult but passable; only the border cliff
	# is impassable (FR-WLD, Doc 2 movement/terrain conflict resolution).
	var blocked: bool = ["water", "wall", "solid"].has(terrain)
	if (
		not blocked
		and terrain == "escarpment"
		and (x == 0 or x == width - 1 or y == 0 or y == height - 1)
	):
		blocked = true
	err = Support.require(not blocked, e.text("blocked"))
	if not err.is_empty():
		return err
	world["pos"] = [x, y]
	e.s["moves"] = int(e.s["moves"]) + 1
	var travel_v: Variant = e.rules.get("travel_days", {})
	var days: int = 1
	if typeof(travel_v) == TYPE_DICTIONARY:
		var days_v: Variant = (travel_v as Dictionary).get(terrain, 1)
		days = int(days_v)
	var adv: Variant = Timekeep.advance(e, days)
	if _is_error(adv):
		return adv
	var result: Array = [Events.map_update([[x, y]])]
	if terrain == "river":
		for m_v in Support.party(e, true):
			var m: Dictionary = m_v
			var swim: int = int(
				(m.get("skills", {}) as Dictionary).get("swim", 0)
			)
			if int(e.rng.d100()) > swim:
				var dice_v: Variant = e.rules["drowning"]
				Body.apply_damage(
					e, m,
					int(e.rng.dice(int(dice_v[0]), int(dice_v[1]))),
				)
	if terrain == "lava":
		for m_v in Support.party(e, true):
			var m: Dictionary = m_v
			var dice_v: Variant = e.rules["lava_burn"]
			Body.apply_damage(
				e, m,
				int(e.rng.dice(int(dice_v[0]), int(dice_v[1]))),
			)
	if Support.party(e, true).is_empty():
		var judge_res: Variant = e.call_director("tribunal", "judge", {})
		if _is_error(judge_res):
			return judge_res
		if typeof(judge_res) != TYPE_ARRAY:
			return _bad_args(e, "judge result")
		return result + (judge_res as Array)
	var feature: Dictionary = {}
	var found_feature := false
	var features_v: Variant = doc.get("features", [])
	if typeof(features_v) == TYPE_ARRAY:
		for f_v in (features_v as Array):
			if typeof(f_v) != TYPE_DICTIONARY:
				continue
			var f: Dictionary = f_v
			if _point_eq(f.get("pos", null), x, y):
				feature = f
				found_feature = true
				break
	if found_feature:
		var kind_v: Variant = feature.get("kind", null)
		var kind: String = kind_v if typeof(kind_v) == TYPE_STRING else ""
		if kind == "post":
			var post_v: Variant = e.lookup("posts", feature.get("id", null))
			if _is_error(post_v):
				return post_v
			if typeof(post_v) != TYPE_DICTIONARY:
				return _bad_args(e, "post row")
			var arrive_res: Variant = e.arrive(post_v)
			if _is_error(arrive_res):
				return arrive_res
			if typeof(arrive_res) != TYPE_ARRAY:
				return _bad_args(e, "arrive result")
			return result + (arrive_res as Array)
		if kind == "resthouse":
			e.s["script_ctx"] = {
				"kind": "script",
				"id": "resthouse",
				"special": null,
				"tail": [],
				"options": [
					{"label": e.text("runtime_stay_275"), "then": []},
					{"label": e.text("runtime_leave"), "then": []},
				],
			}
			return result + [
				Events.menu(
					"resthouse",
					{},
					[
						{
							"key": "1",
							"label": e.text("runtime_stay_275"),
							"verb": "menu.choose",
							"args": {"resthouse": true},
						},
						{
							"key": "2",
							"label": e.text("runtime_leave"),
							"verb": "menu.return",
							"args": {},
						},
					],
				)
			]
		if kind == "site":
			var fid: Variant = feature.get("id", null)
			e.s["script_ctx"] = {"kind": "site_approach", "site": fid}
			var fname: String = str(feature.get("name", ""))
			var slots: Array = [
				{
					"key": "Y",
					"label": "Enter " + fname,
					"verb": "menu.choose",
					"args": {"option_key": "Y"},
				},
			]
			if _sites_has(world.get("sites", {}), fid):
				slots.append({
					"key": "O",
					"label": e.text("runtime_enter_original_site"),
					"verb": "menu.choose",
					"args": {"option_key": "Y", "mode": "original"},
				})
			slots.append({
				"key": "N",
				"label": e.text("runtime_leave"),
				"verb": "menu.choose",
				"args": {"option_key": "N"},
			})
			return result + [Events.menu("enter_site", {}, slots)]
		if kind == "return":
			var prov_v: Variant = e.lookup("province", "province")
			if _is_error(prov_v):
				return prov_v
			if typeof(prov_v) != TYPE_DICTIONARY:
				return _bad_args(e, "province row")
			var pfeatures: Variant = (prov_v as Dictionary).get("features", null)
			if typeof(pfeatures) != TYPE_ARRAY or (pfeatures as Array).is_empty():
				return _bad_args(e, "list index out of range")
			var pf0_v: Variant = (pfeatures as Array)[0]
			if typeof(pf0_v) != TYPE_DICTIONARY:
				return _bad_args(e, "list index out of range")
			var ppos: Variant = (pf0_v as Dictionary).get("pos", null)
			if typeof(ppos) != TYPE_ARRAY:
				return _bad_args(e, "list index out of range")
			world["map_id"] = "province"
			world["pos"] = (ppos as Array).duplicate()
			# Return to the actual Funicular Station, not the nearest post.
			world["pos"] = [58, 22]
			return result
	var band := 4
	if typeof(map_id) == TYPE_STRING and map_id == "province":
		var bx: int = absi(PyCompat.py_floor_div(x, 15) - 2)
		var by: int = absi(PyCompat.py_floor_div(y, 10) - 2)
		band = 1 + maxi(bx, by)
	var table_id: String = (
		terrain if ENCOUNTER_TERRAINS.has(terrain) else "floor"
	)
	var table_v: Variant = e.lookup("encounters_tables", table_id)
	if _is_error(table_v):
		return table_v
	if typeof(table_v) != TYPE_DICTIONARY:
		return _bad_args(e, "encounters table")
	var table: Dictionary = table_v
	var denom_v: Variant = table.get("denominator", null)
	var denom := 0
	match typeof(denom_v):
		TYPE_INT:
			denom = int(denom_v)
		TYPE_FLOAT:
			if denom_v == floor(denom_v):
				denom = int(denom_v)
			elif _py_truthy(denom_v):
				return _bad_args(e, "range() arg must be int")
		_:
			if _py_truthy(denom_v):
				return _bad_args(e, "range() arg must be int")
	if denom != 0:
		if denom < 0:
			return _bad_args(e, "cannot pick from an empty sequence")
		var seq: Array = []
		for i in range(denom):
			seq.append(i)
		if int(e.rng.pick(seq)) == 0:
			var enc: Variant = e.call_director(
				"encounters", "begin_random",
				{"terrain": table.get("id", null), "band": band},
			)
			if _is_error(enc):
				return enc
			if typeof(enc) != TYPE_ARRAY:
				return _bad_args(e, "encounter result")
			return result + (enc as Array)
	var camp_interval_v: Variant = e.rules.get("camp_interval", 0)
	var camp_interval: int = int(camp_interval_v)
	if camp_interval == 0:
		return _bad_args(e, "integer modulo by zero")
	if int(e.s["moves"]) % camp_interval == 0:
		var camp_res: Variant = camp_rest(
			e, {"terrain": table.get("id", null), "band": band},
		)
		if _is_error(camp_res):
			return camp_res
		if typeof(camp_res) != TYPE_ARRAY:
			return _bad_args(e, "camp result")
		result += (camp_res as Array)
	return result


## Port of camp_rest(e, terrain=None, band=1, **a): advance camp_days, roll
## the camp_ambush odds; on ambush choose the designated living sentry (else
## the first living member), roll d100 > listen for sleep_start and delegate
## encounters.begin_ambush; otherwise emit STATE camped.
func camp_rest(e, args: Dictionary = {}) -> Variant:
	var err: Dictionary = Support.require(
		not Support.party(e).is_empty(), e.text("no_party"),
	)
	if not err.is_empty():
		return err
	var adv: Variant = Timekeep.advance(e, int(e.rules["camp_days"]))
	if _is_error(adv):
		return adv
	var amb_v: Variant = e.rules.get("camp_ambush", null)
	if typeof(amb_v) != TYPE_ARRAY or (amb_v as Array).size() < 2:
		return _bad_args(e, "camp_ambush")
	var amb: Array = amb_v
	var lo: int = int(amb[0])
	var hi: int = int(amb[1])
	if hi <= 0:
		return _bad_args(e, "cannot pick from an empty sequence")
	var seq: Array = []
	for i in range(hi):
		seq.append(i)
	if int(e.rng.pick(seq)) < lo:
		var living: Array = Support.party(e, true)
		var sentry_id: Variant = (e.s["expedition"] as Dictionary).get(
			"sentry", null
		)
		var sentry: Dictionary = {}
		var found_sentry := false
		for m_v in living:
			if typeof(m_v) != TYPE_DICTIONARY:
				continue
			var m: Dictionary = m_v
			if _safe_eq(m.get("id", null), sentry_id):
				sentry = m
				found_sentry = true
				break
		if not found_sentry:
			if living.is_empty():
				return _bad_args(e, "list index out of range")
			var first_v: Variant = living[0]
			if typeof(first_v) != TYPE_DICTIONARY:
				return _bad_args(e, "list index out of range")
			sentry = first_v
		var listen: int = int(
			(sentry.get("skills", {}) as Dictionary).get("listen", 0)
		)
		var asleep: bool = int(e.rng.d100()) > listen
		var terrain_v: Variant = args.get("terrain", null)
		var terrain: Variant = (
			terrain_v if _py_truthy(terrain_v) else "trail"
		)
		var band: Variant = args.get("band", 1)
		return e.call_director(
			"encounters", "begin_ambush",
			{
				"terrain": terrain,
				"band": band,
				"sleep_start": asleep,
			},
		)
	return [Events.state({"camped": true})]


## Port of perform(e, **a): forward the dispatched args dict unchanged to
## feats.perform (T22 lock: module not ported).
func perform(e, args: Dictionary = {}) -> Variant:
	return e.call_director("feats", "perform", args)


## Port of use_tonic(e, tonic=None, item=None, **a): copy args, set
## item = tonic or item (Python truthiness), erase tonic, preserve
## member/target_member and any other keys, then delegate outfitter.use_item.
func use_tonic(e, args: Dictionary = {}) -> Variant:
	var out_args: Dictionary = args.duplicate(true)
	var chosen: Variant = args.get("tonic", null)
	if not _py_truthy(chosen):
		chosen = args.get("item", null)
	out_args["item"] = chosen
	out_args.erase("tonic")
	return e.call_director("outfitter", "use_item", out_args)


## Port of inspect(e, **a): STATE expedition/members/clock_days in exact key
## order.
func inspect(e, _args: Dictionary = {}) -> Array:
	return [
		Events.state({
			"expedition": e.s["expedition"],
			"members": Support.party(e),
			"clock_days": e.s["clock_days"],
		})
	]

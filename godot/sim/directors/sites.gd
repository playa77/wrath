# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/sites.py: progressive maps, doors, hidden
## panels, traps and site exit/save (FR-DGN; BR-36). Handler convention: each
## verb method takes (engine, args Dictionary) and returns an Array of events
## or a single error record (Dictionary carrying __err__).
##
## Director contracts:
## - sites.enter(e, {"site", "mode"}) is the dispatched site_approach entry
##   (engine menu_choose Y) and the T24 scripts transport entry
##   (e.call_director("sites", "enter", {"site": target, "mode": "saved"})).
## - sites.move/finish_move call the scripts director's
##   run_square({"site", "x", "y"}) and propagate error records (T24
##   replaces the minimal T23 scripts slice with the full interpreter).
## - trap trigger wiping the living party delegates to
##   e.call_director("tribunal", "judge", {}) (T26; T23 propagates the
##   runtime_module_not_ported record so dispatch rolls the move back).
## - random site encounters call encounters.begin_set with {"foes": [...]};
##   day ticks call Timekeep.advance(e, 1); traps use Body.apply_damage.
## - Persistence.site_snapshot / site_restore own saved/original re-entry;
##   global s.flags stays separate and monotonic (BR-36).
##
## Type safety: malformed args/content never raise GDScript runtime errors;
## look uses PyCompat.banker_round + PyCompat.py_div (no raw int division),
## comparisons use numeric-aware safe equality, and explored cells sort
## lexicographically like Python sorted(tuples).
class_name SitesDirector
extends RefCounted

const DIRECTOR_NAME := "sites"

const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Persistence := preload("res://sim/persistence.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")
const Timekeep := preload("res://sim/timekeep.gd")

const DIRECTIONS := {"N": [0, -1], "S": [0, 1], "E": [1, 0], "W": [-1, 0]}


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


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


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## Python int() for integral content numbers; null when not an integer.
static func _as_int(v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT:
			return v
		TYPE_FLOAT:
			if is_nan(v) or is_inf(v) or v != floor(v):
				return null
			return int(v)
		_:
			return null


## Python `value in list` with numeric-aware equality.
static func _array_has(list: Variant, value: Variant) -> bool:
	if typeof(list) != TYPE_ARRAY:
		return false
	for item in (list as Array):
		if _safe_eq(item, value):
			return true
	return false


static func _remove_first(list: Array, value: Variant) -> bool:
	for i in list.size():
		if _safe_eq(list[i], value):
			list.remove_at(i)
			return true
	return false


## Python two-element point equality (list == list, numeric-aware).
static func _points_equal(a: Variant, b: Variant) -> bool:
	if typeof(a) != TYPE_ARRAY or typeof(b) != TYPE_ARRAY:
		return false
	var aa: Array = a
	var bb: Array = b
	if aa.size() != bb.size():
		return false
	for i in aa.size():
		if not _safe_eq(aa[i], bb[i]):
			return false
	return true


static func _point_eq(at_v: Variant, x: int, y: int) -> bool:
	if typeof(at_v) != TYPE_ARRAY:
		return false
	var at: Array = at_v
	if at.size() != 2:
		return false
	return _safe_eq(at[0], x) and _safe_eq(at[1], y)


static func _contains_point(list: Variant, pos: Array) -> bool:
	if typeof(list) != TYPE_ARRAY:
		return false
	for item in (list as Array):
		if _points_equal(item, pos):
			return true
	return false


## Python `any(m["strain"] in strains for m in party(e))`.
static func _any_strain(e, strains: Array) -> bool:
	for m_v in Support.party(e):
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var strain_v: Variant = (m_v as Dictionary).get("strain", null)
		if typeof(strain_v) == TYPE_STRING and (strains as Array).has(strain_v):
			return true
	return false


## Python max(living, key=skills[skill_name]); first on ties; null when empty.
static func _max_skill_member(living: Array, skill_name: String) -> Variant:
	if living.is_empty():
		return null
	var best: Variant = null
	var best_val := 0
	for m_v in living:
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = m_v
		var skills_v: Variant = m.get("skills", null)
		if typeof(skills_v) != TYPE_DICTIONARY:
			return null
		var val_v: Variant = _as_int((skills_v as Dictionary).get(skill_name, null))
		var val: int = int(val_v) if val_v != null else 0
		if best == null or val > best_val:
			best = m
			best_val = val
	return best


static func _skill(m: Dictionary, skill_name: String) -> int:
	var skills_v: Variant = m.get("skills", null)
	if typeof(skills_v) != TYPE_DICTIONARY:
		return 0
	var v: Variant = _as_int((skills_v as Dictionary).get(skill_name, null))
	return int(v) if v != null else 0


## Python members[:targets] copy.
static func _slice_prefix(arr: Array, stop: int) -> Array:
	var end: int = stop
	if end < 0:
		end = maxi(0, arr.size() + end)
	if end > arr.size():
		end = arr.size()
	var out: Array = []
	for i in range(0, end):
		out.append(arr[i])
	return out


## Python members[-targets:] copy (note -0 == 0 selects the whole list).
static func _slice_rear(arr: Array, n: int) -> Array:
	var start: int
	if n == 0:
		start = 0
	elif n < 0:
		start = -n
	else:
		start = arr.size() - n
	if start < 0:
		start = 0
	if start > arr.size():
		start = arr.size()
	var out: Array = []
	for i in range(start, arr.size()):
		out.append(arr[i])
	return out


## Python `",".join(map(str, pos))`.
func key(pos) -> String:
	if typeof(pos) != TYPE_ARRAY:
		return ""
	var parts: Array = pos
	var out := ""
	for i in parts.size():
		if i > 0:
			out += ","
		out += str(parts[i])
	return out


## Python context(e): live site state for world.map_id (or error record).
func context(e) -> Variant:
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var world: Dictionary = world_v
	var map_id_v: Variant = world.get("map_id", null)
	var sites_v: Variant = world.get("sites", null)
	if typeof(sites_v) != TYPE_DICTIONARY or typeof(map_id_v) != TYPE_STRING:
		return _bad_args(e, "site state")
	var sites: Dictionary = sites_v
	if not sites.has(map_id_v):
		return _bad_args(e, "site state")
	return sites[map_id_v]


## Python definition(e): the site map document for world.map_id.
func definition(e) -> Variant:
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var map_id_v: Variant = (world_v as Dictionary).get("map_id", null)
	if typeof(map_id_v) != TYPE_STRING:
		return _bad_args(e, "'map_id'")
	return e.lookup(map_id_v, map_id_v)


## Port of enter(e, site, mode="saved"): lookup site, require party, capture
## plane_return from non-site maps, create or restore state, refill camp pens,
## move to entry, switch phase site, set site09 fastness flag, then look +
## scripts.run_square + site menu when no script context is open.
func enter(e, args: Dictionary = {}) -> Variant:
	var site_v: Variant = args.get("site", null)
	if typeof(site_v) != TYPE_STRING:
		return _bad_args(e, "site")
	var site: String = site_v
	var doc_v: Variant = e.lookup(site, site)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site document")
	var doc: Dictionary = doc_v
	var party_err: Dictionary = Support.require(
		not Support.party(e).is_empty(), e.text("no_party")
	)
	if not party_err.is_empty():
		return party_err
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var world: Dictionary = world_v
	var map_id_v: Variant = world.get("map_id", null)
	if typeof(map_id_v) != TYPE_STRING:
		return _bad_args(e, "'map_id'")
	var pos_v: Variant = world.get("pos", null)
	if typeof(pos_v) != TYPE_ARRAY or (pos_v as Array).size() < 2:
		return _bad_args(e, "pos")
	if not (map_id_v as String).begins_with("site"):
		var ret: Array = [map_id_v]
		ret.append_array((pos_v as Array).duplicate(true))
		world["plane_return"] = ret
	var sites_v: Variant = world.get("sites", null)
	if typeof(sites_v) != TYPE_DICTIONARY:
		return _bad_args(e, "sites")
	var sites: Dictionary = sites_v
	if not sites.has(site):
		sites[site] = {
			"visited": true,
			"explored": [],
			"flags": {},
			"dead_sets": [],
			"original_snapshot": null,
			"open_doors": [],
			"disarmed": [],
			"revealed_traps": [],
			"gate_open": false,
			"moves": 0,
		}
	else:
		var mode_v: Variant = args.get("mode", "saved")
		var mode_s: String = mode_v if typeof(mode_v) == TYPE_STRING else ""
		Persistence.site_restore(e.s, site, mode_s)
	# Refillable camp pens deliberately reset; once-ever flags live in s.flags.
	var sets_v: Variant = doc.get("sets", null)
	if typeof(sets_v) != TYPE_ARRAY:
		return _bad_args(e, "'sets'")
	var st_v: Variant = sites[site]
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var dead_v: Variant = st.get("dead_sets", null)
	if typeof(dead_v) != TYPE_ARRAY:
		return _bad_args(e, "'dead_sets'")
	var dead: Array = dead_v
	for row_v in (sets_v as Array):
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		if _py_truthy(row.get("refill", null)):
			var row_id: Variant = row.get("id", null)
			if _array_has(dead, row_id):
				_remove_first(dead, row_id)
	var entry_v: Variant = doc.get("entry", null)
	if typeof(entry_v) != TYPE_ARRAY or (entry_v as Array).size() < 2:
		return _bad_args(e, "entry")
	world["map_id"] = site
	world["pos"] = (entry_v as Array).duplicate(true)
	e.s["phase"] = "site"
	e.s["script_ctx"] = null
	if site == "site09":
		var flags_v: Variant = e.s.get("flags", null)
		if typeof(flags_v) != TYPE_DICTIONARY:
			e.s["flags"] = {}
			flags_v = e.s["flags"]
		(flags_v as Dictionary)["fastness_reached"] = true
	var look_res: Variant = look(e)
	if _is_error(look_res):
		return look_res
	var result: Array = look_res if typeof(look_res) == TYPE_ARRAY else []
	var pos_now: Array = world["pos"]
	var square: Variant = e.call_director(
		"scripts", "run_square",
		{"site": site, "x": pos_now[0], "y": pos_now[1]}
	)
	if _is_error(square):
		return square
	if typeof(square) == TYPE_ARRAY:
		result += (square as Array)
	var ctx_v: Variant = e.s.get("script_ctx", null)
	if not _py_truthy(ctx_v):
		result.append(Events.menu("site", {}, []))
	return result


## Port of move(e, dir): direction/script-prompt guards, terrain and hard
## interior key/strain gates, door/lock/listen flow, then finish_move.
func move(e, args: Dictionary = {}) -> Variant:
	var dir_v: Variant = args.get("dir", null)
	var err: Dictionary = Support.require(
		typeof(dir_v) == TYPE_STRING and DIRECTIONS.has(dir_v),
		"runtime_invalid_direction"
	)
	if not err.is_empty():
		return err
	var ctx_v: Variant = e.s.get("script_ctx", null)
	var is_script := false
	if _py_truthy(ctx_v) and typeof(ctx_v) == TYPE_DICTIONARY:
		is_script = _safe_eq((ctx_v as Dictionary).get("kind", null), "script")
	err = Support.require(not is_script, "runtime_answer_the_current_prompt_first")
	if not err.is_empty():
		return err
	var doc_v: Variant = definition(e)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site document")
	var doc: Dictionary = doc_v
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var world: Dictionary = world_v
	var pos_v: Variant = world.get("pos", null)
	if typeof(pos_v) != TYPE_ARRAY or (pos_v as Array).size() < 2:
		return _bad_args(e, "pos")
	var x0_v: Variant = _as_int((pos_v as Array)[0])
	var y0_v: Variant = _as_int((pos_v as Array)[1])
	if x0_v == null or y0_v == null:
		return _bad_args(e, "pos")
	var delta: Array = DIRECTIONS[dir_v]
	var x: int = int(x0_v) + int(delta[0])
	var y: int = int(y0_v) + int(delta[1])
	var width_v: Variant = _as_int(doc.get("width", null))
	var height_v: Variant = _as_int(doc.get("height", null))
	if width_v == null or height_v == null:
		return _bad_args(e, "width")
	err = Support.require(
		0 <= x and x < int(width_v) and 0 <= y and y < int(height_v),
		e.text("blocked")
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
	if (
		typeof(terrain_v) == TYPE_STRING
		and ["wall", "solid"].has(terrain_v)
	):
		return Errors.domain("", e.text("blocked"))
	# Gate barriers apply to the whole interior, so authored corridors cannot
	# accidentally bypass a hard key/strain gate.
	var site_v: Variant = world.get("map_id", null)
	var site: String = site_v if typeof(site_v) == TYPE_STRING else ""
	if site == "site06" and y < 22:
		err = Support.require(Support.held(e, "sun_key"), e.text("DLG-060"))
		if not err.is_empty():
			return err
	if site == "site07" and y < 22:
		err = Support.require(
			_py_truthy(st.get("gate_open", null)), e.text("DLG-062")
		)
		if not err.is_empty():
			return err
	if site == "site04" and y < 22:
		err = Support.require(
			_any_strain(e, ["crag_folk", "mesa_folk"]), e.text("DLG-041")
		)
		if not err.is_empty():
			return err
	var pos: Array = [x, y]
	var door: Variant = null
	var doors_v: Variant = doc.get("doors", [])
	if typeof(doors_v) == TYPE_ARRAY:
		for d_v in (doors_v as Array):
			if typeof(d_v) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = d_v
			if _point_eq(d.get("at", null), x, y):
				door = d
				break
	if door != null:
		var open_v: Variant = st.get("open_doors", null)
		if typeof(open_v) != TYPE_ARRAY:
			return _bad_args(e, "'open_doors'")
		var open_doors: Array = open_v
		if not _array_has(open_doors, key(pos)):
			st["pending_door"] = pos.duplicate()
			var kind_v: Variant = (door as Dictionary).get("kind", null)
			if _safe_eq(kind_v, "unpickable"):
				return Support.emit("unpickable")
			if _safe_eq(kind_v, "locked"):
				return Support.emit("runtime_pick_the_lock_to_proceed")
			if _safe_eq(kind_v, "enclave"):
				err = Support.require(
					_any_strain(e, ["crag_folk", "mesa_folk"]),
					e.text("DLG-041")
				)
				if not err.is_empty():
					return err
			var living: Array = Support.party(e, true)
			var listener_v: Variant = _max_skill_member(living, "listen")
			if listener_v == null:
				return _bad_args(e, "max() arg is an empty sequence")
			var listener: Dictionary = listener_v
			if int(e.rng.d100()) <= _skill(listener, "listen"):
				st["door_continue"] = pos.duplicate()
				return [
					Events.menu(
						"listen",
						{},
						[
							{
								"key": "Y",
								"label": e.text("runtime_proceed"),
								"verb": "site.listen_continue",
								"args": {"proceed": true},
							},
							{
								"key": "N",
								"label": e.text("runtime_turn_back"),
								"verb": "site.listen_continue",
								"args": {"proceed": false},
							},
						]
					)
				]
			open_doors.append(key(pos))
	return finish_move(e, pos)


## Port of finish_move(e, pos): set position, increment moves, day tick every
## site_day_moves, look, armed trap trigger, scripts.run_square and the
## site_rate random encounter roll (pool filtered by non-unique menaces).
func finish_move(e, pos) -> Variant:
	var doc_v: Variant = definition(e)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site document")
	var doc: Dictionary = doc_v
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	if typeof(pos) != TYPE_ARRAY or (pos as Array).size() < 2:
		return _bad_args(e, "pos")
	var pos_x: Variant = _as_int((pos as Array)[0])
	var pos_y: Variant = _as_int((pos as Array)[1])
	if pos_x == null or pos_y == null:
		return _bad_args(e, "pos")
	var pos_arr: Array = [int(pos_x), int(pos_y)]
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	(world_v as Dictionary)["pos"] = pos_arr
	var moves_v: Variant = _as_int(st.get("moves", null))
	if moves_v == null:
		return _bad_args(e, "moves")
	st["moves"] = int(moves_v) + 1
	var sdm_v: Variant = _as_int(e.rules.get("site_day_moves", null))
	if sdm_v == null or int(sdm_v) == 0:
		return _bad_args(e, "integer modulo by zero")
	if int(st["moves"]) % int(sdm_v) == 0:
		var adv: Variant = Timekeep.advance(e, 1)
		if _is_error(adv):
			return adv
	var result: Array = []
	var look_res: Variant = look(e)
	if _is_error(look_res):
		return look_res
	if typeof(look_res) == TYPE_ARRAY:
		result += (look_res as Array)
	var disarm_v: Variant = st.get("disarmed", null)
	if typeof(disarm_v) != TYPE_ARRAY:
		return _bad_args(e, "'disarmed'")
	var trap: Variant = null
	var traps_v: Variant = doc.get("traps", [])
	if typeof(traps_v) != TYPE_ARRAY:
		return _bad_args(e, "'traps'")
	for t_v in (traps_v as Array):
		if typeof(t_v) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = t_v
		if (
			_point_eq(t.get("at", null), int(pos_arr[0]), int(pos_arr[1]))
			and not _array_has(disarm_v, key(pos_arr))
		):
			trap = t
			break
	if trap != null:
		var tr: Variant = trigger(e, trap)
		if _is_error(tr):
			return tr
		if typeof(tr) == TYPE_ARRAY:
			result += (tr as Array)
	if e.s.get("phase", null) != "site":
		return result
	var doc_id: Variant = doc.get("id", null)
	var square: Variant = e.call_director(
		"scripts", "run_square",
		{"site": doc_id, "x": pos_arr[0], "y": pos_arr[1]}
	)
	if _is_error(square):
		return square
	if typeof(square) == TYPE_ARRAY:
		result += (square as Array)
	var safe_v: Variant = doc.get("safe_route", [])
	var pool_v: Variant = doc.get("pool", [])
	if typeof(safe_v) != TYPE_ARRAY:
		return _bad_args(e, "'safe_route'")
	if typeof(pool_v) != TYPE_ARRAY:
		return _bad_args(e, "'pool'")
	var ctx_v: Variant = e.s.get("script_ctx", null)
	if (
		e.s.get("phase", null) == "site"
		and not _py_truthy(ctx_v)
		and not _contains_point(safe_v, pos_arr)
		and not (pool_v as Array).is_empty()
	):
		var rate_v: Variant = e.rules.get("site_rate", null)
		if typeof(rate_v) != TYPE_ARRAY or (rate_v as Array).size() < 2:
			return _bad_args(e, "site_rate")
		var rate_lo: Variant = _as_int((rate_v as Array)[0])
		var rate_hi: Variant = _as_int((rate_v as Array)[1])
		if rate_lo == null or rate_hi == null:
			return _bad_args(e, "site_rate")
		if int(rate_hi) <= 0:
			return _bad_args(e, "cannot pick from an empty sequence")
		var seq: Array = []
		for i in range(int(rate_hi)):
			seq.append(i)
		if int(e.rng.pick(seq)) < int(rate_lo):
			var rows: Array = []
			for ident in (pool_v as Array):
				var row_v: Variant = e.lookup("menaces", ident)
				if _is_error(row_v):
					return row_v
				if typeof(row_v) != TYPE_DICTIONARY:
					return _bad_args(e, "menace row")
				var row: Dictionary = row_v
				var flags_v: Variant = row.get("flags", null)
				if typeof(flags_v) != TYPE_ARRAY:
					return _bad_args(e, "'flags'")
				if _array_has(flags_v, "unique"):
					continue
				rows.append(row)
			if not rows.is_empty():
				var chosen: Variant = e.rng.pick(rows)
				if typeof(chosen) != TYPE_DICTIONARY:
					return _bad_args(e, "menace row")
				var crow: Dictionary = chosen
				var pack_v: Variant = _as_int(crow.get("pack_max", null))
				if pack_v == null:
					return _bad_args(e, "range() arg must be int")
				var counts: Array = []
				for n in range(1, int(pack_v) + 1):
					counts.append(n)
				if counts.is_empty():
					return _bad_args(e, "cannot pick from an empty sequence")
				var count: int = int(e.rng.pick(counts))
				if not crow.has("id"):
					return _bad_args(e, "'id'")
				var foes: Array = []
				for _i in count:
					foes.append(crow["id"])
				var enc: Variant = e.call_director(
					"encounters", "begin_set", {"foes": foes}
				)
				if _is_error(enc):
					return enc
				if typeof(enc) == TYPE_ARRAY:
					result += (enc as Array)
	return result


## Port of look(e): Chebyshev radius around world.pos; integer-interpolated
## ray trace (banker's rounding) reveals until the first wall/door/panel
## blocker; explored cells sorted lexicographically (x then y).
func look(e, _args: Dictionary = {}) -> Variant:
	var doc_v: Variant = definition(e)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site document")
	var doc: Dictionary = doc_v
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var pos_v: Variant = (world_v as Dictionary).get("pos", null)
	if typeof(pos_v) != TYPE_ARRAY or (pos_v as Array).size() < 2:
		return _bad_args(e, "pos")
	var px_v: Variant = _as_int((pos_v as Array)[0])
	var py_v: Variant = _as_int((pos_v as Array)[1])
	if px_v == null or py_v == null:
		return _bad_args(e, "pos")
	var px: int = int(px_v)
	var py: int = int(py_v)
	var radius_v: Variant = _as_int(e.rules.get("los_radius", null))
	if radius_v == null:
		return _bad_args(e, "los_radius")
	var radius: int = int(radius_v)
	var width_v: Variant = _as_int(doc.get("width", null))
	var height_v: Variant = _as_int(doc.get("height", null))
	if width_v == null or height_v == null:
		return _bad_args(e, "width")
	var width: int = int(width_v)
	var height: int = int(height_v)
	var grid_v: Variant = doc.get("grid", null)
	if typeof(grid_v) != TYPE_ARRAY:
		return _bad_args(e, "'grid'")
	var grid: Array = grid_v
	if grid.size() < height:
		return _bad_args(e, "'grid'")
	for row_v in grid:
		if typeof(row_v) != TYPE_ARRAY or (row_v as Array).size() < width:
			return _bad_args(e, "'grid'")
	var explored_v: Variant = st.get("explored", null)
	if typeof(explored_v) != TYPE_ARRAY:
		return _bad_args(e, "'explored'")
	var open_v: Variant = st.get("open_doors", null)
	if typeof(open_v) != TYPE_ARRAY:
		return _bad_args(e, "'open_doors'")
	var open_doors: Array = open_v
	var seen: Dictionary = {}
	for p_v in (explored_v as Array):
		if typeof(p_v) != TYPE_ARRAY or (p_v as Array).size() < 2:
			return _bad_args(e, "'explored'")
		var ix_v: Variant = _as_int((p_v as Array)[0])
		var iy_v: Variant = _as_int((p_v as Array)[1])
		if ix_v == null or iy_v == null:
			return _bad_args(e, "'explored'")
		seen[Vector2i(int(ix_v), int(iy_v))] = true
	var y_start: int = maxi(0, py - radius)
	var y_end: int = mini(height, py + radius + 1)
	var x_start: int = maxi(0, px - radius)
	var x_end: int = mini(width, px + radius + 1)
	for y in range(y_start, y_end):
		for x in range(x_start, x_end):
			# Integer interpolation traces a ray; reveal the first blocker only.
			var distance: int = maxi(absi(x - px), absi(y - py))
			var visible := true
			for i in range(1, distance + 1):
				var xx: int = PyCompat.banker_round(
					float(px) + PyCompat.py_div((x - px) * i, distance)
				)
				var yy: int = PyCompat.banker_round(
					float(py) + PyCompat.py_div((y - py) * i, distance)
				)
				var cell_v: Variant = (grid[yy] as Array)[xx]
				if (
					typeof(cell_v) == TYPE_STRING
					and ["wall", "door", "panel"].has(cell_v)
					and i < distance
					and not _array_has(open_doors, key([xx, yy]))
				):
					visible = false
					break
			if visible:
				seen[Vector2i(x, y)] = true
	var pairs: Array = []
	for k in seen:
		var v: Vector2i = k
		pairs.append([v.x, v.y])
	pairs.sort_custom(func(a, b):
		if int(a[0]) != int(b[0]):
			return int(a[0]) < int(b[0])
		return int(a[1]) < int(b[1])
	)
	st["explored"] = pairs
	return [Events.map_update(pairs)]


## Port of listen_continue(e, proceed): consume door_continue; proceed opens
## the door and finishes the move, otherwise returns the site menu.
func listen_continue(e, args: Dictionary = {}) -> Variant:
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var err: Dictionary = Support.require(
		st.has("door_continue"), "runtime_no_listening_prompt"
	)
	if not err.is_empty():
		return err
	var pos: Variant = st.get("door_continue", null)
	st.erase("door_continue")
	if typeof(pos) != TYPE_ARRAY or (pos as Array).size() < 2:
		return _bad_args(e, "door_continue")
	if _py_truthy(args.get("proceed", null)):
		var open_v: Variant = st.get("open_doors", null)
		if typeof(open_v) != TYPE_ARRAY:
			return _bad_args(e, "'open_doors'")
		(open_v as Array).append(key(pos))
		return finish_move(e, pos)
	return [Events.menu("site", {}, [])]


## Port of pick_lock(e, member=None): requires a pending adjacent door; the
## unpickable/sun/drowned/enclave kinds refuse; skill roll opens or holds.
func pick_lock(e, args: Dictionary = {}) -> Variant:
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var err: Dictionary = Support.require(
		_py_truthy(st.get("pending_door", null)), "runtime_no_adjacent_lock"
	)
	if not err.is_empty():
		return err
	var pos_v: Variant = st.get("pending_door", null)
	var doc_v: Variant = definition(e)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site document")
	var door: Variant = null
	var doors_v: Variant = (doc_v as Dictionary).get("doors", [])
	if typeof(doors_v) == TYPE_ARRAY:
		for d_v in (doors_v as Array):
			if typeof(d_v) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = d_v
			if _points_equal(d.get("at", null), pos_v):
				door = d
				break
	if door == null:
		return _bad_args(e, "doors")
	var kind_v: Variant = (door as Dictionary).get("kind", null)
	if (
		typeof(kind_v) == TYPE_STRING
		and ["unpickable", "sun", "drowned", "enclave"].has(kind_v)
	):
		return Errors.domain("", e.text("unpickable"))
	var member_v: Variant = args.get("member", null)
	if (
		member_v != null
		and typeof(member_v) != TYPE_INT
		and typeof(member_v) != TYPE_FLOAT
	):
		return Errors.domain("", "runtime_unknown_member")
	var m_v: Variant = Support.member(e, member_v, true)
	if _is_error(m_v):
		return m_v
	if typeof(m_v) != TYPE_DICTIONARY:
		return _bad_args(e, "member")
	var m: Dictionary = m_v
	if int(e.rng.d100()) <= _skill(m, "pick_lock"):
		var open_v: Variant = st.get("open_doors", null)
		if typeof(open_v) != TYPE_ARRAY:
			return _bad_args(e, "'open_doors'")
		(open_v as Array).append(key(pos_v))
		return Support.emit("runtime_the_lock_opens")
	return Support.emit("runtime_the_lock_holds")


## Port of spot_trap(e): best living spot_trap skill; each in-range trap draws
## d100 (range checked first, short-circuit). Reveals new keys and sets the
## last detected trap as pending_trap; emits STATE {"traps": found}.
func spot_trap(e, _args: Dictionary = {}) -> Variant:
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var doc_v: Variant = definition(e)
	if _is_error(doc_v):
		return doc_v
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site document")
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var pos_v: Variant = (world_v as Dictionary).get("pos", null)
	if typeof(pos_v) != TYPE_ARRAY or (pos_v as Array).size() < 2:
		return _bad_args(e, "pos")
	var px_v: Variant = _as_int((pos_v as Array)[0])
	var py_v: Variant = _as_int((pos_v as Array)[1])
	if px_v == null or py_v == null:
		return _bad_args(e, "pos")
	var px: int = int(px_v)
	var py: int = int(py_v)
	var radius_v: Variant = _as_int(e.rules.get("los_radius", null))
	if radius_v == null:
		return _bad_args(e, "los_radius")
	var radius: int = int(radius_v)
	var living: Array = Support.party(e, true)
	var best_v: Variant = _max_skill_member(living, "spot_trap")
	if best_v == null:
		return _bad_args(e, "max() arg is an empty sequence")
	var best_skill: int = _skill(best_v as Dictionary, "spot_trap")
	var traps_v: Variant = (doc_v as Dictionary).get("traps", [])
	if typeof(traps_v) != TYPE_ARRAY:
		return _bad_args(e, "'traps'")
	var revealed_v: Variant = st.get("revealed_traps", null)
	if typeof(revealed_v) != TYPE_ARRAY:
		return _bad_args(e, "'revealed_traps'")
	var revealed: Array = revealed_v
	var found: Array = []
	for trap_v in (traps_v as Array):
		if typeof(trap_v) != TYPE_DICTIONARY:
			return _bad_args(e, "trap row")
		var trap: Dictionary = trap_v
		var at_v: Variant = trap.get("at", null)
		if typeof(at_v) != TYPE_ARRAY or (at_v as Array).size() < 2:
			return _bad_args(e, "'at'")
		var tx_v: Variant = _as_int((at_v as Array)[0])
		var ty_v: Variant = _as_int((at_v as Array)[1])
		if tx_v == null or ty_v == null:
			return _bad_args(e, "'at'")
		if (
			maxi(absi(int(tx_v) - px), absi(int(ty_v) - py)) <= radius
			and int(e.rng.d100()) <= best_skill
		):
			var k: String = key(at_v)
			if not _array_has(revealed, k):
				revealed.append(k)
			st["pending_trap"] = trap
			found.append(trap)
	return [Events.state({"traps": found})]


## Port of disarm(e, member=None): requires pending_trap; skill roll disarms
## and records the key, failure triggers the trap.
func disarm(e, args: Dictionary = {}) -> Variant:
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var trap_v: Variant = st.get("pending_trap", null)
	var err: Dictionary = Support.require(
		trap_v != null, "runtime_no_detected_trap"
	)
	if not err.is_empty():
		return err
	if typeof(trap_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'pending_trap'")
	var trap: Dictionary = trap_v
	var at_v: Variant = trap.get("at", null)
	if typeof(at_v) != TYPE_ARRAY or (at_v as Array).size() < 2:
		return _bad_args(e, "'at'")
	var member_v: Variant = args.get("member", null)
	if (
		member_v != null
		and typeof(member_v) != TYPE_INT
		and typeof(member_v) != TYPE_FLOAT
	):
		return Errors.domain("", "runtime_unknown_member")
	var m_v: Variant = Support.member(e, member_v, true)
	if _is_error(m_v):
		return m_v
	if typeof(m_v) != TYPE_DICTIONARY:
		return _bad_args(e, "member")
	var m: Dictionary = m_v
	if int(e.rng.d100()) <= _skill(m, "disarm_trap"):
		var disarmed_v: Variant = st.get("disarmed", null)
		if typeof(disarmed_v) != TYPE_ARRAY:
			return _bad_args(e, "'disarmed'")
		(disarmed_v as Array).append(key(at_v))
		return Support.emit("runtime_trap_disarmed")
	return trigger(e, trap)


## Port of leave_trap(e): drop pending_trap and return the site menu.
func leave_trap(e, _args: Dictionary = {}) -> Variant:
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	(st_v as Dictionary).erase("pending_trap")
	return [Events.menu("site", {}, [])]


## Port of trigger(e, trap): rules.traps[kind] dice + area against the first
## `targets` or last `targets` (rear) living members; a wiped party delegates
## to tribunal.judge; otherwise STATE {"trap_triggered": kind}.
func trigger(e, trap) -> Variant:
	if typeof(trap) != TYPE_DICTIONARY:
		return _bad_args(e, "trap")
	var trap_d: Dictionary = trap
	var kind_v: Variant = trap_d.get("kind", null)
	if typeof(kind_v) != TYPE_STRING:
		return _bad_args(e, "'kind'")
	var traps_v: Variant = e.rules.get("traps", null)
	if typeof(traps_v) != TYPE_DICTIONARY or not (traps_v as Dictionary).has(kind_v):
		return _bad_args(e, "'%s'" % str(kind_v))
	var spec_v: Variant = (traps_v as Dictionary)[kind_v]
	if typeof(spec_v) != TYPE_DICTIONARY:
		return _bad_args(e, "trap spec")
	var spec: Dictionary = spec_v
	for required in ["targets", "dice", "area"]:
		if not spec.has(required):
			return _bad_args(e, "'%s'" % required)
	var targets_v: Variant = _as_int(spec.get("targets", null))
	if targets_v == null:
		return _bad_args(e, "targets")
	var members: Array = Support.party(e, true)
	var selected: Array
	if _py_truthy(spec.get("rear", null)):
		selected = _slice_rear(members, int(targets_v))
	else:
		selected = _slice_prefix(members, int(targets_v))
	var dice_v: Variant = spec.get("dice", null)
	if typeof(dice_v) != TYPE_ARRAY or (dice_v as Array).size() < 2:
		return _bad_args(e, "dice")
	var dn_v: Variant = _as_int((dice_v as Array)[0])
	var dd_v: Variant = _as_int((dice_v as Array)[1])
	if dn_v == null or dd_v == null or int(dn_v) < 1 or int(dd_v) < 1:
		return _bad_args(e, "dice require positive integer count and sides")
	var area_v: Variant = spec.get("area", null)
	for m_v in selected:
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = m_v
		var amount: int = int(e.rng.dice(int(dn_v), int(dd_v)))
		Body.apply_damage(e, m, amount, area_v)
	if Support.party(e, true).is_empty():
		return e.call_director("tribunal", "judge", {})
	return [Events.state({"trap_triggered": kind_v})]


## Port of exit(e, save_state=True): charge a day when moves < site_day_moves,
## optionally snapshot the site state, restore plane_return, phase trail.
func exit(e, args: Dictionary = {}) -> Variant:
	var st_v: Variant = context(e)
	if _is_error(st_v):
		return st_v
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "site state")
	var st: Dictionary = st_v
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "world")
	var world: Dictionary = world_v
	var moves_v: Variant = _as_int(st.get("moves", null))
	if moves_v == null:
		return _bad_args(e, "moves")
	var sdm_v: Variant = _as_int(e.rules.get("site_day_moves", null))
	if sdm_v == null:
		return _bad_args(e, "site_day_moves")
	if int(moves_v) < int(sdm_v):
		var adv: Variant = Timekeep.advance(e, 1)
		if _is_error(adv):
			return adv
	var save_v: Variant = args.get("save_state", true)
	if _py_truthy(save_v):
		var map_id_v: Variant = world.get("map_id", null)
		if typeof(map_id_v) != TYPE_STRING:
			return _bad_args(e, "'map_id'")
		Persistence.site_snapshot(e.s, map_id_v)
	var dest_v: Variant = world.get("plane_return", null)
	var err: Dictionary = Support.require(
		dest_v != null, "runtime_missing_site_return_position"
	)
	if not err.is_empty():
		return err
	if typeof(dest_v) != TYPE_ARRAY or (dest_v as Array).size() < 1:
		return _bad_args(e, "plane_return")
	world["map_id"] = (dest_v as Array)[0]
	world["pos"] = (dest_v as Array).slice(1)
	e.s["phase"] = "trail"
	e.s["script_ctx"] = null
	return [Events.menu("trail", {}, [])]

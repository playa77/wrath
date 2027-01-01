# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/tribunal.py: wipe-only judgement and permanent
## Hollowed status (FR-BOD-005/OQ-11). Handler convention: judge(e, args)
## returns an Array of events or a single error record (Dictionary carrying
## __err__) which dispatch rolls back.
##
## Party order is Support.party(e): every mustered member in roster order,
## dead and hollowed members included (no living filter). Frozen members are
## always hollowed and short-circuit before the d100 draw, so they consume no
## draw. Returned/hollowed MSGs interleave per member in roster order; the
## autosave SAVE_WRITTEN follows once the aggregate returns to post.
##
## Type safety: malformed state/content never raises GDScript runtime errors;
## missing or ill-typed rules, member, profession, post or world fields return
## the Python bad_args record, and lookup failures propagate their record.
class_name TribunalDirector
extends RefCounted

const DIRECTOR_NAME := "tribunal"

const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Python truthiness for the frozen field (null, false, 0, "" and empty
## containers are falsy; GDScript bool() errors on null).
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


static func _is_number(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT]


## OQ-11 return probability in Python evaluation order:
## clamp(base + (luck - center) * luck_factor + quest_score * score_factor,
## min, max). Shared with the clamp/score boundary tests.
static func return_probability(r: Dictionary, luck: float, quest_score: float) -> float:
	var p: float = (
		float(r["base"])
		+ (luck - float(r["luck_center"])) * float(r["luck_factor"])
		+ quest_score * float(r["score_factor"])
	)
	return maxf(float(r["min"]), minf(float(r["max"]), p))


## Port of tribunal.judge(e): zero the expedition treasury, judge every
## mustered member (returned: vital okay, half hp, con -1; hollowed: last
## profession hp_table entry adjusted by con, level cap, frozen, full hp and
## a fresh body), return to the post_context post, clear combat/script_ctx
## and autosave slot 0.
func judge(e, _args: Dictionary = {}) -> Variant:
	var results: Array = []
	var rules_v: Variant = (e.rules as Dictionary).get("defeat_return", null)
	if typeof(rules_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'defeat_return'")
	var r: Dictionary = rules_v
	for key in [
		"base", "luck_center", "luck_factor", "score_factor", "min", "max",
		"hp_fraction",
	]:
		if not r.has(key) or not _is_number(r[key]):
			return _bad_args(e, "'%s'" % key)
	var state: Dictionary = e.s
	var exp_v: Variant = state.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY or not (exp_v as Dictionary).has("treasury"):
		return _bad_args(e, "'treasury'")
	var exp: Dictionary = exp_v
	if typeof(exp.get("members", null)) != TYPE_ARRAY:
		return _bad_args(e, "'members'")
	var roster_v: Variant = state.get("roster", null)
	if typeof(roster_v) != TYPE_ARRAY:
		return _bad_args(e, "'roster'")
	for row_v in (roster_v as Array):
		if typeof(row_v) != TYPE_DICTIONARY or not (row_v as Dictionary).has("id"):
			return _bad_args(e, "roster row")
	exp["treasury"] = 0
	var quest_v: Variant = state.get("quest_score", null)
	if not _is_number(quest_v):
		return _bad_args(e, "'quest_score'")
	var score: float = float(quest_v)
	for m_v in Support.party(e):
		if typeof(m_v) != TYPE_DICTIONARY:
			return _bad_args(e, "member row")
		var m: Dictionary = m_v
		for key in ["luck", "frozen", "hp_max", "attrs", "profession", "id"]:
			if not m.has(key):
				return _bad_args(e, "'%s'" % key)
		if not _is_number(m["luck"]):
			return _bad_args(e, "'luck'")
		var attrs_v: Variant = m["attrs"]
		if typeof(attrs_v) != TYPE_DICTIONARY or not (attrs_v as Dictionary).has("con"):
			return _bad_args(e, "'con'")
		var attrs: Dictionary = attrs_v
		if not _is_number(attrs["con"]):
			return _bad_args(e, "'con'")
		var p: float = return_probability(r, float(m["luck"]), score)
		m["body"] = Body.fresh(e)
		if not _py_truthy(m["frozen"]) and float(e.rng.d100()) <= p * 100.0:
			m["vital"] = "okay"
			m["hp_cur"] = maxi(
				1, int(float(m["hp_max"]) * float(r["hp_fraction"]))
			)
			attrs["con"] = maxi(1, int(attrs["con"]) - 1)
			results.append_array(Support.emit("returned", {"member": m["id"]}))
		else:
			var prof_v: Variant = e.lookup("professions", m["profession"])
			if _is_error(prof_v):
				return prof_v
			if typeof(prof_v) != TYPE_DICTIONARY:
				return _bad_args(e, "profession row")
			var hp_table_v: Variant = (prof_v as Dictionary).get("hp_table", null)
			if typeof(hp_table_v) != TYPE_ARRAY or (hp_table_v as Array).is_empty():
				return _bad_args(e, "list index out of range")
			var hp_table: Array = hp_table_v
			var last_v: Variant = hp_table[hp_table.size() - 1]
			if not _is_number(last_v):
				return _bad_args(e, "'hp_table'")
			m["hp_max"] = maxi(
				1,
				int(
					float(last_v)
					* (1.0 + 0.05 * (float(attrs["con"]) - 10.0))
				)
			)
			m["vital"] = "hollowed"
			m["level"] = int(e.rules["level_cap"])
			m["frozen"] = true
			m["hp_cur"] = m["hp_max"]
			results.append_array(Support.emit("hollowed", {"member": m["id"]}))
	var world_v: Variant = state.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'world'")
	var world: Dictionary = world_v
	if not state.has("post_context"):
		return _bad_args(e, "'post_context'")
	var post_v: Variant = e.lookup("posts", state["post_context"])
	if _is_error(post_v):
		return post_v
	if typeof(post_v) != TYPE_DICTIONARY:
		return _bad_args(e, "post row")
	var post: Dictionary = post_v
	if (
		not post.has("map_id")
		or not post.has("pos")
		or typeof(post["pos"]) != TYPE_ARRAY
	):
		return _bad_args(e, "post row")
	world["map_id"] = post["map_id"]
	world["pos"] = (post["pos"] as Array).duplicate()
	state["phase"] = "post"
	state["combat"] = null
	state["script_ctx"] = null
	var auto: Variant = e.autosave()
	if _is_error(auto):
		return auto
	if typeof(auto) != TYPE_ARRAY:
		return _bad_args(e, "autosave result")
	return results + (auto as Array)

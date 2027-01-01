# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/training.py: advancement, three skill lessons
## and MP growth (OQ-2–5/20). Handler convention: each verb method takes
## (engine, args Dictionary) and returns an Array of events or a single
## error record (Dictionary carrying __err__).
##
## divide_xp is an instance handler the core arrive path invokes through
## call_director; mp_growth is static for the infirmary consumer, and the
## pure formulas xp_needed/cost_curve/cost are static for tests and reuse.
## Python true division is PyCompat.py_div followed by int(floor(...)) so
## the float ordering matches CPython exactly.
class_name TrainingDirector
extends RefCounted

const DIRECTOR_NAME := "training"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Engine equality convention: same-type pairs and numeric int/float pairs
## compare like Python; every other cross-type pair is False (avoids the
## GDScript cross-type == runtime error).
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


static func _contains(list: Array, value: Variant) -> bool:
	for item in list:
		if _safe_eq(item, value):
			return true
	return false


## Python truthiness for state/value checks: null, false, 0, "" and empty
## containers are falsy.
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


## CPython type(v).__name__ for bad-argument messages.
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


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## CPython's TypeError text for missing keyword-bound positional parameters.
static func _missing_args(e, handler: String, names: Array) -> Dictionary:
	var parts: Array = []
	for name in names:
		parts.append("'%s'" % name)
	var message: String
	if parts.size() == 1:
		message = "%s() missing 1 required positional argument: %s" % [
			handler, parts[0]
		]
	else:
		var joined: String = str(parts[0])
		for i in range(1, parts.size()):
			joined += " and " if i == parts.size() - 1 else ", "
			joined += str(parts[i])
		message = "%s() missing %d required positional arguments: %s" % [
			handler, parts.size(), joined
		]
	return _bad_args(e, message)


## Python member lookup with the invalid-type gate before Support.member's
## row["id"] == mid scan; int/float numeric equality is preserved.
static func _member(e, mid: Variant, living := false) -> Variant:
	var t := typeof(mid)
	if t != TYPE_NIL and t != TYPE_INT and t != TYPE_FLOAT:
		return Errors.domain("", "runtime_unknown_member")
	return Support.member(e, mid, living)


## Port of training.xp_needed: floor(base * level * strain * profession *
## clamped attribute factor).
static func xp_needed(e, m: Dictionary) -> int:
	var r: Dictionary = e.data["xp_tables"][0]
	var f: Dictionary = r["attribute_factor"]
	var ratio: float = PyCompat.py_div(
		int(m["creation_attr_sum"]) - int(f["offset"]),
		int(f["divisor"]),
	)
	var attr: float = float(f["base"]) - ratio
	attr = maxf(float(f["min"]), minf(float(f["max"]), attr))
	var strain_factor: float = float(
		(r["strain_factor"] as Dictionary)[m["strain"]]
	)
	var profession_factor: float = float(
		(r["profession_factor"] as Dictionary)[m["profession"]]
	)
	var total: float = (
		float(r["base"]) * float(int(m["level"])) * strain_factor
		* profession_factor * attr
	)
	return int(floor(total))


## Port of training.cost_curve (OQ-4): floor(base * level * cha ratio *
## repeat factor * multiplier).
static func cost_curve(
	level, cha, trainings, rules: Dictionary, multiplier = 1
) -> int:
	var ratio: float = PyCompat.py_div(
		int(rules["training_cha_base"]) - int(cha),
		int(rules["training_cha_divisor"]),
	)
	var repeat_factor: float = (
		1.0 + float(rules["training_repeat"]) * float(int(trainings))
	)
	var total: float = (
		float(rules["training_base"]) * float(int(level)) * ratio
		* repeat_factor * float(multiplier)
	)
	return int(floor(total))


## Port of training.cost: strain fee multiplier feeds cost_curve.
static func cost(e, m: Dictionary, level) -> Variant:
	var strain_v: Variant = e.lookup("strains", m["strain"])
	if _is_error(strain_v):
		return strain_v
	var strain: Dictionary = strain_v
	return cost_curve(
		level,
		int(m["attrs"]["cha"]),
		int(m["trainings_taken"]),
		e.rules,
		strain["fee_multiplier"],
	)


func train(e, args: Dictionary = {}) -> Variant:
	if not args.has("member"):
		return _missing_args(e, "train", ["member"])
	var member: Variant = args.get("member", null)
	var m_v: Variant = _member(e, member, true)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var err: Dictionary = Support.require(
		not _py_truthy(m["frozen"]), e.text("cannot_learn")
	)
	if not err.is_empty():
		return err
	err = Support.require(
		int(m["level"]) < int(e.rules["level_cap"]), "runtime_level_cap"
	)
	if not err.is_empty():
		return err
	if not e.s.has("pending_training"):
		return _bad_args(e, "'pending_training'")
	err = Support.require(
		typeof(e.s["pending_training"]) == TYPE_NIL,
		"runtime_finish_current_skill_training",
	)
	if not err.is_empty():
		return err
	var needed: int = xp_needed(e, m)
	var xp: int = int(m["xp"])
	var shortfall: int = maxi(0, needed - xp)
	var xp_reason: String = e.text("xp_needed") + ": " + str(shortfall)
	err = Support.require(xp >= needed, xp_reason)
	if not err.is_empty():
		return err
	var payment_v: Variant = cost(e, m, int(m["level"]) + 1)
	if _is_error(payment_v):
		return payment_v
	var payment: int = int(payment_v)
	if not e.s.has("expedition"):
		return _bad_args(e, "'expedition'")
	var exp: Dictionary = e.s["expedition"]
	if not exp.has("treasury"):
		return _bad_args(e, "'treasury'")
	err = Support.require(int(exp["treasury"]) >= payment, e.text("afford"))
	if not err.is_empty():
		return err
	exp["treasury"] = int(exp["treasury"]) - payment
	m["xp"] = xp - needed
	var new_level: int = int(m["level"]) + 1
	m["level"] = new_level
	var p_v: Variant = e.lookup("professions", m["profession"])
	if _is_error(p_v):
		return p_v
	var p: Dictionary = p_v
	if not p.has("hp_table") or typeof(p["hp_table"]) != TYPE_ARRAY:
		return _bad_args(e, "'hp_table'")
	var hp_table: Array = p["hp_table"]
	if new_level < 1 or new_level > hp_table.size():
		return _bad_args(e, "list index out of range")
	var con: int = int(m["attrs"]["con"])
	var hp_factor: float = 1.0 + 0.05 * float(con - 10)
	var hp_raw: float = float(hp_table[new_level - 1]) * hp_factor
	m["hp_max"] = maxi(1, int(floor(hp_raw)))
	m["hp_cur"] = mini(int(m["hp_cur"]), int(m["hp_max"]))
	var feat_rate: int = int(p["feat_rate"])
	var int_attr: int = int(m["attrs"]["int"])
	var feat_count: int = (m["feats"] as Array).size()
	var slots: int = feat_rate * new_level + maxi(0, int_attr - 10) - feat_count
	m["slots_left"] = maxi(0, slots)
	var shares: Dictionary = e.data["starting_tables"][0]["share_by_standing"]
	var reward: int = (
		int(e.rules["training_award"]) * new_level * int(shares[m["standing"]])
	)
	# Python discards credit_money's forfeit-announcement event list; only
	# the capped treasury mutation is observable.
	Support.credit_money(e, reward)
	e.s["pending_training"] = {
		"member": member,
		"left": int(e.rules["training_skills"]),
		"repeats": {},
	}
	return [Events.state({"trained": member, "level": new_level})]


func train_skill(e, args: Dictionary = {}) -> Variant:
	var missing: Array = []
	if not args.has("member"):
		missing.append("member")
	if not args.has("skill"):
		missing.append("skill")
	if not missing.is_empty():
		return _missing_args(e, "train_skill", missing)
	var member: Variant = args.get("member", null)
	var skill: Variant = args.get("skill", null)
	if not e.s.has("pending_training"):
		return _bad_args(e, "'pending_training'")
	var ctx_v: Variant = e.s["pending_training"]
	if typeof(ctx_v) == TYPE_NIL:
		return Errors.domain("", "runtime_no_training_session")
	if typeof(ctx_v) != TYPE_DICTIONARY:
		return _bad_args(
			e, "'%s' object is not subscriptable" % _py_type_name(ctx_v)
		)
	var ctx: Dictionary = ctx_v
	if not ctx.has("member"):
		return _bad_args(e, "'member'")
	if not _safe_eq(ctx["member"], member):
		return Errors.domain("", "runtime_no_training_session")
	var m_v: Variant = _member(e, member)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	if not m.has("skills") or typeof(m["skills"]) != TYPE_DICTIONARY:
		return _bad_args(e, "'skills'")
	var skills: Dictionary = m["skills"]
	var skill_type: int = typeof(skill)
	if skill_type == TYPE_ARRAY:
		return _bad_args(e, "unhashable type: 'list'")
	if skill_type == TYPE_DICTIONARY:
		return _bad_args(e, "unhashable type: 'dict'")
	if skill_type != TYPE_STRING or not skills.has(skill):
		return Errors.domain("", "runtime_unknown_skill")
	if not ctx.has("repeats") or typeof(ctx["repeats"]) != TYPE_DICTIONARY:
		return _bad_args(e, "'repeats'")
	var repeats: Dictionary = ctx["repeats"]
	var rep_v: Variant = repeats.get(skill, 0)
	if typeof(rep_v) != TYPE_INT:
		return _bad_args(
			e,
			"'%s' object cannot be interpreted as an integer"
			% _py_type_name(rep_v),
		)
	if not ctx.has("left") or typeof(ctx["left"]) != TYPE_INT:
		return _bad_args(e, "'left'")
	var increments: Array = e.rules["skill_increments"]
	var rep: int = rep_v
	var inc_index: int = mini(rep, increments.size() - 1)
	var current: int = int(skills[skill])
	var capped: int = mini(
		int(e.rules["skill_cap"]), current + int(increments[inc_index])
	)
	skills[skill] = capped
	repeats[skill] = rep + 1
	ctx["left"] = int(ctx["left"]) - 1
	if not _py_truthy(ctx["left"]):
		m["trainings_taken"] = (
			int(m["trainings_taken"]) + int(e.rules["training_skills"])
		)
		e.s["pending_training"] = null
	return [Events.state({"skill": skill, "value": capped})]


func learn_feat(e, args: Dictionary = {}) -> Variant:
	if not args.has("member"):
		return _missing_args(e, "learn_feat", ["member"])
	var member: Variant = args.get("member", null)
	var feat_id: Variant = args.get("feat_id", null)
	var m_v: Variant = _member(e, member, true)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var err: Dictionary = Support.require(
		not _py_truthy(m["frozen"]), e.text("cannot_learn")
	)
	if not err.is_empty():
		return err
	var matrix_v: Variant = e.lookup("feat_matrix", m["profession"])
	if _is_error(matrix_v):
		return matrix_v
	var matrix: Dictionary = matrix_v
	if not matrix.has("levels") or typeof(matrix["levels"]) != TYPE_ARRAY:
		return _bad_args(e, "'levels'")
	var levels: Array = matrix["levels"]
	var limit: int = clampi(int(m["level"]), 0, levels.size())
	var offered: Array = []
	for idx in limit:
		var row: Variant = levels[idx]
		if typeof(row) != TYPE_ARRAY:
			return _bad_args(e, "'levels'")
		for n in row:
			offered.append(n)
	if not m.has("feats") or typeof(m["feats"]) != TYPE_ARRAY:
		return _bad_args(e, "'feats'")
	var feats: Array = m["feats"]
	if typeof(feat_id) == TYPE_NIL:
		var choices: Array = []
		for n in offered:
			# Python list comprehension short-circuit: look the feat row up
			# only when the member does not already own it.
			if not _contains(feats, n):
				var choice_v: Variant = e.lookup("feats", n)
				if _is_error(choice_v):
					return choice_v
				var choice_row: Dictionary = choice_v
				if not _py_truthy(choice_row["vacant"]):
					choices.append(choice_row)
		err = Support.require(
			not choices.is_empty() and int(m["slots_left"]) > 0,
			e.text("no_feats"),
		)
		if not err.is_empty():
			return err
		var options: Array = []
		for i in choices.size():
			var choice: Dictionary = choices[i]
			options.append({
				"key": str(i + 1),
				"label": "%s (%s MP)" % [
					str(choice["name"]), str(choice["mp"])
				],
				"verb": "adv.learn_feat",
				"args": {"member": member, "feat_id": choice["id"]},
			})
		return [Events.menu("learn_feats", {"member": member}, options)]
	var f_v: Variant = e.lookup("feats", feat_id)
	if _is_error(f_v):
		return f_v
	var f: Dictionary = f_v
	var allowed: bool = (
		not _py_truthy(f["vacant"])
		and _contains(offered, feat_id)
		and not _contains(feats, feat_id)
		and int(m["slots_left"]) > 0
	)
	err = Support.require(allowed, e.text("no_feats"))
	if not err.is_empty():
		return err
	var strain_v: Variant = e.lookup("strains", m["strain"])
	if _is_error(strain_v):
		return strain_v
	var strain: Dictionary = strain_v
	var cha_ratio: float = PyCompat.py_div(
		int(e.rules["training_cha_base"]) - int(m["attrs"]["cha"]),
		int(e.rules["training_cha_divisor"]),
	)
	var total: float = (
		float(e.rules["feat_cost"]) * float(int(f["mp"])) * cha_ratio
		* float(strain["fee_multiplier"])
	)
	var payment: int = int(floor(total))
	if not e.s.has("expedition"):
		return _bad_args(e, "'expedition'")
	var exp: Dictionary = e.s["expedition"]
	if not exp.has("treasury"):
		return _bad_args(e, "'treasury'")
	err = Support.require(int(exp["treasury"]) >= payment, e.text("afford"))
	if not err.is_empty():
		return err
	exp["treasury"] = int(exp["treasury"]) - payment
	feats.append(feat_id)
	m["slots_left"] = int(m["slots_left"]) - 1
	return [Events.state({"learned": feat_id})]


## Port of training.mp_growth. Static because the infirmary director (Task
## 18) calls it as a library function. Python short-circuit order is kept:
## e.rng.chance draws only when spent_mp, not frozen and below the ceiling.
## Returns {} on success or the lookup/index error record for callers that
## propagate it.
static func mp_growth(e, m: Dictionary) -> Variant:
	var p_v: Variant = e.lookup("professions", m["profession"])
	if _is_error(p_v):
		return p_v
	var p: Dictionary = p_v
	if not p.has("mp_table") or typeof(p["mp_table"]) != TYPE_ARRAY:
		return _bad_args(e, "'mp_table'")
	var table: Array = p["mp_table"]
	var level_index: int = int(m["level"]) - 1
	if level_index < 0 or level_index >= table.size():
		return _bad_args(e, "list index out of range")
	var ceiling: int = int(table[level_index])
	if (
		_py_truthy(m["spent_mp"])
		and not _py_truthy(m["frozen"])
		and int(m["mp_max"]) < ceiling
		and e.rng.chance(int(e.rules["mp_growth_pct"]))
	):
		m["mp_max"] = int(m["mp_max"]) + 1
	m["spent_mp"] = false
	return {}


## Engine-callable handler for the core arrive path (Python calls
## training.divide_xp): share floor(leg_xp / living party size) to each
## living party member in roster order, then reset the four leg fields.
func divide_xp(e, _args: Dictionary = {}) -> Array:
	var members: Array = Support.party(e, true)
	var exp: Dictionary = e.s["expedition"]
	var share: int = 0
	if not members.is_empty():
		share = PyCompat.py_floor_div(int(exp["leg_xp"]), members.size())
	for m in members:
		var row: Dictionary = m
		row["xp"] = int(row["xp"]) + share
	exp["leg_xp"] = 0
	exp["leg_dollars"] = 0
	exp["leg_items"] = 0
	exp["time_out_days"] = 0
	return [Events.state({"xp_share": share})]

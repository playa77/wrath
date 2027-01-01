# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/quests.py: quest progression, infamy tiers,
## score anchors, Filmon staging, debrief ratings and ongoing-play endings
## (FR-QST; BR-34–36; OQ-7/OQ-18). Complete function-for-function port:
## infamy_tier, add_infamy, update_score, filmon_consult, debrief, end_game.
##
## Handler convention: public handlers take (engine, args Dictionary) and
## return an Array of events (or a single error record carrying __err__);
## infamy_tier returns an int query value. Cross-director contracts:
## - scripts special_prompt "filmon" calls filmon_consult {} (T24).
## - scripts.choose calls infamy_tier {} / add_infamy {"amount"}; scripts
##   execute calls update_score and end_game {"kind"} (T24); error records
##   propagate unchanged so dispatch rolls the transaction back.
## - end_game calls outfitter.give {"ident"} per living member and propagates
##   its error record; the draw is pick(choices) once per member.
## - post.debrief verb handler accepts arbitrary keyword args like Python's
##   `def debrief(e, **a)`.
##
## Type safety: malformed args/state never raise GDScript runtime errors;
## invalid ending kinds become DomainError("runtime_unknown_ending"); missing
## required kind becomes the Python missing-positional bad_args record.
## Internal helpers call update_score directly (same-director call). Dictionary
## key order and event ordering match the Python source exactly.
class_name QuestsDirector
extends RefCounted

const DIRECTOR_NAME := "quests"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")

const FILMON_KEYS := [
	"kilmor_found",
	"funeral_done",
	"met_priestess",
	"drowned_gate_entered",
	"wood_met",
]


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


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


## Engine numeric equality convention: same-type pairs and int/float pairs
## compare like Python; every other cross-type pair is False (avoids the
## GDScript cross-type == runtime error).
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python truthiness for flag values (null, false, 0, "", empty containers).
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


## Port of quests.infamy_tier(e): 0 at zero infamy, 1 below three, else 3.
## Returns an int (internal query) or 0 for malformed state; dispatch never
## routes a verb here.
func infamy_tier(e, _args: Dictionary = {}) -> int:
	var exp_v: Variant = e.s.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return 0
	var inf_v: Variant = (exp_v as Dictionary).get("infamy", null)
	if typeof(inf_v) not in [TYPE_INT, TYPE_FLOAT]:
		return 0
	if inf_v == 0:
		return 0
	if inf_v < 3:
		return 1
	return 3


## Port of quests.add_infamy(e, n): expedition.infamy += amount; returns []
## like Python's None. Malformed arguments return a bad_args record (Python's
## dispatch catches the TypeError and produces the same rejection).
func add_infamy(e, args: Dictionary = {}) -> Variant:
	if not args.has("amount"):
		return _bad_args(e, "add_infamy() missing 1 required positional argument: 'n'")
	var amount_v: Variant = args["amount"]
	var exp_v: Variant = e.s.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'expedition'")
	var exp: Dictionary = exp_v
	if not exp.has("infamy"):
		return _bad_args(e, "'infamy'")
	var inf_v: Variant = exp["infamy"]
	if typeof(amount_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(
			e,
			"unsupported operand type(s) for +=: 'int' and '%s'"
			% _py_type_name(amount_v),
		)
	if typeof(inf_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(
			e,
			"unsupported operand type(s) for +=: '%s' and '%s'"
			% [_py_type_name(inf_v), _py_type_name(amount_v)],
		)
	exp["infamy"] = inf_v + amount_v
	return []


## Port of quests.update_score(e): sum weights whose flag is truthy (the
## special "ending" weight counts when ending_good or ending_evil is set),
## then quest_score = min(100, raw * 100 // sum(weights)) with Python floor
## division.
func update_score(e, _args: Dictionary = {}) -> Array:
	var flags: Dictionary = e.s["flags"]
	var weights: Dictionary = e.rules["score_weights"]
	var raw := 0
	var total := 0
	for k in weights:
		var w: int = int(weights[k])
		total += w
		if _py_truthy(flags.get(k, null)):
			raw += w
		elif (
			typeof(k) == TYPE_STRING
			and k == "ending"
			and (
				_py_truthy(flags.get("ending_good", null))
				or _py_truthy(flags.get("ending_evil", null))
			)
		):
			raw += w
	e.s["quest_score"] = mini(100, PyCompat.py_floor_div(raw * 100, total))
	return []


## Port of quests.filmon_consult(e): count the leading flags in FILMON_KEYS
## order, raise milestone to max(current, stage + 1), and emit the fixed
## DLG-001/DLG-002 pair plus the stage line DLG-010..DLG-015.
func filmon_consult(e, _args: Dictionary = {}) -> Variant:
	var flags_v: Variant = e.s.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'flags'")
	var flags: Dictionary = flags_v
	var stage := 0
	while stage < FILMON_KEYS.size() and _py_truthy(
		flags.get(FILMON_KEYS[stage], null)
	):
		stage += 1
	if not e.s.has("milestone"):
		return _bad_args(e, "'milestone'")
	var cur_v: Variant = e.s.get("milestone", null)
	if typeof(cur_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'>' not supported between instances")
	var milestone: int = stage + 1
	var current: int = int(cur_v)
	e.s["milestone"] = maxi(current, milestone)
	var result: Array = []
	result.append_array(Support.emit("DLG-001"))
	result.append_array(Support.emit("DLG-002"))
	result.append_array(
		Support.emit("DLG-" + str(10 + stage).pad_zeros(3))
	)
	return result


## Port of quests.debrief(e, **a): recompute score, pick the first ratings row
## whose upper bound contains quest_score, and emit its text with fmt
## {"score": quest_score}.
func debrief(e, _args: Dictionary = {}) -> Variant:
	update_score(e)
	var rules_v: Variant = e.rules
	if typeof(rules_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'rules'")
	var rules: Dictionary = rules_v
	if not rules.has("ratings"):
		return _bad_args(e, "'ratings'")
	var ratings_v: Variant = rules["ratings"]
	if typeof(ratings_v) != TYPE_ARRAY:
		return _bad_args(e, "'ratings'")
	var score_v: Variant = e.s.get("quest_score", null)
	if typeof(score_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "quest_score")
	var score: int = int(score_v)
	var rating_v: Variant = null
	for row_v in (ratings_v as Array):
		if typeof(row_v) != TYPE_ARRAY or (row_v as Array).size() < 2:
			return _bad_args(e, "ratings row")
		var row: Array = row_v
		var upper_v: Variant = row[0]
		var text_v: Variant = row[1]
		if typeof(upper_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "ratings row")
		if typeof(text_v) != TYPE_STRING:
			return _bad_args(e, "ratings row")
		if float(score) <= float(upper_v):
			rating_v = text_v
			break
	if rating_v == null:
		return _bad_args(e, "StopIteration")
	var rating: String = rating_v
	return Support.emit(rating, {"score": score})


## Port of quests.end_game(e, kind): validate kind, short-circuit once an
## ending flag exists, set flags.ending_<kind>, credit ending_dollars (may
## prepend a forfeit MSG), grant each living member ending_xp and one pick
## from the good weapon pool (20<=value<=25) or evil_armor, label found/member
## items, update_score, and finish with DLG-086/087 + ENDING.
func end_game(e, args: Dictionary = {}) -> Variant:
	if not args.has("kind"):
		return _bad_args(
			e, "end_game() missing 1 required positional argument: 'kind'"
		)
	var kind_v: Variant = args["kind"]
	var is_good: bool = (
		typeof(kind_v) == TYPE_STRING and (kind_v as String) == "good"
	)
	var is_evil: bool = (
		typeof(kind_v) == TYPE_STRING and (kind_v as String) == "evil"
	)
	if not (is_good or is_evil):
		return Errors.domain("", "runtime_unknown_ending")
	var kind: String = kind_v
	var flags_v: Variant = e.s.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'flags'")
	var flags: Dictionary = flags_v
	if (
		_py_truthy(flags.get("ending_good", null))
		or _py_truthy(flags.get("ending_evil", null))
	):
		return []
	flags["ending_" + kind] = true
	var rules_v: Variant = e.rules
	if typeof(rules_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'rules'")
	var rules: Dictionary = rules_v
	if not rules.has("ending_dollars"):
		return _bad_args(e, "'ending_dollars'")
	var dollars_v: Variant = rules["ending_dollars"]
	if typeof(dollars_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'ending_dollars'")
	var messages: Array = []
	messages.append_array(Support.credit_money(e, int(dollars_v)))
	var exp_v: Variant = e.s.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'expedition'")
	var exp: Dictionary = exp_v
	if not exp.has("found_items") or typeof(exp["found_items"]) != TYPE_ARRAY:
		return _bad_args(e, "'found_items'")
	if not rules.has("ending_xp"):
		return _bad_args(e, "'ending_xp'")
	var ending_xp_v: Variant = rules["ending_xp"]
	if typeof(ending_xp_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'ending_xp'")
	if is_evil:
		if not rules.has("evil_armor"):
			return _bad_args(e, "'evil_armor'")

	var living: Array = Support.party(e, true)
	for m_v in living:
		if typeof(m_v) != TYPE_DICTIONARY:
			return _bad_args(e, "member")
		var m: Dictionary = m_v
		if not m.has("xp"):
			return _bad_args(e, "'xp'")
		var xp_v: Variant = m["xp"]
		if (
			typeof(xp_v) not in [TYPE_INT, TYPE_FLOAT]
			or typeof(ending_xp_v) not in [TYPE_INT, TYPE_FLOAT]
		):
			return _bad_args(e, "unsupported operand type(s) for +=")
		m["xp"] = xp_v + ending_xp_v
		var choices: Array = []
		if is_good:
			for ident in e.items:
				var row_v: Variant = e.items[ident]
				if typeof(row_v) != TYPE_DICTIONARY:
					continue
				var row: Dictionary = row_v
				if not _safe_eq(row.get("family", null), "weapon"):
					continue
				var value_v: Variant = row.get("value", null)
				if (
					typeof(value_v) in [TYPE_INT, TYPE_FLOAT]
					and value_v >= 20
					and value_v <= 25
				):
					choices.append(row.get("id", ident))
		else:
			choices.append(rules["evil_armor"])
		if choices.is_empty():
			# Python rng.pick([]) raises ValueError("cannot pick from an
			# empty sequence"); dispatch converts that to bad_args.
			return _bad_args(e, "cannot pick from an empty sequence")
		var picked: Variant = e.rng.pick(choices)
		var given: Variant = e.call_director(
			"outfitter", "give", {"ident": picked}
		)
		if _is_error(given):
			return given
		if typeof(given) != TYPE_ARRAY:
			return _bad_args(e, "give result")
		messages.append_array(given)
		if is_good and not (exp["found_items"] as Array).is_empty():
			var found_g: Array = exp["found_items"]
			var inst_v: Variant = found_g[found_g.size() - 1]
			if typeof(inst_v) != TYPE_DICTIONARY:
				return _bad_args(e, "item instance")
			var inst: Dictionary = inst_v
			inst["elder"] = true
			var iid_v: Variant = inst.get("item_id", null)
			if typeof(iid_v) != TYPE_STRING or not e.items.has(iid_v):
				return _bad_args(e, "item row")
			var item_v: Variant = e.items[iid_v]
			if (
				typeof(item_v) != TYPE_DICTIONARY
				or not (item_v as Dictionary).has("name")
			):
				return _bad_args(e, "'name'")
			inst["label"] = (
				"Elder-work " + str((item_v as Dictionary)["name"])
			)
		if is_evil and not (exp["found_items"] as Array).is_empty():
			var found_e: Array = exp["found_items"]
			var last_v: Variant = found_e[found_e.size() - 1]
			if typeof(last_v) != TYPE_DICTIONARY:
				return _bad_args(e, "item instance")
			(last_v as Dictionary)["label"] = "Obsidian Regalia"

	if is_evil:
		var pools: Array = []
		for m_v in Support.party(e):
			if typeof(m_v) != TYPE_DICTIONARY:
				return _bad_args(e, "member")
			var m: Dictionary = m_v
			if not m.has("items") or typeof(m["items"]) != TYPE_ARRAY:
				return _bad_args(e, "'items'")
			pools.append(m["items"])
		pools.append(exp["found_items"])
		for pool_v in pools:
			for inst_v in (pool_v as Array):
				if typeof(inst_v) != TYPE_DICTIONARY:
					return _bad_args(e, "item instance")
				var inst: Dictionary = inst_v
				if _safe_eq(inst.get("item_id", null), "obsidian_urn"):
					inst["label"] = "Obsidian Urn shards"
					inst["curio"] = true

	update_score(e)
	var result: Array = []
	result.append_array(messages)
	result.append_array(Support.emit("DLG-086" if is_good else "DLG-087"))
	result.append(Events.ending(kind))
	return result

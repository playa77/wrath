# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/scripts.py: closed site-action interpreter with
## suspended, engine-owned menus (§6.5). Complete function-for-function port:
## gates, run_square (incl. site03 cold pre-gate and once tail flag),
## prompt/choose, execute DSL (msg, set_flag, menu, combat, give_item,
## take_item, mp_zero, damage, transport, award_con, award_xp, infamy, ending,
## journal_hint), remove_item, special_prompt scenes (filmon, shrine, brood,
## mesmerist, chronos, drake, console, funicular, drowned_gate, urn, circle,
## wood, vendor, voss, voss_feat, climax, hermit, broth, second_bowl), broth,
## reveal_hermit and climax.
##
## Handler convention: each public handler takes (engine, args Dictionary)
## and returns an Array of events, an int for internal tier queries, or a
## single error record (Dictionary carrying __err__). Error records propagate
## unchanged; dispatch rollback restores state/RNG. Cross-director contracts:
## - quests.update_score / add_infamy / infamy_tier (T24 slice live);
##   quests.filmon_consult and quests.end_game are T25-locked.
## - encounters.begin_set accepts a set_def Dictionary (T20).
## - combat.treasure accepts {"tier": ...} (T21).
## - sites.enter accepts {"site", "mode"} (T23).
## - outfitter.give {"ident"}, outfitter.open_stock {"vendor"}, list_page {}
##   (T19); combat/outfitter results propagate.
## - feats.can_perform {"member", "feat", "phase"} returns the feat row or an
##   error record (T22).
## - tribunal.judge {} is T26-locked (returns runtime_module_not_ported),
##   propagated unchanged so dispatch rolls fatal damage back.
## - core.menu_choose hands scripts.choose {"option_key"} while dispatched as
##   verb "menu.choose": Python converts int(option_key) at the call site
##   (errors -> bad_args); the conversion is implemented here gated on
##   e.current_verb == "menu.choose". site.choose dispatches {"option_index"}
##   positionally in Python and must carry an exact int option_index; a bare
##   option_key is not converted and yields Python's missing-positional
##   bad_args record.
##
## Type safety: malformed args/content never raise GDScript runtime errors;
## cross-type equality goes through safe helpers, numeric gates validate
## types before arithmetic, and missing required keys return bad_args records
## matching core.py's ValueError/KeyError/TypeError conversion.
class_name ScriptsDirector
extends RefCounted

const DIRECTOR_NAME := "scripts"

const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Support := preload("res://sim/support.gd")

const UNICODE_MINUS := "\u2212"


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python `==` for JSON-like values (numeric int/float equality, recursive).
static func _py_eq(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if ta in [TYPE_INT, TYPE_FLOAT] and tb in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	if ta != tb:
		return false
	match ta:
		TYPE_DICTIONARY:
			var da: Dictionary = a
			var db: Dictionary = b
			if da.size() != db.size():
				return false
			for k in da:
				if not db.has(k) or not _py_eq(da[k], db[k]):
					return false
			return true
		TYPE_ARRAY:
			var aa: Array = a
			var ab: Array = b
			if aa.size() != ab.size():
				return false
			for i in aa.size():
				if not _py_eq(aa[i], ab[i]):
					return false
			return true
		TYPE_NIL:
			return true
		_:
			return a == b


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


static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if v else "False"
		_:
			return str(v)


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


## Python int(v) for the menu_choose option_key call site: bool -> 0/1, float
## truncates toward zero, strings allow surrounding whitespace/sign/digits.
static func _py_int_arg(e, v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT:
			return v
		TYPE_BOOL:
			return 1 if v else 0
		TYPE_FLOAT:
			if is_nan(v):
				return _bad_args(e, "cannot convert float NaN to integer")
			if is_inf(v):
				return _bad_args(e, "cannot convert float infinity to integer")
			return int(v)
		TYPE_STRING:
			var raw: String = v
			var s: String = raw.strip_edges()
			var n: int = s.length()
			var i := 0
			var neg := false
			if n > 0 and (s[0] == "+" or s[0] == "-"):
				neg = s[0] == "-"
				i = 1
			var digits_start := i
			while i < n and s[i] >= "0" and s[i] <= "9":
				i += 1
			if i == digits_start or i != n:
				return _bad_args(
					e,
					"invalid literal for int() with base 10: '%s'" % raw,
				)
			var value := 0
			for j in range(digits_start, n):
				value = value * 10 + (s.unicode_at(j) - 48)
			return -value if neg else value
		_:
			return _bad_args(
				e,
				"int() argument must be a string, a bytes-like object or a real number, not '%s'"
				% _py_type_name(v),
			)


static func _array_has(list: Variant, value: Variant) -> bool:
	if typeof(list) != TYPE_ARRAY:
		return false
	for item in (list as Array):
		if _safe_eq(item, value):
			return true
	return false


static func _act_is(act_v: Variant, value: String) -> bool:
	return typeof(act_v) == TYPE_STRING and (act_v as String) == value


static func _act_in(act_v: Variant, values: Array) -> bool:
	if typeof(act_v) != TYPE_STRING:
		return false
	return values.has(act_v)


## Flag truthiness for string flag ids (Python flags.get(key) truthiness).
static func _flag_value(flags: Dictionary, key_v: Variant) -> bool:
	if typeof(key_v) != TYPE_STRING:
		return false
	return _py_truthy(flags.get(key_v, null))


## Python `dead_set in world["sites"][world["map_id"]]["dead_sets"]`.
static func _dead_set_recorded(e, dead_set: Variant) -> bool:
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return false
	var world: Dictionary = world_v
	var map_id_v: Variant = world.get("map_id", null)
	var sites_v: Variant = world.get("sites", null)
	if typeof(map_id_v) != TYPE_STRING or typeof(sites_v) != TYPE_DICTIONARY:
		return false
	var sites: Dictionary = sites_v
	if not sites.has(map_id_v):
		return false
	var st_v: Variant = sites[map_id_v]
	if typeof(st_v) != TYPE_DICTIONARY:
		return false
	var dead_v: Variant = (st_v as Dictionary).get("dead_sets", null)
	if typeof(dead_v) != TYPE_ARRAY:
		return false
	return _array_has(dead_v, dead_set)


## Port of gates(e, g): all predicates must pass. A dead_set gate blocks when
## the set id is already recorded in the current site's dead_sets (Python
## membership check), so absent sets pass.
func gates(e, g) -> bool:
	if typeof(g) != TYPE_DICTIONARY:
		return false
	var gd: Dictionary = g
	var flags_v: Variant = e.s.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return false
	var flags: Dictionary = flags_v
	var flag_v: Variant = gd.get("flag", null)
	if _py_truthy(flag_v) and not _flag_value(flags, flag_v):
		return false
	var not_flag_v: Variant = gd.get("not_flag", null)
	if _py_truthy(not_flag_v) and _flag_value(flags, not_flag_v):
		return false
	var once_v: Variant = gd.get("once", null)
	if _py_truthy(once_v) and _flag_value(flags, once_v):
		return false
	var item_v: Variant = gd.get("item", null)
	if _py_truthy(item_v):
		if typeof(item_v) != TYPE_STRING or not Support.held(e, item_v):
			return false
	var not_item_v: Variant = gd.get("not_item", null)
	if _py_truthy(not_item_v):
		if typeof(not_item_v) == TYPE_STRING and Support.held(e, not_item_v):
			return false
	var dead_v: Variant = gd.get("dead_set", null)
	if _py_truthy(dead_v) and _dead_set_recorded(e, dead_v):
		return false
	return true


## Port of run_square(e, site, x, y): site03 cold pre-gate returns its
## message immediately; otherwise evaluate all row gates first, collect
## thawed actions (appending the once set_flag after each once row), then
## execute them.
func run_square(e, args: Dictionary = {}) -> Variant:
	var site_v: Variant = args.get("site", null)
	if typeof(site_v) != TYPE_STRING:
		return _bad_args(e, "site")
	var site: String = site_v
	if site == "site03":
		var flags_v: Variant = e.s.get("flags", null)
		if typeof(flags_v) != TYPE_DICTIONARY or not _py_truthy(
			(flags_v as Dictionary).get("kilmor_found", null)
		):
			return Support.emit("runtime_cold_and_silent")
	var data_v: Variant = e.data
	if typeof(data_v) != TYPE_DICTIONARY:
		return _bad_args(e, "data")
	var rows_v: Variant = (data_v as Dictionary).get(site + "_scripts", null)
	if typeof(rows_v) != TYPE_ARRAY:
		return _bad_args(e, "'%s_scripts'" % site)
	var x_v: Variant = args.get("x", null)
	var y_v: Variant = args.get("y", null)
	var actions: Array = []
	var rows: Array = rows_v
	for row_v in rows:
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "script row")
		var row: Dictionary = row_v
		var at_v: Variant = row.get("at", null)
		if typeof(at_v) != TYPE_ARRAY or (at_v as Array).size() != 2:
			return _bad_args(e, "'at'")
		if not (
			_safe_eq((at_v as Array)[0], x_v)
			and _safe_eq((at_v as Array)[1], y_v)
		):
			continue
		if not row.has("if") or typeof(row["if"]) != TYPE_DICTIONARY:
			return _bad_args(e, "'if'")
		var gate: Dictionary = row["if"]
		if not gates(e, gate):
			continue
		if not row.has("then") or typeof(row["then"]) != TYPE_ARRAY:
			return _bad_args(e, "'then'")
		var thawed: Variant = Support.thaw(row["then"])
		if typeof(thawed) != TYPE_ARRAY:
			return _bad_args(e, "'then'")
		actions.append_array(thawed)
		var once_v: Variant = gate.get("once", null)
		if _py_truthy(once_v):
			actions.append({
				"verb": "set_flag",
				"name": once_v,
				"value": true,
			})
	var executed: Variant = _execute(e, actions)
	if _is_error(executed):
		return executed
	return executed


## Public prompt handler (core.menu_return contract): reads id/options/tail/
## special and sets script_ctx + returns the menu event.
func prompt(e, args: Dictionary = {}) -> Variant:
	if not args.has("id"):
		return _bad_args(e, "prompt() missing 1 required positional argument: 'ident'")
	if not args.has("options"):
		return _bad_args(e, "prompt() missing 1 required positional argument: 'options'")
	return _prompt(
		e, args["id"], args["options"], args.get("tail", null), args.get("special", null)
	)


## Port of prompt(e, ident, options, tail=None, special=None).
func _prompt(
	e, ident: Variant, options: Variant, tail_v: Variant, special_v: Variant
) -> Variant:
	if typeof(ident) != TYPE_STRING:
		return _bad_args(e, "'id'")
	if typeof(options) != TYPE_ARRAY:
		return _bad_args(e, "'options'")
	var opts: Array = options
	var tail_norm: Array = []
	if typeof(tail_v) == TYPE_ARRAY:
		if not (tail_v as Array).is_empty():
			tail_norm = tail_v
	elif _py_truthy(tail_v):
		return _bad_args(e, "'tail'")
	var slots: Array = []
	for i in opts.size():
		var opt_v: Variant = opts[i]
		if typeof(opt_v) != TYPE_DICTIONARY:
			return _bad_args(e, "option")
		var opt: Dictionary = opt_v
		if not opt.has("label"):
			return _bad_args(e, "'label'")
		slots.append({
			"key": str(i + 1),
			"label": opt["label"],
			"verb": "site.choose",
			"args": {"option_index": i + 1},
		})
	e.s["script_ctx"] = {
		"kind": "script",
		"id": ident,
		"options": opts,
		"tail": tail_norm,
		"special": special_v,
	}
	return [Events.menu(str(ident), {}, slots)]


## Public execute handler (combat on_win contract): reads actions.
func execute(e, args: Dictionary = {}) -> Variant:
	if not args.has("actions"):
		return _bad_args(e, "execute() missing 1 required positional argument: 'actions'")
	var actions_v: Variant = args["actions"]
	if typeof(actions_v) != TYPE_ARRAY:
		return _bad_args(e, "'%s' object is not iterable" % _py_type_name(actions_v))
	return _execute(e, actions_v)


func _director_events(
	e, module: String, handler: String, call_args: Dictionary
) -> Variant:
	var res: Variant = e.call_director(module, handler, call_args)
	if _is_error(res):
		return res
	if typeof(res) != TYPE_ARRAY:
		return _bad_args(e, "result")
	return res


## Port of execute(e, actions): recursive action loop. Actions with suspended
## semantics (menu/combat/damage wipe) return immediately; otherwise the loop
## completes and calls quests.update_score(e).
func _execute(e, actions: Array) -> Variant:
	var result: Array = []
	for index in actions.size():
		var a_v: Variant = actions[index]
		if typeof(a_v) != TYPE_DICTIONARY:
			return _bad_args(e, "script action")
		var a: Dictionary = a_v
		if not a.has("verb"):
			return _bad_args(e, "'verb'")
		var verb_v: Variant = a["verb"]
		if typeof(verb_v) != TYPE_STRING:
			return _bad_args(
				e,
				"can only concatenate str (not \"%s\") to str"
				% _py_type_name(verb_v),
			)
		var verb: String = verb_v
		var tail: Array = actions.slice(index + 1)
		if verb == "msg" or verb == "journal_hint":
			if not a.has("text"):
				return _bad_args(e, "'text'")
			var text_v: Variant = a["text"]
			if typeof(text_v) != TYPE_STRING:
				return _bad_args(e, "'text'")
			result.append_array(Support.emit(text_v))
		elif verb == "set_flag":
			if not a.has("name"):
				return _bad_args(e, "'name'")
			var flags_v: Variant = e.s.get("flags", null)
			if typeof(flags_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'flags'")
			(flags_v as Dictionary)[a["name"]] = a.get("value", true)
			e.call_director("quests", "update_score", {})
		elif verb == "menu":
			var special_v: Variant = a.get("special", null)
			if _py_truthy(special_v):
				if typeof(special_v) != TYPE_STRING:
					return _bad_args(e, "'special'")
				var sp: Variant = _special_prompt(e, special_v, tail)
				if _is_error(sp):
					return sp
				result.append_array(sp)
				return result
			if not a.has("id"):
				return _bad_args(e, "'id'")
			if not a.has("options"):
				return _bad_args(e, "'options'")
			var pr: Variant = _prompt(e, a["id"], a["options"], tail, null)
			if _is_error(pr):
				return pr
			result.append_array(pr)
			return result
		elif verb == "combat":
			var spec_v: Variant = Support.thaw(a)
			if typeof(spec_v) != TYPE_DICTIONARY:
				return _bad_args(e, "combat spec")
			var spec: Dictionary = spec_v
			var on_win_v: Variant = spec.get("on_win", [])
			if typeof(on_win_v) != TYPE_ARRAY:
				return _bad_args(e, "'on_win'")
			var combined: Array = []
			combined.append_array(on_win_v)
			combined.append_array(tail)
			spec["on_win"] = combined
			var enc: Variant = e.call_director("encounters", "begin_set", spec)
			if _is_error(enc):
				return enc
			if typeof(enc) != TYPE_ARRAY:
				return _bad_args(e, "begin_set result")
			result.append_array(enc)
			return result
		elif verb == "give_item":
			if _py_truthy(a.get("treasure", null)):
				var tr: Variant = _director_events(
					e, "combat", "treasure", {"tier": a["treasure"]}
				)
				if _is_error(tr):
					return tr
				result.append_array(tr)
			else:
				if not a.has("id"):
					return _bad_args(e, "'id'")
				var gv: Variant = _director_events(
					e, "outfitter", "give", {"ident": a["id"]}
				)
				if _is_error(gv):
					return gv
				result.append_array(gv)
		elif verb == "take_item":
			if not a.has("id"):
				return _bad_args(e, "'id'")
			_remove_item(e, a["id"])
		elif verb == "mp_zero":
			for m_v in Support.party(e):
				if typeof(m_v) == TYPE_DICTIONARY:
					(m_v as Dictionary)["mp_cur"] = 0
		elif verb == "damage":
			var heal_v: Variant = a.get("heal", null)
			var has_heal: bool = _py_truthy(heal_v)
			if has_heal and typeof(heal_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'heal'")
			for m_v in Support.party(e, true):
				if typeof(m_v) != TYPE_DICTIONARY:
					continue
				var m: Dictionary = m_v
				if has_heal:
					Body.heal(e, m, heal_v, 1)
				else:
					var dice_v: Variant
					if a.has("dice"):
						dice_v = a["dice"]
					else:
						dice_v = [0, a.get("amount", 0)]
					if typeof(dice_v) != TYPE_ARRAY or (dice_v as Array).size() < 2:
						return _bad_args(e, "'dice'")
					var dice: Array = dice_v
					var amount: Variant
					if _py_truthy(dice[0]):
						if dice.size() != 2:
							return _bad_args(
								e,
								"dice() takes 3 positional arguments but %d were given"
								% (dice.size() + 1),
							)
						if (
							typeof(dice[0]) != TYPE_INT
							or typeof(dice[1]) != TYPE_INT
							or dice[0] < 1
							or dice[1] < 1
						):
							return _bad_args(
								e, "dice require positive integer count and sides"
							)
						amount = e.rng.dice(dice[0], dice[1])
					else:
						if typeof(dice[1]) not in [TYPE_INT, TYPE_FLOAT]:
							return _bad_args(e, "'dice'")
						amount = dice[1]
					var area_v: Variant = a.get("area", null)
					if _py_truthy(area_v):
						if typeof(area_v) != TYPE_STRING:
							return _bad_args(e, _py_str(area_v))
						var body_v: Variant = m.get("body", null)
						if typeof(body_v) != TYPE_DICTIONARY:
							return _bad_args(e, "'body'")
						if not (body_v as Dictionary).has(area_v):
							return _bad_args(e, "'%s'" % area_v)
					Body.apply_damage(e, m, amount, area_v)
			if Support.party(e, true).is_empty():
				var judged: Variant = e.call_director("tribunal", "judge", {})
				if _is_error(judged):
					return judged
				if typeof(judged) != TYPE_ARRAY:
					return _bad_args(e, "judge result")
				result.append_array(judged)
				return result
		elif verb == "transport":
			if not a.has("map_id"):
				return _bad_args(e, "'map_id'")
			if not a.has("pos"):
				return _bad_args(e, "'pos'")
			var target_v: Variant = a["map_id"]
			if typeof(target_v) != TYPE_STRING:
				return _bad_args(e, "'map_id'")
			var target: String = target_v
			var pos_v: Variant = a["pos"]
			if typeof(pos_v) != TYPE_ARRAY:
				return _bad_args(e, "'pos'")
			var pos_copy: Array = (pos_v as Array).duplicate(true)
			var world_v: Variant = e.s.get("world", null)
			if typeof(world_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'world'")
			var world: Dictionary = world_v
			var previous: Variant = world.get("map_id", null)
			if _safe_eq(target, previous):
				world["pos"] = pos_copy
			elif target.begins_with("site"):
				var enter_v: Variant = e.call_director(
					"sites", "enter", {"site": target, "mode": "saved"}
				)
				if _is_error(enter_v):
					return enter_v
				if typeof(enter_v) != TYPE_ARRAY:
					return _bad_args(e, "enter result")
				result.append_array(enter_v)
				var world_after: Variant = e.s.get("world", null)
				if typeof(world_after) != TYPE_DICTIONARY:
					return _bad_args(e, "'world'")
				(world_after as Dictionary)["pos"] = pos_copy
			else:
				world["map_id"] = target
				world["pos"] = pos_copy
				e.s["phase"] = "trail"
				e.s["script_ctx"] = null
			result.append(Events.map_update([pos_copy.duplicate(true)]))
		elif verb == "award_con":
			for m_v in Support.party(e):
				if typeof(m_v) != TYPE_DICTIONARY:
					continue
				var m: Dictionary = m_v
				if not a.has("amount"):
					return _bad_args(e, "'amount'")
				var amount_v: Variant = a["amount"]
				var strain_v: Variant = m.get("strain", null)
				var row_v: Variant = e.lookup("strains", strain_v)
				if _is_error(row_v):
					return row_v
				if typeof(row_v) != TYPE_DICTIONARY:
					return _bad_args(e, "strain row")
				var caps_v: Variant = (row_v as Dictionary).get("caps", null)
				if (
					typeof(caps_v) != TYPE_DICTIONARY
					or not (caps_v as Dictionary).has("con")
				):
					return _bad_args(e, "'con'")
				var cap_v: Variant = (caps_v as Dictionary)["con"]
				var attrs_v: Variant = m.get("attrs", null)
				if typeof(attrs_v) != TYPE_DICTIONARY:
					return _bad_args(e, "'attrs'")
				var attrs: Dictionary = attrs_v
				if not attrs.has("con"):
					return _bad_args(e, "'con'")
				var cur_v: Variant = attrs["con"]
				if (
					typeof(amount_v) not in [TYPE_INT, TYPE_FLOAT]
					or typeof(cap_v) not in [TYPE_INT, TYPE_FLOAT]
					or typeof(cur_v) not in [TYPE_INT, TYPE_FLOAT]
				):
					return _bad_args(e, "unsupported operand type(s) for +")
				var sum_v: Variant = cur_v + amount_v
				attrs["con"] = cap_v if cap_v <= sum_v else sum_v
		elif verb == "award_xp":
			for m_v in Support.party(e, true):
				if typeof(m_v) != TYPE_DICTIONARY:
					continue
				var m: Dictionary = m_v
				if not a.has("amount"):
					return _bad_args(e, "'amount'")
				var amount_v2: Variant = a["amount"]
				var cur_v2: Variant = m.get("xp", null)
				if (
					typeof(amount_v2) not in [TYPE_INT, TYPE_FLOAT]
					or typeof(cur_v2) not in [TYPE_INT, TYPE_FLOAT]
				):
					return _bad_args(e, "unsupported operand type(s) for +=")
				m["xp"] = cur_v2 + amount_v2
		elif verb == "infamy":
			if not a.has("amount"):
				return _bad_args(e, "'amount'")
			var add_v: Variant = e.call_director(
				"quests", "add_infamy", {"amount": a["amount"]}
			)
			if _is_error(add_v):
				return add_v
		elif verb == "ending":
			if not a.has("kind"):
				return _bad_args(e, "'kind'")
			var end_v: Variant = _director_events(
				e, "quests", "end_game", {"kind": a["kind"]}
			)
			if _is_error(end_v):
				return end_v
			result.append_array(end_v)
		else:
			return _bad_args(e, "Unknown script action " + verb)
	e.call_director("quests", "update_score", {})
	return result


## Public remove_item handler: reads ident (or accepts a raw ident when
## called directly in tests). Returns [] like Python's None.
func remove_item(e, args: Variant = {}) -> Variant:
	if typeof(args) == TYPE_DICTIONARY:
		var d: Dictionary = args
		if d.has("ident"):
			_remove_item(e, d["ident"])
		elif d.has("id"):
			_remove_item(e, d["id"])
		else:
			return _bad_args(e, "remove_item() missing 1 required positional argument: 'ident'")
	else:
		_remove_item(e, args)
	return []


## Port of remove_item(e, ident): remove the first matching instance from the
## member kits (in party order), then the expedition found_items pool.
func _remove_item(e, ident: Variant) -> void:
	for m_v in Support.party(e):
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var items_v: Variant = (m_v as Dictionary).get("items", null)
		if typeof(items_v) != TYPE_ARRAY:
			continue
		var pool: Array = items_v
		for i in pool.size():
			var inst_v: Variant = pool[i]
			if typeof(inst_v) != TYPE_DICTIONARY:
				continue
			if _safe_eq((inst_v as Dictionary).get("item_id", null), ident):
				if _py_truthy(inst_v):
					pool.remove_at(i)
					return
				break
	var exp_v: Variant = e.s.get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return
	var found_v: Variant = (exp_v as Dictionary).get("found_items", null)
	if typeof(found_v) != TYPE_ARRAY:
		return
	var found: Array = found_v
	for i in found.size():
		var inst_v2: Variant = found[i]
		if typeof(inst_v2) != TYPE_DICTIONARY:
			continue
		if _safe_eq((inst_v2 as Dictionary).get("item_id", null), ident):
			if _py_truthy(inst_v2):
				found.remove_at(i)
				return
			break


## Public special_prompt handler: {"special", "tail"} (or a raw special
## string when invoked directly). Returns the menu/events or an error record.
func special_prompt(e, args: Variant = {}) -> Variant:
	var special_v: Variant
	var tail_v: Variant = null
	if typeof(args) == TYPE_DICTIONARY:
		var d: Dictionary = args
		if not d.has("special"):
			return _bad_args(e, "special_prompt() missing 1 required positional argument: 'special'")
		special_v = d["special"]
		tail_v = d.get("tail", null)
	else:
		special_v = args
	if typeof(special_v) != TYPE_STRING:
		return _bad_args(e, "'special'")
	if tail_v != null and typeof(tail_v) != TYPE_ARRAY and _py_truthy(tail_v):
		return _bad_args(e, "'tail'")
	return _special_prompt(e, special_v, tail_v)


func _tail_list(tail_v: Variant) -> Array:
	if typeof(tail_v) == TYPE_ARRAY:
		return tail_v
	return []


static func _opt(options: Array, label: Variant, choice: Dictionary) -> void:
	options.append({"label": label, "choice": choice})


func _runtime_values(e, ident: String) -> Variant:
	var row_v: Variant = e.lookup("runtime", ident)
	if _is_error(row_v):
		return row_v
	if typeof(row_v) != TYPE_DICTIONARY:
		return _bad_args(e, "runtime row")
	var vals_v: Variant = (row_v as Dictionary).get("values", null)
	if typeof(vals_v) != TYPE_ARRAY:
		return _bad_args(e, "'values'")
	return vals_v


func _labels_lower_options(e, ident: String, options: Array) -> Variant:
	var vals_v: Variant = _runtime_values(e, ident)
	if _is_error(vals_v):
		return vals_v
	for label_v in (vals_v as Array):
		if typeof(label_v) != TYPE_STRING:
			return _bad_args(e, "'label'")
		_opt(options, label_v, {"action": (label_v as String).to_lower()})
	return null


func _flags_of(e) -> Variant:
	var flags_v: Variant = e.s.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'flags'")
	return flags_v


func _world_of(e) -> Variant:
	var world_v: Variant = e.s.get("world", null)
	if typeof(world_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'world'")
	return world_v


func _rites_has_57(m: Dictionary) -> bool:
	var rites_v: Variant = m.get("rites", [])
	return _array_has(rites_v, 57)


func _knows_57(m: Dictionary) -> bool:
	if _rites_has_57(m):
		return true
	var feats_v: Variant = m.get("feats", null)
	return typeof(feats_v) == TYPE_ARRAY and _array_has(feats_v, 57)


func _infamy_tier(e) -> Variant:
	var res: Variant = e.call_director("quests", "infamy_tier", {})
	if _is_error(res):
		return res
	if typeof(res) == TYPE_INT:
		return res
	if typeof(res) == TYPE_FLOAT and res == floor(res):
		return int(res)
	if typeof(res) == TYPE_BOOL:
		return 1 if res else 0
	return _bad_args(e, "infamy tier")


func _site04_scent(e) -> Variant:
	var world_v: Variant = _world_of(e)
	if _is_error(world_v):
		return world_v
	var sites_v: Variant = (world_v as Dictionary).get("sites", null)
	if typeof(sites_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'sites'")
	var sites: Dictionary = sites_v
	if not sites.has("site04"):
		return _bad_args(e, "'site04'")
	var st_v: Variant = sites["site04"]
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'site04'")
	var st: Dictionary = st_v
	var flags_v: Variant = st.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'flags'")
	return (flags_v as Dictionary).get("scent", null)


func _set_site_gate(e, site: String, value: bool) -> Variant:
	var world_v: Variant = _world_of(e)
	if _is_error(world_v):
		return world_v
	var sites_v: Variant = (world_v as Dictionary).get("sites", null)
	if typeof(sites_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'sites'")
	var sites: Dictionary = sites_v
	if not sites.has(site):
		return _bad_args(e, "'%s'" % site)
	var st_v: Variant = sites[site]
	if typeof(st_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'%s'" % site)
	(st_v as Dictionary)["gate_open"] = value
	return null


func _emit_for_options(e, tail_v: Variant, key: String) -> Variant:
	var result: Array = Support.emit(key)
	var ex: Variant = _execute(e, _tail_list(tail_v))
	if _is_error(ex):
		return ex
	result.append_array(ex)
	return result


## Port of special_prompt(e, special, tail=None): builds the options/choice
## schema for special scenes; some scenes execute immediately instead of
## opening a prompt. Returns events or an error record.
func _special_prompt(e, special: String, tail_v: Variant) -> Variant:
	var options: Array = []
	var result: Array = []
	if special == "filmon":
		var fc: Variant = _director_events(e, "quests", "filmon_consult", {})
		if _is_error(fc):
			return fc
		result.append_array(fc)
		var ex_fc: Variant = _execute(e, _tail_list(tail_v))
		if _is_error(ex_fc):
			return ex_fc
		result.append_array(ex_fc)
		return result
	elif special == "shrine":
		var lv: Variant = _labels_lower_options(e, "runtime_menu_choices_55", options)
		if _is_error(lv):
			return lv
	elif special == "brood":
		var lv2: Variant = _labels_lower_options(e, "runtime_menu_choices_61", options)
		if _is_error(lv2):
			return lv2
	elif special == "mesmerist":
		var any57 := false
		for m_v in Support.party(e):
			if typeof(m_v) == TYPE_DICTIONARY and _knows_57(m_v):
				any57 = true
				break
		if any57:
			return _emit_for_options(e, tail_v, "DLG-047")
		result.append_array(Support.emit("DLG-046"))
		_opt(options, e.text("runtime_talk_pay_the_price"), {"action": "talk"})
		_opt(options, e.text("runtime_attack"), {"action": "attack"})
		_opt(options, e.text("runtime_leave"), {"action": "leave"})
	elif special == "chronos":
		var flags_v: Variant = _flags_of(e)
		if _is_error(flags_v):
			return flags_v
		var flags: Dictionary = flags_v
		var key: String
		if _py_truthy(flags.get("drowned_seen", null)):
			key = "DLG-054"
		elif _py_truthy(flags.get("sun_seen", null)):
			key = "DLG-053"
		elif _py_truthy(flags.get("chronos_met", null)):
			key = "DLG-052"
		else:
			key = "DLG-051"
		flags["chronos_met"] = true
		return _emit_for_options(e, tail_v, key)
	elif special == "drake":
		var lv3: Variant = _labels_lower_options(e, "runtime_menu_choices_66", options)
		if _is_error(lv3):
			return lv3
	elif special == "console":
		for letter in ["A", "B", "C"]:
			for digit in range(1, 10):
				for sign in ["+", UNICODE_MINUS]:
					_opt(
						options,
						letter + str(digit) + sign,
						{"coords": [letter, digit, sign]},
					)
	elif special == "funicular":
		_opt(options, e.text("runtime_engage"), {"action": "engage"})
		_opt(options, e.text("runtime_leave"), {"action": "leave"})
	elif special == "drowned_gate":
		var lv4: Variant = _labels_lower_options(e, "runtime_menu_choices_69", options)
		if _is_error(lv4):
			return lv4
	elif special == "urn":
		var lv5: Variant = _labels_lower_options(e, "runtime_menu_choices_70", options)
		if _is_error(lv5):
			return lv5
	elif special == "circle":
		var lv6: Variant = _labels_lower_options(e, "runtime_menu_choices_71", options)
		if _is_error(lv6):
			return lv6
	elif special == "wood":
		var exp_v: Variant = e.s.get("expedition", null)
		if typeof(exp_v) != TYPE_DICTIONARY:
			return _bad_args(e, "'expedition'")
		var exp: Dictionary = exp_v
		if not exp.has("infamy"):
			return _bad_args(e, "'infamy'")
		var inf_v: Variant = exp["infamy"]
		if typeof(inf_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "'>=' not supported between instances")
		if inf_v >= 1:
			return _emit_for_options(e, tail_v, "absent")
		var flags_v2: Variant = _flags_of(e)
		if _is_error(flags_v2):
			return flags_v2
		var flags2: Dictionary = flags_v2
		if not _py_truthy(flags2.get("wood_met", null)):
			flags2["wood_met"] = true
			var gv1: Variant = _director_events(
				e, "outfitter", "give", {"ident": "folio_V"}
			)
			if _is_error(gv1):
				return gv1
			result.append_array(gv1)
			var gv2: Variant = _director_events(
				e, "outfitter", "give", {"ident": "folio_XIV"}
			)
			if _is_error(gv2):
				return gv2
			result.append_array(gv2)
			result.append_array(Support.emit("DLG-070"))
		else:
			result.append_array(Support.emit("DLG-072"))
		if not _py_truthy(flags2.get("rite57_held", null)):
			result.append_array(Support.emit("DLG-071"))
		e.call_director("quests", "update_score", {})
		var ex_wood: Variant = _execute(e, _tail_list(tail_v))
		if _is_error(ex_wood):
			return ex_wood
		result.append_array(ex_wood)
		return result
	elif special == "vendor":
		var stock_v: Variant = e.call_director(
			"outfitter", "open_stock", {"vendor": true}
		)
		if _is_error(stock_v):
			return stock_v
		var lp: Variant = _director_events(e, "outfitter", "list_page", {})
		if _is_error(lp):
			return lp
		var ex_vendor: Variant = _execute(e, _tail_list(tail_v))
		if _is_error(ex_vendor):
			return ex_vendor
		var combined_vendor: Array = []
		combined_vendor.append_array(lp)
		combined_vendor.append_array(ex_vendor)
		return combined_vendor
	elif special == "voss":
		var lv7: Variant = _labels_lower_options(e, "runtime_menu_choices_73", options)
		if _is_error(lv7):
			return lv7
	elif special == "voss_feat":
		for n in [5, 44, 49, 54, 57]:
			var row_v: Variant = e.lookup("feats", n)
			if _is_error(row_v):
				return row_v
			if typeof(row_v) != TYPE_DICTIONARY:
				return _bad_args(e, "feat row")
			var row: Dictionary = row_v
			if not row.has("name"):
				return _bad_args(e, "'name'")
			_opt(options, row["name"], {"feat": n})
	elif special == "climax":
		_opt(
			options, e.text("runtime_fight_doctor_voss"),
			{"ending": "good", "foes": [76]}
		)
		_opt(
			options, e.text("runtime_fight_lord_wood"),
			{"ending": "evil", "foes": [74]}
		)
	elif special == "hermit":
		var flags_v3: Variant = _flags_of(e)
		if _is_error(flags_v3):
			return flags_v3
		var bowls_v: Variant = (flags_v3 as Dictionary).get("bowls_used", 0)
		var rules_v: Variant = e.rules
		if typeof(rules_v) != TYPE_DICTIONARY:
			return _bad_args(e, "'rules'")
		var max_v: Variant = (rules_v as Dictionary).get("hermit_bowls", null)
		if (
			typeof(bowls_v) not in [TYPE_INT, TYPE_FLOAT]
			or typeof(max_v) not in [TYPE_INT, TYPE_FLOAT]
		):
			return _bad_args(e, "'>=' not supported between instances")
		if bowls_v >= max_v:
			return _emit_for_options(e, tail_v, "DLG-090")
		_opt(options, e.text("runtime_sit"), {"action": "sit"})
		_opt(options, e.text("runtime_leave"), {"action": "leave"})
	elif special == "broth":
		var vals_v: Variant = _runtime_values(e, "runtime_menu_choices_78")
		if _is_error(vals_v):
			return vals_v
		for pair_v in (vals_v as Array):
			if typeof(pair_v) != TYPE_ARRAY or (pair_v as Array).size() < 2:
				return _bad_args(e, "broth choice")
			var pair: Array = pair_v
			_opt(options, pair[1], {"attr": pair[0]})
	elif special == "second_bowl":
		_opt(
			options,
			e.text("runtime_another_bowl_of_the_same_broth"),
			{"action": "another"},
		)
		_opt(options, e.text("runtime_later"), {"action": "later"})
	var pr: Variant = _prompt(e, special, options, tail_v, special)
	if _is_error(pr):
		return pr
	result.append_array(pr)
	return result


## Public broth handler: reads attr from args (or a raw attr string).
func broth(e, args: Variant = {}) -> Variant:
	if typeof(args) == TYPE_DICTIONARY:
		var d: Dictionary = args
		if not d.has("attr"):
			return _bad_args(e, "broth() missing 1 required positional argument: 'attr'")
		return _broth(e, d["attr"])
	return _broth(e, args)


## Port of broth(e, attr): requires bowls_used < hermit_bowls, increments each
## party member's attr capped by strain cap, bumps bowls_used/hermit_done,
## returns STATE {"broth": attr}.
func _broth(e, attr: Variant) -> Variant:
	var flags_v: Variant = _flags_of(e)
	if _is_error(flags_v):
		return flags_v
	var flags: Dictionary = flags_v
	var bowls_v: Variant = flags.get("bowls_used", 0)
	var rules_v: Variant = e.rules
	if typeof(rules_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'rules'")
	var max_v: Variant = (rules_v as Dictionary).get("hermit_bowls", null)
	if (
		typeof(bowls_v) not in [TYPE_INT, TYPE_FLOAT]
		or typeof(max_v) not in [TYPE_INT, TYPE_FLOAT]
	):
		return _bad_args(e, "'<' not supported between instances")
	var err: Dictionary = Support.require(bowls_v < max_v, "runtime_no_broth_remains")
	if not err.is_empty():
		return err
	if typeof(attr) != TYPE_STRING:
		return _bad_args(e, "'%s'" % _py_str(attr))
	var attr_s: String = attr
	for m_v in Support.party(e):
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = m_v
		var strain_v: Variant = m.get("strain", null)
		var row_v: Variant = e.lookup("strains", strain_v)
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "strain row")
		var caps_v: Variant = (row_v as Dictionary).get("caps", null)
		if typeof(caps_v) != TYPE_DICTIONARY or not (caps_v as Dictionary).has(attr_s):
			return _bad_args(e, "'%s'" % attr_s)
		var attrs_v: Variant = m.get("attrs", null)
		if typeof(attrs_v) != TYPE_DICTIONARY:
			return _bad_args(e, "'attrs'")
		var attrs: Dictionary = attrs_v
		if not attrs.has(attr_s):
			return _bad_args(e, "'%s'" % attr_s)
		var cap_v: Variant = (caps_v as Dictionary)[attr_s]
		var cur_v: Variant = attrs[attr_s]
		if typeof(cap_v) not in [TYPE_INT, TYPE_FLOAT] or typeof(cur_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "unsupported operand type(s) for +")
		var sum_v: Variant = cur_v + 1
		attrs[attr_s] = cap_v if cap_v <= sum_v else sum_v
	flags["bowls_used"] = bowls_v + 1
	flags["hermit_done"] = true
	return [Events.state({"broth": attr_s})]


func reveal_hermit(e, _args: Dictionary = {}) -> Variant:
	return _reveal_hermit(e)


## Port of reveal_hermit(e): once-ever DLG-090 message; [] afterwards.
func _reveal_hermit(e) -> Variant:
	var flags_v: Variant = _flags_of(e)
	if _is_error(flags_v):
		return flags_v
	var flags: Dictionary = flags_v
	if _py_truthy(flags.get("hermit_revealed", null)):
		return []
	flags["hermit_revealed"] = true
	return Support.emit("DLG-090")


## Public climax handler (feats trail.perform contract): optional tail.
func climax(e, args: Dictionary = {}) -> Variant:
	return _climax(e, args.get("tail", null))


## Port of climax(e, tail=None): requires world.map_id == site09; clears an
## active combat and resets phase to site; sets flags.climax; emits DLG-085
## and opens the climax prompt (special scenarios carry the tail).
func _climax(e, tail_v: Variant) -> Variant:
	var world_v: Variant = _world_of(e)
	if _is_error(world_v):
		return world_v
	var world: Dictionary = world_v
	if not world.has("map_id"):
		return _bad_args(e, "'map_id'")
	var map_v: Variant = world["map_id"]
	if not _safe_eq(map_v, "site09"):
		return Errors.domain("", "runtime_no_noticeable_effect_at_this_distance")
	if not e.s.has("combat"):
		return _bad_args(e, "'combat'")
	if e.s["combat"] != null:
		e.s["combat"] = null
		e.s["phase"] = "site"
	var flags_v: Variant = _flags_of(e)
	if _is_error(flags_v):
		return flags_v
	(flags_v as Dictionary)["climax"] = true
	var result: Array = Support.emit("DLG-085")
	var sp: Variant = _special_prompt(e, "climax", tail_v)
	if _is_error(sp):
		return sp
	result.append_array(sp)
	return result


static func _is_ws_char(ch: String) -> bool:
	if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
		return true
	var code: int = ch.unicode_at(0)
	return code == 11 or code == 12


## Python str.split() whitespace splitting.
static func _py_split_ws(text: String) -> Array:
	var out: Array = []
	var cur := ""
	for i in text.length():
		var ch: String = text[i]
		if _is_ws_char(ch):
			if cur != "":
				out.append(cur)
				cur = ""
		else:
			cur += ch
	if cur != "":
		out.append(cur)
	return out


static func _join_space(items: Array) -> String:
	var out := ""
	for i in items.size():
		if i > 0:
			out += " "
		out += _py_str(items[i])
	return out


## Port of choose(e, option_index, **a): menu_choose passes {"option_key"}
## (Python int(option_key) conversion happens here, gated on the menu.choose
## dispatch verb), site.choose passes {"option_index"} (exact int type gate;
## option_key alone is Python's missing-positional bad_args). Drives every
## special scene.
func choose(e, args: Dictionary = {}) -> Variant:
	var index_v: Variant
	if args.has("option_index"):
		index_v = args["option_index"]
	elif e.current_verb == "menu.choose" and args.has("option_key"):
		var conv: Variant = _py_int_arg(e, args["option_key"])
		if _is_error(conv):
			return conv
		index_v = conv
	else:
		return _bad_args(e, "choose() missing 1 required positional argument: 'option_index'")
	var ctx_v: Variant = e.s.get("script_ctx", null)
	if (
		typeof(ctx_v) != TYPE_DICTIONARY
		or not _py_truthy(ctx_v)
		or not _safe_eq((ctx_v as Dictionary).get("kind", null), "script")
	):
		return Errors.domain("", "runtime_no_pending_script_menu")
	var ctx: Dictionary = ctx_v
	if typeof(index_v) != TYPE_INT:
		return Errors.domain("", "runtime_invalid_menu_option")
	var idx: int = index_v
	if not ctx.has("options"):
		return _bad_args(e, "'options'")
	var options_v: Variant = ctx["options"]
	if typeof(options_v) != TYPE_ARRAY:
		return _bad_args(e, "'options'")
	var options: Array = options_v
	if idx < 1 or idx > options.size():
		return Errors.domain("", "runtime_invalid_menu_option")
	var option_v: Variant = options[idx - 1]
	e.s["script_ctx"] = null
	if typeof(option_v) != TYPE_DICTIONARY:
		return _bad_args(e, "option")
	var option: Dictionary = option_v
	var special_v: Variant = ctx.get("special", null)
	var special: String = special_v if typeof(special_v) == TYPE_STRING else ""
	var result: Array = []
	if not ctx.has("tail"):
		return _bad_args(e, "'tail'")
	var tail_v: Variant = ctx["tail"]
	if typeof(tail_v) != TYPE_ARRAY:
		return _bad_args(e, "'tail'")
	var tail: Array = tail_v
	var choice_v: Variant = option.get("choice", {})
	if typeof(choice_v) != TYPE_DICTIONARY:
		return _bad_args(e, "choice")
	var choice: Dictionary = choice_v
	var act_v: Variant = choice.get("action", null)

	if not _py_truthy(special_v):
		# Declining Take/Break does not claim a once-ever reward.
		if not option.has("then"):
			return _bad_args(e, "'then'")
		var then_v: Variant = option["then"]
		if typeof(then_v) != TYPE_ARRAY:
			return _bad_args(e, "'then'")
		var then_arr: Array = then_v
		if then_arr.is_empty():
			var filtered: Array = []
			for t_v in tail:
				if typeof(t_v) != TYPE_DICTIONARY or not (t_v as Dictionary).has("verb"):
					return _bad_args(e, "'verb'")
				if not _safe_eq((t_v as Dictionary)["verb"], "set_flag"):
					filtered.append(t_v)
			tail = filtered
		var actions: Array = []
		actions.append_array(then_arr)
		actions.append_array(tail)
		return _execute(e, actions)

	if special == "shrine":
		if _act_is(act_v, "pray"):
			var flags_p: Variant = _flags_of(e)
			if _is_error(flags_p):
				return flags_p
			var flags: Dictionary = flags_p
			if not _py_truthy(flags.get("shrine_boon", null)):
				var party_all: Array = Support.party(e)
				if party_all.is_empty():
					return Errors.domain("", "runtime_muster_an_expedition_first")
				var first_v: Variant = party_all[0]
				if typeof(first_v) != TYPE_DICTIONARY:
					return _bad_args(e, "member")
				var first: Dictionary = first_v
				var rites_v: Variant = first.get("rites", null)
				if typeof(rites_v) != TYPE_ARRAY:
					return _bad_args(e, "'rites'")
				(rites_v as Array).append(58)
				flags["shrine_boon"] = true
				result.append_array(Support.emit("DLG-021"))
			else:
				result.append_array(Support.credit_money(e, 50 * Support.party(e).size()))
		elif _act_is(act_v, "destroy") and not _is_shrine_destroyed(e):
			var flags_d: Variant = _flags_of(e)
			if _is_error(flags_d):
				return flags_d
			(flags_d as Dictionary)["shrine_destroyed"] = true
			var add_v: Variant = e.call_director(
				"quests", "add_infamy", {"amount": 2}
			)
			if _is_error(add_v):
				return add_v
		elif _act_is(act_v, "inspect"):
			result.append_array(Support.emit(
				"runtime_an_elder_shrine_intellect_waits_within_the_stone"
			))
	elif special == "brood":
		if _act_is(act_v, "ask"):
			result.append_array(Support.emit("runtime_silence"))
		elif _act_in(act_v, ["snatch", "distract"]):
			var branch := Support.held(e, "foul_phial")
			if branch:
				var scent_v: Variant = _site04_scent(e)
				if _is_error(scent_v):
					return scent_v
				branch = not _safe_eq(scent_v, "sweet_phial")
			if branch:
				var gv: Variant = _director_events(
					e, "outfitter", "give", {"ident": "old_master_bow"}
				)
				if _is_error(gv):
					return gv
				result.append_array(gv)
				result.append_array(Support.emit("DLG-043"))
			else:
				result.append_array(Support.emit("DLG-044"))
	elif special == "mesmerist":
		if _act_is(act_v, "talk"):
			var exp_v: Variant = e.s.get("expedition", null)
			if typeof(exp_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'expedition'")
			var exp: Dictionary = exp_v
			exp["treasury"] = 0
			var tithe_v: Variant = e.rules.get("mesmerist_xp_tithe", null)
			if typeof(tithe_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'mesmerist_xp_tithe'")
			for m_v in Support.party(e):
				if typeof(m_v) != TYPE_DICTIONARY:
					continue
				var m: Dictionary = m_v
				if not m.has("xp"):
					return _bad_args(e, "'xp'")
				var xp_v: Variant = m["xp"]
				if typeof(xp_v) not in [TYPE_INT, TYPE_FLOAT]:
					return _bad_args(e, "'xp'")
				var cut: int = int(float(xp_v) * float(tithe_v))
				if typeof(xp_v) == TYPE_INT:
					m["xp"] = int(xp_v) - cut
				else:
					m["xp"] = xp_v - cut
				if not exp.has("members"):
					return _bad_args(e, "'members'")
				var members_v: Variant = exp["members"]
				if typeof(members_v) != TYPE_ARRAY or (members_v as Array).is_empty():
					return _bad_args(e, "list index out of range")
				var leader: bool = _safe_eq(
					m.get("id", null), (members_v as Array)[0]
				)
				if not _rites_has_57(m):
					var eligible: bool = leader
					if not eligible:
						var slots_v: Variant = m.get("slots_left", null)
						if typeof(slots_v) not in [TYPE_INT, TYPE_FLOAT]:
							return _bad_args(e, "'slots_left'")
						eligible = slots_v > 0
					if eligible:
						var rites_v2: Variant = m.get("rites", null)
						if typeof(rites_v2) != TYPE_ARRAY:
							return _bad_args(e, "'rites'")
						(rites_v2 as Array).append(57)
						if not leader:
							var slots_v2: Variant = m.get("slots_left", null)
							if typeof(slots_v2) not in [TYPE_INT, TYPE_FLOAT]:
								return _bad_args(e, "'slots_left'")
							m["slots_left"] = slots_v2 - 1
			var flags_m: Variant = _flags_of(e)
			if _is_error(flags_m):
				return flags_m
			(flags_m as Dictionary)["rite57_held"] = true
			result.append_array(Support.emit("DLG-047"))
		elif _act_is(act_v, "attack"):
			var acts: Array = [{"verb": "combat", "foes": [19, 19, 34, 34]}]
			acts.append_array(tail)
			return _execute(e, acts)
	elif special == "drake" and not _act_is(act_v, "leave"):
		var strings_v: Variant = e.data.get("strings", null) if typeof(e.data) == TYPE_DICTIONARY else null
		if typeof(strings_v) != TYPE_ARRAY:
			return _bad_args(e, "'strings'")
		var ids: Array = []
		for row_v in (strings_v as Array):
			if typeof(row_v) != TYPE_DICTIONARY:
				continue
			var id_v: Variant = (row_v as Dictionary).get("id", null)
			if typeof(id_v) == TYPE_STRING and (id_v as String).begins_with("purr"):
				ids.append(id_v)
		if ids.is_empty():
			return _bad_args(e, "cannot pick from an empty sequence")
		var picked: Variant = e.rng.pick(ids)
		result.append_array(Support.emit(_py_str(picked)))
		result.append_array(Support.emit("nap"))
	elif special == "console":
		if not choice.has("coords"):
			return _bad_args(e, "'coords'")
		var coords_v: Variant = choice["coords"]
		if typeof(coords_v) != TYPE_ARRAY:
			return _bad_args(e, "'coords'")
		var coords: Array = coords_v
		var world_v: Variant = _world_of(e)
		if _is_error(world_v):
			return world_v
		(world_v as Dictionary)["funicular"] = coords.duplicate(true)
		var parts: Array = []
		for c_v in coords:
			parts.append(_py_str(c_v))
		result.append_array(Support.emit(_join_space(parts)))
	elif special == "funicular" and _act_is(act_v, "engage"):
		var world_v2: Variant = _world_of(e)
		if _is_error(world_v2):
			return world_v2
		var world2: Dictionary = world_v2
		if not world2.has("funicular"):
			return _bad_args(e, "'funicular'")
		var coords2: Variant = world2["funicular"]
		var is_sun: bool = _py_eq(coords2, ["C", 2, "+"])
		var is_drowned: bool = _py_eq(coords2, ["C", 2, UNICODE_MINUS])
		if is_sun or is_drowned:
			var flags_f: Variant = _flags_of(e)
			if _is_error(flags_f):
				return flags_f
			(flags_f as Dictionary)["sun_seen" if is_sun else "drowned_seen"] = true
			var acts2: Array = [{
				"verb": "transport",
				"map_id": "ziggurat_sun" if is_sun else "ziggurat_drowned",
				"pos": [9, 7],
			}]
			acts2.append_array(tail)
			return _execute(e, acts2)
		result.append_array(Support.emit("thrumming"))
	elif special == "drowned_gate" and not _act_is(act_v, "leave"):
		var tier_v: Variant = _infamy_tier(e)
		if _is_error(tier_v):
			return tier_v
		var tier: int = int(tier_v)
		var allowed: bool
		if _act_is(act_v, "knock"):
			allowed = tier == 3
		else:
			allowed = Support.held(e, "drowned_key")
		if allowed:
			var flags_g: Variant = _flags_of(e)
			if _is_error(flags_g):
				return flags_g
			(flags_g as Dictionary)["drowned_gate_entered"] = true
			var set_err: Variant = _set_site_gate(e, "site07", true)
			if _is_error(set_err):
				return set_err
		var key: String
		if tier == 3 and _act_is(act_v, "knock"):
			key = "DLG-064"
		elif allowed:
			key = "DLG-065"
		elif tier == 0:
			key = "DLG-062"
		else:
			key = "DLG-063"
		result.append_array(Support.emit(key))
	elif special == "urn":
		if _act_is(act_v, "take"):
			var gv_urn: Variant = _director_events(
				e, "outfitter", "give", {"ident": "obsidian_urn"}
			)
			if _is_error(gv_urn):
				return gv_urn
			result.append_array(gv_urn)
		if _act_is(act_v, "break"):
			var words: Array = _py_split_ws(e.text("DLG-066"))
			var row_v2: Variant = e.lookup("strings", "STR-C1")
			if _is_error(row_v2):
				return row_v2
			if typeof(row_v2) != TYPE_DICTIONARY:
				return _bad_args(e, "string row")
			var filler_v: Variant = (row_v2 as Dictionary).get("words", null)
			if typeof(filler_v) != TYPE_ARRAY:
				return _bad_args(e, "'words'")
			var filler: Array = filler_v
			var scrambled: Array = []
			for word in words:
				for _i in 3:
					if filler.is_empty():
						return _bad_args(e, "cannot pick from an empty sequence")
					scrambled.append(e.rng.pick(filler))
				scrambled.append(word)
			var flags_u: Variant = _flags_of(e)
			if _is_error(flags_u):
				return flags_u
			(flags_u as Dictionary)["invitation_known"] = true
			result.append_array(Support.emit(_join_space(scrambled)))
			result.append_array(Support.emit("DLG-066"))
	elif special == "circle":
		if _act_in(act_v, ["place", "throw"]):
			result.append_array(Support.emit("bound"))
		elif _act_in(act_v, ["turn thrice and wave", "wave and incant"]):
			var world_v3: Variant = _world_of(e)
			if _is_error(world_v3):
				return world_v3
			(world_v3 as Dictionary)["pos"] = [15, 22]
			result.append_array(Support.emit(
				"runtime_a_concussion_hurls_the_column_back_to_the_gate"
			))
		elif _act_is(act_v, "break"):
			if not Support.held(e, "crystal_resonator"):
				return Errors.domain("", "runtime_the_resonator_is_required")
			_remove_item(e, "crystal_resonator")
			var flags_c: Variant = _flags_of(e)
			if _is_error(flags_c):
				return flags_c
			(flags_c as Dictionary)["deeps_open"] = true
			var acts3: Array = [{
				"verb": "transport",
				"map_id": "deeps",
				"pos": [15, 7],
			}]
			acts3.append_array(tail)
			return _execute(e, acts3)
	elif special == "voss":
		if _act_is(act_v, "fight"):
			var acts4: Array = [{
				"verb": "combat",
				"foes": [75],
				"on_win": [{"verb": "ending", "kind": "good"}],
			}]
			acts4.append_array(tail)
			return _execute(e, acts4)
		if _act_is(act_v, "talk"):
			var tier_v2: Variant = _infamy_tier(e)
			if _is_error(tier_v2):
				return tier_v2
			var tier2: int = int(tier_v2)
			var key2: String
			if tier2 == 0:
				key2 = "DLG-080"
			elif tier2 == 1:
				key2 = "DLG-081"
			else:
				key2 = "DLG-082"
			result.append_array(Support.emit(key2))
			if tier2 == 0:
				var acts5: Array = [{
					"verb": "combat",
					"foes": [75],
					"on_win": [{"verb": "ending", "kind": "good"}],
				}]
				acts5.append_array(tail)
				var ex_voss: Variant = _execute(e, acts5)
				if _is_error(ex_voss):
					return ex_voss
				result.append_array(ex_voss)
				return result
		if _act_is(act_v, "perform a feat"):
			return _special_prompt(e, "voss_feat", tail)
	elif special == "voss_feat":
		if not choice.has("feat"):
			return _bad_args(e, "'feat'")
		var feat_v: Variant = choice["feat"]
		if _safe_eq(feat_v, 57):
			var any57 := false
			for m_v in Support.party(e):
				if typeof(m_v) == TYPE_DICTIONARY and _knows_57(m_v):
					any57 = true
					break
			if not any57:
				result.append_array(Support.emit("DLG-083"))
			else:
				var caster_v: Variant = null
				for m_v in Support.party(e, true):
					if typeof(m_v) == TYPE_DICTIONARY and _knows_57(m_v):
						caster_v = m_v
						break
				if caster_v == null:
					return Errors.domain("", e.text("DLG-083"))
				var caster: Dictionary = caster_v
				var cp: Variant = e.call_director(
					"feats", "can_perform",
					{"member": caster.get("id", null), "feat": 57, "phase": "combat"}
				)
				if _is_error(cp):
					return cp
				if typeof(cp) != TYPE_DICTIONARY:
					return _bad_args(e, "feat row")
				var f: Dictionary = cp
				var mp_v: Variant = f.get("mp", null)
				var cur_mp_v: Variant = caster.get("mp_cur", null)
				if (
					typeof(mp_v) not in [TYPE_INT, TYPE_FLOAT]
					or typeof(cur_mp_v) not in [TYPE_INT, TYPE_FLOAT]
				):
					return _bad_args(e, "'mp'")
				caster["mp_cur"] = cur_mp_v - mp_v
				caster["spent_mp"] = true
				return _climax(e, tail)
		else:
			result.append_array(Support.emit("DLG-084"))
	elif special == "climax":
		if not choice.has("foes"):
			return _bad_args(e, "'foes'")
		if not choice.has("ending"):
			return _bad_args(e, "'ending'")
		var foes_v: Variant = choice["foes"]
		if typeof(foes_v) != TYPE_ARRAY:
			return _bad_args(e, "'foes'")
		var acts6: Array = [{
			"verb": "combat",
			"foes": (foes_v as Array).duplicate(true),
			"on_win": [{"verb": "ending", "kind": choice["ending"]}],
		}]
		acts6.append_array(tail)
		return _execute(e, acts6)
	elif special == "hermit" and _act_is(act_v, "sit"):
		return _special_prompt(e, "broth", tail)
	elif special == "broth":
		if not choice.has("attr"):
			return _bad_args(e, "'attr'")
		var attr_v: Variant = choice["attr"]
		e.s["broth_attr"] = attr_v
		var b_v: Variant = _broth(e, attr_v)
		if _is_error(b_v):
			return b_v
		result.append_array(b_v)
		var flags_b: Variant = _flags_of(e)
		if _is_error(flags_b):
			return flags_b
		var bowls_v: Variant = (flags_b as Dictionary).get("bowls_used", null)
		var rules_v: Variant = e.rules
		if typeof(rules_v) != TYPE_DICTIONARY:
			return _bad_args(e, "'rules'")
		var max_v: Variant = (rules_v as Dictionary).get("hermit_bowls", null)
		if (
			typeof(bowls_v) not in [TYPE_INT, TYPE_FLOAT]
			or typeof(max_v) not in [TYPE_INT, TYPE_FLOAT]
		):
			return _bad_args(e, "'<' not supported between instances")
		if bowls_v < max_v:
			var sp2: Variant = _special_prompt(e, "second_bowl", tail)
			if _is_error(sp2):
				return sp2
			result.append_array(sp2)
			return result
		var rv: Variant = _reveal_hermit(e)
		if _is_error(rv):
			return rv
		result.append_array(rv)
		var ex_b: Variant = _execute(e, tail)
		if _is_error(ex_b):
			return ex_b
		result.append_array(ex_b)
		return result
	elif special == "second_bowl":
		if _act_is(act_v, "another"):
			if not e.s.has("broth_attr"):
				return _bad_args(e, "'broth_attr'")
			var b_v2: Variant = _broth(e, e.s["broth_attr"])
			if _is_error(b_v2):
				return b_v2
			result.append_array(b_v2)
		var rv2: Variant = _reveal_hermit(e)
		if _is_error(rv2):
			return rv2
		result.append_array(rv2)

	e.call_director("quests", "update_score", {})
	if special == "shrine" and (
		_act_is(act_v, "pray") or _act_is(act_v, "inspect")
	):
		var sp3: Variant = _special_prompt(e, "shrine", tail)
		if _is_error(sp3):
			return sp3
		result.append_array(sp3)
		return result
	var ex_tail: Variant = _execute(e, tail)
	if _is_error(ex_tail):
		return ex_tail
	result.append_array(ex_tail)
	return result


func _is_shrine_destroyed(e) -> bool:
	var flags_v: Variant = e.s.get("flags", null)
	if typeof(flags_v) != TYPE_DICTIONARY:
		return false
	return _py_truthy((flags_v as Dictionary).get("shrine_destroyed", null))

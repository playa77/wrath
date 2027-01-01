# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/feats.py: complete feat-family router and
## passive/active interaction (FR-MAG; BR-37). Handler convention: each verb
## or internal entry point takes (engine, args Dictionary) and returns an
## Array of events or a single error record (Dictionary carrying __err__).
##
## Cross-director contracts (T20/T21/T24/T26):
## - combat calls e.call_director("feats", "options", {"member", "command":
##   "cmb.feat"}), "can_perform" {"member", "feat"}, "perform_combat"
##   {"member"} + assignment minus tactic, "counter_passive" {}, and
##   "put_field" {"feat", "family": "slow", "value": 15, "side": "allies",
##   "member"}; can_perform returns the feat row on success or an error
##   record (combat checks error records only on success), the others return
##   events/[] or error records.
## - trail.perform forwards its args dict unchanged to feats.perform.
## - feat 26/43 delegate to combat.aftermath {"kind": "avoided"/"fled"};
##   feat 54 with a truthy post delegates to engine.arrive(post row); feat 57
##   on site09 with a menace 75/76 delegates to scripts.climax {} (T24 lock)
##   else emits DLG-084. Error records propagate unchanged.
##
## Runtime-locked branches (implemented exactly, unreachable via shipped
## level-1 production verbs today): all feats outside the starter/learnable
## set {1,5,13,22,26,52,55} (matrix levels 8-15 / rites; advanced journey
## T27), feat 57 scripts.climax + DLG-084 and feat 58 site boon (T23/T24/T25),
## feat 54 recall/arrive, feat 44 revivification, multi-target sweep/vitriol
## bodies, field merge edges (dread stack, surge cancels slow), and the
## wave/higher-tier effect rows.
##
## Type safety: malformed args never raise GDScript runtime errors; member
## ids gate non-scalar types before Support.member's scan, lookups propagate
## error records, cross-type equality goes through _safe_eq, numeric
## comparisons gate numeric types, and computed list indices are checked
## before indexing. Python's bool == int quirk is not reproduced (engine
## equality convention). Python floor division uses PyCompat.py_floor_div.
class_name FeatsDirector
extends RefCounted

const DIRECTOR_NAME := "feats"

const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Engine equality convention: same-type pairs and numeric int/float pairs
## compare like Python; every other cross-type pair is False.
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python `value in list`, safe across Variant types.
static func _contains(list: Array, value: Variant) -> bool:
	for item in list:
		if _safe_eq(item, value):
			return true
	return false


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


## CPython str() for record messages (str(None) == "None").
static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if v else "False"
		_:
			return str(v)


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## CPython TypeError text for missing keyword-bound positional parameters.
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


## Python member lookup: reject non-scalar ids before Support.member's row
## scan so GDScript never raises a cross-type == error; null defaults to the
## first expedition member.
static func _member(e, mid: Variant, living: bool) -> Variant:
	var t := typeof(mid)
	if t != TYPE_NIL and t != TYPE_INT and t != TYPE_FLOAT:
		return Errors.domain("", "runtime_unknown_member")
	return Support.member(e, mid, living)


## Python numeric range test (`lo <= value <= hi`): non-numeric values are
## simply not in range (Python raises, caught as bad_args later; shipped
## args that pass feat lookup are ints).
static func _is_int_range(v: Variant, lo: int, hi: int) -> bool:
	if typeof(v) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	return v >= lo and v <= hi


## Python list.index for small constant lists; -1 when absent.
static func _list_index(list: Array, value: Variant) -> int:
	for i in list.size():
		if _safe_eq(list[i], value):
			return i
	return -1


## Python `fx[key]` scalar: returns numeric value or error record.
static func _fx_num(e, fx: Dictionary, key: String) -> Variant:
	if not fx.has(key):
		return _bad_args(e, "'%s'" % key)
	var v: Variant = fx[key]
	if typeof(v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'%s'" % key)
	return v


## Python `fx[key][index]`: returns numeric value or error record. Computed
## float offsets (from float feat ids) raise TypeError in Python before the
## draw; returning the bad_args record gives the same dispatch rollback.
static func _fx_value(e, fx: Dictionary, key: String, idx_v: Variant) -> Variant:
	if not fx.has(key):
		return _bad_args(e, "'%s'" % key)
	var arr_v: Variant = fx[key]
	if typeof(arr_v) != TYPE_ARRAY:
		return _bad_args(e, "'%s'" % key)
	if typeof(idx_v) != TYPE_INT:
		return _bad_args(e, "list indices must be integers or slices, not float")
	var arr: Array = arr_v
	if int(idx_v) < 0 or int(idx_v) >= arr.size():
		return _bad_args(e, "list index out of range")
	var val: Variant = arr[int(idx_v)]
	if typeof(val) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'%s'" % key)
	return val


## Port of can_perform(e, m, feat, phase=None): lookup, known (feats or
## rites) and non-vacant -> runtime_feat_is_not_known; domain mapping
## trail->field, encounter->combat and membership in everywhere/domain ->
## runtime_wrong_feat_domain; mp_cur >= mp -> runtime_insufficient_mp;
## Body.can_act(e, m, "feat") error record propagates; returns the feat row.
static func _can_perform(
	e, m: Dictionary, feat: Variant, phase: Variant = null
) -> Variant:
	var f_v: Variant = e.lookup("feats", feat)
	if _is_error(f_v):
		return f_v
	if typeof(f_v) != TYPE_DICTIONARY:
		return _bad_args(e, "feat row")
	var f: Dictionary = f_v
	var phase_v: Variant = phase
	if not _py_truthy(phase_v):
		phase_v = (e.s as Dictionary).get("phase", null)
	var domain: Variant = phase_v
	if _safe_eq(phase_v, "trail"):
		domain = "field"
	elif _safe_eq(phase_v, "encounter"):
		domain = "combat"
	var known := false
	var feats_v: Variant = m.get("feats", null)
	if typeof(feats_v) == TYPE_ARRAY and _contains(feats_v as Array, feat):
		known = true
	if not known:
		var rites_v: Variant = m.get("rites", [])
		if typeof(rites_v) == TYPE_ARRAY and _contains(rites_v as Array, feat):
			known = true
	var err: Dictionary = Support.require(
		not _py_truthy(f.get("vacant", null)) and known,
		"runtime_feat_is_not_known",
	)
	if not err.is_empty():
		return err
	err = Support.require(
		_contains(["everywhere", domain], f.get("domain", null)),
		"runtime_wrong_feat_domain",
	)
	if not err.is_empty():
		return err
	var mp_cur_v: Variant = m.get("mp_cur", null)
	var mp_v: Variant = f.get("mp", null)
	if typeof(mp_cur_v) not in [TYPE_INT, TYPE_FLOAT] or typeof(mp_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'mp'")
	err = Support.require(mp_cur_v >= mp_v, "runtime_insufficient_mp")
	if not err.is_empty():
		return err
	var act_err: Dictionary = Body.can_act(e, m, "feat")
	if not act_err.is_empty():
		return act_err
	return f


## Public handler for combat listing/assignment checks: reads member and feat
## (optional phase) and returns the feat row Dictionary or an error record.
func can_perform(e, args: Dictionary = {}) -> Variant:
	var m_v: Variant = _member(e, args.get("member", null), true)
	if _is_error(m_v):
		return m_v
	return _can_perform(e, m_v, args.get("feat", null), args.get("phase", null))


## Port of put_field(e, feat, family, value, side="allies", member=None):
## merge into the first matching family/side/member field (dread adds value;
## otherwise feat replaced and value maxed), else append a new row in
## feat,family,value,side,member key order; a surge removes slow fields on
## the same side. Returns {} on success or an error record.
static func _put_field(
	e, feat: Variant, family: Variant, value: Variant,
	side: Variant = "allies", member: Variant = null
) -> Dictionary:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var fields_v: Variant = (c_v as Dictionary).get("fields", null)
	if typeof(fields_v) != TYPE_ARRAY:
		return _bad_args(e, "fields")
	var fields: Array = fields_v
	var existing: Dictionary = {}
	var found := false
	for f_v in fields:
		if typeof(f_v) != TYPE_DICTIONARY:
			return _bad_args(e, "field row")
		var f_row: Dictionary = f_v
		if not (
			_safe_eq(f_row.get("family", null), family)
			and _safe_eq(f_row.get("side", null), side)
			and _safe_eq(f_row.get("member", null), member)
		):
			continue
		existing = f_row
		found = true
		break
	if _safe_eq(family, "dread") and found:
		var old_v: Variant = existing.get("value", null)
		if typeof(old_v) not in [TYPE_INT, TYPE_FLOAT] or typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "unsupported operand type(s) for +=")
		existing["value"] = old_v + value
	elif found:
		var old_v2: Variant = existing.get("value", null)
		if typeof(old_v2) not in [TYPE_INT, TYPE_FLOAT] or typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "comparison")
		# Python max(existing, value) keeps the first operand on ties.
		var max_v: Variant = old_v2 if old_v2 >= value else value
		existing["feat"] = feat
		existing["value"] = max_v
	else:
		fields.append({
			"feat": feat,
			"family": family,
			"value": value,
			"side": side,
			"member": member,
		})
	if _safe_eq(family, "surge"):
		var kept: Array = []
		for f_v2 in fields:
			if typeof(f_v2) == TYPE_DICTIONARY:
				var r2: Dictionary = f_v2
				if (
					_safe_eq(r2.get("family", null), "slow")
					and _safe_eq(r2.get("side", null), side)
				):
					continue
			kept.append(f_v2)
		fields.clear()
		for item in kept:
			fields.append(item)
	return {}


## Public handler for combat foe casts: reads feat/family/value/side/member.
func put_field(e, args: Dictionary = {}) -> Variant:
	var missing: Array = []
	for key in ["feat", "family", "value"]:
		if not args.has(key):
			missing.append(key)
	if not missing.is_empty():
		return _missing_args(e, "put_field", missing)
	var r: Dictionary = _put_field(
		e,
		args.get("feat", null),
		args.get("family", null),
		args.get("value", null),
		args.get("side", "allies"),
		args.get("member", null),
	)
	if _is_error(r):
		return r
	return []


## Port of options(e, m, command): filter known feats+rites whose domain is
## everywhere or the phase's mapped domain (trail->field, encounter->combat),
## require at least one offering, and build MENU perform_feats ctx member with
## key str(i+1), label "name (mp MP)", verb command, and args {feat_id} for
## cmb.feat else {member, feat}.
static func _options(e, m: Dictionary, command: Variant) -> Variant:
	var phase_v: Variant = (e.s as Dictionary).get("phase", null)
	var domain: Variant = phase_v
	if _safe_eq(phase_v, "trail"):
		domain = "field"
	elif _safe_eq(phase_v, "encounter"):
		domain = "combat"
	var names: Array = []
	var feats_v: Variant = m.get("feats", null)
	if typeof(feats_v) != TYPE_ARRAY:
		return _bad_args(e, "'feats'")
	names.append_array(feats_v as Array)
	var rites_v: Variant = m.get("rites", [])
	if typeof(rites_v) != TYPE_ARRAY:
		return _bad_args(e, "'rites'")
	names.append_array(rites_v as Array)
	var offered: Array = []
	for n in names:
		var row_v: Variant = e.lookup("feats", n)
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "feat row")
		var row: Dictionary = row_v
		if not _contains(["everywhere", domain], row.get("domain", null)):
			continue
		offered.append(row)
	var err: Dictionary = Support.require(
		not offered.is_empty(), e.text("no_feats")
	)
	if not err.is_empty():
		return err
	var slots: Array = []
	for i in offered.size():
		var f: Dictionary = offered[i]
		var label: String = "%s (%s MP)" % [
			_py_str(f.get("name", null)), _py_str(f.get("mp", null))
		]
		var slot_args: Dictionary
		if _safe_eq(command, "cmb.feat"):
			slot_args = {"feat_id": f.get("id", null)}
		else:
			slot_args = {"member": m.get("id", null), "feat": f.get("id", null)}
		slots.append({
			"key": str(i + 1),
			"label": label,
			"verb": command,
			"args": slot_args,
		})
	return [Events.menu("perform_feats", {"member": m.get("id", null)}, slots)]


## Public handler for combat feat tactic listing: reads member and command.
func options(e, args: Dictionary = {}) -> Variant:
	var m_v: Variant = _member(e, args.get("member", null), true)
	if _is_error(m_v):
		return m_v
	return _options(e, m_v, args.get("command", null))


## Port of perform(e, member=None, feat=None, feat_id=None, target=None,
## target_member=None, target_rank=None, **a): resolve living member; feat
## else feat_id; None ident -> options (trail.perform in trail/site else
## post.use_feat); can_perform; feat 54 without post -> recall menu; deduct
## mp/spent_mp; feat 1-4 suture heal; 44 revivify dead; 58 party boon; 54
## arrive(post); require combat; compute living foes and rank target set;
## dispatch the full effect table; default STATE performed ident.
func perform(e, args: Dictionary = {}) -> Variant:
	var m_v: Variant = _member(e, args.get("member", null), true)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var feat_v: Variant = args.get("feat", null)
	var ident: Variant = (
		feat_v if feat_v != null else args.get("feat_id", null)
	)
	if ident == null:
		var phase_v0: Variant = (e.s as Dictionary).get("phase", null)
		var command: Variant = (
			"trail.perform" if _contains(["trail", "site"], phase_v0)
			else "post.use_feat"
		)
		return _options(e, m, command)
	var f_v: Variant = _can_perform(e, m, ident, null)
	if _is_error(f_v):
		return f_v
	if typeof(f_v) != TYPE_DICTIONARY:
		return _bad_args(e, "feat row")
	var f: Dictionary = f_v
	var fx_v: Variant = (e.rules as Dictionary).get("feat_fx", null)
	if typeof(fx_v) != TYPE_DICTIONARY:
		return _bad_args(e, "feat_fx")
	var fx: Dictionary = fx_v
	var target_id: Variant = args.get("target_member", null)
	if not _py_truthy(target_id):
		target_id = args.get("target", null)
	if not _py_truthy(target_id):
		target_id = m["id"]
	if _safe_eq(ident, 54) and not _py_truthy(args.get("post", null)):
		var posts_v: Variant = (e.data as Dictionary).get("posts", null)
		if typeof(posts_v) != TYPE_ARRAY:
			return _bad_args(e, "posts")
		var recall_verb: Variant = (
			"trail.perform"
			if _contains(["site", "trail"], (e.s as Dictionary).get("phase", null))
			else "post.use_feat"
		)
		var recall_slots: Array = []
		for p_v in (posts_v as Array):
			if typeof(p_v) != TYPE_DICTIONARY:
				return _bad_args(e, "post row")
			var p: Dictionary = p_v
			recall_slots.append({
				"key": _py_str(p.get("id", null)),
				"label": p.get("name", null),
				"verb": recall_verb,
				"args": {
					"member": m["id"],
					"feat": 54,
					"post": p.get("id", null),
				},
			})
		return [Events.menu("recall", {"member": m["id"]}, recall_slots)]
	var mp_cur_v: Variant = m.get("mp_cur", null)
	var mp_v: Variant = f.get("mp", null)
	if typeof(mp_cur_v) not in [TYPE_INT, TYPE_FLOAT] or typeof(mp_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'mp'")
	m["mp_cur"] = mp_cur_v - mp_v
	m["spent_mp"] = true
	if _contains([1, 2, 3, 4], ident):
		var t_v: Variant = _member(e, target_id, true)
		if _is_error(t_v):
			return t_v
		var t: Dictionary = t_v
		var suture_v: Variant = _fx_value(e, fx, "suture", ident - 1)
		if _is_error(suture_v):
			return suture_v
		Body.heal(
			e, t, int(e.rng.dice(1, int(suture_v))), int(ident)
		)
		return [Events.state({"healed": t["id"]})]
	if _safe_eq(ident, 44):
		var t_v2: Variant = _member(e, target_id, false)
		if _is_error(t_v2):
			return t_v2
		var t2: Dictionary = t_v2
		var err: Dictionary = Support.require(
			_safe_eq(t2.get("vital", null), "dead"),
			"runtime_target_is_alive",
		)
		if not err.is_empty():
			return err
		var revive_pct_v: Variant = _fx_num(e, fx, "revive_pct")
		if _is_error(revive_pct_v):
			return revive_pct_v
		if e.rng.chance(int(revive_pct_v)):
			var attrs_v: Variant = t2.get("attrs", null)
			if typeof(attrs_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'attrs'")
			var attrs: Dictionary = attrs_v
			var con_v: Variant = attrs.get("con", null)
			if typeof(con_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'con'")
			attrs["con"] = maxi(1, int(con_v) - int(e.rng.dice(1, 2)))
			t2["body"] = Body.fresh(e)
			t2["vital"] = "okay"
			var hp_max_v: Variant = t2.get("hp_max", null)
			if typeof(hp_max_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'hp_max'")
			t2["hp_cur"] = maxi(1, PyCompat.py_floor_div(int(hp_max_v), 2))
		return [Events.state({
			"revivification": not _safe_eq(t2.get("vital", null), "dead")
		})]
	if _safe_eq(ident, 58):
		for t_v3 in Support.party(e, true):
			var t3: Dictionary = t_v3
			var hp_max_v2: Variant = t3.get("hp_max", null)
			if typeof(hp_max_v2) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'hp_max'")
			Body.heal(e, t3, int(hp_max_v2), 2)
		return [Events.state({"boon": true})]
	if _safe_eq(ident, 54):
		var post_v: Variant = e.lookup("posts", args.get("post", null))
		if _is_error(post_v):
			return post_v
		if typeof(post_v) != TYPE_DICTIONARY:
			return _bad_args(e, "post row")
		return e.arrive(post_v)
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if c_v == null:
		return Support.require(false, "runtime_no_combat_targets")
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	var c_foes_v: Variant = c.get("foes", null)
	if typeof(c_foes_v) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var foes: Array = []
	for foe_v in (c_foes_v as Array):
		if typeof(foe_v) != TYPE_DICTIONARY:
			return _bad_args(e, "foe row")
		var foe_row0: Dictionary = foe_v
		if not _safe_eq(foe_row0.get("vital", null), "dead"):
			foes.append(foe_row0)
	var rank_v: Variant = args.get("target_rank", null)
	if not _py_truthy(rank_v):
		rank_v = 1
	var target_foes: Array = []
	for foe_v2 in foes:
		if _safe_eq((foe_v2 as Dictionary).get("rank", null), rank_v):
			target_foes.append(foe_v2)
	if target_foes.is_empty() and not foes.is_empty():
		target_foes.append(foes[0])
	if _contains([5, 6, 7, 8, 9, 10, 11, 12, 33, 34, 35, 36, 37, 38, 39, 40], ident):
		var family: String
		if ident <= 8:
			family = "lancet"
		elif ident <= 12:
			family = "sweep"
		elif ident <= 36:
			family = "assault"
		else:
			family = "vitriol"
		var start := 0
		match family:
			"lancet":
				start = 5
			"sweep":
				start = 9
			"assault":
				start = 33
			"vitriol":
				start = 37
		var iter_foes: Array = foes if family == "sweep" else target_foes
		var armor_cfg: Dictionary = {}
		if family == "sweep":
			var armor_cfg_v: Variant = (e.rules as Dictionary).get("armor", null)
			if typeof(armor_cfg_v) != TYPE_DICTIONARY:
				return _bad_args(e, "armor")
			armor_cfg = armor_cfg_v
		for foe_v3 in iter_foes:
			var foe_row: Dictionary = foe_v3
			var sides_v: Variant = _fx_value(
				e, fx, family, ident - start
			)
			if _is_error(sides_v):
				return sides_v
			var damage: int = int(e.rng.dice(1, int(sides_v)))
			var armor := 0
			if family == "sweep":
				var key: String = _py_str(foe_row.get("menace_id", null))
				var av: Variant = armor_cfg.get(key, 0)
				if typeof(av) in [TYPE_INT, TYPE_FLOAT]:
					armor = int(av)
				else:
					return _bad_args(e, "armor value")
			var area: Variant = null
			if family == "lancet" or family == "vitriol":
				area = Body.roll_area(e, "feat")
			Body.apply_damage(
				e, foe_row, maxi(1, damage - armor), area
			)
	elif _contains([13, 14, 15], ident):
		var acc_v: Variant = _fx_value(e, fx, "loads_acc", ident - 13)
		if _is_error(acc_v):
			return acc_v
		var owner: Variant = null if _safe_eq(ident, 14) else m["id"]
		var pf_err: Dictionary = _put_field(
			e, ident, "loads_acc", acc_v, "allies", owner
		)
		if _is_error(pf_err):
			return pf_err
		var val_v: Variant = _fx_value(e, fx, "loads_value", ident - 13)
		if _is_error(val_v):
			return val_v
		pf_err = _put_field(
			e, ident, "loads_value", val_v, "allies", owner
		)
		if _is_error(pf_err):
			return pf_err
	elif _contains([16, 17], ident):
		var tm_v: Variant = _fx_num(e, fx, "trance_marksman")
		if _is_error(tm_v):
			return tm_v
		var owner2: Variant = m["id"] if _safe_eq(ident, 16) else null
		var pf_err2: Dictionary = _put_field(
			e, ident, "marksman", tm_v, "allies", owner2
		)
		if _is_error(pf_err2):
			return pf_err2
	elif _is_int_range(ident, 18, 21):
		var surge_v: Variant = _fx_value(e, fx, "surge", ident - 18)
		if _is_error(surge_v):
			return surge_v
		var pf_err3: Dictionary = _put_field(
			e, ident, "surge", surge_v, "allies", null
		)
		if _is_error(pf_err3):
			return pf_err3
	elif _is_int_range(ident, 22, 25):
		var hard_v: Variant = _fx_value(e, fx, "hardening", ident - 22)
		if _is_error(hard_v):
			return hard_v
		var pf_err4: Dictionary = _put_field(
			e, ident, "hardening", hard_v, "allies", null
		)
		if _is_error(pf_err4):
			return pf_err4
	elif _safe_eq(ident, 26):
		return e.call_director("combat", "aftermath", {"kind": "avoided"})
	elif _safe_eq(ident, 27):
		var sleep_pct_v: Variant = _fx_num(e, fx, "sleep_pct")
		if _is_error(sleep_pct_v):
			return sleep_pct_v
		for foe_v4 in target_foes:
			var foe_row2: Dictionary = foe_v4
			if (
				not _safe_eq(foe_row2.get("vital", null), "sleeping")
				and e.rng.chance(int(sleep_pct_v))
			):
				foe_row2["vital"] = "sleeping"
				foe_row2["sleep_rounds"] = int(e.rng.dice(1, 4))
	elif _safe_eq(ident, 28):
		var pf_err5: Dictionary = _put_field(
			e, ident, "dread", 1, "foes", null
		)
		if _is_error(pf_err5):
			return pf_err5
	elif _is_int_range(ident, 29, 32):
		var conf_v: Variant = _fx_value(e, fx, "confusion", ident - 29)
		if _is_error(conf_v):
			return conf_v
		var pf_err6: Dictionary = _put_field(
			e, ident, "confusion", conf_v, "foes", null
		)
		if _is_error(pf_err6):
			return pf_err6
	elif _contains([41, 42, 45], ident):
		var en_idx: int = _list_index([41, 42, 45], ident)
		if en_idx < 0:
			return _bad_args(e, "%s is not in list" % _py_str(ident))
		var en_v: Variant = _fx_value(e, fx, "enervation", en_idx)
		if _is_error(en_v):
			return en_v
		var pf_err7: Dictionary = _put_field(
			e, ident, "enervation", en_v, "foes", null
		)
		if _is_error(pf_err7):
			return pf_err7
	elif _contains([46, 47, 50], ident):
		var par_idx: int = _list_index([46, 47, 50], ident)
		if par_idx < 0:
			return _bad_args(e, "%s is not in list" % _py_str(ident))
		var par_v: Variant = _fx_value(e, fx, "paralysis", par_idx)
		if _is_error(par_v):
			return par_v
		var pf_err8: Dictionary = _put_field(
			e, ident, "paralysis", par_v, "foes", null
		)
		if _is_error(pf_err8):
			return pf_err8
	elif _safe_eq(ident, 43):
		return e.call_director("combat", "aftermath", {"kind": "fled"})
	elif _safe_eq(ident, 48):
		var exp_v: Variant = (e.s as Dictionary).get("expedition", null)
		if typeof(exp_v) != TYPE_DICTIONARY:
			return _bad_args(e, "expedition")
		var aid: Variant = (exp_v as Dictionary).get("automaton", null)
		if aid == null:
			return Support.require(false, "runtime_designate_an_automaton_first")
		var automata_v: Variant = (e.s as Dictionary).get("automata", null)
		if typeof(automata_v) != TYPE_ARRAY:
			return _bad_args(e, "automata")
		var template: Dictionary = {}
		var found_auto := false
		for a_v in (automata_v as Array):
			if typeof(a_v) != TYPE_DICTIONARY:
				continue
			var a_row: Dictionary = a_v
			if _safe_eq(a_row.get("id", null), aid):
				template = a_row
				found_auto = true
				break
		if not found_auto:
			return _bad_args(e, "automaton template")
		var auto_v: Variant = Support.thaw(template)
		if typeof(auto_v) != TYPE_DICTIONARY:
			return _bad_args(e, "automaton")
		var auto: Dictionary = auto_v
		var hp_v: Variant = auto.get("hp", null)
		if typeof(hp_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "'hp'")
		auto["hp_cur"] = hp_v
		auto["hp_max"] = hp_v
		auto["vital"] = "okay"
		auto["body"] = Body.fresh(e)
		auto["ref"] = "automaton"
		auto["acts_first"] = _safe_eq(aid, 30)
		var allies_v: Variant = c.get("allies", null)
		if typeof(allies_v) != TYPE_ARRAY:
			return _bad_args(e, "'allies'")
		var has_ally := false
		for a_v2 in (allies_v as Array):
			if (
				typeof(a_v2) == TYPE_DICTIONARY
				and _safe_eq((a_v2 as Dictionary).get("id", null), aid)
			):
				has_ally = true
				break
		if not has_ally:
			(allies_v as Array).append(auto)
	elif _safe_eq(ident, 49):
		var counter_flee_v: Variant = _fx_num(e, fx, "counter_flee")
		if _is_error(counter_flee_v):
			return counter_flee_v
		for foe_v5 in foes:
			var foe_row3: Dictionary = foe_v5
			var row_v: Variant = e.lookup(
				"menaces", foe_row3.get("menace_id", null)
			)
			if _is_error(row_v):
				return row_v
			if typeof(row_v) != TYPE_DICTIONARY:
				return _bad_args(e, "menace row")
			var row: Dictionary = row_v
			var flags_v: Variant = row.get("flags", [])
			if typeof(flags_v) != TYPE_ARRAY:
				return _bad_args(e, "'flags'")
			if _contains(flags_v as Array, "M"):
				foe_row3["vital"] = "dead"
				foe_row3["hp_cur"] = 0
				foe_row3["banished"] = e.rng.chance(int(counter_flee_v))
	elif _safe_eq(ident, 51):
		for t_v4 in Support.party(e, false):
			var t4: Dictionary = t_v4
			if _safe_eq(t4.get("vital", null), "sleeping"):
				t4["vital"] = "okay"
	elif _safe_eq(ident, 52):
		var wrong_v: Variant = _fx_num(e, fx, "assessment_wrong")
		if _is_error(wrong_v):
			return wrong_v
		var tier_order_v: Variant = (e.rules as Dictionary).get("tier_order", null)
		if typeof(tier_order_v) != TYPE_ARRAY:
			return _bad_args(e, "tier_order")
		var tier_order: Array = tier_order_v
		var result: Array = []
		for foe_v6 in foes:
			var foe_row4: Dictionary = foe_v6
			var row_v2: Variant = e.lookup(
				"menaces", foe_row4.get("menace_id", null)
			)
			if _is_error(row_v2):
				return row_v2
			if typeof(row_v2) != TYPE_DICTIONARY:
				return _bad_args(e, "menace row")
			var row2: Dictionary = row_v2
			var tier_v: Variant = row2.get("tier", null)
			var tier: int = _list_index(tier_order, tier_v)
			if tier < 0:
				return _bad_args(e, "%s is not in list" % _py_str(tier_v))
			if e.rng.chance(int(wrong_v)):
				var adj_v: Variant = e.rng.pick([-1, 1])
				if typeof(adj_v) not in [TYPE_INT, TYPE_FLOAT]:
					return _bad_args(e, "assessment adjustment")
				tier = maxi(
					0, mini(tier_order.size() - 1, tier + int(adj_v))
				)
			var hp_cur_v: Variant = foe_row4.get("hp_cur", null)
			if typeof(hp_cur_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'hp_cur'")
			result.append({
				"id": foe_row4.get("id", null),
				"tier": tier_order[tier],
				"hp_band": PyCompat.py_floor_div(int(hp_cur_v), 10) * 10,
			})
		return [Events.state({"assessment": result})]
	elif _contains([55, 56], ident):
		var pug_index: Variant = ident - 55
		for pair_v in [
			["pugilist_acc", "pugilist_acc"],
			["pugilist_damage", "pugilist_damage"],
			["pugilist_defense", "pugilist_defense"],
		]:
			var pair: Array = pair_v
			var family_name: String = pair[0]
			var fx_key: String = pair[1]
			var pug_v: Variant = _fx_value(e, fx, fx_key, pug_index)
			if _is_error(pug_v):
				return pug_v
			var pf_err9: Dictionary = _put_field(
				e, ident, family_name, pug_v, "allies", m["id"]
			)
			if _is_error(pf_err9):
				return pf_err9
	elif _safe_eq(ident, 57):
		var world_v: Variant = (e.s as Dictionary).get("world", null)
		var map_id: Variant = null
		if typeof(world_v) == TYPE_DICTIONARY:
			map_id = (world_v as Dictionary).get("map_id", null)
		var is_site09: bool = _safe_eq(map_id, "site09")
		var has_voss := false
		if is_site09:
			var all_foes_v: Variant = c.get("foes", null)
			if typeof(all_foes_v) != TYPE_ARRAY:
				return _bad_args(e, "'foes'")
			for foe_v7 in (all_foes_v as Array):
				if typeof(foe_v7) == TYPE_DICTIONARY:
					if _contains(
						[75, 76],
						(foe_v7 as Dictionary).get("menace_id", null),
					):
						has_voss = true
						break
		if is_site09 and has_voss:
			return e.call_director("scripts", "climax", {})
		return Support.emit("DLG-084")
	return [Events.state({"performed": ident})]


## Port of perform_combat(e, **a): same behavior as perform.
func perform_combat(e, args: Dictionary = {}) -> Variant:
	return perform(e, args)


## Port of counter_passive(e): scan combat fields in order, looking up each
## field's feat (error records propagate) and remove the first passive allies
## field (the first condition match) in place; returns [].
func counter_passive(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var fields_v: Variant = (c_v as Dictionary).get("fields", null)
	if typeof(fields_v) != TYPE_ARRAY:
		return _bad_args(e, "fields")
	var fields: Array = fields_v
	var passive_index := -1
	for i in fields.size():
		var f_v: Variant = fields[i]
		if typeof(f_v) != TYPE_DICTIONARY:
			return _bad_args(e, "field row")
		var f: Dictionary = f_v
		var row_v: Variant = e.lookup("feats", f.get("feat", null))
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "feat row")
		var row: Dictionary = row_v
		if (
			_safe_eq(row.get("class", null), "passive")
			and _safe_eq(f.get("side", null), "allies")
		):
			passive_index = i
			break
	if passive_index >= 0:
		fields.remove_at(passive_index)
	return []

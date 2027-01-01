# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/combat.py: tactics, ranks, ballistics and round
## resolution (FR-CMB; §8.6). Handler convention: each verb/internal method
## takes (engine, args Dictionary) and returns an Array of events or a single
## error record (Dictionary carrying __err__); player_attack/foe_attack take
## their Python positional shapes (e, m/foe, assignment), treasure takes
## (e, tier) and also accepts a {"tier": ...} args Dictionary through the
## engine's call_director bridge.
##
## Cross-director delegation contracts (T22/T24/T26):
## - feats: e.call_director("feats", "options", {"member": id, "command":
##   "cmb.feat"}), "can_perform" {"member": id, "feat": feat_id},
##   "perform_combat" (assignment minus tactic + member), "counter_passive"
##   {}, "put_field" {"feat", "family":"slow", "value":15, "side":"allies",
##   "member": target_id}. Results are returned/ignored and error records
##   propagate; until T22 lands every call yields runtime_module_not_ported.
## - tribunal: aftermath defeat delegates e.call_director("tribunal", "judge",
##   {}) (T26 lock).
## - scripts: aftermath victory with non-empty on_win delegates
##   e.call_director("scripts", "execute", {"actions": on_win}) (T24 lock);
##   empty on_win calls e.call_director("quests", "update_score", {}).
## - encounters: run_round calls e.call_director("encounters",
##   "morale_check", {}); encounters calls back into start/aftermath/
##   foes_free_attacks with {"kind": ...} args.
##
## The engine regs dictionary is populated by build_engine from
## ContentLoad.load_all and keyed by relative path
## (world/encounters_tables.json matches Python regs).
## The raw parsed documents carry Godot JSON floats, so treasure coerces the
## tier dollars/chance/value bounds to int.
##
## Runtime-locked branches (implemented exactly, unreachable through shipped
## production verbs today): site origin_map death-set recording (T23);
## non-empty on_win execution (T24); tribunal defeat (T26); feat tactic
## assignment/perform_combat (T22); foe cast branches after counter_passive
## (T22); wrestle combat sets (sites T23). Type safety: malformed args and
## state lookups never raise GDScript runtime errors; cross-type equality goes
## through _safe_eq and lookups propagate error records.
class_name CombatDirector
extends RefCounted

const DIRECTOR_NAME := "combat"

const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const OutfitterDirector := preload("res://sim/directors/outfitter.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")

const MELEE_TACTICS := ["thrust", "attack", "slash"]
const FALLBACK := {"slash": "attack", "attack": "thrust", "aim": "thrust"}
const TREASURE_FAMILIES := ["weapon", "shield", "armor", "fire"]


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


## Python truthiness for optional Variant fields.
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


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## Python member lookup: reject non-scalar ids before Support.member's row
## scan so GDScript never raises a cross-type == error. null defaults to the
## first expedition member (Support.member's own default).
static func _member(e, mid: Variant, living: bool) -> Variant:
	var t := typeof(mid)
	if t != TYPE_NIL and t != TYPE_INT and t != TYPE_FLOAT:
		return Errors.domain("", "runtime_unknown_member")
	return Support.member(e, mid, living)


## Python list.index for rules.ranks; -1 when absent (unreachable with valid
## rank assignments, guarded so malformed save state cannot crash).
static func _rank_index(ranks_cfg: Array, rank_name: Variant) -> int:
	for i in ranks_cfg.size():
		if _safe_eq(ranks_cfg[i], rank_name):
			return i
	return -1


static func _living_foes(foes: Array) -> Array:
	var out: Array = []
	for f_v in foes:
		if typeof(f_v) != TYPE_DICTIONARY:
			continue
		if not _safe_eq((f_v as Dictionary).get("vital", null), "dead"):
			out.append(f_v)
	return out


## Port of start(e): set phase combat, sleep the living party when
## sleep_start is armed (dice(1,4) rounds each), and open the tactic menu for
## the first living member.
func start(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	if not c.has("sleep_start"):
		return _bad_args(e, "'sleep_start'")
	e.s["phase"] = "combat"
	if _py_truthy(c["sleep_start"]):
		for m_v in Support.party(e, true):
			var m: Dictionary = m_v
			m["vital"] = "sleeping"
			m["sleep_rounds"] = int(e.rng.dice(1, 4))
		c["sleep_start"] = false
	var living: Array = Support.party(e, true)
	if living.is_empty():
		return _bad_args(e, "list index out of range")
	var first_v: Variant = living[0]
	if typeof(first_v) != TYPE_DICTIONARY:
		return _bad_args(e, "list index out of range")
	return [
		Events.menu(
			"tactic", {"member": (first_v as Dictionary)["id"]}, []
		)
	]


## Port of assign(e, member=None, **a): the dispatched verb names the tactic;
## validates member/expedition/action/redo gate, rank, feat/fire branches,
## tactic min_skill fallback chain, target rank and reach rules, stores
## dict(tactic=tactic, **a) (member excluded, rank/feat_id preserved), then
## returns STATE assigned + tactic/round_ready menu.
func assign(e, args: Dictionary = {}) -> Variant:
	var current: String = str(e.current_verb)
	var parts: PackedStringArray = current.split(".")
	var tactic: Variant = parts[parts.size() - 1] if parts.size() > 0 else ""
	var m_v: Variant = _member(e, args.get("member", null), true)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var exp_v: Variant = (e.s as Dictionary).get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return _bad_args(e, "expedition")
	var members_v: Variant = (exp_v as Dictionary).get("members", null)
	if typeof(members_v) != TYPE_ARRAY:
		return _bad_args(e, "members")
	var err: Dictionary = Support.require(
		_contains(members_v as Array, m["id"]), "runtime_not_in_expedition"
	)
	if not err.is_empty():
		return err
	var act_err: Variant = Body.can_act(e, m, tactic)
	if typeof(act_err) == TYPE_DICTIONARY and not (act_err as Dictionary).is_empty():
		return act_err
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	if not c.has("redo_open"):
		return _bad_args(e, "'redo_open'")
	err = Support.require(
		not _py_truthy(c["redo_open"]), "runtime_use_return_to_execute_or_redo"
	)
	if not err.is_empty():
		return err
	# Python binds member to its own parameter; **a holds every other key in
	# insertion order (dispatch appends actor-column member last, then binding
	# removes it).
	var extra: Dictionary = {}
	for k in args:
		if typeof(k) == TYPE_STRING and k == "member":
			continue
		extra[k] = args[k]
	if tactic == "rank":
		var rank_v: Variant = extra.get("rank", null)
		var ranks_cfg_v: Variant = (e.rules as Dictionary).get("ranks", null)
		var rank_ok: bool = (
			typeof(ranks_cfg_v) == TYPE_ARRAY
			and _contains(ranks_cfg_v as Array, rank_v)
		)
		err = Support.require(rank_ok, "runtime_invalid_rank")
		if not err.is_empty():
			return err
		var ranks_v: Variant = (exp_v as Dictionary).get("ranks", null)
		if typeof(ranks_v) != TYPE_DICTIONARY:
			return _bad_args(e, "ranks")
		(ranks_v as Dictionary)[m["id"]] = rank_v
		tactic = "parry"
	if _safe_eq(tactic, "feat") and typeof(extra.get("feat_id", null)) == TYPE_NIL:
		return e.call_director(
			"feats", "options", {"member": m["id"], "command": "cmb.feat"}
		)
	if _safe_eq(tactic, "feat"):
		if not c.has("wrestle"):
			return _bad_args(e, "'wrestle'")
		err = Support.require(
			not _py_truthy(c["wrestle"]),
			"runtime_no_feats_in_the_wrestling_pit",
		)
		if not err.is_empty():
			return err
		var cp: Variant = e.call_director(
			"feats", "can_perform",
			{"member": m["id"], "feat": extra.get("feat_id", null)},
		)
		if _is_error(cp):
			return cp
		extra["feat"] = extra.get("feat_id", null)
	elif _safe_eq(tactic, "fire"):
		if not c.has("wrestle"):
			return _bad_args(e, "'wrestle'")
		err = Support.require(
			not _py_truthy(c["wrestle"]), "runtime_bare_hands_only"
		)
		if not err.is_empty():
			return err
		var usable_fire := false
		var in_use_v: Variant = m.get("in_use", null)
		if typeof(in_use_v) == TYPE_DICTIONARY:
			var in_use: Dictionary = in_use_v
			if in_use.has("fire"):
				usable_fire = OutfitterDirector.usable(
					e, m, in_use["fire"]
				)
		err = Support.require(
			usable_fire, "runtime_no_usable_fire_piece"
		)
		if not err.is_empty():
			return err
	elif (
		_safe_eq(tactic, "lunge")
		and not _safe_eq(m.get("profession", null), "white_hunter")
	):
		tactic = "thrust"
		extra["target_rank"] = 1
	var tactics_v: Variant = (e.rules as Dictionary).get("tactics", null)
	if (
		typeof(tactics_v) == TYPE_DICTIONARY
		and typeof(tactic) == TYPE_STRING
		and (tactics_v as Dictionary).has(tactic)
	):
		var tactics: Dictionary = tactics_v
		var spec_v: Variant = tactics[tactic]
		if typeof(spec_v) != TYPE_DICTIONARY:
			return _bad_args(e, "tactic spec")
		var spec: Dictionary = spec_v
		var skills_v: Variant = m.get("skills", null)
		var guard := 0
		while true:
			guard += 1
			if guard > 8:
				return _bad_args(e, "tactic fallback loop")
			if typeof(skills_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'skills'")
			var attack_v: Variant = (skills_v as Dictionary).get("attack", null)
			if typeof(attack_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'attack'")
			var min_v: Variant = spec.get("min_skill", 0)
			if typeof(min_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'min_skill'")
			if float(attack_v) >= float(min_v):
				break
			if typeof(tactic) != TYPE_STRING or not FALLBACK.has(tactic):
				return _bad_args(e, "'%s'" % _py_str(tactic))
			tactic = str(FALLBACK[tactic])
			if not tactics.has(tactic):
				return _bad_args(e, "'%s'" % tactic)
			spec_v = tactics[tactic]
			if typeof(spec_v) != TYPE_DICTIONARY:
				return _bad_args(e, "tactic spec")
			spec = spec_v
	var rank_arg: Variant = extra.get("target_rank", 1)
	var valid_rank: bool = (
		typeof(rank_arg) == TYPE_INT and int(rank_arg) >= 1
	)
	err = Support.require(valid_rank, "runtime_invalid_target_rank")
	if not err.is_empty():
		return err
	if _safe_eq(tactic, "lunge"):
		err = Support.require(
			int(rank_arg) <= 2, "runtime_lunge_reaches_only_rank_two"
		)
		if not err.is_empty():
			return err
	if (
		typeof(tactic) == TYPE_STRING
		and MELEE_TACTICS.has(tactic)
		and not _safe_eq(m.get("profession", null), "cat_burglar")
	):
		err = Support.require(
			int(rank_arg) == 1, "runtime_melee_cannot_reach_that_rank"
		)
		if not err.is_empty():
			return err
	if extra.has("tactic"):
		return _bad_args(
			e, "dict() got multiple values for keyword argument 'tactic'"
		)
	var entry: Dictionary = {"tactic": tactic}
	for k in extra:
		entry[k] = extra[k]
	var assign_v: Variant = c.get("assign", null)
	if typeof(assign_v) != TYPE_DICTIONARY:
		return _bad_args(e, "assign")
	(assign_v as Dictionary)[m["id"]] = entry
	var active: Array = Support.party(e, true)
	var all_assigned := true
	for row_v in active:
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		if not (assign_v as Dictionary).has((row_v as Dictionary)["id"]):
			all_assigned = false
			break
	c["redo_open"] = all_assigned
	var next_member: Variant = m["id"]
	for row_v in active:
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		if not (assign_v as Dictionary).has(row["id"]):
			next_member = row["id"]
			break
	var slots: Array = []
	if all_assigned:
		slots = [
			{
				"key": "D",
				"label": e.text("runtime_redo"),
				"verb": "cmb.redo",
				"args": {},
			},
			{
				"key": "ENTER",
				"label": e.text("runtime_execute_round"),
				"verb": "menu.return",
				"args": {},
			},
		]
	return [
		Events.state({"assigned": m["id"], "tactic": tactic}),
		Events.menu(
			"round_ready" if all_assigned else "tactic",
			{"member": next_member},
			slots,
		),
	]


## Port of redo(e): only after the whole living column is assigned; clears the
## assignments and reopens the tactic menu for the first living member.
func redo(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	if not c.has("redo_open"):
		return _bad_args(e, "'redo_open'")
	var err: Dictionary = Support.require(
		_py_truthy(c["redo_open"]), "runtime_assign_the_whole_column_first"
	)
	if not err.is_empty():
		return err
	c["assign"] = {}
	c["redo_open"] = false
	var active: Array = Support.party(e, true)
	if active.is_empty():
		return _bad_args(e, "list index out of range")
	var first_v: Variant = active[0]
	if typeof(first_v) != TYPE_DICTIONARY:
		return _bad_args(e, "list index out of range")
	return [
		Events.menu(
			"tactic", {"member": (first_v as Dictionary)["id"]}, []
		)
	]


## Port of field(e, family, side="allies", mid=None): maximum value among
## combat fields matching family, side and member in {None, mid}; 0 when no
## field matches (non-empty matches take max even when negative).
static func field(
	e, family: Variant, side: Variant = "allies", mid: Variant = null
) -> int:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return 0
	var fields_v: Variant = (c_v as Dictionary).get("fields", null)
	if typeof(fields_v) != TYPE_ARRAY:
		return 0
	var found := false
	var best: Variant = 0
	for f_v in (fields_v as Array):
		if typeof(f_v) != TYPE_DICTIONARY:
			continue
		var f: Dictionary = f_v
		if not _safe_eq(f.get("family", null), family):
			continue
		if not _safe_eq(f.get("side", null), side):
			continue
		var fm: Variant = f.get("member", null)
		if not (_safe_eq(fm, null) or _safe_eq(fm, mid)):
			continue
		var val: Variant = f.get("value", 0)
		if not found:
			best = val
			found = true
		elif (
			typeof(val) in [TYPE_INT, TYPE_FLOAT]
			and typeof(best) in [TYPE_INT, TYPE_FLOAT]
			and val > best
		):
			best = val
	return int(best) if found else 0


## Port of pos_mod(e, m): relative rank modifier capped at +/-rank_mod with
## Python true division and banker's rounding: max(-cap, min(cap,
## round((mean(others ranks) - own rank) * cap))).
static func pos_mod(e, m: Dictionary) -> int:
	var ranks_cfg_v: Variant = (e.rules as Dictionary).get("ranks", null)
	if typeof(ranks_cfg_v) != TYPE_ARRAY:
		return 0
	var ranks_cfg: Array = ranks_cfg_v
	var exp_v: Variant = (e.s as Dictionary).get("expedition", null)
	if typeof(exp_v) != TYPE_DICTIONARY:
		return 0
	var ranks_v: Variant = (exp_v as Dictionary).get("ranks", null)
	if typeof(ranks_v) != TYPE_DICTIONARY:
		return 0
	var ranks: Dictionary = ranks_v
	var own_id: Variant = m.get("id", null)
	var others: Array = []
	for t_v in Support.party(e, true):
		if typeof(t_v) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = t_v
		if _safe_eq(t.get("id", null), own_id):
			continue
		var rank_name: Variant = ranks.get(t.get("id", null), "middle")
		others.append(_rank_index(ranks_cfg, rank_name))
	if others.is_empty():
		return 0
	var own_name: Variant = ranks.get(own_id, "middle")
	var own: int = _rank_index(ranks_cfg, own_name)
	var total := 0
	for o in others:
		total += int(o)
	var cap_v: Variant = (e.rules as Dictionary).get("rank_mod", 0)
	var cap: int = int(cap_v) if typeof(cap_v) in [TYPE_INT, TYPE_FLOAT] else 0
	var mean: float = PyCompat.py_div(total, others.size())
	var rounded: int = PyCompat.banker_round(
		(mean - float(own)) * float(cap)
	)
	return maxi(-cap, mini(cap, rounded))


## Port of dice_string(e, value): Python re.match(r"(\d+)d(\d+)", value)
## bridged to PyCompat.parse_dice. A non-matching spec returns 1 without
## drawing; otherwise e.rng.dice(n, d) draws. (0d6 parses and follows rng.gd's
## pinned release behavior; shipped menaces never carry malformed specs.)
static func dice_string(e, value: Variant) -> int:
	if typeof(value) != TYPE_STRING:
		return 1
	var parsed: Array = PyCompat.parse_dice(value)
	if typeof(parsed[0]) == TYPE_STRING:
		return 1
	return int(e.rng.dice(int(parsed[0]), int(parsed[1])))


## Port of asleep(e, m): a sleeping vital decrements sleep_rounds (default 1),
## wakes (vital okay) at <= 0, and returns true; other vitals return false
## without touching state or drawing RNG.
static func asleep(e, m: Dictionary) -> bool:
	if not _safe_eq(m.get("vital", null), "sleeping"):
		return false
	var rounds_v: Variant = m.get("sleep_rounds", 1)
	var rounds: int = 1
	if typeof(rounds_v) in [TYPE_INT, TYPE_FLOAT]:
		rounds = int(rounds_v)
	rounds -= 1
	m["sleep_rounds"] = rounds
	if rounds <= 0:
		m["vital"] = "okay"
	return true


## Port of player_attack(e, m, assignment): asleep/dead/unconscious skip,
## broken/gone right arm forces parry, feat delegates perform_combat, parry
## returns []; otherwise resolves swings with slash extra-swing chance,
## fire/aim attack bonuses and fields, target rank fallback, hit chance,
## weapon/str/spec/crit damage, armor lookup, ballistics area, sleeping
## auto-hit retention, and returns one COMBAT {"hits": records} event.
func player_attack(
	e, m: Dictionary, assignment: Dictionary
) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	if not assignment.has("tactic"):
		return _bad_args(e, "'tactic'")
	var tactic: Variant = assignment["tactic"]
	if asleep(e, m):
		return []
	if _contains(["dead", "unconscious"], m.get("vital", null)):
		return []
	var body_v: Variant = m.get("body", null)
	if typeof(body_v) == TYPE_DICTIONARY:
		var arm_r_v: Variant = (body_v as Dictionary).get("arm_r", null)
		if typeof(arm_r_v) == TYPE_DICTIONARY:
			if _contains(["broken", "gone"], (arm_r_v as Dictionary).get("sev", null)):
				tactic = "parry"
	if _safe_eq(tactic, "feat"):
		var perform_args: Dictionary = {"member": m["id"]}
		for k in assignment:
			if typeof(k) == TYPE_STRING and k == "tactic":
				continue
			perform_args[k] = assignment[k]
		return e.call_director("feats", "perform_combat", perform_args)
	if _safe_eq(tactic, "parry"):
		return []
	if typeof(tactic) != TYPE_STRING:
		return _bad_args(e, "'%s'" % _py_str(tactic))
	var tactic_s: String = tactic
	var tactics_v: Variant = (e.rules as Dictionary).get("tactics", null)
	if (
		typeof(tactics_v) != TYPE_DICTIONARY
		or not (tactics_v as Dictionary).has(tactic_s)
	):
		return _bad_args(e, "'%s'" % tactic_s)
	var spec_v: Variant = (tactics_v as Dictionary)[tactic_s]
	if typeof(spec_v) != TYPE_DICTIONARY:
		return _bad_args(e, "tactic spec")
	var spec: Dictionary = spec_v
	var swings_v: Variant = spec.get("swings", 0)
	if typeof(swings_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'swings'")
	var swings: int = int(swings_v)
	if tactic_s == "slash":
		swings += 1 if e.rng.chance(50) else 0
	var records: Array = []
	for _i in range(swings):
		var foes_v: Variant = c.get("foes", null)
		if typeof(foes_v) != TYPE_ARRAY:
			return _bad_args(e, "'foes'")
		var foes: Array = _living_foes(foes_v as Array)
		if foes.is_empty():
			break
		var requested: Variant = assignment.get("target_rank", 1)
		var target: Dictionary = {}
		var found_target := false
		for f_v in foes:
			var f: Dictionary = f_v
			if _safe_eq(f.get("rank", null), requested):
				target = f
				found_target = true
				break
		if not found_target:
			target = foes[0]
		var row_v: Variant = e.lookup(
			"menaces", target.get("menace_id", null)
		)
		if _is_error(row_v):
			return row_v
		if typeof(row_v) != TYPE_DICTIONARY:
			return _bad_args(e, "menace row")
		var row: Dictionary = row_v
		var skills_v: Variant = m.get("skills", null)
		if typeof(skills_v) != TYPE_DICTIONARY:
			return _bad_args(e, "'skills'")
		var skill_key: String = "marksman" if tactic_s == "fire" else "attack"
		var skill_v: Variant = (skills_v as Dictionary).get(skill_key, null)
		if typeof(skill_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "'%s'" % skill_key)
		var skill: int = int(skill_v)
		var mid: Variant = m.get("id", null)
		var bonus: int = field(e, "pugilist_acc", "allies", mid)
		if tactic_s == "fire":
			skill = maxi(skill, field(e, "marksman", "allies", mid))
			bonus += field(e, "loads_acc", "allies", mid)
		else:
			bonus += pos_mod(e, m)
		bonus += field(e, "paralysis", "foes")
		var acc_v: Variant = spec.get("acc", 0)
		if typeof(acc_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "'acc'")
		var skill_cap_v: Variant = (e.rules as Dictionary).get("skill_cap", 250)
		var skill_cap: int = (
			int(skill_cap_v)
			if typeof(skill_cap_v) in [TYPE_INT, TYPE_FLOAT]
			else 250
		)
		var chance: int = maxi(1, mini(skill_cap, skill + bonus + int(acc_v)))
		if _safe_eq(target.get("vital", null), "down"):
			chance += 25
		var hit: bool
		if _safe_eq(target.get("vital", null), "sleeping"):
			hit = true
		else:
			hit = int(e.rng.d100()) <= chance
		if hit:
			var weapon: String = "fire" if tactic_s == "fire" else "weapon"
			var value := 0
			var in_use_v: Variant = m.get("in_use", null)
			if (
				typeof(in_use_v) == TYPE_DICTIONARY
				and (in_use_v as Dictionary).has(weapon)
				and not _py_truthy(c.get("wrestle", false))
			):
				var item_ident: Variant = (in_use_v as Dictionary)[weapon]
				var items_v: Variant = e.items
				if (
					typeof(items_v) != TYPE_DICTIONARY
					or not (items_v as Dictionary).has(item_ident)
				):
					return _bad_args(e, "'%s'" % _py_str(item_ident))
				var item_row_v: Variant = (items_v as Dictionary)[item_ident]
				if typeof(item_row_v) != TYPE_DICTIONARY:
					return _bad_args(e, "item row")
				var iv: Variant = (item_row_v as Dictionary).get("value", 0)
				if typeof(iv) in [TYPE_INT, TYPE_FLOAT]:
					value = int(iv)
			var attrs_v: Variant = m.get("attrs", null)
			if typeof(attrs_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'attrs'")
			var str_v: Variant = (attrs_v as Dictionary).get("str", 0)
			if typeof(str_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'str'")
			var dmg_v: Variant = spec.get("damage", 0)
			if typeof(dmg_v) not in [TYPE_INT, TYPE_FLOAT]:
				return _bad_args(e, "'damage'")
			var damage: int = (
				value
				+ PyCompat.py_floor_div(int(str_v), 4)
				+ int(dmg_v)
				+ field(e, "pugilist_damage", "allies", mid)
			)
			if tactic_s in ["thrust", "slash"]:
				var crit: int = 1 if e.rng.chance(50) else 0
				damage += crit * (1 if tactic_s == "thrust" else -1)
			if tactic_s == "fire":
				damage += field(e, "loads_value", "allies", mid)
			var armor := 0
			var armor_v: Variant = (e.rules as Dictionary).get("armor", null)
			if typeof(armor_v) == TYPE_DICTIONARY:
				var mid_key: String = _py_str(target.get("menace_id", null))
				var av: Variant = (armor_v as Dictionary).get(mid_key, 0)
				if typeof(av) in [TYPE_INT, TYPE_FLOAT]:
					armor = int(av)
			var area_kind := ""
			if tactic_s == "fire":
				area_kind = "fire"
			elif tactic_s == "aim":
				area_kind = "aim"
			else:
				var flags_v: Variant = row.get("flags", [])
				if (
					typeof(flags_v) == TYPE_ARRAY
					and _contains(flags_v as Array, "tall")
				):
					area_kind = "tall"
				else:
					area_kind = "hand"
			var area: Variant = Body.roll_area(e, area_kind)
			var was_sleeping: bool = _safe_eq(
				target.get("vital", null), "sleeping"
			)
			var dealt: int = maxi(1, damage - armor)
			Body.apply_damage(e, target, dealt, area)
			if (
				was_sleeping
				and not _safe_eq(target.get("vital", null), "dead")
				and not e.rng.chance(50)
			):
				target["vital"] = "sleeping"
			records.append({
				"member": m["id"],
				"foe": target["id"],
				"damage": dealt,
				"area": area,
			})
	return [Events.combat({"hits": records})]


## Port of foe_attack(e, foe): living = living party + non-dead allies; skip
## dead/unconscious/asleep foes; pick target before cast check; cast branch
## delegates counter_passive and put_field (T22 contracts, locked); normal
## branch computes hit chance with position/parry/fields, auto-hits sleeping,
## subtracts armor (+shield only when target parry assignment), rolls tall/
## hand area and applies damage. Returns [] on miss/skip.
func foe_attack(e, foe: Dictionary) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	var living: Array = []
	for m_v in Support.party(e, true):
		living.append(m_v)
	var allies_v: Variant = c.get("allies", [])
	if typeof(allies_v) == TYPE_ARRAY:
		for a_v in (allies_v as Array):
			if (
				typeof(a_v) == TYPE_DICTIONARY
				and not _safe_eq((a_v as Dictionary).get("vital", null), "dead")
			):
				living.append(a_v)
	if living.is_empty():
		return []
	if _contains(["dead", "unconscious"], foe.get("vital", null)):
		return []
	if asleep(e, foe):
		return []
	var row_v: Variant = e.lookup("menaces", foe.get("menace_id", null))
	if _is_error(row_v):
		return row_v
	if typeof(row_v) != TYPE_DICTIONARY:
		return _bad_args(e, "menace row")
	var row: Dictionary = row_v
	var target_v: Variant = e.rng.pick(living)
	if typeof(target_v) != TYPE_DICTIONARY:
		return _bad_args(e, "target")
	var target: Dictionary = target_v
	var casts_left_v: Variant = foe.get("casts_left", 0)
	if _py_truthy(casts_left_v) and e.rng.chance(50):
		if typeof(casts_left_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "casts_left")
		foe["casts_left"] = int(casts_left_v) - 1
		var confusion: int = mini(100, field(e, "confusion", "foes"))
		if e.rng.chance(confusion):
			return []
		var feats_v: Variant = row.get("feats", null)
		if typeof(feats_v) != TYPE_ARRAY or (feats_v as Array).is_empty():
			return _bad_args(e, "cannot pick from an empty sequence")
		var ident_v: Variant = e.rng.pick(feats_v as Array)
		var cp: Variant = e.call_director("feats", "counter_passive", {})
		if _is_error(cp):
			return cp
		if typeof(ident_v) not in [TYPE_INT, TYPE_FLOAT]:
			return _bad_args(e, "feat ident")
		var ident: int = int(ident_v)
		if ident == 27:
			target["vital"] = "sleeping"
			target["sleep_rounds"] = int(e.rng.dice(1, 4))
		elif [28, 29, 30, 41, 42, 46].has(ident):
			var pf: Variant = e.call_director(
				"feats", "put_field",
				{
					"feat": ident,
					"family": "slow",
					"value": 15,
					"side": "allies",
					"member": target.get("id", null),
				},
			)
			if _is_error(pf):
				return pf
		else:
			var fx_v: Variant = (e.rules as Dictionary).get("feat_fx", null)
			if typeof(fx_v) != TYPE_DICTIONARY:
				return _bad_args(e, "feat_fx")
			var fx: Dictionary = fx_v
			var is_assault: bool = ident >= 33 and ident <= 36
			var maxima_v: Variant = fx.get(
				"assault" if is_assault else "sweep", null
			)
			if typeof(maxima_v) != TYPE_ARRAY:
				return _bad_args(e, "maxima")
			var maxima: Array = maxima_v
			var index: int = (
				ident - 33 if is_assault else maxi(0, mini(3, ident - 9))
			)
			if index < 0 or index >= maxima.size():
				return _bad_args(e, "list index out of range")
			Body.apply_damage(
				e, target, int(e.rng.dice(1, int(maxima[index])))
			)
		return [
			Events.combat({
				"cast": ident,
				"foe": foe.get("id", null),
				"target": target.get("id", null),
			})
		]
	var assign_v: Variant = c.get("assign", {})
	var assignment: Dictionary = {}
	if typeof(assign_v) == TYPE_DICTIONARY:
		var a_v: Variant = (assign_v as Dictionary).get(
			target.get("id", null), {}
		)
		if typeof(a_v) == TYPE_DICTIONARY:
			assignment = a_v
	var parry: bool = _safe_eq(assignment.get("tactic", null), "parry")
	var target_id: Variant = target.get("id", null)
	var pos_term: int = (
		0
		if _safe_eq(target.get("ref", null), "automaton")
		else pos_mod(e, target)
	)
	var evasion := 0
	var evasion_v: Variant = target.get("evasion", 0)
	if typeof(evasion_v) in [TYPE_INT, TYPE_FLOAT]:
		evasion = int(evasion_v)
	var parry_mod := 0
	var parry_mod_v: Variant = (e.rules as Dictionary).get("parry_mod", 0)
	if typeof(parry_mod_v) in [TYPE_INT, TYPE_FLOAT]:
		parry_mod = int(parry_mod_v)
	var chance: int = (
		50
		+ pos_term
		- evasion
		- field(e, "surge", "allies", target_id)
		- field(e, "pugilist_defense", "allies", target_id)
		- field(e, "paralysis", "foes")
		- field(e, "dread", "foes") * 5
		+ (parry_mod if parry else 0)
	)
	if _safe_eq(target.get("vital", null), "down"):
		chance += 25
	var hit: bool
	if _safe_eq(target.get("vital", null), "sleeping"):
		hit = true
	else:
		hit = int(e.rng.d100()) <= maxi(1, chance)
	if hit:
		var dmg_v: Variant = row.get("dmg", null)
		if typeof(dmg_v) != TYPE_STRING:
			return _bad_args(e, "'dmg'")
		var damage: int = (
			dice_string(e, dmg_v) - field(e, "enervation", "foes")
		)
		var armor := 0
		var armor_base_v: Variant = target.get("armor", 0)
		if typeof(armor_base_v) in [TYPE_INT, TYPE_FLOAT]:
			armor = int(armor_base_v)
		var in_use_v: Variant = target.get("in_use", {})
		if typeof(in_use_v) == TYPE_DICTIONARY:
			var in_use: Dictionary = in_use_v
			for k in ["armor", "shield"]:
				if in_use.has(k) and (k != "shield" or parry):
					var ident: Variant = in_use[k]
					var items_v: Variant = e.items
					if (
						typeof(items_v) != TYPE_DICTIONARY
						or not (items_v as Dictionary).has(ident)
					):
						return _bad_args(e, "'%s'" % _py_str(ident))
					var item_row_v: Variant = (items_v as Dictionary)[ident]
					if typeof(item_row_v) != TYPE_DICTIONARY:
						return _bad_args(e, "item row")
					var val_v: Variant = (
						item_row_v as Dictionary
					).get("value", 0)
					if typeof(val_v) in [TYPE_INT, TYPE_FLOAT]:
						armor += int(val_v)
		armor += field(e, "hardening", "allies", target_id)
		var dealt: int = maxi(1, damage - armor)
		var area_kind := "hand"
		var flags_v: Variant = row.get("flags", [])
		if (
			typeof(flags_v) == TYPE_ARRAY
			and _contains(flags_v as Array, "tall")
		):
			area_kind = "tall"
		var area: Variant = Body.roll_area(e, area_kind)
		Body.apply_damage(e, target, dealt, area)
		return [
			Events.combat({
				"foe": foe.get("id", null),
				"target": target_id,
				"damage": dealt,
			})
		]
	return []


## Port of run_round(e): requires a ripe column; allies acts_first attack the
## first living foe; living party (stable-sorted by rank index) executes
## player_attack; non-first allies attack again; foes execute foe_attack;
## then party-empty -> aftermath defeat; all foes dead -> aftermath victory;
## otherwise morale_check (combat may clear to aftermath victory); surviving
## foes are re-ranked 1.. in order, round++, column cleared, phase encounter,
## and MSG menace + encounter menu returned.
func run_round(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	if not c.has("redo_open"):
		return _bad_args(e, "'redo_open'")
	var err: Dictionary = Support.require(
		_py_truthy(c["redo_open"]), "runtime_assign_all_living_members"
	)
	if not err.is_empty():
		return err
	var result: Array = []
	var allies_v: Variant = c.get("allies", [])
	var allies: Array = allies_v if typeof(allies_v) == TYPE_ARRAY else []
	var foes_v: Variant = c.get("foes", null)
	if typeof(foes_v) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var foes_all: Array = foes_v
	for auto_v in allies:
		if typeof(auto_v) != TYPE_DICTIONARY:
			continue
		var auto: Dictionary = auto_v
		if _py_truthy(auto.get("acts_first", false)) and not _safe_eq(
			auto.get("vital", null), "dead"
		):
			var foes: Array = _living_foes(foes_all)
			if not foes.is_empty():
				var dmg_v: Variant = auto.get("dmg", null)
				if (
					typeof(dmg_v) != TYPE_ARRAY
					or (dmg_v as Array).size() < 2
				):
					return _bad_args(e, "'dmg'")
				var dmg: Array = dmg_v
				Body.apply_damage(
					e, foes[0],
					int(e.rng.dice(int(dmg[0]), int(dmg[1]))),
				)
	# Stable sort living party by rank index (Python sorted is stable).
	var party_living: Array = Support.party(e, true)
	var ranks_cfg: Array = []
	var ranks_cfg_v: Variant = (e.rules as Dictionary).get("ranks", null)
	if typeof(ranks_cfg_v) == TYPE_ARRAY:
		ranks_cfg = ranks_cfg_v
	var exp_ranks: Dictionary = {}
	var exp_v: Variant = (e.s as Dictionary).get("expedition", null)
	if typeof(exp_v) == TYPE_DICTIONARY:
		var er_v: Variant = (exp_v as Dictionary).get("ranks", null)
		if typeof(er_v) == TYPE_DICTIONARY:
			exp_ranks = er_v
	var keyed: Array = []
	for i in party_living.size():
		var m_v: Variant = party_living[i]
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = m_v
		var rk: Variant = exp_ranks.get(m.get("id", null), "middle")
		var idx: int = _rank_index(ranks_cfg, rk)
		if idx < 0:
			return _bad_args(e, "'%s' is not in list" % _py_str(rk))
		keyed.append([idx, i, m])
	for i in range(1, keyed.size()):
		var cur: Array = keyed[i]
		var j := i - 1
		while j >= 0:
			var prev: Array = keyed[j]
			var before := false
			if int(cur[0]) < int(prev[0]):
				before = true
			elif int(cur[0]) == int(prev[0]) and int(cur[1]) < int(prev[1]):
				before = true
			if before:
				keyed[j + 1] = prev
				j -= 1
			else:
				break
		keyed[j + 1] = cur
	for entry in keyed:
		var m: Dictionary = entry[2]
		if typeof((e.s as Dictionary).get("combat", null)) == TYPE_NIL:
			return result
		var assign_v: Variant = c.get("assign", null)
		if typeof(assign_v) != TYPE_DICTIONARY:
			return _bad_args(e, "assign")
		var assign_map: Dictionary = assign_v
		if not assign_map.has(m["id"]):
			return _bad_args(e, "'%s'" % _py_str(m["id"]))
		var pa: Variant = player_attack(
			e, m, assign_map[m["id"]]
		)
		if _is_error(pa):
			return pa
		if typeof(pa) == TYPE_ARRAY:
			result.append_array(pa)
		elif pa != null:
			return _bad_args(e, "'NoneType' object is not iterable")
	if typeof((e.s as Dictionary).get("combat", null)) == TYPE_NIL:
		return result
	for auto_v in allies:
		if typeof(auto_v) != TYPE_DICTIONARY:
			continue
		var auto: Dictionary = auto_v
		if _py_truthy(auto.get("acts_first", false)) or _safe_eq(
			auto.get("vital", null), "dead"
		):
			continue
		var foes: Array = _living_foes(foes_all)
		if not foes.is_empty():
			var dmg_v: Variant = auto.get("dmg", null)
			if typeof(dmg_v) != TYPE_ARRAY or (dmg_v as Array).size() < 2:
				return _bad_args(e, "'dmg'")
			var dmg: Array = dmg_v
			Body.apply_damage(
				e, foes[0], int(e.rng.dice(int(dmg[0]), int(dmg[1])))
			)
	for foe_v in foes_all:
		if typeof(foe_v) != TYPE_DICTIONARY:
			continue
		var fa: Variant = foe_attack(e, foe_v)
		if _is_error(fa):
			return fa
		if typeof(fa) == TYPE_ARRAY:
			result.append_array(fa)
	if Support.party(e, true).is_empty():
		var defeat_res: Variant = aftermath(e, {"kind": "defeat"})
		if _is_error(defeat_res):
			return defeat_res
		if typeof(defeat_res) == TYPE_ARRAY:
			result.append_array(defeat_res)
		elif defeat_res != null:
			return _bad_args(e, "aftermath result")
		return result
	var all_dead := true
	for f_v in foes_all:
		if typeof(f_v) != TYPE_DICTIONARY:
			continue
		if not _safe_eq((f_v as Dictionary).get("vital", null), "dead"):
			all_dead = false
			break
	if all_dead:
		var victory_res: Variant = aftermath(e, {"kind": "victory"})
		if _is_error(victory_res):
			return victory_res
		if typeof(victory_res) == TYPE_ARRAY:
			result.append_array(victory_res)
		elif victory_res != null:
			return _bad_args(e, "aftermath result")
		return result
	var morale: Variant = e.call_director("encounters", "morale_check", {})
	if _is_error(morale):
		return morale
	if morale == null:
		morale = []
	if typeof(morale) != TYPE_ARRAY:
		return _bad_args(e, "morale result")
	if typeof((e.s as Dictionary).get("combat", null)) == TYPE_NIL:
		result.append_array(morale)
		return result
	c["round"] = int(c.get("round", 0)) + 1
	c["assign"] = {}
	c["redo_open"] = false
	var next_rank := 1
	for f_v in foes_all:
		if typeof(f_v) != TYPE_DICTIONARY:
			continue
		var f: Dictionary = f_v
		if not _safe_eq(f.get("vital", null), "dead"):
			f["rank"] = next_rank
			next_rank += 1
	e.s["phase"] = "encounter"
	result.append_array(Support.emit("menace"))
	result.append(Events.menu("encounter", {}, []))
	return result


## Port of foes_free_attacks(e): every foe attacks once (error records
## propagate), party empty -> aftermath defeat, otherwise start(e).
func foes_free_attacks(e, _args: Dictionary = {}) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	var foes_v: Variant = c.get("foes", null)
	if typeof(foes_v) != TYPE_ARRAY:
		return _bad_args(e, "'foes'")
	var result: Array = []
	for foe_v in (foes_v as Array):
		if typeof(foe_v) != TYPE_DICTIONARY:
			continue
		var r: Variant = foe_attack(e, foe_v)
		if _is_error(r):
			return r
		if typeof(r) == TYPE_ARRAY:
			result.append_array(r)
	if Support.party(e, true).is_empty():
		var defeat_res: Variant = aftermath(e, {"kind": "defeat"})
		if _is_error(defeat_res):
			return defeat_res
		if typeof(defeat_res) == TYPE_ARRAY:
			result.append_array(defeat_res)
		elif defeat_res != null:
			return _bad_args(e, "aftermath result")
		return result
	var st: Variant = start(e, {})
	if _is_error(st):
		return st
	if typeof(st) == TYPE_ARRAY:
		result.append_array(st)
	elif st != null:
		return _bad_args(e, "start result")
	return result


## Port of treasure(e, tier): lookup the encounters_tables treasure row from
## e.regs, roll lo-1 + dice(1, hi-lo+1), credit the treasury, accumulate
## leg_dollars, then chance -> eligible item families/value range -> pick and
## outfitter.give (error records propagate). Accepts a {"tier": ...} args
## Dictionary through call_director as well as a scalar tier.
func treasure(e, tier: Variant = null) -> Variant:
	var actual_tier: Variant = tier
	if typeof(tier) == TYPE_DICTIONARY and (tier as Dictionary).has("tier"):
		actual_tier = (tier as Dictionary)["tier"]
	var doc_v: Variant = null
	if typeof(e.regs) == TYPE_DICTIONARY:
		doc_v = (e.regs as Dictionary).get(
			"world/encounters_tables.json", null
		)
	if typeof(doc_v) != TYPE_DICTIONARY:
		return _bad_args(e, "'world/encounters_tables.json'")
	var doc: Dictionary = doc_v
	var rows_v: Variant = doc.get("treasure", null)
	if typeof(rows_v) != TYPE_ARRAY:
		return _bad_args(e, "'treasure'")
	var table: Dictionary = {}
	var found := false
	for r_v in (rows_v as Array):
		if (
			typeof(r_v) == TYPE_DICTIONARY
			and _safe_eq((r_v as Dictionary).get("id", null), actual_tier)
		):
			table = r_v
			found = true
			break
	if not found:
		return _bad_args(e, "'%s'" % _py_str(actual_tier))
	var dollars_v: Variant = table.get("dollars", null)
	if typeof(dollars_v) != TYPE_ARRAY or (dollars_v as Array).size() < 2:
		return _bad_args(e, "'dollars'")
	var lo: int = int((dollars_v as Array)[0])
	var hi: int = int((dollars_v as Array)[1])
	var sides: int = hi - lo + 1
	if sides < 1:
		return _bad_args(e, "dice require positive integer count and sides")
	var dollars: int = lo - 1 + int(e.rng.dice(1, sides))
	var result: Array = Support.credit_money(e, dollars)
	var exp: Dictionary = e.s["expedition"]
	exp["leg_dollars"] = int(exp["leg_dollars"]) + dollars
	var chance_v: Variant = table.get("chance", 0)
	if typeof(chance_v) not in [TYPE_INT, TYPE_FLOAT]:
		return _bad_args(e, "'chance'")
	if e.rng.chance(int(chance_v)):
		var range_v: Variant = table.get("value", null)
		if typeof(range_v) != TYPE_ARRAY or (range_v as Array).size() < 2:
			return _bad_args(e, "'value'")
		var vlo: int = int((range_v as Array)[0])
		var vhi: int = int((range_v as Array)[1])
		var choices: Array = []
		var items_v: Variant = e.items
		if typeof(items_v) != TYPE_DICTIONARY:
			return _bad_args(e, "items")
		for r_v in (items_v as Dictionary).values():
			if typeof(r_v) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = r_v
			if not _contains(TREASURE_FAMILIES, r.get("family", null)):
				continue
			var rv: Variant = r.get("value", 0)
			if typeof(rv) not in [TYPE_INT, TYPE_FLOAT]:
				continue
			if vlo <= int(rv) and int(rv) <= vhi:
				choices.append(r.get("id", null))
		var found_items_v: Variant = exp.get("found_items", null)
		if typeof(found_items_v) != TYPE_ARRAY:
			return _bad_args(e, "'found_items'")
		var found_cap_v: Variant = (e.rules as Dictionary).get("found_cap", 0)
		var found_cap: int = (
			int(found_cap_v)
			if typeof(found_cap_v) in [TYPE_INT, TYPE_FLOAT]
			else 0
		)
		if (
			not choices.is_empty()
			and (found_items_v as Array).size() < found_cap
		):
			var picked: Variant = e.rng.pick(choices)
			var g: Variant = e.call_director(
				"outfitter", "give", {"ident": picked}
			)
			if _is_error(g):
				return g
			if typeof(g) == TYPE_ARRAY:
				result.append_array(g)
			elif g != null:
				return _bad_args(e, "give result")
	return result


## Port of aftermath(e, outcome): defeat delegates tribunal.judge (T26);
## otherwise sets phase site/trail from origin_map; victory accrues leg_xp,
## rolls treasure tiers (in site the living party's find_item gates each tier
## with short-circuit d100 rolls), records dead_sets when set_id is truthy
## (T23), clears combat, runs on_win (empty -> quests.update_score; non-empty
## -> scripts.execute, T24); non-victory clears combat; returns outcome
## COMBAT event + phase menu.
func aftermath(e, args: Dictionary = {}) -> Variant:
	var c_v: Variant = (e.s as Dictionary).get("combat", null)
	if typeof(c_v) != TYPE_DICTIONARY:
		return _bad_args(e, "combat")
	var c: Dictionary = c_v
	var kind: Variant = args.get("kind", "")
	if _safe_eq(kind, "defeat"):
		return e.call_director("tribunal", "judge", {})
	var origin_v: Variant = c.get("origin_map", null)
	if typeof(origin_v) != TYPE_STRING:
		return _bad_args(e, "origin_map")
	var origin: String = origin_v
	e.s["phase"] = "site" if origin.begins_with("site") else "trail"
	var result: Array = []
	if _safe_eq(kind, "victory"):
		var exp_v: Variant = (e.s as Dictionary).get("expedition", null)
		if typeof(exp_v) != TYPE_DICTIONARY:
			return _bad_args(e, "expedition")
		var exp: Dictionary = exp_v
		var foes_v: Variant = c.get("foes", null)
		if typeof(foes_v) != TYPE_ARRAY:
			return _bad_args(e, "'foes'")
		var foes: Array = foes_v
		var xp_total := 0
		for f_v in foes:
			if typeof(f_v) != TYPE_DICTIONARY:
				continue
			var row_v: Variant = e.lookup(
				"menaces", (f_v as Dictionary).get("menace_id", null)
			)
			if _is_error(row_v):
				return row_v
			if typeof(row_v) != TYPE_DICTIONARY:
				return _bad_args(e, "menace row")
			var xp_v: Variant = (row_v as Dictionary).get("xp", 0)
			if typeof(xp_v) in [TYPE_INT, TYPE_FLOAT]:
				xp_total += int(xp_v)
		exp["leg_xp"] = int(exp["leg_xp"]) + xp_total
		var tiers: Array = []
		for f_v in foes:
			if typeof(f_v) != TYPE_DICTIONARY:
				continue
			var row_v2: Variant = e.lookup(
				"menaces", (f_v as Dictionary).get("menace_id", null)
			)
			if _is_error(row_v2):
				return row_v2
			if typeof(row_v2) != TYPE_DICTIONARY:
				return _bad_args(e, "menace row")
			var tier_v: Variant = (row_v2 as Dictionary).get("treasure", null)
			if not _contains(tiers, tier_v):
				tiers.append(tier_v)
		tiers.sort()
		for tier in tiers:
			var take := false
			if not _safe_eq(e.s.get("phase", null), "site"):
				take = true
			else:
				for m_v in Support.party(e, true):
					if typeof(m_v) != TYPE_DICTIONARY:
						continue
					var find_item := 0
					var skills_v: Variant = (m_v as Dictionary).get("skills", null)
					if typeof(skills_v) == TYPE_DICTIONARY:
						var fi_v: Variant = (skills_v as Dictionary).get(
							"find_item", 0
						)
						if typeof(fi_v) in [TYPE_INT, TYPE_FLOAT]:
							find_item = int(fi_v)
					if int(e.rng.d100()) <= find_item:
						take = true
						break
			if take:
				var tr: Variant = treasure(e, tier)
				if _is_error(tr):
					return tr
				if typeof(tr) == TYPE_ARRAY:
					result.append_array(tr)
				elif tr != null:
					return _bad_args(e, "treasure result")
		if _py_truthy(c.get("set_id", null)):
			var world_v: Variant = (e.s as Dictionary).get("world", null)
			if typeof(world_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'world'")
			var sites_v: Variant = (world_v as Dictionary).get("sites", null)
			if typeof(sites_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'sites'")
			var sites: Dictionary = sites_v
			if not sites.has(origin):
				return _bad_args(e, "'%s'" % origin)
			var site_v: Variant = sites[origin]
			if typeof(site_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'%s'" % origin)
			var site: Dictionary = site_v
			var dead_v: Variant = site.get("dead_sets", null)
			if typeof(dead_v) != TYPE_ARRAY:
				return _bad_args(e, "'dead_sets'")
			(dead_v as Array).append(c["set_id"])
		e.s["combat"] = null
		var on_win_v: Variant = c.get("on_win", null)
		if typeof(on_win_v) != TYPE_ARRAY:
			return _bad_args(e, "'on_win'")
		var on_win: Array = on_win_v
		if on_win.is_empty():
			var q: Variant = e.call_director("quests", "update_score", {})
			if _is_error(q):
				return q
		else:
			var sr: Variant = e.call_director(
				"scripts", "execute", {"actions": on_win}
			)
			if _is_error(sr):
				return sr
			if typeof(sr) == TYPE_ARRAY:
				result.append_array(sr)
			elif sr != null:
				return _bad_args(e, "script result")
	else:
		e.s["combat"] = null
	result.append(Events.combat({"outcome": kind}))
	result.append(Events.menu(str(e.s["phase"]), {}, []))
	return result

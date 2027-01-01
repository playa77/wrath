# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/roster.py: roster gates, residence, and
## automaton designation (FR-CHR-003–008). Handler convention: each verb
## method takes (engine, args Dictionary) and returns an Array of events or
## a single error record (Dictionary carrying __err__).
##
## Type safety: argument values can be any Variant, and GDScript's Variant
## == raises a runtime error across incompatible types where Python's == is
## False (e.g. array element int vs String, or bool vs int). Member lookups
## guard the type before Support.member's row["id"] == mid scan, and list
## membership uses _safe_eq — the engine.gd comparison convention (numeric
## int/float equality, everything else False; Python's True == 1 quirk is
## not reproduced, matching engine._safe_eq).
class_name RosterDirector
extends RefCounted

const DIRECTOR_NAME := "roster"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python truthiness for argument values: null, false, 0, "" and empty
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


## CPython str() for the automaton name comparison (str(None) == "None",
## str(True) == "True"); other scalars match GDScript str().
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


## Python get_member(e, mid) after argument type checking: a non-numeric mid
## would hit GDScript's cross-type == runtime error in Support.member's
## row["id"] == mid scan where Python's == is False, so reject it here with
## the same unknown-member reason. int/float numeric equality is preserved.
static func _member(e, mid: Variant) -> Variant:
	var t := typeof(mid)
	if t != TYPE_NIL and t != TYPE_INT and t != TYPE_FLOAT:
		return Errors.domain("", "runtime_unknown_member")
	return Support.member(e, mid)


## Python `value in list` over member-id lists, safe across Variant types.
static func _contains(list: Array, value: Variant) -> bool:
	for item in list:
		if _safe_eq(item, value):
			return true
	return false


## Remove the first element equal to value (Python list.remove). Removing
## all duplicates matches Python only when values are unique, which member
## ids always are.
static func _remove_first(list: Array, value: Variant) -> bool:
	for i in list.size():
		if _safe_eq(list[i], value):
			list.remove_at(i)
			return true
	return false


## The shared drop mutation: remove the member from the expedition list,
## drop its rank, and pin its residence to the current post. Used by both
## drop and purge (Python's purge calls drop and discards its events).
static func _drop_member(e, exp: Dictionary, m: Dictionary, member: Variant) -> void:
	_remove_first(exp["members"], member)
	var ranks: Dictionary = exp["ranks"]
	# Python's dict.pop(member, None) uses key equality (int/float equal);
	# GDScript Dictionary keys are type-sensitive, so also erase the row id.
	ranks.erase(member)
	ranks.erase(m["id"])
	m["resident_post"] = e.s["post_context"]


func list_members(e, _args: Dictionary = {}) -> Variant:
	return [Events.state({"roster": e.s["roster"], "automata": e.s["automata"]})]


func add_to_expedition(e, args: Dictionary = {}) -> Variant:
	var m_v: Variant = _member(e, args.get("member", null))
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var exp: Dictionary = e.s["expedition"]
	var err: Dictionary = Support.require(
		_safe_eq(m["resident_post"], e.s["post_context"]), e.text("not_resident")
	)
	if not err.is_empty():
		return err
	var members: Array = exp["members"]
	err = Support.require(
		not _contains(members, m["id"]), "runtime_already_in_expedition"
	)
	if not err.is_empty():
		return err
	err = Support.require(
		members.size() < int(e.rules["party_cap"]), "runtime_expedition_full"
	)
	if not err.is_empty():
		return err
	members.append(m["id"])
	(exp["ranks"] as Dictionary)[m["id"]] = "middle"
	return [Events.state({"added": m["id"]})]


func drop(e, args: Dictionary = {}) -> Variant:
	if not args.has("member"):
		return _missing_args(e, "drop", ["member"])
	var member: Variant = args.get("member", null)
	var m_v: Variant = _member(e, member)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var exp: Dictionary = e.s["expedition"]
	var err: Dictionary = Support.require(
		_contains(exp["members"], member), "runtime_not_in_expedition"
	)
	if not err.is_empty():
		return err
	_drop_member(e, exp, m, member)
	return [Events.state({"dropped": member})]


func rename(e, args: Dictionary = {}) -> Variant:
	var missing: Array = []
	if not args.has("member"):
		missing.append("member")
	if not args.has("name"):
		missing.append("name")
	if not missing.is_empty():
		return _missing_args(e, "rename", missing)
	# Python validates the name before looking the member up.
	var name: Variant = args.get("name", null)
	var valid_name := false
	if typeof(name) == TYPE_STRING:
		var nm: String = name
		valid_name = nm.strip_edges() != "" and nm.length() <= 40
	var err: Dictionary = Support.require(
		valid_name, "runtime_name_must_contain_1_40_characters"
	)
	if not err.is_empty():
		return err
	var member: Variant = args.get("member", null)
	var m_v: Variant = _member(e, member)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	m["name"] = (name as String).strip_edges()
	return [Events.state({"renamed": member})]


func purge(e, args: Dictionary = {}) -> Variant:
	if not args.has("member"):
		return _missing_args(e, "purge", ["member"])
	# Python: require(confirm is True, ...) — only the bool true confirms;
	# type-gated because GDScript Variant == across types errors.
	var confirm: Variant = args.get("confirm", false)
	var confirmed := false
	if typeof(confirm) == TYPE_BOOL:
		confirmed = bool(confirm)
	var err: Dictionary = Support.require(
		confirmed, "runtime_confirm_permanent_purge"
	)
	if not err.is_empty():
		return err
	var member: Variant = args.get("member", null)
	var m_v: Variant = _member(e, member)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var exp: Dictionary = e.s["expedition"]
	if _contains(exp["members"], member):
		_drop_member(e, exp, m, member)
	var roster: Array = e.s["roster"]
	var index := -1
	for i in roster.size():
		# Python list.remove(m) matches the exact roster row reference; id
		# match is the fallback should a copy ever reach this point.
		if (
			is_same(roster[i], m)
			or (
				typeof(roster[i]) == TYPE_DICTIONARY
				and _safe_eq(
					(roster[i] as Dictionary).get("id", null), m.get("id", null)
				)
			)
		):
			index = i
			break
	if index < 0:
		return _bad_args(e, "list.remove(x): x not in list")
	roster.remove_at(index)
	return [Events.state({"purged": member})]


func designate_automaton(e, args: Dictionary = {}) -> Variant:
	# Python: ident = automaton or a.get("kind") or a.get("name")
	var ident: Variant = args.get("automaton", null)
	if not _py_truthy(ident):
		ident = args.get("kind", null)
	if not _py_truthy(ident):
		ident = args.get("name", null)
	var ident_lower := _py_str(ident).to_lower()
	var row: Dictionary = {}
	var found := false
	for m in e.s["automata"]:
		var automaton: Dictionary = m
		if (
			str(automaton["name"]).to_lower() == ident_lower
			or _safe_eq(automaton["id"], ident)
		):
			row = automaton
			found = true
			break
	var err: Dictionary = Support.require(found, "runtime_unknown_automaton")
	if not err.is_empty():
		return err
	e.s["expedition"]["automaton"] = row["id"]
	return [Events.state({"automaton": row["id"]})]


func inspect(e, args: Dictionary = {}) -> Variant:
	var m_v: Variant = _member(e, args.get("member", null))
	if _is_error(m_v):
		return m_v
	return [Events.state({"member": m_v})]

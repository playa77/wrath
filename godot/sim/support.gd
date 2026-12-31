# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/support.py: domain lookups and guard helpers;
## no infrastructure or display knowledge. Function names, argument order and
## verdicts match the Python source; `e` is the engine instance (duck-typed
## here — .s/.data/.items/.rules/.text — concrete once the core task lands).
##
## Error convention (see errors.gd): Python's require raises
## DomainError("", reason); the port returns that record, and {} (falsy) when
## the guard passes. Lookups guarded by require (member) return the found
## row, or the DomainError record Python would have raised — callers branch
## on `result.has("__err__")`.
class_name Support
extends RefCounted

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")


## Recursive structure copy. Python also normalizes set -> sorted list so
## set-like data survives JSON round-trips deterministically; the port's data
## plane has no set type and JSON-borne values are never sets, so
## dict/array/scalar is the whole domain — equivalent to Python's thaw for
## every value the engine meets (Python also maps tuples to lists; the port
## has no tuple type, arrays are it).
static func thaw(value):
	match typeof(value):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in value:
				out[k] = thaw(value[k])
			return out
		TYPE_ARRAY:
			var list: Array = []
			for v in value:
				list.append(thaw(v))
			return list
		_:
			return value


## Registry row lookup. Python raises KeyError on a missing table; the port
## surfaces the same programmer mistake as a script error, unhandled.
static func rows(e, name: String):
	return e.data[name]


## Roster lookup. Python returns the member or raises via require; the port
## returns the member, or the DomainError record. Default mid is the first
## expedition member (None when none are mustered). Outside the post, the
## member must also be mustered; `living` additionally rejects the dead with
## the looked-up text as the reason (Python: e.text("dead")).
static func member(e, mid = null, living := false) -> Dictionary:
	if mid == null:
		var members: Array = e.s["expedition"]["members"]
		mid = members[0] if members.size() > 0 else null
	var m: Dictionary = {}
	var found := false
	for row in e.s["roster"]:
		if row["id"] == mid:
			m = row
			found = true
			break
	var err := require(found, "runtime_unknown_member")
	if not err.is_empty():
		return err
	if ["trail", "site", "encounter", "combat"].has(e.s["phase"]):
		err = require(
			e.s["expedition"]["members"].has(m["id"]),
			"runtime_member_is_not_in_the_expedition"
		)
		if not err.is_empty():
			return err
	if living:
		err = require(m["vital"] != "dead", e.text("dead"))
		if not err.is_empty():
			return err
	return m


## Roster rows for the mustered members, in roster order; optionally living.
static func party(e, living := false) -> Array:
	var ids: Array = e.s["expedition"]["members"]
	var out: Array = []
	for m in e.s["roster"]:
		if ids.has(m["id"]) and (not living or m["vital"] != "dead"):
			out.append(m)
	return out


## Domain guard. Python: raise DomainError("", reason) when not ok. Port:
## return that record; {} (falsy) when ok. Caller pattern:
## `var err := Support.require(cond, "reason")` then `if not err.is_empty()`.
static func require(ok: bool, reason: String) -> Dictionary:
	if not ok:
		return Errors.domain("", reason)
	return {}


## Single MSG event list (Python's emit(text, **fmt); fmt is the kwargs dict).
static func emit(text: String, fmt: Dictionary = {}) -> Array:
	return [Events.msg(text, fmt)]


## An item instance DTO from the registry row: skins exist only for the fire
## family; bound defaults to false.
static func item_instance(e, ident, skin = null) -> Dictionary:
	var row: Dictionary = e.items[ident]
	return {
		"item_id": ident,
		"skin": skin if row["family"] == "fire" else null,
		"bound": row.get("bound", false),
	}


## Is the item carried by any party member, or in the expedition finds?
static func held(e, ident) -> bool:
	for m in party(e):
		for i in m["items"]:
			if i["item_id"] == ident:
				return true
	for i in e.s["expedition"]["found_items"]:
		if i["item_id"] == ident:
			return true
	return false


## Credit the treasury up to the cap, announcing any overflow as forfeited.
## Python's max/min have no floor: a large withdrawal can go negative.
static func credit_money(e, amount: int) -> Array:
	var exp: Dictionary = e.s["expedition"]
	var cap: int = e.rules["treasury_cap"]
	var overflow: int = maxi(0, exp["treasury"] + amount - cap)
	exp["treasury"] = mini(cap, exp["treasury"] + amount)
	return emit("forfeit", {"amount": overflow}) if overflow else []

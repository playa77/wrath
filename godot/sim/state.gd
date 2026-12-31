# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/state.py: the GameState factory (every key and
## default exactly as Python), the aggregate invariants, and clone/projection
## (BR-7/8, ADR-1/4).
##
## Python's clone json-round-trips the aggregate and then restores the int
## keys json stringified (expedition.ranks, combat.assign); duplicate(true)
## deep-copies natively and never coerces keys, so it is equivalent without
## the fixups. Error convention: check_invariants raises InvariantBreach in
## Python; the port returns that record (errors.gd) and {} when the
## aggregate holds.
class_name State
extends RefCounted

const Errors := preload("res://sim/errors.gd")
const Support := preload("res://sim/support.gd")


## Python new_game(seed=0, rules=None). An empty/falsy `rules` Dictionary
## is the Python rules=None path (automata stays empty); a populated one
## must carry "automata" exactly as Python's rules["automata"] read. The
## seed parameter is signature parity — the factory body never reads it.
static func new_game(seed: int = 0, rules: Dictionary = {}) -> Dictionary:
	return {
		"schema_version": 1,
		"tick": 0,
		"clock_days": 0,
		"phase": "post",
		"roster": [],
		"automata": Support.thaw(rules["automata"]) if not rules.is_empty() else [],
		"expedition": {
			"members": [],
			"treasury": 0,
			"found_items": [],
			"infamy": 0,
			"leg_xp": 0,
			"leg_dollars": 0,
			"leg_items": 0,
			"time_out_days": 0,
			"automaton": null,
			"sentry": 1,
			"ranks": {},
		},
		"world": {
			"map_id": "province",
			"pos": [37, 24],
			"plane_return": null,
			"sites": {},
			"funicular": null,
			"visited_posts": [],
		},
		"quest_score": 0,
		"milestone": 0,
		"flags": {},
		"post_context": 1,
		"combat": null,
		"script_ctx": null,
		"config_echo": {"window_scale": 1, "time_lag": 4, "sound": true, "debug": false},
		"stock": [],
		"menu_id": "boot",
		"moves": 0,
		"pending_training": null,
	}


## Python raises InvariantBreach("Game aggregate invariant failed"); the
## port returns that record, {} when the aggregate holds. Check order
## follows state.py so the failure class is deterministic.
static func check_invariants(s: Dictionary) -> Dictionary:
	var exp: Dictionary = s["expedition"]
	var ok: bool = s["roster"].size() <= 27
	ok = ok and exp["members"].size() <= 6
	ok = ok and _ids_unique(exp["members"])
	ok = ok and exp["found_items"].size() <= 90
	ok = ok and 0 <= exp["treasury"] and exp["treasury"] <= 65000
	ok = ok and 0 <= s["quest_score"] and s["quest_score"] <= 100
	if ok:
		for m in s["roster"]:
			if not (
				m["items"].size() <= 9
				and 0 <= m["credit"] and m["credit"] <= 65000
				and 1 <= m["level"] and m["level"] <= 20
				and 0 <= m["hp_cur"] and m["hp_cur"] <= m["hp_max"]
				and 0 <= m["mp_cur"] and m["mp_cur"] <= m["mp_max"]
			):
				ok = false
				break
	if not ok:
		return Errors.invariant("Game aggregate invariant failed")
	return {}


## Deep structural copy. Python needs the json round-trip only because
## json.dumps stringifies int dict keys (its fixup restores ranks/assign);
## duplicate(true) never coerces them in the first place.
static func clone(s: Dictionary) -> Dictionary:
	return s.duplicate(true)


## Snapshot detached from the engine: presentation cannot mutate
## engine-owned dictionaries.
static func project(s: Dictionary) -> Dictionary:
	return clone(s)


## set(members) == members: no duplicate member ids.
static func _ids_unique(members: Array) -> bool:
	var seen: Dictionary = {}
	for m in members:
		if seen.has(m):
			return false
		seen[m] = true
	return true

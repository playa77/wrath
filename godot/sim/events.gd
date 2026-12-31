# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/events.py (spec §6.2): pure event constructors;
## the dispatch owner stamps engine ticks. Event shape is {kind, tick, data}.
##
## Python's keyword-only arguments do not exist in GDScript: `tick` becomes a
## trailing optional parameter and msg's **fmt becomes the `fmt` Dictionary.
## Data copies are shallow exactly like Python's .copy() — duplicate(false) —
## so nested containers stay shared until a consumer forks them. msg's fmt has
## no .copy() in Python because **-packing already builds a fresh dict at the
## call boundary; duplicate(false) reproduces that freshness for the dict a
## GDScript caller hands in.
class_name Events
extends RefCounted


static func msg(txt_id: String, fmt: Dictionary = {}, tick: int = 0) -> Dictionary:
	return {"kind": "MSG", "tick": tick, "data": {"txt_id": txt_id, "fmt": fmt.duplicate(false)}}


static func menu(menu_id: String, ctx: Dictionary, slots: Array, tick: int = 0) -> Dictionary:
	return {
		"kind": "MENU",
		"tick": tick,
		"data": {"menu_id": menu_id, "ctx": ctx.duplicate(false), "slots": slots.duplicate(false)},
	}


## The STATE delta IS the event data (no wrapper key), as in Python.
static func state(delta: Dictionary, tick: int = 0) -> Dictionary:
	return {"kind": "STATE", "tick": tick, "data": delta.duplicate(false)}


static func map_update(cells: Array, tick: int = 0) -> Dictionary:
	return {"kind": "MAP", "tick": tick, "data": {"cells": cells.duplicate(false)}}


static func combat(rec: Dictionary, tick: int = 0) -> Dictionary:
	return {"kind": "COMBAT", "tick": tick, "data": rec.duplicate(false)}


static func sfx_flag(name: String, tick: int = 0) -> Dictionary:
	return {"kind": "SFX_FLAG", "tick": tick, "data": {"name": name}}


static func save_written(path: String, tick: int = 0) -> Dictionary:
	return {"kind": "SAVE_WRITTEN", "tick": tick, "data": {"path": path}}


static func ending(kind: String, tick: int = 0) -> Dictionary:
	return {"kind": "ENDING", "tick": tick, "data": {"kind": kind}}


## err is the DomainError record from Errors.domain (Python takes the
## exception and reads .verb/.reason; direct indexing mirrors that attribute
## access and its failure on a non-DomainError).
static func error(err: Dictionary, tick: int = 0) -> Dictionary:
	return {"kind": "ERROR", "tick": tick, "data": {"verb": err["verb"], "reason": err["reason"]}}


## Core calls once per dispatch; no hidden global counter or wall clock.
## Python's {**event, "tick": tick} is a shallow merge: a new outer dict
## sharing the data reference, with tick overridden.
static func stamp(pending: Array, tick: int) -> Array:
	var out: Array = []
	for event in pending:
		var stamped: Dictionary = (event as Dictionary).duplicate(false)
		stamped["tick"] = tick
		out.append(stamped)
	return out

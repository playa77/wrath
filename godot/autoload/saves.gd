# Version: 0.3.0-dev | 2027-01-01
## Saves autoload (spec §4.3): slot 0-4 + backup/restore I/O over Paths.
extends Node

const Paths := preload("res://platform/paths.gd")
const SaveIO := preload("res://platform/saveio.gd")
const Persistence := preload("res://sim/persistence.gd")

var paths
var _regs: Dictionary = {}


func setup(regs: Dictionary, home: String = "", env = null) -> void:
	paths = Paths.resolve_paths(env)
	if home != "":
		paths = Paths.new(home, paths.content)
	_regs = regs.duplicate(true)


func home_path() -> String:
	return str(paths.home)


func _save_validator(doc) -> Dictionary:
	return Persistence.validate(doc, _regs)


func write_slot(slot, doc) -> Variant:
	return SaveIO.write_slot(slot, doc, paths, _save_validator)


func read_slot(slot) -> Variant:
	return SaveIO.read_slot(slot, paths, _save_validator)


func list_slots() -> Array:
	return SaveIO.list_slots(paths)


func slot_summaries() -> Array:
	var out: Array = []
	for info in SaveIO.list_slots(paths):
		var row := {
			"slot": int(info["slot"]), "label": str(info["label"]),
			"exists": bool(info["exists"]), "valid": false, "post": -1,
			"members": 0, "days": 0, "tick": 0, "error": "",
		}
		if row["exists"]:
			var doc: Variant = read_slot(row["slot"])
			if typeof(doc) == TYPE_DICTIONARY and (doc as Dictionary).has("__err__"):
				row["error"] = str((doc as Dictionary).get("msg", "invalid save"))
			else:
				var d: Dictionary = doc
				var engine: Dictionary = d.get("engine", {})
				row["valid"] = true
				row["post"] = int(engine.get("post_context", -1))
				row["members"] = (d.get("expedition", {}).get("members", []) as Array).size()
				row["days"] = int(d.get("clock_days", 0))
				row["tick"] = int(d.get("tick", 0))
		out.append(row)
	return out


func backup_member(member) -> Variant:
	return SaveIO.backup_member(member, paths, Persistence.validate_member)


func restore_member(filename) -> Variant:
	return SaveIO.restore_member(filename, paths, Persistence.validate_member)


func erase_all(confirm) -> Variant:
	return SaveIO.erase_all(confirm, paths)


func make_sinks() -> Dictionary:
	return {
		"save_sink": func(slot, doc): return write_slot(slot, doc),
		"read_sink": func(slot): return read_slot(slot),
		"backup_sink": func(member): return backup_member(member),
		"restore_sink": func(filename): return restore_member(filename),
		"erase_sink": func(confirm): return erase_all(confirm),
	}

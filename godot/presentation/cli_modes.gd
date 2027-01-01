# Version: 0.3.0-dev | 2027-01-01
## CLI parsing and smoke sequence for the main scene (plan Task 15 consumes
## this). Unknown flags and their positional values (engine flags such as
## --headless, --path godot) are ignored; malformed option values return
## ok=false with a non-empty error.
class_name CliModes
extends RefCounted

const DEFAULT_SEED := 7


static func parse_args(args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {
		"ok": true,
		"seed": DEFAULT_SEED,
		"smoke": false,
		"screenshot": "",
		"error": "",
	}
	var i := 0
	while i < args.size():
		var arg: String = args[i]
		if arg == "--smoke":
			out["smoke"] = true
		elif arg == "--seed":
			if i + 1 >= args.size():
				return _fail(out, "--seed requires a value")
			i += 1
			if not _set_seed(out, args[i]):
				return out
		elif arg.begins_with("--seed="):
			if not _set_seed(out, arg.substr("--seed=".length())):
				return out
		elif arg == "--screenshot":
			if i + 1 >= args.size() or args[i + 1] == "" or args[i + 1].begins_with("--"):
				return _fail(out, "--screenshot requires a path")
			i += 1
			out["screenshot"] = args[i]
		elif arg.begins_with("--screenshot="):
			var path: String = arg.substr("--screenshot=".length())
			if path == "":
				return _fail(out, "--screenshot requires a path")
			out["screenshot"] = path
		i += 1
	return out


## The fixed smoke sequence: boot -> new -> add -> save -> quit -> continue.
## Returns fresh dictionaries on every call.
static func smoke_commands() -> Array:
	return [
		{"verb": "session.new", "actor": null, "args": {}},
		{"verb": "chr.add", "actor": null, "args": {"member": 1}},
		{"verb": "session.save", "actor": null, "args": {"slot": 1}},
		{"verb": "session.quit_to_menu", "actor": null, "args": {}},
		{"verb": "session.continue", "actor": null, "args": {"slot": 1}},
	]


static func _set_seed(out: Dictionary, raw: String) -> bool:
	if not raw.is_valid_int():
		_fail(out, "--seed requires an integer, got '%s'" % raw)
		return false
	out["seed"] = int(raw)
	return true


static func _fail(out: Dictionary, message: String) -> Dictionary:
	out["ok"] = false
	out["error"] = message
	return out

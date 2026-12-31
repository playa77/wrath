# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/simcli.py: headless production-command replay; no
## state-setting test shortcuts (C-3). Extra flags for the cross-engine
## parity driver: --dump-events (one canonical PyJson.dumps(event) line per
## stream entry with SAVE_WRITTEN data blanked to {}, then "REPLAY_HASH <hex>")
## and --home <dir> (isolated user-data root; Python's simcli uses a temp
## directory). --hash prints only the event-stream hash over the same
## SAVE_WRITTEN-blanked stream (simcli.py's summary["event_hash"]).
extends SceneTree

const CradleEngine := preload("res://sim/engine.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const State := preload("res://sim/state.gd")


## Parse a simcli script file. Returns {ok, commands, error}; commands is
## [{lineno, cmd}] where cmd matches Python parse_script's output:
##   - a stripped line starting with "{" is a full JSON command object;
##   - otherwise split at the first space into verb + optional JSON payload
##     (empty payload -> {}), yielding {verb, actor: null, args}.
## Empty lines and lines starting with "#" are skipped. JSON numbers thaw
## integral floats back to int (CPython json.loads yields ints). On a bad
## line ok is false and error is "<path>:<lineno>: invalid command".
static func parse_script(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {
			"ok": false, "commands": [], "error": "%s: cannot read script" % path
		}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {
			"ok": false, "commands": [], "error": "%s: cannot read script" % path
		}
	var text := f.get_as_text()
	f.close()
	var commands: Array = []
	var lines := text.split("\n")
	for i in lines.size():
		var lineno: int = i + 1
		var line: String = lines[i].strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var cmd: Variant
		if line.begins_with("{"):
			var parsed: Array = _parse_json(line)
			if not bool(parsed[0]):
				return _invalid(path, lineno)
			cmd = parsed[1]
		else:
			var verb := line
			var payload := ""
			var space := line.find(" ")
			if space >= 0:
				verb = line.substr(0, space)
				payload = line.substr(space + 1)
			var args: Variant = {}
			if payload != "":
				var parsed_args: Array = _parse_json(payload)
				if not bool(parsed_args[0]):
					return _invalid(path, lineno)
				args = parsed_args[1]
			cmd = {"verb": verb, "actor": null, "args": args}
		commands.append({"lineno": lineno, "cmd": cmd})
	return {"ok": true, "commands": commands, "error": ""}


static func _parse_json(text: String) -> Array:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return [false, null]
	return [true, Paths._thaw_json(parser.get_data())]


static func _invalid(path: String, lineno: int) -> Dictionary:
	return {
		"ok": false,
		"commands": [],
		"error": "%s:%d: invalid command" % [path, lineno],
	}


func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


func _run(args: PackedStringArray) -> int:
	var script := ""
	var seed_value := 7
	var hash_only := false
	var dump_events := false
	var home := ""
	var i := 0
	while i < args.size():
		var arg: String = args[i]
		if arg == "--seed":
			if i + 1 >= args.size():
				printerr("sim_cli: --seed requires an integer")
				return 1
			i += 1
			var raw: String = args[i]
			if not raw.is_valid_int():
				printerr("sim_cli: invalid --seed value: %s" % raw)
				return 1
			seed_value = int(raw)
		elif arg == "--hash":
			hash_only = true
		elif arg == "--dump-events":
			dump_events = true
		elif arg == "--home":
			if i + 1 >= args.size():
				printerr("sim_cli: --home requires a directory")
				return 1
			i += 1
			home = args[i]
		elif arg.begins_with("-"):
			printerr("sim_cli: unrecognized argument %s" % arg)
			return 1
		elif script == "":
			script = arg
		else:
			printerr("sim_cli: unexpected argument %s" % arg)
			return 1
		i += 1
	if script == "":
		printerr("sim_cli: missing script path")
		return 1
	var parsed: Dictionary = parse_script(script)
	if not bool(parsed["ok"]):
		printerr(str(parsed["error"]))
		return 1
	var temp_home := ""
	if home == "":
		temp_home = ProjectSettings.globalize_path(
			"user://sim_cli_tmp_%d" % OS.get_process_id()
		)
		_remove_tree(temp_home)
		home = temp_home
	var engine = CradleEngine.build_engine(seed_value, home)
	if engine == null:
		printerr("sim_cli: build_engine failed")
		if temp_home != "":
			_remove_tree(temp_home)
		return 1
	var stream: Array = []
	for entry in parsed["commands"]:
		var result: Array = engine.dispatch(entry["cmd"])
		for ev in result:
			if ev["kind"] == "ERROR":
				printerr(
					"%s:%d: %s" % [script, int(entry["lineno"]), PyJson.dumps(result)]
				)
				if temp_home != "":
					_remove_tree(temp_home)
				return 1
		for ev in result:
			var masked: Dictionary = ev.duplicate(false)
			masked["data"] = {} if ev["kind"] == "SAVE_WRITTEN" else ev["data"]
			stream.append(masked)
	var event_hash: String = PyJson.event_stream_hash(stream)
	var code := 0
	if hash_only:
		print(event_hash)
	elif dump_events:
		for ev in stream:
			print(PyJson.dumps(ev))
		print("REPLAY_HASH " + event_hash)
	else:
		var summary: Dictionary = State.project(engine.s)
		summary["event_hash"] = event_hash
		var dumped: Array = Paths.json_dumps_indent2(
			{"summary": summary, "replay_hash": _replay_hash(engine)}
		)
		if not bool(dumped[0]):
			printerr("sim_cli: %s" % str(dumped[1]))
			code = 1
		else:
			print(str(dumped[1]))
	if temp_home != "":
		_remove_tree(temp_home)
	return code


## engine.rng.replay_hash() except for the empty draw log: Godot 4.8's
## HashingContext.update rejects zero-length buffers (PyJson.sha256_hex("")
## logs an ERROR and returns the right digest only after the noise), so the
## empty log's SHA-256 of "" is finished directly with no update call.
func _replay_hash(engine) -> String:
	if (engine.rng.log as Array).is_empty():
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		return ctx.finish().hex_encode()
	return engine.rng.replay_hash()


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path.path_join(entry)
			if dir.current_is_dir():
				_remove_tree(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)

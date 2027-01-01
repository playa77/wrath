# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/platform/config.py (spec §4): Paths + resolve_paths,
## load_config, save_config, plus the shared CPython json.dumps(indent=2)
## encoder used by the config writer and SaveIO (saveio.py's _write calls
## json.dumps(doc, indent=2, ensure_ascii=False, allow_nan=False)).
##
## Godot path mapping (documented per Task 11):
## - content lives at res://content: project.godot sits in the repo's godot/
##   directory, so res:// is <repo>/godot and res://content is <repo>/godot/content.
## - user data resolves in this order: CRADLE_HOME (env or injected env dict,
##   expanded for a leading ~) > Godot's user:// directory. Godot's user:// is
##   the platform-correct user-data location on every OS, so it replaces
##   Python's LOCALAPPDATA/HOME/XDG_DATA_HOME branches and the ./userdata
##   fallback with one portable root (no ~/.local/share/cradle on disk).
class_name Paths
extends RefCounted

const PathsScript := preload("res://platform/paths.gd")

const CONTENT_DIR := "res://content"


var home: String
var content: String

var config: String:
	get:
		return home.path_join("config.json")

var saves: String:
	get:
		return home.path_join("saves")

var backups: String:
	get:
		return home.path_join("backups")

var logs: String:
	get:
		return home.path_join("logs")


func _init(p_home: String = "", p_content: String = CONTENT_DIR) -> void:
	home = p_home
	content = p_content


## Port of resolve_paths(env=None). `env` is an optional Dictionary override
## (mirrors Python's Mapping argument in tests); null reads the OS environment.
static func resolve_paths(env = null) -> PathsScript:
	var raw_home := ""
	if typeof(env) == TYPE_DICTIONARY:
		raw_home = str((env as Dictionary).get("CRADLE_HOME", ""))
	elif env == null:
		raw_home = OS.get_environment("CRADLE_HOME")
	var home_dir := "user://"
	if raw_home != "":
		home_dir = _normalize_home(_expand_user(raw_home))
	return PathsScript.new(home_dir, CONTENT_DIR)


## Port of load_config(path, env=None): missing/corrupt settings default;
## invalid individual fields default independently; CRADLE_DEBUG=1 overrides
## debug. Returns the Config fields as a Dictionary (Python's frozen dataclass
## asdict order: window_scale, time_lag, sound, debug, path).
static func load_config(path: String, env = null) -> Dictionary:
	var raw: Variant = {}
	if FileAccess.file_exists(path):
		var text := FileAccess.get_file_as_string(path)
		var parser := JSON.new()
		if parser.parse(text) == OK:
			raw = _thaw_json(parser.get_data())
	if typeof(raw) != TYPE_DICTIONARY:
		raw = {}
	var raw_dict: Dictionary = raw
	var values: Dictionary = {}
	for pair in [
		["window_scale", 1],
		["time_lag", 4],
		["sound", true],
		["debug", false],
	]:
		var key: String = pair[0]
		var default: Variant = pair[1]
		var value: Variant = raw_dict.get(key, default)
		var valid: bool = typeof(value) == typeof(default)
		if valid and key == "window_scale":
			valid = 1 <= int(value) and int(value) <= 3
		if valid and key == "time_lag":
			valid = 0 <= int(value) and int(value) <= 9
		values[key] = value if valid else default
	var debug_env := ""
	if typeof(env) == TYPE_DICTIONARY:
		debug_env = str((env as Dictionary).get("CRADLE_DEBUG", ""))
	elif env == null:
		debug_env = OS.get_environment("CRADLE_DEBUG")
	if debug_env == "1":
		values["debug"] = true
	values["path"] = path
	return values


## Port of save_config(cfg). Python raises ValueError on an unbound/invalid
## config; the port returns the error record {"__err__": "ValueError", "msg": ...}
## and {} on success. Writes atomically (.json.tmp + rename) after validation,
## so an invalid write never touches the existing file.
static func save_config(cfg) -> Variant:
	if typeof(cfg) != TYPE_DICTIONARY:
		return _value_error("Invalid configuration")
	var config: Dictionary = cfg
	var path_v: Variant = config.get("path", null)
	if path_v == null:
		return _value_error("Config must be bound to a path by load_config")
	var ws: Variant = config.get("window_scale", null)
	var tl: Variant = config.get("time_lag", null)
	var snd: Variant = config.get("sound", null)
	var dbg: Variant = config.get("debug", null)
	if (
		typeof(ws) != TYPE_INT
		or not (1 <= int(ws) and int(ws) <= 3)
		or typeof(tl) != TYPE_INT
		or not (0 <= int(tl) and int(tl) <= 9)
		or typeof(snd) != TYPE_BOOL
		or typeof(dbg) != TYPE_BOOL
	):
		return _value_error("Invalid configuration")
	if typeof(path_v) != TYPE_STRING:
		return _value_error("Config must be bound to a path by load_config")
	var path := str(path_v)
	var values := {
		"window_scale": int(ws),
		"time_lag": int(tl),
		"sound": bool(snd),
		"debug": bool(dbg),
	}
	var dumped: Array = json_dumps_indent2(values)
	if not bool(dumped[0]):
		return _value_error(str(dumped[1]))
	var payload := str(dumped[1]) + "\n"
	var parent := path.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var temp := path + ".tmp"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return {"__err__": "OSError", "msg": "%s: cannot write config" % path.get_file()}
	f.store_string(payload)
	var write_err := f.get_error()
	f.close()
	if write_err != OK:
		DirAccess.remove_absolute(temp)
		return {"__err__": "OSError", "msg": "%s: cannot write config" % path.get_file()}
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return {"__err__": "OSError", "msg": "%s: cannot replace config" % path.get_file()}
	return {}


## Recursive directory removal shared by sim_cli's temporary home and the test
## harnesses: missing or unopenable paths are a no-op; directories recurse,
## files are removed individually, then the directory itself.
static func remove_tree(path: String) -> void:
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
				remove_tree(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


# --- internals -----------------------------------------------------------


static func _value_error(msg: String) -> Dictionary:
	return {"__err__": "ValueError", "msg": msg}


static func _expand_user(path: String) -> String:
	if path == "~" or path.begins_with("~/"):
		var home_env := OS.get_environment("HOME")
		if home_env == "":
			return path
		if path == "~":
			return home_env
		return home_env + path.substr(1)
	return path


static func _normalize_home(path: String) -> String:
	var out := path
	while out.length() > 1 and out.ends_with("/") and not out.ends_with("://"):
		out = out.substr(0, out.length() - 1)
	return out


## JSON-boundary thaw: CPython's json.loads yields ints for integer literals
## while Godot's parser types every number as float; snap integral floats back
## to int so config values (and, via SaveIO, save documents) compare exactly.
static func _thaw_json(value: Variant) -> Variant:
	match typeof(value):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in value:
				out[k] = _thaw_json(value[k])
			return out
		TYPE_ARRAY:
			var list: Array = []
			for v in value:
				list.append(_thaw_json(v))
			return list
		TYPE_FLOAT:
			return int(value) if value == floor(value) else value
		_:
			return value


## CPython json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False)
## (saveio.py's _write; config saving uses the same indent=2 layout over
## scalar-only values). Returns [true, text] or [false, error_message].
## Dictionary key order is insertion order (no sort); empty containers render
## inline ("{}"/"[]"); nested lines are indented two spaces per level.
static func json_dumps_indent2(value: Variant) -> Array:
	return _dump_value(value, "")


static func _dump_value(value: Variant, indent: String) -> Array:
	match typeof(value):
		TYPE_NIL:
			return [true, "null"]
		TYPE_BOOL:
			return [true, "true" if bool(value) else "false"]
		TYPE_INT:
			return [true, str(int(value))]
		TYPE_FLOAT:
			var f := float(value)
			if is_nan(f) or is_inf(f):
				var kind := "nan" if is_nan(f) else ("inf" if f > 0.0 else "-inf")
				return [false, "Out of range float values are not JSON compliant: " + kind]
			return [true, str(f)]
		TYPE_STRING:
			return [true, _quote_json(str(value))]
		TYPE_ARRAY:
			var list: Array = value
			if list.is_empty():
				return [true, "[]"]
			var child := indent + "  "
			var parts := PackedStringArray()
			for item in list:
				var res: Array = _dump_value(item, child)
				if not bool(res[0]):
					return res
				parts.append(child + str(res[1]))
			return [true, "[\n" + ",\n".join(parts) + "\n" + indent + "]"]
		TYPE_DICTIONARY:
			var dict: Dictionary = value
			if dict.is_empty():
				return [true, "{}"]
			var child := indent + "  "
			var parts := PackedStringArray()
			for key in dict:
				var kres: Array = _dump_key(key)
				if not bool(kres[0]):
					return kres
				var vres: Array = _dump_value(dict[key], child)
				if not bool(vres[0]):
					return vres
				parts.append(child + str(kres[1]) + ": " + str(vres[1]))
			return [true, "{\n" + ",\n".join(parts) + "\n" + indent + "}"]
		_:
			return [false, "Object of type %d is not JSON serializable" % typeof(value)]


## CPython json.dumps key coercion: str kept; int/float/bool/None stringified.
static func _dump_key(key: Variant) -> Array:
	match typeof(key):
		TYPE_STRING:
			return [true, _quote_json(str(key))]
		TYPE_INT:
			return [true, _quote_json(str(int(key)))]
		TYPE_BOOL:
			return [true, _quote_json("true" if bool(key) else "false")]
		TYPE_NIL:
			return [true, _quote_json("null")]
		TYPE_FLOAT:
			var f := float(key)
			if is_nan(f) or is_inf(f):
				return [false, "Out of range float values are not JSON compliant: nan"]
			return [true, _quote_json(str(f))]
		_:
			return [false, "keys must be str, int, float, bool or None, not %d" % typeof(key)]


## CPython's ESCAPE table with ensure_ascii=False: only ", \ and control
## chars < 0x20 are escaped; 0x7f and all non-ASCII pass through as UTF-8.
static func _quote_json(s: String) -> String:
	var out := "\""
	for i in s.length():
		var code := s.unicode_at(i)
		match code:
			0x22:
				out += "\\\""
			0x5C:
				out += "\\\\"
			0x08:
				out += "\\b"
			0x0C:
				out += "\\f"
			0x0A:
				out += "\\n"
			0x0D:
				out += "\\r"
			0x09:
				out += "\\t"
			_:
				if code < 0x20:
					out += "\\u%04x" % code
				else:
					out += s[i]
	out += "\""
	return out

# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/platform/saveio.py (WP-1.6 / spec §6.4): local JSON
## slots and member exports.
##
## Error convention: Python raises SaveError; the port returns the
## Errors.save record (identical messages) — read_slot/restore_member/
## write_slot/backup_member return the result on success, erase_all returns
## null on success. Validators are Callables returning an error record (or
## anything else on success), injected exactly like Python's `validator=`
## keyword (default: the structural validators in this file).
##
## JSON boundary: CPython json.loads yields ints for integer literals while
## Godot's parser types every number as float, so _read snaps integral floats
## back to int (same convention as the engine's content thaw). Writes go
## through Paths.json_dumps_indent2 (CPython indent=2, insertion key order,
## ensure_ascii=False, allow_nan=False) + "\n", atomically (.json.tmp +
## DirAccess.rename_absolute) after serialization and validation complete.
class_name SaveIO
extends RefCounted

const Errors := preload("res://sim/errors.gd")
const Paths := preload("res://platform/paths.gd")
const SimTypes := preload("res://sim/types.gd")

const BACKUP_NAME_RE := "^(?:member(?:[1-9]|[12][0-9]|30)\\.json)$"


static func is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## The save-document serializer (CPython json.dumps(indent=2, ensure_ascii=False,
## allow_nan=False)); exposed for transport-contract tests. Returns
## [true, text] or [false, error_message].
static func dumps_pretty(value: Variant) -> Array:
	return Paths.json_dumps_indent2(value)


## Port of validate_structure(doc): returns {} or a SaveError record.
static func validate_structure(doc) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return Errors.save("save must be an object")
	var d: Dictionary = doc
	var schema: Variant = d.get("schema_version", null)
	if typeof(schema) != TYPE_INT or int(schema) != SimTypes.SCHEMA_VERSION:
		return Errors.save("unsupported schema_version (expected 1)")
	for pair in [
		["rng_state", TYPE_DICTIONARY],
		["tick", TYPE_INT],
		["clock_days", TYPE_INT],
		["roster", TYPE_ARRAY],
		["expedition", TYPE_DICTIONARY],
		["world", TYPE_DICTIONARY],
		["treasury", TYPE_INT],
		["config_echo", TYPE_DICTIONARY],
	]:
		if typeof(d.get(pair[0], null)) != pair[1]:
			return Errors.save("invalid or missing " + str(pair[0]))
	if (
		int(d["tick"]) < 0
		or int(d["clock_days"]) < 0
		or not (0 <= int(d["treasury"]) and int(d["treasury"]) <= 65000)
	):
		return Errors.save("save counter or treasury out of range")
	if (d["roster"] as Array).size() > 30:
		return Errors.save("roster exceeds 30 slots")
	var world: Dictionary = d["world"]
	for pair in [
		["site_states", TYPE_DICTIONARY],
		["one_time_flags", TYPE_DICTIONARY],
		["infamy", TYPE_INT],
		["milestone", TYPE_INT],
		["quest_score", TYPE_INT],
	]:
		if typeof(world.get(pair[0], null)) != pair[1]:
			return Errors.save("invalid or missing world." + str(pair[0]))
	return {}


## Port of saveio.validate_member(doc): structural member check (distinct from
## persistence.validate_member / SimTypes.validate_member, with its own
## messages: id 1..30, missing-field list). Returns {} or a SaveError record.
static func validate_member(doc) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return Errors.save("member must be an object")
	var m: Dictionary = doc
	var missing: Array = []
	for field in SimTypes.MEMBER_FIELDS:
		if not m.has(field):
			missing.append(str(field))
	if not missing.is_empty():
		missing.sort()
		return Errors.save("member missing fields: " + ", ".join(missing))
	for pair in SimTypes.MEMBER_SCALARS:
		var key: String = pair[0]
		if not m.has(key):
			continue
		if typeof(m[key]) != pair[1]:
			return Errors.save("invalid member." + key)
	if (
		not (1 <= int(m["id"]) and int(m["id"]) <= 30)
		or not (0 <= int(m["credit"]) and int(m["credit"]) <= 65000)
	):
		return Errors.save("member id or credit out of range")
	if not (1 <= int(m["level"]) and int(m["level"]) <= 20):
		return Errors.save("member level out of range")
	if typeof(m["items"]) != TYPE_ARRAY or (m["items"] as Array).size() > 9:
		return Errors.save("member kit exceeds 9 items or is invalid")
	return {}


## Port of write_slot(slot, doc, *, paths, validator=validate_structure).
## Returns the written path String or a SaveError record.
static func write_slot(slot, doc, paths, validator: Callable = Callable()) -> Variant:
	var slot_path: Variant = _slot_path(paths, slot)
	if is_error(slot_path):
		return slot_path
	var verdict: Dictionary = validate_structure(doc)
	if not verdict.is_empty():
		return verdict
	var checked: Variant = _run_validator(validator, doc, false)
	if is_error(checked):
		return checked
	return _write(str(slot_path), doc)


## Port of read_slot(slot, *, paths, validator=validate_structure).
## Returns the document Dictionary or a SaveError record.
static func read_slot(slot, paths, validator: Callable = Callable()) -> Variant:
	var slot_path: Variant = _slot_path(paths, slot)
	if is_error(slot_path):
		return slot_path
	var doc: Variant = _read(str(slot_path))
	if is_error(doc):
		return doc
	var verdict: Dictionary = validate_structure(doc)
	if not verdict.is_empty():
		return verdict
	var checked: Variant = _run_validator(validator, doc, false)
	if is_error(checked):
		return checked
	return doc


## Port of list_slots(*, paths): five SlotInfo dictionaries.
static func list_slots(paths) -> Array:
	var out: Array = []
	for slot in range(5):
		var path: String = paths.saves.path_join("slot%d.json" % slot)
		out.append({
			"slot": slot,
			"exists": FileAccess.file_exists(path),
			"label": "Autosave" if slot == 0 else "Slot %d" % slot,
		})
	return out


## Port of backup_member(m, *, paths, validator=validate_member).
## Returns the written path String or a SaveError record.
static func backup_member(m, paths, validator: Callable = Callable()) -> Variant:
	var verdict: Dictionary = validate_member(m)
	if not verdict.is_empty():
		return verdict
	var checked: Variant = _run_validator(validator, m, true)
	if is_error(checked):
		return checked
	var path: String = paths.backups.path_join("member%d.json" % int(m["id"]))
	return _write(path, {"schema_version": SimTypes.SCHEMA_VERSION, "member": m})


## Port of restore_member(name, *, paths, validator=validate_member).
## Returns the member Dictionary or a SaveError record.
static func restore_member(name, paths, validator: Callable = Callable()) -> Variant:
	if typeof(name) != TYPE_STRING or not _valid_backup_name(str(name)):
		return Errors.save("backup filename must be member1.json..member30.json")
	var path: String = paths.backups.path_join(str(name))
	if _is_symlink(path):
		return Errors.save("backup symlinks are not supported")
	var doc: Variant = _read(path)
	if is_error(doc):
		return doc
	var schema: Variant = (doc as Dictionary).get("schema_version", null)
	if typeof(schema) != TYPE_INT or int(schema) != SimTypes.SCHEMA_VERSION:
		return Errors.save("unsupported backup schema_version")
	var member: Variant = (doc as Dictionary).get("member", null)
	var verdict: Dictionary = validate_member(member)
	if not verdict.is_empty():
		return verdict
	var checked: Variant = _run_validator(validator, member, true)
	if is_error(checked):
		return checked
	return member


## Port of erase_all(confirm, *, paths): active slots only erase on the bool
## literal True; member exports are separate storage (FR-SAV-003).
## Returns null on success or a SaveError record on an unlink failure.
static func erase_all(confirm, paths) -> Variant:
	if typeof(confirm) != TYPE_BOOL or not bool(confirm):
		return null
	for slot in range(5):
		var slot_path: Variant = _slot_path(paths, slot)
		if is_error(slot_path):
			return slot_path
		var path := str(slot_path)
		if FileAccess.file_exists(path):
			var err := DirAccess.remove_absolute(path)
			if err != OK:
				return Errors.save("%s: cannot erase: error %d" % [path.get_file(), err])
	return null


# --- internals -----------------------------------------------------------


## Python's validator seam: a callable raising is the failure; the port's
## record-returning callables signal failure with an error record. When no
## validator is injected the default structural validator runs (Python's
## default keyword argument is validate_structure / validate_member).
static func _run_validator(validator: Callable, value: Variant, default_member: bool) -> Variant:
	if validator.is_valid():
		var res: Variant = validator.call(value)
		if is_error(res):
			return res
		return {}
	if default_member:
		var verdict: Dictionary = validate_member(value)
		if not verdict.is_empty():
			return verdict
	else:
		var verdict: Dictionary = validate_structure(value)
		if not verdict.is_empty():
			return verdict
	return {}


static func _slot_path(paths, slot) -> Variant:
	if typeof(slot) != TYPE_INT or int(slot) < 0 or int(slot) > 4:
		return Errors.save("slot must be an integer in 0..4")
	return paths.saves.path_join("slot%d.json" % int(slot))


static func _valid_backup_name(name: String) -> bool:
	var re := RegEx.new()
	if re.compile(BACKUP_NAME_RE) != OK:
		return false
	var matched := re.search(name)
	return (
		matched != null
		and matched.get_start() == 0
		and matched.get_end() == name.length()
	)


## Python Path.is_symlink(): DirAccess.is_link is an instance method; open the
## parent directory and test the file name entry. Missing parent -> false.
static func _is_symlink(path: String) -> bool:
	var parent := path.get_base_dir()
	if parent == "" or not DirAccess.dir_exists_absolute(parent):
		return false
	var dir := DirAccess.open(parent)
	if dir == null:
		return false
	return dir.is_link(path.get_file())


## Port of _read(path): returns the parsed+thawed document Dictionary or a
## SaveError record. The "<name>: cannot read JSON: " prefix is the contract;
## the parser detail after it is Godot's (CPython's json exception text has no
## Godot equivalent — same stable-prefix precedent as contentload.gd).
static func _read(path: String) -> Variant:
	var name := path.get_file()
	if not FileAccess.file_exists(path):
		return Errors.save("%s: cannot read JSON: no such file" % name)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return Errors.save("%s: cannot read JSON: cannot open file" % name)
	var text := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return Errors.save(
			"%s: cannot read JSON: %s at line %d" % [
				name, parser.get_error_message(), parser.get_error_line()
			]
		)
	var doc: Variant = Paths._thaw_json(parser.get_data())
	if typeof(doc) != TYPE_DICTIONARY:
		return Errors.save("%s: document must be an object" % name)
	return doc


## Port of _write(path, doc): serialize first, then mkdir parents, write the
## .json.tmp sibling and rename it over the target (atomic replace). Returns
## the path String or a SaveError record (temp removed on failure).
static func _write(path: String, doc: Dictionary) -> Variant:
	var name := path.get_file()
	var dumped: Array = Paths.json_dumps_indent2(doc)
	if not bool(dumped[0]):
		return Errors.save("%s: cannot write JSON: %s" % [name, str(dumped[1])])
	var payload := str(dumped[1]) + "\n"
	var parent := path.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var temp := path + ".tmp"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return Errors.save("%s: cannot write JSON: cannot open temp file" % name)
	f.store_string(payload)
	var write_err := f.get_error()
	f.close()
	if write_err != OK:
		DirAccess.remove_absolute(temp)
		return Errors.save("%s: cannot write JSON: write failed" % name)
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return Errors.save("%s: cannot write JSON: rename failed" % name)
	return path

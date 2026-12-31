# Version: 0.2.0 | 2026-12-31
## Persistence + slot/backup I/O tests ported from tests/test_saveio.py and
## tests/test_config.py (Task 11), plus the cross-engine fixture checks:
## Godot loads/validates/restores the Python-oracle save fixture, and Godot's
## re-serialization of the restored state byte-matches the Python file.
##
## Error convention: saveio/persistence functions return either a result or
## an error record ({__err__: "SaveError", msg: ...}); _err_msg mirrors the
## Python oracle's pytest.raises(SaveError, match=...).
extends "res://tests/harness/base_test.gd"

const CradleEngine := preload("res://sim/engine.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const Errors := preload("res://sim/errors.gd")
const Paths := preload("res://platform/paths.gd")
const Persistence := preload("res://sim/persistence.gd")
const Rng := preload("res://sim/rng.gd")
const SaveIO := preload("res://platform/saveio.gd")
const State := preload("res://sim/state.gd")


# --- helpers ---------------------------------------------------------------

func _is_err(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _err_msg(v: Variant) -> String:
	if not _is_err(v):
		return "<not an error record: " + str(v) + ">"
	return str((v as Dictionary).get("msg", ""))


func _err_kind(v: Variant) -> String:
	if not _is_err(v):
		return "<not an error record: " + str(v) + ">"
	return str((v as Dictionary).get("__err__", ""))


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


## Fresh absolute home for one test (mirrors the Python cradle_home fixture).
func _home(name: String) -> String:
	var rel := "user://t11_saveio/" + name
	_remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _paths(home: String) -> Paths:
	return Paths.new(home, "res://content")


func _write_text(path: String, text: String) -> void:
	var parent := path.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _read_bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func _envelope() -> Dictionary:
	# Spec §6.4 structural transport only; ported verbatim from test_saveio.py.
	return {
		"schema_version": 1,
		"rng_state": {},
		"tick": 0,
		"clock_days": 0,
		"roster": [],
		"expedition": {},
		"treasury": 0,
		"config_echo": {},
		"world": {
			"site_states": {},
			"one_time_flags": {},
			"infamy": 0,
			"milestone": 0,
			"quest_score": 0,
		},
	}


func _fixture_text() -> String:
	return FileAccess.get_file_as_string("res://tests/fixtures/python_save.json")


func _fixture_regs() -> Dictionary:
	return ContentLoad.load_all("res://content")


## The fixture save read through SaveIO with the full validator bound to regs.
func _fixture_doc(tag: String = "fixture_doc") -> Dictionary:
	var home := _home(tag)
	var paths := _paths(home)
	_write_text(paths.saves.path_join("slot1.json"), _fixture_text())
	var regs := _fixture_regs()
	var validator := func(doc): return Persistence.validate(doc, regs)
	var doc: Variant = SaveIO.read_slot(1, paths, validator)
	if typeof(doc) != TYPE_DICTIONARY or _is_err(doc):
		return {}
	return doc


func _dispatch(e, verb: String, args: Dictionary = {}) -> Array:
	return e.dispatch({"verb": verb, "actor": null, "args": args.duplicate(true)})


func _kind_count(evs: Array, kind: String) -> int:
	var n := 0
	for ev in evs:
		if ev["kind"] == kind:
			n += 1
	return n


# --- saveio.py oracle tests (tests/test_saveio.py) --------------------------

func test_slot_json_transport() -> void:
	# WP-1.6: JSON serialization, slot naming, read/write ports.
	var paths := _paths(_home("transport"))
	var doc := _envelope()
	var target: Variant = SaveIO.write_slot(1, doc, paths)
	t.is_true(typeof(target) == TYPE_STRING, "write_slot returns the path")
	t.eq(target, paths.saves.path_join("slot1.json"), "slot file path")
	t.eq(SaveIO.read_slot(1, paths), doc, "round-trip equality")
	var text := _read_text(str(target))
	t.is_true(text.contains('\n  "schema_version"'), "indented JSON, insertion order")
	t.is_true(text.ends_with("\n"), "trailing newline (json.dumps + newline)")
	var slots := SaveIO.list_slots(paths)
	t.eq(slots.size(), 5, "five slots")
	var exists: Array = []
	var labels: Array = []
	for info in slots:
		exists.append(info["exists"])
		labels.append(info["label"])
	t.eq(exists, [false, true, false, false, false], "slot 1 exists, others do not")
	t.eq(labels, ["Autosave", "Slot 1", "Slot 2", "Slot 3", "Slot 4"], "slot labels")
	# Atomic replace: writing the same slot again replaces the old document
	# (rename-over-existing) with no .tmp residue.
	var doc2 := _envelope()
	doc2["tick"] = 3
	var target2: Variant = SaveIO.write_slot(1, doc2, paths)
	t.eq(target2, target, "second write targets the same slot")
	t.eq(SaveIO.read_slot(1, paths), doc2, "slot now holds the replacement document")
	t.is_true(not FileAccess.file_exists(str(target) + ".tmp"), "no temp file residue")


func test_slot_identifiers_are_not_paths() -> void:
	# Doc 1 §7-3: reject path traversal and non-integer slots.
	var paths := _paths(_home("slot_ids"))
	for slot in ["../slot1", "1", true, -1, 5, null]:
		var res: Variant = SaveIO.write_slot(slot, _envelope(), paths)
		t.is_true(_is_err(res), "slot " + str(slot) + ": rejected")
		t.eq(_err_kind(res), "SaveError", "slot " + str(slot) + ": SaveError")
		t.eq(_err_msg(res), "slot must be an integer in 0..4", "slot " + str(slot) + ": message")
		# read_slot goes through the same guard.
		var rres: Variant = SaveIO.read_slot(slot, paths)
		t.eq(_err_msg(rres), "slot must be an integer in 0..4", "read slot " + str(slot))
	t.is_true(
		not DirAccess.dir_exists_absolute(paths.saves),
		"rejected slots never create the saves directory"
	)


func test_corrupt_slot_is_save_error() -> void:
	# Spec §11: malformed save is a load failure, never partially applied.
	var cases := [
		["{", "cannot read JSON"],
		["[]", "document must be an object"],
		["{}", "unsupported schema_version (expected 1)"],
		['{"schema_version": 999}', "unsupported schema_version (expected 1)"],
	]
	var i := 0
	for case in cases:
		var paths := _paths(_home("corrupt_" + str(i)))
		i += 1
		var path := paths.saves.path_join("slot0.json")
		DirAccess.make_dir_recursive_absolute(paths.saves)
		_write_text(path, str(case[0]))
		var res: Variant = SaveIO.read_slot(0, paths)
		t.eq(_err_kind(res), "SaveError", str(case[0]) + ": SaveError")
		t.is_true(
			_err_msg(res).contains(str(case[1])),
			str(case[0]) + ": message contains '" + str(case[1]) + "' (got " + _err_msg(res) + ")"
		)
		t.eq(_read_text(path), str(case[0]), str(case[0]) + ": file untouched")


func test_validator_failure_preserves_old_slot() -> void:
	# WP-1.6 / WP-3.1 seam: semantic validation must run before writes.
	var paths := _paths(_home("validator_fail"))
	var target: Variant = SaveIO.write_slot(1, _envelope(), paths)
	var before := _read_bytes(str(target))
	var reject := func(doc): return Errors.save("semantic rejection")
	var wres: Variant = SaveIO.write_slot(1, _envelope(), paths, reject)
	t.eq(_err_kind(wres), "SaveError", "write rejects with SaveError")
	t.is_true(_err_msg(wres).contains("semantic rejection"), "write rejection message")
	var rres: Variant = SaveIO.read_slot(1, paths, reject)
	t.eq(_err_kind(rres), "SaveError", "read rejects with SaveError")
	t.is_true(_err_msg(rres).contains("semantic rejection"), "read rejection message")
	t.eq(_read_bytes(str(target)), before, "old slot bytes preserved")
	t.is_true(
		not FileAccess.file_exists(str(target) + ".tmp"), "no temp file left behind"
	)


func test_invalid_json_value_preserves_old_slot() -> void:
	# C-4: unsupported JSON values cannot truncate a previous save.
	var paths := _paths(_home("invalid_json"))
	var target: Variant = SaveIO.write_slot(1, _envelope(), paths)
	var before := _read_bytes(str(target))
	var bad := _envelope()
	bad["config_echo"] = {"bad": NAN}
	var res: Variant = SaveIO.write_slot(1, bad, paths)
	t.eq(_err_kind(res), "SaveError", "NaN fails serialization with SaveError")
	t.is_true(_err_msg(res).contains("cannot write JSON"), "write error prefix")
	t.eq(_read_bytes(str(target)), before, "old slot bytes preserved")
	t.is_true(
		not FileAccess.file_exists(str(target) + ".tmp"), "no temp file left behind"
	)


func test_backup_traversal_rejected() -> void:
	# FR-SAV-003 / Doc 1 §7-3: exports use a closed filename vocabulary.
	var paths := _paths(_home("backup_traversal"))
	var names := [
		"../member1.json",
		"/tmp/member1.json",
		"member0.json",
		"member31.json",
		"member01.json",
		"member1.json/other",
		"member1\\other.json",
	]
	for name in names:
		var res: Variant = SaveIO.restore_member(name, paths)
		t.eq(_err_kind(res), "SaveError", name + ": SaveError")
		t.is_true(
			_err_msg(res).contains("filename"), name + ": message mentions filename"
		)
		t.eq(
			_err_msg(res),
			"backup filename must be member1.json..member30.json",
			name + ": exact message"
		)


func test_corrupt_backup_and_symlink() -> void:
	# FR-SAV-003: read validation before handing a member to the engine.
	var paths := _paths(_home("corrupt_backup"))
	DirAccess.make_dir_recursive_absolute(paths.backups)
	var backup := paths.backups.path_join("member1.json")
	_write_text(backup, '{"schema_version": 1, "member": {}}')
	var res: Variant = SaveIO.restore_member("member1.json", paths)
	t.eq(_err_kind(res), "SaveError", "empty member rejected")
	t.is_true(_err_msg(res).contains("missing fields"), "message mentions missing fields")
	t.is_true(
		_err_msg(res).begins_with(
			"member missing fields: age_days, attrs, body, creation_attr_sum, credit, decline_applied,"
		),
		"sorted missing-field list"
	)
	var link := paths.backups.path_join("member2.json")
	var da := DirAccess.open(paths.backups)
	var link_err := da.create_link(backup, link)
	t.eq(link_err, OK, "test setup: symlink created")
	var lres: Variant = SaveIO.restore_member("member2.json", paths)
	t.eq(_err_kind(lres), "SaveError", "symlink rejected")
	t.is_true(_err_msg(lres).contains("symlink"), "message mentions symlink")
	t.eq(_err_msg(lres), "backup symlinks are not supported", "exact symlink message")
	# Valid backup round-trip through saveio (default structural validators).
	var doc := _fixture_doc("corrupt_backup_doc")
	var member: Dictionary = doc["roster"][0]
	var bres: Variant = SaveIO.backup_member(member, paths)
	t.eq(bres, paths.backups.path_join("member1.json"), "backup path")
	var rmember: Variant = SaveIO.restore_member("member1.json", paths)
	t.eq(rmember, member, "backup round-trips the member")
	var text := _read_text(str(bres))
	t.is_true(text.contains('\n  "schema_version": 1,'), "backup document format")
	t.is_true(text.contains('\n  "member": {'), "member follows schema_version")


func test_erase_requires_literal_confirmation_and_preserves_backups() -> void:
	# FR-SES-004 / FR-SAV-003: active saves erase only on True; exports survive.
	var paths := _paths(_home("erase"))
	var target: Variant = SaveIO.write_slot(0, _envelope(), paths)
	DirAccess.make_dir_recursive_absolute(paths.backups)
	var backup := paths.backups.path_join("member1.json")
	_write_text(backup, "separate export")
	for declined in [false, null, 1, "yes"]:
		var res: Variant = SaveIO.erase_all(declined, paths)
		t.is_true(not _is_err(res), "declined " + str(declined) + ": no error")
		t.is_true(FileAccess.file_exists(str(target)), "declined " + str(declined) + ": slot survives")
	var erased: Variant = SaveIO.erase_all(true, paths)
	t.is_true(not _is_err(erased), "confirmed erase succeeds")
	t.is_true(not FileAccess.file_exists(str(target)), "confirmed erase removes the slot")
	t.is_true(FileAccess.file_exists(backup), "confirmed erase preserves backups")
	# Erasing again with no slot files is a no-op (unlink missing_ok).
	var again: Variant = SaveIO.erase_all(true, paths)
	t.is_true(not _is_err(again), "erasing missing slots is fine")


# --- config.py oracle tests (tests/test_config.py) --------------------------

func test_paths_precedence() -> void:
	# Spec §4 / WP-1.1: explicit CRADLE_HOME wins; path resolution is read-only.
	var home := _home("paths_precedence")
	var paths := Paths.resolve_paths({"CRADLE_HOME": home})
	t.eq(paths.home, home, "home comes from CRADLE_HOME")
	t.eq(paths.content, "res://content", "content lives at res://content")
	t.eq(paths.config, home.path_join("config.json"), "config path")
	t.eq(paths.saves, home.path_join("saves"), "saves path")
	t.eq(paths.backups, home.path_join("backups"), "backups path")
	t.eq(paths.logs, home.path_join("logs"), "logs path")
	t.is_true(not DirAccess.dir_exists_absolute(paths.saves), "resolution creates no dirs")
	# Godot mapping of Python's ./userdata fallback: user:// user-data dir.
	var fallback := Paths.resolve_paths({})
	t.eq(fallback.home, "user://", "no CRADLE_HOME falls back to user://")
	t.eq(fallback.content, "res://content", "fallback content path")


func test_config_default_recovery() -> void:
	# Spec §4 / §11: malformed config does not prevent startup.
	var contents := [
		"{",
		"[]",
		"null",
		"42",
		"{}",
		'{"window_scale": true, "time_lag": 10, "sound": 1, "debug": "true"}',
	]
	var i := 0
	for text in contents:
		var path := _home("config_defaults_" + str(i)).path_join("config.json")
		i += 1
		_write_text(path, text)
		var cfg: Dictionary = Paths.load_config(path, {})
		t.eq(cfg["window_scale"], 1, text + ": window_scale default")
		t.eq(cfg["time_lag"], 4, text + ": time_lag default")
		t.eq(cfg["sound"], true, text + ": sound default")
		t.eq(cfg["debug"], false, text + ": debug default")
		t.eq(cfg["path"], path, text + ": config remembers its path")


func test_config_roundtrip_and_debug_override() -> void:
	# D-2 / spec §4: sound persists; CRADLE_DEBUG=1 overrides.
	var home := _home("config_roundtrip")
	var path := home.path_join("settings").path_join("config.json")
	var cfg: Dictionary = Paths.load_config(path, {})
	cfg["window_scale"] = 3
	cfg["time_lag"] = 0
	cfg["sound"] = false
	var saved: Variant = Paths.save_config(cfg)
	t.is_true(not _is_err(saved), "save_config succeeds")
	var loaded: Dictionary = Paths.load_config(path, {"CRADLE_DEBUG": "1"})
	t.eq(loaded["window_scale"], 3, "window_scale round-trips")
	t.eq(loaded["time_lag"], 0, "time_lag round-trips")
	t.eq(loaded["sound"], false, "sound round-trips")
	t.eq(loaded["debug"], true, "CRADLE_DEBUG=1 overrides debug")
	t.eq(
		_read_text(path),
		"{\n  \"window_scale\": 3,\n  \"time_lag\": 0,\n  \"sound\": false,\n  \"debug\": false\n}\n",
		"config JSON matches Python json.dumps(indent=2) + newline"
	)
	t.is_true(
		not FileAccess.file_exists(path + ".tmp"), "no config temp file left behind"
	)


func test_config_rejects_bad_write() -> void:
	# Spec §4: invalid writes cannot replace existing config.
	var home := _home("config_bad_write")
	var path := home.path_join("config.json")
	var cfg: Dictionary = Paths.load_config(path, {})
	var saved: Variant = Paths.save_config(cfg)
	t.is_true(not _is_err(saved), "first save succeeds")
	var before := _read_bytes(path)
	var bad := cfg.duplicate(true)
	bad["window_scale"] = 0
	var res: Variant = Paths.save_config(bad)
	t.eq(_err_msg(res), "Invalid configuration", "out-of-range write rejected")
	t.eq(_read_bytes(path), before, "existing config bytes preserved")
	var unbound := {"window_scale": 1, "time_lag": 4, "sound": true, "debug": false, "path": null}
	var ures: Variant = Paths.save_config(unbound)
	t.eq(
		_err_msg(ures),
		"Config must be bound to a path by load_config",
		"unbound config rejected"
	)
	var bad_type := cfg.duplicate(true)
	bad_type["sound"] = 1
	t.eq(_err_msg(Paths.save_config(bad_type)), "Invalid configuration", "type-checked fields")


# --- cross-engine fixture: load, validate, restore, byte parity -------------

func test_python_save_fixture_validates_and_restores() -> void:
	var fixture := _fixture_text()
	t.is_true(fixture.length() > 0, "fixture readable from res://")
	var home := _home("fixture_load")
	var paths := _paths(home)
	_write_text(paths.saves.path_join("slot1.json"), fixture)
	var regs := _fixture_regs()
	t.is_true(not regs.is_empty(), "content pack loaded")
	var validator := func(doc): return Persistence.validate(doc, regs)
	var doc: Variant = SaveIO.read_slot(1, paths, validator)
	t.is_true(not _is_err(doc), "Python save loads + validates in Godot: " + _err_msg(doc))
	t.eq(Persistence.validate(doc, regs), {}, "full validate passes with regs")
	t.eq(Persistence.validate(doc), {}, "full validate passes without regs")
	t.eq(typeof(doc["tick"]), TYPE_INT, "JSON boundary restores ints")
	t.eq(doc["schema_version"], 1, "schema_version 1")
	t.eq(doc["engine"]["roster"].size(), 6, "six mustered members")
	t.eq(doc["rng_state"]["version"], 3, "rng state version")
	t.eq(doc["config_echo"]["version"], "0.2.0", "config_echo carries package version")

	var restored: Variant = Persistence.restore(doc)
	t.is_true(not _is_err(restored), "restore accepts the fixture: " + _err_msg(restored))
	var state: Dictionary = restored["state"]
	t.eq(state["phase"], "post", "restored phase")
	t.eq(state["expedition"]["members"], [1, 2, 3, 4, 5, 6], "restored expedition")
	var rank_keys: Array = state["expedition"]["ranks"].keys()
	rank_keys.sort()
	t.eq(rank_keys, [1, 2, 3, 4, 5, 6], "ranks restore int keys")
	t.eq(typeof(rank_keys[0]), TYPE_INT, "rank key is int in live state")
	# restore is detached from the document.
	state["roster"][0]["name"] = "Mutated"
	t.eq(doc["engine"]["roster"][0]["name"], "Arden", "restored state is a deep copy")


func test_python_save_byte_parity() -> void:
	# Snapshot(restore(fixture)) re-serialized by SaveIO must byte-match the
	# Python-written fixture exactly (key order, indentation, newline).
	var fixture := _fixture_text()
	var doc := _fixture_doc("byte_parity")
	t.is_true(not doc.is_empty(), "fixture loads")
	var restored: Variant = Persistence.restore(doc)
	t.is_true(not _is_err(restored), "fixture restores")
	var rng := Rng.new(999)
	rng.restore(doc["rng_state"])
	var resnap: Dictionary = Persistence.snapshot(restored["state"], rng)
	var dumped: Array = SaveIO.dumps_pretty(resnap)
	t.is_true(bool(dumped[0]), "snapshot serializes: " + str(dumped[1]))
	t.eq(str(dumped[1]) + "\n", fixture, "re-serialized snapshot byte-matches fixture")
	# And through the real write path: slot2 bytes equal the fixture bytes.
	var home := _home("byte_parity_write")
	var paths := _paths(home)
	var regs := _fixture_regs()
	var validator := func(d): return Persistence.validate(d, regs)
	var wres: Variant = SaveIO.write_slot(2, resnap, paths, validator)
	t.is_true(not _is_err(wres), "write_slot accepts resnapshot: " + _err_msg(wres))
	t.eq(
		_read_text(paths.saves.path_join("slot2.json")),
		fixture,
		"written slot2 file byte-matches the Python fixture"
	)
	var reread: Variant = SaveIO.read_slot(2, paths, validator)
	t.eq(reread, doc, "re-read equals the original document")


# --- engine wiring: real sinks, continue/save/backup/restore -----------------

func test_engine_loads_python_save_and_continues() -> void:
	var home := _home("engine_continue")
	var paths := _paths(home)
	_write_text(paths.saves.path_join("slot1.json"), _fixture_text())
	var e: CradleEngine = CradleEngine.build_engine(7, home)
	t.eq(e.s["phase"], "boot", "build_engine starts in the boot placeholder")
	var evs: Array = _dispatch(e, "session.continue", {"slot": 1})
	t.eq(evs.size(), 2, "continue emits menu + state")
	t.eq(evs[0]["kind"], "MENU", "post menu first")
	t.eq(evs[0]["data"]["menu_id"], "post", "post menu id")
	t.eq(evs[1]["kind"], "STATE", "state delta second")
	t.eq(evs[1]["data"], {"continued": 1}, "continued slot echo")
	t.eq(e.s["phase"], "post", "restored phase")
	t.eq(e.s["roster"].size(), 6, "restored roster")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 6], "restored expedition")
	t.eq(e.s["world"]["pos"], [37, 24], "restored world position")
	t.eq(e.s["config_echo"]["version"], "0.2.0", "config_echo version survived")
	var fixture_doc := _fixture_doc("engine_continue_ref")
	t.eq(e.rng.state(), fixture_doc["rng_state"], "rng state (tick/caller/log/internal) restored")
	# A new manual save from the continued state validates and writes.
	var save_evs: Array = _dispatch(e, "session.save", {"slot": 2})
	t.eq(save_evs.size(), 1, "save emits one event")
	t.eq(save_evs[0]["kind"], "SAVE_WRITTEN", "save written event")
	t.eq(
		save_evs[0]["data"]["path"],
		paths.saves.path_join("slot2.json"),
		"event carries the real slot path"
	)
	var regs := _fixture_regs()
	var validator := func(d): return Persistence.validate(d, regs)
	var written: Variant = SaveIO.read_slot(2, paths, validator)
	t.is_true(not _is_err(written), "Godot-written save validates: " + _err_msg(written))
	t.eq(written["engine"]["roster"].size(), 6, "Godot save carries the roster")
	t.eq(written["engine"]["phase"], "post", "Godot save is a post snapshot")
	# Corrupting the slot turns continue into an ERROR event, no partial apply.
	_write_text(paths.saves.path_join("slot1.json"), "{")
	_dispatch(e, "session.quit_to_menu")
	var before_state: String = JSON.stringify(e.s)
	var bad_evs: Array = _dispatch(e, "session.continue", {"slot": 1})
	t.eq(bad_evs.size(), 1, "corrupt continue is one ERROR event")
	t.eq(bad_evs[0]["kind"], "ERROR", "corrupt save yields ERROR")
	t.is_true(
		str(bad_evs[0]["data"]["reason"]).contains("cannot read JSON"),
		"reason surfaces the read failure"
	)
	t.eq(JSON.stringify(e.s), before_state, "state untouched after failed load")


func test_engine_save_and_autosave_wiring() -> void:
	var home := _home("engine_save")
	var e: CradleEngine = CradleEngine.build_engine(11, home)
	# Put the placeholder in post phase (directors land later; T10 test style).
	e.s["phase"] = "post"
	var evs: Array = _dispatch(e, "session.save", {"slot": 3})
	t.eq(evs.size(), 1, "one event")
	t.eq(evs[0]["kind"], "SAVE_WRITTEN", "SAVE_WRITTEN")
	var paths := _paths(home)
	t.eq(
		evs[0]["data"]["path"],
		paths.saves.path_join("slot3.json"),
		"real sink path"
	)
	var regs := _fixture_regs()
	var validator := func(d): return Persistence.validate(d, regs)
	var doc: Variant = SaveIO.read_slot(3, paths, validator)
	t.is_true(not _is_err(doc), "engine-written save validates: " + _err_msg(doc))
	t.eq(doc["engine"]["phase"], "post", "saved phase")
	t.eq(doc["config_echo"]["version"], "0.2.0", "config_echo version")
	t.eq(doc["config_echo"]["window_scale"], 1, "config_echo defaults")
	t.eq(doc["rng_state"]["version"], 3, "rng snapshot present")
	# autosave writes slot 0 through the same wired sink.
	var auto: Variant = e.autosave()
	t.is_true(typeof(auto) == TYPE_ARRAY, "autosave returns events")
	t.is_true(FileAccess.file_exists(paths.saves.path_join("slot0.json")), "slot0 written")
	# invalid slot rejected before touching the sink.
	var bad: Array = _dispatch(e, "session.save", {"slot": 0})
	t.eq(bad.size(), 1, "invalid manual slot one event")
	t.eq(bad[0]["kind"], "ERROR", "invalid manual slot is ERROR")


func test_engine_backup_and_restore_flow() -> void:
	var home := _home("engine_backup")
	var paths := _paths(home)
	_write_text(paths.saves.path_join("slot1.json"), _fixture_text())
	var e: CradleEngine = CradleEngine.build_engine(7, home)
	# util.backup is a boot-phase verb with member + slot args.
	var evs: Array = _dispatch(e, "util.backup", {"member": 1, "slot": 1})
	t.eq(evs.size(), 1, "backup emits one event")
	t.eq(evs[0]["kind"], "SAVE_WRITTEN", "backup save_written")
	t.eq(
		evs[0]["data"]["path"],
		paths.backups.path_join("member1.json"),
		"backup path"
	)
	t.is_true(
		FileAccess.file_exists(paths.backups.path_join("member1.json")),
		"backup file written"
	)
	var member: Variant = SaveIO.restore_member(
		"member1.json", paths, Persistence.validate_member
	)
	t.is_true(not _is_err(member), "backup validates: " + _err_msg(member))
	t.eq(member["id"], 1, "backed up member id")
	t.eq(member["name"], "Arden", "backed up member name")
	# Unknown member is a domain rejection, not a crash.
	var unknown: Array = _dispatch(e, "util.backup", {"member": 99, "slot": 1})
	t.eq(unknown.size(), 1, "unknown member one event")
	t.eq(unknown[0]["kind"], "ERROR", "unknown member ERROR")
	# restore into the boot placeholder roster.
	var rest: Array = _dispatch(e, "util.restore", {"filename": "member1.json"})
	t.eq(rest.size(), 1, "restore emits one event")
	t.eq(rest[0]["kind"], "STATE", "restore STATE")
	t.eq(rest[0]["data"], {"restored": 1}, "first free id assigned")
	t.eq(e.s["roster"].size(), 1, "member appended")
	t.eq(e.s["roster"][0]["id"], 1, "restored id")
	t.eq(e.s["roster"][0]["name"], "Arden", "restored name")
	var rest2: Array = _dispatch(e, "util.restore", {"filename": "member1.json"})
	t.eq(rest2[0]["data"], {"restored": 2}, "second restore gets next free id")
	# Traversal filename is rejected with the exact filename guard message.
	var bad: Array = _dispatch(e, "util.restore", {"filename": "../member1.json"})
	t.eq(bad.size(), 1, "bad filename one event")
	t.eq(bad[0]["kind"], "ERROR", "bad filename ERROR")
	t.eq(
		bad[0]["data"]["reason"],
		"backup filename must be member1.json..member30.json",
		"exact guard message (no runtime row: identity)"
	)
	# erase_sink wired: util.new_game_erase(confirm=true) clears slot files;
	# session.new cannot complete until T13 directors land, so inspect the
	# sink directly for the disk effect.
	var erased: Variant = e.erase_sink.call(true)
	t.is_true(not _is_err(erased), "erase sink succeeds")
	t.is_true(
		not FileAccess.file_exists(paths.saves.path_join("slot1.json")),
		"erase removed the slot"
	)
	t.is_true(
		FileAccess.file_exists(paths.backups.path_join("member1.json")),
		"erase preserved the backup"
	)


# --- persistence.validate mutation matrix (message parity) ------------------

func _apply_mutation(kind: String, d: Dictionary) -> void:
	match kind:
		"tick_str":
			d["tick"] = "x"
		"tick_neg":
			d["tick"] = -1
		"tick_mismatch":
			d["tick"] = int(d["tick"]) + 1
		"clock_mismatch":
			d["clock_days"] = int(d["engine"]["clock_days"]) + 1
		"config_mismatch":
			d["config_echo"]["sound"] = not bool(d["config_echo"]["sound"])
		"site_states_mismatch":
			d["world"]["site_states"] = {"site01": {}}
		"infamy_mismatch":
			d["world"]["infamy"] = int(d["world"]["infamy"]) + 1
		"quest_score_mismatch":
			d["world"]["quest_score"] = int(d["world"]["quest_score"]) + 1
		"milestone_mismatch":
			d["world"]["milestone"] = int(d["world"]["milestone"]) + 1
		"phase":
			d["engine"]["phase"] = "trail"
		"engine_schema":
			d["engine"]["schema_version"] = 2
		"invariant_treasury":
			d["engine"]["expedition"]["treasury"] = 65001
		"envelope_treasury":
			d["treasury"] = 65001
		"envelope_roster":
			d["roster"][0]["name"] = "Changed"
		"envelope_expedition":
			d["expedition"]["leg_xp"] = 999
		"member_id_zero":
			d["engine"]["roster"][0]["id"] = 0
			d["roster"] = d["engine"]["roster"].duplicate(true)
		"duplicate_ids":
			d["engine"]["roster"][1]["id"] = 1
			d["roster"] = d["engine"]["roster"].duplicate(true)
		"bad_map":
			d["engine"]["world"]["map_id"] = "bogus"
		"negative_pos":
			d["engine"]["world"]["pos"] = [-1, 0]
		"oob_pos":
			d["engine"]["world"]["pos"] = [75, 0]
		"unknown_carried":
			d["engine"]["roster"][0]["items"][0]["item_id"] = "bogus_item"
			d["roster"] = d["engine"]["roster"].duplicate(true)
		"equipped_not_carried":
			d["engine"]["roster"][0]["in_use"]["ring"] = "ring_1"
			d["roster"] = d["engine"]["roster"].duplicate(true)
		"unknown_found":
			d["engine"]["expedition"]["found_items"] = [
				{"item_id": "bogus_item", "skin": null, "bound": false}
			]
			d["expedition"] = d["engine"]["expedition"].duplicate(true)
		"automata_empty":
			d["engine"]["automata"] = []
		"negative_clock":
			d["engine"]["clock_days"] = -1
			d["clock_days"] = -1
		"bad_rng":
			d["rng_state"] = {}
		"erase_engine":
			d.erase("engine")
		"engine_int":
			d["engine"] = 5
		"erase_engine_expedition":
			d["engine"].erase("expedition")
		"erase_world_sites":
			d["engine"]["world"].erase("sites")
		"erase_world_infamy":
			d["world"].erase("infamy")


func _validate_mutated(
	doc: Dictionary, kind: String, want: String, note: String, regs = null
) -> void:
	var copy: Dictionary = doc.duplicate(true)
	_apply_mutation(kind, copy)
	var res: Variant = Persistence.validate(copy, regs) if regs != null else Persistence.validate(copy)
	t.eq(_err_kind(res), "SaveError", note + ": SaveError record")
	t.eq(_err_msg(res), want, note + ": exact message")


func test_persistence_validation_rejections() -> void:
	var doc := _fixture_doc("validate_matrix")
	t.is_true(not doc.is_empty(), "fixture doc available")
	var regs := _fixture_regs()
	_validate_mutated(doc, "tick_str", "Contradictory save counters/configuration", "tick non-int")
	_validate_mutated(doc, "tick_neg", "Contradictory save counters/configuration", "tick negative")
	_validate_mutated(
		doc, "tick_mismatch", "Contradictory save counters/configuration", "tick mismatch with engine"
	)
	_validate_mutated(
		doc, "clock_mismatch", "Contradictory save counters/configuration", "clock_days mismatch"
	)
	_validate_mutated(
		doc, "config_mismatch", "Contradictory save counters/configuration", "config_echo mismatch"
	)
	_validate_mutated(doc, "site_states_mismatch", "Contradictory saved world", "site_states mismatch")
	_validate_mutated(doc, "infamy_mismatch", "Contradictory saved world", "infamy mismatch")
	_validate_mutated(doc, "quest_score_mismatch", "Contradictory saved world", "quest_score mismatch")
	_validate_mutated(doc, "milestone_mismatch", "Contradictory saved world", "milestone mismatch")
	_validate_mutated(doc, "phase", "Continue requires a post snapshot", "non-post phase")
	_validate_mutated(doc, "engine_schema", "Continue requires a post snapshot", "engine schema_version")
	_validate_mutated(doc, "invariant_treasury", "Invalid save snapshot", "invariant breach (treasury)")
	_validate_mutated(doc, "envelope_treasury", "Contradictory save envelope", "envelope treasury mismatch")
	_validate_mutated(doc, "envelope_roster", "Contradictory save envelope", "envelope roster mismatch")
	_validate_mutated(
		doc, "envelope_expedition", "Contradictory save envelope", "envelope expedition mismatch"
	)
	_validate_mutated(doc, "member_id_zero", "Member range violation", "member range")
	_validate_mutated(doc, "duplicate_ids", "Invalid roster references", "duplicate member ids")
	_validate_mutated(doc, "bad_map", "Invalid map position", "unknown map id")
	_validate_mutated(doc, "negative_pos", "Invalid map position", "negative position")
	_validate_mutated(
		doc, "oob_pos", "Map position out of bounds", "out-of-bounds position with regs", regs
	)
	# Same doc without regs passes the map-bounds check.
	var oob: Dictionary = doc.duplicate(true)
	oob["engine"]["world"]["pos"] = [75, 0]
	t.eq(Persistence.validate(oob), {}, "bounds check only runs with regs")
	_validate_mutated(doc, "unknown_carried", "Unknown carried item", "unknown carried item", regs)
	_validate_mutated(
		doc, "equipped_not_carried", "Equipped item is not carried", "equipped item not carried", regs
	)
	_validate_mutated(doc, "unknown_found", "Unknown found item", "unknown found item", regs)
	_validate_mutated(doc, "automata_empty", "Missing automata", "automata count")
	_validate_mutated(doc, "negative_clock", "Invalid counters", "negative clock_days")
	_validate_mutated(doc, "bad_rng", "Invalid save snapshot", "invalid rng state")
	_validate_mutated(doc, "erase_engine", "Invalid save snapshot", "missing engine")
	_validate_mutated(doc, "engine_int", "Invalid save snapshot", "non-dict engine")
	_validate_mutated(doc, "erase_engine_expedition", "Invalid save snapshot", "missing engine.expedition")
	_validate_mutated(doc, "erase_world_sites", "Invalid save snapshot", "missing engine.world.sites")
	_validate_mutated(doc, "erase_world_infamy", "Invalid save snapshot", "missing world.infamy")
	t.eq(Persistence.validate(null), Errors.save("Invalid save snapshot"), "validate(null)")
	# restore rejects malformed docs instead of partially applying.
	var bad := doc.duplicate(true)
	bad["engine"]["phase"] = "trail"
	var rres: Variant = Persistence.restore(bad)
	t.eq(_err_kind(rres), "SaveError", "restore rejects invalid docs")
	t.eq(_err_msg(rres), "Continue requires a post snapshot", "restore carries validate message")
	# validate (Python parity) does not require expedition.ranks, but restore
	# must reject a save missing it cleanly instead of crashing the engine.
	var no_ranks: Dictionary = doc.duplicate(true)
	no_ranks["expedition"].erase("ranks")
	no_ranks["engine"]["expedition"].erase("ranks")
	t.eq(Persistence.validate(no_ranks), {}, "missing ranks still validates (oracle parity)")
	var nrres: Variant = Persistence.restore(no_ranks)
	t.eq(_err_kind(nrres), "SaveError", "restore rejects missing ranks with SaveError")
	t.eq(_err_msg(nrres), "Invalid save snapshot", "missing ranks restore message")
	var home := _home("validate_no_ranks_continue")
	var paths := _paths(home)
	var w: Variant = SaveIO.write_slot(1, no_ranks, paths)
	t.is_true(not _is_err(w), "malformed save written structurally: " + _err_msg(w))
	var e: CradleEngine = CradleEngine.build_engine(7, home)
	var before: String = JSON.stringify(e.s)
	var evs: Array = _dispatch(e, "session.continue", {"slot": 1})
	t.eq(evs.size(), 1, "continue on missing ranks is a single event")
	t.eq(evs[0]["kind"], "ERROR", "continue on missing ranks is ERROR")
	t.eq(evs[0]["data"]["reason"], "Invalid save snapshot", "missing ranks ERROR reason")
	t.eq(JSON.stringify(e.s), before, "state untouched after missing ranks load")


func test_persistence_snapshot_and_site_helpers() -> void:
	# snapshot deep-copies, stringifies ranks keys at the JSON boundary only.
	var rules := {"automata": [{"id": 1}, {"id": 2}, {"id": 3}]}
	var s: Dictionary = State.new_game(5, rules)
	s["tick"] = 3
	s["roster"] = [{"id": 1, "items": []}]
	s["expedition"]["members"] = [1]
	s["expedition"]["treasury"] = 42
	s["expedition"]["infamy"] = 7
	s["expedition"]["ranks"] = {1: "front"}
	s["world"]["sites"] = {"site01": {"visited": false}}
	s["flags"] = {"door": true}
	s["milestone"] = 2
	s["quest_score"] = 5
	s["config_echo"]["sound"] = false
	var rng := Rng.new(9)
	rng.tick = 2
	rng.caller = "probe"
	var doc: Dictionary = Persistence.snapshot(s, rng)
	t.eq(
		doc.keys(),
		[
			"schema_version",
			"rng_state",
			"tick",
			"clock_days",
			"roster",
			"expedition",
			"world",
			"treasury",
			"config_echo",
			"engine",
		],
		"save document key order matches Python dict(**kwargs)"
	)
	t.eq(
		doc["world"].keys(),
		["site_states", "one_time_flags", "infamy", "milestone", "quest_score"],
		"world envelope key order"
	)
	t.eq(doc["schema_version"], 1, "schema_version const")
	t.eq(doc["expedition"]["ranks"], {"1": "front"}, "ranks keys stringified in snapshot")
	t.eq(doc["engine"]["expedition"]["ranks"], {"1": "front"}, "engine ranks stringified")
	t.eq(s["expedition"]["ranks"].keys(), [1], "live state keeps int keys")
	t.eq(doc["rng_state"]["tick"], 2, "rng state embedded")
	t.eq(doc["rng_state"]["caller"], "probe", "rng caller embedded")
	t.eq(doc["treasury"], 42, "treasury echoed")
	t.eq(doc["world"]["one_time_flags"], {"door": true}, "flags in world envelope")
	t.eq(doc["world"]["site_states"], {"site01": {"visited": false}}, "sites in world envelope")
	# Deep copies: mutating the live state or the doc never crosses over.
	s["roster"][0]["id"] = 99
	t.eq(doc["roster"][0]["id"], 1, "snapshot roster detached from live state")
	doc["config_echo"]["sound"] = true
	t.eq(s["config_echo"]["sound"], false, "snapshot config_echo detached")
	doc["engine"]["world"]["sites"]["site01"]["visited"] = true
	t.eq(s["world"]["sites"]["site01"]["visited"], false, "engine snapshot detached")
	t.eq(doc["world"]["site_states"]["site01"]["visited"], false, "top-level world detached")

	# site_snapshot / site_restore (BR-36: flags stay separate and monotonic).
	var world_state: Dictionary = State.new_game(0, {})
	world_state["world"]["sites"]["site01"] = {
		"visited": true,
		"explored": [[1, 2]],
		"flags": {"a": 1},
		"dead_sets": ["s1"],
		"open_doors": ["d1"],
		"disarmed": ["t1"],
		"gate_open": false,
		"moves": 4,
	}
	world_state["flags"] = {"global": 1}
	Persistence.site_snapshot(world_state, "site01")
	var site: Dictionary = world_state["world"]["sites"]["site01"]
	t.is_true(site.has("saved"), "site_snapshot records the saved copy")
	t.is_true(not site["saved"].has("saved"), "saved copy excludes the saved key")
	t.eq(site["saved"]["moves"], 4, "saved copy holds the live fields")
	site["explored"] = []
	site["moves"] = 0
	Persistence.site_restore(world_state, "site01", "saved")
	t.eq(world_state["world"]["sites"]["site01"]["moves"], 4, "saved mode restores the copy")
	t.eq(world_state["world"]["sites"]["site01"]["explored"], [[1, 2]], "explored restored")
	Persistence.site_restore(world_state, "site01", "original")
	var original: Dictionary = world_state["world"]["sites"]["site01"]
	t.eq(original["explored"], [], "original resets explored")
	t.eq(original["flags"], {}, "original resets site flags")
	t.eq(original["dead_sets"], [], "original resets dead_sets")
	t.eq(original["open_doors"], [], "original resets open_doors")
	t.eq(original["disarmed"], [], "original resets disarmed")
	t.eq(original["visited"], true, "original keeps other site fields")
	t.eq(world_state["flags"], {"global": 1}, "world flags untouched (BR-36)")


# --- saveio structural validation (validate_structure / validate_member) ----

func test_saveio_structural_validation() -> void:
	t.eq(
		SaveIO.validate_structure(null),
		Errors.save("save must be an object"),
		"non-object document"
	)
	var doc := _envelope()
	doc["schema_version"] = 2
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("unsupported schema_version (expected 1)"),
		"schema_version must be 1"
	)
	doc = _envelope()
	doc["schema_version"] = true
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("unsupported schema_version (expected 1)"),
		"bool is not schema_version int"
	)
	doc = _envelope()
	doc.erase("rng_state")
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("invalid or missing rng_state"),
		"missing rng_state"
	)
	doc = _envelope()
	doc["tick"] = "0"
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("invalid or missing tick"),
		"tick type"
	)
	doc = _envelope()
	doc["tick"] = -1
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("save counter or treasury out of range"),
		"negative tick"
	)
	doc = _envelope()
	doc["treasury"] = 65001
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("save counter or treasury out of range"),
		"treasury cap"
	)
	doc = _envelope()
	for i in range(31):
		doc["roster"].append({"id": i + 1})
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("roster exceeds 30 slots"),
		"roster cap"
	)
	doc = _envelope()
	doc["world"]["infamy"] = "0"
	t.eq(
		SaveIO.validate_structure(doc),
		Errors.save("invalid or missing world.infamy"),
		"world field type"
	)

	# saveio.validate_member (structural, distinct from persistence.validate_member)
	var fixture := _fixture_doc("structural_member")
	var member: Dictionary = fixture["roster"][0]
	t.eq(SaveIO.validate_member(member), {}, "valid fixture member passes structural check")
	t.eq(
		SaveIO.validate_member("x"),
		Errors.save("member must be an object"),
		"non-object member"
	)
	t.eq(
		SaveIO.validate_member({}),
		Errors.save(
			"member missing fields: age_days, attrs, body, creation_attr_sum, credit, decline_applied, feats, frozen, hp_cur, hp_max, id, in_use, items, level, luck, mp_cur, mp_max, name, profession, resident_post, rites, skills, slots_left, spent_mp, standing, strain, trainings_taken, vital, xp"
		),
		"sorted missing fields message"
	)
	var bad := member.duplicate(true)
	bad["luck"] = "11"
	t.eq(SaveIO.validate_member(bad), Errors.save("invalid member.luck"), "scalar type")
	bad = member.duplicate(true)
	bad["sleep_rounds"] = "x"
	t.eq(
		SaveIO.validate_member(bad),
		Errors.save("invalid member.sleep_rounds"),
		"optional scalar type"
	)
	bad = member.duplicate(true)
	bad["id"] = 31
	t.eq(
		SaveIO.validate_member(bad),
		Errors.save("member id or credit out of range"),
		"id range (1..30 in saveio)"
	)
	bad = member.duplicate(true)
	bad["credit"] = 65001
	t.eq(
		SaveIO.validate_member(bad),
		Errors.save("member id or credit out of range"),
		"credit range"
	)
	bad = member.duplicate(true)
	bad["level"] = 21
	t.eq(
		SaveIO.validate_member(bad),
		Errors.save("member level out of range"),
		"level range"
	)
	bad = member.duplicate(true)
	bad["items"] = "not a list"
	t.eq(
		SaveIO.validate_member(bad),
		Errors.save("member kit exceeds 9 items or is invalid"),
		"items must be a list"
	)
	bad = member.duplicate(true)
	bad["items"] = [{"item_id": "x", "skin": null, "bound": false}]
	for i in range(9):
		bad["items"].append({"item_id": "x", "skin": null, "bound": false})
	t.eq(
		SaveIO.validate_member(bad),
		Errors.save("member kit exceeds 9 items or is invalid"),
		"items cap 9"
	)

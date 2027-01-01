# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Saves := preload("res://autoload/saves.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const CradleEngine := preload("res://sim/engine.gd")
const Paths := preload("res://platform/paths.gd")
const Persistence := preload("res://sim/persistence.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t3s-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func _snapshot_doc(home: String, regs: Dictionary) -> Dictionary:
	var engine = CradleEngine.build_engine(7, home)
	t.is_true(engine != null, "engine built")
	var result: Array = engine.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.eq(result[result.size() - 1]["kind"], "MENU", "session.new menu")
	return Persistence.snapshot(engine.s, engine.rng)


func test_slot_round_trip_and_summaries() -> void:
	var home := _home("slots")
	var regs := ContentLoad.load_all("res://content")
	var svc = Saves.new()
	svc.setup(regs, home)
	t.eq(svc.home_path(), home, "home_path reports setup home")
	var doc := _snapshot_doc(home, regs)
	var written = svc.write_slot(2, doc)
	t.is_true(typeof(written) == TYPE_STRING, "write returns path string")
	var listed: Array = svc.list_slots()
	t.eq(listed.size(), 5, "five slots")
	t.is_true(bool(listed[2]["exists"]), "slot 2 exists")
	t.is_true(not bool(listed[1]["exists"]), "slot 1 empty")
	var summaries: Array = svc.slot_summaries()
	t.eq(summaries.size(), 5, "five summaries")
	t.is_true(bool(summaries[2]["valid"]), "slot 2 valid")
	t.eq(int(summaries[2]["post"]), 1, "summary post context")
	t.eq(int(summaries[2]["members"]), 0, "summary member count")
	var doc_again = svc.read_slot(2)
	t.eq(doc_again["schema_version"], 1, "read back schema")
	write_text(home + "/saves/slot3.json", "{broken")
	var corrupt: Array = svc.slot_summaries()
	t.is_true(bool(corrupt[3]["exists"]), "corrupt slot exists")
	t.is_true(not bool(corrupt[3]["valid"]), "corrupt slot invalid")
	t.is_true(str(corrupt[3]["error"]) != "", "corrupt error text")
	svc.free()
	Paths.remove_tree(home)


func test_member_backup_restore_and_erase_confirmation() -> void:
	var home := _home("erase")
	var regs := ContentLoad.load_all("res://content")
	var svc = Saves.new()
	svc.setup(regs, home)
	var doc := _snapshot_doc(home, regs)
	svc.write_slot(1, doc)
	svc.write_slot(0, doc)
	var member: Dictionary = doc["roster"][0]
	var backup = svc.backup_member(member)
	t.is_true(typeof(backup) == TYPE_STRING, "backup written")
	var restored = svc.restore_member("member1.json")
	t.eq(restored["id"], member["id"], "restored member id")
	t.eq(svc.erase_all(false), null, "confirm false no-op")
	t.is_true(FileAccess.file_exists(home + "/saves/slot1.json"), "slot survives non-confirm")
	t.eq(svc.erase_all(true), null, "confirm true erases")
	t.is_true(not FileAccess.file_exists(home + "/saves/slot1.json"), "slot erased")
	t.is_true(not FileAccess.file_exists(home + "/saves/slot0.json"), "autosave erased")
	t.is_true(FileAccess.file_exists(home + "/backups/member1.json"), "backups separate (FR-SAV-003)")
	svc.free()
	Paths.remove_tree(home)


func test_make_sinks_bind_service_and_engine_round_trips() -> void:
	var home := _home("sinks")
	var regs := ContentLoad.load_all("res://content")
	var svc = Saves.new()
	svc.setup(regs, home)
	var sinks: Dictionary = svc.make_sinks()
	for key in ["save_sink", "read_sink", "backup_sink", "restore_sink", "erase_sink"]:
		t.is_true(sinks.has(key) and typeof(sinks[key]) == TYPE_CALLABLE, "sink " + key)
	var engine = CradleEngine.build_engine(7, home)
	engine.save_sink = sinks["save_sink"]
	engine.read_sink = sinks["read_sink"]
	engine.dispatch({"verb": "session.new", "actor": null, "args": {}})
	var saved: Array = engine.dispatch({"verb": "session.save", "actor": null, "args": {"slot": 1}})
	t.eq(saved[0]["kind"], "SAVE_WRITTEN", "save event")
	engine.dispatch({"verb": "session.quit_to_menu", "actor": null, "args": {}})
	var loaded: Array = engine.dispatch({"verb": "session.continue", "actor": null, "args": {"slot": 1}})
	t.eq(loaded[0]["kind"], "MENU", "continue returns post menu")
	svc.free()
	Paths.remove_tree(home)

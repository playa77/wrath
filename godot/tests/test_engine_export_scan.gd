# Version: 0.3.0-dev | 2027-01-01
## Director discovery under both source and packed/exported resource trees:
## exported packs list scripts as *.gd.remap + *.gdc, so the scanner must
## normalize either spelling back to the loadable *.gd name.
extends "res://tests/harness/base_test.gd"

const CradleEngine := preload("res://sim/engine.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-export-scan-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func test_director_script_name_normalizes_exported_entries() -> void:
	t.eq(CradleEngine.director_script_name("combat.gd"), "combat.gd", "source script")
	t.eq(CradleEngine.director_script_name("combat.gdc"), "combat.gd", "compiled export")
	t.eq(CradleEngine.director_script_name("combat.gd.remap"), "combat.gd", "export remap")
	t.eq(CradleEngine.director_script_name("combat.gd.uid"), "", "uid sidecar ignored")
	t.eq(CradleEngine.director_script_name("notes.txt"), "", "text file ignored")
	t.eq(CradleEngine.director_script_name("subdir"), "", "directory ignored")
	t.eq(CradleEngine.director_script_name(""), "", "empty entry ignored")


func test_engine_scans_all_source_directors() -> void:
	var home := _home("source")
	var e: CradleEngine = CradleEngine.build_engine(7, home)
	t.is_true(e != null, "engine built")
	if e != null:
		t.eq(e._directors.size(), 14, "all 14 source directors scanned")
		t.is_true(e._directors.has("combat"), "combat director present")
		t.is_true(e._directors.has("tribunal"), "tribunal director present")
	Paths.remove_tree(home)

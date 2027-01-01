# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const CradleEngine := preload("res://sim/engine.gd")
const Game := preload("res://autoload/game.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t5-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func test_start_dispatch_signals_and_projection_is_a_copy() -> void:
	var home := _home("signals")
	var svc = Game.new()
	var seen_events: Array = []
	var seen_phases: Array = []
	var seen_menus: Array = []
	var seen_echo: Array = []
	svc.events_received.connect(func(events): seen_events.append(events.size()))
	svc.phase_changed.connect(func(p): seen_phases.append(p))
	svc.menu_changed.connect(func(m): seen_menus.append(m))
	svc.config_echo_changed.connect(func(e): seen_echo.append(e))
	t.is_true(svc.start(7, home), "engine starts")
	t.eq(svc.phase(), "boot", "placeholder phase boot")
	var result: Array = svc.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.is_true(result.size() > 0, "events returned")
	t.eq(seen_events.size(), 1, "events_received emitted")
	t.eq(seen_phases, ["post"], "phase_changed emitted")
	t.is_true(seen_menus.has("post"), "menu_changed emitted")
	t.is_true(seen_echo.size() == 0, "no config echo change on session.new")
	var proj: Dictionary = svc.project()
	proj["phase"] = "mutated"
	t.eq(svc.phase(), "post", "project returns detached copy")
	var cfg: Array = svc.dispatch({"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}})
	t.is_true(cfg[0]["kind"] != "ERROR", "config toggle succeeds")
	t.eq(seen_echo.size(), 1, "config_echo_changed emitted")
	t.eq(seen_echo[0]["sound"], false, "echo carries new sound")
	var snap: Dictionary = svc.snapshot()
	t.eq(snap["schema_version"], 1, "snapshot schema")
	svc.free()
	Paths.remove_tree(home)


func test_engine_null_is_safe() -> void:
	var svc = Game.new()
	t.eq(svc.dispatch({"verb": "session.new", "actor": null, "args": {}}), [], "no engine returns empty")
	t.eq(svc.project(), {}, "no engine project empty")
	t.eq(svc.phase(), "", "no engine phase empty")
	t.eq(svc.menu_id(), "", "no engine menu empty")
	svc.free()


func test_non_dict_command_is_safe_and_emits_only_events() -> void:
	var home := _home("non_dict")
	var svc = Game.new()
	var seen_events: Array = []
	var seen_phases: Array = []
	var seen_menus: Array = []
	var seen_echo: Array = []
	svc.events_received.connect(func(events): seen_events.append(events.size()))
	svc.phase_changed.connect(func(p): seen_phases.append(p))
	svc.menu_changed.connect(func(m): seen_menus.append(m))
	svc.config_echo_changed.connect(func(e): seen_echo.append(e))
	t.is_true(svc.start(7, home), "engine starts")
	var result: Array = svc.dispatch("not-a-command")
	t.eq(result.size(), 1, "one ERROR event returned")
	t.eq(result[0]["kind"], "ERROR", "malformed envelope rejected")
	t.eq(seen_events, [1], "events_received emitted")
	t.eq(seen_phases, [], "no phase change on rejected command")
	t.eq(seen_menus, [], "no menu change on rejected command")
	t.eq(seen_echo, [], "no config echo change on rejected command")
	svc.free()
	Paths.remove_tree(home)


func test_attach_copies_engine_seed() -> void:
	var home := _home("attach")
	var engine = CradleEngine.build_engine(11, home)
	var svc = Game.new()
	svc.attach(engine)
	t.eq(svc.seed, 11, "attach copies engine seed")
	t.eq(svc.phase(), "boot", "attached engine phase")
	t.eq(svc.menu_id(), "boot", "attached engine menu")
	t.is_true(svc.project().size() > 0, "attached engine projects")
	svc.free()
	Paths.remove_tree(home)

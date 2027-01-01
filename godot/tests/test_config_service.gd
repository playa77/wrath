# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Config := preload("res://autoload/config.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t3-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func test_defaults_corrupt_fallback_and_env_override() -> void:
	var home := _home("cfg")
	var svc = Config.new()
	svc.setup(home)
	t.eq(svc.window_scale, 1, "default window_scale")
	t.eq(svc.time_lag, 4, "default time_lag")
	t.eq(svc.sound, true, "default sound")
	t.eq(svc.debug, false, "default debug")
	write_text(home + "/config.json", "{not json")
	svc.setup(home)
	t.eq(svc.time_lag, 4, "corrupt config defaults")
	write_text(home + "/config.json", '{"window_scale": 9, "time_lag": 3, "sound": false, "debug": "yes"}')
	svc.setup(home)
	t.eq(svc.window_scale, 1, "invalid window_scale defaults independently")
	t.eq(svc.time_lag, 3, "valid time_lag kept")
	t.eq(svc.sound, false, "valid sound kept")
	t.eq(svc.debug, false, "invalid debug defaults")
	svc.setup(home, {"CRADLE_HOME": home, "CRADLE_DEBUG": "1"})
	t.eq(svc.debug, true, "CRADLE_DEBUG=1 forces debug")
	svc.free()
	Paths.remove_tree(home)


func test_save_reload_echo_and_window_scale() -> void:
	var home := _home("echo")
	var svc = Config.new()
	svc.setup(home)
	svc.time_lag = 6
	svc.sound = false
	t.eq(svc.document()["path"], home.path_join("config.json"), "document bound to config path")
	t.eq(svc.save(), {}, "save succeeds")
	var again = Config.new()
	again.setup(home)
	t.eq(again.time_lag, 6, "time_lag persisted")
	t.eq(again.sound, false, "sound persisted")
	t.is_true(not again.update_from_echo({"time_lag": 6, "sound": false}), "unchanged echo returns false")
	t.is_true(again.update_from_echo({"time_lag": 7, "sound": false}), "changed echo returns true")
	var third = Config.new()
	third.setup(home)
	t.eq(third.time_lag, 7, "echo change persisted")
	t.eq(third.set_window_scale(2), {}, "valid window_scale")
	t.eq(third.set_window_scale(4)["__err__"], "ValueError", "invalid window_scale rejected")
	var fourth = Config.new()
	fourth.setup(home)
	t.eq(fourth.window_scale, 2, "window_scale persisted")
	svc.free()
	again.free()
	third.free()
	fourth.free()
	Paths.remove_tree(home)

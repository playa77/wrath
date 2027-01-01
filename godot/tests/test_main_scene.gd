# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 15 tests: Main scene composition root, queue + message pacing,
## phase scene switching, HUD form refresh on null token returns, play-seed
## preservation across demo playback, idle demo trigger and interruption.
extends "res://tests/harness/base_test.gd"

const Config := preload("res://autoload/config.gd")
const Content := preload("res://autoload/content.gd")
const Events := preload("res://sim/events.gd")
const Game := preload("res://autoload/game.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const Pacing := preload("res://presentation/pacing.gd")
const Paths := preload("res://platform/paths.gd")
const Saves := preload("res://autoload/saves.gd")


func _new_home(tag: String) -> String:
	var rel := "user://tmp-t15-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func _make_services(home: String) -> Dictionary:
	var content = Content.new()
	t.is_true(content.load_content(), "content loads: " + str(content.last_error))
	var config = Config.new()
	config.setup(home)
	var saves = Saves.new()
	saves.setup(content.registries(), home)
	var game = Game.new()
	t.is_true(game.start(7, home), "game service starts")
	return {"content": content, "config": config, "saves": saves, "game": game}


func _injected(services: Dictionary) -> Dictionary:
	return {
		"content": services["content"],
		"game": services["game"],
		"saves": services["saves"],
		"config": services["config"],
	}


func _instantiate_main():
	var path := "res://scenes/main.tscn"
	if not ResourceLoader.exists(path):
		t.fail("missing scene: " + path)
		return null
	var packed = load(path)
	if packed == null:
		t.fail("scene failed to load: " + path)
		return null
	var main = packed.instantiate()
	if main == null:
		t.fail("scene failed to instantiate: " + path)
	return main


func _cleanup(services: Dictionary, main, home: String) -> void:
	if main != null and is_instance_valid(main):
		main.free()
	for key in ["content", "config", "saves", "game"]:
		var node = services.get(key)
		if node != null and is_instance_valid(node):
			node.free()
	Paths.remove_tree(home)


func _errors_in(events: Array) -> Array:
	var out: Array = []
	for ev in events:
		if typeof(ev) == TYPE_DICTIONARY and str((ev as Dictionary).get("kind", "")) == "ERROR":
			out.append(ev)
	return out


func test_boot_composition_root_and_smoke() -> void:
	var home := _new_home("boot")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var game = services["game"]
	var ok: bool = main.boot_services(7, home, _injected(services))
	t.is_true(ok, "boot_services returns true")
	if not ok:
		_cleanup(services, main, home)
		return
	t.is_true(main is Control, "main root is Control")
	t.eq(main.current_phase_key, "boot", "boot phase scene active")
	t.eq(main.menu_controller.ident, "boot", "boot menu open")
	t.is_true(main.hud != null, "hud instantiated")
	t.is_true(main.hud is Control, "hud is Control")
	t.eq(main.exit_code, 0, "exit_code 0 after boot")
	t.eq(main.play_seed, 7, "play_seed set")
	t.eq(main.anchor_left, 0.0, "root anchor_left full rect")
	t.eq(main.anchor_top, 0.0, "root anchor_top full rect")
	t.eq(main.anchor_right, 1.0, "root anchor_right full rect")
	t.eq(main.anchor_bottom, 1.0, "root anchor_bottom full rect")
	t.is_true(
		main.hud.get_parent() == main,
		"hud added under main"
	)
	t.is_true(
		main.hud.anchor_right == 1.0 and main.hud.anchor_bottom == 1.0,
		"hud child full rect"
	)
	t.is_true(
		main.phase_scene != null and main.phase_scene.active,
		"boot phase scene entered"
	)
	main.now_override_ms = 1000.0
	t.eq(main._now_ms(), 1000.0, "now_override_ms drives _now_ms")

	t.eq(main.run_smoke(), 0, "smoke exit 0")
	t.eq(game.phase(), "post", "smoke leaves phase post")
	t.eq(main.current_phase_key, "post", "smoke leaves post scene")
	t.eq(main.exit_code, 0, "exit_code 0 after smoke")
	t.eq(_errors_in(game.engine.event_log).size(), 0, "no ERROR events in event log")
	var slot_one: String = services["saves"].paths.saves.path_join("slot1.json")
	t.is_true(FileAccess.file_exists(slot_one), "slot 1 file exists under home")
	_cleanup(services, main, home)


func test_phase_transition_to_trail() -> void:
	var home := _new_home("trail")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var game = services["game"]
	var ok: bool = main.boot_services(7, home, _injected(services))
	t.is_true(ok, "boot_services returns true")
	if not ok:
		_cleanup(services, main, home)
		return
	main.now_override_ms = 1000.0
	var results: Array = []
	results.append_array(main._dispatch_command({"verb": "session.new", "actor": null, "args": {}}))
	for mid in range(1, 7):
		results.append_array(
			main._dispatch_command({"verb": "chr.add", "actor": null, "args": {"member": mid}})
		)
	t.eq(_errors_in(results).size(), 0, "muster dispatches without ERROR")
	t.eq(game.phase(), "post", "muster reaches post phase")
	t.eq(main.current_phase_key, "post", "post phase scene active")
	var leave: Array = main._dispatch_command({"verb": "post.leave", "actor": null, "args": {}})
	t.eq(_errors_in(leave).size(), 0, "post.leave succeeds")
	t.eq(game.phase(), "trail", "phase trail")
	t.eq(main.current_phase_key, "trail", "trail phase scene key")
	t.is_true(main.phase_scene != null and main.phase_scene.active, "trail scene active")
	if main.phase_scene != null:
		t.eq(main.phase_scene.ctx.get("main"), main, "phase scene ctx injects main")
		t.eq(main.phase_scene.ctx.get("game"), game, "phase scene ctx injects game")
	_cleanup(services, main, home)


func test_input_queue_dispatches_on_process_step() -> void:
	var home := _new_home("queue")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var game = services["game"]
	var ok: bool = main.boot_services(7, home, _injected(services))
	t.is_true(ok, "boot_services returns true")
	if not ok:
		_cleanup(services, main, home)
		return
	main.now_override_ms = 1000.0
	var cmd: Variant = main.handle_token(InputTokens.translate_key_name("1"))
	t.eq(typeof(cmd), TYPE_DICTIONARY, "boot key 1 returns a command")
	if typeof(cmd) == TYPE_DICTIONARY:
		t.eq(str((cmd as Dictionary).get("verb", "")), "session.new", "boot key 1 queues session.new")
	t.eq(main.queued_commands.size(), 1, "command queued")
	t.eq(game.phase(), "boot", "session.new not dispatched yet")
	t.eq(main.last_input_ms, 1000.0, "handle_token stamps last_input_ms")
	main.process_step(1000.0, 0.0)
	t.eq(main.queued_commands.size(), 0, "queued command popped")
	t.eq(game.phase(), "post", "process_step dispatches queued session.new")
	t.eq(main.current_phase_key, "post", "post scene active after queued dispatch")
	_cleanup(services, main, home)


func test_form_refresh_on_null_token_return() -> void:
	var home := _new_home("form")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var ok: bool = main.boot_services(7, home, _injected(services))
	t.is_true(ok, "boot_services returns true")
	if not ok:
		_cleanup(services, main, home)
		return
	main.now_override_ms = 1000.0
	main.menu_controller.open("credit")
	main._apply_frame()
	var opened: Variant = main.handle_token(InputTokens.translate_key_name("W"))
	t.eq(opened, null, "form opens without command")
	t.is_true(main.menu_controller.form != null, "controller form active")
	var form_rows: Array = main.menu_controller.render_rows()
	var panel_rows: Array = main.hud.menu_panel().row_texts()
	t.is_true(form_rows.size() > 0 and str(form_rows[0]) != "", "form prompt row present")
	if form_rows.size() > 0:
		t.is_true(
			panel_rows.has(str(form_rows[0])),
			"HUD menu panel refreshed with form prompt on null return"
		)
	_cleanup(services, main, home)


func test_pacing_gates_queued_commands() -> void:
	var home := _new_home("pacing")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var game = services["game"]
	var ok: bool = main.boot_services(7, home, _injected(services))
	t.is_true(ok, "boot_services returns true")
	if not ok:
		_cleanup(services, main, home)
		return
	main.now_override_ms = 1000.0
	main._dispatch_command({"verb": "session.new", "actor": null, "args": {}})
	t.eq(game.phase(), "post", "post phase before pacing checks")
	main.config.time_lag = 4
	main._on_events([Events.msg("bad_args")])
	t.eq(
		main.message_until_ms,
		1000.0 + float(Pacing.delay_ms(4, 1)),
		"MSG event sets message_until_ms from lag"
	)
	var sound_before: bool = bool(main.config.sound)
	main._on_command({"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}})
	t.eq(main.queued_commands.size(), 1, "command queued")
	main.process_step(1200.0, 0.0)
	t.eq(main.queued_commands.size(), 1, "command held before message_until_ms")
	t.eq(bool(main.config.sound), sound_before, "config echo unchanged before pacing expires")
	main.process_step(1600.0, 0.0)
	t.eq(main.queued_commands.size(), 0, "command dispatched at message_until_ms")
	t.is_true(bool(main.config.sound) != sound_before, "sound toggled via config echo")

	main.config.time_lag = 0
	main._on_events([Events.msg("bad_args")])
	t.eq(main.message_until_ms, 1000.0, "lag 0 message delay is zero")
	var sound_before_zero: bool = bool(main.config.sound)
	main._on_command({"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}})
	main.process_step(1000.0, 0.0)
	t.eq(main.queued_commands.size(), 0, "lag 0 command dispatched at same now_ms")
	t.is_true(
		bool(main.config.sound) != sound_before_zero,
		"lag 0 sound toggled immediately"
	)
	_cleanup(services, main, home)


func test_play_seed_preserved_through_demo() -> void:
	var home := _new_home("seed")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var game = services["game"]
	var ok: bool = main.boot_services(11, home, _injected(services))
	t.is_true(ok, "boot_services returns true with seed 11")
	if not ok:
		_cleanup(services, main, home)
		return
	main.now_override_ms = 1000.0
	t.eq(main.play_seed, 11, "play_seed 11")
	main._dispatch_command({"verb": "session.demo", "actor": null, "args": {}})
	t.is_true(main.demo_driver.is_active(), "session.demo starts demo driver")
	t.eq(game.phase(), "demo", "demo phase active")
	var steps := 0
	while steps < 2000:
		main.process_step(1000.0, 1000.0)
		steps += 1
		if not main.demo_driver.is_active() and main.current_phase_key == "boot":
			break
	t.is_true(steps < 2000, "demo finished within step budget")
	t.is_true(not main.demo_driver.is_active(), "demo driver stopped")
	t.eq(main.current_phase_key, "boot", "demo returns to boot scene")
	t.eq(game.phase(), "boot", "demo returns to boot phase")
	main._dispatch_command({"verb": "session.new", "actor": null, "args": {}})
	t.eq(game.engine.seed, 11, "play seed 11 preserved after demo (not script seed 7)")
	t.eq(game.phase(), "post", "new session reaches post")
	_cleanup(services, main, home)


func test_idle_demo_and_interrupt_returns_to_boot() -> void:
	var home := _new_home("idle")
	var services := _make_services(home)
	var main = _instantiate_main()
	if main == null:
		_cleanup(services, null, home)
		return
	var game = services["game"]
	var ok: bool = main.boot_services(7, home, _injected(services))
	t.is_true(ok, "boot_services returns true")
	if not ok:
		_cleanup(services, main, home)
		return
	main.now_override_ms = 1000.0
	var original_sink = game.engine.save_sink
	main.last_input_ms = 1000.0 - 61000.0
	main.process_step(1000.0, 0.0)
	t.is_true(main.demo_driver.is_active(), "60s idle starts demo")
	t.eq(game.phase(), "demo", "idle demo enters demo phase")
	t.eq(main.current_phase_key, "demo", "demo phase scene active")
	var interrupted: Variant = main.handle_token(InputTokens.translate_key_name("X"))
	t.eq(interrupted, null, "interrupt token returns null")
	t.is_true(not main.demo_driver.is_active(), "interrupt stops demo")
	t.eq(game.phase(), "boot", "interrupt returns to boot phase")
	t.eq(main.current_phase_key, "boot", "interrupt returns to boot scene")
	t.eq(main.menu_controller.ident, "boot", "boot menu reopened")
	t.eq(game.engine.save_sink, original_sink, "player save sink restored after interrupt")
	_cleanup(services, main, home)

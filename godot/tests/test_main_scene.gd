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


func _joypad_button(button_index: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button_index
	event.pressed = true
	return event


func test_gamepad_navigation_and_a_activate_boot_option() -> void:
	var home := _new_home("gamepad")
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
	var down_token: Variant = InputTokens.translate_event(_joypad_button(JOY_BUTTON_DPAD_DOWN))
	t.eq(down_token, {"kind": "direction", "value": "S"}, "dpad down token")
	t.is_null(main.handle_token(down_token), "navigation token returns null")
	t.eq(main.hud.menu_panel().selected_index(), 1, "dpad down moves menu selection")
	t.eq(main.queued_commands.size(), 0, "selection navigation emits no command")
	var up_token: Variant = InputTokens.translate_event(_joypad_button(JOY_BUTTON_DPAD_UP))
	t.is_null(main.handle_token(up_token), "dpad up navigation returns null")
	t.eq(main.hud.menu_panel().selected_index(), 0, "dpad up returns selection to 0")
	var a_token: Variant = InputTokens.translate_event(_joypad_button(JOY_BUTTON_A))
	t.eq(a_token, {"kind": "enter", "value": "ENTER"}, "gamepad A enter token")
	t.is_null(main.handle_token(a_token), "gamepad A activation returns null")
	t.eq(main.queued_commands.size(), 1, "gamepad A queues exactly one command")
	if main.queued_commands.size() == 1:
		t.eq(
			main.queued_commands[0],
			{"verb": "session.new", "actor": null, "args": {}},
			"gamepad A activates selected boot option session.new"
		)
	main.process_step(1000.0, 0.0)
	t.eq(game.phase(), "post", "queued session.new dispatches")
	t.eq(main.queued_commands.size(), 0, "no second command (no menu.return double dispatch)")
	_cleanup(services, main, home)


func test_keyboard_enter_emits_single_command_and_digits_stay_on_controller() -> void:
	var home := _new_home("enter")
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
	t.is_null(main.handle_token(InputTokens.translate_key_name("ENTER")), "enter handled by selection")
	t.eq(main.queued_commands.size(), 1, "single Enter press queues one command")
	if main.queued_commands.size() == 1:
		t.eq(
			main.queued_commands[0],
			{"verb": "session.new", "actor": null, "args": {}},
			"Enter activates selected boot option"
		)
	main.process_step(1000.0, 0.0)
	t.eq(game.phase(), "post", "post phase after Enter dispatch")
	t.is_null(main.handle_token(InputTokens.translate_key_name("ENTER")), "post Enter handled")
	t.eq(main.queued_commands.size(), 1, "post Enter queues one command")
	if main.queued_commands.size() == 1:
		t.eq(
			main.queued_commands[0],
			{"verb": "menu.choose", "actor": null, "args": {"menu_id": "chapter"}},
			"post Enter activates selected chapter option"
		)
	main.queued_commands.clear()
	# Keyboard digit accelerators still flow through the controller path.
	var digit_cmd: Variant = main.handle_token(InputTokens.translate_key_name("2"))
	t.eq(
		digit_cmd,
		{"verb": "menu.choose", "actor": null, "args": {"menu_id": "credit"}},
		"digit 2 still uses controller key path"
	)
	_cleanup(services, main, home)


func test_trail_direction_after_button_press_still_moves() -> void:
	var home := _new_home("trailmove")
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
	for mid in range(1, 7):
		main._dispatch_command({"verb": "chr.add", "actor": null, "args": {"member": mid}})
	main._dispatch_command({"verb": "post.leave", "actor": null, "args": {}})
	t.eq(game.phase(), "trail", "trail phase reached")
	t.eq(main.menu_controller.ident, "trail", "trail menu open")
	var panel = main.hud.menu_panel()
	var buttons: Array = panel.option_buttons()
	t.is_true(buttons.size() >= 4, "trail buttons present")
	if buttons.size() >= 4:
		(buttons[3] as Button).pressed.emit()
	t.eq(
		main.queued_commands[main.queued_commands.size() - 1],
		{"verb": "trail.camp_rest", "actor": null, "args": {}},
		"trail button press queues rest command"
	)
	var move_cmd: Variant = main.handle_token(InputTokens.translate_key_name("UP"))
	t.eq(
		move_cmd,
		{"verb": "trail.move", "actor": null, "args": {"dir": "N"}},
		"trail arrow movement still works after button press"
	)
	t.eq(
		main.queued_commands[main.queued_commands.size() - 1],
		move_cmd,
		"trail movement command queued"
	)
	_cleanup(services, main, home)


func test_combat_round_ready_enter_executes_round_not_redo() -> void:
	var home := _new_home("round")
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
	var result: Array = []
	# Seed-7 encounter route (documented in combat traces): muster, leave post,
	# then alternating N/S trail moves until the trail encounter triggers.
	result.append_array(main._dispatch_command({"verb": "session.new", "actor": null, "args": {}}))
	for mid in range(1, 7):
		result.append_array(
			main._dispatch_command({"verb": "chr.add", "actor": null, "args": {"member": mid}})
		)
	result.append_array(main._dispatch_command({"verb": "post.leave", "actor": null, "args": {}}))
	var reached_encounter := false
	for _i in range(100):
		if game.phase() == "post":
			result.append_array(
				main._dispatch_command({"verb": "post.leave", "actor": null, "args": {}})
			)
		var pos: Array = game.engine.s["world"]["pos"]
		var direction := "N" if int(pos[1]) > 24 else "S"
		result.append_array(
			main._dispatch_command({
				"verb": "trail.move", "actor": null, "args": {"dir": direction}
			})
		)
		if game.phase() == "encounter":
			reached_encounter = true
			break
	t.is_true(reached_encounter, "seed 7 reaches encounter")
	if not reached_encounter:
		_cleanup(services, main, home)
		return
	result.append_array(main._dispatch_command({"verb": "enc.fight", "actor": null, "args": {}}))
	t.eq(game.phase(), "combat", "enc.fight enters combat")
	for mid in range(1, 7):
		result.append_array(
			main._dispatch_command({"verb": "cmb.parry", "actor": mid, "args": {}})
		)
	t.eq(_errors_in(result).size(), 0, "combat setup dispatches without ERROR")
	t.eq(main.menu_controller.ident, "round_ready", "round_ready menu open")
	t.eq(main.menu_controller.options.size(), 2, "round_ready options present")
	if main.menu_controller.options.size() == 2:
		t.eq(str(main.menu_controller.options[1]["key"]), "ENTER", "second option has ENTER key")
	t.eq(main.hud.menu_panel().selected_index(), 0, "selection defaults to Redo")
	var enter: Variant = InputTokens.translate_key_name("ENTER")
	t.eq(main.hud.handle_navigation(enter), false, "menu panel defers round_ready enter")
	var cmd: Variant = main.handle_token(enter)
	t.eq(
		cmd,
		{"verb": "menu.return", "actor": null, "args": {}},
		"round_ready Enter returns menu.return"
	)
	t.eq(main.queued_commands.size(), 1, "single command queued per Enter")
	if main.queued_commands.size() == 1:
		t.eq(
			main.queued_commands[0],
			{"verb": "menu.return", "actor": null, "args": {}},
			"queued command is menu.return, not cmb.redo"
		)
	var combat_before: Dictionary = game.engine.s["combat"]
	var round_before := int(combat_before.get("round", 0))
	t.eq(round_before, 1, "combat starts on round 1")
	t.eq(
		(combat_before.get("assign", {}) as Dictionary).size(),
		6,
		"round not executed before queue dispatch (assignments intact)"
	)
	main.message_until_ms = 0.0
	main.process_step(1000.0, 0.0)
	t.eq(main.queued_commands.size(), 0, "queued menu.return dispatched")
	var combat: Dictionary = game.engine.s["combat"]
	t.eq(int(combat.get("round", 0)), round_before + 1, "combat round executed")
	t.eq(combat.get("assign", null), {}, "assignments cleared after round execution")
	t.eq(combat.get("redo_open", true), false, "redo_open cleared after round execution")
	t.eq(game.phase(), "encounter", "round execution returns to encounter")
	_cleanup(services, main, home)


func test_enter_defers_site_choose_and_erase_confirm_semantics() -> void:
	var home := _new_home("enterdef")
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
	var enter: Variant = InputTokens.translate_key_name("ENTER")
	main.menu_controller.open({
		"id": "script_prompt",
		"title": "Prompt",
		"options": [
			{"key": "1", "label": "Accept", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Decline", "verb": "site.choose", "args": {"option_index": 2}},
		],
	})
	main._apply_frame()
	t.eq(main.hud.menu_panel().selected_index(), 0, "script prompt highlights option 1")
	t.eq(main.hud.handle_navigation(enter), false, "hud navigation defers site.choose enter")
	var site_cmd: Variant = main.handle_token(enter)
	t.is_null(site_cmd, "site.choose enter returns null no-op")
	t.eq(main.queued_commands.size(), 0, "site.choose enter queues no command")
	main.menu_controller.open("erase_confirm")
	main._apply_frame()
	t.eq(main.hud.menu_panel().selected_index(), 0, "erase_confirm highlights Yes")
	t.eq(main.hud.handle_navigation(enter), false, "hud navigation defers erase_confirm enter")
	var erase_cmd: Variant = main.handle_token(enter)
	t.eq(
		erase_cmd,
		{"verb": "menu.return", "actor": null, "args": {}},
		"erase_confirm Enter returns menu.return"
	)
	t.eq(main.queued_commands.size(), 1, "erase_confirm Enter queues one command")
	var queued_erase := false
	for queued in main.queued_commands:
		if str((queued as Dictionary).get("verb", "")) == "util.new_game_erase":
			queued_erase = true
	t.is_true(not queued_erase, "erase_confirm Enter never queues util.new_game_erase")
	main.message_until_ms = 0.0
	main.process_step(1000.0, 0.0)
	t.eq(game.phase(), "boot", "menu.return no-op keeps boot phase")
	t.eq(main.menu_controller.ident, "boot", "erase_confirm Enter returns to boot menu")
	_cleanup(services, main, home)


func test_events_pace_after_idle_process_step() -> void:
	var home := _new_home("idlepacing")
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
	for i in 320:
		main.process_step(1000.0, 16.0)
	main._on_events([
		Events.msg("bad_args", {"n": 1}),
		Events.msg("bad_args", {"n": 2}),
		Events.state({}),
	])
	t.eq(
		main.event_queue.advance(0.0).size(),
		1,
		"only first event ready after idle process_step gap"
	)
	t.eq(main.event_queue.advance(599.0).size(), 0, "second waits MSG block")
	t.eq(main.event_queue.advance(1.0).size(), 1, "second ready after MSG block")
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

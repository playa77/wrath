# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 16 end-to-end headless composition test: boot main.tscn with
## injected Content/Config/Saves/Game services in a temp home, run the smoke
## sequence, then walk a legal command journey through boot -> post (muster,
## credit, outfitter menu) -> trail (world model and member cards) -> boot ->
## demo -> interrupt back to boot with player sinks restored. Every dispatch
## result is recorded and checked for ERROR events.
extends "res://tests/harness/base_test.gd"

const Config := preload("res://autoload/config.gd")
const Content := preload("res://autoload/content.gd")
const Game := preload("res://autoload/game.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const Paths := preload("res://platform/paths.gd")
const Saves := preload("res://autoload/saves.gd")

var _observed_events: Array = []


func _new_home(tag: String) -> String:
	var rel := "user://tmp-t16-%s-%d-%d" % [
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


func _record_events(events: Array) -> void:
	_observed_events.append_array(events)


func _assert_no_errors(events: Array, label: String) -> void:
	var errors: Array = []
	var missing_kind := 0
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			t.fail("%s: non-dictionary event %s" % [label, var_to_str(event)])
			continue
		var event_dict: Dictionary = event
		var kind := str(event_dict.get("kind", ""))
		if kind == "":
			missing_kind += 1
		if kind == "ERROR":
			errors.append(event_dict)
	t.eq(missing_kind, 0, "%s: every event carries a kind" % label)
	t.eq(errors.size(), 0, "%s: no ERROR events (%s)" % [label, str(errors)])


func test_scene_integration_command_journey_and_demo_interrupt() -> void:
	var home := _new_home("journey")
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
	t.eq(game.phase(), "boot", "boot_services leaves phase boot")
	t.eq(main.current_phase_key, "boot", "boot_services leaves boot scene active")

	_observed_events = []
	game.events_received.connect(_record_events)

	t.eq(main.run_smoke(), 0, "run_smoke returns 0")
	t.eq(game.phase(), "post", "run_smoke leaves phase post")
	t.eq(main.current_phase_key, "post", "run_smoke leaves post scene active")

	var sinks_before: Dictionary = {
		"save_sink": game.engine.save_sink,
		"read_sink": game.engine.read_sink,
		"backup_sink": game.engine.backup_sink,
		"restore_sink": game.engine.restore_sink,
		"erase_sink": game.engine.erase_sink,
	}
	var journey_results: Array = []

	# 1. post -> boot
	var result: Array = main._dispatch_command(
		{"verb": "session.quit_to_menu", "actor": null, "args": {}}
	)
	journey_results.append_array(result)
	_assert_no_errors(result, "session.quit_to_menu from post")
	t.eq(game.phase(), "boot", "session.quit_to_menu reaches boot phase")
	t.eq(main.current_phase_key, "boot", "session.quit_to_menu reaches boot scene")
	t.eq(main.menu_controller.ident, "boot", "boot menu open after quit")

	# 2. boot -> post
	result = main._dispatch_command({"verb": "session.new", "actor": null, "args": {}})
	journey_results.append_array(result)
	_assert_no_errors(result, "session.new")
	t.eq(game.phase(), "post", "session.new reaches post phase")
	t.eq(main.current_phase_key, "post", "session.new reaches post scene")
	t.eq(main.menu_controller.ident, "post", "post menu open after session.new")

	# 3. muster members 1..6
	for mid in range(1, 7):
		result = main._dispatch_command(
			{"verb": "chr.add", "actor": null, "args": {"member": mid}}
		)
		journey_results.append_array(result)
		_assert_no_errors(result, "chr.add %d" % mid)
	t.eq(game.phase(), "post", "muster stays in post phase")
	t.eq(
		game.project()["expedition"]["members"],
		[1, 2, 3, 4, 5, 6],
		"expedition holds members 1..6 after muster"
	)

	# 4. post commands: credit withdraw and outfitter menu
	result = main._dispatch_command(
		{"verb": "credit.withdraw", "actor": null, "args": {"member": 1, "amount": 100}}
	)
	journey_results.append_array(result)
	_assert_no_errors(result, "credit.withdraw")
	t.eq(game.phase(), "post", "credit.withdraw stays in post phase")
	result = main._dispatch_command(
		{"verb": "menu.choose", "actor": null, "args": {"menu_id": "outfitter"}}
	)
	journey_results.append_array(result)
	_assert_no_errors(result, "menu.choose outfitter")
	t.eq(main.menu_controller.ident, "outfitter", "outfitter menu opened")
	t.eq(main.hud.active_panel_name(), "outfitter", "HUD active panel is outfitter")

	# 5. post.leave -> trail
	result = main._dispatch_command({"verb": "post.leave", "actor": null, "args": {}})
	journey_results.append_array(result)
	_assert_no_errors(result, "post.leave")
	t.eq(game.phase(), "trail", "post.leave reaches trail phase")
	t.eq(main.current_phase_key, "trail", "trail phase scene active")
	var model: Dictionary = main.world_model.model(game.project())
	t.is_true(not model.has("__err__"), "trail world model built without error")
	var visible_cells := 0
	var visible_v: Variant = model.get("visible", [])
	if typeof(visible_v) == TYPE_ARRAY:
		for row_v in (visible_v as Array):
			if typeof(row_v) != TYPE_ARRAY:
				continue
			for cell in (row_v as Array):
				if bool(cell):
					visible_cells += 1
	t.is_true(visible_cells > 0, "trail world model has visible cells (%d)" % visible_cells)
	t.eq(main.hud.member_card_count(), 6, "six member cards rendered on trail")

	# 6. trail -> boot
	result = main._dispatch_command(
		{"verb": "session.quit_to_menu", "actor": null, "args": {}}
	)
	journey_results.append_array(result)
	_assert_no_errors(result, "session.quit_to_menu from trail")
	t.eq(game.phase(), "boot", "trail quit reaches boot phase")
	t.eq(main.current_phase_key, "boot", "trail quit reaches boot scene")
	t.eq(main.menu_controller.ident, "boot", "boot menu restored after trail quit")

	# 7. demo phase
	result = main._dispatch_command({"verb": "session.demo", "actor": null, "args": {}})
	journey_results.append_array(result)
	_assert_no_errors(result, "session.demo")
	t.eq(game.phase(), "demo", "session.demo reaches demo phase")
	t.eq(main.current_phase_key, "demo", "demo phase scene active")
	t.is_true(main.demo_driver.is_active(), "demo driver active in demo phase")
	t.is_true(
		game.engine.save_sink != sinks_before["save_sink"],
		"demo installs its in-memory save sink"
	)

	# 8. interrupt demo via handle_token: boot + player sinks restored
	var interrupted: Variant = main.handle_token(InputTokens.translate_key_name("X"))
	t.eq(interrupted, null, "handle_token interrupt returns null")
	t.is_true(not main.demo_driver.is_active(), "interrupt stops demo driver")
	t.eq(game.phase(), "boot", "interrupt returns to boot phase")
	t.eq(main.current_phase_key, "boot", "interrupt returns to boot scene")
	t.eq(main.menu_controller.ident, "boot", "boot menu reopened after interrupt")
	for sink_key in ["save_sink", "read_sink", "backup_sink", "restore_sink", "erase_sink"]:
		t.eq(
			game.engine.get(sink_key),
			sinks_before[sink_key],
			"player %s restored after interrupt" % sink_key
		)

	_assert_no_errors(journey_results, "full journey dispatch results")
	_assert_no_errors(_observed_events, "observed event stream (smoke + journey + interrupt)")
	t.is_true(journey_results.size() > 0, "journey dispatch results recorded")
	t.is_true(_observed_events.size() > 0, "observed event stream non-empty")
	_cleanup(services, main, home)
	t.is_true(not DirAccess.dir_exists_absolute(home), "temp home removed")

# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 14 tests: each phase scene implements the State-pattern contract
## (enter/exit, active flag, processing toggle, signal-spec connection
## discipline, event counters) and every phase key maps to a loadable scene.
extends "res://tests/harness/base_test.gd"

const PhaseRouter := preload("res://presentation/phase_router.gd")

const EXPECTED_SPECS := {
	"boot": ["game.events_received"],
	"post": ["game.events_received", "game.phase_changed"],
	"trail": ["game.events_received", "game.phase_changed", "hud.command_emitted"],
	"site": ["game.events_received", "game.phase_changed", "hud.command_emitted"],
	"combat": ["game.events_received", "game.phase_changed", "hud.command_emitted"],
	"tribunal": ["game.events_received", "game.phase_changed"],
	"demo": ["game.events_received", "game.phase_changed"],
}


class FakeEmitter extends Node:
	signal events_received(events)
	signal phase_changed(phase)
	signal command_emitted(cmd)


func _instantiate_scene(path: String):
	if not ResourceLoader.exists(path):
		t.fail("missing scene: " + path)
		return null
	var packed = load(path)
	if packed == null:
		t.fail("scene failed to load: " + path)
		return null
	var scene = packed.instantiate()
	if scene == null:
		t.fail("scene failed to instantiate: " + path)
	return scene


func _sorted(values: Array) -> Array:
	var out := values.duplicate()
	out.sort()
	return out


func _emit_all(game, hud) -> void:
	game.events_received.emit([])
	game.phase_changed.emit("trail")
	hud.command_emitted.emit({})


func test_phase_scenes_enter_connect_count_and_exit() -> void:
	for key in EXPECTED_SPECS:
		var path := "res://scenes/phase_%s.tscn" % key
		var scene = _instantiate_scene(path)
		if scene == null:
			continue
		t.is_true(scene is Node, key + " scene root is Node")
		var spec: Array = EXPECTED_SPECS[key]
		t.eq(_sorted(scene.signal_spec()), _sorted(spec), key + " signal_spec")
		var game := FakeEmitter.new()
		var hud := FakeEmitter.new()
		t.is_true(not scene.active, key + " inactive before enter")
		t.is_true(not scene.is_processing(), key + " not processing before enter")
		scene.enter({"game": game, "hud": hud})
		t.is_true(scene.active, key + " active after enter")
		t.is_true(scene.is_processing(), key + " processing after enter")
		t.eq(scene.connected_keys(), _sorted(spec), key + " connected_keys after enter")
		game.events_received.emit([])
		t.eq(scene.events_seen, 1, key + " events_seen after events_received")
		t.eq(scene.phases_seen, 0, key + " phases_seen untouched by events")
		t.eq(scene.commands_seen, 0, key + " commands_seen untouched by events")
		game.phase_changed.emit("trail")
		var want_phases := 1 if spec.has("game.phase_changed") else 0
		t.eq(scene.phases_seen, want_phases, key + " phases_seen after phase_changed")
		hud.command_emitted.emit({})
		var want_commands := 1 if spec.has("hud.command_emitted") else 0
		t.eq(scene.commands_seen, want_commands, key + " commands_seen after command")
		scene.exit()
		t.is_true(not scene.active, key + " inactive after exit")
		t.is_true(not scene.is_processing(), key + " not processing after exit")
		t.eq(scene.connected_keys(), [], key + " connected_keys empty after exit")
		_emit_all(game, hud)
		t.eq(scene.events_seen, 1, key + " events ignored after exit")
		t.eq(scene.phases_seen, want_phases, key + " phases ignored after exit")
		t.eq(scene.commands_seen, want_commands, key + " commands ignored after exit")
		scene.free()
		game.free()
		hud.free()


func test_enter_skips_missing_objects_and_missing_signals() -> void:
	var scene = _instantiate_scene("res://scenes/phase_trail.tscn")
	if scene == null:
		return
	scene.enter({})
	t.is_true(scene.active, "trail active with empty ctx")
	t.is_true(scene.is_processing(), "trail processing with empty ctx")
	t.eq(scene.connected_keys(), [], "trail connects nothing with empty ctx")
	scene.exit()
	t.is_true(not scene.active, "trail inactive after empty-ctx exit")
	var game := FakeEmitter.new()
	scene.enter({"game": game})
	t.eq(
		scene.connected_keys(),
		["game.events_received", "game.phase_changed"],
		"trail connects only present game emitter"
	)
	scene.exit()
	var bare := Node.new()
	scene.enter({"game": game, "hud": bare})
	t.eq(
		scene.connected_keys(),
		["game.events_received", "game.phase_changed"],
		"trail skips hud lacking command_emitted"
	)
	game.events_received.emit([])
	t.eq(scene.events_seen, 1, "trail still counts game events with bare hud")
	scene.exit()
	scene.free()
	game.free()
	bare.free()


func test_enter_is_reentrant_and_exit_is_idempotent() -> void:
	var scene = _instantiate_scene("res://scenes/phase_combat.tscn")
	if scene == null:
		return
	var game := FakeEmitter.new()
	var hud := FakeEmitter.new()
	scene.exit()
	t.is_true(not scene.active, "exit before enter is harmless")
	scene.enter({"game": game, "hud": hud})
	scene.enter({"game": game, "hud": hud})
	t.is_true(scene.active, "combat stays active on second enter")
	t.eq(scene.connected_keys(), _sorted(EXPECTED_SPECS["combat"]), "combat keys not duplicated")
	_emit_all(game, hud)
	t.eq(scene.events_seen, 1, "second enter does not double-connect events")
	t.eq(scene.phases_seen, 1, "second enter does not double-connect phases")
	t.eq(scene.commands_seen, 1, "second enter does not double-connect commands")
	scene.exit()
	scene.exit()
	t.is_true(not scene.active, "second exit stays inactive")
	t.eq(scene.connected_keys(), [], "second exit keeps keys empty")
	scene.free()
	game.free()
	hud.free()


func test_router_scene_values_have_loadable_scenes() -> void:
	var seen: Array = []
	for phase in PhaseRouter.SCENES:
		var key: String = str(PhaseRouter.SCENES[phase])
		if seen.has(key):
			continue
		seen.append(key)
		var path := PhaseRouter.scene_path(key)
		t.is_true(path != "", key + " scene path non-empty")
		t.eq(path, "res://scenes/phase_%s.tscn" % key, key + " scene path shape")
		t.is_true(ResourceLoader.exists(path), key + " scene exists")
		if not ResourceLoader.exists(path):
			continue
		var packed = load(path)
		t.is_true(packed != null, key + " scene loads")
		if packed == null:
			continue
		var scene = packed.instantiate()
		t.is_true(scene is Node, key + " scene root Node")
		t.is_true(scene.has_method("enter"), key + " script has enter")
		t.is_true(scene.has_method("exit"), key + " script has exit")
		t.is_true(scene.has_method("signal_spec"), key + " script has signal_spec")
		t.is_true(scene.has_method("connected_keys"), key + " script has connected_keys")
		scene.free()
	t.eq(_sorted(seen), _sorted(EXPECTED_SPECS.keys()), "all router scene keys covered")

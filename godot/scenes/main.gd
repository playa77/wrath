# Version: 0.3.0-dev | 2027-01-01
## Main scene composition root (Plan 2 Task 15): wires the four autoload
## services into the presentation stack, owns the input token loop, the
## message-paced command queue, idle/demo playback stepping and the
## smoke/screenshot CLI. Services resolve from the tree via "/root/<Name>"
## strings or from the injected dictionary (tests); bare autoload identifiers
## never appear here so `-s` test compilation is safe.
extends Control

const CliModes := preload("res://presentation/cli_modes.gd")
const DemoDriver := preload("res://presentation/demo_driver.gd")
const EventQueue := preload("res://presentation/event_queue.gd")
const HudScene := preload("res://ui/hud.tscn")
const InputMapSetup := preload("res://presentation/input_map_setup.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const MenuController := preload("res://presentation/menu_controller.gd")
const Pacing := preload("res://presentation/pacing.gd")
const Palette := preload("res://presentation/palette.gd")
const PhaseRouter := preload("res://presentation/phase_router.gd")
const WorldModel := preload("res://presentation/world_model.gd")

const IDLE_DEMO_MS := 60000.0

var content
var game
var saves
var config
var hud
var menu_controller
var demo_driver
var event_queue
var world_model
var palette
var play_seed: int = 7
var queued_commands: Array = []
var message_until_ms: float = 0.0
var frame_events: Array = []
var demo_accum_ms: float = 0.0
var current_phase_key: String = ""
var phase_scene: Node = null
var last_input_ms: float = 0.0
var cli: Dictionary = {}
var exit_code: int = 0
var running_smoke: bool = false
var now_override_ms: float = -1.0


func boot_services(seed_value: int = 7, home: String = "", injected: Dictionary = {}) -> bool:
	content = _resolve_service("content", "/root/Content", injected)
	game = _resolve_service("game", "/root/Game", injected)
	saves = _resolve_service("saves", "/root/Saves", injected)
	config = _resolve_service("config", "/root/Config", injected)
	if content == null or game == null or saves == null or config == null:
		exit_code = 1
		return false
	if content.registries().is_empty():
		content.load_content()
	if content.registries().is_empty():
		exit_code = 1
		return false
	if config.paths == null:
		config.setup()
	var regs: Dictionary = content.registries()
	saves.setup(regs, home)
	var attached_engine: Variant = injected.get("engine", null)
	if attached_engine != null:
		game.attach(attached_engine)
	else:
		game.start(seed_value, home)
	if game.engine == null:
		exit_code = 1
		return false
	var sinks: Dictionary = saves.make_sinks()
	game.engine.save_sink = sinks["save_sink"]
	game.engine.read_sink = sinks["read_sink"]
	game.engine.backup_sink = sinks["backup_sink"]
	game.engine.restore_sink = sinks["restore_sink"]
	game.engine.erase_sink = sinks["erase_sink"]
	play_seed = seed_value
	palette = Palette.new(regs)
	world_model = WorldModel.new(regs)
	menu_controller = MenuController.new(regs)
	demo_driver = DemoDriver.new(game.engine, regs)
	event_queue = EventQueue.new(config.time_lag)
	InputMapSetup.ensure_actions()
	if self is Control:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud = injected.get("hud", null)
	if hud == null:
		hud = HudScene.instantiate()
	if hud.get_parent() == null:
		add_child(hud)
	if hud is Control:
		hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.setup(regs, palette, config, saves)
	if not hud.is_connected("command_emitted", _on_command):
		hud.connect("command_emitted", _on_command)
	if not hud.is_connected("window_scale_changed", _on_window_scale):
		hud.connect("window_scale_changed", _on_window_scale)
	if not game.is_connected("events_received", _on_events):
		game.connect("events_received", _on_events)
	if not game.is_connected("config_echo_changed", _on_config_echo):
		game.connect("config_echo_changed", _on_config_echo)
	if not game.is_connected("phase_changed", _on_phase_changed):
		game.connect("phase_changed", _on_phase_changed)
	if is_inside_tree():
		get_window().size = Vector2i(1280, 720) * config.window_scale
	menu_controller.consume([], game.project())
	last_input_ms = float(Time.get_ticks_msec())
	_switch_phase(PhaseRouter.scene_key(game.project()))
	_apply_frame()
	return true


func _ready() -> void:
	cli = CliModes.parse_args(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	if not bool(cli["ok"]):
		exit_code = 1
		push_error(str(cli["error"]))
		get_tree().quit(1)
		return
	running_smoke = bool(cli["smoke"])
	if not boot_services(int(cli["seed"])):
		exit_code = 1
		get_tree().quit(1)
		return
	if running_smoke:
		var code: int = run_smoke()
		if code == 0 and str(cli["screenshot"]) != "":
			code = await capture_screenshot(str(cli["screenshot"]))
		exit_code = code
		get_tree().quit(code)
		return
	last_input_ms = float(Time.get_ticks_msec())


## Synchronous smoke sequence: dispatch the fixed CLI commands and fail on
## the first ERROR event.
func run_smoke() -> int:
	for cmd in CliModes.smoke_commands():
		var result: Array = _dispatch_command(cmd, true)
		for event in result:
			if typeof(event) == TYPE_DICTIONARY and str((event as Dictionary).get("kind", "")) == "ERROR":
				exit_code = 1
				return 1
	_apply_frame()
	exit_code = 0
	return 0


## Wait for the frame to draw, then save the viewport image to path.
func capture_screenshot(path: String) -> int:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return 1
	var err: int = img.save_png(path)
	return 0 if err == OK else 1


@warning_ignore("unused_parameter")
func _dispatch_command(cmd: Dictionary, immediate: bool = false) -> Array:
	var out: Dictionary = cmd.duplicate(true)
	var verb := str(out.get("verb", ""))
	if not demo_driver.is_active() and verb == "session.new":
		var args_v: Variant = out.get("args", null)
		if typeof(args_v) == TYPE_DICTIONARY:
			var args: Dictionary = args_v
			if not args.has("seed"):
				args["seed"] = play_seed
		elif args_v == null:
			out["args"] = {"seed": play_seed}
	var result: Array = game.dispatch(out)
	_apply_frame()
	return result


func _on_events(events: Array) -> void:
	event_queue.push(events)
	menu_controller.consume(events, game.project())
	var n_msgs := 0
	var has_error := false
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var kind := str((event as Dictionary).get("kind", ""))
		if kind == "MSG":
			n_msgs += 1
		elif kind == "ERROR":
			has_error = true
	if n_msgs > 0:
		message_until_ms = _now_ms() + float(Pacing.delay_ms(config.time_lag, n_msgs))
	if demo_driver.is_active() and has_error:
		demo_driver.stop_demo()
		_dispatch_command({"verb": "session.quit_to_menu", "actor": null, "args": {}}, true)
		last_input_ms = _now_ms()


func _on_config_echo(echo: Dictionary) -> void:
	config.update_from_echo(echo)
	event_queue.set_time_lag(config.time_lag)


func _on_command(cmd: Dictionary) -> void:
	queued_commands.append(cmd.duplicate(true))
	last_input_ms = _now_ms()


func handle_token(token: Variant) -> Variant:
	last_input_ms = _now_ms()
	if demo_driver.is_active():
		demo_driver.stop_demo()
		_dispatch_command({"verb": "session.quit_to_menu", "actor": null, "args": {}}, true)
		_apply_frame()
		return null
	if hud != null and hud.has_method("handle_navigation"):
		if bool(hud.handle_navigation(token)):
			_apply_frame()
			return null
	var cmd: Variant = menu_controller.handle_token(token)
	if cmd != null:
		_on_command(cmd)
	else:
		_apply_frame()
	return cmd


func _on_phase_changed(phase: String) -> void:
	_switch_phase(PhaseRouter.scene_key({"phase": phase}))
	if phase == "demo" and not demo_driver.is_active():
		demo_driver.start_demo()
	_apply_frame()


func _switch_phase(key: String) -> void:
	if key == "" or key == current_phase_key:
		return
	if phase_scene != null:
		phase_scene.call("exit")
		if phase_scene.get_parent() != null:
			phase_scene.get_parent().remove_child(phase_scene)
		phase_scene.free()
		phase_scene = null
	var path: String = PhaseRouter.scene_path(key)
	if path == "":
		return
	var packed = load(path)
	if packed == null:
		return
	var scene = packed.instantiate()
	if scene == null:
		return
	add_child(scene)
	phase_scene = scene
	phase_scene.call("enter", {"game": game, "hud": hud, "demo": demo_driver, "main": self})
	current_phase_key = key


func _now_ms() -> float:
	if now_override_ms >= 0.0:
		return now_override_ms
	return float(Time.get_ticks_msec())


func process_step(now_ms: float, dt_ms: float) -> void:
	if event_queue == null:
		return
	var drained: Array = event_queue.advance(dt_ms)
	if not drained.is_empty():
		frame_events.append_array(drained)
		_apply_frame()
	if not demo_driver.is_active() and now_ms >= message_until_ms and not queued_commands.is_empty():
		_dispatch_command(queued_commands.pop_front())
	if demo_driver.is_active():
		demo_accum_ms += dt_ms
		var step_threshold: float = float(max(1, Pacing.delay_ms(config.time_lag, 1)))
		if demo_accum_ms >= step_threshold:
			demo_accum_ms = 0.0
			var demo_result: Array = demo_driver.step()
			_on_events(demo_result)
			var key: String = PhaseRouter.scene_key(game.project())
			if key != current_phase_key:
				_switch_phase(key)
			if not demo_driver.is_active():
				_apply_frame()
	if (
		not demo_driver.is_active()
		and game.phase() == "boot"
		and queued_commands.is_empty()
		and now_ms - last_input_ms >= IDLE_DEMO_MS
	):
		_dispatch_command({"verb": "session.demo", "actor": null, "args": {}}, true)


func _process(delta: float) -> void:
	process_step(_now_ms(), delta * 1000.0)


func _unhandled_input(event: InputEvent) -> void:
	var token: Variant = InputTokens.translate_event(event)
	if token == null:
		return
	handle_token(token)
	get_viewport().set_input_as_handled()


func _on_window_scale(scale: int) -> void:
	if is_inside_tree():
		get_window().size = Vector2i(1280, 720) * scale


func _apply_frame() -> void:
	if game == null or hud == null:
		return
	var projection: Dictionary = game.project()
	hud.apply(
		projection,
		frame_events,
		menu_controller,
		world_model.model(projection),
		menu_controller.stock_rows
	)
	frame_events = []


func _resolve_service(key: String, path: String, injected: Dictionary):
	if injected.has(key) and injected[key] != null:
		return injected[key]
	return get_node_or_null(path)

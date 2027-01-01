# Version: 0.3.0-dev | 2027-01-01
## Game autoload: the session service boundary between presentation and the
## simulation engine. Owns the engine instance, forwards commands through
## CradleEngine.dispatch, and re-emits observable changes as signals so
## scenes never poll the aggregate.
extends Node

const CradleEngine := preload("res://sim/engine.gd")
const Persistence := preload("res://sim/persistence.gd")
const State := preload("res://sim/state.gd")

signal events_received(events: Array)
signal phase_changed(phase: String)
signal menu_changed(menu_id: String)
signal config_echo_changed(echo: Dictionary)

var engine: Variant = null
var seed: int = 0
var home: String = ""


## Build a fresh engine for seed_value rooted at p_home ("" = user://).
func start(seed_value: int = 7, p_home: String = "") -> bool:
	seed = seed_value
	home = p_home
	engine = CradleEngine.build_engine(seed_value, p_home)
	return engine != null


## Tests/embedding: adopt an existing engine (e.g. one whose sinks were
## wired elsewhere). Copies the engine's seed when it exposes one.
func attach(p_engine) -> void:
	engine = p_engine
	if p_engine != null:
		var value: Variant = p_engine.get("seed")
		if value != null:
			seed = int(value)


## Forward one command to the engine and signal what changed. The command
## is passed through untouched so malformed (non-Dictionary) envelopes still
## reach engine.dispatch and become ERROR events.
func dispatch(cmd: Variant) -> Array:
	if engine == null:
		return []
	var pre_phase: String = phase()
	var pre_menu: String = menu_id()
	# Snapshot the echo values: successful handlers mutate config_echo in
	# place, so a reference would already show the post-dispatch values.
	var pre_echo: Dictionary = _echo(engine.s).duplicate(true)
	var result: Array = engine.dispatch(cmd)
	events_received.emit(result)
	var post_phase: String = phase()
	if post_phase != pre_phase:
		phase_changed.emit(post_phase)
	var post_menu: String = menu_id()
	if post_menu != pre_menu:
		menu_changed.emit(post_menu)
	var post_echo: Dictionary = _echo(engine.s)
	if (
		_changed_value(post_echo.get("time_lag"), pre_echo.get("time_lag"))
		or _changed_value(post_echo.get("sound"), pre_echo.get("sound"))
	):
		config_echo_changed.emit(post_echo.duplicate(true))
	return result


## Detached read-only view of the aggregate for presentation.
func project() -> Dictionary:
	if engine == null:
		return {}
	return State.project(engine.s)


## Save-format snapshot of the live aggregate and RNG state.
func snapshot() -> Dictionary:
	if engine == null:
		return {}
	return Persistence.snapshot(engine.s, engine.rng)


func phase() -> String:
	if engine == null:
		return ""
	return str(engine.s.get("phase", ""))


func menu_id() -> String:
	if engine == null:
		return ""
	return str(engine.s.get("menu_id", ""))


## config_echo is always present after build_engine and in the placeholder,
## but a hand-built engine in tests may omit it; default to empty.
static func _echo(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("config_echo", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


## Type-gated comparison: cross-type equality can raise a runtime error in
## GDScript, and any type change is a change for signal purposes.
static func _changed_value(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return true
	return a != b

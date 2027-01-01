# Version: 0.3.0-dev | 2027-01-01
## Config autoload (spec §4.3): config.json persistence over Paths.
extends Node

const Paths := preload("res://platform/paths.gd")

var paths
var window_scale: int = 1
var time_lag: int = 4
var sound: bool = true
var debug: bool = false


func _ready() -> void:
	if paths == null:
		setup()


func setup(home: String = "", env = null) -> void:
	paths = Paths.resolve_paths(env)
	if home != "":
		paths = Paths.new(home, paths.content)
	var cfg: Dictionary = Paths.load_config(paths.config, env)
	window_scale = int(cfg["window_scale"])
	time_lag = int(cfg["time_lag"])
	sound = bool(cfg["sound"])
	debug = bool(cfg["debug"])


func document() -> Dictionary:
	return {
		"window_scale": window_scale, "time_lag": time_lag,
		"sound": sound, "debug": debug, "path": paths.config,
	}


func save() -> Variant:
	return Paths.save_config(document())


func update_from_echo(echo: Dictionary) -> bool:
	var new_lag: int = int(echo.get("time_lag", time_lag))
	var new_sound: bool = bool(echo.get("sound", sound))
	if new_lag == time_lag and new_sound == sound:
		return false
	time_lag = new_lag
	sound = new_sound
	save()
	return true


func set_window_scale(value: int) -> Variant:
	if value < 1 or value > 3:
		return {"__err__": "ValueError", "msg": "Invalid configuration"}
	window_scale = value
	return save()

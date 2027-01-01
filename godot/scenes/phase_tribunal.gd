# Version: 0.3.0-dev | 2027-01-01
## Tribunal phase scene: listens for game events and phase transitions while
## active.
extends "res://scenes/phase_scene.gd"


func signal_spec() -> Array:
	return [
		"game.events_received",
		"game.phase_changed",
	]

# Version: 0.3.0-dev | 2027-01-01
## Combat phase scene: listens for game events, phase transitions and HUD
## commands while active.
extends "res://scenes/phase_scene.gd"


func signal_spec() -> Array:
	return [
		"game.events_received",
		"game.phase_changed",
		"hud.command_emitted",
	]

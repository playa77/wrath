# Version: 0.3.0-dev | 2027-01-01
## Boot phase scene: listens for game events while active.
extends "res://scenes/phase_scene.gd"


func signal_spec() -> Array:
	return ["game.events_received"]

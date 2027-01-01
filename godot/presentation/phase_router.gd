# Version: 0.3.0-dev | 2027-01-01
## Maps simulation phases to presentation scene keys. The sim keeps its own
## phase vocabulary (SimTypes.PHASES); presentation scenes are keyed by what
## they render, so `encounter` shares the combat scene.
class_name PhaseRouter
extends RefCounted

const SCENES := {
	"boot": "boot",
	"post": "post",
	"trail": "trail",
	"site": "site",
	"encounter": "combat",
	"combat": "combat",
	"tribunal": "tribunal",
	"demo": "demo",
}


## Scene key for a projection, or "" when the phase is missing/unknown.
static func scene_key(projection: Dictionary) -> String:
	var phase_value: Variant = projection.get("phase")
	if typeof(phase_value) != TYPE_STRING:
		return ""
	var phase: String = phase_value
	if not SCENES.has(phase):
		return ""
	return str(SCENES[phase])


## Resource path for a scene key, or "" when the key is not a known scene.
static func scene_path(key: String) -> String:
	if not SCENES.values().has(key):
		return ""
	return "res://scenes/phase_%s.tscn" % key


## True when the phase transition should trigger a scene switch.
static func changed(prev_phase: String, next_phase: String) -> bool:
	return prev_phase != next_phase

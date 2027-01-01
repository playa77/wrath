# Version: 0.3.0-dev | 2027-01-01
## Shared phase scene base (State pattern): connects only the signals listed in
## signal_spec() while active and disconnects them on exit. Presentation only:
## Main supplies ctx objects and drives phase transitions. Subclasses override
## signal_spec() with their per-phase signal list.
extends Node

var active: bool = false
var ctx: Dictionary = {}
var events_seen: int = 0
var phases_seen: int = 0
var commands_seen: int = 0

var _connections: Array = []


func signal_spec() -> Array:
	return []


func connected_keys() -> Array:
	var keys: Array = []
	for conn in _connections:
		keys.append(str(conn["key"]))
	keys.sort()
	return keys


func enter(context: Dictionary) -> void:
	if active:
		exit()
	ctx = context
	active = true
	for spec in signal_spec():
		var parts: PackedStringArray = str(spec).split(".")
		if parts.size() != 2:
			continue
		var obj_key := parts[0]
		var sig_name := parts[1]
		var handler := _handler_for(sig_name)
		if handler == "":
			continue
		var obj: Variant = ctx.get(obj_key)
		if not (obj is Object) or not is_instance_valid(obj):
			continue
		if not obj.has_signal(sig_name):
			continue
		var callable := Callable(self, handler)
		if obj.is_connected(sig_name, callable):
			continue
		if obj.connect(sig_name, callable) != OK:
			continue
		_connections.append({
			"key": str(spec),
			"object": obj,
			"signal": sig_name,
			"callable": callable,
		})
	set_process(true)


func exit() -> void:
	for conn in _connections:
		var obj: Variant = conn["object"]
		if is_instance_valid(obj) and obj.is_connected(conn["signal"], conn["callable"]):
			obj.disconnect(conn["signal"], conn["callable"])
	_connections.clear()
	active = false
	ctx = {}
	set_process(false)


func _handler_for(signal_name: String) -> String:
	match signal_name:
		"events_received":
			return "_on_events"
		"phase_changed":
			return "_on_phase_changed"
		"command_emitted":
			return "_on_command"
	return ""


func _on_events(_events: Array) -> void:
	events_seen += 1


func _on_phase_changed(_phase: String) -> void:
	phases_seen += 1


func _on_command(_cmd: Dictionary) -> void:
	commands_seen += 1

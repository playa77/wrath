# Version: 0.3.0-dev | 2027-01-01
## Entity view factory: instantiates the view scene matching entity["kind"],
## binds it synchronously, parents it to the configured container (enabling
## y-sorting) and emits `created`. Tracks spawned views so `clear` can free them.
extends Node2D

const MEMBER_SCENE := preload("res://world/member_view.tscn")
const MENACE_SCENE := preload("res://world/menace_view.tscn")
const AUTOMATON_SCENE := preload("res://world/automaton_view.tscn")
const FEATURE_SCENE := preload("res://world/feature_view.tscn")

signal created(view: Node2D)

var _container: Node = null
var _views: Array = []


func set_container(target: Node) -> void:
	_container = target


## Spawn one entity view, bind it, add it to the container and emit `created`.
func spawn(entity: Dictionary, registry, palette) -> Node2D:
	var kind := str(entity.get("kind", "member"))
	var view
	match kind:
		"menace":
			view = MENACE_SCENE.instantiate()
		"automaton":
			view = AUTOMATON_SCENE.instantiate()
		"feature":
			view = FEATURE_SCENE.instantiate()
		_:
			view = MEMBER_SCENE.instantiate()
	if kind == "automaton" or kind == "feature":
		var states: Array = []
		var states_v: Variant = entity.get("states", [])
		if states_v is Array:
			states = (states_v as Array).duplicate()
		elif states_v is String and str(states_v) != "":
			states = [str(states_v)]
		view.bind(int(entity.get("symbol_id", -1)), states, registry, palette)
	else:
		view.bind(entity, registry, palette)
	var target := _resolve_container()
	if target != null:
		if target is Node2D:
			(target as Node2D).y_sort_enabled = true
		target.add_child(view)
	_views.append(view)
	created.emit(view)
	return view


func spawn_all(entities: Array, registry, palette) -> Array:
	var views: Array = []
	for entity_v in entities:
		if entity_v is Dictionary:
			views.append(spawn(entity_v, registry, palette))
	return views


## Frees every view spawned by this factory and clears the container.
func clear() -> void:
	for view_v in _views:
		if is_instance_valid(view_v):
			var view = view_v
			if view.get_parent() != null:
				view.get_parent().remove_child(view)
			view.free()
	_views.clear()


func count() -> int:
	return _views.size()


func _resolve_container() -> Node:
	if _container != null and is_instance_valid(_container):
		return _container
	var parent := get_parent()
	return parent if parent != null else null

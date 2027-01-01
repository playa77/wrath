# Version: 0.3.0-dev | 2027-01-01
## Presentation world scene: lazily builds Ground (TileMapLayer), Entities
## (y-sorted Node2D with an EntityFactory for party/foe/feature views), Camera
## and a screen-anchored SectorLabel overlay child, then applies a
## presentation model synchronously without needing a scene tree. Hidden
## cells stay empty; site features on unexplored cells are skipped; no
## autoloads are accessed.
extends Node2D

const TileAtlas := preload("res://presentation/tile_atlas.gd")
const EntityFactoryScene := preload("res://world/entity_factory.tscn")

var _built := false
var _ground: TileMapLayer
var _entities: Node2D
var _factory
var _camera: Camera2D
var _overlay: CanvasLayer
var _sector_label: Label
var _atlas: TileAtlas = null
var _atlas_palette = null
var _entity_views: Array = []
var _feature_views: Array = []


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_ground = TileMapLayer.new()
	_ground.name = "Ground"
	add_child(_ground)
	_entities = Node2D.new()
	_entities.name = "Entities"
	_entities.y_sort_enabled = true
	add_child(_entities)
	_factory = EntityFactoryScene.instantiate()
	_factory.name = "EntityFactory"
	_entities.add_child(_factory)
	_factory.set_container(_entities)
	_camera = Camera2D.new()
	_camera.name = "Camera"
	add_child(_camera)
	# CanvasLayer children live in screen space, so the sector readout stays
	# visible while Camera2D follows the party across the world map.
	_overlay = CanvasLayer.new()
	_overlay.name = "Overlay"
	add_child(_overlay)
	_sector_label = Label.new()
	_sector_label.name = "SectorLabel"
	_sector_label.position = Vector2(580.0, 8.0)
	_overlay.add_child(_sector_label)


## Apply a presentation model: render visible cells, spawn entity views, move
## the camera to the party cell and set the sector label. Error records return
## without touching current scene state.
func apply(model: Dictionary, registry, palette) -> void:
	_ensure_built()
	if model.has("__err__"):
		return
	if _atlas == null or _atlas_palette != palette:
		_atlas = TileAtlas.new(palette)
		_atlas_palette = palette
		_ground.tile_set = _atlas.tileset()
	_ground.clear()
	var tiles_v: Variant = model.get("tiles", [])
	var visible_v: Variant = model.get("visible", [])
	var tiles: Array = tiles_v if tiles_v is Array else []
	var visible: Array = visible_v if visible_v is Array else []
	for y in tiles.size():
		var tile_row_v: Variant = tiles[y]
		var vis_row_v: Variant = visible[y] if y < visible.size() else null
		if not (tile_row_v is Array) or not (vis_row_v is Array):
			continue
		var tile_row: Array = tile_row_v
		var vis_row: Array = vis_row_v
		for x in tile_row.size():
			if x >= vis_row.size() or not bool(vis_row[x]):
				continue
			var source_id: int = _atlas.source_id(str(tile_row[x]))
			if source_id < 0:
				continue
			_ground.set_cell(Vector2i(x, y), source_id, Vector2i.ZERO)
	var entities_v: Variant = model.get("entities", [])
	var entities: Array = []
	if entities_v is Array:
		for entity_v in (entities_v as Array):
			if entity_v is Dictionary:
				entities.append(entity_v)
	var features: Array = []
	var features_v: Variant = model.get("features", [])
	var map_kind := str(model.get("map_kind", ""))
	if features_v is Array:
		for feature_v in (features_v as Array):
			if not (feature_v is Dictionary):
				continue
			var feature: Dictionary = feature_v
			var cell: Variant = _parse_cell(feature.get("pos", null))
			if cell == null:
				continue
			var cell_pos: Vector2i = cell
			if map_kind == "site" and not _cell_visible(visible, cell_pos):
				continue
			var render_feature: Dictionary = feature.duplicate(false)
			render_feature["pos"] = cell_pos
			features.append(render_feature)
	var spawn_list: Array = []
	spawn_list.append_array(entities)
	spawn_list.append_array(features)
	_factory.clear()
	var views: Array = _factory.spawn_all(spawn_list, registry, palette)
	for i in views.size():
		var item: Dictionary = spawn_list[i]
		var cell_v: Variant = _parse_cell(item.get("pos", null))
		if cell_v is Vector2i:
			(views[i] as Node2D).position = _ground.map_to_local(cell_v)
	_entity_views = views.slice(0, entities.size())
	_feature_views = views.slice(entities.size())
	var cam_v: Variant = model.get("camera", Vector2i.ZERO)
	var cam_cell := Vector2i.ZERO
	if cam_v is Vector2i:
		cam_cell = cam_v
	elif cam_v is Array and (cam_v as Array).size() >= 2:
		cam_cell = Vector2i(int((cam_v as Array)[0]), int((cam_v as Array)[1]))
	_camera.position = _ground.map_to_local(cam_cell)
	_sector_label.text = str(model.get("sector_label", ""))
	_sector_label.visible = _sector_label.text != ""


func cell_count() -> int:
	_ensure_built()
	return _ground.get_used_cells().size()


## Party/foe entity views only (feature views are counted by feature_count).
func entity_count() -> int:
	_ensure_built()
	return _entity_views.size()


## Rendered world/site feature views after visibility filtering.
func feature_count() -> int:
	_ensure_built()
	return _feature_views.size()


static func _parse_cell(value: Variant) -> Variant:
	if value is Vector2i:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(int((value as Array)[0]), int((value as Array)[1]))
	return null


static func _cell_visible(visible: Array, cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= visible.size():
		return false
	var row_v: Variant = visible[cell.y]
	if not (row_v is Array):
		return false
	var row: Array = row_v
	if cell.x < 0 or cell.x >= row.size():
		return false
	return bool(row[cell.x])


func ground() -> TileMapLayer:
	_ensure_built()
	return _ground


func camera_position() -> Vector2:
	_ensure_built()
	return _camera.position


func sector_text() -> String:
	_ensure_built()
	return _sector_label.text

# Version: 0.3.0-dev | 2027-01-01
## Presentation tile atlas (spec §6.1): maps terrain keys to vendored
## isometric Kenney textures, one TileSetAtlasSource per key. Each source
## uses its texture's own size as the region size (terrain tiles range from
## 132x83 to 133x131) with exactly one tile at atlas origin.
extends RefCounted

const TILE_SIZE := Vector2i(132, 66)
const TILE_SOURCES := {
	"trail": "res://assets/kenney/isometriclandscape/landscapeTiles_014.png",
	"badlands": "res://assets/kenney/isometriclandscape/landscapeTiles_081.png",
	"swamp": "res://assets/kenney/isometriclandscape/landscapeTiles_013.png",
	"escarpment": "res://assets/kenney/isometriclandscape/landscapeTiles_041.png",
	"river": "res://assets/kenney/isometriclandscape/landscapeTiles_044.png",
	"water": "res://assets/kenney/isometriclandscape/landscapeTiles_066.png",
	"lava": "res://assets/kenney/isometriclandscape/landscapeTiles_020.png",
	"floor": "res://assets/kenney/isometriclandscape/landscapeTiles_027.png",
	"wall": "res://assets/kenney/isometriclandscape/landscapeTiles_003.png",
	"door": "res://assets/kenney/isometric_buildings/buildingTiles_005.png",
	"panel": "res://assets/kenney/isometric_buildings/buildingTiles_007.png",
	"trap": "res://assets/kenney/isometric_buildings/buildingTiles_019.png",
}
const TILE_TINTS := {
	"trail": "trail",
	"badlands": "badlands",
	"swamp": "fen",
	"escarpment": "stone",
	"river": "water",
	"water": "water",
	"lava": "lava",
	"floor": "stone",
	"wall": "stone_dark",
	"door": "trail",
	"panel": "brass",
	"trap": "warn",
}

var _palette
var _tileset: TileSet
var _source_ids: Dictionary = {}


func _init(palette) -> void:
	_palette = palette
	_tileset = TileSet.new()
	_tileset.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	_tileset.tile_size = TILE_SIZE
	var sid := 0
	for key in TILE_SOURCES:
		_source_ids[key] = sid
		var path: String = str(TILE_SOURCES[key])
		var tex: Texture2D = load(path)
		if tex == null:
			push_error("TileAtlas: failed to load texture for '%s': %s" % [key, path])
		else:
			var src := TileSetAtlasSource.new()
			src.texture = tex
			src.texture_region_size = Vector2i(tex.get_size())
			src.create_tile(Vector2i.ZERO)
			_tileset.add_source(src, sid)
		sid += 1


func tileset() -> TileSet:
	return _tileset


func source_id(key: String) -> int:
	return int(_source_ids.get(key, -1))


func tint(key: String) -> Color:
	var token: Variant = TILE_TINTS.get(key, null)
	if token == null:
		return Color.WHITE
	return _palette.rgb(str(token))


func terrain_keys() -> Array:
	return TILE_SOURCES.keys()

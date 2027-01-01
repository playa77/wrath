# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const ContentLoad := preload("res://platform/contentload.gd")
const Palette := preload("res://presentation/palette.gd")
const TileAtlas := preload("res://presentation/tile_atlas.gd")
const WorldModel := preload("res://presentation/world_model.gd")

const EXPECTED_TINTS := {
	"trail": "trail", "badlands": "badlands", "swamp": "fen",
	"escarpment": "stone", "river": "water", "water": "water",
	"lava": "lava", "floor": "stone", "wall": "stone_dark",
	"door": "trail", "panel": "brass", "trap": "warn",
}


func test_sources_exist_and_grid_tokens_are_all_mapped() -> void:
	var regs := ContentLoad.load_all("res://content")
	var atlas = TileAtlas.new(Palette.new(regs))
	for key in atlas.terrain_keys():
		t.is_true(FileAccess.file_exists(str(TileAtlas.TILE_SOURCES[key])), "asset exists for " + key)
		t.is_true(atlas.source_id(key) >= 0, "source id for " + key)
		var ts: TileSet = atlas.tileset()
		t.is_true(ts.tile_shape == TileSet.TILE_SHAPE_ISOMETRIC, "isometric tile shape")
		t.eq(ts.tile_size, TileAtlas.TILE_SIZE, "tile size")
		t.is_true(atlas.tint(key) is Color, "tint color for " + key)
		var tex: Texture2D = load(str(TileAtlas.TILE_SOURCES[key]))
		t.is_true(tex != null, "texture imported: " + key)
	# every grid token across shipped maps/sites is mapped
	var model = WorldModel.new(regs)
	for map_id in ["province", "deeps", "ziggurat_sun", "ziggurat_drowned"]:
		var m: Dictionary = model.model({"phase": "trail", "world": {"map_id": map_id, "pos": [0, 0], "sites": {}}, "expedition": {"members": []}, "roster": [], "combat": null})
		for row in m["tiles"]:
			for cell in row:
				t.is_true(atlas.source_id(str(cell)) >= 0, map_id + " token " + str(cell))
	for doc_path in regs:
		if not str(doc_path).begins_with("world/sites/"):
			continue
		var row: Dictionary = regs[doc_path]["rows"][0]
		for grid_row in row["grid"]:
			for cell in grid_row:
				t.is_true(atlas.source_id(str(cell)) >= 0, "site token " + str(cell))


func test_tilemap_layer_accepts_atlas_cells() -> void:
	var regs := ContentLoad.load_all("res://content")
	var atlas = TileAtlas.new(Palette.new(regs))
	var layer := TileMapLayer.new()
	layer.tile_set = atlas.tileset()
	layer.set_cell(Vector2i(2, 3), atlas.source_id("trail"), Vector2i.ZERO)
	t.eq(layer.get_cell_source_id(Vector2i(2, 3)), atlas.source_id("trail"), "cell source set")
	layer.free()


func test_atlas_order_regions_tints_and_unknown_keys() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette = Palette.new(regs)
	var atlas = TileAtlas.new(palette)
	var keys: Array = atlas.terrain_keys()
	t.eq(keys.size(), TileAtlas.TILE_SOURCES.size(), "terrain key count")
	t.eq(keys.size(), 12, "12 terrain keys")
	var expected_order := ["trail", "badlands", "swamp", "escarpment", "river", "water", "lava", "floor", "wall", "door", "panel", "trap"]
	t.eq(keys, expected_order, "terrain key order")
	var ts: TileSet = atlas.tileset()
	t.is_true(ts != null, "tileset built")
	t.eq(ts.get_source_count(), 12, "12 atlas sources")
	t.eq(atlas.source_id("bogus"), -1, "unknown key source id -1")
	t.eq(atlas.tint("bogus"), Color.WHITE, "unknown key tint white")
	for i in expected_order.size():
		var key: String = expected_order[i]
		t.eq(atlas.source_id(key), i, key + " source id order")
		t.is_true(ts.has_source(i), key + " source present")
		var src: TileSetAtlasSource = ts.get_source(i)
		var tex: Texture2D = load(str(TileAtlas.TILE_SOURCES[key]))
		t.is_true(src.texture == tex, key + " source texture")
		t.eq(src.texture_region_size, Vector2i(tex.get_size()), key + " region is texture size")
		t.eq(src.get_tiles_count(), 1, key + " has one tile")
		t.eq(src.get_tile_id(0), Vector2i.ZERO, key + " tile at origin")
		t.eq(atlas.tint(key), palette.rgb(str(EXPECTED_TINTS[key])), key + " tint matches palette token")

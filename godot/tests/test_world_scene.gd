# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 11 tests: entity views resolve sprites or placeholders,
## EntityFactory spawns/clears views, and IsometricWorld synchronously applies
## visible ground cells, entities, camera and sector label.
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Journey := preload("res://tests/harness/journey.gd")
const Palette := preload("res://presentation/palette.gd")
const Paths := preload("res://platform/paths.gd")
const SpriteRegistry := preload("res://presentation/sprite_registry.gd")
const State := preload("res://sim/state.gd")
const TileAtlas := preload("res://presentation/tile_atlas.gd")
const WorldModel := preload("res://presentation/world_model.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t11-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _instantiate_scene(path: String):
	if not ResourceLoader.exists(path):
		t.fail("missing scene: " + path)
		return null
	var packed = load(path)
	if packed == null:
		t.fail("scene failed to load: " + path)
		return null
	return packed.instantiate()


func test_world_scene_applies_province_model() -> void:
	var home := _home("province")
	var regs := ContentLoad.load_all("res://content")
	var palette = Palette.new(regs)
	var registry = SpriteRegistry.new(regs)
	var j = Journey.new(home, 7)
	j.muster()
	j.do("post.leave")
	t.eq(str(j.e.s["phase"]), "trail", "post.leave enters trail phase")
	var projection = State.project(j.e.s)
	var model: Dictionary = WorldModel.new(regs).model(projection)
	t.eq(str(model["map_id"]), "province", "province model")
	var world = _instantiate_scene("res://world/isometric_world.tscn")
	if world == null:
		Paths.remove_tree(home)
		return
	t.is_true(world is Node2D, "isometric world root is Node2D")
	world.apply(model, registry, palette)
	t.eq(world.cell_count(), 75 * 50, "province visible cell count")
	t.eq(world.ground().get_used_cells().size(), 75 * 50, "ground holds visible cells")
	t.eq(world.entity_count(), 6, "six party members spawned")
	var expected_feature_count: int = (model["features"] as Array).size()
	t.is_true(expected_feature_count > 0, "province model has features")
	t.eq(world.feature_count(), expected_feature_count, "province feature views spawned")
	t.eq(world.sector_text(), str(model["sector_label"]), "sector label text")
	t.is_true(world.sector_text() != "", "province has sector label")
	t.eq(
		world.camera_position(),
		world.ground().map_to_local(model["camera"]),
		"camera maps party pos"
	)
	var ground: TileMapLayer = world.ground()
	t.is_true(ground is TileMapLayer, "ground is TileMapLayer")
	t.eq(str(ground.name), "Ground", "ground node name")
	var entities_node = world.get_node_or_null("Entities")
	t.is_true(entities_node is Node2D, "Entities node present")
	if entities_node is Node2D:
		t.is_true(entities_node.y_sort_enabled, "Entities y_sort_enabled")
	t.is_true(world.get_node_or_null("Camera") is Camera2D, "Camera node present")
	var overlay_node = world.get_node_or_null("Overlay")
	t.is_true(overlay_node is CanvasLayer, "Overlay CanvasLayer node present")
	var sector_node = world.find_child("SectorLabel", true, false)
	t.is_true(sector_node is Label, "SectorLabel node present")
	if sector_node is Label:
		var ancestor: Node = (sector_node as Label).get_parent()
		var has_canvas_ancestor := false
		while ancestor != null:
			if ancestor is CanvasLayer:
				has_canvas_ancestor = true
			ancestor = ancestor.get_parent()
		t.is_true(
			has_canvas_ancestor,
			"SectorLabel screen-anchored under a CanvasLayer"
		)
	var atlas = TileAtlas.new(palette)
	t.eq(
		ground.get_cell_source_id(Vector2i(0, 0)),
		atlas.source_id(str(model["tiles"][0][0])),
		"tile source id at origin"
	)
	var cam_cell: Vector2i = model["camera"]
	t.eq(
		ground.get_cell_source_id(cam_cell),
		atlas.source_id(str(model["tiles"][cam_cell.y][cam_cell.x])),
		"tile source at party cell"
	)
	var views: Array = []
	if entities_node is Node2D:
		for child in entities_node.get_children():
			var script_v: Variant = child.get_script()
			if (
				script_v is Script
				and str((script_v as Script).resource_path) == "res://world/member_view.gd"
			):
				views.append(child)
	t.eq(views.size(), 6, "six member views under Entities")
	if views.size() > 0:
		var vis: Dictionary = views[0].visual()
		t.is_true(bool(vis["texture_loaded"]), "member sprite texture loaded")
		t.is_true(not bool(vis["placeholder"]), "member sprite not placeholder")
	var feature_views: Array = []
	if entities_node is Node2D:
		for child in entities_node.get_children():
			var script_v: Variant = child.get_script()
			if (
				script_v is Script
				and str((script_v as Script).resource_path) == "res://world/feature_view.gd"
			):
				feature_views.append(child)
	t.eq(feature_views.size(), expected_feature_count, "feature views under Entities")
	var expected_feature_symbols: Array = []
	var expected_feature_positions: Array = []
	for feature_v in (model["features"] as Array):
		if typeof(feature_v) != TYPE_DICTIONARY:
			continue
		expected_feature_symbols.append(int((feature_v as Dictionary)["symbol_id"]))
		expected_feature_positions.append(
			ground.map_to_local((feature_v as Dictionary)["pos"])
		)
	var actual_feature_symbols: Array = []
	var actual_feature_positions: Array = []
	for feature_view in feature_views:
		actual_feature_symbols.append(int(feature_view.symbol_id))
		actual_feature_positions.append((feature_view as Node2D).position)
	t.eq(actual_feature_symbols, expected_feature_symbols, "feature view symbol ids")
	t.eq(actual_feature_positions, expected_feature_positions, "feature view positions")
	if feature_views.size() > 0:
		var feature_vis: Dictionary = feature_views[0].visual()
		t.is_true(bool(feature_vis["texture_loaded"]), "feature sprite texture loaded")
		t.is_true(not bool(feature_vis["placeholder"]), "feature not placeholder")
	# Re-applying clears prior cells and entities instead of duplicating them.
	world.apply(model, registry, palette)
	t.eq(world.cell_count(), 75 * 50, "second apply keeps cell count")
	t.eq(world.entity_count(), 6, "second apply keeps entity count")
	t.eq(world.feature_count(), expected_feature_count, "second apply keeps feature count")
	world.free()
	Paths.remove_tree(home)


func test_fog_renders_only_visible_cells_and_error_model_is_ignored() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette = Palette.new(regs)
	var registry = SpriteRegistry.new(regs)
	var atlas = TileAtlas.new(palette)
	var fog_model := {
		"map_kind": "site",
		"width": 3,
		"height": 2,
		"tiles": [["wall", "floor", "door"], ["panel", "trap", "floor"]],
		"visible": [[true, true, false], [true, false, false]],
		"features": [],
		"entities": [],
		"camera": Vector2i(1, 0),
		"sector_label": "",
	}
	var world = _instantiate_scene("res://world/isometric_world.tscn")
	if world == null:
		return
	world.apply(fog_model, registry, palette)
	t.eq(world.cell_count(), 3, "only visible cells rendered")
	t.eq(world.feature_count(), 0, "no features spawned")
	var ground: TileMapLayer = world.ground()
	t.eq(
		ground.get_cell_source_id(Vector2i(0, 0)),
		atlas.source_id("wall"),
		"visible wall cell"
	)
	t.eq(
		ground.get_cell_source_id(Vector2i(1, 0)),
		atlas.source_id("floor"),
		"visible floor cell"
	)
	t.eq(
		ground.get_cell_source_id(Vector2i(0, 1)),
		atlas.source_id("panel"),
		"visible panel cell"
	)
	t.eq(ground.get_cell_source_id(Vector2i(2, 0)), -1, "hidden door cell empty")
	t.eq(ground.get_cell_source_id(Vector2i(1, 1)), -1, "hidden trap cell empty")
	t.eq(ground.get_cell_source_id(Vector2i(2, 1)), -1, "hidden floor cell empty")
	t.eq(world.entity_count(), 0, "no entities spawned")
	t.eq(world.sector_text(), "", "empty sector label")
	t.eq(
		world.camera_position(),
		ground.map_to_local(Vector2i(1, 0)),
		"camera follows model camera"
	)
	world.apply(
		{"__err__": "ContentError", "file": "world", "row": "bogus", "why": "unknown map"},
		registry,
		palette
	)
	t.eq(world.cell_count(), 3, "error model leaves cells unchanged")
	t.eq(world.camera_position(), ground.map_to_local(Vector2i(1, 0)), "camera unchanged")
	world.free()
	var fresh = _instantiate_scene("res://world/isometric_world.tscn")
	if fresh == null:
		return
	fresh.apply({"__err__": "ContentError"}, registry, palette)
	t.eq(fresh.cell_count(), 0, "error model renders nothing")
	t.eq(fresh.entity_count(), 0, "error model spawns nothing")
	t.eq(fresh.feature_count(), 0, "error model spawns no features")
	t.eq(fresh.camera_position(), Vector2.ZERO, "camera defaults to origin")
	t.eq(fresh.sector_text(), "", "sector label empty")
	fresh.free()


func test_site_features_respect_visibility_fog() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette = Palette.new(regs)
	var registry = SpriteRegistry.new(regs)
	var site_model := {
		"map_kind": "site",
		"width": 3,
		"height": 2,
		"tiles": [["wall", "floor", "door"], ["panel", "trap", "floor"]],
		"visible": [[true, true, false], [true, false, false]],
		"features": [
			{"kind": "feature", "feature_kind": "door", "id": 1, "name": "d",
				"pos": Vector2i(0, 0), "symbol_id": 309},
			{"kind": "feature", "feature_kind": "panel", "id": 2, "name": "p",
				"pos": Vector2i(1, 0), "symbol_id": 310},
			{"kind": "feature", "feature_kind": "trap", "id": 3, "name": "t",
				"pos": Vector2i(2, 0), "symbol_id": 318},
			{"kind": "feature", "feature_kind": "door", "id": 4, "name": "d2",
				"pos": Vector2i(1, 1), "symbol_id": 309},
			{"kind": "feature", "feature_kind": "panel", "id": 5, "name": "p2",
				"pos": Vector2i(0, 1), "symbol_id": 310},
		],
		"entities": [],
		"camera": Vector2i(1, 0),
		"sector_label": "",
	}
	var world = _instantiate_scene("res://world/isometric_world.tscn")
	if world == null:
		return
	world.apply(site_model, registry, palette)
	t.eq(world.entity_count(), 0, "no entity views for site features")
	t.eq(world.feature_count(), 3, "only visible site features spawned")
	var ground: TileMapLayer = world.ground()
	var entities_node = world.get_node_or_null("Entities")
	var feature_views: Array = []
	if entities_node is Node2D:
		for child in entities_node.get_children():
			var script_v: Variant = child.get_script()
			if (
				script_v is Script
				and str((script_v as Script).resource_path) == "res://world/feature_view.gd"
			):
				feature_views.append(child)
	var symbols: Array = []
	var positions: Array = []
	for feature_view in feature_views:
		symbols.append(int(feature_view.symbol_id))
		positions.append((feature_view as Node2D).position)
	t.eq(symbols, [309, 310, 310], "visible door/panel/trap feature symbols")
	t.eq(
		positions,
		[ground.map_to_local(Vector2i(0, 0)), ground.map_to_local(Vector2i(1, 0)),
			ground.map_to_local(Vector2i(0, 1))],
		"visible feature positions"
	)
	t.is_true(not symbols.has(318), "hidden trap feature skipped")
	world.free()


func test_world_feature_kinds_post_resthouse_site_return_render() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette = Palette.new(regs)
	var registry = SpriteRegistry.new(regs)
	var world_model := {
		"map_kind": "world",
		"width": 2,
		"height": 2,
		"tiles": [["trail", "trail"], ["trail", "trail"]],
		"visible": [[true, true], [true, true]],
		"features": [
			{"kind": "feature", "feature_kind": "post", "id": 1, "name": "post",
				"pos": Vector2i(0, 0), "symbol_id": 321},
			{"kind": "feature", "feature_kind": "resthouse", "id": 2, "name": "rest",
				"pos": Vector2i(1, 0), "symbol_id": 322},
			{"kind": "feature", "feature_kind": "site", "id": 3, "name": "site",
				"pos": Vector2i(0, 1), "symbol_id": 323},
			{"kind": "feature", "feature_kind": "return", "id": 4, "name": "return",
				"pos": Vector2i(1, 1), "symbol_id": 311},
		],
		"entities": [],
		"camera": Vector2i(0, 0),
		"sector_label": "AI",
	}
	var world = _instantiate_scene("res://world/isometric_world.tscn")
	if world == null:
		return
	world.apply(world_model, registry, palette)
	t.eq(world.feature_count(), 4, "four world feature views spawned")
	var entities_node = world.get_node_or_null("Entities")
	var symbols: Array = []
	if entities_node is Node2D:
		for child in entities_node.get_children():
			var script_v: Variant = child.get_script()
			if (
				script_v is Script
				and str((script_v as Script).resource_path) == "res://world/feature_view.gd"
			):
				symbols.append(int(child.symbol_id))
				var vis: Dictionary = child.visual()
				t.is_true(bool(vis["texture_loaded"]), "feature texture loaded for %d" % int(child.symbol_id))
	t.eq(symbols, [321, 322, 323, 311], "post/resthouse/site/return symbols render")
	world.free()


func test_entity_views_and_factory_spawn_bind_and_clear() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette = Palette.new(regs)
	var registry = SpriteRegistry.new(regs)
	var container := Node2D.new()
	container.name = "Entities"
	var factory = _instantiate_scene("res://world/entity_factory.tscn")
	if factory == null:
		container.free()
		return
	t.is_true(factory is Node2D, "factory root is Node2D")
	factory.set_container(container)
	var created: Array = []
	factory.created.connect(func(view): created.append(view))
	var member := {
		"kind": "member", "member_id": 1, "profession": "white_hunter",
		"symbol_id": 256, "pos": Vector2i(3, 4), "index": 0, "vital": "okay",
	}
	var member_view = factory.spawn(member, registry, palette)
	t.is_true(member_view is Node2D, "member view is Node2D")
	t.eq(created.size(), 1, "created fired for member")
	if created.size() > 0:
		t.is_true(created[0] == member_view, "created emits spawned view")
	t.is_true(container.y_sort_enabled, "container y_sort_enabled after spawn")
	t.eq(container.get_child_count(), 1, "member view added to container")
	var member_visual: Dictionary = member_view.visual()
	t.eq(
		member_visual["sprite"],
		"res://assets/kenney/items/genericItem_color_001.png",
		"member sprite path"
	)
	t.eq(member_visual["tint"], "trail", "member base tint token")
	t.is_true(not bool(member_visual["placeholder"]), "member not placeholder")
	t.is_true(bool(member_visual["texture_loaded"]), "member texture loaded")
	t.eq(member_visual["glyph"], "@", "member base glyph")
	t.is_true(member_visual["modulate"] is Color, "member modulate is Color")
	t.eq(member_visual["modulate"], palette.rgb("trail"), "member modulate matches palette")
	t.eq(member_view.symbol_id, 256, "member symbol_id")
	member_view.set_rank("front")
	var badge = member_view.get_node_or_null("RankLabel")
	t.is_true(badge is Label, "rank badge label added")
	if badge is Label:
		t.eq(badge.text, "front", "rank badge text")
		t.is_true(badge.visible, "rank badge visible")
	# Member state list derives from vital.
	member_view.bind(
		{"kind": "member", "profession": "white_hunter", "vital": "dead"},
		registry,
		palette
	)
	var dead_visual: Dictionary = member_view.visual()
	t.eq(dead_visual["tint"], "gore", "dead vital swaps tint")
	t.eq(dead_visual["glyph"], "%", "dead vital swaps glyph")
	var menace := {
		"kind": "menace", "foe_id": 1, "menace_id": 1, "symbol_id": 325,
		"rank": 1, "vital": "okay", "pos": Vector2i(4, 4),
	}
	var menace_view = factory.spawn(menace, registry, palette)
	t.eq(created.size(), 2, "created fired for menace")
	var menace_visual: Dictionary = menace_view.visual()
	t.eq(
		menace_visual["sprite"],
		"res://assets/kenney/microroguelike/tile_0000.png",
		"menace sprite path"
	)
	t.eq(menace_visual["tint"], "hide", "menace tint token")
	t.is_true(bool(menace_visual["texture_loaded"]), "menace texture loaded")
	t.is_true(not bool(menace_visual["placeholder"]), "menace not placeholder")
	menace_view.bind(
		{"kind": "menace", "symbol_id": 256, "vital": "okay", "dead": true},
		registry,
		palette
	)
	t.eq(menace_view.visual()["tint"], "gore", "menace dead flag swaps tint")
	menace_view.bind(
		{"kind": "menace", "symbol_id": 256, "status": ["sleeping"]},
		registry,
		palette
	)
	t.eq(menace_view.visual()["tint"], "sleep", "menace sleeping status swaps tint")
	var automaton := {"kind": "automaton", "symbol_id": 262, "states": []}
	var automaton_view = factory.spawn(automaton, registry, palette)
	t.eq(created.size(), 3, "created fired for automaton")
	var automaton_visual: Dictionary = automaton_view.visual()
	t.eq(
		automaton_visual["sprite"],
		"res://assets/kenney/microroguelike/tile_0008.png",
		"automaton sprite path"
	)
	t.eq(automaton_visual["tint"], "badlands", "automaton tint token")
	t.is_true(bool(automaton_visual["texture_loaded"]), "automaton texture loaded")
	var feature := {"kind": "feature", "symbol_id": 321, "pos": Vector2i(1, 1)}
	var feature_view = factory.spawn(feature, registry, palette)
	t.eq(created.size(), 4, "created fired for feature")
	t.eq(feature_view.symbol_id, 321, "feature symbol_id")
	var feature_visual: Dictionary = feature_view.visual()
	t.eq(
		feature_visual["sprite"],
		"res://assets/kenney/isometric_buildings/buildingTiles_002.png",
		"feature sprite path"
	)
	t.eq(feature_visual["tint"], "brass", "feature tint token")
	t.is_true(bool(feature_visual["texture_loaded"]), "feature texture loaded")
	t.is_true(not bool(feature_visual["placeholder"]), "feature not placeholder")
	var unknown_auto = factory.spawn(
		{"kind": "automaton", "symbol_id": 999, "states": []}, registry, palette
	)
	var ua: Dictionary = unknown_auto.visual()
	t.is_true(bool(ua["placeholder"]), "unknown automaton symbol placeholder")
	t.eq(ua["sprite"], "", "unknown automaton symbol empty sprite")
	t.is_true(not bool(ua["texture_loaded"]), "unknown automaton texture not loaded")
	var unknown_member = factory.spawn(
		{"kind": "member", "symbol_id": 999, "vital": "okay"}, registry, palette
	)
	var um: Dictionary = unknown_member.visual()
	t.is_true(bool(um["placeholder"]), "unknown member symbol placeholder")
	t.eq(um["sprite"], "", "unknown member symbol empty sprite")
	var unknown_prof = factory.spawn(
		{"kind": "member", "profession": "bogus_profession", "vital": "okay"},
		registry,
		palette
	)
	t.eq(unknown_prof.symbol_id, -1, "unknown profession symbol_id -1")
	var up: Dictionary = unknown_prof.visual()
	t.is_true(bool(up["placeholder"]), "unknown profession placeholder")
	t.eq(up["sprite"], "", "unknown profession empty sprite")
	factory.clear()
	t.eq(container.get_child_count(), 0, "clear removes spawned views")
	t.is_true(not is_instance_valid(member_view), "clear frees views")
	var batch: Array = factory.spawn_all([
		{"kind": "member", "symbol_id": 259, "vital": "okay"},
		{"kind": "menace", "symbol_id": 325, "vital": "okay"},
	], registry, palette)
	t.eq(batch.size(), 2, "spawn_all returns one view per entity")
	t.eq(container.get_child_count(), 2, "spawn_all adds views to container")
	t.eq(created.size(), 9, "created fired for every spawn")
	factory.clear()
	t.eq(container.get_child_count(), 0, "clear after spawn_all empties container")
	factory.free()
	container.free()

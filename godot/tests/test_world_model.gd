# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const ContentLoad := preload("res://platform/contentload.gd")
const WorldModel := preload("res://presentation/world_model.gd")


func _regs() -> Dictionary:
	return ContentLoad.load_all("res://content")


func test_province_model_dimensions_features_and_sector() -> void:
	var model = WorldModel.new(_regs())
	var proj := {"phase": "trail", "world": {"map_id": "province", "pos": [37, 24], "sites": {}},
		"expedition": {"members": [1, 2]}, "roster": [{"id": 1, "profession": "white_hunter", "vital": "okay"}, {"id": 2, "profession": "scout", "vital": "okay"}],
		"combat": null}
	var m: Dictionary = model.model(proj)
	t.eq(m["map_id"], "province", "province map id")
	t.eq(m["map_kind"], "world", "world map kind")
	t.eq(m["width"], 75, "province width")
	t.eq(m["height"], 50, "province height")
	t.eq(m["tiles"].size(), 50, "tile rows")
	t.eq(m["tiles"][0].size(), 75, "tile cols")
	t.eq(m["visible"].size(), 50, "visible rows")
	t.eq(m["visible"][0].size(), 75, "visible cols")
	t.eq(m["visible"][0][0], true, "province pre-surveyed")
	t.eq(m["camera"], Vector2i(37, 24), "camera at party")
	t.eq(m["sector_label"], "CIII", "sector label")
	t.is_true(m["features"].size() == 30, "province features")
	var post: Dictionary = m["features"].filter(func(f): return f["feature_kind"] == "post")[0]
	t.eq(post["symbol_id"], 321, "post symbol")
	t.eq(post["kind"], "feature", "feature entity kind")
	t.eq(typeof(post["id"]), TYPE_INT, "feature id is int")
	t.eq(typeof(post["pos"]), TYPE_VECTOR2I, "feature pos Vector2i")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "resthouse" and f["symbol_id"] == 322), "resthouse symbol")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "site" and f["symbol_id"] == 323), "site symbol")
	t.is_true(m["entities"].any(func(e): return e["kind"] == "member" and e["member_id"] == 1 and e["symbol_id"] == 256), "member entity symbol")
	t.is_true(m["entities"].any(func(e): return e["kind"] == "member" and e["member_id"] == 2 and e["symbol_id"] == 259), "scout entity symbol")
	var member: Dictionary = m["entities"][0]
	t.eq(member["pos"], Vector2i(37, 24), "member entity pos")
	t.eq(member["index"], 0, "member entity index")
	t.eq(member["vital"], "okay", "member entity vital")
	t.eq(typeof(member["member_id"]), TYPE_INT, "member_id is int")
	t.eq(WorldModel.profession_symbol_id("antiquarian_mesmerist"), 261, "profession symbol map")
	t.eq(WorldModel.profession_symbol_id("bogus"), -1, "unknown profession returns -1")
	t.eq(typeof(m["width"]), TYPE_INT, "width is int")
	t.eq(typeof(m["height"]), TYPE_INT, "height is int")


func test_site_fog_hides_unexplored_cells_and_overlays_features() -> void:
	var model = WorldModel.new(_regs())
	var proj := {"phase": "site", "world": {"map_id": "site01", "pos": [15, 22],
		"sites": {"site01": {"explored": [[15, 22], [14, 22]]}}},
		"expedition": {"members": []}, "roster": [], "combat": null}
	var m: Dictionary = model.model(proj)
	t.eq(m["map_kind"], "site", "site kind")
	t.eq(m["width"], 30, "site width")
	t.eq(m["height"], 24, "site height")
	t.eq(m["tiles"].size(), 24, "site tile rows")
	t.eq(m["tiles"][0].size(), 30, "site tile cols")
	t.eq(m["visible"].size(), 24, "site visible rows")
	t.eq(m["visible"][0].size(), 30, "site visible cols")
	t.eq(m["visible"][22][15], true, "explored entry visible")
	t.eq(m["visible"][22][14], true, "explored neighbor visible")
	t.eq(m["visible"][0][0], false, "unexplored hidden")
	t.eq(m["camera"], Vector2i(15, 22), "site camera at party")
	t.eq(m["sector_label"], "", "sites have no sector label")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "door"), "door features (object 'at' shape)")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "panel"), "panel features ([x,y] pair shape)")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "trap"), "trap features (object 'at' shape)")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "door" and f["symbol_id"] == 309), "door symbol")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "panel" and f["symbol_id"] == 310), "panel symbol")
	t.is_true(m["features"].any(func(f): return f["feature_kind"] == "trap" and f["symbol_id"] == 318), "trap symbol")
	t.eq(m["features"].size(), 6, "site01 feature count")
	var door: Dictionary = m["features"].filter(func(f): return f["feature_kind"] == "door")[0]
	t.eq(door["pos"], Vector2i(14, 16), "door pos from object 'at'")
	var panel: Dictionary = m["features"].filter(func(f): return f["feature_kind"] == "panel")[0]
	t.eq(panel["pos"], Vector2i(8, 16), "panel pos from pair")
	var trap: Dictionary = m["features"].filter(func(f): return f["feature_kind"] == "trap")[0]
	t.eq(trap["pos"], Vector2i(12, 18), "trap pos from object 'at'")
	t.eq(typeof(m["features"][0]["pos"]), TYPE_VECTOR2I, "feature pos Vector2i")


func test_unknown_map_returns_content_error_and_combat_foes_become_entities() -> void:
	var model = WorldModel.new(_regs())
	var bad: Dictionary = model.model({"phase": "trail", "world": {"map_id": "bogus"}})
	t.eq(bad["__err__"], "ContentError", "unknown map error kind")
	t.eq(bad["file"], "world", "unknown map error file")
	t.eq(bad["row"], "bogus", "unknown map error row")
	t.eq(bad["why"], "unknown map", "unknown map why")
	var bad_site: Dictionary = model.model({"phase": "site", "world": {"map_id": "site99"}})
	t.eq(bad_site["__err__"], "ContentError", "unknown site error kind")
	t.eq(bad_site["why"], "unknown map", "unknown site why")
	var proj := {"phase": "combat", "world": {"map_id": "province", "pos": [10, 10], "sites": {}},
		"expedition": {"members": [1]}, "roster": [{"id": 1, "profession": "scout", "vital": "okay"}],
		"combat": {"foes": [{"id": 1, "menace_id": 1, "rank": 1, "vital": "okay"}]}}
	var m: Dictionary = model.model(proj)
	var foe: Array = m["entities"].filter(func(e): return e["kind"] == "menace")
	t.eq(foe.size(), 1, "foe entity present")
	t.eq(foe[0]["symbol_id"], 325, "menace glyph symbol id")
	t.eq(foe[0]["foe_id"], 1, "foe id")
	t.eq(foe[0]["menace_id"], 1, "menace id")
	t.eq(foe[0]["rank"], 1, "foe rank")
	t.eq(foe[0]["pos"], Vector2i(10, 10), "foe pos at party")
	t.eq(foe[0]["vital"], "okay", "foe vital")
	t.eq(typeof(foe[0]["foe_id"]), TYPE_INT, "foe_id is int")
	t.eq(typeof(foe[0]["menace_id"]), TYPE_INT, "menace_id is int")
	t.eq(typeof(foe[0]["rank"]), TYPE_INT, "rank is int")
	t.eq(typeof(foe[0]["symbol_id"]), TYPE_INT, "foe symbol_id is int")
	var encounter_proj := proj.duplicate(true)
	encounter_proj["phase"] = "encounter"
	var enc: Dictionary = model.model(encounter_proj)
	t.eq(enc["entities"].filter(func(e): return e["kind"] == "menace").size(), 1, "encounter foe entity")


func test_world_map_dimensions_for_deeps_and_ziggurats() -> void:
	var model = WorldModel.new(_regs())
	for spec in [["deeps", 30, 15], ["ziggurat_sun", 18, 9], ["ziggurat_drowned", 18, 9]]:
		var map_id: String = spec[0]
		var m: Dictionary = model.model({"phase": "trail", "world": {"map_id": map_id, "pos": [5, 4], "sites": {}},
			"expedition": {"members": []}, "roster": [], "combat": null})
		t.eq(m["map_id"], map_id, map_id + " map id")
		t.eq(m["map_kind"], "world", map_id + " world kind")
		t.eq(m["width"], spec[1], map_id + " width")
		t.eq(m["height"], spec[2], map_id + " height")
		t.eq(m["tiles"].size(), spec[2], map_id + " tile rows")
		t.eq(m["tiles"][0].size(), spec[1], map_id + " tile cols")
		t.eq(m["visible"].size(), spec[2], map_id + " visible rows")
		t.eq(m["visible"][0][0], true, map_id + " visible")
		t.eq(m["camera"], Vector2i(5, 4), map_id + " camera")
		t.is_true(m["sector_label"] != "", map_id + " has sector label")
	var ziggurat: Dictionary = model.model({"phase": "trail", "world": {"map_id": "ziggurat_sun", "pos": [9, 8], "sites": {}},
		"expedition": {"members": []}, "roster": [], "combat": null})
	t.is_true(ziggurat["features"].any(func(f): return f["feature_kind"] == "return" and f["symbol_id"] == 311), "return symbol")
	var deeps: Dictionary = model.model({"phase": "trail", "world": {"map_id": "deeps", "pos": [4, 7], "sites": {}},
		"expedition": {"members": []}, "roster": [], "combat": null})
	t.eq(deeps["features"].size(), 2, "deeps features")


func test_all_sites_dimensions_and_missing_site_state_is_fogged() -> void:
	var regs := _regs()
	var model = WorldModel.new(regs)
	for n in range(1, 12):
		var site_id := "site%02d" % n
		var m: Dictionary = model.model({"phase": "site", "world": {"map_id": site_id, "pos": [0, 0], "sites": {}},
			"expedition": {"members": []}, "roster": [], "combat": null})
		t.eq(m["map_kind"], "site", site_id + " kind")
		t.eq(m["width"], 30, site_id + " width")
		t.eq(m["height"], 24, site_id + " height")
		t.eq(m["tiles"].size(), 24, site_id + " tile rows")
		t.eq(m["tiles"][0].size(), 30, site_id + " tile cols")
		t.eq(m["visible"].size(), 24, site_id + " visible rows")
		t.eq(m["visible"][0][0], false, site_id + " missing state hidden")
		t.eq(m["sector_label"], "", site_id + " no sector label")
		t.eq(m["camera"], Vector2i(0, 0), site_id + " camera")
		var row: Dictionary = regs["world/sites/" + site_id + ".json"]["rows"][0]
		var expected: int = (row.get("doors", []) as Array).size() + (row.get("panels", []) as Array).size() + (row.get("traps", []) as Array).size()
		t.eq(m["features"].size(), expected, site_id + " feature count")


func test_sector_label_boundaries_and_profession_symbol_table() -> void:
	t.eq(WorldModel.sector_label(Vector2i(0, 0)), "AI", "top-left sector")
	t.eq(WorldModel.sector_label(Vector2i(14, 9)), "AI", "first cell block")
	t.eq(WorldModel.sector_label(Vector2i(15, 10)), "BII", "second column, second row")
	t.eq(WorldModel.sector_label(Vector2i(37, 24)), "CIII", "example sector")
	t.eq(WorldModel.sector_label(Vector2i(74, 49)), "EV", "bottom-right sector")
	t.eq(WorldModel.profession_symbol_id("white_hunter"), 256, "white_hunter")
	t.eq(WorldModel.profession_symbol_id("pugilist"), 257, "pugilist")
	t.eq(WorldModel.profession_symbol_id("expedition_doctor"), 258, "expedition_doctor")
	t.eq(WorldModel.profession_symbol_id("scout"), 259, "scout")
	t.eq(WorldModel.profession_symbol_id("cat_burglar"), 260, "cat_burglar")
	t.eq(WorldModel.profession_symbol_id("antiquarian_mesmerist"), 261, "antiquarian_mesmerist")
	t.eq(WorldModel.profession_symbol_id(""), -1, "empty profession unknown")

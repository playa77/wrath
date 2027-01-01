# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Palette := preload("res://presentation/palette.gd")
const SpriteRegistry := preload("res://presentation/sprite_registry.gd")
const STATES := ["sleeping", "down", "unconscious", "dead", "hollowed", "mummified"]


func _regs() -> Dictionary:
	return ContentLoad.load_all("res://content")


func test_every_color_token_resolves_and_unknown_is_content_error() -> void:
	var regs := _regs()
	var palette := Palette.new(regs)
	for row in regs["text/color_tokens.json"]["rows"]:
		var token := str(row["id"])
		t.is_true(palette.has(token), "token " + token)
		var colour = palette.rgb(token)
		t.is_true(colour is Color, token + " is Color")
		var rgb_bytes = palette.bytes(token)
		t.eq(rgb_bytes.size(), 3, token + " has 3 channels")
		t.eq(int(rgb_bytes[0]), int(row["rgb"][0]), token + " r")
		t.is_true(not palette.has("absent"), "absent token unknown")
		var bad = palette.rgb("absent")
		t.eq(bad["__err__"], "ContentError", "unknown token error kind")
		t.eq(bad["file"], "color_tokens.json", "error file")
		t.eq(bad["row"], "absent", "error row")
		t.eq(bad["why"], "unknown token", "error why")


func test_every_symbol_and_state_variant_resolves() -> void:
	var regs := _regs()
	var palette := Palette.new(regs)
	var registry := SpriteRegistry.new(regs)
	var rows: Array = regs["presentation/symbols.json"]["rows"]
	t.eq(rows.size(), 112, "112 symbol rows")
	for row in rows:
		var sid := int(row["id"])
		t.is_true(ResourceLoader.exists(str(row["sprite"])) or FileAccess.file_exists(str(row["sprite"])), "sprite exists for %d: %s" % [sid, row["sprite"]])
		t.is_true(palette.has(str(row["tint"])), "tint token for %d" % sid)
		var base := registry.resolve(sid, [])
		t.is_true(not bool(base["placeholder"]), "no placeholder for %d" % sid)
		t.eq(base["sprite"], str(row["sprite"]), "base sprite %d" % sid)
		t.eq(base["tint"], str(row["tint"]), "base tint %d" % sid)
		t.eq(base["glyph"], row["glyph"], "base glyph %d" % sid)
		for state in (row.get("states", {}) as Dictionary).keys():
			var resolved := registry.resolve(sid, [str(state)])
			var variant: Dictionary = row["states"][state]
			t.eq(resolved["glyph"], variant.get("glyph", row["glyph"]), "%d %s glyph" % [sid, state])
			t.eq(resolved["tint"], str(variant.get("tint", row["tint"])), "%d %s tint" % [sid, state])
	for state in STATES:
		# every state name resolves even when a row lacks a variant
		var probe := registry.resolve(256, [state])
		t.is_true(probe.has("sprite"), "state %s resolves" % state)


func test_unknown_symbol_errors_and_low_ids_are_placeholders() -> void:
	var registry := SpriteRegistry.new(_regs())
	var low := registry.resolve(65, [])
	t.is_true(bool(low["placeholder"]), "id < 256 placeholder")
	t.eq(low["glyph"], 65, "low glyph is id")
	t.eq(low["tint"], "parchment", "low tint")
	t.eq(low["fg"], "parchment", "low fg")
	t.eq(low["bg"], "ink", "low bg")
	var bad = registry.resolve(999, [])
	t.eq(bad["__err__"], "ContentError", "unknown symbol kind")
	t.eq(bad["file"], "symbols.json", "unknown symbol file")
	t.eq(bad["row"], 999, "unknown symbol row")
	t.eq(bad["why"], "unknown symbol", "unknown symbol why")


func test_item_families_and_strain_profession_coverage_resolve() -> void:
	var regs := _regs()
	var registry := SpriteRegistry.new(regs)
	var palette := Palette.new(regs)
	for registry_name in ["items", "tonics", "folio_items", "valuables"]:
		var rows: Array = regs["registries/%s.json" % registry_name]["rows"]
		for i in rows.size():
			var tier := i % 5
			var got: Dictionary = registry.item_sprite(registry_name, str(rows[i].get("family", "")), tier)
			t.is_true(FileAccess.file_exists(str(got["sprite"])), "item sprite exists %s/%s" % [registry_name, rows[i]["id"]])
			t.is_true(palette.has(str(got["tint"])), "item tier tint token")
	for row in regs["registries/strains.json"]["rows"]:
		for profession in ["white_hunter", "pugilist", "expedition_doctor", "scout", "cat_burglar", "antiquarian_mesmerist"]:
			var got: Dictionary = registry.profession_sprite(profession, str(row["kind"]))
			t.is_true(FileAccess.file_exists(str(got["sprite"])), "profession sprite %s/%s" % [profession, row["kind"]])
			t.is_true(palette.has(str(got["tint"])), "profession tint token")
			if str(row["kind"]) == "strange":
				t.eq(got["tint"], "rare", "strange strain tint")
				t.eq(got["scale"], 1.1, "strange strain scale")
			else:
				t.eq(got["scale"], 1.0, "charter strain scale")


func test_all_variants_apply_in_sorted_order_and_swap_tint() -> void:
	var registry := SpriteRegistry.new(_regs())
	var dead := registry.resolve(256, ["dead"])
	t.eq(dead["tint"], "gore", "dead swaps tint")
	t.eq(dead["glyph"], "%", "dead swaps glyph")
	var mummified := registry.resolve(331, ["mummified"])
	t.eq(mummified["tint"], "ash", "mummified swaps tint")
	t.eq(mummified["fg"], "ash", "mummified swaps fg")
	# sorted(["dead", "sleeping"]) applies dead then sleeping: sleeping
	# overrides fg/tint while dead's glyph stays (Python symbolmap order).
	var combined := registry.resolve(256, ["dead", "sleeping"])
	t.eq(combined["glyph"], "%", "dead glyph survives sleeping")
	t.eq(combined["fg"], "sleep", "sleeping fg applied last")
	t.eq(combined["tint"], "sleep", "sleeping tint applied last")

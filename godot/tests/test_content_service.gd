# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const Content := preload("res://autoload/content.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const ItemDef := preload("res://platform/defs/item_def.gd")
const MenaceDef := preload("res://platform/defs/menace_def.gd")
const MapDef := preload("res://platform/defs/map_def.gd")
const SiteDef := preload("res://platform/defs/site_def.gd")
const ScriptDef := preload("res://platform/defs/script_def.gd")


func _fresh() -> Variant:
	var svc = Content.new()
	t.is_true(svc.load_content("res://content", true), "pack loads and audits clean: " + str(svc.last_error))
	return svc


func test_loads_all_48_registries_into_typed_defs() -> void:
	var svc = _fresh()
	t.eq(svc.registries().size(), 48, "48 registry documents")
	t.eq(svc.items().size(), 182, "182 item identities (D01)")
	t.is_true(svc.items()[0] is ItemDef, "ItemDef resource")
	t.eq(svc.items()[0].registry, "items", "first item group")
	t.eq(svc.menaces().size(), 78, "78 menaces")
	t.is_true(svc.menaces()[0] is MenaceDef, "MenaceDef")
	t.eq(svc.menaces()[0].id, 1, "menace id thawed to int")
	t.eq(svc.menaces()[0].hp, 6, "menace hp thawed to int")
	t.eq(svc.feats().size(), 58, "58 feats")
	t.eq(svc.strains().size(), 15, "15 strains")
	t.eq(svc.professions().size(), 6, "6 professions")
	t.eq(svc.posts().size(), 17, "17 posts")
	t.eq(svc.maps().size(), 4, "4 world maps")
	t.eq(svc.maps()[0] is MapDef, true, "MapDef")
	t.eq(svc.maps()[0].width, 75, "province width int")
	t.eq(svc.sites().size(), 11, "11 sites")
	t.eq(svc.sites()[0] is SiteDef, true, "SiteDef")
	t.eq(svc.sites()[0].width, 30, "site width int")
	var scripts: Array = svc.scripts()
	t.is_true(scripts.size() > 0, "scripts flattened")
	t.eq(scripts[0] is ScriptDef, true, "ScriptDef")
	t.eq(svc.text("bad_args"), "Invalid command arguments.", "text lookup")
	t.eq(svc.text("no_such_text_id"), "no_such_text_id", "missing text falls back to id")
	svc.free()


func test_typed_defs_are_frozen_and_getters_return_copies() -> void:
	var svc = _fresh()
	var menace = svc.menaces()[0]
	t.is_true(menace.is_frozen(), "defs frozen")
	menace.hp = 999
	t.eq(menace.hp, 6, "frozen def ignores writes")
	var regs: Dictionary = svc.registries()
	regs["registries/menaces.json"]["rows"][0]["hp"] = 999
	t.eq(int(svc.registries()["registries/menaces.json"]["rows"][0]["hp"]), 6, "registries() returns a copy")
	var data: Dictionary = svc.data()
	data["menaces"][0]["hp"] = 999
	t.eq(int(svc.data()["menaces"][0]["hp"]), 6, "data() returns a copy")
	svc.free()


func test_audit_runs_in_dev_and_rejects_violations_only_when_enabled() -> void:
	var svc = _fresh()
	var bad: Dictionary = ContentLoad.load_all("res://content").duplicate(true)
	bad["registries/menaces.json"]["rows"][0]["glyph_symbol_id"] = 999
	t.eq(svc.load_regs(bad, true), false, "audit violation rejects when audit enabled")
	t.is_true(svc.last_error != "", "last_error names the violation")
	t.is_true(svc.load_regs(bad, false), "audit skipped when disabled")
	t.eq(svc.menaces().size(), 78, "defs still built without audit")
	svc.free()


func test_check_summary_remains_python_parity() -> void:
	# ContentLoad.check keeps Python's count (ANCHOR_CHECKS empty + rules);
	# the Godot audit runs in Content.load_content/load_regs instead.
	t.is_true(ContentLoad.check("res://content"), "check passes")

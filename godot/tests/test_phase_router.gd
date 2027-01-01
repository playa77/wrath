# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const PhaseRouter := preload("res://presentation/phase_router.gd")
const SimTypes := preload("res://sim/types.gd")


func test_every_sim_phase_maps_to_a_scene_key() -> void:
	for phase in SimTypes.PHASES:
		var key: String = PhaseRouter.scene_key({"phase": phase})
		t.is_true(key != "", phase + " maps to a scene key")
		t.is_true(PhaseRouter.scene_path(key).begins_with("res://scenes/phase_"), phase + " has a scene path")
	t.eq(PhaseRouter.scene_key({"phase": "encounter"}), "combat", "encounter renders as combat")
	t.eq(PhaseRouter.scene_key({"phase": "combat"}), "combat", "combat scene key")
	t.eq(PhaseRouter.scene_key({}), "", "missing phase returns empty")
	t.eq(PhaseRouter.scene_key({"phase": "bogus"}), "", "unknown phase empty")
	t.eq(PhaseRouter.scene_path("nope"), "", "unknown scene path empty")
	t.is_true(PhaseRouter.changed("post", "trail"), "changed detects transition")
	t.is_true(not PhaseRouter.changed("post", "post"), "changed false for same phase")


func test_scene_path_for_known_keys() -> void:
	t.eq(PhaseRouter.scene_path("boot"), "res://scenes/phase_boot.tscn", "boot scene path")
	t.eq(PhaseRouter.scene_path("combat"), "res://scenes/phase_combat.tscn", "combat scene path")
	t.eq(PhaseRouter.scene_path(""), "", "empty scene path is unknown")

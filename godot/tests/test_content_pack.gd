# Version: 0.2.0 | 2026-12-31
## Real-data audit tests (AC-Content / D01–04): the shipped pack audits
## clean, and every seeded corruption makes the audit report the oracle's
## exact violation. Corruptions are built on in-memory clones
## (regs.duplicate(true)) — the content files themselves are never
## touched. Mirrors tests/test_content_pack.py::test_full_pack_audit and
## test_anchor_corruption_is_rejected (there the mutated pack is copied
## to tmp_path and load_all raises; the Godot port mutates the clone and
## the audit reports).
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const ContentAudit := preload("res://platform/contentaudit.gd")


func test_full_pack_audit() -> void:
	# Python composes load → audit (run inside load_all) → lint → check;
	# the Godot port runs the audit as an explicit step after load_all.
	var regs := ContentLoad.load_all("res://content")
	t.is_true(not regs.is_empty(), "the pack must load before auditing")
	t.eq(ContentAudit.audit(regs), [], "shipped pack audits clean")
	t.is_true(ContentLoad.lint_strings(regs), "shipped pack lints clean")
	t.is_true(
		ContentLoad.check("res://content"),
		"check parity: Validated 48 registry files; 1 anchor suites."
	)


func test_dropped_menace_row_breaks_count() -> void:
	# Dropping menace 78 (a mummified-anchor member) trips the row-count
	# contract "menaces: row rows: expected 78 rows".
	var regs := ContentLoad.load_all("res://content")
	var bad: Dictionary = regs.duplicate(true)
	bad["registries/menaces.json"]["rows"].pop_back()
	var violations := ContentAudit.audit(bad)
	t.is_true(not violations.is_empty(), "a corrupted count must be flagged")
	t.is_true(_mentions(violations, "menaces"), "the violation mentions menaces")
	t.is_true(
		violations.has("menaces: row rows: expected 78 rows"),
		"the count violation's oracle text"
	)
	t.eq(ContentAudit.audit(regs), [], "the clone's corruption never leaked into the loaded regs")


func test_unknown_menace_symbol_breaks_cross_reference() -> void:
	# Menace 1's glyph_symbol_id points at no symbol row → the menaces→
	# symbols cross-reference fires. Parsed JSON ids are floats here, so
	# the seeded id matches that typing.
	var regs := ContentLoad.load_all("res://content")
	var bad: Dictionary = regs.duplicate(true)
	bad["registries/menaces.json"]["rows"][0]["glyph_symbol_id"] = 424242.0
	var violations := ContentAudit.audit(bad)
	t.is_true(not violations.is_empty(), "a broken cross-reference must be flagged")
	t.is_true(
		violations.has("menaces: row 1: invalid symbol or XP"),
		"the cross-reference violation's oracle text"
	)


func test_site_width_drift_breaks_fixed_dimensions() -> void:
	# Sites are locked to 30×24; a width of 31 fails the fixed map check.
	var regs := ContentLoad.load_all("res://content")
	var bad: Dictionary = regs.duplicate(true)
	bad["world/sites/site01.json"]["rows"][0]["width"] = 31.0
	var violations := ContentAudit.audit(bad)
	t.is_true(not violations.is_empty(), "dimension drift must be flagged")
	t.is_true(
		violations.has("world/sites/site01.json: row grid: invalid dimensions"),
		"the dimension violation's oracle text"
	)


func test_walled_off_script_square_is_unreachable() -> void:
	# Walling the four neighbors of script square (6, 19) proves the
	# flood fill excludes sealed squares: the oracle raises exactly this
	# violation for the same mutated pack.
	var regs := ContentLoad.load_all("res://content")
	var bad: Dictionary = regs.duplicate(true)
	var grid: Array = bad["world/sites/site01.json"]["rows"][0]["grid"]
	for cell in [[19, 5], [19, 7], [18, 6], [20, 6]]:
		grid[cell[0]][cell[1]] = "wall"
	var violations := ContentAudit.audit(bad)
	t.is_true(not violations.is_empty(), "a sealed script square must be flagged")
	t.is_true(
		violations.has("world/scripts/site01.json: row site01_6_19_0: script square unreachable"),
		"the reachability violation's oracle text"
	)


func _mentions(violations: Array, word: String) -> bool:
	for v in violations:
		if String(v).contains(word):
			return true
	return false

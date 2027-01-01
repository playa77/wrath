# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 18: FR traceability map checks. Parses docs/fr_coverage.md
## (repo root, above godot/) and asserts the 95 FR rows link only existing
## Godot test files, with the three FR-UIX rows linking presentation tests.
extends "res://tests/harness/base_test.gd"

const EXPECTED_ROW_COUNT := 95
const UIX_EXPECTED_LINKS := {
	"FR-UIX-001": [
		"../godot/tests/test_ui_core_panels.gd",
		"../godot/tests/test_ui_reachability.gd",
		"../godot/tests/test_world_scene.gd",
	],
	"FR-UIX-002": [
		"../godot/tests/test_menu_controller.gd",
		"../godot/tests/test_input_tokens.gd",
		"../godot/tests/test_input_map.gd",
		"../godot/tests/test_ui_reachability.gd",
	],
	"FR-UIX-003": [
		"../godot/tests/test_config_service.gd",
		"../godot/tests/test_game_service.gd",
		"../godot/tests/test_ui_platform_screens.gd",
	],
}


func _docs_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../docs").simplify_path()


func _coverage_path() -> String:
	return ProjectSettings.globalize_path("res://") \
		.path_join("../docs/fr_coverage.md").simplify_path()


## Parse `| FR-... | ... |` table rows into [{id, evidence, links}].
func _parse_rows(text: String) -> Array:
	var link_re := RegEx.new()
	link_re.compile("\\[([^\\]]+)\\]\\(([^)]+)\\)")
	var rows: Array = []
	for raw_line in text.split("\n"):
		var line := String(raw_line).strip_edges()
		if not line.begins_with("| FR-"):
			continue
		var parts := line.split("|")
		var id := parts[1].strip_edges() if parts.size() > 2 else ""
		var evidence := parts[2].strip_edges() if parts.size() > 2 else ""
		var links: Array = []
		for match in link_re.search_all(evidence):
			links.append(match.get_string(2).strip_edges())
		rows.append({"id": id, "evidence": evidence, "links": links})
	return rows


func test_fr_rows_are_95_unique_and_linked() -> void:
	var path := _coverage_path()
	t.is_true(FileAccess.file_exists(path), "docs/fr_coverage.md exists at %s" % path)
	var text := FileAccess.get_file_as_string(path)
	t.is_true(text != "", "docs/fr_coverage.md readable")
	var rows := _parse_rows(text)
	t.eq(rows.size(), EXPECTED_ROW_COUNT, "95 FR rows")
	var seen := {}
	for row in rows:
		var id: String = row["id"]
		t.is_true(not seen.has(id), "unique FR id: %s" % id)
		seen[id] = true
		var links: Array = row["links"]
		t.is_true(links.size() >= 1, "%s has at least one test link" % id)
		for target in links:
			var tgt := String(target)
			t.is_true(
				tgt.begins_with("../godot/tests/"),
				"%s link %s uses ../godot/tests/" % [id, tgt]
			)
			t.is_true(tgt.ends_with(".gd"), "%s link %s ends with .gd" % [id, tgt])
			var abs_target := _docs_dir().path_join(tgt).simplify_path()
			t.is_true(
				FileAccess.file_exists(abs_target),
				"%s link target exists: %s" % [id, tgt]
			)
			t.is_true(
				not tgt.begins_with("../tests/"),
				"%s has no Python ../tests/ link (%s)" % [id, tgt]
			)
		t.is_true(
			not String(row["evidence"]).contains("test_presentation.py"),
			"%s has no test_presentation.py link" % id
		)


func test_ui_row_links_presentation_tests() -> void:
	var rows := _parse_rows(FileAccess.get_file_as_string(_coverage_path()))
	var by_id := {}
	for row in rows:
		by_id[row["id"]] = row
	for id in UIX_EXPECTED_LINKS:
		t.is_true(by_id.has(id), "%s row exists" % id)
		if not by_id.has(id):
			continue
		var links: Array = by_id[id]["links"]
		for expected in UIX_EXPECTED_LINKS[id]:
			t.is_true(
				links.has(expected),
				"%s links presentation test %s" % [id, expected]
			)

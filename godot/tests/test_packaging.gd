# Version: 0.3.0-dev | 2027-01-01
## Packaging and CI-gate checks. Read-only text checks guard the export
## presets, asset import sidecars, and the godot-verify workflow steps;
## the actual Linux export + packaged smoke runs in CI.
extends "res://tests/harness/base_test.gd"

const PRESETS_PATH := "res://export_presets.cfg"
const PROJECT_PATH := "res://project.godot"
const GITIGNORE_PATH := "res://.gitignore"
const ASSETS_DIR := "res://assets"

const PRESET_NAMES := ["Linux", "Windows Desktop", "macOS"]
const PRESET_PLATFORMS := ["Linux", "Windows Desktop", "macOS"]
const PRESET_EXPORT_PATHS := [
	"build/linux/cradle.x86_64",
	"build/windows/cradle.exe",
	"build/macos/cradle.zip",
]


func test_export_presets_schema_and_order() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(PRESETS_PATH)
	t.eq(err, OK, "export_presets.cfg parses as ConfigFile")
	if err != OK:
		return
	t.is_true(not cfg.has_section("preset.3"), "exactly three presets (no preset.3)")
	for i in PRESET_NAMES.size():
		var section := "preset.%d" % i
		var options := section + ".options"
		var has_section := cfg.has_section(section)
		t.is_true(has_section, section + " exists")
		if has_section:
			t.eq(cfg.get_value(section, "name", ""), PRESET_NAMES[i], "preset %d name" % i)
			t.eq(
				cfg.get_value(section, "platform", ""),
				PRESET_PLATFORMS[i],
				"preset %d platform" % i
			)
			t.eq(
				cfg.get_value(section, "export_filter", ""),
				"all_resources",
				"preset %d export_filter" % i
			)
			var include := str(cfg.get_value(section, "include_filter", ""))
			t.is_true(include.contains("*.json"), "preset %d include_filter ships JSON" % i)
			t.eq(
				cfg.get_value(section, "export_path", ""),
				PRESET_EXPORT_PATHS[i],
				"preset %d export_path" % i
			)
			var runnable = cfg.get_value(section, "runnable", false)
			t.eq(runnable, i == 0, "preset %d runnable is %s" % [i, str(i == 0)])
		var has_options := cfg.has_section(options)
		t.is_true(has_options, options + " exists")
		if not has_options:
			continue
		t.eq(
			cfg.get_value(options, "custom_template/debug", null),
			"",
			"preset %d custom_template/debug empty" % i
		)
		t.eq(
			cfg.get_value(options, "custom_template/release", null),
			"",
			"preset %d custom_template/release empty" % i
		)
		if i == 0:
			t.eq(
				cfg.get_value(options, "binary_format/embed_pck", false),
				true,
				"Linux embeds the PCK"
			)
			t.eq(
				cfg.get_value(options, "binary_format/architecture", ""),
				"x86_64",
				"Linux architecture is x86_64"
			)
		if i == 1:
			t.eq(
				cfg.get_value(options, "binary_format/architecture", ""),
				"x86_64",
				"Windows architecture is x86_64"
			)


func test_project_declares_main_scene() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(PROJECT_PATH)
	t.eq(err, OK, "project.godot parses as ConfigFile")
	if err != OK:
		return
	t.eq(
		cfg.get_value("application", "run/main_scene", ""),
		"res://scenes/main.tscn",
		"project.godot declares run/main_scene"
	)
	t.eq(
		cfg.get_value("application", "config/version", ""),
		"0.3.0",
		"project.godot declares version 0.3.0"
	)


func test_assets_have_import_sidecars() -> void:
	var files: Array = []
	_collect_files(ASSETS_DIR, files)
	var assets := 0
	var sidecars := 0
	for path in files:
		if path.ends_with(".import"):
			sidecars += 1
			continue
		if path.ends_with(".png") or path.ends_with(".ttf"):
			assets += 1
			t.is_true(
				FileAccess.file_exists(path + ".import"),
				path + " has a committed .import sidecar"
			)
	t.is_true(assets > 0, "vendored assets found under res://assets")
	t.is_true(sidecars > 0, "vendored assets include .import sidecars")


func test_gitignore_ignores_generated_files() -> void:
	var text := FileAccess.get_file_as_string(GITIGNORE_PATH)
	t.is_true(text != "", "godot/.gitignore readable")
	var lines := PackedStringArray()
	for raw_line in text.split("\n"):
		lines.append(raw_line.strip_edges())
	t.is_true(lines.has("*.uid"), "godot/.gitignore ignores *.uid")
	t.is_true(lines.has(".godot/"), "godot/.gitignore ignores .godot/")


func test_verify_workflow_gates() -> void:
	var workflow := _workflow_text()
	t.is_true(workflow != "", "verify.yml readable")
	var godot_job := _job_block(workflow, "godot-verify")
	t.is_true(godot_job != "", "godot-verify job present")
	t.eq(_job_block(workflow, "verify"), "", "Python verify job removed")
	t.is_true(
		godot_job.contains("timeout-minutes: 30"),
		"godot-verify has timeout-minutes: 30"
	)
	for token in [
		"--import",
		"SCRIPT ERROR",
		"xvfb-run",
		"--screenshot",
		"--export-release",
		"--smoke",
		"linux_release.x86_64",
	]:
		t.is_true(godot_job.contains(token), "godot-verify contains %s" % token)
	for forbidden in [
		"setup-python",
		"pytest",
		"pyinstaller",
		"cradle-content-check",
		"tools/parity.py",
		"python -m pip",
	]:
		t.is_true(
			not workflow.contains(forbidden),
			"workflow has no Python/oracle token: %s" % forbidden
		)


# --- helpers -------------------------------------------------------------


## Read the workflow above godot/ (repo root .github/workflows/verify.yml).
func _workflow_text() -> String:
	return FileAccess.get_file_as_string(
		_repo_root().path_join(".github/workflows/verify.yml")
	)


## Repository root above the Godot project directory (res:// -> godot/).
func _repo_root() -> String:
	var project_dir := ProjectSettings.globalize_path("res://")
	return project_dir.trim_suffix("/").get_base_dir()


func test_python_oracle_removed() -> void:
	var repo_root := _repo_root()
	for rel in ["src", "tests", "tools", "deploy", "golden/parity"]:
		t.is_true(
			not DirAccess.dir_exists_absolute(repo_root.path_join(rel)),
			rel + " directory is removed"
		)
	t.is_true(
		not FileAccess.file_exists(repo_root.path_join("pyproject.toml")),
		"pyproject.toml is removed"
	)
	t.is_true(
		FileAccess.file_exists(repo_root.path_join("golden/hashes.json")),
		"golden/hashes.json remains"
	)
	t.is_true(
		FileAccess.file_exists(repo_root.path_join("golden/golden_good.txt")),
		"golden/golden_good.txt remains"
	)


## Slice one top-level job block (2-space-indented job key) out of YAML text.
func _job_block(workflow: String, job: String) -> String:
	var lines: Array = []
	var inside := false
	for raw_line in workflow.split("\n"):
		var line := String(raw_line)
		var stripped := line.strip_edges()
		if line.begins_with("  ") and not line.begins_with("   ") \
				and stripped.ends_with(":") and not stripped.begins_with("#"):
			inside = stripped == job + ":"
			continue
		if inside:
			lines.append(line)
	return "\n".join(lines)


func _collect_files(path: String, out: Array) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := path + "/" + entry
			if dir.current_is_dir():
				_collect_files(full, out)
			else:
				out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()

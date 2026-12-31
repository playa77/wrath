# Version: 0.2.0 | 2026-12-31
## Headless test runner: godot --headless --path godot -s res://tests/harness/run_tests.gd -- --filter <sub>
## Discovers res://tests/**/test_*.gd (excluding harness/), runs each test_*
## method, prints one line per failure, exits 1 on any failure.
## Fresh-tree notes (verified against Godot 4.8-stable headless):
## - Test scripts extend the base by path ("res://tests/harness/base_test.gd");
##   class_name references do not resolve without an editor/import-generated
##   global class cache, which clean CI trees never have.
## - The --filter flag arrives via OS.get_cmdline_user_args(), not
##   OS.get_cmdline_args().
## - A script that fails to compile is counted as a failure (exit 1); calling
##   .new() on it would abort _init and leave the engine looping forever.
extends SceneTree

var failures: Array = []
var current := ""
var passed := 0

func tree() -> SceneTree:
	return self

# --- assert helpers (methods used via t) -------------------------------
func eq(got, want, note := "") -> void:
	if typeof(got) != typeof(want) or got != want:
		fail("expected %s, got %s%s" % [str(want), str(got), _n(note)])

func is_true(cond: bool, note := "") -> void:
	if not cond:
		fail("expected true%s" % _n(note))

func is_null(v, note := "") -> void:
	if v != null:
		fail("expected null, got %s%s" % [str(v), _n(note)])

func _n(note: String) -> String:
	return (" — " + note) if note != "" else ""

func fail(msg: String) -> void:
	failures.append("%s: %s" % [current, msg])

func begin(name: String) -> void:
	current = name

func end() -> void:
	passed += 1

# --- runner ------------------------------------------------------------
func _init() -> void:
	var filter := ""
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--filter" and i + 1 < args.size():
			filter = args[i + 1]
		i += 1
	var files := _collect("res://tests")
	var file_count := 0
	for f in files:
		if filter != "" and not f.contains(filter):
			continue
		file_count += 1
		var script: GDScript = load(f)
		if script == null or not script.can_instantiate():
			begin(f.get_file())
			fail("script failed to load or compile")
			continue
		var instance = script.new()
		instance.t = self
		for method in instance.get_method_list():
			if method.name.begins_with("test_"):
				begin("%s:%s" % [f.get_file(), method.name])
				instance.callv(method.name, [])
				end()
	var line := "%d files, %d passed, %d failures" % [file_count, passed, failures.size()]
	print(line)
	for f in failures:
		print("FAIL " + f)
	quit(1 if failures.size() > 0 else 0)

func _collect(path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := path + "/" + name
		if dir.current_is_dir():
			if name != "harness" and not name.begins_with("."):
				out.append_array(_collect(full))
		elif name.begins_with("test_") and name.ends_with(".gd"):
			out.append(full)
		name = dir.get_next()
	dir.list_dir_end()
	return out

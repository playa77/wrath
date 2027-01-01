# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const CliModes := preload("res://presentation/cli_modes.gd")

func test_parse_defaults_and_flags() -> void:
	var d: Dictionary = CliModes.parse_args(PackedStringArray([]))
	t.eq(d["ok"], true, "empty ok")
	t.eq(d["seed"], 7, "default seed 7")
	t.eq(d["smoke"], false, "default smoke false")
	t.eq(d["screenshot"], "", "default screenshot empty")
	var a: Dictionary = CliModes.parse_args(PackedStringArray(["--headless", "--path", "godot", "--smoke", "--seed", "11", "--screenshot", "/tmp/x.png"]))
	t.eq(a["ok"], true, "engine flags ignored")
	t.eq(a["smoke"], true, "smoke parsed")
	t.eq(a["seed"], 11, "seed parsed")
	t.eq(a["screenshot"], "/tmp/x.png", "screenshot parsed")
	t.eq(CliModes.parse_args(PackedStringArray(["--seed=3"]))["seed"], 3, "equals form")
	var bad: Dictionary = CliModes.parse_args(PackedStringArray(["--seed"]))
	t.eq(bad["ok"], false, "missing seed value rejected")
	t.is_true(bad["error"] != "", "missing value error text")

func test_missing_or_invalid_option_values_are_rejected() -> void:
	var shot: Dictionary = CliModes.parse_args(PackedStringArray(["--screenshot"]))
	t.eq(shot["ok"], false, "missing screenshot value rejected")
	t.is_true(shot["error"] != "", "missing screenshot error text")
	t.eq(CliModes.parse_args(PackedStringArray(["--screenshot="]))["ok"], false, "empty equals screenshot rejected")
	var bad_seed: Dictionary = CliModes.parse_args(PackedStringArray(["--seed=abc"]))
	t.eq(bad_seed["ok"], false, "non-integer seed rejected")
	t.is_true(bad_seed["error"] != "", "bad seed error text")
	t.eq(CliModes.parse_args(PackedStringArray(["--seed", ""]))["ok"], false, "empty seed rejected")
	var eq_shot: Dictionary = CliModes.parse_args(PackedStringArray(["--seed=0", "--screenshot=/tmp/y.png", "--unknown", "value"]))
	t.eq(eq_shot["ok"], true, "valid equals flags ok")
	t.eq(eq_shot["seed"], 0, "seed 0 accepted")
	t.eq(eq_shot["screenshot"], "/tmp/y.png", "screenshot equals form")
	t.eq(eq_shot["error"], "", "no error on success")


func test_smoke_commands_exact_sequence() -> void:
	var cmds: Array = CliModes.smoke_commands()
	t.eq(cmds.size(), 5, "five smoke commands")
	t.eq(cmds[0], {"verb": "session.new", "actor": null, "args": {}}, "1 new")
	t.eq(cmds[1], {"verb": "chr.add", "actor": null, "args": {"member": 1}}, "2 add")
	t.eq(cmds[2], {"verb": "session.save", "actor": null, "args": {"slot": 1}}, "3 save")
	t.eq(cmds[3], {"verb": "session.quit_to_menu", "actor": null, "args": {}}, "4 quit")
	t.eq(cmds[4], {"verb": "session.continue", "actor": null, "args": {"slot": 1}}, "5 continue")
	(cmds[1]["args"] as Dictionary)["member"] = 99
	var fresh: Array = CliModes.smoke_commands()
	t.eq(fresh[1]["args"], {"member": 1}, "fresh args dictionaries each call")

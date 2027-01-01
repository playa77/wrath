# Version: 0.2.0 | 2026-12-31
## Task 12 machinery tests: Journey engine wiring (isolated home, dispatch +
## envelope + director-scan plumbing, path BFS oracle vectors) and the
## factored sim_cli script parser (shorthand, JSON lines, comments/blanks,
## exact bad-line errors). Task 13 updates the boot session.new path (starter
## six + stock now land) while still asserting an unknown director module
## returns runtime_module_not_ported. Full Journey walks/settles run in the
## director-wave parity scripts once those directors land.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const SimCli := preload("res://tools/sim_cli.gd")


## Fresh absolute isolated home (user://tmp-test-<tag>-<pid>-<usec>).
func _home(tag: String) -> String:
	var rel := "user://tmp-test-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func test_journey_builds_engine_in_isolated_home() -> void:
	var home := _home("journey_boot")
	var j = Journey.new(home, 7)
	t.is_true(j != null, "Journey constructed")
	t.is_true(j.e != null, "engine built")
	t.eq(j.e.s["phase"], "boot", "boot placeholder phase")
	t.eq(j.e.s["config_echo"]["version"], "0.3.0", "config_echo version")
	t.eq(j.e.home, home, "engine home is the isolated journey home")
	t.eq(j.commands, [], "command log starts empty")
	t.is_true(
		not DirAccess.dir_exists_absolute(home.path_join("saves")),
		"isolated home has no saves before any command"
	)
	t.is_true(j.e.data.has("menus"), "content tables loaded")
	Paths.remove_tree(home)


func test_journey_do_dispatch_and_director_scan_errors() -> void:
	var home := _home("journey_errors")
	var j = Journey.new(home, 7)
	var before: String = JSON.stringify(j.e.s)
	# Unknown menu option: core menu_choose rejects via runtime_unknown_option.
	var res: Array = j.do("menu.choose", {"option": 999}, null, true)
	t.eq(res.size(), 1, "one ERROR event")
	t.eq(res[0]["kind"], "ERROR", "ERROR kind")
	t.eq(res[0]["data"]["verb"], "menu.choose", "dispatch verb stamped")
	t.eq(res[0]["data"]["reason"], "Unknown option.", "unknown-option text reason")
	t.eq(JSON.stringify(j.e.s), before, "failed dispatch rolled back")
	t.eq(j.commands, [], "allow_error=true does not record commands (Python parity)")
	# Boot menu option 1 dispatches session.new; the creation + outfitter
	# directors are scanned and complete it: autosave SAVE_WRITTEN then the
	# post MENU with the starter six in the roster. The director scan still
	# resolves an unknown module to the not-ported record (proving the lookup
	# path was not removed when the first directors landed).
	var boot: Array = j.do("menu.choose", {"option_key": "1"}, null, true)
	t.eq(boot.size(), 2, "session.new emits SAVE_WRITTEN + MENU")
	t.eq(boot[0]["kind"], "SAVE_WRITTEN", "autosave emitted first")
	t.eq(boot[1]["kind"], "MENU", "post menu emitted second")
	t.eq(boot[1]["data"]["menu_id"], "post", "post menu served")
	t.eq(j.e.s["phase"], "post", "session.new entered post")
	t.eq(j.e.s["roster"].size(), 6, "starter six created")
	var missing: Variant = j.e.call_director("__unported__", "handler", {})
	t.is_true(
		typeof(missing) == TYPE_DICTIONARY and (missing as Dictionary).has("__err__"),
		"unknown director returns an error record"
	)
	t.eq(
		str((missing as Dictionary).get("__err__", "")),
		"DomainError",
		"unknown director record kind"
	)
	t.eq(
		str((missing as Dictionary).get("reason", "")),
		"runtime_module_not_ported",
		"unknown director yields the not-ported module reason"
	)
	t.eq(j.commands, [], "still no recorded commands")
	# Successful command path records the envelope and returns events.
	var ok: Array = j.do("menu.choose", {"configure": "sound"})
	t.eq(ok.size(), 2, "configure emits STATE + SFX_FLAG")
	t.eq(ok[ok.size() - 1]["kind"], "SFX_FLAG", "configure emits SFX_FLAG")
	t.eq(j.e.s["config_echo"]["sound"], false, "sound toggled")
	t.eq(j.commands.size(), 1, "successful command recorded")
	t.eq(
		j.commands[0],
		{"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}},
		"recorded command envelope"
	)
	Paths.remove_tree(home)


func test_journey_path_bfs_matches_python_oracle() -> void:
	var home := _home("journey_path")
	var j = Journey.new(home, 7)
	t.eq(j.path([37, 24]), [], "path to current position is empty")
	t.eq(j.path([37, 23]), ["N"], "north step")
	t.eq(j.path([38, 24]), ["E"], "east step")
	t.eq(j.path(Vector2i(38, 24)), ["E"], "Vector2i destination accepted")
	t.eq(j.path([36, 24]), ["W"], "west step")
	t.eq(j.path([37, 25]), ["S"], "south step")
	# Python oracle (tests/harness.py Journey.path) values, seed-7 boot state.
	t.eq(
		j.path([30, 30]),
		["S", "S", "S", "S", "S", "S", "W", "W", "W", "W", "W", "W", "W"],
		"mixed BFS route matches Python oracle"
	)
	var border: Array = j.path([2, 2])
	t.eq(border.size(), 57, "long route length matches Python oracle")
	var pos := [37, 24]
	var deltas := {"N": [0, -1], "S": [0, 1], "E": [1, 0], "W": [-1, 0]}
	var clear_of_border := true
	for d in border:
		var delta: Array = deltas[d]
		pos[0] = int(pos[0]) + int(delta[0])
		pos[1] = int(pos[1]) + int(delta[1])
		if pos[0] == 0 or pos[0] == 74 or pos[1] == 0 or pos[1] == 49:
			clear_of_border = false
	t.is_true(clear_of_border, "province-border squares are never entered")
	t.eq(pos, [2, 2], "route ends at goal")
	Paths.remove_tree(home)


func test_sim_cli_parse_shorthand_and_json_lines() -> void:
	var dir := _home("simcli_parse")
	var path := dir.path_join("script.txt")
	write_text(
		path,
		"# comment\n"
		+ "\n"
		+ "chr.add {\"member\": 1}\n"
		+ "session.new\n"
		+ "{\"verb\":\"chr.add\",\"actor\":2,\"args\":{\"member\":3}}\n"
	)
	var res: Dictionary = SimCli.parse_script(path)
	t.is_true(bool(res["ok"]), "parse ok")
	t.eq(res["error"], "", "no error")
	var cmds: Array = res["commands"]
	t.eq(cmds.size(), 3, "comments and blanks skipped; three commands")
	t.eq(cmds[0]["lineno"], 3, "first command line number")
	t.eq(
		cmds[0]["cmd"],
		{"verb": "chr.add", "actor": null, "args": {"member": 1}},
		"shorthand verb + JSON payload"
	)
	t.eq(typeof(cmds[0]["cmd"]["args"]["member"]), TYPE_INT, "JSON ints thaw to int")
	t.eq(cmds[1]["lineno"], 4, "bare shorthand line number")
	t.eq(
		cmds[1]["cmd"],
		{"verb": "session.new", "actor": null, "args": {}},
		"shorthand without payload defaults args to {}"
	)
	t.eq(cmds[2]["lineno"], 5, "JSON-line number")
	t.eq(
		cmds[2]["cmd"],
		{"verb": "chr.add", "actor": 2, "args": {"member": 3}},
		"full JSON-line command preserved"
	)
	Paths.remove_tree(dir)


func test_sim_cli_parse_rejects_bad_lines() -> void:
	var dir := _home("simcli_bad")
	var path := dir.path_join("bad.txt")
	write_text(path, "# ok\nchr.add {bad json}\n")
	var res: Dictionary = SimCli.parse_script(path)
	t.is_true(not bool(res["ok"]), "bad payload rejected")
	t.eq(res["error"], "%s:2: invalid command" % path, "exact path:lineno error")
	t.eq(res["commands"], [], "no partial commands returned on error")
	var path2 := dir.path_join("bad2.txt")
	write_text(path2, "{\"verb\": \"session.new\"\n")
	var res2: Dictionary = SimCli.parse_script(path2)
	t.is_true(not bool(res2["ok"]), "malformed JSON line rejected")
	t.eq(res2["error"], "%s:1: invalid command" % path2, "exact JSON-line error")
	# Python partition(" ") keeps a leading space in the payload; JSON tolerates it.
	var path3 := dir.path_join("ok.txt")
	write_text(path3, "chr.add  {\"member\": 2}\n")
	var res3: Dictionary = SimCli.parse_script(path3)
	t.is_true(bool(res3["ok"]), "multi-space shorthand accepted")
	t.eq(res3["commands"][0]["cmd"]["args"], {"member": 2}, "payload parsed")
	Paths.remove_tree(dir)


func test_sim_cli_execute_dump_events_hash_and_summary() -> void:
	var dir := _home("simcli_exec")
	var script := dir.path_join("configure.txt")
	write_text(script, "menu.choose {\"configure\": \"sound\"}\n")
	var config := {
		"window_scale": 1,
		"time_lag": 4,
		"sound": false,
		"debug": false,
		"version": "0.3.0",
	}
	var stream := [
		{"kind": "STATE", "tick": 1, "data": {"config": config}},
		{"kind": "SFX_FLAG", "tick": 1, "data": {"name": "config"}},
	]
	var event_hash: String = PyJson.event_stream_hash(stream)
	var dump: Dictionary = SimCli.execute(PackedStringArray([
		script, "--seed", "7", "--dump-events", "--home", dir
	]))
	t.eq(int(dump["exit_code"]), 0, "dump-events exit 0")
	t.eq(str(dump["stderr"]), "", "dump-events stderr empty")
	t.eq(
		str(dump["stdout"]),
		"%s\n%s\nREPLAY_HASH %s\n" % [
			PyJson.dumps(stream[0]), PyJson.dumps(stream[1]), event_hash
		],
		"dump-events: canonical JSON line per event + final REPLAY_HASH"
	)
	var hashed: Dictionary = SimCli.execute(PackedStringArray([
		script, "--seed", "7", "--hash", "--home", dir
	]))
	t.eq(int(hashed["exit_code"]), 0, "--hash exit 0")
	t.eq(str(hashed["stderr"]), "", "--hash stderr empty")
	t.eq(str(hashed["stdout"]), event_hash + "\n", "--hash prints only the hash")
	var summary_res: Dictionary = SimCli.execute(PackedStringArray([
		script, "--seed", "7", "--home", dir
	]))
	t.eq(int(summary_res["exit_code"]), 0, "summary exit 0")
	t.eq(str(summary_res["stderr"]), "", "summary stderr empty")
	var parser := JSON.new()
	t.eq(parser.parse(str(summary_res["stdout"])), OK, "summary is valid JSON")
	var parsed: Dictionary = parser.get_data()
	t.eq(parsed.size(), 2, "summary top-level has two keys")
	t.is_true(parsed.has("summary") and parsed.has("replay_hash"), "summary keys")
	var summary: Dictionary = parsed["summary"]
	t.eq(int(summary["tick"]), 1, "summary tick")
	t.eq(str(summary["phase"]), "boot", "summary phase")
	t.eq(summary["config_echo"]["sound"], false, "summary config_echo")
	t.eq(str(summary["event_hash"]), event_hash, "summary event_hash")
	t.eq(
		str(parsed["replay_hash"]),
		"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
		"empty draw log replay hash is sha256('')"
	)
	Paths.remove_tree(dir)


func test_sim_cli_execute_blanks_save_written() -> void:
	var dir := _home("simcli_save")
	var fixture := FileAccess.get_file_as_string("res://tests/fixtures/python_save.json")
	t.is_true(fixture.length() > 0, "python save fixture readable")
	write_text(dir.path_join("saves/slot1.json"), fixture)
	var script := dir.path_join("backup.txt")
	write_text(script, "util.backup {\"member\": 1, \"slot\": 1}\n")
	var expected_event := {"kind": "SAVE_WRITTEN", "tick": 1, "data": {}}
	var expected_hash: String = PyJson.event_stream_hash([expected_event])
	var dump: Dictionary = SimCli.execute(PackedStringArray([
		script, "--seed", "7", "--dump-events", "--home", dir
	]))
	t.eq(int(dump["exit_code"]), 0, "backup dump exit 0: " + str(dump["stderr"]))
	t.eq(str(dump["stderr"]), "", "backup dump stderr empty")
	t.eq(
		str(dump["stdout"]),
		PyJson.dumps(expected_event) + "\nREPLAY_HASH " + expected_hash + "\n",
		"SAVE_WRITTEN data blanked before dump + hash"
	)
	t.is_true(not str(dump["stdout"]).contains(dir), "host path absent from dump")
	t.is_true(
		FileAccess.file_exists(dir.path_join("backups/member1.json")),
		"backup command really executed"
	)
	Paths.remove_tree(dir)


func test_sim_cli_execute_error_paths() -> void:
	var dir := _home("simcli_errors")
	var bad_cmd := dir.path_join("bad_cmd.txt")
	write_text(bad_cmd, "menu.choose {\"option\": 999}\n")
	var res: Dictionary = SimCli.execute(PackedStringArray([
		bad_cmd, "--seed", "7", "--dump-events", "--home", dir
	]))
	t.eq(int(res["exit_code"]), 1, "dispatch ERROR exits 1")
	t.eq(str(res["stdout"]), "", "dispatch ERROR writes no stdout")
	t.is_true(
		str(res["stderr"]).begins_with(bad_cmd + ":1: "),
		"dispatch ERROR prints path:lineno prefix"
	)
	t.is_true(
		str(res["stderr"]).contains("Unknown option."),
		"dispatch ERROR includes result payload"
	)
	var bad_json := dir.path_join("bad_json.txt")
	write_text(bad_json, "chr.add {oops}\n")
	var jres: Dictionary = SimCli.execute(PackedStringArray([
		bad_json, "--home", dir
	]))
	t.eq(int(jres["exit_code"]), 1, "parse error exits 1")
	t.eq(str(jres["stdout"]), "", "parse error writes no stdout")
	t.eq(str(jres["stderr"]), bad_json + ":1: invalid command\n", "parse error message")
	var missing: Dictionary = SimCli.execute(PackedStringArray([
		dir.path_join("nope.txt"), "--home", dir
	]))
	t.eq(int(missing["exit_code"]), 1, "missing script exits 1")
	t.is_true(
		str(missing["stderr"]).contains("cannot read script"), "missing script message"
	)
	var no_script: Dictionary = SimCli.execute(PackedStringArray(["--seed", "7"]))
	t.eq(int(no_script["exit_code"]), 1, "missing script arg exits 1")
	t.is_true(str(no_script["stderr"]).contains("missing script"), "missing arg message")
	var bad_seed: Dictionary = SimCli.execute(PackedStringArray([
		bad_cmd, "--seed", "x", "--home", dir
	]))
	t.eq(int(bad_seed["exit_code"]), 1, "bad seed exits 1")
	t.is_true(str(bad_seed["stderr"]).contains("invalid --seed"), "bad seed message")
	Paths.remove_tree(dir)

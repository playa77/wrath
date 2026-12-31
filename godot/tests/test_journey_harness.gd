# Version: 0.2.0 | 2026-12-31
## Task 12 machinery tests: Journey engine wiring (isolated home, dispatch +
## envelope + director-scan plumbing, path BFS oracle vectors) and the
## factored sim_cli script parser (shorthand, JSON lines, comments/blanks,
## exact bad-line errors). Full Journey walks/settles run in the director-wave
## parity scripts once those directors land.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const SimCli := preload("res://tools/sim_cli.gd")


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path.path_join(entry)
			if dir.current_is_dir():
				_remove_tree(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


## Fresh absolute isolated home (user://tmp-test-<tag>-<pid>-<usec>).
func _home(tag: String) -> String:
	var rel := "user://tmp-test-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	_remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _write_text(path: String, text: String) -> void:
	var parent := path.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_journey_builds_engine_in_isolated_home() -> void:
	var home := _home("journey_boot")
	var j = Journey.new(home, 7)
	t.is_true(j != null, "Journey constructed")
	t.is_true(j.e != null, "engine built")
	t.eq(j.e.s["phase"], "boot", "boot placeholder phase")
	t.eq(j.e.s["config_echo"]["version"], "0.2.0", "config_echo version")
	t.eq(j.e.home, home, "engine home is the isolated journey home")
	t.eq(j.commands, [], "command log starts empty")
	t.is_true(
		not DirAccess.dir_exists_absolute(home.path_join("saves")),
		"isolated home has no saves before any command"
	)
	t.is_true(j.e.data.has("menus"), "content tables loaded")
	_remove_tree(home)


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
	# Boot menu option 1 dispatches session.new -> core calls creation.starter_six;
	# the creation director has not landed yet, so the not-ported record is
	# converted into an ERROR event by dispatch (envelope + director scan).
	var boot: Array = j.do("menu.choose", {"option_key": "1"}, null, true)
	t.eq(boot.size(), 1, "director-scan failure is one ERROR event")
	t.eq(boot[0]["kind"], "ERROR", "director failure ERROR kind")
	t.eq(boot[0]["data"]["verb"], "menu.choose", "outer dispatch verb stamped")
	t.eq(
		boot[0]["data"]["reason"],
		"runtime_module_not_ported",
		"missing creation director yields the not-ported module reason"
	)
	t.eq(JSON.stringify(j.e.s), before, "director failure rolled back")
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
	_remove_tree(home)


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
	_remove_tree(home)


func test_sim_cli_parse_shorthand_and_json_lines() -> void:
	var dir := _home("simcli_parse")
	var path := dir.path_join("script.txt")
	_write_text(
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
	_remove_tree(dir)


func test_sim_cli_parse_rejects_bad_lines() -> void:
	var dir := _home("simcli_bad")
	var path := dir.path_join("bad.txt")
	_write_text(path, "# ok\nchr.add {bad json}\n")
	var res: Dictionary = SimCli.parse_script(path)
	t.is_true(not bool(res["ok"]), "bad payload rejected")
	t.eq(res["error"], "%s:2: invalid command" % path, "exact path:lineno error")
	t.eq(res["commands"], [], "no partial commands returned on error")
	var path2 := dir.path_join("bad2.txt")
	_write_text(path2, "{\"verb\": \"session.new\"\n")
	var res2: Dictionary = SimCli.parse_script(path2)
	t.is_true(not bool(res2["ok"]), "malformed JSON line rejected")
	t.eq(res2["error"], "%s:1: invalid command" % path2, "exact JSON-line error")
	# Python partition(" ") keeps a leading space in the payload; JSON tolerates it.
	var path3 := dir.path_join("ok.txt")
	_write_text(path3, "chr.add  {\"member\": 2}\n")
	var res3: Dictionary = SimCli.parse_script(path3)
	t.is_true(bool(res3["ok"]), "multi-space shorthand accepted")
	t.eq(res3["commands"][0]["cmd"]["args"], {"member": 2}, "payload parsed")
	_remove_tree(dir)

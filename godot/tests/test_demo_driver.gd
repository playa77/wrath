# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const DemoDriver := preload("res://presentation/demo_driver.gd")
const CradleEngine := preload("res://sim/engine.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const Paths := preload("res://platform/paths.gd")

func _home(tag: String) -> String:
	var rel := "user://tmp-t6-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel

func _files_under(root: String) -> Dictionary:
	var out := {}
	_walk(root, "", out)
	return out


func _walk(root: String, rel: String, out: Dictionary) -> void:
	var path := root if rel == "" else root.path_join(rel)
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var e := dir.get_next()
	while e != "":
		if dir.current_is_dir():
			_walk(root, e if rel == "" else rel.path_join(e), out)
		else:
			var child := e if rel == "" else rel.path_join(e)
			out[child] = FileAccess.get_file_as_string(root.path_join(child))
		e = dir.get_next()
	dir.list_dir_end()

func test_unattended_demo_reaches_boot_without_touching_player_saves() -> void:
	var home := _home("demo")
	var regs := ContentLoad.load_all("res://content")
	var e = CradleEngine.build_engine(7, home)
	var driver = DemoDriver.new(e, regs)
	var r: Array = e.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.eq(r[r.size() - 1]["kind"], "MENU", "new session")
	e.dispatch({"verb": "session.save", "actor": null, "args": {"slot": 1}})
	var saved_before := _files_under(home)
	var original_sinks := [e.save_sink, e.read_sink]
	e.dispatch({"verb": "session.quit_to_menu", "actor": null, "args": {}})
	e.dispatch({"verb": "session.demo", "actor": null, "args": {}})
	driver.start_demo()
	var steps := 0
	while steps < 500:
		steps += 1
		var result: Array = driver.step()
		for ev in result:
			t.is_true(ev["kind"] != "ERROR", "demo emits no ERROR: " + str(ev))
		if not driver.is_active():
			break
	t.is_true(not driver.is_active(), "demo stopped by 500 steps")
	t.eq(e.s["phase"], "boot", "demo returns to boot")
	t.eq(e.save_sink, original_sinks[0], "save sink restored")
	t.eq(e.read_sink, original_sinks[1], "read sink restored")
	t.eq(_files_under(home), saved_before, "player saves unchanged")
	driver.start_demo()
	driver.step()
	driver.stop_demo()
	t.eq(e.save_sink, original_sinks[0], "interruption restores save sink")
	t.eq(_files_under(home), saved_before, "interruption leaves saves unchanged")
	Paths.remove_tree(home)


func test_combat_with_no_eligible_member_falls_back_to_menu_return() -> void:
	var home := _home("fallback")
	var regs := ContentLoad.load_all("res://content")
	var e = CradleEngine.build_engine(7, home)
	e.dispatch({"verb": "session.new", "actor": null, "args": {}})
	e.s["phase"] = "combat"
	e.s["expedition"]["members"] = []
	e.s["combat"] = {"redo_open": false, "assign": {}}
	var driver = DemoDriver.new(e, regs)
	t.eq(driver.demo_next(), {"verb": "menu.return", "actor": null, "args": {}}, "no eligible member returns")
	Paths.remove_tree(home)


func test_demo_next_adaptive_branches() -> void:
	var home := _home("adaptive")
	var regs := ContentLoad.load_all("res://content")
	var e = CradleEngine.build_engine(7, home)
	e.dispatch({"verb": "session.new", "actor": null, "args": {}})
	var driver = DemoDriver.new(e, regs)
	e.s["phase"] = "encounter"
	t.eq(driver.demo_next(), {"verb": "enc.fight", "actor": null, "args": {}}, "encounter fights")
	e.s["phase"] = "combat"
	e.s["combat"] = {"redo_open": true, "assign": {}}
	e.s["expedition"]["members"] = []
	t.eq(driver.demo_next(), {"verb": "menu.return", "actor": null, "args": {}}, "open redo returns to menu")
	e.s["roster"] = [
		{"id": 1, "vital": "dead"},
		{"id": 2, "vital": "ok"},
		{"id": 3, "vital": "ok"},
		{"id": 4, "vital": "ok"},
	]
	e.s["expedition"]["members"] = [4, 3, 2, 1]
	e.s["combat"] = {"redo_open": false, "assign": {4: true, 2: true}}
	t.eq(
		driver.demo_next(),
		{"verb": "cmb.thrust", "actor": 2, "args": {}},
		"skips dead and assigned; actor is expedition index + 1"
	)
	e.s["combat"] = {"redo_open": false, "assign": {4: true, 3: true, 2: true}}
	t.eq(driver.demo_next(), {"verb": "menu.return", "actor": null, "args": {}}, "all assigned falls back")
	e.s["phase"] = "post"
	e.s["script_ctx"] = {"kind": "script", "id": "demo"}
	driver.demo = [{"verb": "session.new", "actor": null, "args": {}}]
	t.eq(driver.demo_next(), {"verb": "session.quit_to_menu", "actor": null, "args": {}}, "script context exits")
	t.eq(driver.demo, [], "script context clears script")
	e.s["script_ctx"] = null
	driver.demo = [
		{"verb": "chr.add", "actor": null, "args": {"member": 1}},
		{"verb": "session.quit_to_menu", "actor": null, "args": {}},
	]
	t.eq(driver.demo_next(), {"verb": "chr.add", "actor": null, "args": {"member": 1}}, "pops front script row")
	t.eq(driver.demo_next(), {"verb": "session.quit_to_menu", "actor": null, "args": {}}, "second script row")
	t.eq(driver.demo_next(), {"verb": "session.quit_to_menu", "actor": null, "args": {}}, "empty script exits")
	Paths.remove_tree(home)


func test_start_demo_seeds_thawed_rows_and_isolates_sinks() -> void:
	var home := _home("start")
	var regs := ContentLoad.load_all("res://content")
	var e = CradleEngine.build_engine(7, home)
	var driver = DemoDriver.new(e, regs)
	e.dispatch({"verb": "session.new", "actor": null, "args": {}})
	e.dispatch({"verb": "session.quit_to_menu", "actor": null, "args": {}})
	e.dispatch({"verb": "session.demo", "actor": null, "args": {}})
	var original := [e.save_sink, e.read_sink]
	driver.start_demo()
	t.is_true(driver.is_active(), "demo active")
	t.eq(driver.demo.size(), e.data["demo_script"].size(), "one row per script row")
	t.eq(driver.demo[0]["args"]["seed"], int(regs["presentation/demo_script.json"]["seed"]), "seed from regs")
	t.eq(driver.demo[0]["actor"], null, "actor null")
	var amount_row: Dictionary = {}
	var slot_row: Dictionary = {}
	for row in driver.demo:
		if row["verb"] == "credit.withdraw":
			amount_row = row
		if row["verb"] == "session.save":
			slot_row = row
	t.eq(typeof(amount_row["args"]["amount"]), TYPE_INT, "thawed amount is int")
	t.eq(amount_row["args"]["amount"], 100, "amount value")
	t.eq(typeof(slot_row["args"]["slot"]), TYPE_INT, "thawed slot is int")
	t.eq(slot_row["args"]["slot"], 1, "slot value")
	(e.data["demo_script"][0]["args"] as Dictionary)["seed"] = 999
	t.eq(
		driver.demo[0]["args"]["seed"],
		int(regs["presentation/demo_script.json"]["seed"]),
		"driver rows detached from engine data"
	)
	t.eq(e.save_sink.call(1, {"n": 1}), "demo-slot-1", "demo save returns marker")
	var loaded: Dictionary = e.read_sink.call(1)
	t.eq(loaded, {"n": 1}, "demo read returns saved document")
	loaded["n"] = 2
	t.eq(e.read_sink.call(1), {"n": 1}, "demo read returns a copy")
	var miss: Variant = e.read_sink.call(77)
	t.is_true(
		typeof(miss) == TYPE_DICTIONARY and (miss as Dictionary).get("__err__", "") == "SaveError",
		"demo read miss returns SaveError record"
	)
	driver.start_demo()
	t.eq(e.save_sink.call(2, {"n": 2}), "demo-slot-2", "restart replaces memory sinks without nesting")
	driver.stop_demo()
	t.eq(e.save_sink, original[0], "stop restores original save sink after restart")
	t.eq(e.read_sink, original[1], "stop restores original read sink after restart")
	t.is_true(not driver.is_active(), "inactive after stop")
	t.eq(driver.demo, [], "demo cleared after stop")
	Paths.remove_tree(home)

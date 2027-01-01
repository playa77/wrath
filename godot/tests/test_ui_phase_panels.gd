# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 9 tests: phase panels — outfitter paging, debrief/ending,
## combat ranks/foes/status markers and COMBAT outcome lines.
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const State := preload("res://sim/state.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t9-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _instantiate_scene(path: String):
	if not ResourceLoader.exists(path):
		t.fail("missing scene: " + path)
		return null
	var packed = load(path)
	if packed == null:
		t.fail("scene failed to load: " + path)
		return null
	return packed.instantiate()


func _item_names(regs: Dictionary) -> Dictionary:
	var names: Dictionary = {}
	for registry_name in ["items", "tonics", "folio_items", "valuables"]:
		var doc: Dictionary = regs["registries/%s.json" % registry_name]
		for row in doc["rows"]:
			names[str(row["id"])] = str(row["name"])
	return names


func test_outfitter_panel_lists_stock_twelve_at_a_time() -> void:
	var home := _home("outfitter")
	var j = Journey.new(home, 7)
	j.muster()
	j.do("credit.withdraw", {"member": 1, "amount": 100})
	var listed: Array = j.do("shop.list", {"member": 1})
	var listed_next: Array = j.do("shop.list", {"member": 1, "page": 1})
	var projection := State.project(j.e.s)
	var stock: Array = projection["stock"]
	t.is_true(stock.size() > 12, "fixture stock spans multiple pages")
	var regs := ContentLoad.load_all("res://content")
	var names := _item_names(regs)
	var stock_rows: Dictionary = {}
	for ev in listed + listed_next:
		if ev["kind"] == "STATE" and ev["data"].has("stock"):
			for row in ev["data"]["stock"]:
				stock_rows[int(row["no"])] = row
	var panel = _instantiate_scene("res://ui/outfitter_panel.tscn")
	if panel == null:
		Paths.remove_tree(home)
		return
	t.is_true(panel is PanelContainer, "outfitter root is PanelContainer")
	panel.configure(regs)
	panel.bind(projection, stock_rows, 0)
	var rows0: Array = panel.rows()
	t.eq(rows0.size(), 12, "page 0 lists 12 rows")
	var info0: Dictionary = panel.page_info()
	t.eq(int(info0["page"]), 0, "page 0 index")
	t.eq(int(info0["total"]), stock.size(), "total equals projection stock size")
	t.eq(
		int(info0["pages"]),
		int(ceili(float(stock.size()) / 12.0)),
		"page count"
	)
	t.eq(
		panel.page_label_text(),
		"Page 1/%d" % int(info0["pages"]),
		"page 0 label"
	)
	var expected0: Array = []
	for i in range(0, mini(12, stock.size())):
		expected0.append(
			"[%d] %s $%d" % [
				i + 1,
				str(names[str(stock[i])]),
				int((stock_rows[i + 1] as Dictionary)["cost"]),
			]
		)
	t.eq(
		rows0,
		expected0,
		"page 0 rows use configured item names and stock-row costs"
	)
	# Page 1 lists the next slice with global stock numbers.
	panel.bind(projection, stock_rows, 1)
	var rows1: Array = panel.rows()
	var info1: Dictionary = panel.page_info()
	t.eq(int(info1["page"]), 1, "page 1 index")
	t.eq(
		panel.page_label_text(),
		"Page 2/%d" % int(info1["pages"]),
		"page 1 label"
	)
	t.eq(rows1.size(), mini(12, stock.size() - 12), "page 1 row count")
	var expected1: Array = []
	for i in range(12, mini(24, stock.size())):
		expected1.append(
			"[%d] %s $%d" % [
				i + 1,
				str(names[str(stock[i])]),
				int((stock_rows[i + 1] as Dictionary)["cost"]),
			]
		)
	t.eq(rows1, expected1, "page 1 rows match the next stock slice")
	# Unknown ids fall back to the id, then stock_rows metadata when present.
	var unknown_proj := {"stock": ["not_a_real_item", "also_missing"]}
	panel.bind(unknown_proj, {}, 0)
	t.eq(
		panel.rows(),
		["[1] not_a_real_item", "[2] also_missing"],
		"fallback to item id without metadata"
	)
	panel.bind(unknown_proj, {1: {"name": "Metadata Name", "cost": 50}}, 0)
	t.eq(
		panel.rows()[0],
		"[1] Metadata Name $50",
		"stock_rows metadata name and cost when present"
	)
	t.eq(int(panel.page_info()["total"]), 2, "unknown projection total")
	t.eq(int(panel.page_info()["pages"]), 1, "unknown projection one page")
	panel.free()
	Paths.remove_tree(home)


func test_debrief_view_shows_score_milestone_infamy_ending_and_members() -> void:
	var home := _home("debrief")
	var j = Journey.new(home, 7)
	j.do("session.new")
	var projection := State.project(j.e.s)
	var view = _instantiate_scene("res://ui/debrief_view.tscn")
	if view == null:
		Paths.remove_tree(home)
		return
	t.is_true(view is PanelContainer, "debrief root is PanelContainer")
	view.bind(projection)
	view.show_ending("good")
	var texts: Array = view.texts()
	t.is_true(texts.has("Score 0/100"), "score line exact format")
	t.is_true(
		texts.has("Score %d/100" % int(projection["quest_score"])),
		"score uses projection value"
	)
	t.is_true(
		texts.has("Milestone %d" % int(projection["milestone"])),
		"milestone line"
	)
	t.is_true(
		texts.has("Infamy %d" % int(projection["expedition"]["infamy"])),
		"infamy line"
	)
	t.is_true(texts.has("Good"), "ending title capitalized")
	var member: Dictionary = projection["roster"][0]
	var member_line := "%s L%d XP %d" % [
		str(member["name"]), int(member["level"]), int(member["xp"])
	]
	t.is_true(texts.has(member_line), "member summary line")
	var summary_count := 0
	for line in texts:
		if str(line).contains(" L") and str(line).contains(" XP "):
			summary_count += 1
	t.eq(
		summary_count,
		(projection["roster"] as Array).size(),
		"one summary line per roster member"
	)
	view.show_ending("evil")
	t.is_true((view.texts() as Array).has("Evil"), "ending kind can be replaced")
	view.free()
	Paths.remove_tree(home)


func test_combat_view_ranks_foes_events_and_status_markers() -> void:
	var home := _home("combat")
	var j = Journey.new(home, 7)
	j.muster()
	var events = j.e.call_director("encounters", "begin_set", {"foes": [1, 1]})
	t.is_true(typeof(events) == TYPE_ARRAY, "encounter begin_set returns events")
	t.eq(j.e.s["phase"], "encounter", "begin_set enters encounter")
	j.do("enc.fight")
	t.eq(j.e.s["phase"], "combat", "enc.fight enters combat")
	var projection := State.project(j.e.s)
	var view = _instantiate_scene("res://ui/combat_view.tscn")
	if view == null:
		Paths.remove_tree(home)
		return
	t.is_true(view is PanelContainer, "combat root is PanelContainer")
	# Empty expedition.ranks defaults every member to middle.
	var unranked := projection.duplicate(true)
	unranked["expedition"]["ranks"] = {}
	view.bind(unranked)
	var cols: Dictionary = view.rank_columns()
	t.is_true(
		cols.has("front") and cols.has("middle") and cols.has("back"),
		"three rank columns"
	)
	t.eq(cols["front"], [], "front empty")
	t.eq(cols["back"], [], "back empty")
	var member: Dictionary = projection["roster"][0]
	var member_name := str(member["name"])
	t.is_true(
		(cols["middle"] as Array).has(member_name),
		"unranked member defaults to middle"
	)
	t.eq((cols["middle"] as Array).size(), 6, "six party members in middle")
	var foes: Array = view.foe_texts()
	t.is_true(foes.has("1: marsh scuttler  HP 6"), "foe format exact spacing with empty status")
	t.is_true(foes.has("2: marsh scuttler  HP 6"), "second foe rank")
	var script = load("res://ui/combat_view.gd")
	t.is_true(script != null, "combat script loads")
	if script != null:
		t.eq(script.status_marker("dead"), "K", "dead marker")
		t.eq(script.status_marker("sleeping"), "S", "sleeping marker")
		t.eq(script.status_marker("unconscious"), "U", "unconscious marker")
		t.eq(script.status_marker("down"), "D", "down marker")
		t.eq(script.status_marker("okay"), "", "okay empty")
		t.eq(script.status_marker(""), "", "empty vital empty")
	# Explicit ranks and tactic assignments render in the right columns.
	var ranked := projection.duplicate(true)
	ranked["expedition"]["ranks"] = {1: "front", 2: "back"}
	ranked["combat"]["assign"] = {1: {"tactic": "parry"}}
	view.bind(ranked)
	var rcols: Dictionary = view.rank_columns()
	t.is_true(
		(rcols["front"] as Array).has("%s [parry]" % member_name),
		"front rank member with tactic label"
	)
	t.is_true(
		(rcols["back"] as Array).has(str(projection["roster"][1]["name"])),
		"back rank member"
	)
	t.eq((rcols["middle"] as Array).size(), 4, "remaining four in middle")
	# COMBAT outcome events append capitalized lines for display.
	view.apply_combat_events([
		{"kind": "COMBAT", "tick": 1, "data": {"outcome": "victory"}},
		{"kind": "COMBAT", "tick": 2, "data": {"hits": []}},
		{"kind": "MSG", "tick": 3, "data": {"txt_id": "menace", "fmt": {}}},
		{"kind": "COMBAT", "tick": 4, "data": {"outcome": "fled"}},
	])
	t.eq(view.outcome_texts(), ["Victory", "Fled"], "COMBAT outcomes appended capitalized")
	view.apply_combat_events([
		{"kind": "COMBAT", "tick": 5, "data": {"outcome": "defeat"}},
	])
	t.eq(
		view.outcome_texts(),
		["Victory", "Fled", "Defeat"],
		"later COMBAT outcomes append to earlier ones"
	)
	view.free()
	Paths.remove_tree(home)

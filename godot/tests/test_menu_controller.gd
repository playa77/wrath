# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Journey := preload("res://tests/harness/journey.gd")
const State := preload("res://sim/state.gd")
const Commands := preload("res://sim/commands.gd")
const MenuController := preload("res://presentation/menu_controller.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t4-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return ProjectSettings.globalize_path(rel).trim_suffix("/")


func _tok(name: String) -> Variant:
	return InputTokens.translate_key_name(name)


func test_every_descriptor_option_uses_a_registered_verb() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	for row in menu.descriptors.values():
		for option in row["options"]:
			t.is_true(Commands.VERBS.has(str(option["verb"])), "%s option %s verb" % [row["id"], option["verb"]])
			if Commands.VERBS.has(str(option["verb"])):
				t.eq(typeof(option.get("args", {})), TYPE_DICTIONARY, "args dict")
	# thawed numeric args must be ints, never JSON floats
	var slot_option: Dictionary = menu.descriptors["save_slots"]["options"][1]
	t.eq(typeof(slot_option["args"]["slot"]), TYPE_INT, "save_slots slot arg thawed to int")
	t.eq(slot_option["args"]["slot"], 1, "slot value 1")
	var outfit_page: Dictionary = menu.descriptors["outfitter"]["options"][0]
	t.eq(typeof(outfit_page["args"]["page"]), TYPE_INT, "outfitter page arg thawed to int")


func test_menu_forms_produce_command_dicts_and_never_mutate_state() -> void:
	var home := _home("forms")
	var j = Journey.new(home, 7)
	j.muster()
	var menu = MenuController.new(j.e.regs)
	menu.open("chapter")
	menu.phase = "post"
	t.eq(menu.handle_token(_tok("R")), null, "R not a chapter key")
	menu.handle_token(_tok("1"))
	menu.handle_token(_tok("ENTER"))
	for ch in "ALICE":
		menu.handle_token(_tok(ch))
	var cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd, {"verb": "chr.rename", "actor": null, "args": {"member": 1, "name": "ALICE"}}, "rename command")
	var result: Array = j.e.dispatch(cmd)
	t.is_true(result[0]["kind"] != "ERROR", "rename dispatches")
	menu.open("trail")
	menu.phase = "trail"
	t.eq(menu.handle_token(_tok("UP"))["args"], {"dir": "N"}, "arrow movement")
	t.eq(menu.handle_token(_tok("3"))["args"], {"dir": "N"}, "digit 3 movement")
	menu.open("credit")
	t.eq(menu.handle_token(_tok("ESCAPE"))["args"], {"menu_id": "post"}, "escape leaves to post")
	Paths.remove_tree(home)


func test_paged_script_menu_reaches_all_54_and_invalid_form_errors() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	var options: Array = []
	for i in range(1, 55):
		options.append({"key": str(i), "label": "Choice %d" % i, "verb": "site.choose", "args": {"option_index": i}})
	menu.open({"id": "console", "title": "Coordinates", "options": options})
	menu.handle_token(_tok("TAB"))
	var cmd = menu.handle_token(_tok("1"))
	t.eq(cmd["args"]["option_index"], 13, "page 2 first option")
	menu.open("credit")
	menu.handle_token(_tok("D"))
	menu.handle_token(_tok("X"))
	t.eq(menu.handle_token(_tok("ENTER")), null, "invalid int rejected")
	t.is_true(menu.error != "", "form error set")
	menu.handle_token(_tok("ESCAPE"))
	t.eq(menu.form, null, "escape cancels form")
	t.eq(menu.render_rows().size() >= 1, true, "render rows")


func test_consume_updates_menu_from_events_and_projection() -> void:
	var home := _home("consume")
	var j = Journey.new(home, 7)
	j.muster()
	var menu = MenuController.new(j.e.regs)
	t.eq(menu.ident, "boot", "constructor opens boot")
	var pending: Array = j.do("post.inspect", {"member": 1})
	t.eq(pending[0]["kind"], "STATE", "inspect emits STATE")
	t.is_true(pending[0]["data"]["member"]["id"] == 1, "inspect member payload")
	menu.consume(pending, State.project(j.e.s))
	t.eq(menu.phase, "post", "phase from projection")
	t.eq(menu.member_ids, [1, 2, 3, 4, 5, 6], "member ids tracked")
	t.eq(menu.ident, "boot", "STATE events do not change the open menu")
	menu.consume([{"kind": "MENU", "tick": 2, "data": {"menu_id": "post", "ctx": {}, "slots": []}}], State.project(j.e.s))
	t.eq(menu.ident, "post", "MENU event opens the descriptor")
	t.eq(menu.title, "Post services", "descriptor title")
	Paths.remove_tree(home)


func test_service_columns_map_to_roster_ids_and_fire_skin_form() -> void:
	var home := _home("columns")
	var j = Journey.new(home, 7)
	j.muster()
	j.do("chr.drop", {"member": 6})
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	j.do("chr.pick_profession", {"prof": "white_hunter"})
	j.do("chr.accept", {"name": "New Hunter"})
	j.do("chr.add", {"member": 7})
	var menu = MenuController.new(j.e.regs)
	menu.consume([], State.project(j.e.s))
	menu.open("post")
	menu.handle_token(_tok("I"))
	menu.handle_token(_tok("6"))
	var cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"]["member"], 7, "column 6 maps to member id 7")
	var res: Array = j.e.dispatch(cmd)
	t.eq(res[0]["data"]["member"]["name"], "New Hunter", "column 6 dispatch")
	menu.open("post")
	menu.handle_token(_tok("9"))
	for digit in ["1", "6", "1"]:
		for ch in digit:
			menu.handle_token(_tok(ch))
		cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"]["dst_member"], 7, "trade column mapping")
	var trade: Array = j.e.dispatch(cmd)
	t.eq(trade[0]["kind"] != "ERROR", true, "trade dispatch")
	# fire skin form
	j.do("credit.withdraw", {"member": 1, "amount": 100})
	var stock: Array = j.e.s["stock"]
	var number := 0
	for i in stock.size():
		if stock[i] == "fire_1":
			number = i + 1
	var page := int(floor(float(number - 1) / 12.0))
	var pending: Array = j.do("shop.list", {"member": 1, "page": page})
	menu.consume(pending, State.project(j.e.s))
	menu.handle_token(_tok("B"))
	menu.handle_token(_tok("1"))
	menu.handle_token(_tok("ENTER"))
	for ch in str(number):
		menu.handle_token(_tok(ch))
	menu.handle_token(_tok("ENTER"))
	t.eq(menu.handle_token(_tok("R")), null, "skin field opened")
	cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"]["skin"], "rifle", "skin mapped R->rifle")
	var bought: Array = j.e.dispatch(cmd)
	t.is_true(bought[0]["kind"] != "ERROR", "buy dispatch")
	Paths.remove_tree(home)


func test_feat_menus_offer_legal_known_and_learnable_choices() -> void:
	var home := _home("feats")
	var j = Journey.new(home, 7)
	j.muster()
	var menu = MenuController.new(j.e.regs)
	var pending: Array = j.do("post.use_feat", {"member": 2})
	menu.consume(pending, State.project(j.e.s))
	for option in menu.options:
		t.eq(option["args"]["feat"], 1, "offering uses feat 1")
	t.eq(menu.handle_token(_tok("1")), null, "feat opens target form")
	menu.handle_token(_tok("1"))
	var cmd = menu.handle_token(_tok("ENTER"))
	t.eq(cmd["args"], {"member": 2, "feat": 1, "target_member": 1}, "feat target command")
	t.is_true(j.e.dispatch(cmd)[0]["kind"] != "ERROR", "feat dispatch")
	j.do("credit.withdraw", {"member": 2, "amount": 150})
	pending = j.do("adv.learn_feat", {"member": 2})
	menu.consume(pending, State.project(j.e.s))
	t.eq(menu.options[0]["args"]["feat_id"], 22, "first learnable feat")
	cmd = menu.handle_token(_tok("1"))
	t.is_true(j.e.dispatch(cmd)[0]["kind"] != "ERROR", "learn feat dispatch")
	t.is_true((j.e.s["roster"][1]["feats"] as Array).has(22), "feat 22 learned")
	Paths.remove_tree(home)


func test_chapter_append_does_not_mutate_descriptor() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	var before: int = menu.descriptors["chapter"]["options"].size()
	menu.open("chapter")
	t.eq(menu.options.size(), before + 1, "O option appended")
	t.eq(menu.options[menu.options.size() - 1]["key"], "O", "last option is O")
	menu.open("chapter")
	t.eq(menu.options.size(), before + 1, "O option appended on reopen")
	t.eq(menu.descriptors["chapter"]["options"].size(), before, "descriptor options unmutated")


func test_render_rows_paging_and_form_prompt() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	var options: Array = []
	for i in range(1, 55):
		options.append({"key": str(i), "label": "Choice %d" % i, "verb": "site.choose", "args": {"option_index": i}})
	menu.open({"id": "console", "title": "Coordinates", "options": options})
	var rows: Array = menu.render_rows()
	t.eq(rows.size(), 13, "12 options plus page row")
	t.eq(rows[0], "[1] Choice 1", "first row")
	t.eq(rows[12], "TAB: page 1/5", "page indicator")
	menu.handle_token(_tok("TAB"))
	t.eq(menu.render_rows()[0], "[1] Choice 13", "second page first row")
	t.eq(menu.render_rows()[12], "TAB: page 2/5", "second page indicator")
	menu.open("credit")
	menu.handle_token(_tok("W"))
	var form_rows: Array = menu.render_rows()
	t.eq(form_rows[0], "Member number", "form prompt")
	t.eq(form_rows[1], "> ", "form buffer prefix")
	t.eq(form_rows[2], "ENTER accepts; ESC cancels", "form hint")
	t.eq(form_rows[3], "", "no error yet")
	menu.handle_token(_tok("Z"))
	t.eq(menu.render_rows()[1], "> Z", "form buffer echo")
	menu.open("trail")
	menu.phase = "trail"
	t.eq(menu.render_rows()[menu.render_rows().size() - 1], "Arrows / 3 E S W: move", "movement hint")


func test_profession_filter_and_training_menu() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	menu.open("profession", {"strain": "ratling"})
	var profs: Array = []
	for option in menu.options:
		profs.append(option["args"]["prof"])
	t.eq(profs, ["white_hunter", "cat_burglar"], "strange strain profession filter")
	menu.open("profession", {"strain": "club_stock"})
	t.eq(menu.options.size(), 6, "normal strains see all professions")
	var projection := {
		"post_context": 1,
		"phase": "post",
		"expedition": {"members": [1, 2]},
		"pending_training": {"member": 2, "left": 3, "repeats": {}},
	}
	menu.consume([], projection)
	t.eq(menu.ident, "training", "training menu opened")
	t.eq(menu.title, "Skill lessons: 3 left", "training title")
	t.eq(menu.options.size(), 9, "nine skills")
	t.eq(menu.options[0]["label"], "Attack", "first skill label")
	t.eq(menu.options[4]["label"], "Spot Trap", "underscore title cased")
	t.eq(menu.options[8]["args"], {"member": 2, "skill": "marksman"}, "last skill args")
	var cmd = menu.handle_token(_tok("1"))
	t.eq(cmd, {"verb": "adv.train_skill", "actor": null, "args": {"member": 2, "skill": "attack"}}, "training command")


func test_command_routing_edges_and_feat_target_fields() -> void:
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	menu.member_ids = [1, 2, 3]
	menu.open("tactic", {"member": 2})
	var cmd = menu.handle_token(_tok("7"))
	t.eq(cmd, {"verb": "cmb.parry", "actor": 2, "args": {}}, "combat actor from ctx member")
	menu.open("tactic")
	t.eq(menu.handle_token(_tok("7"))["actor"], 1, "combat actor defaults to first member")
	menu.open("tactic_other")
	t.eq(menu.handle_token(_tok("D"))["actor"], null, "cmb.redo has no actor")
	menu.open("tactic_other")
	menu.handle_token(_tok("R"))
	for ch in "FRONT":
		menu.handle_token(_tok(ch))
	var rank_cmd = menu.handle_token(_tok("ENTER"))
	t.eq(rank_cmd, {"verb": "cmb.rank", "actor": 1, "args": {"rank": "front"}}, "rank form lowercases")
	menu.open("post")
	cmd = menu.handle_token(_tok("8"))
	t.eq(cmd, {"verb": "post.distribute", "actor": null, "args": {}}, "distribute without item skips fields")
	menu.open("chapter")
	t.eq(menu.handle_token(_tok("ENTER")), {"verb": "menu.return", "actor": null, "args": {}}, "enter fallback")
	menu.open({"id": "choose", "title": "Choose", "options": [
		{"key": "X", "label": "Pick", "verb": "site.choose", "args": {"option_index": 1}},
	]})
	t.eq(menu.handle_token(_tok("ENTER")), null, "site.choose enter is a no-op")
	menu.open({"id": "leave", "title": "Leave", "options": [
		{"key": "Q", "label": "Turn Back", "verb": "site.exit", "args": {}},
	]})
	t.eq(menu.handle_token(_tok("ESCAPE")), {"verb": "site.exit", "actor": null, "args": {}}, "escape picks leave labels")
	t.eq(menu._command({"verb": "post.use_feat", "args": {"member": 1, "feat": 44}}), null, "feat 44 needs target")
	t.eq(menu.form["fields"], [["target_member", "Target column", "int"]], "feat 44 target member")
	t.eq(menu._command({"verb": "trail.perform", "args": {"member": 1, "feat": 7}}), null, "feat 7 needs target")
	t.eq(menu.form["fields"], [["target_rank", "Target rank", "int"]], "feat 7 target rank")
	t.eq(menu._command({"verb": "cmb.feat", "args": {"member": 1, "feat_id": 47}}), null, "feat_id rank")
	t.eq(menu.form["fields"], [["target_rank", "Target rank", "int"]], "feat_id 47 target rank")
	cmd = menu._command({"verb": "post.use_feat", "args": {"member": 1, "feat": 13}})
	t.eq(cmd, {"verb": "post.use_feat", "actor": null, "args": {"member": 1, "feat": 13}}, "feat 13 no target")

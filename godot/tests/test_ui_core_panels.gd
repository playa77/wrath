# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const Palette := preload("res://presentation/palette.gd")
const Journey := preload("res://tests/harness/journey.gd")
const State := preload("res://sim/state.gd")
const Events := preload("res://sim/events.gd")
const Errors := preload("res://sim/errors.gd")
const MenuController := preload("res://presentation/menu_controller.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const Paths := preload("res://platform/paths.gd")

const UI_STYLE_PATH := "res://ui/ui_style.gd"


func _home(tag: String) -> String:
	var rel := "user://tmp-t8-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return ProjectSettings.globalize_path(rel).trim_suffix("/")


func _tok(name: String) -> Variant:
	return InputTokens.translate_key_name(name)


func _text_lookup(regs: Dictionary) -> Callable:
	var texts: Dictionary = {}
	for p in ["text/strings.json", "text/dialogue.json", "text/runtime.json"]:
		for row in regs[p]["rows"]:
			texts[str(row["id"])] = str(row.get("text", row["id"]))
	return func(ident: String) -> String:
		return str(texts.get(ident, ident))


func _load_scene(path: String):
	var res = load(path)
	if res == null:
		t.fail("missing scene resource " + path)
		return null
	return res.instantiate()


func test_ui_style_builds_theme_from_palette_tokens() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var style_script = load(UI_STYLE_PATH)
	if style_script == null:
		t.fail("missing ui_style.gd")
		return
	var theme = style_script.build_theme(palette)
	t.is_true(theme is Theme, "build_theme returns Theme")
	if not (theme is Theme):
		return
	t.is_true(theme.default_font is Font, "default font resolved")
	t.eq(theme.get_color("font_color", "Label"), palette.rgb("parchment"), "label font parchment")
	var panel_box = theme.get_stylebox("panel", "PanelContainer")
	t.is_true(panel_box is StyleBoxFlat, "panel stylebox flat")
	if panel_box is StyleBoxFlat:
		t.eq(panel_box.bg_color, palette.rgb("ink"), "panel bg ink")
		t.eq(panel_box.border_color, palette.rgb("ui_frame"), "panel border ui_frame")
	var focus_box = theme.get_stylebox("focus", "Button")
	t.is_true(focus_box is StyleBoxFlat, "button focus stylebox flat")
	if focus_box is StyleBoxFlat:
		t.eq(focus_box.border_color, palette.rgb("sun_gold"), "button focus border sun_gold")
	var root := Control.new()
	style_script.apply(root, palette)
	t.is_true(root.theme is Theme, "apply sets root theme")
	root.free()


func test_member_card_binds_labels_and_body_severities() -> void:
	var home := _home("card")
	var j = Journey.new(home, 7)
	j.muster()
	var palette := Palette.new(j.e.regs)
	var member: Dictionary = j.e.s["roster"][0].duplicate(true)
	member["body"]["head"]["sev"] = "ok"
	member["body"]["torso"]["sev"] = "injured"
	member["body"]["arm_l"]["sev"] = "broken"
	member["body"]["arm_r"]["sev"] = "gone"
	member["body"]["leg_l"]["sev"] = "ok"
	member["body"]["leg_r"]["sev"] = "ok"
	var card = _load_scene("res://ui/member_card.tscn")
	if card == null:
		Paths.remove_tree(home)
		return
	card.bind(member, palette)
	t.eq(card.name_label.text, str(member["name"]), "name label")
	t.eq(card.prof_label.text, str(member["profession"]).replace("_", " "), "profession humanized")
	t.eq(card.hp_label.text, "HP %d/%d" % [int(member["hp_cur"]), int(member["hp_max"])], "hp label")
	t.eq(card.mp_label.text, "MP %d/%d" % [int(member["mp_cur"]), int(member["mp_max"])], "mp label")
	t.is_true(card.level_label.text.contains("L%d" % int(member["level"])), "level in label")
	t.is_true(card.level_label.text.contains(str(member["vital"])), "vital in label")
	t.is_true(card.level_label.text.contains("XP %d" % int(member["xp"])), "xp in label")
	t.is_true(card.level_label.text.contains("Credit $%d" % int(member["credit"])), "credit in label")
	var expected_states := {
		"head": "ok",
		"torso": "injured",
		"arm_l": "broken",
		"arm_r": "gone",
		"leg_l": "ok",
		"leg_r": "ok",
	}
	var tokens := {"ok": "ok", "injured": "warn", "broken": "bad", "gone": "gore"}
	t.eq(card.body_states(), expected_states, "body states map")
	for area in expected_states:
		var ctrl = card.get("body_" + str(area))
		t.is_true(ctrl != null, "body control " + str(area))
		t.is_true(card.find_child("body_" + str(area), true, false) != null, "named body control " + str(area))
		if ctrl != null:
			t.eq(ctrl.get_meta("area_state"), expected_states[area], "area_state meta " + str(area))
			t.eq(ctrl.get_meta("tint_token"), tokens[expected_states[area]], "tint token meta " + str(area))
			t.eq(ctrl.color, palette.rgb(tokens[expected_states[area]]), "tint color " + str(area))
	card.free()
	Paths.remove_tree(home)


func test_menu_panel_boot_press_focus_and_form_refresh() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var controller = MenuController.new(regs)
	var panel = _load_scene("res://ui/menu_panel.tscn")
	if panel == null:
		return
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	panel.bind(controller, palette)
	var buttons: Array = panel.option_buttons()
	t.eq(buttons.size(), 4, "four boot buttons")
	t.eq(panel.title_text(), "The Cradle Plateau", "boot title")
	var rows: Array = panel.row_texts()
	t.is_true(rows.size() >= 4, "rows rendered")
	t.eq(rows[0], "[1] Start at Terminus", "first row")
	for i in buttons.size():
		var b: Button = buttons[i]
		t.is_true(b is Button, "button type")
		t.eq(b.focus_mode, Control.FOCUS_NONE, "focus mode none")
		t.eq(b.focus_neighbor_top, NodePath(""), "no top focus neighbor")
		t.eq(b.focus_neighbor_bottom, NodePath(""), "no bottom focus neighbor")
		t.eq(b.focus_neighbor_left, NodePath(""), "no left focus neighbor")
		t.eq(b.focus_neighbor_right, NodePath(""), "no right focus neighbor")
	buttons[0].emit_signal("pressed")
	t.eq(emitted.size(), 1, "one command emitted")
	if emitted.size() == 1:
		t.eq(emitted[0], {"verb": "session.new", "actor": null, "args": {}}, "start command")
	var key_cmd = controller.handle_token(_tok("1"))
	t.eq(key_cmd, emitted[0] if emitted.size() > 0 else null, "accelerator key path identical")
	controller.open("credit")
	panel.refresh()
	t.eq(panel.title_text(), "Letter-of-credit", "credit title")
	var credit_buttons: Array = panel.option_buttons()
	t.eq(credit_buttons.size(), 3, "credit buttons")
	var withdraw_btn: Button = null
	for b in credit_buttons:
		if b.text.contains("Withdraw"):
			withdraw_btn = b
	t.is_true(withdraw_btn != null, "withdraw button present")
	if withdraw_btn != null:
		withdraw_btn.emit_signal("pressed")
	t.eq(emitted.size(), 1, "form open emits no command")
	var form_rows: Array = panel.row_texts()
	t.is_true(form_rows.has("Member number"), "form prompt visible")
	var has_buffer := false
	for r in form_rows:
		if str(r).begins_with("> "):
			has_buffer = true
	t.is_true(has_buffer, "form buffer row visible")
	controller.handle_token(_tok("Z"))
	panel.refresh()
	t.eq(panel.row_texts()[1], "> Z", "typed buffer visible after refresh")
	controller.handle_token(_tok("ENTER"))
	panel.refresh()
	t.is_true(panel.row_texts().has("Enter a valid value."), "form error visible")
	controller.open({
		"id": "single",
		"title": "Only One",
		"options": [{"key": "X", "label": "Solo", "verb": "session.demo", "args": {}}],
	})
	panel.refresh()
	var single: Array = panel.option_buttons()
	t.eq(single.size(), 1, "single option button")
	if single.size() == 1:
		var sb: Button = single[0]
		t.eq(sb.focus_mode, Control.FOCUS_NONE, "single option focus none")
	panel.free()


func test_menu_panel_selection_navigation_and_enter_activation() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var controller = MenuController.new(regs)
	var panel = _load_scene("res://ui/menu_panel.tscn")
	if panel == null:
		return
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	panel.bind(controller, palette)
	t.eq(panel.selected_index(), 0, "initial selection 0")
	var buttons: Array = panel.option_buttons()
	t.eq(buttons.size(), 4, "four boot buttons")
	for b in buttons:
		t.eq((b as Button).focus_mode, Control.FOCUS_NONE, "boot button focus none")
		t.eq((b as Button).get_meta("selected", false), b == buttons[0], "selected meta follows index")
	var first_button: Button = buttons[0]
	t.is_true(
		first_button.has_theme_color_override("font_color"),
		"selected button has highlight tint"
	)
	t.eq(
		first_button.get_theme_color("font_color"),
		palette.rgb("sun_gold"),
		"selected button highlight is sun_gold"
	)
	# Direction tokens move the selection with wrap-around; no command emitted.
	t.eq(panel.handle_navigation(_tok("DOWN")), true, "down moves selection")
	t.eq(panel.selected_index(), 1, "selection moved to second option")
	t.eq(buttons[0].has_theme_color_override("font_color"), false, "old highlight cleared")
	t.is_true(
		buttons[1].has_theme_color_override("font_color"),
		"new option highlighted"
	)
	t.eq(panel.handle_navigation(_tok("UP")), true, "up moves selection")
	t.eq(panel.selected_index(), 0, "selection moved back to first option")
	t.eq(panel.handle_navigation(_tok("UP")), true, "up wraps")
	t.eq(panel.selected_index(), 3, "wrap to last option")
	t.eq(panel.handle_navigation(_tok("DOWN")), true, "down wraps")
	t.eq(panel.selected_index(), 0, "wrap back to first option")
	t.eq(panel.handle_navigation(_tok("RIGHT")), true, "right moves selection")
	t.eq(panel.selected_index(), 1, "right selects next option")
	t.eq(panel.handle_navigation(_tok("LEFT")), true, "left moves selection")
	t.eq(panel.selected_index(), 0, "left selects previous option")
	t.eq(emitted.size(), 0, "direction navigation emits no command")
	# Enter activates the selected option exactly like pressing its button.
	panel.select_option(1)
	t.eq(panel.selected_index(), 1, "select_option sets index")
	emitted.clear()
	t.eq(panel.handle_navigation(_tok("ENTER")), true, "enter handled by selection")
	t.eq(emitted.size(), 1, "enter emits exactly one command")
	if emitted.size() == 1:
		t.eq(
			emitted[0],
			{"verb": "menu.choose", "actor": null, "args": {"menu_id": "save_slots"}},
			"enter activates selected option command"
		)
	# Opening a new descriptor (or reopening) resets selection to 0.
	controller.open("post")
	panel.refresh()
	t.eq(panel.selected_index(), 0, "new menu ident resets selection")
	panel.select_option(2)
	t.eq(panel.selected_index(), 2, "selection moved on post menu")
	controller.open("post")
	panel.refresh()
	t.eq(panel.selected_index(), 0, "reopening descriptor resets selection")
	# Single option menu still wraps selection on any direction.
	controller.open({
		"id": "single",
		"title": "Only One",
		"options": [{"key": "X", "label": "Solo", "verb": "session.demo", "args": {}}],
	})
	panel.refresh()
	t.eq(panel.selected_index(), 0, "single option starts selected")
	emitted.clear()
	t.eq(panel.handle_navigation(_tok("DOWN")), true, "single option direction handled")
	t.eq(panel.selected_index(), 0, "single option selection wraps to self")
	t.eq(panel.handle_navigation(_tok("ENTER")), true, "single option enter handled")
	t.eq(emitted.size(), 1, "single option enter emits one command")
	if emitted.size() == 1:
		t.eq(emitted[0], {"verb": "session.demo", "actor": null, "args": {}}, "single option command")
	panel.free()


func test_menu_panel_navigation_yields_to_forms_and_trail_site_movement() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var controller = MenuController.new(regs)
	var panel = _load_scene("res://ui/menu_panel.tscn")
	if panel == null:
		return
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	panel.bind(controller, palette)
	# Enter the Withdraw form through the mouse-press path.
	controller.open("credit")
	panel.refresh()
	var credit_buttons: Array = panel.option_buttons()
	var withdraw_btn: Button = null
	for b in credit_buttons:
		if (b as Button).text.contains("Withdraw"):
			withdraw_btn = b
	t.is_true(withdraw_btn != null, "withdraw button present")
	if withdraw_btn != null:
		withdraw_btn.emit_signal("pressed")
	t.eq(emitted.size(), 0, "form opening emits no command")
	t.is_true(controller.form != null, "controller form active")
	t.eq(
		panel.handle_navigation(_tok("DOWN")),
		false,
		"form mode leaves direction tokens to controller"
	)
	t.eq(
		panel.handle_navigation(_tok("ENTER")),
		false,
		"form mode leaves enter tokens to controller"
	)
	controller.handle_token(_tok("1"))
	controller.handle_token(_tok("ENTER"))
	controller.handle_token(_tok("5"))
	var withdraw_cmd = controller.handle_token(_tok("ENTER"))
	t.eq(
		withdraw_cmd,
		{"verb": "credit.withdraw", "actor": null, "args": {"member": 1, "amount": 5}},
		"typing and enter still complete form through controller"
	)
	# Trail menu: direction tokens are movement, not selection.
	controller.phase = "trail"
	controller.open("trail")
	panel.refresh()
	for b in panel.option_buttons():
		t.eq((b as Button).focus_mode, Control.FOCUS_NONE, "trail button focus none")
	t.eq(
		panel.handle_navigation(_tok("UP")),
		false,
		"trail direction navigation yields to movement"
	)
	t.eq(panel.selected_index(), 0, "trail direction does not move selection")
	var trail_buttons: Array = panel.option_buttons()
	t.is_true(trail_buttons.size() >= 4, "trail options present")
	if trail_buttons.size() >= 4:
		trail_buttons[3].emit_signal("pressed")
	t.eq(emitted.size(), 1, "trail button press emits command")
	if emitted.size() == 1:
		t.eq(
			emitted[0],
			{"verb": "trail.camp_rest", "actor": null, "args": {}},
			"trail button command"
		)
	t.eq(
		panel.handle_navigation(_tok("LEFT")),
		false,
		"trail movement still yielded after button press"
	)
	t.eq(
		controller.handle_token(_tok("LEFT")),
		{"verb": "trail.move", "actor": null, "args": {"dir": "W"}},
		"trail movement command after button press"
	)
	# Site menu: same movement ownership.
	controller.phase = "site"
	controller.open("site")
	panel.refresh()
	t.eq(
		panel.handle_navigation(_tok("DOWN")),
		false,
		"site direction navigation yields to movement"
	)
	t.eq(
		controller.handle_token(_tok("DOWN")),
		{"verb": "site.move", "actor": null, "args": {"dir": "S"}},
		"site movement command after navigation decline"
	)
	panel.free()


func test_menu_panel_enter_defers_to_controller_priority_semantics() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var controller = MenuController.new(regs)
	var panel = _load_scene("res://ui/menu_panel.tscn")
	if panel == null:
		return
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	panel.bind(controller, palette)
	# Combat round_ready: ENTER-key option wins over the highlighted Redo option.
	controller.open({
		"id": "round_ready",
		"title": "Round ready",
		"options": [
			{"key": "D", "label": "Redo", "verb": "cmb.redo", "args": {}},
			{"key": "ENTER", "label": "Execute round", "verb": "menu.return", "args": {}},
		],
	})
	panel.refresh()
	t.eq(panel.selected_index(), 0, "round_ready selection starts on Redo")
	emitted.clear()
	t.eq(
		panel.handle_navigation(_tok("ENTER")),
		false,
		"round_ready enter defers to controller ENTER-key priority"
	)
	t.eq(emitted.size(), 0, "round_ready enter emits no cmb.redo")
	t.eq(
		controller.handle_token(_tok("ENTER")),
		{"verb": "menu.return", "actor": null, "args": {}},
		"controller activates the ENTER-key Execute round option"
	)
	t.eq(panel.handle_navigation(_tok("DOWN")), true, "round_ready direction still navigates")
	t.eq(panel.selected_index(), 1, "round_ready direction moves selection")
	# Script prompt menus using site.choose keep the controller's explicit no-op.
	controller.open({
		"id": "script_prompt",
		"title": "Prompt",
		"options": [
			{"key": "1", "label": "Accept", "verb": "site.choose", "args": {"option_index": 1}},
			{"key": "2", "label": "Decline", "verb": "site.choose", "args": {"option_index": 2}},
		],
	})
	panel.refresh()
	emitted.clear()
	t.eq(
		panel.handle_navigation(_tok("ENTER")),
		false,
		"site.choose enter defers to controller no-op"
	)
	t.eq(emitted.size(), 0, "site.choose enter emits no choice command")
	t.is_null(controller.handle_token(_tok("ENTER")), "controller site.choose Enter returns null")
	# erase_confirm defaults to Yes; Enter must not trigger the destructive option.
	controller.open("erase_confirm")
	panel.refresh()
	t.eq(panel.selected_index(), 0, "erase_confirm selection starts on Yes")
	emitted.clear()
	t.eq(
		panel.handle_navigation(_tok("ENTER")),
		false,
		"erase_confirm enter defers to controller safe fallback"
	)
	t.eq(emitted.size(), 0, "erase_confirm enter emits no erase command")
	t.eq(
		controller.handle_token(_tok("ENTER")),
		{"verb": "menu.return", "actor": null, "args": {}},
		"controller erase_confirm Enter falls back to menu.return no-op"
	)
	# Shrinking a menu list clamps the highlighted index to the new last option.
	controller.open({
		"id": "shrink",
		"title": "Shrink",
		"options": [
			{"key": "1", "label": "One", "verb": "session.demo", "args": {}},
			{"key": "2", "label": "Two", "verb": "session.demo", "args": {}},
			{"key": "3", "label": "Three", "verb": "session.demo", "args": {}},
		],
	})
	panel.refresh()
	panel.select_option(2)
	t.eq(panel.selected_index(), 2, "selection on last of three options")
	controller.options = (controller.options as Array).slice(0, 2)
	panel.refresh()
	t.eq(panel.selected_index(), 1, "selection clamps to last of two options")
	panel.free()


func test_panel_buttons_focus_none() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var controller = MenuController.new(regs)
	var panel = _load_scene("res://ui/menu_panel.tscn")
	if panel != null:
		panel.bind(controller, palette)
		for b in panel.option_buttons():
			t.eq((b as Button).focus_mode, Control.FOCUS_NONE, "menu panel button focus none")
		panel.free()
	var slots = _load_scene("res://ui/save_slots_panel.tscn")
	if slots != null:
		controller.open("save_slots")
		slots.bind([], controller)
		for b in slots.slot_buttons():
			t.eq((b as Button).focus_mode, Control.FOCUS_NONE, "slot button focus none")
		slots.free()
	var utilities = _load_scene("res://ui/utilities_panel.tscn")
	if utilities != null:
		controller.open("utilities")
		utilities.bind(controller)
		for b in utilities.option_buttons():
			t.eq((b as Button).focus_mode, Control.FOCUS_NONE, "utilities button focus none")
		utilities.free()
	var config_panel = _load_scene("res://ui/config_panel.tscn")
	if config_panel != null:
		controller.open("config")
		config_panel.bind(null, controller)
		t.eq(
			config_panel.window_scale_button.focus_mode,
			Control.FOCUS_NONE,
			"window scale button focus none"
		)
		for b in config_panel.option_buttons():
			t.eq((b as Button).focus_mode, Control.FOCUS_NONE, "config button focus none")
		config_panel.free()


func test_field_notes_renders_events_inspect_and_caps_lines() -> void:
	var home := _home("notes")
	var j = Journey.new(home, 7)
	j.muster()
	var lookup := _text_lookup(j.e.regs)
	var member: Dictionary = j.e.s["roster"][0].duplicate(true)
	var notes = _load_scene("res://ui/field_notes.tscn")
	if notes == null:
		Paths.remove_tree(home)
		return
	notes.append_events([
		Events.msg("bad_args", {"member": 2}),
		Events.error(Errors.domain("site.look", "Invalid command arguments.")),
		Events.combat({"outcome": "victory"}),
		Events.state({"member": member}),
	], lookup)
	t.is_true(notes.find_child("log_lines", true, false) != null, "log_lines exists")
	var lines: Array = notes.lines()
	var msg_ok := false
	var err_ok := false
	var combat_ok := false
	var name_ok := false
	var hp_ok := false
	var attr_ok := false
	var attrs: Dictionary = member["attrs"]
	var first_key := str(attrs.keys()[0]) if not attrs.is_empty() else ""
	var first_val = attrs.get(first_key, null)
	for line in lines:
		var s := str(line)
		if s == "Invalid command arguments.  member: 2":
			msg_ok = true
		if s == "Invalid command arguments.":
			err_ok = true
		if s == "Victory":
			combat_ok = true
		if s == str(member["name"]):
			name_ok = true
		if s == "HP %d/%d MP %d/%d" % [
			int(member["hp_cur"]), int(member["hp_max"]),
			int(member["mp_cur"]), int(member["mp_max"]),
		]:
			hp_ok = true
		if first_key != "" and s.contains("%s:%s" % [first_key, str(first_val)]):
			attr_ok = true
	t.is_true(msg_ok, "MSG resolved with fmt suffix")
	t.is_true(err_ok, "ERROR reason visible")
	t.is_true(combat_ok, "COMBAT outcome capitalized")
	t.is_true(name_ok, "inspect member name")
	t.is_true(hp_ok, "inspect HP/MP line")
	t.is_true(attr_ok, "inspect attrs joined k:v")
	t.is_true(lines.size() <= 12, "at most 12 lines")
	t.eq(notes.log_lines.get_child_count(), lines.size(), "visual lines match")
	var flood: Array = []
	for i in 20:
		flood.append(Events.msg("empty", {}))
	notes.append_events(flood, lookup)
	t.eq(notes.lines().size(), 12, "capped at 12")
	t.eq(notes.lines()[11], "Nothing happens.", "last line kept")
	var all_empty := true
	for l in notes.lines():
		if str(l) != "Nothing happens.":
			all_empty = false
	t.is_true(all_empty, "old lines dropped")
	notes.clear()
	t.eq(notes.lines(), [], "clear empties lines")
	t.eq(notes.log_lines.get_child_count(), 0, "clear clears widgets")
	notes.append_events([
		Events.state({"roster": j.e.s["roster"]}),
		Events.state({"stock": [{"no": 1}, {"no": 2}]}),
		Events.state({"pool": ["item_a", "item_b", "item_c"]}),
		Events.state({"candidate": {"name": "Nova", "profession": "white_hunter"}}),
		Events.state({"assessment": [{"id": 1, "tier": "low", "hp_band": 10}]}),
	], lookup)
	var stock_ok := false
	var pool_ok := false
	var candidate_ok := false
	var assessment_ok := false
	var rendered_lines: Array = notes.lines()
	var rendered_strings: Array = []
	for line in rendered_lines:
		rendered_strings.append(str(line))
	var roster_missing: Array = []
	for roster_row in j.e.s["roster"]:
		var expected_row := "%s: %s / %s / Post %s" % [
			str(roster_row["id"]),
			str(roster_row["name"]),
			str(roster_row["profession"]).replace("_", " "),
			str(roster_row["resident_post"]),
		]
		if not rendered_strings.has(expected_row):
			roster_missing.append(expected_row)
	t.eq(roster_missing, [], "roster rows match Python composer format")
	var roster_count_line := false
	for s in rendered_strings:
		if s == "Roster: 6 members":
			roster_count_line = true
		if s == "Stock: 2 items":
			stock_ok = true
		if s == "Found items: 3":
			pool_ok = true
		if s.contains("Nova"):
			candidate_ok = true
		if s.begins_with("Assessment"):
			assessment_ok = true
	t.is_true(not roster_count_line, "roster summary count replaced by detail rows")
	t.is_true(stock_ok, "stock summary line")
	t.is_true(pool_ok, "pool summary line")
	t.is_true(candidate_ok, "candidate compact line")
	t.is_true(assessment_ok, "assessment compact line")
	notes.free()
	Paths.remove_tree(home)


func test_field_notes_chr_list_roster_and_automata_detail() -> void:
	var home := _home("chrlist")
	var j = Journey.new(home, 7)
	j.muster()
	var lookup := _text_lookup(j.e.regs)
	var list_events: Array = j.do("chr.list")
	var state_events: Array = []
	for event_v in list_events:
		if typeof(event_v) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = event_v
		if str(event.get("kind", "")) != "STATE":
			continue
		var data_v: Variant = event.get("data", {})
		if typeof(data_v) == TYPE_DICTIONARY and (data_v as Dictionary).has("roster"):
			state_events.append(event)
	t.is_true(not state_events.is_empty(), "chr.list emits roster STATE event")
	var notes = _load_scene("res://ui/field_notes.tscn")
	if notes == null:
		Paths.remove_tree(home)
		return
	notes.append_events(state_events, lookup)
	var lines: Array = notes.lines()
	var strings: Array = []
	for line in lines:
		strings.append(str(line))
	var missing: Array = []
	for member_v in j.e.s["roster"]:
		var member: Dictionary = member_v
		var expected := "%s: %s / %s / Post %s" % [
			str(member["id"]),
			str(member["name"]),
			str(member["profession"]).replace("_", " "),
			str(member["resident_post"]),
		]
		if not strings.has(expected):
			missing.append(expected)
	t.eq(missing, [], "chr.list roster rows show id/name/profession/post")
	var automata_missing: Array = []
	for auto_v in j.e.s.get("automata", []):
		if typeof(auto_v) != TYPE_DICTIONARY:
			continue
		var auto: Dictionary = auto_v
		var expected_auto := "%s: %s / automaton" % [
			str(auto["id"]),
			str(auto["name"]),
		]
		if not strings.has(expected_auto):
			automata_missing.append(expected_auto)
	t.eq(automata_missing, [], "chr.list automata rows rendered")
	t.is_true(j.e.s["roster"].size() > 0, "roster non-empty")
	t.is_true(lines.size() <= 12, "roster detail keeps 12-line cap")
	notes.free()
	Paths.remove_tree(home)


func test_field_notes_compacts_real_empty_name_candidate_and_assessment() -> void:
	var home := _home("candidate")
	var j = Journey.new(home, 7)
	var lookup := _text_lookup(j.e.regs)
	j.do("session.new")
	j.do("chr.begin_recruit")
	j.do("chr.pick_strain", {"strain": "club_stock"})
	var pick_events: Array = j.do("chr.pick_profession", {"prof": "white_hunter"})
	var candidate_event: Dictionary = {}
	for event_v in pick_events:
		if typeof(event_v) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = event_v
		var ev_data_v: Variant = ev.get("data", {})
		if (
			str(ev.get("kind", "")) == "STATE"
			and typeof(ev_data_v) == TYPE_DICTIONARY
			and (ev_data_v as Dictionary).has("candidate")
		):
			candidate_event = ev
	t.is_true(not candidate_event.is_empty(), "production emitted candidate STATE")
	var ev_data2_v: Variant = candidate_event.get("data", {})
	var ev_data2: Dictionary = ev_data2_v if typeof(ev_data2_v) == TYPE_DICTIONARY else {}
	var cand_v: Variant = ev_data2.get("candidate", {})
	var cand: Dictionary = cand_v if typeof(cand_v) == TYPE_DICTIONARY else {}
	t.eq(str(cand.get("name", "missing")), "", "real candidate is empty-name before accept")
	t.is_true(str(cand.get("profession", "")) != "", "real candidate has a profession")
	var notes = _load_scene("res://ui/field_notes.tscn")
	if notes == null:
		Paths.remove_tree(home)
		return
	notes.append_events([
		candidate_event,
		Events.state({"assessment": [{"id": 1, "tier": "low", "hp_band": 10}]}),
	], lookup)
	var candidate_line := ""
	var assessment_line := ""
	for line in notes.lines():
		var s := str(line)
		if s.begins_with("Candidate:"):
			candidate_line = s
		if s.begins_with("Assessment:"):
			assessment_line = s
	t.is_true(candidate_line != "", "candidate compact line present")
	t.is_true(candidate_line.contains("Recruit"), "empty-name candidate falls back to Recruit")
	t.is_true(candidate_line.contains("white hunter"), "candidate profession humanized")
	t.is_true(not candidate_line.contains("{"), "candidate line has no raw dict dump")
	t.is_true(not candidate_line.contains("attrs"), "candidate line has no attrs dump")
	t.is_true(assessment_line != "", "assessment compact line present")
	t.is_true(assessment_line.contains("low"), "assessment tier visible")
	t.is_true(assessment_line.contains("10"), "assessment hp band visible")
	t.is_true(not assessment_line.contains("{"), "assessment line has no raw dict dump")
	notes.free()
	Paths.remove_tree(home)


func test_figures_panel_shows_treasury_score_day_coords_and_party_kit() -> void:
	var home := _home("figures")
	var j = Journey.new(home, 7)
	j.muster()
	j.do("credit.withdraw", {"member": 1, "amount": 25})
	var projection: Dictionary = State.project(j.e.s)
	var panel = _load_scene("res://ui/figures_panel.tscn")
	if panel == null:
		Paths.remove_tree(home)
		return
	panel.bind(projection)
	var texts: Array = panel.texts()
	var exp: Dictionary = projection["expedition"]
	var pos: Array = projection["world"]["pos"]
	t.eq(int(exp["treasury"]), 25, "withdraw moved credit into treasury")
	t.is_true(texts.has("$%d" % int(exp["treasury"])), "treasury shown")
	t.is_true(texts.has("Score %d/100" % int(projection["quest_score"])), "score shown")
	t.is_true(texts.has("Day %d" % int(projection["clock_days"])), "day shown")
	t.is_true(texts.has("%d,%d" % [int(pos[0]), int(pos[1])]), "coords shown")
	var roster_by_id := {}
	for m in projection["roster"]:
		roster_by_id[m["id"]] = m
	for mid in exp["members"]:
		var m: Dictionary = roster_by_id[mid]
		t.is_true(texts.has(str(m["name"])), "member name shown " + str(m["name"]))
		var kit_parts: Array = []
		for item_id in (m["in_use"] as Dictionary).values():
			kit_parts.append(str(item_id).replace("_", " "))
		var kit_text := "Kit: " + ", ".join(kit_parts)
		t.is_true(texts.has(kit_text), "kit summary shown " + kit_text)
		t.is_true(not kit_text.contains("_"), "kit humanized")
	t.is_true(panel.get_child_count() > 0, "panel built children")
	panel.free()
	Paths.remove_tree(home)

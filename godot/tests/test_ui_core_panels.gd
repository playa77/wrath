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
		t.eq(b.focus_mode, Control.FOCUS_ALL, "focus mode all")
		t.is_true(b.focus_neighbor_top != NodePath(""), "top neighbor set")
		t.is_true(b.focus_neighbor_bottom != NodePath(""), "bottom neighbor set")
		t.is_true(b.focus_neighbor_left != NodePath(""), "left neighbor set")
		t.is_true(b.focus_neighbor_right != NodePath(""), "right neighbor set")
		t.eq(b.get_node(b.focus_neighbor_bottom), buttons[(i + 1) % buttons.size()], "bottom neighbor")
		t.eq(b.get_node(b.focus_neighbor_top), buttons[(i - 1 + buttons.size()) % buttons.size()], "top neighbor")
		t.eq(b.get_node(b.focus_neighbor_right), buttons[(i + 1) % buttons.size()], "right neighbor")
		t.eq(b.get_node(b.focus_neighbor_left), buttons[(i - 1 + buttons.size()) % buttons.size()], "left neighbor")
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
		t.eq(sb.get_node(sb.focus_neighbor_top), sb, "single wraps top to self")
		t.eq(sb.get_node(sb.focus_neighbor_bottom), sb, "single wraps bottom to self")
		t.eq(sb.get_node(sb.focus_neighbor_left), sb, "single wraps left to self")
		t.eq(sb.get_node(sb.focus_neighbor_right), sb, "single wraps right to self")
	panel.free()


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
	var roster_ok := false
	var stock_ok := false
	var pool_ok := false
	var candidate_ok := false
	var assessment_ok := false
	for line in notes.lines():
		var s := str(line)
		if s == "Roster: 6 members":
			roster_ok = true
		if s == "Stock: 2 items":
			stock_ok = true
		if s == "Found items: 3":
			pool_ok = true
		if s.contains("Nova"):
			candidate_ok = true
		if s.begins_with("Assessment"):
			assessment_ok = true
	t.is_true(roster_ok, "roster summary line")
	t.is_true(stock_ok, "stock summary line")
	t.is_true(pool_ok, "pool summary line")
	t.is_true(candidate_ok, "candidate compact line")
	t.is_true(assessment_ok, "assessment compact line")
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

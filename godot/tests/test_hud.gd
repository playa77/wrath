# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 13 tests: HUD scene composes the world view and panels, binds
## projection/events/menu controller, relays child signals and resolves the
## active panel precedence (combat > menu panels > debrief > menu).
extends "res://tests/harness/base_test.gd"

const Config := preload("res://autoload/config.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const Journey := preload("res://tests/harness/journey.gd")
const MenuController := preload("res://presentation/menu_controller.gd")
const Palette := preload("res://presentation/palette.gd")
const Paths := preload("res://platform/paths.gd")
const Saves := preload("res://autoload/saves.gd")
const State := preload("res://sim/state.gd")
const WorldModel := preload("res://presentation/world_model.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t13-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func _has_text(texts: Array, needle: String) -> bool:
	for value in texts:
		if str(value).contains(needle):
			return true
	return false


func test_hud_composes_world_panels_and_active_panel_precedence() -> void:
	var home := _home("compose")
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var j = Journey.new(home, 7)
	j.muster()
	j.do("credit.withdraw", {"member": 1, "amount": 100})
	var listed: Array = j.do("shop.list", {"member": 1})
	j.do("session.save", {"slot": 1})
	var stock_rows: Dictionary = {}
	for ev in listed:
		if ev["kind"] == "STATE" and ev["data"].has("stock"):
			for row in ev["data"]["stock"]:
				stock_rows[int(row["no"])] = row
	var projection: Dictionary = State.project(j.e.s)
	var model: Dictionary = WorldModel.new(regs).model(projection)
	var menu = MenuController.new(regs)
	var config = Config.new()
	config.setup(home)
	var saves = Saves.new()
	saves.setup(regs, home)
	var scene: PackedScene = load("res://ui/hud.tscn")
	t.is_true(scene != null, "hud scene loads")
	if scene == null:
		saves.free()
		config.free()
		Paths.remove_tree(home)
		return
	var hud = scene.instantiate()
	t.is_true(hud is Control, "hud root is Control")
	hud.setup(regs, palette, config, saves)
	t.is_true(hud.theme is Theme, "hud root theme applied")
	var commands: Array = []
	hud.command_emitted.connect(func(cmd): commands.append(cmd))
	var scales: Array = []
	hud.window_scale_changed.connect(func(scale): scales.append(scale))

	# World view, member cards, field notes and figures bind from apply().
	var error_events: Array = [
		Events.error(Errors.domain("site.look", "Invalid command arguments."))
	]
	hud.apply(projection, error_events, menu, model, stock_rows)
	t.is_true(hud.world_view() is Node2D, "world_view returns Node2D")
	t.eq(
		hud.world_view().entity_count(),
		(model["entities"] as Array).size(),
		"world entity count equals model entities"
	)
	t.eq(
		hud.member_card_count(),
		(projection["expedition"]["members"] as Array).size(),
		"member card count equals expedition members"
	)
	t.is_true(hud.member_card_count() > 0, "member cards rendered")
	t.is_true(
		_has_text(hud.field_notes_lines(), "Invalid command arguments."),
		"field notes include ERROR reason"
	)
	t.is_true(hud.menu_panel() != null, "menu_panel accessor")
	t.eq(hud.active_panel_name(), "menu", "boot menu active panel")
	var figures = hud.find_child("FiguresPanel", true, false)
	t.is_true(figures != null, "figures panel present")
	if figures != null:
		t.is_true(
			_has_text(figures.texts(), "Score %d/100" % int(projection["quest_score"])),
			"figures panel bound to projection"
		)

	# Outfitter: stock rows bound with the MENU ctx page.
	menu.open("outfitter", {"page": 1})
	hud.apply(projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "outfitter", "outfitter active panel")
	var outfitter = hud.find_child("OutfitterPanel", true, false)
	t.is_true(outfitter != null, "outfitter panel present")
	if outfitter != null:
		t.is_true(outfitter.visible, "outfitter panel visible")
		t.eq(int(outfitter.page_info()["page"]), 1, "outfitter page from menu ctx")
		t.is_true(
			outfitter.rows().size() > 0,
			"outfitter rows bound from stock rows"
		)

	# Save slots: injected Saves summaries and descriptor buttons.
	menu.open("save_slots")
	hud.apply(projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "save_slots", "save slots active panel")
	var slots_panel = hud.find_child("SaveSlotsPanel", true, false)
	t.is_true(slots_panel != null, "save slots panel present")
	if slots_panel != null:
		t.is_true(slots_panel.visible, "save slots panel visible")
		t.is_true(not bool(outfitter.visible), "outfitter hidden when save slots active")
		var rows: Array = slots_panel.slot_rows()
		t.eq(rows.size(), 5, "five slot rows")
		t.is_true(
			bool(rows[1]["exists"]) and bool(rows[1]["valid"]),
			"slot 1 summary from injected saves service"
		)
		slots_panel.slot_buttons()[1].pressed.emit()
		t.eq(commands.size(), 1, "save slot button relays one command")
		if commands.size() == 1:
			t.eq(
				commands[0],
				{"verb": "menu.choose", "actor": null, "args": {"slot": 1}},
				"save slot exact command dict"
			)
		commands.clear()

	# Config: injected Config service, option command relay and window scale.
	menu.open("config")
	hud.apply(projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "config", "config active panel")
	var config_panel = hud.find_child("ConfigPanel", true, false)
	t.is_true(config_panel != null, "config panel present")
	if config_panel != null:
		t.is_true(config_panel.visible, "config panel visible")
		t.is_true(_has_text(config_panel.texts(), "Time lag: 4"), "config state shown")
		t.eq(config_panel.option_texts(), ["Time lag", "Sound", "Leave"], "config options")
		config_panel.window_scale_button.pressed.emit()
		t.eq(int(config.window_scale), 2, "window scale advanced via config panel")
		t.eq(scales, [2], "window_scale_changed relayed by hud")
		config_panel.option_buttons()[1].pressed.emit()
		t.eq(commands.size(), 1, "config option command relayed")
		if commands.size() == 1:
			t.eq(
				commands[0],
				{"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}},
				"config option exact command dict"
			)
		commands.clear()

	# Combat projection takes precedence over an open menu panel.
	menu.open("outfitter")
	var combat_projection: Dictionary = projection.duplicate(true)
	combat_projection["phase"] = "combat"
	hud.apply(combat_projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "combat", "combat takes precedence")
	var combat_panel = hud.find_child("CombatView", true, false)
	t.is_true(combat_panel != null and combat_panel.visible, "combat view visible")
	t.is_true(not outfitter.visible, "outfitter hidden when combat active")
	t.is_true(not config_panel.visible, "config hidden when combat active")

	# Utilities / erase_confirm both map to the utilities panel.
	menu.open("utilities")
	hud.apply(projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "utilities", "utilities active panel")
	var utilities_panel = hud.find_child("UtilitiesPanel", true, false)
	t.is_true(utilities_panel != null and utilities_panel.visible, "utilities panel visible")
	menu.open("erase_confirm")
	hud.apply(projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "utilities", "erase_confirm maps to utilities")
	t.eq(
		utilities_panel.option_texts(),
		["Yes", "No"],
		"utilities panel binds erase_confirm options"
	)

	# Ending shows debrief after menu panels; reset clears it.
	menu.open("post")
	hud.apply(projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "menu", "post menu active panel")
	var debrief = hud.find_child("DebriefView", true, false)
	t.is_true(debrief != null, "debrief view present")
	t.is_true(not debrief.visible, "debrief hidden without ending")
	hud.apply(projection, [Events.ending("good")], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "debrief", "ending shows debrief")
	if debrief != null:
		t.is_true(debrief.visible, "debrief visible with ending")
		t.is_true(_has_text(debrief.texts(), "Good"), "debrief ending title")
		t.is_true(_has_text(debrief.texts(), "Score"), "debrief projection summary")
	t.is_true(not combat_panel.visible, "combat hidden when debrief active")
	var boot_projection: Dictionary = projection.duplicate(true)
	boot_projection["phase"] = "boot"
	hud.apply(boot_projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "menu", "boot projection clears ending")
	hud.apply(projection, [Events.ending("evil")], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "debrief", "evil ending shows debrief")
	var zero_projection: Dictionary = projection.duplicate(true)
	zero_projection["tick"] = 0
	hud.apply(zero_projection, [], menu, model, stock_rows)
	t.eq(hud.active_panel_name(), "menu", "tick 0 clears ending")

	# Pressing a menu panel button relays the exact command dict.
	menu.open("post")
	hud.apply(projection, [], menu, model, stock_rows)
	var buttons: Array = hud.menu_panel().option_buttons()
	t.is_true(buttons.size() >= 1, "post menu buttons present")
	if buttons.size() >= 1:
		buttons[0].pressed.emit()
	t.eq(commands.size(), 1, "menu button press emits one command")
	if commands.size() == 1:
		t.eq(
			commands[0],
			{"verb": "menu.choose", "actor": null, "args": {"menu_id": "chapter"}},
			"menu button press relays exact command dict"
		)

	# handle_token forwards to the controller without rendering.
	menu.open("credit")
	hud.apply(projection, [], menu, model, stock_rows)
	var before_rows: Array = hud.menu_panel().row_texts()
	var token = InputTokens.translate_key_name("W")
	var cmd: Variant = hud.handle_token(token, menu)
	t.is_null(cmd, "form opening token returns null")
	t.is_true(menu.form != null, "handle_token opened controller form")
	t.eq(
		hud.menu_panel().row_texts(),
		before_rows,
		"handle_token does not render"
	)
	hud.apply(projection, [], menu, model, stock_rows)
	t.is_true(
		_has_text(hud.menu_panel().row_texts(), "Member number"),
		"apply refreshes form prompt"
	)
	menu.open("post")
	hud.apply(projection, [], menu, model, stock_rows)
	var direct: Variant = hud.handle_token(InputTokens.translate_key_name("4"), menu)
	t.is_true(typeof(direct) == TYPE_DICTIONARY, "handle_token returns command dict")
	if typeof(direct) == TYPE_DICTIONARY:
		t.eq(
			direct,
			{"verb": "post.debrief", "actor": null, "args": {}},
			"handle_token forwards to menu_controller"
		)

	hud.free()
	saves.free()
	config.free()
	Paths.remove_tree(home)


func test_hud_handle_navigation_delegates_to_menu_panel() -> void:
	var home := _home("nav")
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var j = Journey.new(home, 7)
	j.muster()
	var projection: Dictionary = State.project(j.e.s)
	var model: Dictionary = WorldModel.new(regs).model(projection)
	var menu = MenuController.new(regs)
	var scene: PackedScene = load("res://ui/hud.tscn")
	t.is_true(scene != null, "hud scene loads")
	if scene == null:
		Paths.remove_tree(home)
		return
	var hud = scene.instantiate()
	hud.setup(regs, palette, null, null)
	var commands: Array = []
	hud.command_emitted.connect(func(cmd): commands.append(cmd))
	hud.apply(projection, [], menu, model, {})
	t.eq(menu.ident, "boot", "hud menu panel bound to boot controller")
	t.eq(
		hud.handle_navigation(InputTokens.translate_key_name("DOWN")),
		true,
		"hud navigation handles direction"
	)
	t.eq(hud.menu_panel().selected_index(), 1, "hud navigation moves selection")
	t.eq(
		hud.handle_navigation(InputTokens.translate_key_name("ENTER")),
		true,
		"hud navigation handles enter"
	)
	t.eq(commands.size(), 1, "hud navigation emits one command")
	if commands.size() == 1:
		t.eq(
			commands[0],
			{"verb": "menu.choose", "actor": null, "args": {"menu_id": "save_slots"}},
			"hud navigation relays exact command dict"
		)
	hud.free()
	Paths.remove_tree(home)


func _nearest_canvas_layer(node: Node) -> CanvasLayer:
	var current: Node = node
	while current != null:
		if current is CanvasLayer:
			return current
		current = current.get_parent()
	return null


func test_hud_world_camera_canvas_layer_isolated_from_panels() -> void:
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var scene: PackedScene = load("res://ui/hud.tscn")
	t.is_true(scene != null, "hud scene loads")
	if scene == null:
		return
	var hud = scene.instantiate()
	hud.setup(regs, palette, null, null)
	# Error model still runs IsometricWorld._ensure_built(), building Camera.
	hud.world_view().apply({"__err__": "Regression"}, null, null)
	var camera = hud.world_view().get_node_or_null("Camera")
	t.is_true(camera is Camera2D, "world Camera2D present")
	var menu_panel = hud.find_child("MenuPanel", true, false)
	t.is_true(menu_panel is Control, "menu panel present")
	var camera_layer := _nearest_canvas_layer(camera)
	var panel_layer := _nearest_canvas_layer(menu_panel)
	# Camera2D drives the viewport's default canvas transform, so the world
	# camera must stay on the default canvas layer (no CanvasLayer ancestor)
	# while the HUD panels sit under their own CanvasLayer that ignores it.
	t.is_null(camera_layer, "world camera stays on default canvas layer")
	t.is_true(panel_layer != null, "HUD panels sit under a CanvasLayer")
	t.is_true(
		panel_layer != camera_layer,
		"HUD canvas layer isolated from world camera"
	)
	if panel_layer != null:
		t.is_true(panel_layer.layer > 0, "HUD canvas layer draws above world layer")
	var panel_container = menu_panel.get_parent()
	t.is_true(panel_container is Control, "panel parent is a Control container")
	if panel_container is Control:
		t.is_true(
			panel_container.theme is Theme,
			"panel container has HUD theme applied"
		)
	hud.free()


func test_hud_navigation_defers_controller_enter_semantics() -> void:
	var home := _home("entersem")
	var regs := ContentLoad.load_all("res://content")
	var palette := Palette.new(regs)
	var j = Journey.new(home, 7)
	j.muster()
	var projection: Dictionary = State.project(j.e.s)
	var model: Dictionary = WorldModel.new(regs).model(projection)
	var menu = MenuController.new(regs)
	var scene: PackedScene = load("res://ui/hud.tscn")
	t.is_true(scene != null, "hud scene loads")
	if scene == null:
		Paths.remove_tree(home)
		return
	var hud = scene.instantiate()
	hud.setup(regs, palette, null, null)
	var commands: Array = []
	hud.command_emitted.connect(func(cmd): commands.append(cmd))
	var enter: Variant = InputTokens.translate_key_name("ENTER")
	# round_ready: ENTER-key option delegates to the controller instead of Redo.
	menu.open({
		"id": "round_ready",
		"title": "Round ready",
		"options": [
			{"key": "D", "label": "Redo", "verb": "cmb.redo", "args": {}},
			{"key": "ENTER", "label": "Execute round", "verb": "menu.return", "args": {}},
		],
	})
	hud.apply(projection, [], menu, model, {})
	t.eq(hud.menu_panel().selected_index(), 0, "round_ready starts highlighted on Redo")
	t.eq(hud.handle_navigation(enter), false, "hud navigation defers round_ready enter")
	t.eq(commands.size(), 0, "deferred enter emits no cmb.redo from menu panel")
	t.eq(
		hud.handle_token(enter, menu),
		{"verb": "menu.return", "actor": null, "args": {}},
		"hud handle_token returns controller menu.return"
	)
	t.eq(hud.handle_navigation(InputTokens.translate_key_name("DOWN")), true, "direction still handled")
	t.eq(hud.menu_panel().selected_index(), 1, "direction still moves selection")
	# site.choose script prompt: controller explicit no-op.
	menu.open({
		"id": "script_prompt",
		"title": "Prompt",
		"options": [
			{"key": "1", "label": "Accept", "verb": "site.choose", "args": {"option_index": 1}},
		],
	})
	hud.apply(projection, [], menu, model, {})
	t.eq(hud.handle_navigation(enter), false, "hud navigation defers site.choose enter")
	t.is_null(hud.handle_token(enter, menu), "hud handle_token site.choose returns null")
	t.eq(commands.size(), 0, "site.choose enter emits no command")
	# erase_confirm: controller menu.return no-op, never util.new_game_erase.
	menu.open("erase_confirm")
	hud.apply(projection, [], menu, model, {})
	t.eq(hud.menu_panel().selected_index(), 0, "erase_confirm starts highlighted on Yes")
	t.eq(hud.handle_navigation(enter), false, "hud navigation defers erase_confirm enter")
	t.eq(
		hud.handle_token(enter, menu),
		{"verb": "menu.return", "actor": null, "args": {}},
		"hud handle_token erase_confirm returns menu.return"
	)
	t.eq(commands.size(), 0, "erase_confirm enter emits no erase command")
	hud.free()
	Paths.remove_tree(home)

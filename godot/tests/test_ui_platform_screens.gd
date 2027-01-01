# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const ContentLoad := preload("res://platform/contentload.gd")
const CradleEngine := preload("res://sim/engine.gd")
const Saves := preload("res://autoload/saves.gd")
const Config := preload("res://autoload/config.gd")
const MenuController := preload("res://presentation/menu_controller.gd")
const Paths := preload("res://platform/paths.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t10-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	return rel


func _write_slot_one(home: String) -> void:
	var engine = CradleEngine.build_engine(7, home)
	t.is_true(engine != null, "engine built")
	var started: Array = engine.dispatch({"verb": "session.new", "actor": null, "args": {}})
	t.eq(started[started.size() - 1]["kind"], "MENU", "session.new menu")
	var saved: Array = engine.dispatch({"verb": "session.save", "actor": null, "args": {"slot": 1}})
	t.eq(saved[0]["kind"], "SAVE_WRITTEN", "slot 1 written")


func _contains(texts: Array, needle: String) -> bool:
	for text in texts:
		if str(text).contains(needle):
			return true
	return false


func test_save_slots_panel_binds_summaries_and_emits_slot_command() -> void:
	var scene: PackedScene = load("res://ui/save_slots_panel.tscn")
	t.is_true(scene != null, "save slots scene loads")
	if scene == null:
		return
	var home := _home("slots")
	var regs := ContentLoad.load_all("res://content")
	_write_slot_one(home)
	var saves = Saves.new()
	saves.setup(regs, home)
	var summaries: Array = saves.slot_summaries()
	t.eq(summaries.size(), 5, "five summaries")
	var menu = MenuController.new(regs)
	menu.open("save_slots")
	var panel = scene.instantiate()
	panel.bind(summaries, menu)
	var rows: Array = panel.slot_rows()
	t.eq(rows.size(), 5, "five slot rows")
	t.eq(str(rows[0]["label"]), "Autosave", "row 0 autosave")
	t.eq(str(rows[1]["label"]), "Slot 1", "row 1 label")
	t.is_true(bool(rows[0]["exists"]), "session.new autosaved slot 0")
	t.is_true(not bool(rows[2]["exists"]), "slot 2 empty")
	t.is_true(bool(rows[1]["exists"]), "slot 1 exists")
	t.is_true(bool(rows[1]["valid"]), "slot 1 valid")
	t.eq(int(rows[1]["post"]), int(summaries[1]["post"]), "slot 1 post metadata")
	t.eq(int(rows[1]["post"]), 1, "slot 1 post context")
	t.eq(int(rows[1]["members"]), int(summaries[1]["members"]), "slot 1 members metadata")
	t.eq(int(rows[1]["days"]), int(summaries[1]["days"]), "slot 1 days metadata")
	var texts: Array = panel.label_texts()
	t.is_true(texts.has("Autosave"), "label text Autosave")
	t.is_true(texts.has("Slot 1"), "label text Slot 1")
	t.is_true(texts.has("empty"), "empty slot status text")
	t.is_true(_contains(texts, "post 1"), "metadata text post")
	t.is_true(_contains(texts, "members 0"), "metadata text members")
	t.is_true(_contains(texts, "days 0"), "metadata text days")
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	panel.slot_buttons()[1].pressed.emit()
	t.eq(emitted.size(), 1, "slot 1 press emits one command")
	var cmd: Dictionary = emitted[0]
	t.eq(cmd["verb"], "menu.choose", "slot command verb")
	t.is_null(cmd["actor"], "slot command actor")
	t.eq(cmd["args"], {"slot": 1}, "slot command args")
	t.eq(typeof(cmd["args"]["slot"]), TYPE_INT, "slot arg is int")
	panel.free()
	saves.free()
	Paths.remove_tree(home)


func test_utilities_panel_requires_confirmed_erase() -> void:
	var scene: PackedScene = load("res://ui/utilities_panel.tscn")
	t.is_true(scene != null, "utilities scene loads")
	if scene == null:
		return
	var regs := ContentLoad.load_all("res://content")
	var menu = MenuController.new(regs)
	menu.open("utilities")
	var panel = scene.instantiate()
	panel.bind(menu)
	var texts: Array = panel.option_texts()
	t.eq(texts.size(), 4, "four utility options")
	t.eq(texts, ["Backup member", "Restore member", "New game (ERASES)", "Leave"], "utility option labels")
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	for button in panel.option_buttons():
		button.pressed.emit()
	for cmd in emitted:
		t.is_true(str(cmd["verb"]) != "util.new_game_erase", "utilities panel never emits erase directly")
	t.eq(emitted.size(), 2, "only menu choices emit without forms")
	t.eq(emitted[0], {"verb": "menu.choose", "actor": null, "args": {"menu_id": "erase_confirm"}}, "erase option asks confirmation")
	t.eq(emitted[1], {"verb": "menu.choose", "actor": null, "args": {"menu_id": "boot"}}, "leave option returns boot")
	menu.open("erase_confirm")
	panel.bind(menu)
	t.eq(panel.option_texts(), ["Yes", "No"], "confirmation option labels")
	emitted.clear()
	panel.option_buttons()[0].pressed.emit()
	t.eq(emitted.size(), 1, "yes emits one command")
	t.eq(emitted[0], {"verb": "util.new_game_erase", "actor": null, "args": {"confirm": true}}, "yes confirms erase")
	emitted.clear()
	panel.option_buttons()[1].pressed.emit()
	t.eq(emitted.size(), 1, "no emits one command")
	t.eq(emitted[0], {"verb": "menu.choose", "actor": null, "args": {"menu_id": "boot"}}, "no returns boot")
	# Re-binding the utilities descriptor must never expose an unconfirmed erase.
	menu.open("utilities")
	panel.bind(menu)
	emitted.clear()
	for button in panel.option_buttons():
		button.pressed.emit()
	for cmd in emitted:
		t.is_true(str(cmd["verb"]) != "util.new_game_erase", "no erase emitted without confirmation")
	panel.free()


func test_config_panel_displays_state_emits_options_and_cycles_scale() -> void:
	var scene: PackedScene = load("res://ui/config_panel.tscn")
	t.is_true(scene != null, "config scene loads")
	if scene == null:
		return
	var home := _home("config")
	var regs := ContentLoad.load_all("res://content")
	var config = Config.new()
	config.setup(home)
	var menu = MenuController.new(regs)
	menu.open("config")
	var panel = scene.instantiate()
	panel.bind(config, menu)
	var texts: Array = panel.texts()
	t.is_true(_contains(texts, "Time lag: 4"), "time_lag value displayed")
	t.is_true(_contains(texts, "Sound: on"), "sound on displayed")
	t.is_true(_contains(texts, "Window scale: 1"), "window_scale displayed")
	t.is_true(_contains(texts, "Debug: false"), "debug displayed")
	t.eq(panel.option_texts(), ["Time lag", "Sound", "Leave"], "config descriptor option labels")
	var emitted: Array = []
	panel.command_emitted.connect(func(cmd): emitted.append(cmd))
	var options: Array = panel.option_buttons()
	t.eq(options.size(), 3, "three config option buttons")
	options[0].pressed.emit()
	t.eq(emitted.size(), 1, "time_lag option emits")
	t.eq(emitted[0], {"verb": "menu.choose", "actor": null, "args": {"configure": "time_lag"}}, "time_lag command")
	emitted.clear()
	options[1].pressed.emit()
	t.eq(emitted[0], {"verb": "menu.choose", "actor": null, "args": {"configure": "sound"}}, "sound command")
	emitted.clear()
	options[2].pressed.emit()
	t.eq(emitted[0], {"verb": "menu.return", "actor": null, "args": {}}, "leave command")
	t.eq(config.time_lag, 4, "panel did not mutate time_lag")
	t.eq(config.sound, true, "panel did not mutate sound")
	var scales: Array = []
	panel.window_scale_changed.connect(func(scale): scales.append(scale))
	t.eq(config.window_scale, 1, "initial window scale 1")
	panel.window_scale_button.pressed.emit()
	t.eq(config.window_scale, 2, "window scale advanced to 2")
	t.eq(scales, [2], "window_scale_changed emitted 2")
	t.is_true(_contains(panel.texts(), "Window scale: 2"), "window scale display refreshed")
	var persisted = Config.new()
	persisted.setup(home)
	t.eq(persisted.window_scale, 2, "window scale persisted")
	panel.window_scale_button.pressed.emit()
	t.eq(config.window_scale, 3, "window scale advanced to 3")
	panel.window_scale_button.pressed.emit()
	t.eq(config.window_scale, 1, "window scale wraps to 1")
	t.eq(scales, [2, 3, 1], "window scale cycles 1 to 2 to 3 to 1")
	persisted.free()
	panel.free()
	config.free()
	Paths.remove_tree(home)

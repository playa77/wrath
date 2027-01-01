# Version: 0.3.0-dev | 2027-01-01
## Plan 2 Task 16 tests: UI reachability and presentation contracts.
## (1) all 17 menu descriptors are reachable from boot plus the phase/flow
## seeds through menu.choose edges; (2) every descriptor option uses a
## registered verb and either yields an equivalent command dict or opens a
## form without mutating stored descriptors, with thawed numeric args as
## ints; (3) every token kind is producible from an InputEvent (keyboard,
## plus joypad/mouse where applicable) after InputMapSetup.ensure_actions(),
## and every action exposes its keyboard/gamepad/mouse bindings.
extends "res://tests/harness/base_test.gd"

const Commands := preload("res://sim/commands.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const InputMapSetup := preload("res://presentation/input_map_setup.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")
const MenuController := preload("res://presentation/menu_controller.gd")

## Phase/flow seeds: boot plus the creation-flow menus opened by
## chr.begin_recruit / chr.pick_strain / chr.accept MENU events (no
## menu.choose edge reaches them), and each phase's entry menu.
const PHASE_SEEDS := {
	"boot": ["boot"],
	"recruit": ["strain", "profession", "accept"],
	"post": ["post"],
	"trail": ["trail"],
	"site": ["site"],
	"encounter": ["encounter"],
	"combat": ["tactic", "tactic_other"],
}

const EXPECTED_JOYPAD_BUTTONS := {
	"game_move_n": JOY_BUTTON_DPAD_UP,
	"game_move_e": JOY_BUTTON_DPAD_RIGHT,
	"game_move_s": JOY_BUTTON_DPAD_DOWN,
	"game_move_w": JOY_BUTTON_DPAD_LEFT,
	"game_accept": JOY_BUTTON_A,
	"game_cancel": JOY_BUTTON_B,
	"game_page_next": JOY_BUTTON_RIGHT_SHOULDER,
	"game_page_prev": JOY_BUTTON_LEFT_SHOULDER,
}


func _sorted(values: Array) -> Array:
	var out := values.duplicate()
	out.sort()
	return out


## Deep equality with strict types (int 1 != float 1.0, bool true != int 1).
func _strict_equal(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if typeof(a) == TYPE_ARRAY:
		var aa: Array = a
		var bb: Array = b
		if aa.size() != bb.size():
			return false
		for i in aa.size():
			if not _strict_equal(aa[i], bb[i]):
				return false
		return true
	if typeof(a) == TYPE_DICTIONARY:
		var ad: Dictionary = a
		var bd: Dictionary = b
		if ad.size() != bd.size():
			return false
		for key in ad:
			if not bd.has(key):
				return false
			if not _strict_equal(ad[key], bd[key]):
				return false
		return true
	return a == b


func _assert_args_contain(result_args: Dictionary, option_args: Dictionary, where: String) -> void:
	for key in option_args:
		t.is_true(result_args.has(key), "%s arg %s present" % [where, str(key)])
		if result_args.has(key):
			t.is_true(
				_strict_equal(result_args[key], option_args[key]),
				"%s arg %s unchanged and strict-typed (want %s, got %s)" % [
					where, str(key), var_to_str(option_args[key]), var_to_str(result_args[key])
				]
			)


func _key_event(code: int, unicode_value: int = 0) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	if unicode_value != 0:
		event.unicode = unicode_value
	return event


func _joypad_event(button_index: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button_index
	event.pressed = true
	return event


func _mouse_wheel(button_index: int) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = true
	return event


func _has_key_event(events: Array) -> bool:
	for event in events:
		if event is InputEventKey:
			return true
	return false


func _has_joypad_button(events: Array, button_index: int) -> bool:
	for event in events:
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button_index:
			return true
	return false


func _has_joypad_motion(events: Array) -> bool:
	for event in events:
		if event is InputEventJoypadMotion:
			return true
	return false


func _has_mouse_button(events: Array, button_index: int) -> bool:
	for event in events:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == button_index:
			return true
	return false


func _regs() -> Dictionary:
	var regs: Dictionary = ContentLoad.load_all("res://content")
	t.is_true(not regs.is_empty(), "content registries load")
	return regs


func test_descriptor_reachability_from_boot_and_phase_seeds() -> void:
	var menu = MenuController.new(_regs())
	var descriptors: Dictionary = menu.descriptors
	t.eq(descriptors.size(), 17, "menus.json defines exactly 17 descriptors")
	var edges: Dictionary = {}
	var missing_targets: Array = []
	for id_v in descriptors:
		var id := str(id_v)
		var row: Dictionary = descriptors[id_v]
		var targets: Array = []
		for option_v in row.get("options", []):
			if typeof(option_v) != TYPE_DICTIONARY:
				continue
			var option: Dictionary = option_v
			if str(option.get("verb", "")) != "menu.choose":
				continue
			var args_v: Variant = option.get("args", {})
			if typeof(args_v) != TYPE_DICTIONARY:
				continue
			var opt_args: Dictionary = args_v
			if not opt_args.has("menu_id"):
				continue
			var target := str(opt_args["menu_id"])
			targets.append(target)
			if not descriptors.has(target):
				missing_targets.append("%s -> %s" % [id, target])
		edges[id] = targets
	t.eq(missing_targets, [], "every menu.choose menu_id targets an existing descriptor")

	var visited: Dictionary = {}
	var queue: Array = []
	for seed_group in PHASE_SEEDS:
		for seed_id_v in PHASE_SEEDS[seed_group]:
			var seed_id := str(seed_id_v)
			t.is_true(descriptors.has(seed_id), "seed descriptor exists: " + seed_id)
			if descriptors.has(seed_id) and not visited.has(seed_id):
				visited[seed_id] = true
				queue.append(seed_id)
	var head := 0
	while head < queue.size():
		var current := str(queue[head])
		head += 1
		for next_v in edges.get(current, []):
			var next_id := str(next_v)
			if descriptors.has(next_id) and not visited.has(next_id):
				visited[next_id] = true
				queue.append(next_id)

	var all_ids: Array = _sorted(descriptors.keys())
	var reached: Array = _sorted(visited.keys())
	var unreachable: Array = []
	for id in all_ids:
		if not visited.has(id):
			unreachable.append(id)
	t.eq(descriptors.size(), 17, "exactly 17 descriptor ids")
	t.eq(
		reached,
		all_ids,
		"closure from boot and phase seeds equals all descriptor ids; unreachable=%s" % [
			str(unreachable)
		]
	)


func test_option_command_fidelity_for_every_descriptor_option() -> void:
	var regs := _regs()
	var seed_controller = MenuController.new(regs)
	var descriptors: Dictionary = seed_controller.descriptors
	for id_v in _sorted(descriptors.keys()):
		var id := str(id_v)
		var descriptor: Dictionary = descriptors[id_v]
		var descriptor_snapshot: Dictionary = descriptor.duplicate(true)
		var controller = MenuController.new(regs)
		controller.open(id)
		t.eq(controller.ident, id, "%s open by id sets ident" % id)
		t.is_true(
			typeof(descriptor.get("options", [])) == TYPE_ARRAY,
			"%s descriptor options are an array" % id
		)
		for option_v in controller.options:
			if typeof(option_v) != TYPE_DICTIONARY:
				t.fail("%s option is not a dictionary" % id)
				continue
			var option: Dictionary = option_v
			var verb := str(option.get("verb", ""))
			var where := "%s option %s (%s)" % [id, str(option.get("key", "?")), verb]
			t.is_true(Commands.VERBS.has(verb), where + " verb registered in Commands.VERBS")
			var option_args_v: Variant = option.get("args", {})
			t.is_true(
				typeof(option_args_v) == TYPE_DICTIONARY,
				where + " args is a dictionary"
			)
			var option_args: Dictionary = {}
			if typeof(option_args_v) == TYPE_DICTIONARY:
				option_args = option_args_v
			var args_snapshot: Dictionary = option_args.duplicate(true)

			controller.buffer = "stale"
			controller.error = ""
			var result: Variant = controller._command(option)
			t.eq(controller.buffer, "", where + " resets the input buffer")
			t.is_true(
				typeof(result) == TYPE_DICTIONARY or result == null,
				where + " yields a command dict or opens a form"
			)
			if typeof(result) == TYPE_DICTIONARY:
				var cmd: Dictionary = result
				t.eq(str(cmd.get("verb", "")), verb, where + " command verb matches option")
				t.is_true(cmd.has("actor"), where + " command carries actor key")
				var result_args_v: Variant = cmd.get("args", null)
				t.is_true(
					typeof(result_args_v) == TYPE_DICTIONARY,
					where + " command args is a dictionary"
				)
				if typeof(result_args_v) == TYPE_DICTIONARY:
					_assert_args_contain(result_args_v, option_args, where)
				t.is_true(controller.form == null, where + " command leaves no active form")
			else:
				t.eq(result, null, where + " non-dict result is null")
				t.is_true(
					controller.form != null and typeof(controller.form) == TYPE_DICTIONARY,
					where + " opens a controller form"
				)
				if typeof(controller.form) == TYPE_DICTIONARY:
					var form: Dictionary = controller.form
					t.eq(str(form.get("verb", "")), verb, where + " form verb matches option")
					t.is_true(form.has("actor"), where + " form carries actor key")
					var form_args_v: Variant = form.get("args", null)
					t.is_true(
						typeof(form_args_v) == TYPE_DICTIONARY,
						where + " form args is a dictionary"
					)
					if typeof(form_args_v) == TYPE_DICTIONARY:
						_assert_args_contain(form_args_v, option_args, where)
					var fields_v: Variant = form.get("fields", [])
					t.is_true(
						typeof(fields_v) == TYPE_ARRAY and not (fields_v as Array).is_empty(),
						where + " form has pending fields"
					)
			t.is_true(
				_strict_equal(option.get("args", {}), args_snapshot),
				where + " does not mutate option args"
			)
		t.is_true(
			_strict_equal(descriptor, descriptor_snapshot),
			"%s stored descriptor is not mutated by _command" % id
		)


func test_open_by_descriptor_chapter_append_and_thawed_numeric_args() -> void:
	var menu = MenuController.new(_regs())
	var chapter_stored: Array = menu.descriptors["chapter"]["options"]
	var before: int = chapter_stored.size()
	var snapshot: Dictionary = menu.descriptors["chapter"].duplicate(true)

	menu.open("chapter")
	t.eq(menu.options.size(), before + 1, "chapter open by id appends the O option")
	var appended: Dictionary = menu.options[menu.options.size() - 1]
	t.eq(str(appended.get("key", "")), "O", "last chapter option key is O")
	t.eq(str(appended.get("verb", "")), "chr.designate_auto", "O option verb")
	t.eq(
		menu.descriptors["chapter"]["options"].size(),
		before,
		"stored chapter options count unchanged after open by id"
	)
	menu.open(menu.descriptors["chapter"])
	t.eq(menu.ident, "chapter", "open by descriptor dictionary sets ident")
	t.eq(menu.options.size(), before + 1, "open by descriptor also appends O")
	t.eq(
		menu.descriptors["chapter"]["options"].size(),
		before,
		"stored chapter options count unchanged after descriptor open"
	)
	t.is_true(
		_strict_equal(menu.descriptors["chapter"], snapshot),
		"stored chapter descriptor unmutated by open"
	)

	menu.buffer = "stale"
	menu._command(appended)
	t.is_true(
		menu.form != null and typeof(menu.form) == TYPE_DICTIONARY,
		"appended O option opens the automaton designation form"
	)
	if typeof(menu.form) == TYPE_DICTIONARY:
		t.eq(
			str((menu.form as Dictionary).get("verb", "")),
			"chr.designate_auto",
			"O form verb"
		)
	t.eq(menu.buffer, "", "O form resets the input buffer")
	t.eq(
		menu.descriptors["chapter"]["options"].size(),
		before,
		"stored chapter options count unchanged after O _command"
	)

	for id_v in _sorted(menu.descriptors.keys()):
		var id := str(id_v)
		var row: Dictionary = menu.descriptors[id_v]
		menu.open(row)
		var expected_size: int = (row["options"] as Array).size()
		if id == "chapter":
			expected_size += 1
		t.eq(menu.ident, id, "open(descriptor) ident for " + id)
		t.eq(menu.options.size(), expected_size, "open(descriptor) option count for " + id)

	var save_options: Array = menu.descriptors["save_slots"]["options"]
	for i in save_options.size():
		var slot_option: Dictionary = save_options[i]
		var slot_v: Variant = slot_option["args"]["slot"]
		t.eq(typeof(slot_v), TYPE_INT, "save_slots[%d] slot thawed to int" % i)
		t.eq(int(slot_v), i, "save_slots[%d] slot value" % i)
	var outfit_options: Array = menu.descriptors["outfitter"]["options"]
	var page_option: Dictionary = outfit_options[0]
	var page_v: Variant = page_option["args"]["page"]
	t.eq(typeof(page_v), TYPE_INT, "outfitter page thawed to int")
	t.eq(int(page_v), 0, "outfitter page value 0")
	t.eq(str(page_option["verb"]), "shop.list", "outfitter page option is shop.list")

	for id_v in menu.descriptors:
		var row: Dictionary = menu.descriptors[id_v]
		for option_v in row.get("options", []):
			if typeof(option_v) != TYPE_DICTIONARY:
				continue
			var option: Dictionary = option_v
			var args_v: Variant = option.get("args", {})
			if typeof(args_v) != TYPE_DICTIONARY:
				continue
			for key in (args_v as Dictionary):
				var value: Variant = (args_v as Dictionary)[key]
				t.is_true(
					typeof(value) != TYPE_FLOAT,
					"thawed arg %s.%s is not a float" % [str(id_v), str(key)]
				)


func test_keyboard_events_produce_every_token_kind() -> void:
	InputMapSetup.ensure_actions()
	var cases: Array = [
		[_key_event(KEY_UP), {"kind": "direction", "value": "N"}, "keyboard up"],
		[_key_event(KEY_RIGHT), {"kind": "direction", "value": "E"}, "keyboard right"],
		[_key_event(KEY_DOWN), {"kind": "direction", "value": "S"}, "keyboard down"],
		[_key_event(KEY_LEFT), {"kind": "direction", "value": "W"}, "keyboard left"],
		[_key_event(KEY_KP_8), {"kind": "direction", "value": "N"}, "keypad 8"],
		[_key_event(KEY_KP_6), {"kind": "direction", "value": "E"}, "keypad 6"],
		[_key_event(KEY_KP_2), {"kind": "direction", "value": "S"}, "keypad 2"],
		[_key_event(KEY_KP_4), {"kind": "direction", "value": "W"}, "keypad 4"],
		[_key_event(KEY_ENTER), {"kind": "enter", "value": "ENTER"}, "keyboard enter"],
		[_key_event(KEY_KP_ENTER), {"kind": "enter", "value": "ENTER"}, "keypad enter"],
		[_key_event(KEY_ESCAPE), {"kind": "escape", "value": "ESC"}, "keyboard escape"],
		[_key_event(KEY_TAB), {"kind": "page", "value": 1}, "keyboard tab page +1"],
		[_key_event(KEY_PAGEDOWN), {"kind": "page", "value": 1}, "keyboard pagedown page +1"],
		[_key_event(KEY_PAGEUP), {"kind": "page", "value": -1}, "keyboard pageup page -1"],
		[_key_event(KEY_BACKSPACE), {"kind": "backspace", "value": ""}, "keyboard backspace"],
		[_key_event(KEY_A), {"kind": "key", "value": "A"}, "letter key A"],
		[_key_event(KEY_7), {"kind": "key", "value": "7"}, "digit key 7"],
		[_key_event(KEY_PERIOD), {"kind": "key", "value": "."}, "punctuation period"],
		[_key_event(KEY_MINUS), {"kind": "key", "value": "-"}, "minus key"],
		[_key_event(KEY_EQUAL), {"kind": "key", "value": "="}, "equals key"],
		[_key_event(KEY_SPACE), {"kind": "text", "value": " "}, "space text"],
		[_key_event(0, 65), {"kind": "text", "value": "A"}, "unicode-only text event"],
	]
	for entry in cases:
		t.eq(
			InputTokens.translate_event(entry[0]),
			entry[1],
			str(entry[2]) + " translates to its token"
		)


func test_joypad_and_mouse_wheel_events_produce_tokens() -> void:
	InputMapSetup.ensure_actions()
	var cases: Array = [
		[_joypad_event(JOY_BUTTON_DPAD_UP), {"kind": "direction", "value": "N"}, "joypad dpad up"],
		[_joypad_event(JOY_BUTTON_DPAD_RIGHT), {"kind": "direction", "value": "E"}, "joypad dpad right"],
		[_joypad_event(JOY_BUTTON_DPAD_DOWN), {"kind": "direction", "value": "S"}, "joypad dpad down"],
		[_joypad_event(JOY_BUTTON_DPAD_LEFT), {"kind": "direction", "value": "W"}, "joypad dpad left"],
		[_joypad_event(JOY_BUTTON_A), {"kind": "enter", "value": "ENTER"}, "joypad A enter"],
		[_joypad_event(JOY_BUTTON_B), {"kind": "escape", "value": "ESC"}, "joypad B escape"],
		[
			_joypad_event(JOY_BUTTON_RIGHT_SHOULDER),
			{"kind": "page", "value": 1},
			"joypad right shoulder page +1",
		],
		[
			_joypad_event(JOY_BUTTON_LEFT_SHOULDER),
			{"kind": "page", "value": -1},
			"joypad left shoulder page -1",
		],
		[
			_mouse_wheel(MOUSE_BUTTON_WHEEL_DOWN),
			{"kind": "page", "value": 1},
			"mouse wheel down page +1",
		],
		[
			_mouse_wheel(MOUSE_BUTTON_WHEEL_UP),
			{"kind": "page", "value": -1},
			"mouse wheel up page -1",
		],
	]
	for entry in cases:
		t.eq(
			InputTokens.translate_event(entry[0]),
			entry[1],
			str(entry[2]) + " translates to its token"
		)


func test_input_actions_cover_keyboard_mouse_and_gamepad() -> void:
	InputMapSetup.ensure_actions()
	var move_actions := ["game_move_n", "game_move_e", "game_move_s", "game_move_w"]
	var actions: Array = InputMapSetup.action_names()
	t.eq(actions.size(), 9, "nine documented input actions")
	for action_v in actions:
		var action := str(action_v)
		var action_name := StringName(action)
		t.is_true(InputMap.has_action(action_name), "InputMap has action " + action)
		var events: Array = InputMap.action_get_events(action_name)
		t.is_true(events.size() > 0, action + " has bound input events")
		t.is_true(_has_key_event(events), action + " has keyboard binding")
		t.is_true(
			InputTokens.ACTION_TOKENS.has(action),
			action + " maps to a documented token"
		)
		if EXPECTED_JOYPAD_BUTTONS.has(action):
			t.is_true(
				_has_joypad_button(events, int(EXPECTED_JOYPAD_BUTTONS[action])),
				action + " has its gamepad button binding"
			)
		if move_actions.has(action):
			t.is_true(_has_joypad_motion(events), action + " has gamepad axis binding")
		if action == "game_page_next":
			t.is_true(
				_has_mouse_button(events, MOUSE_BUTTON_WHEEL_DOWN),
				"game_page_next binds mouse wheel down"
			)
		if action == "game_page_prev":
			t.is_true(
				_has_mouse_button(events, MOUSE_BUTTON_WHEEL_UP),
				"game_page_prev binds mouse wheel up"
			)

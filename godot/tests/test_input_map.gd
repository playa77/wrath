# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const InputMapSetup := preload("res://presentation/input_map_setup.gd")
const InputTokens := preload("res://presentation/input_tokens.gd")


func test_actions_registered_with_keyboard_mouse_and_gamepad() -> void:
	InputMapSetup.ensure_actions()
	var described: Dictionary = InputMapSetup.describe()
	for action in InputMapSetup.action_names():
		t.is_true(InputMap.has_action(action), "action " + action)
		t.is_true(InputMap.action_get_events(action).size() > 0, "events for " + action)
		var info: Dictionary = described[action]
		t.is_true(info["keys"].size() > 0, action + " has keyboard events")
	for action in ["game_move_n", "game_move_s", "game_move_w", "game_move_e", "game_accept", "game_cancel", "game_page_next", "game_page_prev"]:
		t.is_true(InputMapSetup.describe()[action]["joypad_buttons"].size() + InputMapSetup.describe()[action]["joypad_axes"].size() > 0, action + " has gamepad input")
	t.is_true(InputMapSetup.describe()["game_page_next"]["mouse_buttons"].size() > 0, "mouse page next")
	t.is_true(InputMapSetup.describe()["game_page_prev"]["mouse_buttons"].size() > 0, "mouse page prev")
	var before := InputMap.action_get_events("game_accept").size()
	InputMapSetup.ensure_actions()
	t.eq(InputMap.action_get_events("game_accept").size(), before, "idempotent")


func test_action_names_are_sorted_and_complete() -> void:
	t.eq(
		InputMapSetup.action_names(),
		[
			"game_accept", "game_backspace", "game_cancel", "game_move_e",
			"game_move_n", "game_move_s", "game_move_w", "game_page_next",
			"game_page_prev",
		],
		"action names are sorted and complete"
	)


func test_describe_matches_documented_bindings() -> void:
	var want := {
		"game_move_n": {
			"keys": [KEY_UP, KEY_KP_8],
			"joypad_buttons": [JOY_BUTTON_DPAD_UP],
			"joypad_axes": [[JOY_AXIS_LEFT_Y, -1.0]],
			"mouse_buttons": [],
		},
		"game_move_s": {
			"keys": [KEY_DOWN, KEY_KP_2],
			"joypad_buttons": [JOY_BUTTON_DPAD_DOWN],
			"joypad_axes": [[JOY_AXIS_LEFT_Y, 1.0]],
			"mouse_buttons": [],
		},
		"game_move_w": {
			"keys": [KEY_LEFT, KEY_KP_4],
			"joypad_buttons": [JOY_BUTTON_DPAD_LEFT],
			"joypad_axes": [[JOY_AXIS_LEFT_X, -1.0]],
			"mouse_buttons": [],
		},
		"game_move_e": {
			"keys": [KEY_RIGHT, KEY_KP_6],
			"joypad_buttons": [JOY_BUTTON_DPAD_RIGHT],
			"joypad_axes": [[JOY_AXIS_LEFT_X, 1.0]],
			"mouse_buttons": [],
		},
		"game_accept": {
			"keys": [KEY_ENTER, KEY_KP_ENTER],
			"joypad_buttons": [JOY_BUTTON_A],
			"joypad_axes": [],
			"mouse_buttons": [],
		},
		"game_cancel": {
			"keys": [KEY_ESCAPE],
			"joypad_buttons": [JOY_BUTTON_B],
			"joypad_axes": [],
			"mouse_buttons": [],
		},
		"game_page_next": {
			"keys": [KEY_TAB, KEY_PAGEDOWN],
			"joypad_buttons": [JOY_BUTTON_RIGHT_SHOULDER],
			"joypad_axes": [],
			"mouse_buttons": [MOUSE_BUTTON_WHEEL_DOWN],
		},
		"game_page_prev": {
			"keys": [KEY_PAGEUP],
			"joypad_buttons": [JOY_BUTTON_LEFT_SHOULDER],
			"joypad_axes": [],
			"mouse_buttons": [MOUSE_BUTTON_WHEEL_UP],
		},
		"game_backspace": {
			"keys": [KEY_BACKSPACE],
			"joypad_buttons": [],
			"joypad_axes": [],
			"mouse_buttons": [],
		},
	}
	t.eq(InputMapSetup.describe(), want, "describe matches the documented bindings")


func test_joypad_and_mouse_events_translate_to_tokens() -> void:
	InputMapSetup.ensure_actions()
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	t.eq(InputTokens.translate_event(a), {"kind": "enter", "value": "ENTER"}, "joypad A")
	var left := InputEventJoypadButton.new()
	left.button_index = JOY_BUTTON_DPAD_LEFT
	left.pressed = true
	t.eq(InputTokens.translate_event(left), {"kind": "direction", "value": "W"}, "dpad left")
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	t.eq(InputTokens.translate_event(rb), {"kind": "page", "value": 1}, "right shoulder page")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	t.eq(InputTokens.translate_event(wheel_down), {"kind": "page", "value": 1}, "wheel down pages forward")
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	t.eq(InputTokens.translate_event(wheel_up), {"kind": "page", "value": -1}, "wheel up pages back")


func test_keypad_keys_translate_to_tokens() -> void:
	InputMapSetup.ensure_actions()
	var cases := [
		[KEY_KP_8, {"kind": "direction", "value": "N"}, "keypad 8 north"],
		[KEY_KP_2, {"kind": "direction", "value": "S"}, "keypad 2 south"],
		[KEY_KP_4, {"kind": "direction", "value": "W"}, "keypad 4 west"],
		[KEY_KP_6, {"kind": "direction", "value": "E"}, "keypad 6 east"],
		[KEY_KP_ENTER, {"kind": "enter", "value": "ENTER"}, "keypad enter"],
		[KEY_PAGEUP, {"kind": "page", "value": -1}, "page up"],
		[KEY_PAGEDOWN, {"kind": "page", "value": 1}, "page down"],
		[KEY_BACKSPACE, {"kind": "backspace", "value": ""}, "backspace"],
	]
	for entry in cases:
		var event := InputEventKey.new()
		event.keycode = entry[0]
		event.physical_keycode = entry[0]
		event.pressed = true
		t.eq(InputTokens.translate_event(event), entry[1], entry[2])


func test_mouse_wheel_fallback_without_registered_actions() -> void:
	InputMap.erase_action("game_page_next")
	InputMap.erase_action("game_page_prev")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	var down_token: Variant = InputTokens.translate_event(wheel_down)
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	var up_token: Variant = InputTokens.translate_event(wheel_up)
	InputMapSetup.ensure_actions()
	t.eq(down_token, {"kind": "page", "value": 1}, "wheel down without actions")
	t.eq(up_token, {"kind": "page", "value": -1}, "wheel up without actions")

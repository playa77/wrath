# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"

const InputTokens := preload("res://presentation/input_tokens.gd")


func test_key_name_table_matches_python() -> void:
	var cases := {
		"UP": {"kind": "direction", "value": "N"}, "KP_6": {"kind": "direction", "value": "E"},
		"DOWN": {"kind": "direction", "value": "S"}, "LEFT": {"kind": "direction", "value": "W"},
		"RETURN": {"kind": "enter", "value": "ENTER"}, "ENTER": {"kind": "enter", "value": "ENTER"},
		"ESCAPE": {"kind": "escape", "value": "ESC"}, "BACKSPACE": {"kind": "backspace", "value": ""},
		"TAB": {"kind": "page", "value": 1}, "PAGEUP": {"kind": "page", "value": -1},
		"PAGEDOWN": {"kind": "page", "value": 1}, "N0": {"kind": "key", "value": "0"},
		"n7": {"kind": "key", "value": "7"}, "S": {"kind": "key", "value": "S"},
		"SPACE": {"kind": "text", "value": " "}, "MINUS": {"kind": "key", "value": "-"},
		"EQUALS": {"kind": "key", "value": "="},
	}
	for name in cases:
		t.eq(InputTokens.translate_key_name(name), cases[name], name + " token")
	t.eq(InputTokens.translate_key_name("F1"), null, "unknown key name returns null")


func test_key_event_translation_uses_keycodes() -> void:
	var up := InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	t.eq(InputTokens.translate_event(up), {"kind": "direction", "value": "N"}, "arrow up")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	t.eq(InputTokens.translate_event(enter), {"kind": "enter", "value": "ENTER"}, "enter")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	t.eq(InputTokens.translate_event(esc), {"kind": "escape", "value": "ESC"}, "escape")
	var letter := InputEventKey.new()
	letter.keycode = KEY_A
	letter.pressed = true
	t.eq(InputTokens.translate_event(letter), {"kind": "key", "value": "A"}, "letter key")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	t.eq(InputTokens.translate_event(space), {"kind": "text", "value": " "}, "space")
	var back := InputEventKey.new()
	back.keycode = KEY_BACKSPACE
	back.pressed = true
	t.eq(InputTokens.translate_event(back), {"kind": "backspace", "value": ""}, "backspace")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	t.eq(InputTokens.translate_event(tab), {"kind": "page", "value": 1}, "tab page")


func test_key_event_translation_handles_digits_and_punctuation() -> void:
	var cases := {
		KEY_0: "0", KEY_9: "9",
		KEY_PERIOD: ".", KEY_COMMA: ",", KEY_SLASH: "/", KEY_BACKSLASH: "\\",
		KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'",
		KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_QUOTELEFT: "`",
	}
	for code in cases:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = true
		t.eq(
			InputTokens.translate_event(event),
			{"kind": "key", "value": cases[code]},
			"keycode %d" % code
		)


func test_key_event_release_and_echo_are_ignored() -> void:
	var released := InputEventKey.new()
	released.keycode = KEY_A
	released.pressed = false
	t.eq(InputTokens.translate_event(released), null, "released key ignored")
	var echo := InputEventKey.new()
	echo.keycode = KEY_A
	echo.pressed = true
	echo.echo = true
	t.eq(InputTokens.translate_event(echo), null, "echo ignored")


func test_joypad_buttons_map_to_tokens() -> void:
	var cases := [
		[JOY_BUTTON_A, {"kind": "enter", "value": "ENTER"}],
		[JOY_BUTTON_B, {"kind": "escape", "value": "ESC"}],
		[JOY_BUTTON_DPAD_UP, {"kind": "direction", "value": "N"}],
		[JOY_BUTTON_DPAD_DOWN, {"kind": "direction", "value": "S"}],
		[JOY_BUTTON_DPAD_LEFT, {"kind": "direction", "value": "W"}],
		[JOY_BUTTON_DPAD_RIGHT, {"kind": "direction", "value": "E"}],
		[JOY_BUTTON_LEFT_SHOULDER, {"kind": "page", "value": -1}],
		[JOY_BUTTON_RIGHT_SHOULDER, {"kind": "page", "value": 1}],
	]
	for entry in cases:
		var button := InputEventJoypadButton.new()
		button.button_index = entry[0]
		button.pressed = true
		t.eq(InputTokens.translate_event(button), entry[1], "joypad %d" % entry[0])


func test_joypad_release_is_ignored() -> void:
	var released := InputEventJoypadButton.new()
	released.button_index = JOY_BUTTON_A
	released.pressed = false
	t.eq(InputTokens.translate_event(released), null, "released joypad ignored")

# Version: 0.3.0-dev | 2027-01-01
## Port of src/cradle/ui/inputmap.py (FR-UIX-002): keyboard normalization
## into the presentation token vocabulary {"kind", "value"}. Tokens carry no
## gameplay side effects; interpretation is contextual in menu_controller.gd.
##
## translate_key_name is the pure string table the Python translate() applies
## after extracting a key name (uppercase, SDL's N0..N9 normalization, table
## entries, then single-character keys). translate_event is the Godot input
## adapter: registered InputMap actions win when present (guarded with
## has_action, since fresh headless trees define no custom actions), then
## InputEventKey keycodes, InputEventJoypadButton and mouse wheel fallbacks.
class_name InputTokens
extends RefCounted

## Action name → [kind, value], checked in this order when the action exists.
const ACTION_TOKENS := {
	"game_move_n": ["direction", "N"],
	"game_move_e": ["direction", "E"],
	"game_move_s": ["direction", "S"],
	"game_move_w": ["direction", "W"],
	"game_accept": ["enter", "ENTER"],
	"game_cancel": ["escape", "ESC"],
	"game_backspace": ["backspace", ""],
	"game_page_next": ["page", 1],
	"game_page_prev": ["page", -1],
}

## Godot keycode names for punctuation are words ("Period", "Slash", ...), so
## map the printable keycodes to their characters explicitly before falling
## back to OS.get_keycode_string (which handles letters and digits directly).
const PUNCTUATION_KEYS := {
	KEY_PERIOD: ".",
	KEY_COMMA: ",",
	KEY_SLASH: "/",
	KEY_BACKSLASH: "\\",
	KEY_SEMICOLON: ";",
	KEY_APOSTROPHE: "'",
	KEY_BRACKETLEFT: "[",
	KEY_BRACKETRIGHT: "]",
	KEY_QUOTELEFT: "`",
}


## Port of inputmap.translate(k) for key-name strings: {"kind", "value"} or
## null for unknown names.
static func translate_key_name(name: String) -> Variant:
	var upper := name.to_upper()
	if upper.length() == 2 and upper[0] == "N" and upper[1] >= "0" and upper[1] <= "9":
		upper = upper[1]
	match upper:
		"UP", "KP_8":
			return {"kind": "direction", "value": "N"}
		"RIGHT", "KP_6":
			return {"kind": "direction", "value": "E"}
		"DOWN", "KP_2":
			return {"kind": "direction", "value": "S"}
		"LEFT", "KP_4":
			return {"kind": "direction", "value": "W"}
		"RETURN", "ENTER", "KP_ENTER":
			return {"kind": "enter", "value": "ENTER"}
		"ESCAPE":
			return {"kind": "escape", "value": "ESC"}
		"SPACE":
			return {"kind": "text", "value": " "}
		"MINUS":
			return {"kind": "key", "value": "-"}
		"EQUALS":
			return {"kind": "key", "value": "="}
		"BACKSPACE":
			return {"kind": "backspace", "value": ""}
		"PAGEUP":
			return {"kind": "page", "value": -1}
		"PAGEDOWN", "TAB":
			return {"kind": "page", "value": 1}
	if upper.length() == 1:
		return {"kind": "key", "value": upper}
	return null


## Translate a Godot InputEvent into a token, or null when it maps to none.
## Checked in order: configured InputMap actions (only when the action is
## registered), keyboard keys, joypad buttons, mouse wheel.
static func translate_event(event: InputEvent) -> Variant:
	if event == null:
		return null
	for action in ACTION_TOKENS:
		var action_name := StringName(str(action))
		if InputMap.has_action(action_name) and event.is_action_pressed(action_name):
			var pair: Array = ACTION_TOKENS[action]
			return {"kind": pair[0], "value": pair[1]}
	if event is InputEventKey:
		return _translate_key_event(event as InputEventKey)
	if event is InputEventJoypadButton:
		return _translate_joypad_button(event as InputEventJoypadButton)
	if event is InputEventMouseButton:
		return _translate_mouse_button(event as InputEventMouseButton)
	return null


# --- internals -----------------------------------------------------------


static func _translate_key_event(event: InputEventKey) -> Variant:
	if not event.pressed or event.echo:
		return null
	var code: int = event.keycode
	if code == 0:
		code = event.physical_keycode
	match code:
		KEY_UP, KEY_KP_8:
			return {"kind": "direction", "value": "N"}
		KEY_RIGHT, KEY_KP_6:
			return {"kind": "direction", "value": "E"}
		KEY_DOWN, KEY_KP_2:
			return {"kind": "direction", "value": "S"}
		KEY_LEFT, KEY_KP_4:
			return {"kind": "direction", "value": "W"}
		KEY_ENTER, KEY_KP_ENTER:
			return {"kind": "enter", "value": "ENTER"}
		KEY_ESCAPE:
			return {"kind": "escape", "value": "ESC"}
		KEY_SPACE:
			return {"kind": "text", "value": " "}
		KEY_MINUS:
			return {"kind": "key", "value": "-"}
		KEY_EQUAL:
			return {"kind": "key", "value": "="}
		KEY_BACKSPACE:
			return {"kind": "backspace", "value": ""}
		KEY_TAB, KEY_PAGEDOWN:
			return {"kind": "page", "value": 1}
		KEY_PAGEUP:
			return {"kind": "page", "value": -1}
	if PUNCTUATION_KEYS.has(code):
		return translate_key_name(PUNCTUATION_KEYS[code])
	# Letters and digits go through the same key-name table so the token value
	# is the unshifted uppercase character (SDL/Godot names).
	if code != 0:
		var token: Variant = translate_key_name(OS.get_keycode_string(code))
		if token != null:
			return token
	# A synthetic/text-only event may carry only a unicode code point.
	if event.unicode > 0:
		var ch := String.chr(event.unicode)
		if ch != "":
			return {"kind": "text", "value": ch}
	return null


static func _translate_mouse_button(event: InputEventMouseButton) -> Variant:
	if not event.pressed:
		return null
	match event.button_index:
		MOUSE_BUTTON_WHEEL_DOWN:
			return {"kind": "page", "value": 1}
		MOUSE_BUTTON_WHEEL_UP:
			return {"kind": "page", "value": -1}
	return null


static func _translate_joypad_button(event: InputEventJoypadButton) -> Variant:
	if not event.pressed:
		return null
	match event.button_index:
		JOY_BUTTON_A:
			return {"kind": "enter", "value": "ENTER"}
		JOY_BUTTON_B:
			return {"kind": "escape", "value": "ESC"}
		JOY_BUTTON_DPAD_UP:
			return {"kind": "direction", "value": "N"}
		JOY_BUTTON_DPAD_DOWN:
			return {"kind": "direction", "value": "S"}
		JOY_BUTTON_DPAD_LEFT:
			return {"kind": "direction", "value": "W"}
		JOY_BUTTON_DPAD_RIGHT:
			return {"kind": "direction", "value": "E"}
		JOY_BUTTON_LEFT_SHOULDER:
			return {"kind": "page", "value": -1}
		JOY_BUTTON_RIGHT_SHOULDER:
			return {"kind": "page", "value": 1}
	return null

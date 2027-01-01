# Version: 0.3.0-dev | 2027-01-01
## Programmatic InputMap registration (Plan 2 T12): keeps the bindings in
## code instead of project.godot [input] so tests and fresh headless runs
## agree, and so InputTokens can translate synthetic events through actions.
## ensure_actions() is idempotent: an action already present in InputMap is
## left untouched (caller-defined bindings win).
class_name InputMapSetup
extends RefCounted

## Action → documented bindings. joypad_axes entries are [axis, axis_value].
const ACTIONS := {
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


## Register and populate every documented action only if it is absent.
static func ensure_actions() -> void:
	for action in action_names():
		var action_name := StringName(action)
		if InputMap.has_action(action_name):
			continue
		InputMap.add_action(action_name)
		var info: Dictionary = ACTIONS[action]
		for code in info["keys"]:
			var key_event := InputEventKey.new()
			key_event.keycode = code
			key_event.physical_keycode = code
			key_event.pressed = true
			InputMap.action_add_event(action_name, key_event)
		for button in info["joypad_buttons"]:
			var button_event := InputEventJoypadButton.new()
			button_event.button_index = button
			button_event.pressed = true
			InputMap.action_add_event(action_name, button_event)
		for pair in info["joypad_axes"]:
			var motion_event := InputEventJoypadMotion.new()
			motion_event.axis = pair[0]
			motion_event.axis_value = pair[1]
			InputMap.action_add_event(action_name, motion_event)
		for button in info["mouse_buttons"]:
			var mouse_event := InputEventMouseButton.new()
			mouse_event.button_index = button
			mouse_event.pressed = true
			InputMap.action_add_event(action_name, mouse_event)


## Sorted action names registered by ensure_actions().
static func action_names() -> Array:
	var names: Array = ACTIONS.keys()
	names.sort()
	return names


## Action → {keys, joypad_buttons, joypad_axes, mouse_buttons}.
static func describe() -> Dictionary:
	return ACTIONS.duplicate(true)

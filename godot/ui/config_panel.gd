# Version: 0.3.0-dev | 2027-01-01
## Configuration panel (Plan 2 T10): displays time_lag/sound/window_scale/
## debug from the injected Config service, renders the config descriptor
## options (time_lag/sound/Leave) as command buttons, and cycles window scale
## 1 -> 2 -> 3 -> 1 through config_service.set_window_scale. Presentation-
## only: time_lag/sound changes travel as menu.choose commands; the panel
## never mutates engine or config state for them.
extends PanelContainer

signal command_emitted(cmd: Dictionary)
signal window_scale_changed(scale: int)

var _built := false
var _root: VBoxContainer
var _title_label: Label
var _time_lag_label: Label
var _sound_label: Label
var _window_scale_label: Label
var _debug_label: Label
var window_scale_button: Button
var _options_box: VBoxContainer
var _buttons: Array = []
var _option_texts: Array = []
var _config = null
var _menu_controller = null


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_root = VBoxContainer.new()
	_root.name = "Root"
	add_child(_root)
	_title_label = Label.new()
	_title_label.name = "Title"
	_title_label.text = "Configuration"
	_root.add_child(_title_label)
	_time_lag_label = Label.new()
	_time_lag_label.name = "time_lag_label"
	_root.add_child(_time_lag_label)
	_sound_label = Label.new()
	_sound_label.name = "sound_label"
	_root.add_child(_sound_label)
	_window_scale_label = Label.new()
	_window_scale_label.name = "window_scale_label"
	_root.add_child(_window_scale_label)
	_debug_label = Label.new()
	_debug_label.name = "debug_label"
	_root.add_child(_debug_label)
	window_scale_button = Button.new()
	window_scale_button.name = "window_scale_button"
	window_scale_button.text = "Cycle window scale"
	window_scale_button.focus_mode = Control.FOCUS_NONE
	window_scale_button.pressed.connect(_on_window_scale_pressed)
	_root.add_child(window_scale_button)
	_options_box = VBoxContainer.new()
	_options_box.name = "Options"
	_root.add_child(_options_box)


func bind(config_service, menu_controller) -> void:
	_ensure_built()
	_config = config_service
	_menu_controller = menu_controller
	var config_options: Array = []
	if menu_controller != null:
		var descriptors: Variant = menu_controller.descriptors
		if typeof(descriptors) == TYPE_DICTIONARY:
			var desc: Variant = (descriptors as Dictionary).get("config", {})
			if typeof(desc) == TYPE_DICTIONARY:
				var options: Variant = (desc as Dictionary).get("options", [])
				if typeof(options) == TYPE_ARRAY:
					config_options = options
	_build_options(config_options)
	_refresh()


func texts() -> Array:
	_ensure_built()
	var out: Array = []
	_collect_texts(self, out)
	return out


func option_texts() -> Array:
	_ensure_built()
	return _option_texts.duplicate()


func option_buttons() -> Array:
	_ensure_built()
	return _buttons.duplicate()


func _build_options(options: Array) -> void:
	_clear_options()
	_option_texts = []
	for option in options:
		if typeof(option) != TYPE_DICTIONARY:
			continue
		var opt: Dictionary = option
		var label := str(opt.get("label", ""))
		_option_texts.append(label)
		var button := Button.new()
		button.name = "Option" + str(opt.get("key", str(_buttons.size())))
		button.text = label
		button.focus_mode = Control.FOCUS_NONE
		button.set_meta("option_key", str(opt.get("key", "")))
		button.pressed.connect(_press_option.bind(opt))
		_options_box.add_child(button)
		_buttons.append(button)


func _refresh() -> void:
	_ensure_built()
	if _config == null:
		_time_lag_label.text = "Time lag: -"
		_sound_label.text = "Sound: off"
		_window_scale_label.text = "Window scale: 1"
		_debug_label.text = "Debug: false"
		return
	_time_lag_label.text = "Time lag: %d" % int(_config.time_lag)
	_sound_label.text = "Sound: %s" % ("on" if bool(_config.sound) else "off")
	_window_scale_label.text = "Window scale: %d" % int(_config.window_scale)
	_debug_label.text = "Debug: %s" % ("true" if bool(_config.debug) else "false")


func _press_option(option: Dictionary) -> void:
	if _menu_controller == null:
		return
	var cmd: Variant = _menu_controller._command(option)
	if typeof(cmd) == TYPE_DICTIONARY:
		command_emitted.emit(cmd)


func _on_window_scale_pressed() -> void:
	if _config == null:
		return
	var current: int = int(_config.window_scale)
	var next: int = 1 if current >= 3 else current + 1
	var result: Variant = _config.set_window_scale(next)
	if typeof(result) == TYPE_DICTIONARY and (result as Dictionary).has("__err__"):
		return
	_refresh()
	window_scale_changed.emit(int(_config.window_scale))


func _clear_options() -> void:
	_buttons.clear()
	if _options_box == null:
		return
	var children: Array = _options_box.get_children()
	for child in children:
		_options_box.remove_child(child)
		child.free()


func _collect_texts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for child in node.get_children():
		_collect_texts(child, out)

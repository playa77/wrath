# Version: 0.3.0-dev | 2027-01-01
## Utilities menu panel (Plan 2 T10): renders the open utilities or
## erase_confirm descriptor options. Erase is emitted only from the explicit
## erase_confirm descriptor with confirm=true; backup/restore forms stay with
## menu_controller forms. Presentation-only (inherits HUD theme; lazy build).
extends PanelContainer

signal command_emitted(cmd: Dictionary)

var _built := false
var _root: VBoxContainer
var _title_label: Label
var _options_box: VBoxContainer
var _buttons: Array = []
var _option_texts: Array = []
var _menu_controller = null
var _ident := ""


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_root = VBoxContainer.new()
	_root.name = "Root"
	add_child(_root)
	_title_label = Label.new()
	_title_label.name = "Title"
	_title_label.text = "Utilities"
	_root.add_child(_title_label)
	_options_box = VBoxContainer.new()
	_options_box.name = "Options"
	_root.add_child(_options_box)


func bind(menu_controller) -> void:
	_ensure_built()
	_menu_controller = menu_controller
	_ident = ""
	_title_label.text = "Utilities"
	var options: Array = []
	if menu_controller != null:
		_ident = str(menu_controller.ident)
		_title_label.text = str(menu_controller.title)
		var current: Variant = menu_controller.options
		if typeof(current) == TYPE_ARRAY:
			options = current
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


func option_texts() -> Array:
	_ensure_built()
	return _option_texts.duplicate()


func option_buttons() -> Array:
	_ensure_built()
	return _buttons.duplicate()


func _press_option(option: Dictionary) -> void:
	if _menu_controller == null:
		return
	var cmd: Variant = _menu_controller._command(option)
	if typeof(cmd) != TYPE_DICTIONARY:
		return
	var command: Dictionary = cmd
	if str(command.get("verb", "")) == "util.new_game_erase":
		# Erase may only fire from the explicit erase_confirm descriptor and
		# only with confirm=true; the utilities menu itself never erases.
		if _ident != "erase_confirm":
			return
		var args: Variant = command.get("args", {})
		if typeof(args) != TYPE_DICTIONARY or not bool((args as Dictionary).get("confirm", false)):
			return
	command_emitted.emit(command)


func _clear_options() -> void:
	_buttons.clear()
	if _options_box == null:
		return
	var children: Array = _options_box.get_children()
	for child in children:
		_options_box.remove_child(child)
		child.free()

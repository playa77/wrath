# Version: 0.3.0-dev | 2027-01-01
## Menu panel: renders a MenuController title/options/form rows as keyboard-
## focusable buttons. Activating a button routes through the controller's
## _command path (same as an accelerator key); a command dict is emitted,
## while a null result means a form opened and the panel refreshes to show
## the form prompt, buffer and error rows from render_rows().
##
## Buttons live in a reusable pool: a refresh triggered from inside a
## button's pressed signal must never free that emitting button (Godot locks
## objects while emitting). Extra buttons are hidden, not destroyed.
extends PanelContainer

signal command_emitted(cmd)

const UiStyle := preload("res://ui/ui_style.gd")

var title_label: Label
var options_box: VBoxContainer
var rows_label: Label

var _button_pool: Array = []
var _option_buttons: Array = []
var _visible_options: Array = []
var _rows: Array = []
var _controller = null
var _built := false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var content := VBoxContainer.new()
	content.name = "content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(content)
	title_label = Label.new()
	title_label.name = "title_label"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(title_label)
	options_box = VBoxContainer.new()
	options_box.name = "options_box"
	options_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(options_box)
	rows_label = Label.new()
	rows_label.name = "rows_label"
	rows_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(rows_label)


## Bind a MenuController and palette, then render the current menu state.
func bind(menu_controller, palette) -> void:
	_ensure_built()
	_controller = menu_controller
	if palette != null:
		UiStyle.apply(self, palette)
	refresh()


## Rebuild title, option buttons, focus neighbors and form/hint rows from
## the bound controller's current state.
func refresh() -> void:
	_ensure_built()
	if _controller == null:
		title_label.text = ""
		rows_label.text = ""
		rows_label.visible = false
		options_box.visible = true
		_rows = []
		_visible_options = []
		_option_buttons = []
		for button_v in _button_pool:
			(button_v as Button).visible = false
		return
	var title := str(_controller.title)
	if title == "":
		title = "Menu"
	title_label.text = title
	var render_rows: Array = _controller.render_rows()
	_rows = render_rows.duplicate()
	var form_v: Variant = _controller.form
	var form_active: bool = typeof(form_v) == TYPE_DICTIONARY and not (form_v as Dictionary).is_empty()
	var visible: Array = _controller.visible_options()
	_visible_options = visible.duplicate()
	if form_active:
		_configure_buttons(visible, [])
		options_box.visible = false
		var lines: Array = []
		for row in render_rows:
			lines.append(str(row))
		rows_label.text = "\n".join(lines)
		rows_label.visible = true
	else:
		_configure_buttons(visible, render_rows)
		options_box.visible = true
		var hints: Array = []
		for i in range(visible.size(), render_rows.size()):
			hints.append(str(render_rows[i]))
		rows_label.text = "\n".join(hints)
		rows_label.visible = not hints.is_empty()


func option_buttons() -> Array:
	_ensure_built()
	return _option_buttons.duplicate()


func title_text() -> String:
	_ensure_built()
	return title_label.text


func row_texts() -> Array:
	_ensure_built()
	return _rows.duplicate()


func _configure_buttons(visible: Array, render_rows: Array) -> void:
	while _button_pool.size() < visible.size():
		var fresh := Button.new()
		fresh.focus_mode = Control.FOCUS_ALL
		fresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fresh.pressed.connect(_on_button_pressed.bind(fresh))
		options_box.add_child(fresh)
		_button_pool.append(fresh)
	_option_buttons = []
	for i in _button_pool.size():
		var button: Button = _button_pool[i]
		if i >= visible.size():
			button.visible = false
			button.set_meta("option_index", -1)
			continue
		var option_v: Variant = visible[i]
		if typeof(option_v) != TYPE_DICTIONARY:
			button.visible = false
			button.set_meta("option_index", -1)
			continue
		var option: Dictionary = option_v
		button.name = "OptionButton%d" % (i + 1)
		button.visible = true
		button.set_meta("option_index", i)
		if i < render_rows.size() and str(render_rows[i]).begins_with("["):
			button.text = str(render_rows[i])
		else:
			button.text = "[%s] %s" % [str(option.get("key", "")), str(option.get("label", ""))]
		_option_buttons.append(button)
	_wire_focus(_option_buttons)


func _wire_focus(buttons: Array) -> void:
	var count := buttons.size()
	if count == 0:
		return
	for i in count:
		var button: Button = buttons[i]
		var prev: Button = buttons[(i - 1 + count) % count]
		var next: Button = buttons[(i + 1) % count]
		if count == 1:
			var self_path := button.get_path_to(button)
			button.focus_neighbor_top = self_path
			button.focus_neighbor_bottom = self_path
			button.focus_neighbor_left = self_path
			button.focus_neighbor_right = self_path
		else:
			button.focus_neighbor_top = button.get_path_to(prev)
			button.focus_neighbor_left = button.get_path_to(prev)
			button.focus_neighbor_bottom = button.get_path_to(next)
			button.focus_neighbor_right = button.get_path_to(next)


func _on_button_pressed(button: Button) -> void:
	if _controller == null:
		return
	var index := int(button.get_meta("option_index", -1))
	if index < 0 or index >= _visible_options.size():
		return
	var option_v: Variant = _visible_options[index]
	if typeof(option_v) != TYPE_DICTIONARY:
		return
	var result: Variant = _controller._command(option_v)
	if typeof(result) == TYPE_DICTIONARY:
		command_emitted.emit(result)
	else:
		refresh()

# Version: 0.3.0-dev | 2027-01-01
## Menu panel: renders a MenuController title/options/form rows as mouse-
## clickable buttons plus an explicit keyboard/gamepad selection index.
##
## Input ownership (Plan 2 final review Critical #1): buttons use FOCUS_NONE
## so a mouse click never grabs Godot GUI focus and arrow/enter keys never
## reach both the GUI and the token pipeline. MenuPanel owns semantic
## selection navigation via handle_navigation(token): direction moves the
## highlighted option (except trail/site movement menus), enter activates the
## selected option through controller._command, and forms always yield to the
## controller so typing/enter/escape keep working. Enter also yields when the
## controller defines special Enter semantics: an option with key "ENTER"
## (priority activation, e.g. combat round_ready Execute round), a site.choose
## script prompt (explicit no-op), or erase_confirm (safe menu.return no-op).
## Activating an option routes through the controller's _command path (same as
## an accelerator key); a command dict is emitted, while a null result means a
## form opened and the panel refreshes to show the form prompt, buffer and
## error rows.
##
## Buttons live in a reusable pool: a refresh triggered from inside a
## button's pressed signal must never free that emitting button (Godot locks
## objects while emitting). Extra buttons are hidden, not destroyed.
extends PanelContainer

signal command_emitted(cmd)

const UiStyle := preload("res://ui/ui_style.gd")
const DEFAULT_HIGHLIGHT := Color(212.0 / 255.0, 160.0 / 255.0, 23.0 / 255.0)

var title_label: Label
var options_box: VBoxContainer
var rows_label: Label

var _button_pool: Array = []
var _option_buttons: Array = []
var _visible_options: Array = []
var _rows: Array = []
var _controller = null
var _palette = null
var _built := false
var _selected_index: int = 0
var _last_ident: String = ""
var _last_open_generation: int = -1
var _last_page: int = -1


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
	_palette = palette
	if palette != null:
		UiStyle.apply(self, palette)
	refresh()


## Rebuild title, option buttons and form/hint rows from the bound
## controller's current state. Selection resets to 0 when a new menu is
## opened (ident/page/open generation change) and is clamped otherwise.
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
		_selected_index = 0
		_last_ident = ""
		_last_open_generation = -1
		_last_page = -1
		for button_v in _button_pool:
			(button_v as Button).visible = false
		return
	var ident := str(_controller.ident)
	var generation := int(_controller.open_generation)
	var page := int(_controller.page)
	if (
		ident != _last_ident
		or generation != _last_open_generation
		or page != _last_page
	):
		_last_ident = ident
		_last_open_generation = generation
		_last_page = page
		_selected_index = 0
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
	_clamp_selection()
	_update_highlight()


func option_buttons() -> Array:
	_ensure_built()
	return _option_buttons.duplicate()


func title_text() -> String:
	_ensure_built()
	return title_label.text


func row_texts() -> Array:
	_ensure_built()
	return _rows.duplicate()


## Index of the currently highlighted option among visible_options().
func selected_index() -> int:
	_ensure_built()
	_clamp_selection()
	return _selected_index


## Highlight a visible option by index (clamped to the current page).
func select_option(index: int) -> void:
	_ensure_built()
	_clamp_selection()
	var count := _visible_options.size()
	if count <= 0:
		_selected_index = 0
	else:
		_selected_index = clampi(index, 0, count - 1)
	_update_highlight()


## Handle semantic navigation tokens for the menu option list. Returns true
## when the token was consumed by selection navigation; false leaves the
## token to MenuController (form typing/enter/escape, trail/site movement,
## controller-defined Enter semantics, accelerators and paging).
func handle_navigation(token: Variant) -> bool:
	_ensure_built()
	if _controller == null or typeof(token) != TYPE_DICTIONARY:
		return false
	var tok: Dictionary = token
	var form_v: Variant = _controller.form
	if typeof(form_v) == TYPE_DICTIONARY and not (form_v as Dictionary).is_empty():
		return false
	if (
		str(_controller.ident) != _last_ident
		or int(_controller.open_generation) != _last_open_generation
		or int(_controller.page) != _last_page
	):
		refresh()
	var kind := str(tok.get("kind", ""))
	if kind == "direction":
		if _is_trail_or_site_move_menu():
			return false
		var count := _visible_options.size()
		if count <= 0:
			return false
		_clamp_selection()
		var value := str(tok.get("value", ""))
		if value == "N" or value == "W":
			_selected_index = posmod(_selected_index - 1, count)
		elif value == "S" or value == "E":
			_selected_index = posmod(_selected_index + 1, count)
		else:
			return false
		_update_highlight()
		return true
	if kind == "enter":
		if _controller_defines_enter():
			return false
		_clamp_selection()
		if _selected_index >= 0 and _selected_index < _visible_options.size():
			var option_v: Variant = _visible_options[_selected_index]
			if typeof(option_v) == TYPE_DICTIONARY:
				_activate_index(_selected_index)
				return true
		return false
	return false


## True when MenuController owns Enter for the current menu instead of the
## selection index: an option keyed "ENTER" wins (round_ready Execute round),
## site.choose script prompts are explicit no-ops, and erase_confirm keeps the
## safe menu.return no-op rather than defaulting Enter to Yes.
func _controller_defines_enter() -> bool:
	if _controller == null:
		return false
	if str(_controller.ident) == "erase_confirm":
		return true
	var options_v: Variant = _controller.options
	if typeof(options_v) != TYPE_ARRAY:
		return false
	for option_v in (options_v as Array):
		if typeof(option_v) != TYPE_DICTIONARY:
			continue
		var option: Dictionary = option_v
		var key_v: Variant = option.get("key", null)
		if typeof(key_v) == TYPE_STRING and str(key_v) == "ENTER":
			return true
		var verb_v: Variant = option.get("verb", null)
		if typeof(verb_v) == TYPE_STRING and str(verb_v) == "site.choose":
			return true
	return false


func _is_trail_or_site_move_menu() -> bool:
	if _controller == null:
		return false
	var phase := str(_controller.phase)
	var ident := str(_controller.ident)
	return (phase == "trail" or phase == "site") and (ident == "trail" or ident == "site")


func _clamp_selection() -> void:
	var count := _visible_options.size()
	if count <= 0:
		_selected_index = 0
	else:
		_selected_index = clampi(_selected_index, 0, count - 1)


func _highlight_color() -> Color:
	if _palette != null and _palette.has("sun_gold"):
		var colour: Variant = _palette.rgb("sun_gold")
		if colour is Color:
			return colour
	return DEFAULT_HIGHLIGHT


func _update_highlight() -> void:
	var colour := _highlight_color()
	for i in _option_buttons.size():
		var button: Button = _option_buttons[i]
		var selected := i == _selected_index
		button.set_meta("selected", selected)
		if selected:
			button.add_theme_color_override("font_color", colour)
			button.add_theme_color_override("font_hover_color", colour)
		else:
			button.remove_theme_color_override("font_color")
			button.remove_theme_color_override("font_hover_color")


func _configure_buttons(visible: Array, render_rows: Array) -> void:
	while _button_pool.size() < visible.size():
		var fresh := Button.new()
		fresh.focus_mode = Control.FOCUS_NONE
		fresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fresh.pressed.connect(_on_button_pressed.bind(fresh))
		options_box.add_child(fresh)
		_button_pool.append(fresh)
	_option_buttons = []
	for i in _button_pool.size():
		var button: Button = _button_pool[i]
		button.focus_mode = Control.FOCUS_NONE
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


func _activate_index(index: int) -> void:
	if _controller == null:
		return
	if index < 0 or index >= _visible_options.size():
		return
	var option_v: Variant = _visible_options[index]
	if typeof(option_v) != TYPE_DICTIONARY:
		return
	_selected_index = index
	_update_highlight()
	var result: Variant = _controller._command(option_v)
	if typeof(result) == TYPE_DICTIONARY:
		command_emitted.emit(result)
	else:
		refresh()


func _on_button_pressed(button: Button) -> void:
	if _controller == null:
		return
	var index := int(button.get_meta("option_index", -1))
	if index < 0 or index >= _visible_options.size():
		return
	_activate_index(index)

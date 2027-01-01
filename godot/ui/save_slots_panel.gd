# Version: 0.3.0-dev | 2027-01-01
## Save slot selector panel (Plan 2 T10): renders Saves.slot_summaries()
## metadata for Autosave + Slot 1..4 and dispatches slot choices through the
## open save_slots descriptor. Presentation-only: inherits the theme HUD
## applies at its root and builds controls lazily (no _ready dependency).
extends PanelContainer

signal command_emitted(cmd: Dictionary)

var _built := false
var _root: VBoxContainer
var _title_label: Label
var _rows_box: VBoxContainer
var _slot_options: Array = []
var _rows: Array = []
var _buttons: Array = []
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
	_title_label.text = "Save slots"
	_root.add_child(_title_label)
	_rows_box = VBoxContainer.new()
	_rows_box.name = "Rows"
	_root.add_child(_rows_box)


## Render 5 slot rows from summaries; slot buttons dispatch the matching
## save_slots descriptor option through menu_controller._command(option).
func bind(summaries: Array, menu_controller) -> void:
	_ensure_built()
	_menu_controller = menu_controller
	_slot_options = []
	if menu_controller != null:
		var descriptors: Variant = menu_controller.descriptors
		if typeof(descriptors) == TYPE_DICTIONARY:
			var desc: Variant = (descriptors as Dictionary).get("save_slots", {})
			if typeof(desc) == TYPE_DICTIONARY:
				var options: Variant = (desc as Dictionary).get("options", [])
				if typeof(options) == TYPE_ARRAY:
					_slot_options = (options as Array).duplicate(false)
	_clear_rows()
	_rows.clear()
	var by_slot: Dictionary = {}
	for summary in summaries:
		if typeof(summary) == TYPE_DICTIONARY:
			by_slot[int((summary as Dictionary).get("slot", -1))] = summary
	var option_by_slot: Dictionary = {}
	for option in _slot_options:
		if typeof(option) != TYPE_DICTIONARY:
			continue
		var raw_args: Variant = (option as Dictionary).get("args", {})
		if typeof(raw_args) == TYPE_DICTIONARY:
			option_by_slot[int((raw_args as Dictionary).get("slot", -1))] = option
	for slot in range(5):
		var summary: Dictionary = by_slot.get(slot, {})
		var exists: bool = bool(summary.get("exists", false))
		var valid: bool = bool(summary.get("valid", false)) and exists
		var post: int = int(summary.get("post", -1))
		var members: int = int(summary.get("members", 0))
		var days: int = int(summary.get("days", 0))
		var error := str(summary.get("error", ""))
		var option_v: Variant = option_by_slot.get(slot)
		var label := str(summary.get("label", ""))
		if label == "" and typeof(option_v) == TYPE_DICTIONARY:
			label = str((option_v as Dictionary).get("label", ""))
		if label == "":
			label = _default_label(slot)
		var row := {
			"slot": slot,
			"label": label,
			"exists": exists,
			"valid": valid,
			"post": post,
			"members": members,
			"days": days,
			"error": error,
			"status": _status_text(exists, valid, post, members, days, error),
		}
		_rows.append(row)
		_build_row(row, option_v)


func slot_rows() -> Array:
	_ensure_built()
	return _rows.duplicate(true)


func slot_buttons() -> Array:
	_ensure_built()
	return _buttons.duplicate()


func label_texts() -> Array:
	_ensure_built()
	var out: Array = []
	_collect_label_texts(self, out)
	return out


func _build_row(row: Dictionary, option_v: Variant) -> void:
	var line := HBoxContainer.new()
	line.name = "Slot%d" % int(row["slot"])
	var label := Label.new()
	label.name = "Label"
	label.text = str(row["label"])
	line.add_child(label)
	var status := Label.new()
	status.name = "Status"
	status.text = str(row["status"])
	line.add_child(status)
	var button := Button.new()
	button.name = "SlotButton"
	button.text = str(row["label"])
	button.focus_mode = Control.FOCUS_NONE
	if typeof(option_v) == TYPE_DICTIONARY:
		button.pressed.connect(_press_option.bind(option_v as Dictionary))
	line.add_child(button)
	_rows_box.add_child(line)
	_buttons.append(button)


func _press_option(option: Dictionary) -> void:
	if _menu_controller == null:
		return
	var cmd: Variant = _menu_controller._command(option)
	if typeof(cmd) == TYPE_DICTIONARY:
		command_emitted.emit(cmd)


func _clear_rows() -> void:
	_buttons.clear()
	if _rows_box == null:
		return
	var children: Array = _rows_box.get_children()
	for child in children:
		_rows_box.remove_child(child)
		child.free()


static func _default_label(slot: int) -> String:
	return "Autosave" if slot == 0 else "Slot %d" % slot


static func _status_text(
	exists: bool, valid: bool, post: int, members: int, days: int, error: String
) -> String:
	if not exists:
		return "empty"
	if not valid:
		if error != "":
			return "invalid: " + error
		return "invalid"
	return "post %d, members %d, days %d" % [post, members, days]


func _collect_label_texts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_label_texts(child, out)
